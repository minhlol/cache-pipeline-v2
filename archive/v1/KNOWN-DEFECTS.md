# Known defects

Open defects in the RTL, the Python model, the comparator and the documentation,
found by an independent review after the results in `results/` were frozen.

Nothing here is fixed. Every entry states what was observed, where the cause is in
the source, and what would close it. A defect listed here outranks any claim in
`CLAIMS.md` that it contradicts.

## How the review was run

The reviewer worked on a separate checkout of commit `9d37226`, on Linux with
Python 3.12 and Icarus Verilog 13.0. They did not modify product code. They added
independent testbenches at the default geometry (8 sets x 2 ways x 4 words),
memory returning `0x10000000 + (address >> 2)` with 30 cycles of latency and
sequential bursts, driving signals on the falling edge and sampling handshakes on
the rising edge.

The RTL entries below were re-read in the current working tree while writing this
file: the cited lines are where the cause is, not where the symptom showed up.

The two shipped testbenches cannot reach any of the backpressure entries. Both tie
`cpu_rsp_ready` and `mem_req_ready` to 1 — `harness/tb_cache_top.sv:38,40` and
`harness/tb_exp002.sv:39,41`. Every published cycle count and verdict in
`results/` was produced under that assumption, so those numbers are not evidence
about the backpressure paths.

## RTL

Severity: P1 loses a transaction or returns wrong data on an interface the design
already exposes. No P0 was found.

| ID | Severity | Observed | Cause | Where |
|---|---|---|---|---|
| R1 | P1 | CPU holds `cpu_rsp_ready` low while a miss completes, then raises it: one request accepted, **zero** responses. | `rspq_pop` does not include `cpu_rsp_ready`, so the response is dequeued and dropped whether or not the CPU took it. | `rtl/cache_top.sv:287` |
| R2 | P1 | `mem_req_ready` low when the miss is issued, then raised: one valid pulse, **zero** memory handshakes, MSHR entry stays occupied, CPU gets no response. | `mem_req_valid = alloc` is a one-cycle pulse and `mem_req_ready` never enters the control path. | `rtl/cache_top.sv:260`, port at `rtl/cache_top.sv:43` (never read) |
| R3 | P1 | Load miss on line A, then a store to A while the line is in flight. After refill the load reads `10000000`. It should read the stored value. | Store metadata is only captured on allocation. The merge branch increments the waiter count and keeps nothing else, so a merging store's data and byte enables are lost. | `rtl/mshr_controller.sv:160` |
| R4 | P1 | Four MSHRs full, a fifth store miss goes to replay. Reading it back returns the memory value, not the stored value. | The replay queue is pushed with `push_we = 0` and `push_wdata = 0`, so the replay path does not know the operation or the payload. | `rtl/cache_top.sv:330` |
| R5 | P1 | A line is present. Store then load of the same address on consecutive cycles. The load returns the old value. | `s3_rdata` latches `data_arr` with a nonblocking assignment in the same edge that the store writes it, so it samples the pre-write value. There is no byte-level forwarding and no stall. | `rtl/cache_pipeline.sv:224` |
| R6 | P1 | A load takes MSHR entry 0, a store miss to another line takes entry 1. After refill the store's line reads back the memory value. | `post_d1` delays `post_valid` by one cycle but `post_addr`, `post_data` and `post_be` still come straight from `refill_idx`, which can be reassigned once the entry frees. | `rtl/cache_top.sv:255` (payload), `rtl/mshr_controller.sv:175-177` (unlatched source) |
| R7 | P1 if write and replacement are claimed to be general | Store A, touch two other lines in the same set to push A out, read A: the value is gone. | `dirty_arr` is set (`rtl/cache_pipeline.sv:251,271`) but no write-back transaction exists. The victim way is overwritten directly (`rtl/cache_pipeline.sv:290`). This is an unclosed write policy, not only a test gap. | `rtl/cache_pipeline.sv:274-290` |

Three control cases pass and they matter for reading the table: an ordinary read
miss, a primary store miss on entry 0 read back after completion, and a store hit
read back with enough slack. The testbench can therefore confirm a correct path. It
does not report failure by default.

### What each fix needs

- **R1.** Gate the dequeue on `cpu_rsp_ready` and hold valid, address and data
  stable while blocked. Check the arbitration between hit and miss responses as
  well. Adding one term to `rspq_pop` is not enough on its own.
- **R2.** Do not allocate a primary entry unless the memory request can be issued,
  or register the pending request and hold valid and payload to the handshake.
  Either way, a refused request must not be re-allocated or sent twice.
- **R3.** Store operation, data, byte enables and store order per entry, or refuse
  the merge kinds that are not supported.
- **R4.** Carry the full payload through the replay queue and re-check byte enables
  on the retry, not only the address.
- **R5.** Forward at byte granularity or stall until the array can be read
  correctly. The existing store/load test uses a 20-cycle gap and does not cover
  this.
- **R6.** Latch the payload with the valid, so `post_*` describes the entry that
  raised it.
- **R7.** Choose write-back or write-through and implement the transaction. If the
  demo only ever runs without eviction, say so and refuse or assert when it is
  exceeded, rather than losing data silently.

