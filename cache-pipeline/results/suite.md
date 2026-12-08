# Unit suites

Produced by `python -X utf8 verify/suite_report.py`. Every row comes from a run,
not from a count written by hand.

| suite | what it proves | cases that printed PASS | result |
| --- | --- | --- | --- |
| `tb_pipeline` | cache_pipeline: lookup, per-word valid, byte write, refill reservation | 8 | PASS |
| `tb_mshr` | mshr_controller: alloc, merge, waiter words, last-beat release | 6 | PASS |
| `tb_arbiter` | bank_arbiter: one grant per bank, no starvation | 4 | PASS |
| `tb_replay` | replay_queue: full, simultaneous push and pop, wrap | 4 | PASS |
| `tb_storebuf` | store_buffer: byte forwarding, drain, squash | 6 | PASS |
| `tb_top` | cache_top end to end against a reference memory | 10 | PASS |

Total cases that printed PASS: 38. Suites: 6.
