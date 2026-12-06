# deck-60f — archived presentation deck

A 60-frame talk-essay deck built for milestone M1 of the **previous** generation of this project,
when the evidence was the Python cycle model plus the `cache_pipeline` / `cache_top` RTL. It is kept
for traceability, not as a description of the current product.

- `talk.tex` — 60 frames, Vietnamese speaker notes on every frame, body content at 12 pt or more.
- `make_charts.py` — the three result charts in `figures/`, read from that generation's
  `results/*.json`.
- `talk-page-01.png` … `talk-page-60.png` — rendered pages.
- `figures/` — the three result charts plus the four report figures, so the deck builds
  from this folder on its own: `powershell -NoProfile -File build.ps1`.
- `archive/talk-v2-24f.tex` — the 24-frame deck this one replaced.
- `DECK-README.md`, `design-philosophy.md`, `demo-runbook.md` — the notes that shipped with it.

Do not quote a number from this deck against the current product. Every measured value here comes
from the earlier model and the earlier RTL; the current numbers, with a source hash, live in
`results/verified/` and are described in the top-level `REPORT-VI.md`.