## Python model and measurement

| ID | Observation | Cause | Where |
|---|---|---|---|
| M1 | C0 adds `cost` to the clock instead of measuring to the response, so waiting time is absent. Two hits at cycles 0 and 1, served serially at 2 cycles each: elapsed average 2.5, reported 2.0. | The blocking loop accumulates service cost, never `completion - arrival`. | `model/cache_model.py:202` |
| M2 | Three misses into one MSHR: `svc` reports 25 cycles. Measured from first acceptance it is 46. | The replay path overwrites `start` and `accept_cycle`, so the service record restarts at the retry. | `model/cache_model.py:263,298` |
| M3 | With `early=True`, a single word-0 load finishes measuring after 8 cycles with one memory issue and **zero** completed refills. | The window ends at the last response rather than at resource drain. That is a legitimate choice, but it must not be described as draining the MSHR or the refill. | `model/cache_model.py:269` |
| M4 | `hit_rate()` returns `(hits + merges) / n` as a percentage. The definition now matches `CLAIMS.md` and `manifest.json`, but the metric still counts merges and still ignores retry hits, so it is not the "requests needing no memory request" rate the name suggests. | Retry hits and memory-request avoidance are still not counted. | `model/cache_model.py:92` |
| M5 | After at most two deferrals the refill runs even when the bank is busy. At 1 bank and 32 MSHRs, accept and refill overlap at cycle 27. The first overlap is at cycle 23. | The deferral is bounded rather than arbitrated, which contradicts the single-port assumption stated for lookups and refills. | `model/cache_model.py:316` |
| M6 | `store_pending` is never released. Store, then four other lines in the same set evict it, then load: the load is marked `hit=true, way=-1` and issues no memory request. | The store buffer behaves as a forwarding table with no lifetime. | `model/cache_model.py:344` |
| M7 | The manifest concludes that the word offset is unchanged from `addr & 3`. Addresses 0 and 4 both report `true`. | That is the byte offset within a word. The word offset within a 64-byte line needs bits 5:2. | `experiments/manifest.py:57` |

`CLAIMS.md` CL-008 states `cycles/request = 20 / MLP`, which does not hold. On the
`random` trace with 32 MSHRs the run gives `cycles/request = 1.09375` against
`20 / MLP = 1.005927789`. With a fully drained window the identity has to involve
allocations per request and the true hold time:
`cycles/request = (allocations / requests) * mean_hold / mean_occupancy`.
The configured miss latency is not the hold time under contention, and CPU
requests are not MSHR allocations.

The `dep-limited` trace emits at fixed intervals and is not driven by the previous
response, so it is a sparse-arrival proxy and not a model of dynamic CPU
dependence.

## Comparator

| ID | Gap | Where |
|---|---|---|
| C1 | Accounting collects accepts and completes into dictionaries keyed by request id, so one accept and two completes still satisfies `accepted = completed + outstanding`. | `experiments/exp002_compare.py:77-84` |
| C2 | A checkpoint pair with equal cycles is counted as a match without comparing state. A lookup that hits on one side and misses on the other still reports `match`. | `experiments/exp002_compare.py:258-262` |
| C3 | Only the first event of each (request, type) pair is compared, so retries are not checked in order. | `experiments/exp002_compare.py:258` |
| C4 | The data scoreboard drops the pattern check for every address that a store ever touched. Only a few directed segments check `last_data`. There is no byte-granular reference memory. | `harness/tb_cache_top.sv` |
| C5 | Transaction identity is reconstructed by the harness from address and shadow state rather than carried through the RTL. | `harness/tb_exp002.sv` |
| C6 | `check/check_docs.py` only reads `CLAIMS.md`, `ARCHITECTURE.md`, `PLAN.md`, `PROTOCOL-EXP002.md` and `REFERENCES.md`. It does not read this report, the slides or any figure, so a PASS does not mean the submission is consistent. | `check/check_docs.py` |

Assertions worth adding, in the order the review recommends: hold valid and
payload while blocked. Accepted minus completed equals real outstanding. Each id
completes once. A store never loses payload through merge or replay. A queue never
overflows. Every accepted request gets a response when memory answers in bounded
time.

## Documentation already corrected

These were stale claims rather than defects and are fixed in this working tree:

- `ARCHITECTURE.md` said the EXP-002 protocol had not been run, and marked the
  model-versus-RTL figure as pending, while `PROTOCOL-EXP002.md` carries a recorded
  result.
- `CLAIMS.md` counted 84 preload cells. The check reads 54.
- `REFERENCES.md` listed early restart as modelled only, while `cache_pipeline.sv`
  keeps a per-word valid bit and matches the `early=True` configuration.
- The EXP-002 table in `REPORT-VI.md` carried model cycles only. It now carries both
  and names the convention, generated by `experiments/exp002_cycles.py`.

## Not checked by the review

Reference metadata (authors, pages, DOIs) beyond a selective cross-check. Every RTL
and model figure in the report, including 849 cycles, 24 responses and 14 memory
requests. And any claim that would need FPGA or ASIC synthesis.
