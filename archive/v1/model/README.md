# model

A request-level cycle model of the cache controller. Pure Python, no dependencies.

The model exists so the report can quote a number and name the command that produced it. It
reproduces the controller behaviour the report reasons about and nothing else: no CPU, no branch
prediction, no IPC.

## Geometry and constants

| Constant | Value | Meaning |
|---|---|---|
| `SETS` | 128 | Sets. |
| `WAYS` | 4 | Ways per set. |
| Line size | 64 B | 16 words. 32 KiB total, 6 offset bits, 7 index bits, 19 tag bits. |
| `MISS_LATENCY` | 20 | Cycles of memory time after miss detection. |
| Hit latency | 3 (pipelined); 2 (C0 blocking) | Array read, tag compare, word select; the C0 baseline charges two cycles per request. |
| Issue rate | 1 | One request per cycle. |
| Seed | 2506 | `random.Random(2506)` for the traces that need randomness. |
| Requests per trace | 256 | Generated traces only. |

The RTL defaults to a smaller geometry: 8 sets, 2 ways, 4 words per line. The demo runs those
defaults. EXP-002 does not. `harness/tb_exp002.sv` sets 128 sets, 4 ways and 16 words per line, which
is the geometry above, because a different geometry would make the same address a different line on
each side and the comparison would say nothing.

## Configurations

`CONFIGS` is the ladder. Each entry differs from the one above it in exactly one field, except the
last, which changes two.

| Name | Alias | `pipelined` | `mshr` | `merge` | `replay` | `banks` | `store_buf` |
|---|---|---|---|---|---|---|---|
| C0 blocking | CFG-BLOCK | no | 1 | no | no | 1 | no |
| C1 pipelined | CFG-PIPE | yes | 1 | no | no | 1 | no |
| C2 +MSHR4 | CFG-M4 | yes | 4 | no | no | 1 | no |
| C3 +merge | CFG-MERGE | yes | 4 | yes | no | 1 | no |
| C4 +replay | CFG-REPLAY | yes | 4 | yes | yes | 1 | no |
| C5 +4banks | CFG-4BANK | yes | 4 | yes | yes | 4 | yes |

C4 to C5 changes `banks` and `store_buf` together. Report any result from that step as the effect of
the pair, never of banks alone.

Separate configurations exist for the sweeps and for the correspondence run. `CORR` in
`experiments/exp002_model.py` is four MSHRs, merging and replay on, four banks, no store buffer, with
`early` on.

## Traces

Nine generated streams and one eviction stream. All are synthetic. None comes from a real
application.

| Key | Alias | Requests | Distinct lines | What it exercises |
|---|---|---|---|---|
| `hot-word` | TRACE-HOT | 256 | 1 | One line, repeated. Upper bound on merge and early restart. |
| `sequential` | TRACE-SEQ | 256 | 16 | Sixteen lines, each requested sixteen times. |
| `random` | TRACE-RANDOM | 256 | 255 | Independent lines. Almost every request misses. |
| `line-burst` | TRACE-BURST | 256 | 64 | Four requests per line, then the next line. |
| `same-bank` | TRACE-SAMEBANK | 256 | 64 | Four requests per line, with an address map that collides on one bank. |
| `store-load` | TRACE-STORELOAD | 256 | 64 | Half stores, half loads of the same address. |
| `mshr-sat` | TRACE-SAT | 256 | 256 | One request per line. Keeps every MSHR entry occupied. |
| `dep-limited` | TRACE-DEP | 256 | 64 | Matched pair with `independent`: the same addresses, every access dependent. |
| `independent` | TRACE-INDEP | 256 | 64 | Matched pair with `dep-limited`: the same addresses, no dependency. |
| `eviction_trace()` | none | 1024 | 700 | Not in the ladder. Scans 700 lines twice, so some lines hit on the second pass and some were evicted. Only `export_trace.py` uses it. |

`dep-limited` and `independent` are the control pair. A mechanism that only exposes concurrency must
return a zero difference between them.

## Metrics

Counted per request, on the first lookup. A retry caused by a full MSHR is counted in `retry` and
`retry_hits` and never inflates the hit rate.

| Column | Meaning |
|---|---|
| `cycles` | Cycle 0 to the cycle the last response leaves the controller. Drain included. |
| `cyc/req` | `cycles / requests`. |
| `svc` | Mean of response cycle minus acceptance cycle plus one. Excludes queueing. |
| `resp` | Mean of response cycle minus arrival cycle plus one. Includes queueing. |
| `no-mem-req%` | Share of requests that needed no memory request. |
| `merges`, `mshrfull`, `stall`, `retry`, `bconf` | Event counts. |
| `MLP` | Mean occupied MSHR entries per cycle, over the whole interval including empty cycles. |

`svc` and `resp` are different numbers and answer different questions. The authoritative definitions
are in [CLAIMS.md](../CLAIMS.md) and in `results/manifest.json` under `metric_contract`. If this table
and the code disagree, the code is right.

The hit rate must be identical across configurations that share a geometry. A change there is a bug,
not a result.

## Usage

```powershell
python model\cache_model.py
```

Prints the full ladder. Deterministic. Two runs give the same table.

```powershell
python model\export_trace.py
```

Writes the ladder traces plus the eviction trace to `demo/traces/`, one line per request:
`addr we wdata`. The directory is created on first run. No current testbench reads these files.
EXP-002 uses `trace/directed/*.trace` instead, and both sides read those bytes.

## Files

| File | Job |
|---|---|
| `cache_model.py` | The model, the ladder, the trace generators, and `main()` which prints the tables. |
| `export_trace.py` | Writes model traces in the plain text format `addr we wdata`. |

`cache_model.py` also writes `results.md` when run as a script, which is why the report's tables and
the model cannot drift.
