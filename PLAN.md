# Product status and next work

The current demonstrator has a working CPU/cache, an independent architectural oracle, directed/random regression suites, one-factor RTL experiments, an offline replay UI and Vietnamese presentation instructions. Run `python run.py all` to reproduce it.

Work beyond this submission scope, in dependency order:

1. Define a physical memory/bus target and adapt write acknowledgement/reset contracts.
2. Add coverage and formal invariants, then a standard ISA compliance harness for the intended CPU subset.
3. Synthesize with explicit SRAM/FPGA memory mapping and report timing/area from a named target.
4. Extend CPU memory-level parallelism and a real LSQ/store-forwarding design only with corresponding ordering tests.

Original project plan: `archive/v1/PLAN.md`.
