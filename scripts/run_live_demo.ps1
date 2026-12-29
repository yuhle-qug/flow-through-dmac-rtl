param(
    [switch]$NoVcd
)

$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $PSScriptRoot
$buildDir    = Join-Path $projectRoot 'build'
New-Item -ItemType Directory -Path $buildDir -Force | Out-Null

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

Write-Host "================================================================="
Write-Host "NHOM 10 - DMAC 4-STEP DEFENSE LIVE DEMO LAUNCHER"
Write-Host "================================================================="

if ($missing.Count -gt 0) {
    Write-Host "Full 4-Step System Demo Plan (+TEST_ID=300):"
    Write-Host " 1. 5-word transfer (0x10 -> 0x30) + 256B Scoreboard protection check"
    Write-Host " 2. Slow RAM wait-state stability check (cfg_latency=4 cycles)"
    Write-Host " 3. Burst vs Cycle Stealing contention metrics (LEN=32, continuous CPU)"
    Write-Host " 4. RANGE + MEM_TIMEOUT fault injection, IRQ/W1C clear & clean recovery"
    Write-Host "`nPending teammate module(s) before full-system demo can run:"
    foreach ($m in $missing) {
        Write-Host (" - {0}" -f $m)
    }
    Write-Host "`nRunning M5 Infrastructure Self-Test in standalone mode instead..."
    & (Join-Path $PSScriptRoot 'run_regression.ps1') -SelfTestOnly
    exit $LASTEXITCODE
}

Get-Command iverilog -ErrorAction Stop | Out-Null
Get-Command vvp -ErrorAction Stop | Out-Null

$demoBinary  = Join-Path $buildDir 'dmac_demo.vvp'
$demoSources = $requiredFiles | ForEach-Object { Join-Path $projectRoot $_ }

& iverilog -g2012 -Wall -s DMAC_tb -o $demoBinary @demoSources
if ($LASTEXITCODE -ne 0) {
    throw "Live demo compilation failed with exit code $LASTEXITCODE."
}

$simArgs = @('+TEST_ID=300')
if (-not $NoVcd) {
    $simArgs += '+VCD'
}

Push-Location $buildDir
try {
    & vvp $demoBinary @simArgs
    if ($LASTEXITCODE -ne 0) {
        throw "Live demo simulation failed with exit code $LASTEXITCODE."
    }
} finally {
    Pop-Location
}

if (-not $NoVcd) {
    Write-Host ("Waveform ready for GTKWave: {0}" -f (Join-Path $buildDir 'dmac_sim.vcd'))
}
exit 0
