# EXP-002 protocol: model against RTL correspondence

Status: RUN. Every normative section below was fixed before the run. The outcome is recorded at the
end under "Result" and in `results/compare/*/verdict.json`. A comparison whose acceptance criteria
are written after the run is not a comparison, so the criteria above the result section were not
edited after the first run.

## Objective

Establish whether the Python model and the SystemVerilog RTL implement the same machine, and if they
do not, name the first event where they differ, the state that differs, and the architectural rule
responsible. A matching cycle total is not the objective and is never accepted as evidence.

The governing rule for this experiment:

> Agreement of output is not evidence of agreement of mechanism. Two machines can produce identical
> totals while accepting, merging, replaying and completing differently.

## Deliverables

1. `results/compare/transactions_model.jsonl` and `transactions_rtl.jsonl`, one record per request.
2. `results/compare/events_model.jsonl` and `events_rtl.jsonl`, one record per checkpoint event.
3. `results/compare/verdict.json`: functional pass or fail, temporal divergence list, first
   divergence with cause, and the accounting check.
4. A section of Part 5 that reports the verdict and, if it failed, the cause rather than a total.

## Transaction record

One record per request, for both sides. Field names are identical on both sides so a diff is a join
on `request_id`.

| Field | Meaning | Required |
|---|---|---|
| `request_id` | Trace sequence number, stable across both sides | yes |
| `address` | Byte address | yes |
| `operation` | read or write | yes |
| `write_data` | Payload for a write, null otherwise | yes |
| `response_data` | Data returned, null for a write | yes |
| `response_status` | one of: ok, merged_into, replayed | yes |
| `accept_cycle` | Cycle the controller accepted it | yes |
| `complete_cycle` | Cycle the response left the controller | yes |
| `mshr_primary` | `request_id` of the request that owns the miss, or self | yes |
| `accept_order` | Position in the acceptance sequence | yes |
| `complete_order` | Position in the completion sequence | yes |

### Merge mapping rule

A merged request keeps its own identity. It records `response_status = merged_into` and
`mshr_primary` set to the primary request's `request_id`. The primary records `mshr_primary = self`.
Neither side is allowed to collapse a secondary miss into the primary, and a record count that
differs from the trace length is an immediate fail, not a rounding difference.

## Two layers of equivalence, never mixed

### Functional equivalence, mandatory

| Test | Pass condition |
|---|---|
| Accounting | accepted = completed + outstanding, every cycle |
| Identity | exactly one transaction record per trace request, both sides, same `request_id` set |
| Data | `response_data` identical for reads, `write_data` identical for writes |
| Status | `response_status` identical, and every `merged_into` target exists |
| Ordering | `accept_order` and `complete_order` respect the same ordering contract, stated in Part 3.1 |
| No phantom traffic | no request served that is not in the trace, and none dropped |

Any single failure here ends the experiment with a functional verdict of FAIL. Functional failure is
not a timing disagreement and must never be reported as one.

### Temporal equivalence, reported separately

| Test | Pass condition |
|---|---|
| Acceptance | `accept_cycle` identical for all requests |
| Allocation | MSHR allocation cycle identical |
| Memory issue | memory request cycle identical |
| Refill | refill completion cycle identical |
| Response | `complete_cycle` identical |

Temporal equivalence is only required where the model claims cycle accuracy. Where it is not
achieved, the report states the first cycle that differs and does not describe the model as cycle
accurate afterwards.

## Checkpoints and event schema

Both sides emit the same event stream, because a divergence can only be localised if both sides can
speak about the same points.

| # | Checkpoint | Emitted when |
|---|---|---|
| 1 | arrival | The workload makes a request available |
| 2 | accept | The controller takes the request into stage 1 |
| 3 | lookup | Tag compare completes, bank selected |
| 4 | mshr | Allocate, hit existing entry (merge), or refuse |
| 5 | mem_issue | Memory request leaves the controller |
| 6 | refill | Fill write into the data array, or write-back |
| 7 | complete | Response leaves the controller |

