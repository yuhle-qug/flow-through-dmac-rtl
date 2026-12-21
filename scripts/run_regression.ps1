param(
    [switch]$SelfTestOnly,
    [switch]$Vcd,
    [int[]]$Seeds = @(202601..202620)
)

$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $PSScriptRoot
$buildDir    = Join-Path $projectRoot 'build'
$resultsDir  = Join-Path $projectRoot 'results\regression'

New-Item -ItemType Directory -Path $buildDir -Force | Out-Null
New-Item -ItemType Directory -Path $resultsDir -Force | Out-Null

$iverilogCmd = Get-Command iverilog -ErrorAction Stop
$vvpCmd      = Get-Command vvp -ErrorAction Stop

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

$toolVersion = 'iverilog'
try {
    $verOut = (& iverilog -V 2>$null | Select-Object -First 1)
    if ($verOut) { $toolVersion = ($verOut -replace ',', ';').Trim() }
} catch {
}

Write-Host "=== 1. Running M5 Infrastructure Self-Test (DMAC.v + Scoreboard + 7 Monitors) ==="
$selfBinary  = Join-Path $buildDir 'm5_self_test.vvp'
$selfSources = @(
    (Join-Path $projectRoot 'rtl\DMAC.v'),
    (Join-Path $projectRoot 'tb\checkers\dmac_scoreboard.v'),
    (Join-Path $projectRoot 'tb\checkers\dmac_monitors.v'),
    (Join-Path $projectRoot 'tb\tests\tb_m5_checkers_self_test.v')
)

$compileOutput = & iverilog -g2012 -Wall -DM5_STANDALONE_STUBS -s tb_m5_checkers_self_test -o $selfBinary @selfSources 2>&1
if ($compileOutput) {
    $compileOutput | ForEach-Object { Write-Host $_ }
}
if ($LASTEXITCODE -ne 0) {
    throw "M5 self-test compilation failed with exit code $LASTEXITCODE."
}

Push-Location $buildDir
try {
    & vvp $selfBinary
    if ($LASTEXITCODE -ne 0) {
        throw "M5 self-test simulation failed with exit code $LASTEXITCODE."
    }
} finally {
    Pop-Location
}

if ($SelfTestOnly) {
    Write-Host "SelfTestOnly specified. Exiting cleanly after M5 infrastructure self-test."
    exit 0
}

Write-Host "`n=== 2. Checking M1..M4 Integration Readiness ==="
$requiredTeammateFiles = @(
    @{ Owner = 'M1'; Path = 'rtl\regn.v' },
    @{ Owner = 'M1'; Path = 'rtl\counter_n.v' },
    @{ Owner = 'M1'; Path = 'rtl\dmac_mem_adapter.v' },
    @{ Owner = 'M1'; Path = 'tb\models\sync_ram_wait.v' },
    @{ Owner = 'M2'; Path = 'rtl\dmac_cfg_check.v' },
    @{ Owner = 'M2'; Path = 'rtl\Ctrl_reg_file.v' },
    @{ Owner = 'M3'; Path = 'rtl\dma_bus_interface.v' },
    @{ Owner = 'M3'; Path = 'tb\models\bus_arbiter.v' },
    @{ Owner = 'M3'; Path = 'tb\models\cpu_bus_master.v' },
    @{ Owner = 'M4'; Path = 'rtl\datapath.v' },
    @{ Owner = 'M4'; Path = 'rtl\Controller.v' },
    @{ Owner = 'M4'; Path = 'rtl\core.v' }
)

$missingFiles = @()
foreach ($item in $requiredTeammateFiles) {
    $fullPath = Join-Path $projectRoot $item.Path
    $exists   = Test-Path $fullPath
    $status   = if ($exists) { 'READY' } else { 'PENDING' }
    Write-Host (" [{0}] {1,-28} ({2})" -f $item.Owner, $item.Path, $status)
    if (-not $exists) {
        $missingFiles += $item
    }
}

