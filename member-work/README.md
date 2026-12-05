# member-work

The four topic drafts the team wrote, before they were merged into the report. Each part is the source
for one section group of [REPORT-VI.md](../REPORT-VI.md).

| File | Owner | Section | Pages | Figures | Tables | References |
|---|---|---|---|---|---|---|
| `Part 1.pdf` | Đăng | 2, pipeline principles and hazards | 12 | 2 | 7 | 2 |
| `Part 2.docx` | Vũ Anh | 3, hazard prevention in the core | Word document | 4 | 2 | 5 |
| `Part 3.pdf` | Huy | 4, cache basics and cache pipelining | 3 | 1 | 2 | **0** |
| `Part 4.pdf` | Thái | 5, non-blocking cache, memory hazards, prefetch | 5 | 3 | 1 | 5 |

The owner of each part comes from the assignment table on the team sheet, **Tong Hop & Phan Cong**:
Part 1 Đăng, Part 2 Vũ Anh, Part 3 Huy, Part 4 Thái, Part 5 Minh. That table is the source of truth
here. Part 1 and Part 4 also print their author on the first page, and both match the table.

Part 5 belongs to Minh and has no file in this folder. It is the integration work, and its output is
[REPORT-VI.md](../REPORT-VI.md).

## What each part covers

- **Part 1, §2.1–2.10.** Five-stage pipeline with the register contents, setup and hold constraints,
  the four-instruction walkthrough, structural hazard, RAW/WAR/WAW with worked examples, the
  forwarding and load-use conditions, branch handling, exceptions and interrupts.
- **Part 2, §3.1–3.6.** Stall and the hazard detection unit, forwarding with the ForwardA/ForwardB
  table, compiler scheduling, branch prediction from static through 1-bit and 2-bit counters to BTB
  and correlating predictors, Scoreboard, Tomasulo, reorder buffer, and a cost comparison table.
- **Part 3, §4.1–4.5.** Cache organisation with the 19/7/6-bit address split for a 32 KiB, 4-way,
  64-byte-line cache, AMAT with a worked 1.4-cycle example, a three-stage pipelined access schedule,
  banking and multiporting, way prediction, victim cache, critical-word-first and early restart.
- **Part 4, §5.1–5.4.** Miss cost, hit-under-miss and miss-under-miss, MSHR merging and release,
  load/store queues, store-to-load forwarding, memory disambiguation, RVWMO with a fence example,
  and prefetching with accuracy, coverage and timeliness.

## Gaps the report still has to close

1. **Part 3 has no citations at all.** Victim cache, way prediction and AMAT are textbook results and
   need Hennessy and Patterson, plus Jouppi 1990 for the prefetch buffer and victim cache. Part 4
   already carries Jouppi in IEEE form.
2. **Part 1 and Part 2 overlap.** Both explain the hazard detection unit and the forwarding
   conditions. The report should keep one, and [ARCHITECTURE.md](../ARCHITECTURE.md) Part 2.6 gives
   the reason: forwarding belongs in one place only.
3. **Terminology drifted.** Part 1 uses "đình trệ", Part 2 uses "stall". Part 4 writes both "cache
   không chặn" and "lockup-free" in the same paragraph. Pick one word per concept before merging.
4. **Contribution ranking.** The team sheet now carries the same shares the report prints: Minh 30, Đăng 24,
   Huy 20, Thái 13, Vũ Anh 13. The two lowest shares reflect overlap with Part 1 and material outside
   the measured scope, not missing work.

Anything in a part that the report does not use is either out of scope or unverified. Check
[CLAIMS.md](../CLAIMS.md) before quoting a number from a draft.

## Figure inventory

Ten figures exist across the four parts, in four different visual styles.

| Part | Figure | Subject |
|---|---|---|
| 1 | Hình 1 | Five-stage datapath with forwarding and hazard control |
| 1 | Hình 2 | Forwarding unit and load-use detector |
| 2 | Hình 3.1 | Timing diagram, stall only (14 cycles) against forwarding (9 cycles) |
| 2 | Hình 3.2 | Datapath with the forwarding unit and hazard detection unit |
| 2 | Hình 3.3 | Two-bit saturating predictor and its misprediction count |
| 2 | Hình 3.4 | Tomasulo with rename table, CDB and reorder buffer |
| 3 | Hình 4.1 | Address split for a 32 KiB, 4-way, 64-byte-line cache |
| 4 | Hình 1 | Blocking against non-blocking service time for three requests |
| 4 | Hình 2 | Miss path through the MSHR table |
| 4 | Hình 3 | Store-to-load forwarding |

Four of them, one per part group, are the figures the checklist asks for. They need one stroke weight
and one type size before they can appear together in the report.
