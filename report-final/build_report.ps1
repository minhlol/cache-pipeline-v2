$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$source = Join-Path $root 'REPORT-VI.md'
$tex = Join-Path $PSScriptRoot 'REPORT-FINAL-VI.tex'
$utf8NoBom = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false

Push-Location $PSScriptRoot
try {
    foreach ($extension in @('.aux', '.out', '.toc', '.lof', '.lot')) {
        $artifact = Join-Path $PSScriptRoot ('REPORT-FINAL-VI' + $extension)
        if (Test-Path -LiteralPath $artifact) {
            Remove-Item -LiteralPath $artifact -Force
        }
    }

    & pandoc $source --from markdown --to latex --standalone --number-sections --output $tex
    if ($LASTEXITCODE -ne 0) {
        throw "Pandoc failed with exit code $LASTEXITCODE."
    }

    $content = [System.IO.File]::ReadAllText($tex)
    $content = $content.Replace(
        '\usepackage{lmodern}',
        '\IfFileExists{lmodern.sty}{\usepackage{lmodern}}{}'
    )
    $content = $content.Replace(
        '\usepackage{bookmark}',
        '\usepackage[bookmarks=false]{hyperref}'
    )
    $content = $content.Replace(
        '\end{document}',
        '\makeatletter' + [Environment]::NewLine + '\end{document}'
    )
    [System.IO.File]::WriteAllText($tex, $content, $utf8NoBom)

    for ($pass = 1; $pass -le 3; $pass++) {
        & xelatex -interaction=nonstopmode -file-line-error 'REPORT-FINAL-VI.tex'
        $exitCode = $LASTEXITCODE
        if ($exitCode -ne 0) {
            Write-Warning "XeLaTeX pass $pass returned $exitCode; validating the final output after reruns."
        }
    }

    $log = Join-Path $PSScriptRoot 'REPORT-FINAL-VI.log'
    $pdf = Join-Path $PSScriptRoot 'REPORT-FINAL-VI.pdf'
    $failurePatterns = @(
        'LaTeX Error:',
        'Reference .+ undefined',
        'There were undefined references',
        'Overfull \\hbox',
        'Rerun to get',
        'Label\(s\) may have changed',
        'Table widths have changed'
    )
    $diagnostics = Select-String -LiteralPath $log -Pattern $failurePatterns
    if ($diagnostics) {
        throw "Final XeLaTeX log contains unresolved diagnostics:`n$($diagnostics.Line -join "`n")"
    }
    if (-not (Test-Path -LiteralPath $pdf)) {
        throw 'XeLaTeX did not produce REPORT-FINAL-VI.pdf.'
    }
}
finally {
    Pop-Location
}