Event record: `cycle`, `request_id`, `event_type`, `stage`, `state`. The `state` field carries the
fields that matter for that checkpoint, in a fixed order documented in Part 3.1, so that the first
differing field can be named rather than guessed.

## Divergence report, five required items

When the first mismatch appears, the report must state:

1. The last event that matched on both sides, with cycle and request.
2. The first event that did not match, with cycle and request.
3. The first `state` field that differs, with both values.
4. The architectural rule that governs that field, quoted from Part 3.1.
5. The root cause, if established. If not established, the word unknown, plus the experiment that
   would settle it. A guess is not allowed here.

"The transaction 7 differs" is not a report.

## Directed sequences

Sixteen requests chosen for what they exercise, not for how they look. Five sequences, run as
separate experiments, because one sequence cannot produce all of these with reliable timing.

| Sequence | Target scenarios | How the sequence forces it |
|---|---|---|
| EXP-002a, primary and secondary | Independent miss, same-line secondary miss, merge mapping | Request 0 misses line A. Request 1 reads A+4 while the fill is in flight, so it must merge. Request 2 reads line B, independent |
| EXP-002b, exhaustion | MSHR exhaustion, refusal path, replay or stall | Four distinct lines requested while the table is full at four entries. The fifth request must be refused, and the side's refusal policy must be visible in the event stream |
| EXP-002c, refill against lookup | Structural hazard on one port | A refill completes in the same cycle a lookup hits the same bank, which is the only conflict that exists at one request per cycle |
| EXP-002d, store and load | Store-to-load forwarding, store buffer occupancy | A write is followed immediately by a read of the same address, then a read of a different address in the same line |
| EXP-002e, backpressure | Response backpressure, simultaneous allocate and release | Memory is configured to return responses on a slower schedule, and a completion is scheduled in the same cycle as an allocation |

Each sequence's request list is checked into `trace/directed/exp002a.trace` and so on, in a text
format both sides parse. The trace file hash goes in the manifest, and the same file is passed to the
model and the RTL. A sequence that turns out not to produce its target scenario is a failed
experiment, reported as such, not silently retimed until it does.

## Accounting invariant

Checked every cycle on the RTL and at the model's event stream:

```
accepted = completed + outstanding
```

At the end of a sequence, `outstanding` must be 0 and `accepted` must equal the trace length, on both
sides. A violation is a functional failure and is reported before any timing comparison is discussed.

## Prohibitions

- Do not adjust the model to match the RTL before the root cause of a divergence is known. If the RTL
  is wrong, the model's job is to reveal that, and a model tuned to imitate the RTL loses that
  ability.
- Do not accept an aggregate match. Cycles per request can match while every transaction differs.
- Do not compare traces that were not the same bytes. The hash in the manifest is the proof.
- Do not report a functional failure as a timing difference, or the reverse.

## Initial state

Both sides start from the same state: cache empty (every line invalid), memory initialised from the
same pattern, `request_id` sequence identical, no warm-up. Cold start is sufficient for functional
correspondence and it avoids a warm-up policy that would have to be identical on both sides to be
meaningful.

This is a policy choice, recorded as such. The initial-state policy and the measurement-window policy
are separate decisions, listed in `CLAIMS.md` under measurement policy. They are not defaulted
implicitly by the model.

## Acceptance table

| Item | Condition |
|---|---|
| Input | Both sides consume the same trace file, hash recorded |
| Initial state | Empty cache, initialised memory, identical on both sides |
| Transaction accounting | No lost, no duplicated request, invariant holds every cycle |
| Functional comparison | Zero mismatch across all six functional tests |
| Ordering | Both sides obey the ordering contract stated in Part 3.1 |
| Timing comparison | Divergence recorded per checkpoint, reported per layer |
| Debuggability | First differing event and first differing state field identified |
| Reproducibility | Same input, same configuration, same output on a rerun, both sides |

## Shared trace format

One text file per sequence, `trace/directed/exp002a.trace` through `exp002g.trace`. Both sides parse
this exact file. The file is what the manifest hashes, so there is no second encoding to drift.

