# Interface contract

Fixed at P0. No worker changes a port. Adding an output is a change to this file first.

## Invariants

From PDF chapter 5.6. Every worker's tests assert at least one of these.

1. No two MSHR entries are active for the same line.
2. A waiter is never updated before its request is accepted.
3. An unconsumed payload is never overwritten.
4. A word is never read before its valid bit is set.
5. A way reserved for a refill is never reassigned until the burst ends.
6. Every release hands the information the next owner needs.

Plus the handshake rule from PDF Table 10. A transaction exists only at a clock edge where valid and ready are both 1. Holding valid high for several cycles accepts one transaction per cycle in which ready is high, so no "accepted once" flag may latch.

## Handshakes

| Pair | Accept condition | Payload rule |
| --- | --- | --- |
| cpu_req | `cpu_req_valid && cpu_req_ready` | sender may change payload the cycle after acceptance |
| cpu_rsp | `cpu_rsp_valid && cpu_rsp_ready` | receiver holds `cpu_rsp_ready` low, sender keeps data and id stable |
| mem_req | `mem_req_valid && mem_req_ready` | request is held until accepted |
| mem_rsp | `mem_rsp_valid && mem_rsp_ready` | refill state advances only on this edge |

## Modules and ownership

| File | Owns | Must not touch |
| --- | --- | --- |
| `rtl/cache_pipeline.sv` | tag array, data array, per-word valid bitmap, dirty bits, hit decision, refill word write, victim selection | MSHR entries, replay order, CPU queue |
| `rtl/mshr_controller.sv` | MSHR entry, merge, waiter list, burst counter, release rule | data array, bank grants |
| `rtl/bank_arbiter.sv` | one grant per bank per cycle, round-robin pointer | request payloads |
| `rtl/replay_queue.sv` | FIFO of full requests, count, full, wrap | when to retry |
| `rtl/store_buffer.sv` | pending stores, byte forwarding, drain order, squash | cache array updates |
| `rtl/cache_top.sv` | cpu queue, response queue, memory side, wiring, counters | internals of the five modules |

## cache_pipeline

```systemverilog
input  logic              lk_valid;
output logic              lk_ready;
input  logic [ADDR_W-1:0] lk_addr;
input  logic              lk_we;
input  logic [DATA_W-1:0] lk_wdata;
input  logic [3:0]        lk_wmask;
input  logic [ID_W-1:0]   lk_id;

output logic              res_valid;
input  logic              res_ready;
output logic              res_hit;
output logic [DATA_W-1:0] res_rdata;
output logic [ID_W-1:0]   res_id;

output logic                  miss_valid;
output logic [ADDR_W-1:0]     miss_line;
output logic [LINE_WORDS-1:0] miss_word;

input  logic                  rf_valid;
input  logic [ADDR_W-1:0]     rf_line;
input  logic [LINE_WORDS-1:0] rf_word;
input  logic [DATA_W-1:0]     rf_data;
input  logic                  rf_last;
input  logic                  rf_grant;

input  logic              alloc_valid;
input  logic [ADDR_W-1:0] alloc_line;

input  logic       lk_grant;
output logic [7:0] lk_bank_o;

output logic                  wb_valid;
input  logic                  wb_ready;
output logic [ADDR_W-1:0]     wb_line;
output logic [DATA_W-1:0]     wb_data;
output logic [7:0]            wb_word;

output logic [31:0] stat_hits, stat_misses, stat_writebacks;
```

Timing. `lk_valid && lk_ready` at edge N means the lookup ran. `res_valid` rises at N+1 or later and holds its payload until accepted. A miss sets `miss_valid` for one cycle together with `miss_line`.

`alloc_valid` names the line a miss wants, and the module answers by reserving a way, clearing that way's valid bitmap and dirty bit before the first refill word lands. Reservation ends at `rf_last && rf_grant`.

A dirty victim must leave through `wb_valid`/`wb_ready` before the way is reused.

## mshr_controller

```systemverilog
input  logic                  alloc_valid;
input  logic [ADDR_W-1:0]     alloc_line;
input  logic [LINE_WORDS-1:0] alloc_word;
input  logic [ID_W-1:0]       alloc_id;
output logic                  alloc_ok;
output logic                  alloc_merge;
output logic [31:0]           alloc_idx;

input  logic                  fill_valid;
input  logic [31:0]           fill_idx;
input  logic [LINE_WORDS-1:0] fill_word;
input  logic [DATA_W-1:0]     fill_data;
input  logic                  fill_last;
output logic                  fill_done;

output logic                  wtr_valid;
input  logic                  wtr_ready;
output logic [ID_W-1:0]       wtr_id;
output logic [LINE_WORDS-1:0] wtr_word;
output logic [DATA_W-1:0]     wtr_data;

output logic                  full;
output logic [MSHRS-1:0]      busy;
output logic [MSHRS-1:0][ADDR_W-1:0] line;
output logic [31:0]           occupied_cycles;
output logic [31:0]           stat_merges;
```

`alloc_ok` with `alloc_merge = 0` allocates `alloc_idx`. `alloc_ok` with `alloc_merge = 1` appends a waiter to the live entry for that line. `full` means neither is possible, and the top lowers `cpu_req_ready`.

