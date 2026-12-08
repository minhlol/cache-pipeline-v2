# Architectural reference

`rv32_reference.py` contains a small assembler and sequential architectural interpreter for the documented teaching subset. It defines register/memory results, not cycle timing. RTL commit events and final architectural state are compared against it in `scripts/verify_cpu.py`.

The cache byte-memory oracle is in `scripts/verify.py`. Eight tests in `tests/test_oracles.py` verify that obvious corruptions cannot pass the checker.

The previous cycle model is preserved under `archive/v1/model/`; no current timing or performance claim uses it.
