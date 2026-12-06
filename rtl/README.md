# Active RTL

- `cache_top.sv`: request queue, two-stage select/lookup, captured in-order responses, MSHRs, masked write-through stores and refill arbitration.
- `rv32_pipeline.sv`: five-stage in-order teaching core, integer RV32I subset, forwarding/interlock/flush, one outstanding memory operation.

Compile only through `run.py` or the source lists in `scripts/`. Do not include `archive/v1/rtl/`, which contains modules with duplicate names and known historical faults.

Full interface contract: [docs/GIAO_THUC_VA_KIEN_TRUC.md](../docs/GIAO_THUC_VA_KIEN_TRUC.md).
