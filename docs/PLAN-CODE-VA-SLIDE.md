# Plan. Build the code and the slides for the completed report

Source of truth: `d:\Downloads\bao-cao-cache-pipeline-hoan-chinh.pdf` (44 pages, Vietnamese, 9 chapters, appendices A to D). Its Appendix A names the package it says is missing.

## What changes

One new self-contained package at `cache-pipeline/`, built so every claim in the PDF has a command that produced it, plus a Beamer slide deck in Vietnamese built from the package's own artifacts.

Nothing is deleted. The existing tree (`rtl/`, `scripts/`, `report-final/`, `model/`) stays until the new package passes, then a separate PR removes what the PDF no longer references. That PR is review gated.

Package layout, taken from PDF A.1 with two tool substitutions noted below.

```
cache-pipeline/
  run.ps1                 orchestrator: lint | demo | traces | model | mutation | numbers | all
  README.md               tool versions, geometry, counters, exit codes
  rtl/cache_config.svh    SETS WAYS LINE_WORDS MSHRS BANKS WAITERS REPLAY_DEPTH SB_DEPTH RSPQ_DEPTH
  rtl/cache_pipeline.sv   lookup stages, tag/data/valid-bitmap/dirty arrays, byte-masked write
  rtl/mshr_controller.sv  entry alloc, merge, waiter list, burst release rule
  rtl/bank_arbiter.sv     round-robin grant, busy mask, one port per bank per cycle
  rtl/replay_queue.sv     FIFO, count, full, simultaneous push/pop, wrap-around
  rtl/store_buffer.sv     entry age, byte forwarding, drain, squash
  rtl/cache_top.sv        integration, response queue, backpressure, eviction
  model/cache_model.py    C0..C7, eight traces, counters, MSHR and bank sweeps
  model/export_trace.py   same traces() function, writes traces/*.txt
  demo/tb_cache_top.sv    demos A..G, scoreboard, BREAK_DATA, trace mode, CSV dump
  verify/check_numbers.py reads artifacts only, refuses stale results
  verify/mutation.py      four injected bugs, asserts each is caught
  traces/                 generated, one file per trace
  results/                model/, rtl/, mutation.md, NUMBERS.md
  slides/slides.tex       Beamer, Vietnamese
  slides/figures/*.py     figures generated from results/, never drawn by hand
```

## Acceptance rule

Structural invariants must match the PDF exactly, because they follow from the design and not from timing.

| Invariant | PDF value | Where checked |
| --- | --- | --- |
| Responses per 256 requests, every trace | 256, zero duplicate, zero lost | PDF Table 24, RTL trace run |
| hot-word memory requests | 1 | PDF Table 24 |
| sequential memory requests | 16 | PDF Table 24 |
| line-burst, same-bank, store-load memory requests | 64 | PDF Table 24 |
| mshr-sat memory requests | 256 | PDF Table 24 |
| random distinct lines | 255 | PDF Table 24 |
| reuse requests, memory requests, hits | 1024, 828, 196 | PDF chapter 7.7 |
| demo A..G total responses, memory requests | 24, 14 | PDF Table 14 |
| MSHR entries, geometry, line | 4; 128 set x 4 way x 16 word | PDF chapter 6 |

Cycle counts in PDF Tables 18 to 26 stay unreproducible. A new implementation will not land on 277, 562 or 1375. The package measures its own cycle counts, `results/NUMBERS.md` lists each PDF number beside the fresh number, and the slides quote only the fresh numbers. Any slide that needs the PDF number says so in the frame footer.

## Toolchain decisions

Three facts about this machine decided the build. Verilator, Yosys and make are absent. Icarus Verilog 14.0, Python 3.14, MinGW g++, TeX Live 2025 are present. `yowasp-yosys` 0.71.0 installs and its version equals the Yosys 0.71 the PDF cites.

| PDF Appendix A | This package | Reason |
| --- | --- | --- |
| Verilator C++ testbench `tb_cache_top.cpp` | Icarus SystemVerilog testbench `tb_cache_top.sv` | no Verilator on Windows, iverilog already drives this repo's suites |
| `yowasp-yosys` structural check | same, installed from pip | version matches the report |
| `bash demo/run.sh` | `powershell run.ps1 demo` | shell present on the target machine |

Delta recorded in `cache-pipeline/README.md` so the appendix and the package do not contradict.

## Dependency graph

Wave A runs six workers at once. Each owns files no other worker touches.

