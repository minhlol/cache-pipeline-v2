# report-final

Builds the submitted PDF from [REPORT-VI.md](../REPORT-VI.md). The Markdown is the source. Nothing in
this folder is edited by hand.

```powershell
powershell -NoProfile -File report-final\build_report.ps1
```

## What the script does

1. Deletes the stale auxiliary files: `.aux`, `.out`, `.toc`, `.lof`, `.lot`. A stale `.aux` is what
   produced the `Missing \begin{document}` error this folder used to fail on.
2. Converts the Markdown with
   `pandoc REPORT-VI.md --from markdown --to latex --standalone --number-sections`.
3. Applies three source fixes to the generated `.tex`:
   - `lmodern` becomes optional, because the font package is missing on some machines.
   - `bookmark` becomes `hyperref` with bookmarks off, for the same reason.
   - `\makeatletter` is appended immediately before `\end{document}`. The current build does not need
     it: removing the line still gives the same 19-page PDF, checked on 5 December 2026. Treat it as
     inert until someone shows what it guards.
4. Runs XeLaTeX three times. Pandoc emits Unicode, and pdfLaTeX cannot set Vietnamese text.
5. Fails on any of these in the log: `LaTeX Error:`, `Reference ... undefined`, `There were undefined
   references`, `Overfull \hbox`, `Rerun to get`, `Label(s) may have changed`, `Table widths have
   changed`. It also fails if no PDF appears.

Exit code 0 means all of that held.

## Current output

19 pages, no LaTeX error, no undefined reference, no missing glyph. A build on 5 December 2026 with
pandoc 3.11 and TeX Live 2025 produced that.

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
