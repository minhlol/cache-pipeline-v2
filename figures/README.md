# figures

The four figures in the report. All of them are drawn by [make_figures.py](make_figures.py).

```powershell
python figures\make_figures.py
```

Writes each figure as PDF for the report and PNG for a quick look.

| File | Subject | Used in |
|---|---|---|
| `fig1_pipeline.pdf` | Five-stage datapath, two forwarding paths, hazard unit | Report §2.2 |
| `fig2_load_use.pdf` | Four-instruction schedule with one load-use stall | Report §2.3 |
| `fig3_address.pdf` | 32-bit address split for 32 KiB, 4-way, 64-byte lines | Report §2.6 |
| `fig4_mshr.pdf` | Miss path through the MSHR table, including the full-table branch | Report §2.9 |

One palette, one stroke weight and one type size live at the top of the script, so the four figures
cannot drift apart after an edit. The PDFs are vector and carry a Times-compatible sans face; the
report numbers them automatically through `\ref`, so the caption text must not repeat "Hình N.".

The build finds these files through `TEXINPUTS`, which [build_report.ps1](../report-final/build_report.ps1)
sets. Do not move them into `report-final/`.
