# Current results

Only `verified/` contains the current design's results. `validation.json` binds test verdicts to the source fingerprint; `benchmarks.json` carries the same fingerprint. Every timing point is produced by RTL simulation.

Regenerate with `python run.py all`. The HTML builder refuses mismatched fingerprints. Prior verdicts are removed before a new verification/benchmark run so a failed run cannot retain a current PASS summary.

Historical Python sweeps and EXP-002 comparisons are retained at `archive/v1/results/`. Do not mix them into current tables.
