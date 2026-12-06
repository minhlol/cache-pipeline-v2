# Deck visual rules

The rules every frame in `talk.tex` follows. All of them live in the preamble of that file, so this
page describes what is there rather than adding a second set of instructions.

The direction is **ink on paper**: one colour, one hairline, one type pairing. Every element that
does not carry information has been removed.

## Ground

Every frame paints its own background before content. There is one ground, `paper` `#FBFAF7`, a warm
off-white. The title frame is the single inversion: an `ink` `#141414` ground with paper text. It
marks the start of the deck and carries no table.

## Colour

Three tints and one hairline. A colour is never decoration.

| Name | Value | Meaning |
|---|---|---|
| `ink` | `#141414` | Body, headings, the filled verdict mark |
| `muted` | `#6B665C` | Chapter label, page number, captions, the hollow mark |
| `hairline` | `#DAD5CB` | The single rule under each title |

There is no colour pair for pass and fail. A verdict is carried by shape: a filled `ink` square means
agreement, an outlined `muted` square means disagreement. Shape survives printing and colour-blind
viewing, and it keeps the palette to one hue.

## Type

Two faces, one job each, at a fixed floor: content is 12 pt or more.

| Face | Used for | Sizes |
|---|---|---|
| Cambria (`\displayfont`) | Headlines and title | 18 pt headline, 28 pt title |
| Segoe UI (main font) | Body prose, tables, data labels | at least 12 pt |
| Consolas (`\setmonofont`) | Inline code and signal names | inherited body size |

The chapter label is 9 pt `muted` in sentence case, with no letter spacing. The page number is 9 pt
`muted` in the bottom-right margin. Both are chrome, not content.

Each frame is a talk-essay: 2--3 sentences, at most 40 words, plus one functional figure where the
point is a relation. If the prose does not fit at 12 pt, cut a sentence or move the detail to the
speaker notes. Do not shrink the type.

## Chrome

A content frame carries three things and nothing else: a chapter label, a headline, and one hairline.
There is no running title, no navigation, no rule above the footline, no frame ornament. The footer
is a single page number.

## Tables

Booktabs rules only: 0.9 pt above and below, 0.4 pt under the header. No vertical rules. A table
appears only where the numbers are the point; a comparison that reads as a sentence stays prose.

## Grid

Text margins are 15 mm on each side. Frame titles are built by `\framehead`, which fixes the order:
chapter label, headline, hairline. Every frame uses it, and no frame sets its own title.

## What earns a diagram

A frame gets a figure only when the point is a relation that a sentence states badly. The four report
figures and the three result charts are the only artwork. A frame whose point is a number or a
comparison gets a table instead. The charts are drawn in the same two tints, with no accent colour.
