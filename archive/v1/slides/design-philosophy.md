# Deck visual rules

The rules every frame in `talk.tex` follows. All of them live in the preamble of that file, so this
page describes what is there rather than adding a second set of instructions.

## Ground

Every frame paints its own background before any content. Two grounds exist:

- `paper`, `#F7F5F0`, for content frames. It is warm off-white, not pure white, so a single dark mark
  reads at the back of a room.
- `ink`, `#16181D`, for the title frame and the closing frame. Those two frames invert the deck on
  purpose: they mark the start and the end, and they never carry a table.

## Colour

Four colours carry meaning and one carries structure. A colour that appears on a frame always means
the same thing on every other frame.

| Name | Value | Meaning |
|---|---|---|
| `ink` | `#16181D` | Body text and headings on the paper ground |
| `muted` | `#6E6A62` | Labels, eyebrows, footline, secondary text |
| `agree` | `#0F6B5C` | Agreement, a pass, a value that held |
| `differ` | `#A8481F` | Disagreement, a fail, a value that moved |
| `hairline` | `#CFC9BE` | Rules and the outlined fail mark |

The palette does not grow. A fifth colour would either duplicate one of these meanings or introduce
a judgement the deck has no scale for.

## Marks

Two 2.3 mm squares stand in for text wherever a verdict appears. `agree` is a filled square. `differ`
is an outlined square in `differ` at 0.6 pt. A reader who has seen one frame recognises a verdict on
the next without reading the label.

## Type

Three faces, one job each.

| Face | Used for | Sizes |
|---|---|---|
| Cambria (`\displayfont`) | Headlines and display numerals | 18.5 pt headline, 56 pt and 62 pt numerals |
| Segoe UI (`\bodyfont`, main font) | Body text, tables, labels | 10 pt base, 6.4 to 12.5 pt for labels and notes |
| Consolas (`\datafont`, 0.94 scale) | Frame numbers, addresses, signal names | 7 pt footline |

Small labels are set in uppercase with `LetterSpace` (11 on the title eyebrow, a smaller value
elsewhere). That letter spacing is what
keeps a 6.4 pt label legible. Without it the label reads as noise.

The smallest type in the deck is 6.4 pt, in the eyebrows and the footline. Nothing a reader has to
read off a projector is set that small. If a body sentence needs to shrink below 8 pt to fit, cut the
sentence instead.

## Rules

Booktabs rules carry the table structure: 0.9 pt above and below, 0.4 pt between the header and the
body. A 0.5 pt hairline sits under every frame title. No other line is drawn, and no rule is used as
decoration.

## Grid

Text margins are 15 mm on each side, set by `\setbeamersize`. The footline repeats those margins, so
the frame number lands on the same vertical line on every frame. Frame titles are built by
`\framehead`, which fixes the order: eyebrow, headline, hairline. Every frame uses it. No frame sets
its own title.

Beamer's own furniture is off: no navigation symbols, no headline, no frame title template.

## What earns a diagram

A frame gets a TikZ figure only when the point is a relation that a sentence states badly. This deck
uses TikZ for the correspondence method (a flowchart), the refill spacing (a timeline), and the two
hypothesis callouts; the four-instruction timeline and the correspondence offset per checkpoint are
tables, and the two time quantities are side-by-side text columns. A frame whose point is a number or
a comparison gets a table or a display numeral instead.
