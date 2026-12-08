# report-final

Builds the submitted PDF from [../REPORT-VI.md](../REPORT-VI.md). The Markdown is the source of
truth; `scripts/build_report.py` regenerates it from `results/verified/` during `python run.py all`,
so edit the script, not the generated file, when a number or paragraph must change.

```powershell
powershell -NoProfile -File report-final\build_report.ps1
powershell -NoProfile -File report-final\build_report.ps1 -Style apa
```

The default is the **arXiv format**, and it writes the submission `REPORT-FINAL-VI.pdf`: 11 pt,
single spacing, coloured links, 1 inch margins (A4). `-Style apa` writes the alternate
`REPORT-FINAL-VI-APA.pdf` at 12 pt with double line spacing and black links, for a course that
asks for APA page format. The plain name always holds the submitted style, so the two never
overwrite each other.

## What the script does

1. Finds the figure references in the Markdown and draws any missing one with
   [../figures/make_current_figures.py](../figures/make_current_figures.py).
2. Deletes stale `.aux`, `.out`, `.toc`, `.lof`, `.lot` for the job it is about to build.
3. Converts with `pandoc --shift-heading-level-by=-1 --toc`. The source already carries its own
   section numbers, so pandoc must not add a second set; the single `#` heading becomes the title.
4. Rewrites 40- and 64-character hashes from `\texttt` to `\path`, so a single unbreakable token
   cannot overrun the measure.
5. Runs XeLaTeX three times, then fails on any of: `LaTeX Error:`, `Unable to load picture`,
   `File ... not found`, `Reference ... undefined`, `There were undefined references`,
   `Rerun to get`, `Label(s) may have changed`, `Table widths have changed`, `Missing character`,
   or an overfull line wider than 3 pt. The build also fails when no PDF appears.

Exit code 0 means every check above held.

## Typography decisions

- `mainfont=Times New Roman` with `lang=vi`: Vietnamese must be set by a face that has the glyphs,
  which rules out pdflatex and the default Computer Modern.
- `monofont=Consolas` at `Scale=0.78`: hashes and long identifiers are single unbreakable tokens.
- `longtable` runs at `\scriptsize` with `tabcolsep=2pt`: the cache table has eight numeric
  columns and does not fit at body size.
- `\graphicspath{{../}}`: figures are referenced from the repository root, so the `.tex` inside
  this folder still resolves them.

## Current output

Both styles build with no LaTeX error, no undefined reference, no missing glyph and no overfull
line above 3 pt. The arXiv build is 9 pages and the APA build 16, which is short because this is a
product report, not the archived theory report; that one is preserved in
[../archive/v1/report-final/](../archive/v1/report-final/).

Only `REPORT-FINAL-VI.pdf` (arXiv), this readme and the build script belong in version control. The
`.tex`, `.aux`, `.log` and `.toc` are ignored, and the APA PDF is regenerated on demand.
