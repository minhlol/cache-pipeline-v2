> Các hình trong thư mục này thuộc báo cáo lý thuyết trước khi hoàn thiện code. Kiến trúc hiện hành được mô tả trong `docs/GIAO_THUC_VA_KIEN_TRUC.md`; không dùng hình cũ để khẳng định đường dữ liệu/store của bản mới.

# figures

The four figures in the report. All of them are drawn by [make_figures.py](make_figures.py).

```powershell
python figures\make_figures.py
```

Writes each figure as PDF for the report and PNG for a quick look.

| File | Subject | Used in |
|---|---|---|
| `fig1_pipeline.pdf` | Five-stage datapath, two forwarding paths, hazard unit | Report 2.1 |
| `fig2_load_use.pdf` | Four-instruction schedule with one load-use stall | Report 2.3 |
| `fig3_address.pdf` | 32-bit address split for 32 KiB, 4-way, 64-byte lines | Report 2.5 |
| `fig4_mshr.pdf` | Miss path through the MSHR table, including the full-table branch | Report 3.2 |

One palette, one stroke weight and one type size live at the top of the script, so the four figures
cannot drift apart after an edit. The PDFs are vector and carry a DejaVu Sans face. The
report numbers them automatically through `\ref`, so the caption text must not repeat "Hình N.".

The build finds these files through `\graphicspath{{../}{../figures/}}` in the YAML block of
`REPORT-VI.md`, which is why they stay in this folder and do not move into `report-final/`.