```
P0 scaffold (me)
 |- P1 cache_pipeline.sv        W1  \
 |- P2 mshr_controller.sv       W2   |  Wave A, parallel
 |- P3 bank_arbiter + replay    W3   |
 |- P4 store_buffer.sv          W4   |
 |- P5 python model + export    W5   |
 \- P6 run.ps1 + check_numbers  W6  /
P1,P2,P3,P4 --> P7 demo testbench A..G   W7
P7 --------> P8 cache_top integration + 7 traces + reuse   me + W8
P7 --------> P9 mutation suite                              W9   (parallel with P8)
P5,P8,P9 --> P10 results/NUMBERS.md                         me
P10 ------> P11 slides.tex + figures                        W10, W11
```

Review gated, operator looks before merge: P8 (integration), P11 (slides), and the deletion PR.

## P0. Scaffold and interface contract

Owner: me. Nothing else starts until this compiles.

- [ ] `rtl/cache_config.svh` with the demo geometry (8 set x 2 way x 4 word) and the large geometry (128 x 4 x 16) behind `LARGE_GEOM`
- [ ] Six module skeletons with final ports, `default_nettype none`, empty bodies that elaborate
- [ ] `cache-pipeline/CONTRACT.md` carrying PDF Table 10 plus the six invariants from PDF chapter 5.6
- [ ] `run.ps1 lint`

Ports fixed here. No worker changes a port.

| Interface | Signals |
| --- | --- |
| CPU request | `cpu_req_valid/ready`, `cpu_req_addr[31:0]`, `cpu_req_we`, `cpu_req_wdata[31:0]`, `cpu_req_wmask[3:0]`, `cpu_req_id[3:0]` |
| CPU response | `cpu_rsp_valid/ready`, `cpu_rsp_rdata[31:0]`, `cpu_rsp_id[3:0]`, `cpu_rsp_error` |
| Memory request | `mem_req_valid/ready`, `mem_req_addr`, `mem_req_we`, `mem_req_id[3:0]` |
| Memory response | `mem_rsp_valid/ready`, `mem_rsp_data`, `mem_rsp_beat[3:0]`, `mem_rsp_last`, `mem_rsp_id`, `mem_rsp_error` |

Verification. `run.ps1 lint` compiles all six files plus a smoke top that instantiates `cache_top`, exit 0, no warning that names an undeclared net.

## P1. `cache_pipeline.sv` (W1)

- [ ] depends on P0
- [ ] files `rtl/cache_pipeline.sv`, `tests/tb_pipeline.sv`
- [ ] one change: lookup stages, arrays, per-word valid bitmap, byte-masked write, refill port that keeps its way for the whole burst

Verification. `run.ps1 sim tb_pipeline` covers a hit after warm-up with initiation interval 1, one miss, a read of a word whose valid bit is clear (must miss, not return stale data), a byte write over a full word, and a refill that does not clear the valid bitmap of the way it replaces.

## P2. `mshr_controller.sv` (W2)

- [ ] depends on P0
- [ ] files `rtl/mshr_controller.sv`, `tests/tb_mshr.sv`
- [ ] one change: entry allocation, same-line merge, per-waiter word offset and ID, release only after the last beat handshakes and the waiter list transfers

Verification. `run.ps1 sim tb_mshr` covers four independent misses, four words of one line producing one memory request and four distinct response words, a fifth miss with four entries full lowering ready, and no second active entry for a line already owned.

## P3. `bank_arbiter.sv` and `replay_queue.sv` (W3)

- [ ] depends on P0
- [ ] files `rtl/bank_arbiter.sv`, `rtl/replay_queue.sv`, `tests/tb_arbiter.sv`, `tests/tb_replay.sv`
- [ ] one change: one grant per bank per cycle, round-robin pointer, replay FIFO with count that never overflows or drops

Verification. `run.ps1 sim tb_arbiter` asserts no bank sees two grants in one cycle and that a starved requester is served within `N` cycles. `run.ps1 sim tb_replay` pushes while full with a pop in the same cycle, wraps the pointers, and checks the pop order.

## P4. `store_buffer.sv` (W4)

- [ ] depends on P0
- [ ] files `rtl/store_buffer.sv`, `tests/tb_storebuf.sv`
- [ ] one change: byte-level forwarding from the youngest overlapping store, drain under backpressure, squash of uncommitted entries

Verification. `run.ps1 sim tb_storebuf` covers two stores into one word then a load (oldest byte from store 1, newest from store 2), overlapping masks, a drain stalled by `mem_req_ready = 0` with the payload held stable, and a squash that removes only uncommitted entries.

## P5. Python model (W5)

- [ ] depends on P0
- [ ] files `model/cache_model.py`, `model/export_trace.py`, `tests/test_model.py`
- [ ] one change: eight traces, C0 to C7, counters, MSHR and bank sweeps, deterministic `random.Random(2506)`

