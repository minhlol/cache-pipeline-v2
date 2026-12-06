# Historical version

`v1/` preserves the previous RTL, Python timing model, tests, reports, slides and measurements from base commit `640c397dc81ccb725ddf8713e56c21737a780f5b`. These files retain known defects and old interface assumptions. They are provided for comparison, not as the current runnable submission.

Use root `run.py`, `rtl/`, `tests/` and `results/verified/`. Historical report-relative `trace/`, `figures/` and `refs/` assets are included for readability. Tool-specific build products are not part of the new deliverable: the `build/*.vvp` images and `build/iverilog.log` from the base commit are omitted because `v1/cache-hazard-demo/run_demo.ps1` rebuilds them. `v1/results/rtl_trace.log`, the evidence behind the old "849 cycles / 24 responses / 14 memory requests" figures, is kept because it is a measurement rather than a build product.
