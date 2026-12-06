# cache-hazard-demo

A small, self-contained SystemVerilog demo for Icarus Verilog. It holds two examples that are tested
separately:

1. A three-stage cache-controller pipeline with non-blocking miss handling.
2. A standalone load-use interlock for a simple in-order CPU pipeline.

The interlock is **not** wired into the cache controller. The project is not a complete CPU, and the
cache test measures no CPU CPI and no application performance.

## What is included

- 8 sets, 2 ways, and 4 words of 32 bits per line, which is 16 bytes per line. Four MSHRs by
  default.
- Independent misses tracked in the MSHR table, and merging of same-line misses.
- Refill handling, request replay, back-pressure, and stores with byte enables.
- A load-use interlock. It stalls fetch and decode, and inserts a bubble in the execute stage, when
  a valid load destination matches a source used by the next instruction. A write to register zero
  causes no stall.
- Self-checking testbenches for cache behaviour and for load-use hazards.

The cache has four bank identifiers, but this RTL does **not** provide four simultaneous data-access
ports. Its arbiter selects one request source per cycle, and it uses bank-busy information to avoid a
refill conflict. Do not read the bank count as evidence of fourfold throughput.

The store-buffer module is present, but the cache top does not forward loads from it. The lookup is
word granular, and there is no complete byte-mask forwarding and no squash handling.

## Layout

| Path | Contents |
|---|---|
| `rtl/` | The cache controller and the interlock |
| `tb/` | The two self-checking testbenches |
| `run_demo.ps1` | Compiles both and runs them |
| `build/` | Simulator output, safe to delete |

## Requirements

- Icarus Verilog, with `iverilog` and `vvp` on `PATH`.
- PowerShell on Windows.

To check the installation:

```powershell
iverilog -V
vvp -V
```

## Run both demos

From this folder:

```powershell
.\run_demo.ps1
```

The script compiles and runs both self-checking testbenches, and writes simulator files to `build/`.
The cache simulation must report `loi: 0`. The interlock simulation must print
`PASS: all load-use interlock cases`.

The cache scenarios cover a miss and refill followed by a hit, independent misses, same-line
requests, stores and byte enables, and MSHR pressure. The interlock scenarios cover independent
instructions, a dependency on either source operand, register zero, non-load producers, unused
operands, and invalid instructions.

Icarus Verilog may print non-fatal `constant selects in always_*` sensitivity warnings for the cache
RTL. The runner still checks the compiler exit codes and both testbench results.
