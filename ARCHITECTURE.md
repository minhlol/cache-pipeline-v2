# Architecture

See [current architecture and protocols](docs/GIAO_THUC_VA_KIEN_TRUC.md).

The active design consists of `rtl/cache_top.sv` and `rtl/rv32_pipeline.sv`. The CPU is a five-stage in-order teaching core with one outstanding memory operation. The cache accepts overlapping loads, tracks misses with MSHRs, serializes stores, and uses write-through/write-allocate. The external trace driver measures cache-level concurrency separately from CPU execution.

Historical architecture text and RTL are retained in `archive/v1/`; they are not the active build.
