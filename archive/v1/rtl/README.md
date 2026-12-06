# rtl

Six SystemVerilog modules. `cache-hazard-demo/rtl/` holds a copy of the six plus a
`load_use_interlock.sv` that is not wired into the controller. Built for Icarus, not for an FPGA.

## Geometry

The modules are parameterised. Defaults are 8 sets, 2 ways, 4 words per line, 16 bytes per line,
four MSHR entries, a 4-deep replay queue and a 4-entry store buffer. The demo testbench runs those
defaults.

EXP-002 overrides them. `harness/tb_exp002.sv` sets 128 sets, 4 ways and 16 words per line, which is
the model's geometry, because two machines with different geometries make the same address two
different lines and the comparison then says nothing about timing.

The four bank identifiers do **not** mean four simultaneous data ports. `bank_arbiter.sv` grants one
request source per cycle and uses the bank-busy signal to keep a refill and a lookup off the same
bank.

## Modules

| File | Job | Key parameters |
|---|---|---|
| `cache_pipeline.sv` | The three real stages. S1 latches the request and reads tag and data by index. S2 compares tags combinationally over the live arrays and selects the way (it does not re-latch the array output). S3 latches the hit and answers the CPU, holding until `out_ready`. | `SETS`, `WAYS`, `LINE_WORDS` |
| `mshr_controller.sv` | One entry per line in flight, with a count of requests waiting on that line. Freeing and allocating can happen in the same cycle. Free runs first. An entry is released only on the last beat of its fill. | `N`, `LINE_WORDS`, `WAIT_W`, `ADDR_W` |
| `replay_queue.sv` | FIFO of accepted requests that could not enter the array yet because the MSHRs were full (a bank-busy lookup instead waits for an arbiter grant; it is not enqueued here). Full asserts backpressure, so no request is dropped. | `DEPTH`, `ADDR_W`, `DATA_W` |
| `store_buffer.sv` | Holds stores that have not reached the array. The module exposes a forwarding port, but `cache_top` does not forward loads from it (the shipped cache is observation-only; see KNOWN-DEFECTS R3/R5). Word granular: no byte enables, no squash path on exception. | `E`, `ADDR_W`, `DATA_W` |
| `bank_arbiter.sv` | Round-robin over request sources. A source aimed at a bank held by a refill gets no grant. | `B`, `NBANK`, `IDX_W` |
| `cache_top.sv` | Wires the five modules together, and adds the refill path and the response queue. | passes through |

Three invariants `cache_top.sv` is built to keep. Each one was a defect in an earlier version.

1. The arbiter grants only when the pipeline reports `in_ready`, so an accepted request is never
   dropped.
2. `miss_valid` is a one-cycle pulse, timed to the cycle the request leaves S2, so the MSHR does not
   count a waiter twice.
3. When the MSHRs are full and the replay queue has room, the request enters the replay queue in
   that same cycle and the pipeline still advances (no copy, no global stall). If the replay queue
   is also full, backpressure holds the request instead.

Two simplifications, both stated in the report: the array is a register array read combinationally,
and the store buffer is word granular.

Those three invariants are necessary and not sufficient. [KNOWN-DEFECTS.md](../KNOWN-DEFECTS.md)
lists seven open defects in this RTL, and none of them is reachable from the two shipped
testbenches, because both tie `cpu_rsp_ready` and `mem_req_ready` to 1.

## Building

Compilation is driven by the runners, which pass `-g2012` and name the top module.

```powershell
powershell -NoProfile -File harness\exp002_rtl.ps1 trace\directed\exp002a.trace
powershell -NoProfile -File cache-hazard-demo\run_demo.ps1
```

Icarus warns about `constant selects in always_*` sensitivity in this RTL. The warning is expected.
The EXP-002 runner filters it and still checks the exit code. The demo runner prints it and checks the
exit code.

## Where the RTL is described

| Question | File |
|---|---|
| Pipeline contract, arbitration table, deliberate simplifications | [ARCHITECTURE.md](../ARCHITECTURE.md), Part 3 |
| What the correspondence experiment checks | [PROTOCOL-EXP002.md](../PROTOCOL-EXP002.md) |
| Which properties are being added | [PLAN.md](../PLAN.md), EXP-005 |

The comments in the source are Vietnamese, stored as UTF-8. A tool that decodes them as cp1252 shows
mojibake. The file is correct. The decoder is not.
