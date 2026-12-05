# report-final

Builds the submitted PDF from [REPORT-VI.md](../REPORT-VI.md). The Markdown is the source. Nothing in
this folder is edited by hand.

```powershell
powershell -NoProfile -File report-final\build_report.ps1
```

## What the script does

1. Deletes the stale auxiliary files: `.aux`, `.out`, `.toc`, `.lof`, `.lot`. A stale `.aux` is what
   produced the `Missing \begin{document}` error in the stored log this folder used to fail on.
2. Converts the Markdown with
   `pandoc REPORT-VI.md --from markdown --to latex --standalone --number-sections`.
3. Applies three source fixes to the generated `.tex`:
   - `lmodern` becomes optional, because the font package is missing on some machines.
   - `bookmark` becomes `hyperref` with bookmarks off, for the same reason.
   - `\makeatletter` is appended immediately before `\end{document}`. The current build does not need
     it: removing the line still gives the same PDF, checked on 5 December 2026. Treat it as inert
     until someone shows what it guards.
4. Runs XeLaTeX three times. Pandoc emits Unicode, and pdfLaTeX cannot set Vietnamese text.
5. Fails on any of these in the log: `LaTeX Error:`, `Reference ... undefined`, `There were undefined
   references`, `Rerun to get`, `Label(s) may have changed`, `Table widths have changed`. An overfull
   line fails the build only above 3 pt, because 1.995 pt is invisible and the one occurrence is a
   slash inside a book title that TeX cannot break. It also fails if no PDF appears.

Exit code 0 means all of that held.

## Page format

The format lives in the YAML block of `REPORT-VI.md`, not in this folder, so a rebuild cannot lose it:

| Key | Value | Effect |
|---|---|---|
| `geometry` | `margin=1in` | One-inch margins |
| `fontsize` | `12pt` | Body size for the APA page format |
| `mainfont` | `Times New Roman` | Serif body face |
| `linestretch` | `2` | Double spacing |
| `header-includes` | `microtype`, `emergencystretch`, `etoolbox` | Protrusion, fewer overfull lines, and single spacing inside `longtable` so tables do not double-space |

Two deviations from strict APA, both visible in the PDF: sections are numbered so the text can use
`\ref`, and there is no running head.

## Current output

38 pages, no LaTeX error, no undefined reference, no missing glyph. A build on 5 December 2026 with
pandoc 3.11 and TeX Live 2025 produced that.

## Figures

The four figures are drawn by [figures/make_figures.py](../figures/make_figures.py) and written as PDF
into `figures/`. The Markdown names them relative to the repository root, so the script puts that root
on `TEXINPUTS` before running XeLaTeX. Without that line the build used to produce a PDF with four
empty boxes and no error, which is why the log gate now also fails on `Unable to load picture` and on
`File ... not found on input line`.

`REPORT-FINAL-VI.tex`, `.aux` and `.log` are build products and are tracked. Regenerating them shows
up as a diff. That is expected. Commit them together with the PDF or not at all, so a reader can
match a PDF to the log that produced it.

## Requirements

`pandoc` and `xelatex` on `PATH`. `pdftoppm` is not needed here. The slide build uses it.

## Before submitting

The report cites 10 sources and the reference list is checked against publisher records. This script
checks that the PDF builds, not that the content is right. The claim and citation checks live in
[CLAIMS.md](../CLAIMS.md), [REFERENCES.md](../REFERENCES.md) and
[check/check_docs.py](../check/check_docs.py).
