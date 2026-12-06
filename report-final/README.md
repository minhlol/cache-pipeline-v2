# report-final

This folder builds the submitted PDF from [REPORT-VI.md](../REPORT-VI.md). The Markdown is the
source. The only files here you edit by hand are the build script and this readme.

```powershell
powershell -NoProfile -File report-final\build_report.ps1
powershell -NoProfile -File report-final\build_report.ps1 -Style arxiv
```

`-Style apa` is the default and writes `REPORT-FINAL-VI.pdf` at 12 pt, double spaced, with one-inch
margins and black links. That is the submitted build, because the course guide asks for APA page
format. `-Style arxiv` writes `REPORT-FINAL-VI-ARXIV.pdf` at 11 pt, single spaced, with coloured
links, for reading on screen.

The two styles run as separate XeLaTeX jobs, selected by `-jobname`. Each keeps its own `.tex`,
`.aux`, `.log` and `.toc`, so a later build of one style cannot overwrite the other style's PDF.

`REPORT-FINAL-VI.pdf` is the submission. `REPORT-FINAL-VI-ARXIV.pdf` is the same text laid out for a
screen. It is not a second report, and the two are never both submitted.

## What the script does

1. Deletes the stale auxiliary files: `.aux`, `.out`, `.toc`, `.lof` and `.lot`. A stale `.aux` is
   what once produced the `Missing \begin{document}` error in the log this folder used to fail on.
2. Converts the Markdown with
   `pandoc REPORT-VI.md --from markdown --to latex --standalone --number-sections`. With
   `-Style arxiv` it also passes `-V fontsize=11pt`, `-V linestretch=1` and `-V colorlinks=true`.
3. Runs XeLaTeX three times on `REPORT-FINAL-VI.tex` or `REPORT-FINAL-VI-ARXIV.tex`, with a matching
   `-jobname`. Pandoc emits Unicode, and pdfLaTeX cannot set Vietnamese text. The generated `.tex` is
   passed through unchanged. An earlier version patched three pandoc lines, `lmodern`, `bookmark` and
   `\makeatletter`. All three came out on 5 December 2026 after each patch proved inert or a no-op,
   and the PDF was identical without them.
4. Fails on any of these in the log: `LaTeX Error:`, `Unable to load picture`, `File ... not found`,
   `Reference ... undefined`, `There were undefined references`, `Rerun to get`, `Label(s) may have
   changed`, `Table widths have changed`, `Missing character`. The last one matters because a font
   without the glyph drops the character from the PDF and prints one warning. An overfull line fails
   the build only above 3 pt, which is under a millimetre, because a smaller overhang is invisible.
   The build also fails if no PDF appears.

Exit code 0 means every check above held.

## Page format

The format lives in the YAML block of `REPORT-VI.md`, not in this folder, so a rebuild cannot lose it.

| Key | Value | Effect |
|---|---|---|
| `geometry` | `margin=1in` | One-inch margins |
| `fontsize` | `12pt` | Body size the course guide expects |
| `mainfont` | `Times New Roman` | Serif body face |
| `linestretch` | `2` | Double spacing, which gives 56 pages instead of 34 |
| `colorlinks` | `false` | Black links, per APA. `-Style arxiv` turns colour back on. |
| `papersize` | default | US Letter. A4 was tried and reverted, because the narrower measure pushes one reference line 7 pt past the margin. |
| `toc` | `true`, depth 2 | Table of contents for chapters and sections |
| `header-includes` | `microtype`, `emergencystretch`, `etoolbox`, `xurl`, `graphicspath` | Protrusion, fewer overfull lines, single spacing inside `longtable`, URLs that break at any character, and figure paths that resolve from this folder |

The course guide asks for APA page format, so the APA values are the defaults in the YAML. The plain
command produces the submission, and `-Style arxiv` overrides three values for on-screen reading.
Both builds come from one source file.

Both builds deviate from strict APA in two visible ways. Sections are numbered so the text can use
`\ref`, and there is no running head. The paper size is US Letter, which APA accepts.

## Current output

The default build gives 56 pages and `-Style arxiv` gives 34, with no LaTeX error, no undefined
reference, no missing glyph, and no overfull line above 3 pt. A build on 5 December 2026 with pandoc
3.11 and TeX Live 2025 produced both.

Two glyphs are spelled in ASCII inside code blocks. `≈` and `≤` are absent from the monospace face
XeLaTeX picks for fenced code, so those blocks write `~=` and `<=`. Prose and table cells are set in
Times New Roman, which has both.

Both builds print `ignored error: Infinite glue shrinkage found in box` at a handful of
`\end{longtable}` groups. TeX recovers, the rows are intact, and the build passes, so the message is
noise. It comes from the `\small` and `\singlespacing` wrapper that `header-includes` puts around
each table.

## Figures

[figures/make_figures.py](../figures/make_figures.py) draws the four figures as PDF into `figures/`.
The Markdown names them relative to the repository root, but the `.tex` lives in `report-final/`.
The YAML therefore adds `\graphicspath{{../}{../figures/}}`, and the generated file resolves its own
figures.

That matters because it lets each `.tex` compile on its own. You can open it in an editor, run
`xelatex REPORT-FINAL-VI.tex` in this folder, or hand it to a teammate, all without the build script
and without setting `TEXINPUTS`. Before the `\graphicspath` line existed, the build worked only
because it exported `TEXINPUTS`, while the `.tex` on its own produced four empty boxes and no error.
The log gate now also fails on `Unable to load picture` and on `File ... not found on input line`.

## What is in this folder

Three files are in version control: the build script, this readme, and `REPORT-FINAL-VI.pdf`, the
submission. `REPORT-FINAL-VI-ARXIV.pdf` is generated by `-Style arxiv` and is not tracked. The
`.tex`, `.aux`, `.log` and `.toc` that XeLaTeX writes are listed in the repository `.gitignore`, one
set per style, and are deleted after a run. Each comes back from the build command in about a minute,
so a stale copy in git would only ever be a diff to review.

Run the build when you need the `.tex` on its own, for example to submit source or to compile in
Overleaf. It compiles where it sits, with no other setup.

## Editing in VS Code

`.vscode/settings.json` pins LaTeX Workshop to XeLaTeX with three passes. The extension's default
recipe is `latexmk`, which runs pdfLaTeX on Windows and reports three kinds of error that the real
build does not have:

- `Unicode character − (U+2212)`, `λ`, `≤` — pdfLaTeX rejects them; the document uses them in prose.
- `pdftex.def: File figures/... not found` — only the xetex driver follows `\graphicspath`, which is
  how the figures resolve from `../figures`.
- `Cannot find reference ...` — the pdfLaTeX pass stops before writing a usable `.aux`, so every
  `\ref` looks undefined even though the labels exist.

The Problems panel keeps those stale entries until the next build. Open the folder and build once
(`Ctrl+Alt+B`) to replace them with the real, clean log.

## Requirements

`pandoc` and `xelatex` on `PATH`. `pdftoppm` is not needed here, because the slide build uses it.

## Before submitting

The report cites 19 sources. This script checks that the PDF builds, not that the content is right.
The claim and citation checks live in [CLAIMS.md](../CLAIMS.md), [REFERENCES.md](../REFERENCES.md)
and [check/check_docs.py](../check/check_docs.py). The open defects are in
[KNOWN-DEFECTS.md](../KNOWN-DEFECTS.md).
