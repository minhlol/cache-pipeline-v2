[CmdletBinding()]
param()

# Run every experiment quoted on the 51-slide report deck and write
# results/slide_report.md plus results/slide_report.json.
#
# Exit codes: 0 all experiments ran and every slide conclusion held,
# 1 a stage failed or a conclusion no longer holds,
# 3 neither `python` nor `py -3` is available.

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path

$python = Get-Command python -ErrorAction SilentlyContinue
if ($python) {
    $exe = $python.Source
    $prefix = @()
} else {
    $py = Get-Command py -ErrorAction SilentlyContinue
    if (-not $py) {
        Write-Host 'BLOCKED: Python 3.10+ is required. Run .\setup.ps1 -Install first.'
        exit 3
    }
    $exe = $py.Source
    $prefix = @('-3')
}

Push-Location $root
try {
    & $exe @prefix @('-X', 'utf8', (Join-Path $root 'scripts\slide_experiments.py'))
    $code = $LASTEXITCODE
} finally {
    Pop-Location
}
exit $code
