# member-work

The four topic drafts the team wrote before the merge into the report.

| File | Owner | Feeds | Pages | Figures | Tables | References |
|---|---|---|---|---|---|---|
| `Part 1.pdf` | Đăng | 2.1 to 2.4, pipeline principles and hazards | 12 | 2 | 7 | 2 |
| `Part 2.docx` | Vũ Anh | 2.2 to 2.4, hazard prevention in the core | Word document | 4 | 2 | 5 |
| `Part 3.pdf` | Huy | 2.5 to 2.10, cache basics and cache pipelining | 3 | 1 | 2 | **0** |
| `Part 4.pdf` | Thái | 2.8 to 2.10 and 3.1 to 3.4, non-blocking cache and memory hazards | 5 | 3 | 1 | 5 |

The owner of each part comes from the assignment table on the team sheet, **Tong Hop & Phan Cong**:
Part 1 Đăng, Part 2 Vũ Anh, Part 3 Huy, Part 4 Thái, Part 5 Minh. That table is the source of truth
here. Part 1 and Part 4 also print their author on the first page, and both match the table.

Part 5 belongs to Minh and has no file in this folder. It is the integration work, and its output is
[REPORT-VI.md](../REPORT-VI.md).

## What each part covers

- **Part 1.** Five-stage pipeline with the register contents, setup and hold constraints, the
  four-instruction walkthrough, structural hazard, RAW, WAR and WAW with worked examples, the
  forwarding and load-use conditions, branch handling, exceptions and interrupts.
- **Part 2.** Stall and the hazard detection unit, forwarding with the ForwardA and ForwardB table,
  compiler scheduling, branch prediction from static through 1-bit and 2-bit counters to BTB and
  correlating predictors, Scoreboard, Tomasulo, reorder buffer, and a cost comparison table.
- **Part 3.** Cache organisation with the 19, 7 and 6-bit address split for a 32 KiB, 4-way,
  64-byte-line cache, AMAT with a worked 1.4-cycle example, a three-stage pipelined access schedule,
  banking and multiporting, way prediction, victim cache, critical-word-first and early restart.
- **Part 4.** Miss cost, hit-under-miss and miss-under-miss, MSHR merging and release, load and
  store queues, store-to-load forwarding, memory disambiguation, RVWMO with a fence example, and
  prefetching with accuracy, coverage and timeliness.

## What the merge closed

1. **Part 3 had no citations.** The report now cites Patterson and Hennessy for the cache and AMAT
   material, and Jouppi for the victim cache and prefetch buffer.
2. **Part 1 and Part 2 duplicated the hazard unit and the forwarding conditions.** The report keeps
   one version, in 2.2 and 2.3. Part 2's Scoreboard, Tomasulo and reorder buffer material is named in
   2.4 but not carried, because the report has no out-of-order implementation.
3. **Terminology had drifted.** Part 1 wrote "đình trệ" and Part 2 wrote "stall" for the same event.
   The report uses "stall" throughout, "chuyển tiếp" for forwarding, and "cache không chặn" for
   non-blocking.

## What is still open

Nothing in these drafts is waiting on an edit. The report is the merged artefact, and anything in a
part that the report does not use is either out of scope or unverified. Check
[CLAIMS.md](../CLAIMS.md) before quoting a number from a draft.

## Figure inventory

Ten figures exist across the four parts, in four different visual styles.

| Part | Figure | Subject |
|---|---|---|
| 1 | Hình 1 | Five-stage datapath with forwarding and hazard control |
| 1 | Hình 2 | Forwarding unit and load-use detector |
| 2 | Hình 3.1 | Timing diagram, stall only at 14 cycles against forwarding at 9 |
| 2 | Hình 3.2 | Datapath with the forwarding unit and hazard detection unit |
| 2 | Hình 3.3 | Two-bit saturating predictor and its misprediction count |
| 2 | Hình 3.4 | Tomasulo with rename table, CDB and reorder buffer |
| 3 | Hình 4.1 | Address split for a 32 KiB, 4-way, 64-byte-line cache |
| 4 | Hình 1 | Blocking against non-blocking service time for three requests |
| 4 | Hình 2 | Miss path through the MSHR table |
| 4 | Hình 3 | Store-to-load forwarding |

None of these ten appears in the report. The report draws its own four figures from one palette, one
stroke weight and one type size, in [figures/](../figures/). That was the cheaper way to get a
consistent set than to restyle ten drawings made by four people.
