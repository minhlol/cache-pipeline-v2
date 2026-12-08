# Replays every published trace through the integrated cache and writes one CSV per
# trace to results/rtl/. The demo testbench is compiled once per geometry and the
# geometry named in each trace header picks the build, so the RTL and the model see
# the same request stream.
#
# Exit codes: 0 every trace ran and balanced its requests and responses; 1 at least
# one trace failed or could not be run.

[CmdletBinding()]
param(
    [string]$Rtl = '',
    [string]$TraceDir = '',
    [string]$OutDir = '',
    [string]$Iverilog = 'iverilog',
    [string]$Vvp = 'vvp'
)

$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
if (-not $Rtl)      { $Rtl = Join-Path $root 'rtl' }
if (-not $TraceDir) { $TraceDir = Join-Path $root 'traces' }
if (-not $OutDir)   { $OutDir = Join-Path $root 'results\rtl' }
$build = Join-Path $root 'build'
$tb = Join-Path $PSScriptRoot 'tb_cache_top.sv'

$names = @('hot-word', 'sequential', 'random', 'line-burst',
           'same-bank', 'store-load', 'mshr-sat', 'reuse')
$fields = @('requests', 'responses', 'mem_reads', 'mem_writes',
            'duplicate', 'lost', 'errors', 'cycles')

foreach ($dir in @($build, $OutDir)) {
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
}

if (-not (Test-Path $tb)) { throw "missing $tb" }
if (-not (Test-Path $Rtl)) { throw "missing RTL folder $Rtl" }

$rtlFiles = @(Get-ChildItem -Path $Rtl -Filter *.sv | Sort-Object Name | ForEach-Object { $_.FullName })
if ($rtlFiles.Count -eq 0) { throw "no RTL sources in $Rtl" }

# One build per geometry. cache_config.svh picks the geometry from -DLARGE_GEOM.
$builds = @{}

function Build-Demo([string]$key, [string[]]$defs) {
    $out = Join-Path $build ("tb_cache_top_{0}.vvp" -f $key)
    $arguments = @('-g2012', '-I', $Rtl) + $defs + @('-s', 'tb_cache_top', '-o', $out) + $rtlFiles + @($tb)
    & $Iverilog @arguments
    if ($LASTEXITCODE -ne 0) { throw "iverilog failed for geometry $key" }
    return $out
}

try {
    $builds['demo']  = Build-Demo 'demo'  @()
    $builds['large'] = Build-Demo 'large' @('-DLARGE_GEOM')
} catch {
    Write-Host ("FAIL compile: {0}" -f $_.Exception.Message)
    exit 1
}
Write-Host ("built demo={0} large={1}" -f $builds['demo'], $builds['large'])

function Get-Trace-Geometry([string]$path) {
    $first = Get-Content -Path $path -TotalCount 1
    if ($first -match 'geometry=(\d+)x(\d+)x(\d+)') {
        return @([int]$Matches[1], [int]$Matches[2], [int]$Matches[3])
    }
    return @(0, 0, 0)
}

function Get-Field([string]$line, [string]$field) {
    if ($line -match ("(?:^|\s)" + $field + "=(\d+)")) { return [int]$Matches[1] }
    return -1
}

$header = 'trace,' + ($fields -join ',')
$failed = 0
$rows = @()

Push-Location $root
try {
    foreach ($name in $names) {
        $path = Join-Path $TraceDir ($name + '.txt')
        if (-not (Test-Path $path)) {
            Write-Host ("FAIL {0}: missing {1}" -f $name, $path)
            $failed = $failed + 1
            continue
        }

        $geo = Get-Trace-Geometry $path
        $key = ''
        if (($geo[0] -eq 8) -and ($geo[1] -eq 2) -and ($geo[2] -eq 4)) {
            $key = 'demo'
        } elseif (($geo[0] -eq 128) -and ($geo[1] -eq 4) -and ($geo[2] -eq 16)) {
            $key = 'large'
        } else {
            Write-Host ("FAIL {0}: unsupported geometry {1}x{2}x{3}" -f $name, $geo[0], $geo[1], $geo[2])
            $failed = $failed + 1
            continue
        }

        $log = & $Vvp $builds[$key] ("+TRACE=" + $name) 2>&1
        $code = $LASTEXITCODE
        $summary = ''
        $stats = ''
        foreach ($line in $log) {
            if ($line -match '^TRACE ') { $summary = $line }
            if ($line -match '^TRACE_STATS ') { $stats = $line }
        }

        if ($summary -eq '') {
            Write-Host ("FAIL {0}: no TRACE summary (exit {1})" -f $name, $code)
            $failed = $failed + 1
            continue
        }

        # The contract line TRACE <name> has no mem_writes field, so the counter set
        # comes from the TRACE_STATS line when the testbench printed one.
        $source = $summary
        if ($stats -ne '') { $source = $stats }
        $values = @{}
        foreach ($field in $fields) { $values[$field] = Get-Field $source $field }

        $row = @($name)
        foreach ($field in $fields) { $row += [string]$values[$field] }
        $line = $row -join ','
        Set-Content -Path (Join-Path $OutDir ($name + '.csv')) -Value @($header, $line) -Encoding ASCII
        $rows += $line

        $ok = ($code -eq 0) -and ($values['requests'] -eq $values['responses']) -and
              ($values['duplicate'] -eq 0) -and ($values['lost'] -eq 0) -and ($values['errors'] -eq 0)
        if ($ok) {
            Write-Host ("ok   {0}  {1}" -f $name, $summary)
        } else {
            Write-Host ("FAIL {0}  {1}  exit={2}" -f $name, $summary, $code)
            $failed = $failed + 1
        }
    }
} finally {
    Pop-Location
}

Write-Host ''
Write-Host ("{0,-12} {1,9} {2,10} {3,10} {4,10} {5,9} {6,6} {7,7} {8,8}" -f
            'trace', 'requests', 'responses', 'mem_reads', 'mem_writes', 'duplicate', 'lost', 'errors', 'cycles')
foreach ($line in $rows) {
    $parts = $line -split ','
    Write-Host ("{0,-12} {1,9} {2,10} {3,10} {4,10} {5,9} {6,6} {7,7} {8,8}" -f
                $parts[0], $parts[1], $parts[2], $parts[3], $parts[4], $parts[5], $parts[6], $parts[7], $parts[8])
}

if ($failed -ne 0) {
    Write-Host ("TRACES FAILED {0} of {1}" -f $failed, $names.Count)
    exit 1
}
Write-Host ("TRACES PASS {0} of {0}  csv={1}" -f $names.Count, $OutDir)
exit 0