Verification. `run.ps1 model` writes `results/model/model.json`, `results.md` and `traces/*.txt`. `tests/test_model.py` asserts 256 requests per main trace, 1024 for reuse, the three timestamps `a_i <= b_i <= c_i` on every request, and `L_response = W + L_service` for every request. Running twice produces byte-identical output.

## P6. Orchestrator, number checker, structural check (W6)

- [ ] depends on P0
- [ ] files `run.ps1`, `verify/check_numbers.py`, `verify/yosys_check.tcl`
- [ ] one change: one command runs everything, and the checker reads artifacts only

Verification. `run.ps1 all` from a clean clone exits 0. `check_numbers.py` exits non-zero when handed a results directory older than its sources, which is the failure the PDF complains about. `yowasp-yosys` runs `hierarchy -check -top cache_top; proc; opt -fast; check -assert` with exit 0 and warnings written to `results/yosys.log`.

## P7. Demo testbench A to G (W7)

- [ ] depends on P0, P1, P2, P3, P4
- [ ] files `demo/tb_cache_top.sv`, `demo/cases.svh`
- [ ] one change: seven directed cases, a scoreboard fed by an independent reference memory, `BREAK_DATA`, `+TRACE=` mode, CSV dump

Verification. `run.ps1 demo` prints ACCEPT/FILL/RESP lines and a summary with responses, memory requests, duplicate, lost, data errors, exit code 0. `run.ps1 demo -BreakData` reports at least one data error and exits with the expected-error code. The scoreboard never takes an address from the RTL to compute an expected value.

## P8. Integration and trace runs

Owner: me, with W8 on the trace harness.

- [ ] depends on P7
- [ ] files `rtl/cache_top.sv`, `demo/run_trace.ps1`, `results/rtl/*.csv`
- [ ] one change: wire the six modules, response queue with stable payload, eviction of the victim way without clearing the way being filled

Verification. `run.ps1 traces` runs hot-word, sequential, random, line-burst, same-bank, store-load, mshr-sat and reuse on the large geometry. Each trace writes a CSV and a line with requests, responses, memory requests, duplicate, lost. All eight lines match the invariant table above. A read after eviction returns the value the reference memory holds, which is the dirty write-back check the PDF says is missing.

## P9. Mutation suite (W9)

- [ ] depends on P7
- [ ] files `verify/mutation.py`, `results/mutation.md`
- [ ] one change: four injected defects, each must be caught by an existing test

The four. Merge returns one word for every waiter. MSHR releases on a non-final beat. Victim way is reselected per beat. Store buffer forwards a store older than a newer overlapping store.

Verification. `run.ps1 mutation` builds each variant in a temp copy, runs the suite, and asserts the failing test name. A variant that survives is a gap in the suite, not a pass.

## P10. `results/NUMBERS.md`

Owner: me.

- [ ] depends on P5, P8, P9
- [ ] one change: a table of every number the slides quote, with the artifact path and the command

Verification. Each row names a file under `results/`. A number without a file is deleted from the deck.

## P11. Slides

- [ ] depends on P10
- [ ] files `slides/slides.tex`, `slides/figures/*.py`, `slides/figures/*.pdf`
- [ ] one change: a Beamer deck in Vietnamese that answers the four items in the grading guide

Frame order follows the guide.

1. Bối cảnh và chủ đề dự án. Cache pipeline so với CPU pipeline, ba nguồn cản trở.
2. Bài toán và giải pháp. R1 to R10, kiến trúc sáu khối, luồng hit, primary miss, secondary miss.
3. Lý do triển khai toàn bộ hoặc một phần. Chỗ nào làm được, chỗ nào cắt, vì sao.
4. Trình bày và mô phỏng sản phẩm. Log demo thật, waveform từ lần chạy thật, biểu đồ từ `results/`.

Verification. `xelatex` builds `slides/slides.pdf` twice with no overfull box above 3 pt. Every figure is generated by a script under `slides/figures/`. Every number matches P10. A timing rehearsal read of the deck stays under 15 minutes.

## Reply shape per worker

Each brief opens with the goal, then the files that worker owns, then the bar. Every kickoff starts with the line `Read C:\Users\Admin\.copilot\skills\poteto-mode\worker.md before anything else.` Workers report `PASS`, `ISSUES` or `BLOCKED`, and `ISSUES` lists every provable defect with the command that shows it.

## What stays unproven after this plan

- The PDF's cycle counts and response or service averages. New code, new numbers.
- Physical timing, Fmax and area. No synthesis target beyond the structural check.
- CPI or IPC on a program. The cache is measured alone, as the PDF says.
- RV32I conformance. No third-party suite is run against a core in this package.
- Dirty write-back under a multi-request source. One CPU port only.
