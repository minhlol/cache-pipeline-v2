# experiments

Every number in the report comes from one of these scripts. Each writes into `results/` and prints a
line naming the file it wrote.

Run them from the repository root. They add `model/` to `sys.path` themselves.

| Script | What it varies | Writes |
|---|---|---|
| `sweep.py` | One axis at a time | `results/sweep_mshr.json`, `sweep_banks.json`, `sweep.json` |
| `pairs.py` | Two configurations on the same trace | `results/pairs.json` |
| `manifest.py` | Nothing. It records what was run | `results/manifest.json` |
| `check_preload.py` | The preload policy, as an acceptance test | `results.md` |
| `cpi.py` | Nothing. It converts the measured cache cost into a CPI estimate | `results/cpi.json` |
| `exp002_model.py` | One directed trace | `results/compare/<seq>/transactions_model.jsonl`, `events_model.jsonl`, `summary_model.json` |
| `exp002_compare.py` | Two record sets for one trace | `results/compare/<seq>/verdict.json` |
| `exp002_cycles.py` | Nothing. It totals both record sets | `results/compare/cycles.json` |

## sweep.py

Two sweeps, one field each, all nine traces at each point.

- MSHR entries 1, 2, 4, 8, 16 and 32, with pipelining on and `merge` and `replay` off. Off matters:
  with them on, a change in cycle count could come from merging or from replay rather than from
  capacity.
- Banks 1, 2, 4 and 8, at four MSHRs with `merge` and `replay` on.

`sweep.json` holds only cycles per request for `random`, `line-burst` and `mshr-sat`, as a table
small enough to read. The two per-axis files hold every metric the model produces, for every trace.

The critical-word-first and early-restart comparisons are not here. They are configurations C6 and
C7 in `model/cache_model.py`, so they appear in `results.md`.

## pairs.py

Each pair differs in exactly one field, and the script prints which field. The C4 to C5 pair is the
exception and is labelled with both fields, `banks` and `store_buf`, because that step changes two
things and must never be quoted as a bank result.

The rule behind the script: a quantitative sentence is a difference between two configurations
measured on the same trace, never an absolute value standing alone. After the arrival fix, the
absolute `resp` column moved by up to 127 cycles on the random trace while every paired delta stayed
where it was.

## manifest.py

The record a reader needs to reproduce a number: geometry, the full configuration matrix, a hash and a
characterisation per trace, the metric contract, the toolchain, and the constants that were never
swept. It also records the SHA-256 prefix of `model/cache_model.py`, so a manifest can be matched to
the code that produced it.

Regenerate it after the last code change, not before.

## check_preload.py

An acceptance test, not a measurement. It asserts two things:

- A. With `preload_lines = 1`, TRACE-HOT produces zero misses, zero MSHR-full events, and the same
  cycle count at every MSHR capacity. This is the control CL-016 had to reject under a cold start.
- B. With the default of zero preloaded lines, the whole ladder reproduces
  `results/golden_before_preload.md` cell for cell.

It exits 1 on failure. Test B runs `model/cache_model.py`, which rewrites `results.md`, so a run of
this script leaves `results.md` regenerated. That is the point: the golden table and the report table
are the same table.

## EXP-002, the pair

```powershell
python experiments\exp002_model.py trace\directed\exp002a.trace
powershell -NoProfile -File harness\exp002_rtl.ps1 trace\directed\exp002a.trace
python experiments\exp002_compare.py exp002a
```

Both sides read the same trace bytes. The model side writes its records. The RTL side writes its own
through `harness/tb_exp002.sv`. The comparator reads all four files and writes one verdict.

The comparator applies two layers and never mixes them. Functional equivalence is mandatory, and one
failure ends the sequence as FAIL. Temporal equivalence is reported per checkpoint and never becomes
a functional verdict. Two fields are compared loosely on purpose: `stage` names a pipeline stage on
one side and a module on the other, and MSHR slot numbers are compared only as allocate, merge or
refusal, because the model never reuses a slot and the RTL does.

Sequence files are in `trace/directed/`. `exp002a` to `exp002e` are the five pre-registered
sequences. `exp002f` and `exp002g` are controls added after the first run, each with its prediction
written into the trace file before it ran.

## exp002_cycles.py

This one measures nothing. It reads the record sets that `exp002_model.py` and `exp002_rtl.ps1`
already wrote, takes the model's `cycles` field and the last cycle in `events_rtl.jsonl` plus one,
and writes both totals to `results/compare/cycles.json`. The two totals in that file are the two
cycle columns of the report's EXP-002 table.

## Adding a script

Two rules apply to anything added here.

1. It writes only into `results/`, and it prints the path it wrote.
2. If it changes one variable, it says which one in the output, so a two-variable comparison cannot
   pass as a one-variable result.