if ($missingFiles.Count -gt 0) {
    Write-Host ("`nFull system regression skipped: {0} teammate module(s) pending merge from M1..M4." -f $missingFiles.Count)
    Write-Host "M5 infrastructure self-test passed. Exiting cleanly with code 0."
    exit 0
}

Write-Host "`n=== 3. Compiling Full System Testbench (DMAC_tb) ==="
$sysBinary  = Join-Path $buildDir 'dmac_sys.vvp'
$sysSources = @(
    (Join-Path $projectRoot 'rtl\regn.v'),
    (Join-Path $projectRoot 'rtl\counter_n.v'),
    (Join-Path $projectRoot 'rtl\dmac_mem_adapter.v'),
    (Join-Path $projectRoot 'rtl\dmac_cfg_check.v'),
    (Join-Path $projectRoot 'rtl\Ctrl_reg_file.v'),
    (Join-Path $projectRoot 'rtl\dma_bus_interface.v'),
    (Join-Path $projectRoot 'rtl\datapath.v'),
    (Join-Path $projectRoot 'rtl\Controller.v'),
    (Join-Path $projectRoot 'rtl\core.v'),
    (Join-Path $projectRoot 'rtl\DMAC.v'),
    (Join-Path $projectRoot 'tb\models\sync_ram_wait.v'),
    (Join-Path $projectRoot 'tb\models\bus_arbiter.v'),
    (Join-Path $projectRoot 'tb\models\cpu_bus_master.v'),
    (Join-Path $projectRoot 'tb\checkers\dmac_scoreboard.v'),
    (Join-Path $projectRoot 'tb\checkers\dmac_monitors.v'),
    (Join-Path $projectRoot 'tb\DMAC_tb.v')
)

& iverilog -g2012 -Wall -s DMAC_tb -o $sysBinary @sysSources
if ($LASTEXITCODE -ne 0) {
    throw "Full system compilation failed with exit code $LASTEXITCODE."
}

$summaryCsv = Join-Path $resultsDir 'regression_summary.csv'
$csvRows = @("timestamp,git_commit,tool_version,run_id,seed,exit_code,status")
$anyFailed = $false

function Invoke-SimRun {
    param(
        [string]$RunId,
        [string]$SeedVal,
        [string[]]$PlusArgs
    )
    $ts = (Get-Date).ToString('yyyy-MM-ddTHH:mm:ssK')
    Push-Location $buildDir
    try {
        & vvp $sysBinary @PlusArgs
        $ec = $LASTEXITCODE
    } finally {
        Pop-Location
    }
    $st = if ($ec -eq 0) { 'PASS' } else { 'FAIL' }
    if ($ec -ne 0) { $script:anyFailed = $true }
    $script:csvRows += "$ts,$gitCommit,`"$toolVersion`",$RunId,$SeedVal,$ec,$st"
    Write-Host ("[{0}] {1} (seed={2}, exit={3})" -f $st, $RunId, $SeedVal, $ec)
}

Write-Host "`n=== 4. Running Directed Suite (T01..T20) ==="
$dirArgs = @('+TEST_ID=0')
if ($Vcd) { $dirArgs += '+VCD' }
Invoke-SimRun -RunId 'DIRECTED_T01_T20' -SeedVal '0' -PlusArgs $dirArgs

Write-Host "`n=== 5. Running 20 Fixed-Seed Random Stall Regressions (T11) ==="
foreach ($s in $Seeds) {
    Invoke-SimRun -RunId "RAND_SEED_$s" -SeedVal "$s" -PlusArgs @('+TEST_ID=100', "+SEED=$s")
}

Set-Content -Path $summaryCsv -Value $csvRows -Encoding UTF8
Write-Host "`nRegression summary written to: $summaryCsv"

if ($anyFailed) {
    throw "One or more system regression runs failed. See $summaryCsv."
}

Write-Host "ALL FULL-SYSTEM REGRESSION TESTS PASSED."
exit 0
