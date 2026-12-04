$ErrorActionPreference = 'Continue'
Set-StrictMode -Version Latest

$iverilog = Get-Command iverilog -ErrorAction SilentlyContinue
$vvp = Get-Command vvp -ErrorAction SilentlyContinue
if (-not $iverilog -or -not $vvp) {
    throw 'Icarus Verilog was not found. Add the directory containing iverilog.exe and vvp.exe to PATH.'
}

$root = $PSScriptRoot
$build = Join-Path $root 'build'
New-Item -ItemType Directory -Path $build -Force -ErrorAction Stop | Out-Null

$cacheSources = @(
    (Join-Path $root 'rtl\cache_pipeline.sv'),
    (Join-Path $root 'rtl\cache_top.sv'),
    (Join-Path $root 'rtl\mshr_controller.sv'),
    (Join-Path $root 'rtl\store_buffer.sv'),
    (Join-Path $root 'rtl\replay_queue.sv'),
    (Join-Path $root 'rtl\bank_arbiter.sv'),
    (Join-Path $root 'tb\tb_cache_top.sv')
)
$cacheImage = Join-Path $build 'cache_demo.vvp'

Write-Host '=== Cache controller ==='
$compileOutput = & $iverilog.Source -g2012 -s tb_cache_top -o $cacheImage @cacheSources 2>&1
$compileExitCode = $LASTEXITCODE
$compileOutput | ForEach-Object { Write-Host $_ }
if ($compileExitCode -ne 0) {
    throw "Cache testbench compilation failed with exit code $compileExitCode."
}

$simulationOutput = & $vvp.Source $cacheImage 2>&1
$simulationExitCode = $LASTEXITCODE
$simulationOutput | ForEach-Object { Write-Host $_ }
if ($simulationExitCode -ne 0) {
    throw "Cache simulation failed with exit code $simulationExitCode."
}
if (($simulationOutput -join [Environment]::NewLine) -notmatch '(?m)^loi:\s*0\s*$') {
    throw 'Cache simulation did not report zero errors.'
}

$interlockImage = Join-Path $build 'load_use_interlock.vvp'
$interlockSources = @(
    (Join-Path $root 'rtl\load_use_interlock.sv'),
    (Join-Path $root 'tb\tb_load_use_interlock.sv')
)

Write-Host '=== Load-use interlock ==='
$compileOutput = & $iverilog.Source -g2012 -s tb_load_use_interlock -o $interlockImage @interlockSources 2>&1
$compileExitCode = $LASTEXITCODE
$compileOutput | ForEach-Object { Write-Host $_ }
if ($compileExitCode -ne 0) {
    throw "Interlock testbench compilation failed with exit code $compileExitCode."
}

$simulationOutput = & $vvp.Source $interlockImage 2>&1
$simulationExitCode = $LASTEXITCODE
$simulationOutput | ForEach-Object { Write-Host $_ }
if ($simulationExitCode -ne 0) {
    throw "Interlock simulation failed with exit code $simulationExitCode."
}
if (($simulationOutput -join [Environment]::NewLine) -notmatch '(?m)^PASS: all load-use interlock cases\s*$') {
    throw 'Interlock simulation did not report complete success.'
}

Write-Host 'All demos passed.'
