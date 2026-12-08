# Build the slide deck from the artifacts. Figures and tables are generated, never typed.
$ErrorActionPreference = 'Stop'
# Reproducible PDF: a fixed timestamp keeps the deck byte-identical between rebuilds, so a
# rebuild does not show up as a change in git.
$env:SOURCE_DATE_EPOCH = '1767225600'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Push-Location $root
try {
    python -X utf8 verify/suite_report.py
    if ($LASTEXITCODE -ne 0) { throw 'suite_report failed' }
    python -X utf8 verify/numbers_map.py
    if ($LASTEXITCODE -ne 0) { throw 'numbers_map failed' }
    Push-Location (Join-Path $root 'slides')
    try {
        python -X utf8 figures/make_figures.py
        if ($LASTEXITCODE -ne 0) { throw 'make_figures failed' }
        foreach ($pass in 1..2) {
            & xelatex -interaction=nonstopmode -file-line-error slides.tex *> $null
            if ($LASTEXITCODE -ne 0) { throw "xelatex pass $pass failed, see slides/slides.log" }
        }
        Write-Host "slides/slides.pdf rebuilt"
    } finally {
        Pop-Location
    }
} finally {
    Pop-Location
}
