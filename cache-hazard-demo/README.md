# Cache Pipeline and Hazard Prevention Demo

This folder is a small, self-contained SystemVerilog demo for Icarus Verilog. It contains two separately tested examples:

1. A three-stage cache-controller pipeline with non-blocking miss handling.
2. A standalone load-use interlock for a simple in-order CPU pipeline.

The interlock is **not wired into the cache controller**. The project is not a complete CPU, and the cache test does not measure CPU CPI or application performance.

## What is included

- 8 sets, 2 ways, 4 32-bit words per cache line (16 bytes), and 4 MSHRs by default.
- MSHR-based independent misses and same-line miss merging.
- Refill handling, request replay/back-pressure, and byte-enabled stores.
- A load-use interlock that stalls fetch/decode and inserts an execute-stage bubble when a valid load destination matches a source used by the following instruction. Writes to register zero do not cause a stall.
- Self-checking testbenches for cache behavior and load-use hazards.

The cache has four bank identifiers, but this RTL does **not** implement four simultaneous data-access ports: its arbiter selects one request source per cycle and uses bank-busy information to avoid a refill conflict. Do not interpret the bank count as evidence of fourfold throughput.

The store-buffer module is included, but the cache top does not forward loads from it. Its lookup is word-granular and does not provide complete byte-mask forwarding or squash handling.

## Requirements

- Icarus Verilog (`iverilog` and `vvp`) available on `PATH`.
- PowerShell on Windows.

Check the installation:

```powershell
iverilog -V
vvp -V
```

## Run both demos

From this folder, run:

```powershell
.\run_demo.ps1
```

The script compiles and runs both self-checking testbenches. Cache simulation must report `loi: 0`; the interlock simulation must print `PASS: all load-use interlock cases`. Generated simulator files are written to `build/`.

The cache scenarios cover miss/refill followed by a hit, independent misses, same-line requests, stores and byte enables, and MSHR pressure. The interlock scenarios cover independent instructions, dependencies on either source operand, register zero, non-load producers, unused operands, and invalid instructions.

Icarus Verilog may print non-fatal `constant selects in always_*` sensitivity warnings for the existing cache RTL. The runner still checks compiler exit codes and both testbench results.
