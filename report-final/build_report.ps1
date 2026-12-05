#   powershell -NoProfile -File report-final\build_report.ps1
#   powershell -NoProfile -File report-final\build_report.ps1 -Style arxiv
# Exit code 0 means every gate passed and the PDF exists.

param(
    # apa:   12 pt, double spacing, one-inch margins, black links. This is the submitted
    #        build, because the course guide asks for APA page format.
    # arxiv: 11 pt, single spacing, coloured links, for an on-screen preprint read.
    [ValidateSet('arxiv', 'apa')]
    [string]$Style = 'apa'
)

$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$source = Join-Path $root 'REPORT-VI.md'
# Each style owns its whole artifact set. Pandoc bakes the font size and line spacing into the
# .tex, so a shared name would leave the .tex describing the other style's PDF.
$job = if ($Style -eq 'arxiv') { 'REPORT-FINAL-VI-ARXIV' } else { 'REPORT-FINAL-VI' }
$tex = Join-Path $PSScriptRoot ($job + '.tex')
$log = Join-Path $PSScriptRoot ($job + '.log')
$pdf = Join-Path $PSScriptRoot ($job + '.pdf')

function Assert-Tool([string]$Name, [string]$Hint) {
    if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
        throw "$Name was not found on PATH. $Hint"
    }
}

Assert-Tool 'pandoc' 'Install it, or open a shell where pandoc is on PATH.'
Assert-Tool 'xelatex' 'Install a TeX distribution with XeLaTeX, or open a shell where xelatex is on PATH.'

if (-not (Test-Path -LiteralPath $source)) {
    throw "Source not found: $source"
}

# A PDF open in a viewer makes XeLaTeX fail with a bare write error, which reads like a
# LaTeX problem. Say what it actually is.
if (Test-Path -LiteralPath $pdf) {
    try {
        $stream = [System.IO.File]::Open($pdf, 'Open', 'Write', 'None')
        $stream.Close()
    }
    catch {
        throw "Cannot write $pdf. Close the PDF viewer and run again."
    }
}

Push-Location $PSScriptRoot
try {
    # Figures are referenced from the repository root. If one is missing, draw all of them
    # rather than failing inside LaTeX with a message about an unloadable picture.
    $needed = Select-String -LiteralPath $source -Pattern '\]\((figures/[^)]+\.pdf)\)' -AllMatches |
        ForEach-Object { $_.Matches } |
        ForEach-Object { $_.Groups[1].Value } |
        Sort-Object -Unique
    $missing = @($needed | Where-Object { -not (Test-Path -LiteralPath (Join-Path $root $_)) })
    if ($missing.Count -gt 0) {
        Write-Host "missing figures: $($missing -join ', '); drawing them"
        Assert-Tool 'python' 'Install Python, or draw the figures with figures\make_figures.py by hand.'
        & python (Join-Path $root 'figures\make_figures.py')
        if ($LASTEXITCODE -ne 0) {
            throw 'figures\make_figures.py failed.'
        }
        $still = @($needed | Where-Object { -not (Test-Path -LiteralPath (Join-Path $root $_)) })
        if ($still.Count -gt 0) {
            throw "figures still missing after drawing: $($still -join ', ')"
        }
    }

    foreach ($extension in @('.aux', '.out', '.toc', '.lof', '.lot')) {
        $artifact = Join-Path $PSScriptRoot ($job + $extension)
        if (Test-Path -LiteralPath $artifact) {
            Remove-Item -LiteralPath $artifact -Force
        }
    }

    $styleArgs = @()
    if ($Style -eq 'arxiv') {
        $styleArgs = @('-V', 'fontsize=11pt', '-V', 'linestretch=1', '-V', 'colorlinks=true')
    }

    & pandoc $source --from markdown --to latex --standalone --number-sections @styleArgs --output $tex
    if ($LASTEXITCODE -ne 0) {
        throw "Pandoc failed with exit code $LASTEXITCODE."
    }

    for ($pass = 1; $pass -le 3; $pass++) {
        & xelatex -interaction=nonstopmode -file-line-error "-jobname=$job" (Split-Path -Leaf $tex)
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "XeLaTeX pass $pass returned $LASTEXITCODE; the log decides."
        }
    }

    $failurePatterns = @(
        'LaTeX Error:',
        'Unable to load picture',
        'File .+ not found on input line',
        'Reference .+ undefined',
        'There were undefined references',
        'Rerun to get',
        'Label\(s\) may have changed',
        'Table widths have changed',
        'Missing character'
    )
    $diagnostics = Select-String -LiteralPath $log -Pattern $failurePatterns
    if ($diagnostics) {
        $tail = Get-Content -LiteralPath $log -Tail 25
        throw ("Final XeLaTeX log contains unresolved diagnostics:`n" +
               ($diagnostics.Line -join "`n") + "`n--- tail of the log ---`n" + ($tail -join "`n"))
    }

    # An overfull line is only a failure when a reader can see it. 3 pt is under a millimetre.
    $overfull = Select-String -LiteralPath $log -Pattern 'Overfull \\hbox \(([\d.]+)pt too wide\)' -AllMatches
    $badOverfull = @($overfull | Where-Object { [double]$_.Matches[0].Groups[1].Value -gt 3 })
    if ($badOverfull.Count -gt 0) {
        throw "Final XeLaTeX log has overfull lines wider than 3 pt:`n$($badOverfull.Line -join "`n")"
    }
    if (-not (Test-Path -LiteralPath $pdf)) {
        throw "XeLaTeX did not produce $job.pdf."
    }

    $pages = ([regex]::Match((Get-Content -LiteralPath $log -Raw), 'Output written on .*?\((\d+) pages?\)')).Groups[1].Value
    Write-Host "ok: $pdf ($pages pages)"
}
finally {
    Pop-Location
}
