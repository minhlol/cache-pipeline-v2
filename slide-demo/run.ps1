[CmdletBinding()]
param()

# Run every experiment quoted on the 51-slide report deck and write
# results/slide_report.md plus results/slide_report.json.
#
# Exit codes: 0 all experiments ran and every slide conclusion held,
# 1 a stage failed or a conclusion no longer holds.

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Push-Location $root
try {
    & python -X utf8 (Join-Path $root 'scripts\slide_experiments.py')
    $code = $LASTEXITCODE
} finally {
    Pop-Location
}
exit $code
