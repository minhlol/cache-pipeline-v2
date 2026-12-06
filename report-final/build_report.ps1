# Build the submitted PDF from ../REPORT-VI.md.
#   powershell -NoProfile -File report-final\build_report.ps1
#   powershell -NoProfile -File report-final\build_report.ps1 -Style apa
# Exit code 0 means every gate passed and the PDF exists.
#
# arxiv: 11 pt, single spacing, coloured links. The submitted format.
# apa:   12 pt, 1.5 line spacing, black links. The alternate, for a course that asks
#        for APA page format.

param(
    [ValidateSet('arxiv', 'apa')]
    [string]$Style = 'arxiv'
)

$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$source = Join-Path $root 'REPORT-VI.md'
# The submitted PDF keeps the plain name, whichever style builds it. The non-default
# style carries its own suffix so the two never overwrite each other.
$job = if ($Style -eq 'apa') { 'REPORT-FINAL-VI-APA' } else { 'REPORT-FINAL-VI' }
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

if (-not (Test-Path -LiteralPath $source)) { throw "Source not found: $source" }

# A PDF carries a creation date, so two builds of the same text differ byte for byte. Pin the
# date to the verification timestamp the report already publishes; the frozen PDF then rebuilds
# identically. TeX honours SOURCE_DATE_EPOCH; without a date in the source, leave it unset.
$sourceText = [IO.File]::ReadAllText($source, [Text.Encoding]::UTF8)
$stamp = [regex]::Match($sourceText, 'Th\u1eddi \u0111i\u1ec3m ki\u1ec3m ch\u1ee9ng \(UTC\): `([^`]+)`')
if ($stamp.Success) {
    $utc = [DateTimeOffset]::Parse($stamp.Groups[1].Value).UtcDateTime
    $env:SOURCE_DATE_EPOCH = [int64](($utc - [datetime]'1970-01-01').TotalSeconds).ToString()
    Write-Host "SOURCE_DATE_EPOCH=$env:SOURCE_DATE_EPOCH (from verified_at)"
}

# A PDF open in a viewer makes XeLaTeX fail with a bare write error, which reads like a
# LaTeX problem. Say what it actually is.
if (Test-Path -LiteralPath $pdf) {
    try {
        $stream = [System.IO.File]::Open($pdf, 'Open', 'Write', 'None')
        $stream.Close()
    }
    catch { throw "Cannot write $pdf. Close the PDF viewer and run again." }
}

Push-Location $PSScriptRoot
try {
    # Figures are referenced relative to the repository root. Draw any that are missing so
    # LaTeX does not fail later with an unloadable picture.
    $needed = Select-String -LiteralPath $source -Pattern '\]\((figures/[^)]+\.pdf)\)' -AllMatches |
        ForEach-Object { $_.Matches } |
        ForEach-Object { $_.Groups[1].Value } |
        Sort-Object -Unique
    $missing = @($needed | Where-Object { -not (Test-Path -LiteralPath (Join-Path $root $_)) })
    if ($missing.Count -gt 0) {
        Write-Host "missing figures: $($missing -join ', '); drawing them"
        Assert-Tool 'python' 'Install Python, or draw the figures by hand.'
        & python (Join-Path $root 'figures\make_current_figures.py')
        if ($LASTEXITCODE -ne 0) { throw 'figures\make_current_figures.py failed.' }
        $still = @($needed | Where-Object { -not (Test-Path -LiteralPath (Join-Path $root $_)) })
        if ($still.Count -gt 0) { throw "figures still missing after drawing: $($still -join ', ')" }
    }

    foreach ($extension in @('.aux', '.out', '.toc', '.lof', '.lot')) {
        $artifact = Join-Path $PSScriptRoot ($job + $extension)
        if (Test-Path -LiteralPath $artifact) { Remove-Item -LiteralPath $artifact -Force }
    }

    # 40- and 64-character hashes are single unbreakable monospace tokens, so the mono face
    # is set a step smaller and the measure a little wider.
    $styleArgs = @(
        '-V', 'papersize=a4',
        '-V', 'geometry:margin=2.54cm',
        '-V', 'mainfont=Times New Roman',
        '-V', 'monofont=Consolas',
        '-V', 'monofontoptions=Scale=0.78',
        '-V', 'lang=vi'
    )
    if ($Style -eq 'apa') {
        $styleArgs += @('-V', 'fontsize=12pt', '-V', 'linestretch=1.5')
    }
    else {
        $styleArgs += @('-V', 'fontsize=11pt', '-V', 'linestretch=1', '-V', 'colorlinks=true')
    }

    # Tables carry eight numeric columns; at 12 pt they overrun the measure, so set them a
    # step smaller. emergencystretch absorbs the long Vietnamese compounds in prose.
    $header = @'
\usepackage{booktabs}
\usepackage{etoolbox}
\usepackage{microtype}
\usepackage{xurl}
\graphicspath{{../}}
\setlength{\emergencystretch}{5em}
\AtBeginEnvironment{longtable}{\scriptsize\setlength{\tabcolsep}{2pt}}
'@
    # The source carries its own section numbers ("## 1. Mục tiêu"), so pandoc must not add
    # a second set. The single H1 becomes the document title and the H2s become sections.
    & pandoc $source --from markdown --to latex --standalone `
        --shift-heading-level-by=-1 `
        --toc --toc-depth=2 `
        --top-level-division=section `
        -V ("header-includes=" + $header) `
        @styleArgs --output $tex
    if ($LASTEXITCODE -ne 0) { throw "Pandoc failed with exit code $LASTEXITCODE." }

    # A 40- or 64-character hash is one unbreakable monospace token and overruns the measure.
    # \path (from xurl) breaks it at any character; hex has no escapes, so the rewrite is safe.
    # Explicit UTF-8 on both ends: PowerShell 5.1 would otherwise read the file as ANSI and
    # write it back as BOM-prefixed UTF-8, which mangles every Vietnamese character.
    $generated = [IO.File]::ReadAllText($tex, [Text.Encoding]::UTF8)
    $generated = [regex]::Replace($generated, '\\texttt\{([0-9a-f]{40,64})\}', '\path{$1}')
    [IO.File]::WriteAllText($tex, $generated, (New-Object Text.UTF8Encoding($false)))

    for ($pass = 1; $pass -le 3; $pass++) {
        & xelatex -interaction=nonstopmode -file-line-error "-jobname=$job" (Split-Path -Leaf $tex)
        if ($LASTEXITCODE -ne 0) { Write-Warning "XeLaTeX pass $pass returned $LASTEXITCODE; the log decides." }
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
    if (-not (Test-Path -LiteralPath $pdf)) { throw "XeLaTeX did not produce $job.pdf." }

    $pages = ([regex]::Match((Get-Content -LiteralPath $log -Raw), 'Output written on .*?\((\d+) pages?\)')).Groups[1].Value
    Write-Host "ok: $pdf ($pages pages)"
}
finally { Pop-Location }
