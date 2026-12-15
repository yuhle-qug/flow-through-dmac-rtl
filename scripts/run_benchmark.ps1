param(
    [int[]]$Lengths  = @(1, 4, 16, 64, 128),
    [int[]]$Waits    = @(0, 1, 3),
    [int[]]$Modes    = @(0, 1),
    [int[]]$CpuGaps  = @(0, 8),
    [switch]$SkipPio
)

$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $PSScriptRoot
$buildDir    = Join-Path $projectRoot 'build'
$resultsDir  = Join-Path $projectRoot 'results\benchmark'

New-Item -ItemType Directory -Path $buildDir -Force | Out-Null
New-Item -ItemType Directory -Path $resultsDir -Force | Out-Null

$requiredFiles = @(
    'rtl\regn.v',
    'rtl\counter_n.v',
    'rtl\dmac_mem_adapter.v',
    'rtl\dmac_cfg_check.v',
    'rtl\Ctrl_reg_file.v',
    'rtl\dma_bus_interface.v',
    'rtl\datapath.v',
    'rtl\Controller.v',
    'rtl\core.v',
    'rtl\DMAC.v',
    'tb\models\sync_ram_wait.v',
    'tb\models\bus_arbiter.v',
    'tb\models\cpu_bus_master.v',
    'tb\checkers\dmac_scoreboard.v',
    'tb\checkers\dmac_monitors.v',
    'tb\DMAC_tb.v'
)

$missing = @()
foreach ($rel in $requiredFiles) {
    if (-not (Test-Path (Join-Path $projectRoot $rel))) {
        $missing += $rel
    }
}

if ($missing.Count -gt 0) {
    Write-Host "=== Benchmark Readiness Check ==="
    Write-Host "Cannot run full benchmark yet because the following M1..M4 module(s) are still pending:"
    foreach ($m in $missing) {
        Write-Host (" - {0}" -f $m)
    }
    Write-Host "Exiting cleanly without fabricating benchmark CSV data."
    exit 0
}

Get-Command iverilog -ErrorAction Stop | Out-Null
Get-Command vvp -ErrorAction Stop | Out-Null

$gitCommit = 'UNKNOWN'
try {
    Push-Location $projectRoot
    $gitHash = (& git rev-parse --short HEAD 2>$null)
    if ($LASTEXITCODE -eq 0 -and $gitHash) {
        $gitCommit = $gitHash.Trim()
    }
} finally {
    Pop-Location
}

$benchBinary = Join-Path $buildDir 'dmac_bench.vvp'
$benchSources = $requiredFiles | ForEach-Object { Join-Path $projectRoot $_ }

& iverilog -g2012 -Wall -s DMAC_tb -o $benchBinary @benchSources
if ($LASTEXITCODE -ne 0) {
    throw "Benchmark compilation failed with exit code $LASTEXITCODE."
}

$csvPath = Join-Path $resultsDir 'benchmark_results.csv'
$header  = 'git_commit,config_id,mode,len,src,dst,ram_wait_cycles,cpu_workload,seed,cfg_cycles,dma_task_cycles,write_commits,cycles_per_word,throughput_bits_per_cyc,cpu_bus_stall_cycles,cpu_req_latency_avg,cpu_req_latency_max,bus_handover_count,pass'
$rows    = @($header)

function Parse-BmCsvLine {
    param([string[]]$Lines)
    $bmLine = $Lines | Where-Object { $_ -match '^BM_CSV,' } | Select-Object -Last 1
    if (-not $bmLine) {
        throw "Missing BM_CSV output line from simulator."
    }
    $kv = @{}
    foreach ($part in ($bmLine -split ',')) {
        if ($part -match '^([^=]+)=(.+)$') {
            $kv[$Matches[1]] = $Matches[2]
        }
    }
    return $kv
}

# 1. C0 (PIO / CPU Software Copy Baseline)
if (-not $SkipPio) {
    foreach ($wait in $Waits) {
        foreach ($len in $Lengths) {
            Push-Location $buildDir
            try {
                $simOut = & vvp $benchBinary '+TEST_ID=201' "+BM_LEN=$len" "+BM_WAIT=$wait"
                if ($LASTEXITCODE -ne 0) {
                    throw "C0_PIO benchmark point failed (len=$len, wait=$wait)."
                }
            } finally {
                Pop-Location
            }
            $kv      = Parse-BmCsvLine -Lines $simOut
            $totCyc  = [double]$kv['dma_cyc']
            $cycPerW = if ($len -gt 0) { [math]::Round($totCyc / $len, 4) } else { 0 }
            $tpBits  = if ($totCyc -gt 0) { [math]::Round(($len * 8.0) / $totCyc, 4) } else { 0 }

            $rows += "$gitCommit,C0_PIO,PIO,$len,0x00,0x80,$wait,NONE,0,0,$($kv['dma_cyc']),$($kv['writes']),$cycPerW,$tpBits,0,0,0,0,$($kv['pass'])"
        }
    }
}

# 2. C1 (Burst Mode) & C2 (Cycle Stealing Mode)
foreach ($mode in $Modes) {
    $configId = if ($mode -eq 0) { 'C1_BURST' } else { 'C2_CYCLE_STEAL' }
    $modeName = if ($mode -eq 0) { 'BURST' } else { 'CYCLE_STEAL' }

    foreach ($cpuGap in $CpuGaps) {
        $workloadName = if ($cpuGap -eq 0) { 'CONTINUOUS' } else { 'SPARSE' }

        foreach ($wait in $Waits) {
            foreach ($len in $Lengths) {
                Push-Location $buildDir
                try {
                    $simOut = & vvp $benchBinary '+TEST_ID=200' "+BM_MODE=$mode" "+BM_LEN=$len" "+BM_WAIT=$wait" "+BM_CPU_GAP=$cpuGap"
                    if ($LASTEXITCODE -ne 0) {
                        throw "Benchmark point failed (mode=$mode, len=$len, wait=$wait, cpu_gap=$cpuGap)."
                    }
                } finally {
                    Pop-Location
                }

                $kv       = Parse-BmCsvLine -Lines $simOut
                $dmaCyc   = [double]$kv['dma_cyc']
                $cycPerW  = if ($len -gt 0) { [math]::Round($dmaCyc / $len, 4) } else { 0 }
                $tpBits   = if ($dmaCyc -gt 0) { [math]::Round(($len * 8.0) / $dmaCyc, 4) } else { 0 }
                $latSum   = [double]$kv['cpu_lat_sum']
                $latCnt   = [double]$kv['cpu_lat_cnt']
                $latAvg   = if ($latCnt -gt 0) { [math]::Round($latSum / $latCnt, 4) } else { 0 }

                $rows += "$gitCommit,$configId,$modeName,$len,0x00,0x80,$wait,$workloadName,0,$($kv['cfg_cyc']),$($kv['dma_cyc']),$($kv['writes']),$cycPerW,$tpBits,$($kv['cpu_stall']),$latAvg,$($kv['cpu_max_lat']),$($kv['handovers']),$($kv['pass'])"
            }
        }
    }
}

Set-Content -Path $csvPath -Value $rows -Encoding UTF8
Write-Host "Benchmark results written to: $csvPath"
exit 0
