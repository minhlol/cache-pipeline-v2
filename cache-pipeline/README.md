# Cache pipeline package

Self-contained package for the report `bao-cao-cache-pipeline-hoan-chinh.pdf`. Everything the report claims is produced by a command in this folder.

## What is here

| Path | What it is |
| --- | --- |
| `rtl/cache_config.svh` | geometry, widths, depths. The same file compiles into the RTL and the testbenches |
| `rtl/cache_pipeline.sv` | tag array, data array, per-word valid bitmap, dirty bits, byte-masked write |
| `rtl/mshr_controller.sv` | MSHR entries, same-line merge, waiter list, release on the last beat |
| `rtl/bank_arbiter.sv` | one grant per bank per cycle, round-robin |
| `rtl/replay_queue.sv` | FIFO for requests that cannot proceed yet |
| `rtl/store_buffer.sv` | pending stores, byte forwarding, drain, squash |
| `rtl/cache_top.sv` | integration, response queue, memory side, counters |
| `model/cache_model.py` | request-level timing model, configurations C0 to C7, eight traces, two sweeps |
| `model/export_trace.py` | writes the same traces to `traces/` |
| `demo/tb_cache_top.sv` | demos A to G, scoreboard, negative test, trace mode |
| `verify/check_numbers.py` | reads artifacts, refuses stale ones, recomputes derived numbers |
| `verify/mutation.py` | injected defects, asserts the suite catches each |
| `CONTRACT.md` | port list, handshakes, invariants, trace format, artifact schema |

## Geometry

| Name | Sets | Ways | Line words | Data bytes |
| --- | --- | --- | --- | --- |
| demo | 8 | 2 | 4 | 256 |
| large | 128 | 4 | 16 | 32768 |

The large geometry is selected with `-DLARGE_GEOM` at compile time. Both sides must see the same flag. `LINE_WORDS` differing between the RTL and the C++ or Python side is bug 11 in the report's bug log, so a single header sets it.

## Commands

```
powershell -NoProfile -ExecutionPolicy Bypass -File .\run.ps1 lint
powershell -NoProfile -ExecutionPolicy Bypass -File .\run.ps1 sim pipeline
powershell -NoProfile -ExecutionPolicy Bypass -File .\run.ps1 yosys
powershell -NoProfile -ExecutionPolicy Bypass -File .\run.ps1 model
powershell -NoProfile -ExecutionPolicy Bypass -File .\run.ps1 demo
powershell -NoProfile -ExecutionPolicy Bypass -File .\run.ps1 traces
powershell -NoProfile -ExecutionPolicy Bypass -File .\run.ps1 mutation
powershell -NoProfile -ExecutionPolicy Bypass -File .\run.ps1 numbers
powershell -NoProfile -ExecutionPolicy Bypass -File .\run.ps1 all
```

The deck is rebuilt from those artifacts with one command, which reruns the suites,
regenerates every figure and table, and runs XeLaTeX twice.

```
powershell -NoProfile -ExecutionPolicy Bypass -File .\build_slides.ps1
```

Exit codes. 0 means every stage ran and passed. 2 means a stage is not implemented. 3 means a stage is blocked by a missing input or missing tool. Anything else is a test failure, and the failing case name is on the last line of the log.

## Toolchain

This machine has no Verilator, no native Yosys binary and no make. Yosys is available as `yowasp-yosys`, which `run.ps1 yosys` resolves from PATH, then from the Python 3.14 user scripts directory, then as `python -m yowasp_yosys`. The package uses what is present.

| Report appendix | Here | Why |
| --- | --- | --- |
| Verilator C++ testbench | Icarus Verilog 14.0, SystemVerilog testbench | no Verilator on Windows, Icarus already drives this repo |
| Yosys binary | `yowasp-yosys` 0.71 from pip | version equals the Yosys 0.71 the report cites |
| `bash demo/run.sh` | `powershell run.ps1 demo` | the shell present here |

Recorded tool versions.

```
Icarus Verilog version 14.0 (devel)
Python 3.14
yowasp-yosys 0.71.0
TeX Live 2025 (xelatex)
```

A cycle count from this package is not a cycle count from the report's original implementation. The report's tables were produced by a different implementation that is no longer in the repository, so its cycle counts are quoted beside fresh ones in `results/NUMBERS.md` and never silently replaced.
