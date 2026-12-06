# harness

Two testbenches and the runner that drives the correspondence experiment.

| File | Job |
|---|---|
| `tb_cache_top.sv` | Self-checking testbench for the cache controller. Seven directed scenarios. Prints a summary line `loi: <n>`, and the runner reads that line, because `vvp` does not set its exit code from the number of failed checks. It ties `cpu_rsp_ready` and `mem_req_ready` to 1 for the whole run. |
| `tb_exp002.sv` | Trace-driven testbench for EXP-002. Replays one directed trace through `cache_top`, writes two JSONL record streams, and prints its own `loi:` line. |
| `exp002_rtl.ps1` | Compiles the six RTL files with `tb_exp002.sv`, runs one trace, checks both outputs, and writes into `results/compare/<seq>/`. |

## Running the self-checking testbench

No runner script wraps this one. Run it by hand:

```powershell
& C:\iverilog\bin\iverilog.exe -g2012 -s tb_cache_top -o $env:TEMP\tbct.vvp (Get-ChildItem rtl\*.sv | ForEach-Object { $_.FullName }) harness\tb_cache_top.sv
& C:\iverilog\bin\vvp.exe $env:TEMP\tbct.vvp
```

The last lines must read `chu ky: 849`, `response: 24`, `request bo nho: 14` and `loi: 0`. The three
counts are the ones the report quotes.

## Running one EXP-002 sequence

```powershell
powershell -NoProfile -File harness\exp002_rtl.ps1 trace\directed\exp002a.trace
```

The script resolves `iverilog` from `C:\iverilog\bin` first, then from `PATH`, and stops with a message if
neither exists. It then:

1. Compiles with `-g2012 -s tb_exp002` into `build\exp002\<seq>.vvp`.
2. Runs that image with `+TRACE`, `+EVENTS` and `+TXN` pointing at the trace and the two output files.
3. Requires the run to print `loi: 0`, both output files to exist and be non-empty, and the
   transaction count to equal the number of request lines in the trace.

A failed compile, a failed run, a non-zero `loi`, a missing file or a count mismatch throws. The exit
code is 0 only when all of that holds.

## Trace format

One request per line. Comments start with `#` and blank lines are ignored.

```
rid addr we wdata arrival
0 0x00000000 0 0x00000000 0
```

| Field | Meaning |
|---|---|
| `rid` | Request identifier. Appears in every record for that request. |
| `addr` | Byte address, 32 bits. |
| `we` | 1 for a store, 0 for a load. |
| `wdata` | Store data. Ignored for a load. |
| `arrival` | The cycle the workload makes the request available. |

`arrival` is what separates `svc` from `resp`. The header comments in each trace file state the
prediction for that sequence, written before the sequence was run.

## Output records

Four files, all JSONL, one object per line, in `results\compare\<seq>\`.

| File | Side | Contents |
|---|---|---|
| `transactions_model.jsonl` | model | One record per request. |
| `events_model.jsonl` | model | Per-checkpoint event stream. |
| `transactions_rtl.jsonl` | RTL | One record per request. |
| `events_rtl.jsonl` | RTL | Per-checkpoint event stream. |

`experiments/exp002_compare.py` reads the four files and writes `verdict.json`. The field list is
fixed by [PROTOCOL-EXP002.md](../PROTOCOL-EXP002.md). Do not add a field on one side only.

## Cycle numbering

A cycle is the interval between two rising edges and is named by the index of that interval. The
first interval after reset is cycle 0, and it is the interval in which the first trace request is
presented. The model uses the same convention. The RTL still reports one cycle later than the model
at every checkpoint, because the model folds the array read into the acceptance cycle while the RTL
registers S1 and S2 separately. That offset is CL-018 in [CLAIMS.md](../CLAIMS.md).
