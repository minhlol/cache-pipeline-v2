# slides

The class presentation. `talk.tex` is the source, Beamer on XeLaTeX, `talk.pdf` the output: 24 pages,
including the title, a scope page, a problem page and a solution map.

```powershell
powershell -NoProfile -File slides\build.ps1
```

`build.ps1` takes an optional `-File talk.tex`.

## What the build checks

The script refuses to call a deck good because a PDF appeared.

| Check | Why |
|---|---|
| Valid UTF-8 | A PowerShell round trip once re-encoded the whole deck, and the PDF still built. |
| No double encoding | The same accident leaves the pattern `Â` or `Ã` followed by a continuation byte. |
| Contains Vietnamese characters | A lost encoding shows up here before it shows up on a projector. |
| `Missing character` count is zero | A Vietnamese glyph that xelatex cannot set is dropped from the page. |
| No undefined control sequence | A macro the theme does not define renders as nothing or as literal text. |
| No overfull box wider or taller than 5 pt | A frame taller than the text area loses its last line under the footline, and nothing else reports it. |

It runs xelatex twice, then renders `talk-page-NN.png` with `pdftoppm` when that tool exists. The PNGs
in this folder came from that step and are the pages to eyeball before presenting.

## Building a different deck

```powershell
powershell -NoProfile -File slides\build.ps1 -File talk-v2.tex
```

The log is written next to the `.tex` and is named after it.

## Layout

| File | Job |
|---|---|
| `talk.tex` | The deck. One `\begin{frame}` per page. |
| `demo-runbook.md` | Run order, fallback if the simulator fails, and who answers which question. |
| `design-philosophy.md` | The visual rules the frames follow: type scale, colour roles, what earns a diagram. |
| `archive/talk-v1.*` | The previous deck and its source, kept for comparison. |

## Before presenting

One content item is open, and it is recorded in [PLAN.md](../PLAN.md): the frame that concludes the
correspondence experiment states the cause of the divergence. EXP-002 found the divergence, and the
cause was read from the code. No intervention has confirmed it.

The scope page, the problem page and the solution map answer the course requirements about context,
the problem statement, why only part of the product exists, and which class of mechanism answers which
bottleneck. [demo-runbook.md](demo-runbook.md) has the run order, the fallback if the simulator is not
available, and who answers which kind of question.
