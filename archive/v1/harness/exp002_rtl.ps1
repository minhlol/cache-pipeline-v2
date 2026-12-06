# EXP-002, RTL side runner.
#   powershell -NoProfile -File harness\exp002_rtl.ps1 trace\directed\exp002a.trace
# Compiles the six RTL files with harness\tb_exp002.sv, runs the trace through it and
# writes results\compare\<sequence>\events_rtl.jsonl and transactions_rtl.jsonl.
# Exits non-zero unless the run reports "loi: 0" and both files exist with one record
# per trace request.

param(
    [Parameter(Mandatory = $true)][string]$Trace
)

$ErrorActionPreference = 'Continue'

$iverilog = 'C:\iverilog\bin\iverilog.exe'
$vvp = 'C:\iverilog\bin\vvp.exe'
if (-not (Test-Path $iverilog)) {
    $found = Get-Command iverilog -ErrorAction SilentlyContinue
    if (-not $found) { throw 'Icarus Verilog was not found in C:\iverilog\bin or on PATH.' }
    $iverilog = $found.Source
    $vvp = (Get-Command vvp).Source
}

$root = Split-Path -Parent $PSScriptRoot
if (-not (Test-Path (Join-Path $root 'rtl\cache_top.sv'))) { $root = $PSScriptRoot }

$tracePath = Resolve-Path $Trace
$seq = [IO.Path]::GetFileNameWithoutExtension($tracePath)
$outDir = Join-Path $root "results\compare\$seq"
New-Item -ItemType Directory -Path $outDir -Force | Out-Null
$buildDir = Join-Path $root 'build\exp002'
New-Item -ItemType Directory -Path $buildDir -Force | Out-Null

$sources = @(
    'rtl\cache_pipeline.sv', 'rtl\cache_top.sv', 'rtl\mshr_controller.sv',
    'rtl\store_buffer.sv', 'rtl\replay_queue.sv', 'rtl\bank_arbiter.sv',
    'harness\tb_exp002.sv'
) | ForEach-Object { Join-Path $root $_ }

$image = Join-Path $buildDir "$seq.vvp"
$compile = & $iverilog -g2012 -s tb_exp002 -o $image @sources 2>&1
$compileExit = $LASTEXITCODE
$compile | Where-Object { $_ -notmatch 'sorry: constant selects' } | ForEach-Object { Write-Host $_ }
if ($compileExit -ne 0) { throw "compilation failed with exit code $compileExit" }

$events = Join-Path $outDir 'events_rtl.jsonl'
$txn = Join-Path $outDir 'transactions_rtl.jsonl'
$run = & $vvp $image "+TRACE=$tracePath" "+EVENTS=$events" "+TXN=$txn" 2>&1
$runExit = $LASTEXITCODE
$run | ForEach-Object { Write-Host $_ }
if ($runExit -ne 0) { throw "simulation failed with exit code $runExit" }
if (($run -join "`n") -notmatch '(?m)^loi:\s*0\s*$') { throw 'simulation did not report loi: 0' }

foreach ($f in @($events, $txn)) {
    if (-not (Test-Path $f)) { throw "missing output $f" }
    if ((Get-Item $f).Length -eq 0) { throw "empty output $f" }
}
$expected = (Get-Content $tracePath | Where-Object { $_ -notmatch '^\s*(#|$)' } | Measure-Object).Count
$got = (Get-Content $txn | Measure-Object).Count
if ($got -ne $expected) { throw "$seq`: $got transaction records for $expected trace requests" }

Write-Host "ok: $seq, $got transaction records in $outDir"