```
# comment, ignored
rid addr we wdata arrival
0 0x00000000 0 0x00000000 0
1 0x00000004 0 0x00000000 1
```

- `rid` decimal, `addr` and `wdata` hexadecimal with `0x`, `we` is `0` for a read and `1` for a write,
  `arrival` decimal and is the cycle the request becomes available to the controller.
- A missing fifth field means `arrival = rid`.
- Byte enables are fixed at `4'hF`: every write covers a whole word. The model has no byte-enable
  path, so a partial write would compare a field one side does not have. The RTL is exercised with
  byte enables by the demonstration testbench instead, which is a different experiment.
- `wdata` is read only when `we = 1`. It is required on every line so the file has one shape.

## Common configuration

Two machines with different geometry cannot be compared on the same trace: the same address is a
different line, so the hit and miss sets differ before timing is discussed. The comparison therefore
runs at one geometry, the model's, because that is the geometry the claims are about.

| Side | Setting |
|---|---|
| Model | `Cfg("CORR", pipelined=True, mshr=4, merge=True, replay=True, banks=4, store_buf=False, early=True, preload_lines=0)` |
| RTL | `cache_top #(.SETS(128), .WAYS(4), .LINE_WORDS(16), .MSHR_N(4))`, memory streams 16 beats one per cycle with the last beat 20 cycles after the request |

The memory schedule is a property of the experiment, not of either implementation, so it is
set to express what the model's `MISS_LATENCY` means: the cycle the whole line is in the
cache. The model has one fill event per line at that cycle. The RTL streams sixteen beats
and its last beat is the one the model's event is compared against.

One qualification, established by the run and recorded rather than hidden: "20 cycles after
the request" holds per request only when one fill is in flight. The harness drives one word
per cycle on a single response bus, so with four concurrent misses the second, third and
fourth fills finish 17 cycles apart. The model has no refill bandwidth term and completes
every fill 20 cycles after its own miss. This is the largest single difference between the
two sides and it is a simplification on the model's side, not a defect in the RTL.

`early=True` and not the default: the RTL keeps a valid bit per word and answers a request
as soon as its own word has arrived, so the configuration that describes the RTL is the one
with early restart. Choosing the default here would compare two different machines and
report a difference that is already known.

Why the model's geometry and not the demonstration's 8 sets by 2 ways by 4 words: the demonstration
geometry exists because a course assignment set it, and no claim in `CLAIMS.md` is stated at it. The
RTL is parameterised, and it was verified at the larger geometry before this experiment ran: the
seven demonstration scenarios still report zero errors with `SETS=128`, `WAYS=4`, `LINE_WORDS=16`
and latency 20.

The mechanisms the RTL carries but the model does not, listed here so a divergence is not mistaken
for a bug in the comparison:

| RTL mechanism | Model equivalent | Consequence expected |
|---|---|---|
| Store buffer, pushed but never committed or forwarded | none, `store_buf=False` | none. The buffer is observationally inert |
| Per-word valid bits and early restart | `early=True` | none. Both sides answer on the requested word |
| One in-flight refill burst tracked at a time | none | a second concurrent refill may diverge |
| Dirty line eviction without write-back | none | unreachable: the directed traces touch at most eight lines of 512 |
| Four banks masked by the refilling bank | `banks=4`, conflict against stage-1 reads | possible temporal divergence |
| Refill bandwidth: one word per cycle on one bus, so concurrent fills serialise | none. Every fill completes 20 cycles after its own miss | a request that merges on one side may hit on the other whenever two or more fills overlap |

## Initial state and memory

Both sides start with every line invalid, no preload, no warm-up. Memory is a function, not a file:
word at byte address `a` holds `a ^ 0xA5A5A5E5`, the pattern the demonstration testbench already
uses. A side that cannot reproduce that value on a cold read is reporting a defect, not a difference
of convention.

Because response data is part of the transaction record, the model gains a data path for this
experiment only. The directed traces never evict a line, so "last store to this address, else the
memory pattern" is exact for them and needs no write-back model.

## Record schema

JSONL, one object per line, keys in this order, identical on both sides. Fields are never reordered
and never renamed, because the comparator joins on `request_id` and diffs the rest positionally.

