# mips-report

The earlier report on the five-stage MIPS core. It is a separate deliverable with its own bibliography
and does not describe the cache controller.

| File | Job |
|---|---|
| `report.tex` | Source |
| `report.pdf` | Output |
| `refs.bib` | Bibliography, BibTeX |

Built with XeLaTeX through `latexmk`, with BibTeX for `refs.bib`. The `.aux`, `.bbl`, `.blg`, `.fdb_latexmk`, `.fls`, `.log`, `.out`, `.toc` and `.xdv` files in this folder are build products of that run.

```powershell
latexmk -xelatex report.tex
```

## Why it is here

The cache controller grew out of the same course assignment on a five-stage core, and the demo
geometry comes from it. The current project keeps the core fixed and moves the question to the memory
side, which is why `REPORT-VI.md` mentions this report but does not repeat it.

Do not cite this folder as a source for the cache work. Numbers measured on the core are not numbers
measured on the controller.
