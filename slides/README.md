# slides

The class presentation. `talk.tex` is the source, written for Beamer and built with XeLaTeX.
`talk.pdf` is the output: 24 pages, including a title page, a scope page, a problem page and a
solution map.

```powershell
powershell -NoProfile -File slides\build.ps1
```

`build.ps1` takes an optional `-File talk.tex`.

## What the build checks

The script does not call a deck good just because a PDF appeared.

| Check | Why |
|---|---|
| Valid UTF-8 | A PowerShell round trip once re-encoded the whole deck, and the PDF still built. |
| No double encoding | The same accident leaves `Â` or `Ã` followed by a continuation byte. |
| Contains Vietnamese characters | A lost encoding shows up here before it shows up on a projector. |
| `Missing character` count is zero | XeLaTeX drops a Vietnamese glyph it cannot set, and the page looks merely odd. |
| No undefined control sequence | A macro the theme does not define renders as nothing or as literal text. |
| No overfull box wider or taller than 5 pt | A frame taller than the text area loses its last line under the footline, and nothing else reports it. |

The build runs XeLaTeX twice. It then renders `talk-page-NN.png` with `pdftoppm` when that tool is
available. The PNGs in this folder come from that step and are the pages to check before you
present.

## Building a different deck

```powershell
powershell -NoProfile -File slides\build.ps1 -File talk-v2.tex
```

The log is written next to the `.tex` and is named after it.

## Layout

| File | Job |
|---|---|
| `talk.tex` | The deck. One `\begin{frame}` per page. |
| `demo-runbook.md` | Run order, the fallback if the simulator fails, and who answers each kind of question. |
| `design-philosophy.md` | The visual rules the frames follow: type scale, colour roles, what earns a diagram. |
| `archive/talk-v1.*` | The previous deck and its source, kept for comparison. |

## Before presenting

One content item is open, and [PLAN.md](../PLAN.md) records it. The frame that closes the
correspondence experiment states a cause for the divergence. EXP-002 found the divergence, and the
cause was read from the code. No intervention has confirmed it.

The scope page, the problem page and the solution map answer the course requirements about context,
the problem statement, why only part of the product exists, and which class of mechanism answers
which bottleneck. [demo-runbook.md](demo-runbook.md) holds the run order, the fallback if the
simulator is unavailable, and who answers each kind of question.