| Key | Type | Present |
|---|---|---|
| `request_id` | int | both |
| `address` | int | both |
| `operation` | `"read"` or `"write"` | both |
| `write_data` | int or null | both |
| `response_data` | int or null | both |
| `response_status` | `"ok"`, `"merged_into"` or `"replayed"` | both |
| `accept_cycle` | int | both |
| `complete_cycle` | int | both |
| `mshr_primary` | int | both |
| `accept_order` | int | both |
| `complete_order` | int | both |

`mshr_primary` is the request's own `request_id` when it owns its miss, including a request that hits.
A secondary miss records the owner's `request_id` and `response_status = "merged_into"`.

Event records are `cycle`, `request_id`, `event_type`, `stage`, `state`. `event_type` is one of
`arrival`, `accept`, `lookup`, `mshr`, `mem_issue`, `refill`, `complete`. `state` is an object whose
keys are fixed per type, in this order, so the first differing field can be named:

| `event_type` | `state` keys |
|---|---|
| `arrival` | `queue_depth` |
| `accept` | `bank` |
| `lookup` | `hit`, `set`, `way` |
| `mshr` | `action`, `entry`, `primary` |
| `mem_issue` | `line` |
| `refill` | `line`, `beat`, `of` |
| `complete` | `status` |

`action` is `allocate`, `merge` or `refuse`. `way` is `-1` on a miss. `beat` counts from 1.

## Runner

```
python experiments/exp002_model.py trace/directed/exp002a.trace
python harness/exp002_rtl.ps1 trace/directed/exp002a.trace
python experiments/exp002_compare.py exp002a
```

`exp002_compare.py` writes `results/compare/verdict.json` and exits non-zero on a functional FAIL, so
a failing sequence stops the unit rather than being summarised away.

## Result

Run on five pre-registered directed sequences of sixteen requests, plus two control sequences added
after the first run, each with its prediction written into the trace file before it ran. Functional
and temporal results are kept apart, as required.

| Sequence | Functional | Failing test | First divergence |
|---|---|---|---|
| `exp002a` | PASS | none | lookup, request 0, model cycle 1 against RTL cycle 2 |
| `exp002b` | FAIL | status | lookup, request 0, model cycle 1 against RTL cycle 2 |
| `exp002c` | FAIL | status | lookup, request 0, model cycle 1 against RTL cycle 2 |
| `exp002d` | PASS | none | lookup, request 0, model cycle 1 against RTL cycle 2 |
| `exp002e` | FAIL | status | lookup, request 0, model cycle 1 against RTL cycle 2 |
| `exp002f` | PASS | none | lookup, request 0, model cycle 1 against RTL cycle 2 |
| `exp002g` | FAIL | status | lookup, request 0, model cycle 1 against RTL cycle 2 |

Accounting, identity, ordering and phantom traffic pass on both sides of all seven sequences, and data
passes everywhere. Four sequences fail, all on the status test, and they run in **both directions**:
in `exp002b` and `exp002e` the RTL records a merge where the model records a hit, and in `exp002c` and
`exp002g` the model records a merge where the RTL records a hit. The causes below are two, not one.

### What each failure is caused by

**Refill bandwidth, `exp002b` and `exp002e`.** The model completes every fill 20 cycles after its own
miss, in parallel with every other fill. The harness streams one word per cycle on the single memory
response channel of `cache_top`, so concurrent fills serialise. Measured on `exp002b`, the last beat of
the four early misses lands at model cycles 21, 22, 23, 24 but at RTL cycles 22, 39, 56 and 73, one
fill every seventeen cycles. Line 12, the line the two disputed requests read, is filled at model cycle
43 and never within the RTL run, so request 10 hits the model at cycle 45 and misses the RTL at cycle
46, and request 13 hits at 48 against 77. The model has no refill bandwidth term, which is a
simplification on the model's side and is listed in the mechanism table above.

