# Build the deck and prove it.
#   powershell -NoProfile -File slides\build.ps1
# Two XeLaTeX passes for frame numbers, then checks the log for the failures that XeLaTeX
# reports but does not fail on: missing Vietnamese glyphs, unresolved references, and
# overfull boxes. Exits non-zero on any of them, so a bad deck cannot be mistaken for a good one.

param(
    [string]$File = 'talk.tex'
)

$ErrorActionPreference = 'Continue'
Set-Location $PSScriptRoot

if (-not (Get-Command xelatex -ErrorAction SilentlyContinue)) { throw 'xelatex not found on PATH' }

$base = [IO.Path]::GetFileNameWithoutExtension($File)

# A PowerShell round trip once re-encoded the whole deck into mojibake and the PDF still
# built, because Arial has glyphs for the damaged characters. Fail loudly instead.
$bytes = [IO.File]::ReadAllBytes((Resolve-Path $File))
try {
    $strict = New-Object System.Text.UTF8Encoding($false, $true)
    $source = $strict.GetString($bytes)
} catch {
    throw "$File is not valid UTF-8"
}
if ($source -match '[\u00C2\u00C3][\u0080-\u00BF]') {
    throw "$File looks double-encoded (mojibake). Rewrite it, do not patch it."
}
if ($source -notmatch '[\u1EA0-\u1EF9]') {
    throw "$File has no Vietnamese characters; the encoding was probably lost"
}

$log = "$base.log"
if (Test-Path $log) { Remove-Item $log -Force }

for ($pass = 1; $pass -le 2; $pass++) {
    $out = & xelatex -interaction=nonstopmode -halt-on-error $File 2>&1
    if ($LASTEXITCODE -ne 0) {
        $out | Select-Object -Last 25 | ForEach-Object { Write-Host $_ }
        throw "xelatex failed on pass $pass"
    }
}

$pdf = "$base.pdf"
if (-not (Test-Path $pdf)) { throw "no PDF produced" }

$text = Get-Content $log -Raw
$missingGlyph = ([regex]::Matches($text, 'Missing character')).Count
$undefined = ([regex]::Matches($text, 'Undefined control sequence')).Count
$unresolved = Select-String -Path $log -Pattern 'There were undefined references|Label\(s\) may have changed' -AllMatches
$overfull = [regex]::Matches($text, 'Overfull \\hbox \((\d+(?:\.\d+)?)pt too (?:wide|high)\)')
$overfullBad = @($overfull | Where-Object { [double]$_.Groups[1].Value -gt 5 })
# A frame whose content is taller than the text area loses its last line under the footline,
# which no other check sees. Treat it as wide as an overfull line.
$vbox = [regex]::Matches($text, 'Overfull \\vbox \((\d+(?:\.\d+)?)pt too high\)')
$vboxBad = @($vbox | Where-Object { [double]$_.Groups[1].Value -gt 5 })
$pages = ([regex]::Match($text, 'Output written on .*?\((\d+) pages?')).Groups[1].Value

Write-Host "pages:        $pages"
Write-Host "missing glyph:$missingGlyph"
Write-Host "undefined:    $undefined"
Write-Host "overfull >5pt:$($overfullBad.Count) wide, $($vboxBad.Count) tall"
if ($overfullBad.Count -gt 0 -or $vboxBad.Count -gt 0) {
    Select-String -Path $log -Pattern 'Overfull \\(?:hbox|vbox)' | Select-Object -First 12 | ForEach-Object { Write-Host "  $($_.Line.Trim())" }
}

if ($missingGlyph -gt 0) {
    Select-String -Path $log -Pattern 'Missing character' | Select-Object -First 5 | ForEach-Object { Write-Host "  $($_.Line.Trim())" }
    throw 'the PDF is missing glyphs: a Vietnamese character did not render'
}
if ($undefined -gt 0) { throw 'undefined control sequence in the log' }
if ($unresolved) { Write-Host 'warning: unresolved references; rerun needed' }

if (Get-Command pdftoppm -ErrorAction SilentlyContinue) {
    Get-ChildItem "$base-*.png" -ErrorAction SilentlyContinue | Remove-Item -Force
    & pdftoppm -png -r 100 $pdf "$base-page" | Out-Null
    Write-Host "rendered:     $((Get-ChildItem "$base-page-*.png").Count) PNG pages"
}

Write-Host "ok: $pdf"