Release rule. `fill_done` pulses only on the edge where `fill_valid && fill_last` and every waiter has been handed out. A beat that is not last never frees an entry.

The waiter stream carries the word data captured from that beat, one waiter per cycle.

## bank_arbiter

```systemverilog
input  logic             lk_req;
input  logic [7:0]       lk_bank;
input  logic             rf_req;
input  logic [7:0]       rf_bank;
output logic             lk_gnt;
output logic             rf_gnt;
output logic [BANKS-1:0] busy;
output logic [31:0]      stat_conflicts;
```

One grant per bank per cycle. Refill wins a tie. Otherwise the request that lost advances the pointer, so no source starves.

## replay_queue

```systemverilog
input  logic              push;
input  logic [ADDR_W-1:0] p_addr;
input  logic              p_we;
input  logic [DATA_W-1:0] p_wdata;
input  logic [3:0]        p_wmask;
input  logic [ID_W-1:0]   p_id;
output logic              push_ok;
output logic              full;

input  logic              pop;
output logic              pop_v;
output logic [ADDR_W-1:0] q_addr;
output logic              q_we;
output logic [DATA_W-1:0] q_wdata;
output logic [3:0]        q_wmask;
output logic [ID_W-1:0]   q_id;

output logic [7:0]        count_o;
```

`push_ok` is the truth for the top level. A push while full succeeds only when a pop happens in the same cycle. `q_*` shows the head whenever `pop_v` is high.

## store_buffer

```systemverilog
input  logic              push;
input  logic [ADDR_W-1:0] p_addr;
input  logic [DATA_W-1:0] p_data;
input  logic [3:0]        p_mask;
input  logic [ID_W-1:0]   p_id;
output logic              push_ok;
output logic              full;

input  logic            squash;
input  logic [ID_W-1:0] squash_id;

input  logic              probe;
input  logic [ADDR_W-1:0] probe_addr;
output logic              probe_hit;
output logic              probe_cover;
output logic [DATA_W-1:0] probe_rdata;

output logic              drain_valid;
input  logic              drain_ready;
output logic [ADDR_W-1:0] drain_addr;
output logic [DATA_W-1:0] drain_data;
output logic [3:0]        drain_mask;

output logic [7:0]        count_o;
```

`probe_rdata` merges every overlapping entry, youngest wins per byte. `probe_cover` is high only when all four bytes come from the buffer, which lets a load finish without the cache. `drain_*` presents the oldest entry and leaves on `drain_valid && drain_ready`.

## cache_top

CPU and memory ports as declared in `rtl/cache_top.sv`. Memory reads return one 32-bit word per beat with `mem_rsp_beat` naming the word index, `mem_rsp_last` marking the final beat, `mem_rsp_id` echoing `mem_req_id`. Memory writes complete on `mem_req` acceptance.

Counters are cumulative from reset. `stat_cycles` counts cycles with `rst_n` high. `stat_mshr_occupied` sums `$countones(mshr_busy)` each cycle.

## Word fields carry an index

`miss_word`, `alloc_word`, `fill_word`, `wtr_word` and `rf_word` carry a word index in `[0, LINE_WORDS-1]`, not a one-hot bitmap. Two modules disagreeing on this is how word 0 of every line turns into the only writable word, so the tests assert it directly.

## Memory request carries write data

`mem_req` also carries `mem_req_wdata[DATA_W-1:0]` and `mem_req_wmask[3:0]`. A dirty victim leaves through the same port, one word per cycle, with the mask set to all ones. Without those two fields the cache could not write back at all.


## Trace file format

One request per line, four hex fields, whitespace separated. `#` starts a comment.

```
# name=hot-word n=256 geometry=8x2x4 seed=2506
00001000 0 00000000 0
00001004 1 deadbeef f
```

Fields in order. Address, write enable, write data, write mask. A read has write enable 0 and mask 0. Cycle position is the line index, not a field.

The model writes these files to `traces/` and the RTL testbench reads the same files, so a trace cannot differ between the two sides.

## Model artifact schema

`model/cache_model.py` writes `results/model/model.json`. Required keys, so the number checker and the figure scripts can rely on them.

```json
{
  "geometry": {"sets": 32, "ways": 4, "line_words": 16, "mshrs": 4, "banks": 4, "line_bytes": 64, "bytes": 32768},
  "seed": 2506,
  "traces": {
    "<trace>": {
      "requests": 256, "cycles": 0, "cycles_per_request": 0.0,
      "hits": 0, "misses": 0, "merges": 0, "retries": 0,
      "bank_conflicts": 0, "memory_requests": 0, "stall_cycles": 0,
      "mean_service": 0.0, "mean_response": 0.0,
      "configs": {"C0": {}, "...": {}}
    }
  },
  "sweeps": {
    "mshr": [{"mshr": 1, "cycles": 0, "cycles_per_request": 0.0, "mlp": 0.0, "full_hits": 0}],
    "banks": [{"trace": "same-bank", "banks": 1, "cycles": 0, "mean_response": 0.0, "conflicts": 0}]
  }
}
```

The model also writes `results/model/results.md` with the same numbers as tables, and one `traces/<name>.txt` per trace.