**Conflict resolution order, `exp002c` and `exp002g`.** The two sides resolve a refill and a lookup
that want one bank differently, and both resolutions are in the source, not inferred from the logs.
The model, on a collision, delays the fill by one cycle and counts a `conflict`. The RTL raises
`bank_busy` for the bank being refilled (`cache_top.sv:351`) and the arbiter refuses to grant any
request to that bank while it is raised, so the lookup is deferred for the whole burst.

Two consequences, one per sequence.

In `exp002c` the deferral carries the lookup past the end of the fill: request 4 compares at model
cycle 42, with the fill at 44, and merges, while the RTL compares at 49, with the fill finished at 45,
and hits. In `exp002g` the consequence is larger and is the sharpest result of the experiment: two
secondary misses sit inside one fill. The model compares at cycles 9 and 11 while its line is
unfilled, records both as `merged_into` primary 0, and answers at 10 and 12. The RTL defers both
lookups to cycles 25 and 26, by which time word 2 has arrived at cycle 9 and `word_v` marks it valid,
so both are plain hits. The model over-reports merges whenever the lookup is deferred past
the arrival of the word being read. Its early-restart configuration is therefore not the same mechanism
as the RTL's: in the RTL an early-arriving word makes a later request a **hit**. In the model early
restart only shortens the response of a request already classified as a secondary miss. That gap is a
defect of the model relative to this RTL and it is the clearest single finding of EXP-002.

**`exp002f`, the control for refill bandwidth,** and **`exp002g`, the control for merge
classification,** were both written after the failures, each with its prediction in the trace file
before the run. `exp002f` predicted agreement once the competing fills were removed, and got it:
sixteen accepts of sixteen match, every request after the fill is `ok` on both sides, functional PASS.
That confines the refill-bandwidth cause and does not, by itself, say anything about merging, because
no request in it merges.

`exp002g` predicted that both sides would merge the two mid-fill requests, with the same primary, and
**the prediction failed**: the model merges both, the RTL merges neither. A failed prediction on a
control is a result, not a retry: the trace was not adjusted afterwards, and the failure is what
identified the early-restart classification gap above.

Temporal: all sixteen lookups diverge in every sequence, and so does every completion except four in
`exp002d`, which coincide exactly. The floor is one cycle, and in `exp002d` and `exp002f`, where
nothing stalls, every one of the sixteen lookups is exactly one cycle later. Where the controller
stalls, everything downstream shifts with the stall, so the gap at a later lookup reaches 10 cycles on
`exp002a`, 29 on `exp002b`, 12 on `exp002c`, 30 on `exp002e` and 16 on `exp002g`, and the largest
completion gap is 64 cycles, on `exp002e`. The cause of the one-cycle floor is structural and named in
CL-018: the model performs the array read in the acceptance cycle, while the RTL registers S1, then S2,
so its tag compare happens one cycle later. The widening is the serialised refills plus the replay
round trip after a refusal, measured but not decomposed.

What the experiment establishes: the model and the RTL agree on all six functional tests for three of
seven directed sequences, and the four disagreements reduce to two causes, both named and both traced
to a specific line of each implementation. One of them, the early-restart classification gap, is a
genuine defect in the model: it counts as a merge a request the RTL serves from the array. What the
experiment does not establish is RTL correctness on the refusal path under overlapping fills, which
needs either a model with a refill bandwidth term or a memory that accepts concurrent bursts.

Two defects in the harness were found by running it and are recorded rather than smoothed over. The
first run used a first-beat latency of 20, so a line completed 35 cycles after its request while the
model completes it at 20. That was fixed before any verdict was written. The second is the serialised
refill described above, which is a property of the memory model and not of the controller and is
therefore left in place, documented, with `exp002f` as the control that bounds its effect.

Reproducibility: rerunning either side on the same trace produces byte-identical record files.

## What would make this experiment inconclusive

- The RTL cannot be instrumented at a checkpoint without changing its behaviour.
- The trace format cannot be shared, so the two sides are not demonstrably reading the same bytes.
- A functional mismatch exists and its cause cannot be localised within the checkpoints, in which
  case the model's claim to cycle accuracy is withdrawn and the report says only that the totals
  disagree for an unknown reason.
