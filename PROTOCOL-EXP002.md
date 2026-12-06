# Verification protocol update

The seven historical directed input traces remain at `trace/directed/`. They now run against the current cache and a sequential byte-memory oracle. Required equality: exact request count, IDs, address, operation, byte enable, data, order, error and final backing memory. Handshake stability and final drain are asserted.

Status labels and cycle schedules are not compared with the historical Python cycle model, because that model is not the current architecture. All seven traces pass the new functional checks. This is not a claim of cycle equivalence with the old model.

Full procedure: [architecture/protocol](docs/GIAO_THUC_VA_KIEN_TRUC.md). Historical EXP-002 protocol/results: `archive/v1/PROTOCOL-EXP002.md`, `archive/v1/results/compare/`.
