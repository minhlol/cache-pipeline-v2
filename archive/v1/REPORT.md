# Cache Pipelining and Hazard Prevention: Controller and CPU Pipelines

**Interim research report — 2026-12-03, revision 2026-12-04**  
**Status:** superseded by [REPORT-VI.md](REPORT-VI.md), the merged Vietnamese report that is submitted. This file is kept for its English treatment of the separate MIPS CPU track.  
**Scope:** English, course-scale report with two separate evidence tracks: an abstract cache-controller model and a MIPS CPU RTL implementation. No target venue is specified. The 2026-12-04 revision adds the completed model-to-RTL correspondence result (Section 3.5) and removes the statements that the simulator was unavailable and the comparison unrun.

## Abstract

This report examines pipelining and hazard handling at two distinct levels. The first is a deterministic cycle model of a simplified, non-blocking L1 cache controller, evaluated with a six-configuration ladder and separate MSHR-capacity and bank-count sweeps on nine synthetic traces of 256 requests each. On TRACE-RANDOM, pipelining with one MSHR does not improve the total cycle count, while increasing capacity from one to four MSHRs reduces cycles per request from 21.93 to 5.52. The model results show trace-dependent effects from merging, replay, and banking, but the next limiter beyond 32 MSHRs remains unidentified. The second track analyzes hazard handling in a separate five-stage MIPS CPU RTL: forwarding and load-use interlocking handle data dependencies, static not-taken prediction handles control flow, separate instruction and data paths avoid a shared-memory conflict, and a D-cache read miss stalls the whole pipeline. The CPU's blocking cache is not the non-blocking cache model, so results from one track are not transferred to the other. Neither track has sufficient functional verification for a performance claim. The report also reports a completed model-to-RTL comparison of the cache controller on seven directed sequences: three agree on every functional test, four disagree on hit-versus-merge with two causes identified, one of which is a defect in the model's early-restart accounting, and the model is one cycle fast wherever the controller does not stall, so no cycle-accuracy claim is made. The report prioritizes self-checking hazard tests and the remaining correspondence work before added hardware mechanisms.

## 1. Research questions and status

1. **How do pipelining, MSHR capacity, merging, replay, and banking affect this controller model?** The six-configuration model ladder addresses this question, with a two-field caveat for its final configuration.
2. **How does MSHR capacity affect throughput under the tested request streams?** The MSHR sweep addresses this question; it does not identify the limiter beyond 32 entries.
3. **Do the observed effects depend on the trace?** The dependency control and independent stream provide narrow contrasts, not evidence about general workload classes.
4. **Does the model correspond to the RTL?** Partly, and not in timing. On seven directed sequences the two implementations agree on every functional test in three and disagree in four, and each disagreement is attributed in Section 3.5; one of the two causes is a defect in the model. The model's tag compare is one cycle early wherever nothing stalls, so the model is not cycle accurate against this RTL.
5. **How does the MIPS CPU RTL handle instruction-pipeline hazards?** Section 6 analyzes this separate design and distinguishes its data, control, structural, and cache-miss behavior from the abstract cache-controller model.
6. **Which improvements are justified next?** Sections 5 and 6 compare research-backed options with the current evidence and separate immediate validation work from conditional hardware changes.

## 2. Experimental setup

The Python model represents a 128-set, four-way cache with 64-byte lines, a 20-cycle memory miss latency, and an issue rate of one request per cycle. The trace generator produces nine deterministic streams of 256 requests using seed 2506. Eight streams are read-only; `store-load` contains 128 stores and 128 loads. The default experiment starts with an empty cache and includes the drain through the final response. The full geometry, trace characteristics, and metric definitions are recorded in the [manifest](./results/manifest.json).

The primary ladder is `C0` through `C5`, the short names used in `results.md` for `CFG-BLOCK`, `CFG-PIPE`, `CFG-M4`, `CFG-MERGE`, `CFG-REPLAY`, and `CFG-4BANK`, respectively. It adds pipelining, four MSHRs, merging, replay, then four banks. The last step also enables the store buffer, so the `C4`–`C5` ladder comparison cannot isolate banking. The separate bank sweep holds the store buffer disabled at every bank count, alongside fixed MSHR, merge, and replay settings.

The main throughput metric is cycles per request (`cyc/req`), computed as interval cycles divided by requests. MLP is the mean number of occupied MSHRs over the full interval, including empty cycles. Service time (`svc`) begins at acceptance; response time (`resp`) begins when the request becomes available and therefore includes queueing. These metrics are not interchangeable.

## 3. Results

### 3.1 Configuration ladder

| Claim | Comparison | Observed result and bounded interpretation |
|---|---|---|
| CL-001 | `C0` against `C1`, TRACE-RANDOM | 5612 against 5613 cycles (21.92 against 21.93 cycles/request). Pipelining alone did not improve this trace. |
| CL-002 | `C1` against `C2`, TRACE-RANDOM | Increasing MSHRs from 1 to 4 reduced cycles/request from 21.93 to 5.52, a factor of 3.97. |
| CL-003 | `C0` against `C1`, TRACE-HOT | Cycles/request fell from 2.08 to 1.09, while mean service time rose from 2.1 to 3.1 cycles. Throughput and per-request service time move in different directions here. |
| CL-011 | `C0` through `C4`, TRACE-DEP | `C0` took 5867 cycles; the four named pipelined configurations took 5868. All round to 22.92 cycles/request. This is one synthetic dependency control, not a general result for dependent workloads. |
| CL-012 | `C0` through `C5`, TRACE-INDEP | Total cycles were 1792, 1580, 528, 528, 423, and 435. Replay improved this trace; the final paired change regressed by 12 cycles and is not attributed to banks alone. |

These comparisons support workload-conditional conclusions. They do not establish that one mechanism is universally useful or that the ladder’s final result is a pure bank effect. The underlying per-trace output is in [results.md](./results.md).

### 3.2 MSHR capacity

The re-executed one-axis sweep changes only MSHR capacity on TRACE-RANDOM. Merge and replay are disabled.

| MSHRs | Cycles/request | Achieved MLP |
|---:|---:|---:|
| 1 | 21.93 | 0.91 |
| 2 | 11.01 | 1.90 |
| 4 | 5.52 | 3.84 |
| 8 | 2.79 | 7.70 |
| 16 | 1.45 | 14.92 |
| 32 | 1.09 | 19.88 |

The capacity increase improves cycles per request through 32 entries, but the gains do not continue as a simple halving rule. The project correctly rejects that rule at 16 and 32 entries (CL-007). At 32 entries, zero MSHR-full events show that the table was not exhausted; they do not identify what limits throughput next (CL-009). The available evidence does not distinguish among memory latency, bank conflicts, issue bandwidth, or other candidates.

### 3.3 Bank count

The separate bank sweep holds MSHR capacity at four, enables merging and replay, and keeps the store buffer disabled. The endpoint comparisons are recorded in CL-010; the full one-axis output is [sweep_banks.json](./results/sweep_banks.json).

| Banks | TRACE-RANDOM | TRACE-BURST | TRACE-SAMEBANK |
|---:|---:|---:|---:|
| 1 | 5.52 | 1.55 | 1.55 |
| 2 | 5.46 | 1.36 | 1.55 |
| 4 | 5.44 | 1.36 | 1.55 |
| 8 | 5.44 | 1.36 | 1.36 |

Values are cycles per request. The random-trace change from one to eight banks is 1.45%; the burst-trace change from one to two banks is 12.26%, with no further change at four or eight. The same-bank trace changes only at eight banks. The outcomes depend on the trace and do not support a general claim that more banks produce a proportional improvement.

### 3.4 Controls and RTL evidence

The preloaded TRACE-HOT control produced 258 cycles, 256 hits, zero misses, and zero MSHR-full events at each tested capacity from one to 32 entries (CL-017). The preload test also verified that the default, cold-start ladder retained all 54 stored configuration/trace cells.

The existing RTL smoke log records 24 responses, 14 memory requests, and zero reported errors (CL-004). This shows that the demo run drained; it does not establish functional correctness or equivalence with the Python model. Earlier versions of this report said the manifest listed `iverilog` as unavailable and that the accounting invariant and transaction-level comparison were unrun. Both have since changed: Icarus Verilog 14 is installed and the manifest still records the toolchain, the accounting invariant is now checked every cycle on both sides, and the transaction-level comparison has run. The property and coverage tests of EXP-005 remain unrun. Section 3.5 reports the comparison.

### 3.5 Model against RTL correspondence

EXP-002 ran on seven directed sequences of sixteen requests each: five pre-registered scenarios and two controls, each control carrying its prediction inside the trace file before it ran. Both sides consumed the same trace file, emitted one record per request and one event per checkpoint, and were compared in two layers that are never mixed: functional equivalence, which must be zero mismatch, and temporal equivalence, which is reported separately and never turned into a functional verdict.

| Sequence | Target scenario | Functional | Model cycles |
|---|---|---|---:|
| `exp002a` | primary and secondary miss, merge mapping | PASS | 67 |
| `exp002b` | MSHR exhaustion and the refusal path | FAIL, status | 52 |
| `exp002c` | refill against lookup on one port | FAIL, status | 68 |
| `exp002d` | store then load on one line | PASS | 105 |
| `exp002e` | allocate and release in one cycle | FAIL, status | 90 |
| `exp002f` | control: one fill, nothing stalls | PASS | 62 |
| `exp002g` | control: merge under one fill | FAIL, status | 60 |

Accounting, identity, ordering and phantom-traffic tests passed on both sides of all seven sequences, and the data test passed everywhere. Accepted equalled completed with zero outstanding at the end of each sequence on both sides, so no request was lost or duplicated. All four failures are on the status test, and they run in **both directions**: in `exp002b` and `exp002e` the RTL records a merge where the model records a hit, and in `exp002c` and `exp002g` the model records a merge where the RTL records a hit. There are two causes, and they are read from the sources rather than guessed from the logs.

**Refill bandwidth, `exp002b` and `exp002e`.** The model completes every fill 20 cycles after its own miss, in parallel with every other fill. `cache_top` has a single memory-response channel, one word per beat, so concurrent fills serialise. Measured on `exp002b`, the last beat of the four early fills lands at model cycles 21, 22, 23 and 24 but at RTL cycles 22, 39, 56 and 73, one fill every seventeen cycles. The line the two disputed requests read is filled at model cycle 43 and never within the RTL run, so request 10 hits the model at cycle 45 and misses in the RTL at 46.

**Conflict resolution order, `exp002c` and `exp002g`.** When a refill and a lookup want one bank, the model delays the fill by one cycle and counts a conflict, while the RTL raises `bank_busy` for the refilling bank (`cache_top.sv:351`) and its arbiter refuses a grant to any source targeting that bank (`bank_arbiter.sv`, `candidate[b] = req_valid[b] && !bank_busy[req_bank[b]]`), so the lookup is deferred for the whole burst instead. In `exp002c` the deferral carries request 4 past the end of the fill: the model compares at cycle 42, with the fill at 44, and merges, while the RTL compares at 49, with the fill finished at 45, and hits. In `exp002g` the consequence is larger and is the sharpest result of the experiment: with two secondary misses inside a single fill, the model compares at cycles 9 and 11, records both as merged into primary 0, and answers at 10 and 12, while the RTL defers both lookups to cycles 25 and 26, by which time word 2 arrived at cycle 9 and `word_v` marks it valid, so both are ordinary hits.

That last case names a defect in the model. Its early-restart configuration shortens the *response* of a request already classified as a secondary miss; it does not let an early-arriving word turn that request into a hit. This is read from the model source rather than inferred from the logs: `cache_model.py`'s hit test consults only the tag, and `early` changes the response cycle, while `cache_pipeline.sv`'s compare also tests `word_v`, the per-word valid bit. So wherever a lookup is deferred past the arrival of the word it needs, the model over-reports merges. This is why the earlier version of this report was wrong to say that the merge rule was not implicated: the two sides do classify the same request differently, and the reason is the early-restart accounting, not the merge rule's own logic.

The two controls were added after the failures, each with its prediction written before the run. `exp002f` predicted agreement once the competing fills were removed, and got it: sixteen accepts of sixteen, every request after the fill `ok` on both sides. That confines the bandwidth cause. `exp002g` predicted that both sides would merge the two mid-fill requests into the same primary, and **the prediction failed**; the trace was not adjusted afterwards, and that failure is what identified the early-restart gap.

Temporal equivalence is not achieved. All sixteen lookups diverge in every sequence, and so does every completion except four in `exp002d` that coincide. In `exp002d` and `exp002f`, where the controller never stalls, every lookup is exactly one cycle later in the RTL. Where it does stall, the whole downstream shift moves with the stall and the gap at a later lookup reaches 10 cycles on `exp002a`, 29 on `exp002b`, 12 on `exp002c`, 30 on `exp002e` and 16 on `exp002g`, with a largest completion gap of 64 cycles. The one-cycle floor is structural and read from the source: the model performs the array read in the cycle it accepts a request, while `cache_pipeline` registers S1 and then S2, so its tag compare lands one cycle later. The model is therefore not cycle accurate against this RTL, and no matching aggregate cycle count is offered as evidence of correspondence.

What the comparison establishes is narrower than equivalence and sharper than a total: three of seven sequences agree on every functional test, and the four disagreements reduce to two causes, each traced to a named line of each implementation, one of which is a defect in the model. What it does not establish is RTL correctness on the refusal path when fills overlap, which needs either a model with a refill-bandwidth term or a memory that accepts concurrent bursts.

## 4. Interpretation

The clearest result is that pipelining and non-blocking miss capacity are distinct. On TRACE-RANDOM, pipelining at one MSHR leaves the cycle count essentially unchanged, while four MSHRs substantially reduce cycles per request. On TRACE-HOT, pipelining improves throughput but raises mean service time; queueing further separates response time from service time. A single “latency” number would conceal these different effects.

The capacity curve also has a boundary: 32 MSHRs are not fully occupied on average, and the MSHR-full counter is zero, yet MLP remains below capacity. The current measurements identify the symptom but not the next bottleneck. Similarly, the bank sweep shows trace-specific sensitivity rather than a universal scaling law. These observations are useful as model findings, but they are not validated against the RTL: the correspondence of Section 3.5 covers the directed sequences only, not these nine synthetic sweeps, and none of it is a real workload.

## 5. Research-informed solution analysis

The literature and the current results support a staged validation plan before a new cache
mechanism is added. The cited designs solve different bottlenecks under different workloads; none
establishes which mechanism is best for this controller.

### 5.1 Establish correctness and model-to-RTL correspondence first

This was the highest-priority item and it has now been done rather than proposed. Section 3.5 reports
the result: seven directed sequences, three passing every functional test, four failing on the
hit-versus-merge outcome with both causes identified, and a one-cycle timing offset with a named
structural cause. One of the two causes is a defect in the model, not in the RTL: early restart
shortens a response in the model but does not turn a merge into a hit. The protocol, the traces, the
two emitters and the comparator are all in the repository, so the comparison can be rerun rather than
taken on trust.

What the comparison did not settle is RTL correctness where fills overlap, because the model has no
refill-bandwidth term. The next step is therefore not a new mechanism but two bounded changes: fix the
early-restart classification so a request whose word has arrived is reported as a hit, and either add
a bandwidth term to the model or give the harness a memory that accepts concurrent bursts. Either
makes the refusal path testable. This remains the prerequisite to resolving CL-014 and the EXP-003
port intervention.

The functional programme from CL-015 is now partly a gate. The accounting invariant,
`accepted = completed + outstanding`, is checked every cycle on both sides of all seven sequences by the
comparator, and a violation stops the unit rather than being reported as a timing difference. Still
open from that programme: the exactly-once response property under stated progress assumptions, and
directed coverage for reset during activity. SymbiYosys documents bounded and unbounded safety checks,
cover generation, and liveness tasks [S4]. It is a candidate verification flow, not a confirmed
drop-in for this RTL; frontend support and environment assumptions must be checked before relying on
a proof result.

### 5.2 Improve workload coverage without overclaiming

The current nine traces are short and synthetic, with one mixed store/load stream. The SPEC CPU2017
benchmark guidance treats a benchmark as a defined, reproducible workload that checks correct
results, and recommends workloads derived from real applications where practical. It also cautions
that a standard suite is not a substitute for the workload of interest [S5].

For this request-level model, the practical next step is a small trace matrix that preserves the
existing directed controls while adding longer traces, multiple seeds, more store/load mixes, and
application-derived address streams. SPEC binaries cannot be treated as direct cache-controller
inputs: a separate execution or tracing path is needed, and the resulting trace semantics must be
documented. Keep cold-start and preloaded runs distinct. Do not pool unlike traces into one average
until the target workload and weighting are justified [judgement].

### 5.3 Scale MSHRs only after identifying the bottleneck

The current sweep supports a capacity effect on the tested streams, but CL-009 remains
INCONCLUSIVE: zero MSHR-full events at 32 entries does not identify what limits performance next.
Tuck, Ceze, and Torrellas study a hierarchical design with per-bank MSHRs and a shared MSHR
structure for high memory-level parallelism; their results also discuss lookup bandwidth and
bank-related lock-up, rather than treating entry count as the only design variable [S1]. Asiatici
and Ienne explore a cuckoo-hash miss table for a much larger number of outstanding requests in
bandwidth-bound FPGA workloads [S2].

Neither design should be copied into this small controller on the evidence available. First add
stall-cause and occupancy instrumentation, then test whether lookup bandwidth, bank lock-up, refill
bandwidth, or request issue limits the measured cases. A per-bank/shared MSHR design becomes a
candidate only if those measurements implicate MSHR lookup or imbalance. The FPGA hash-table design
is a poor immediate fit because its scale and workload assumptions differ substantially from this
single-cache study [judgement].

### 5.4 Keep bank and store-buffer interventions separate

The existing bank-only sweep holds the store buffer disabled, so it is the clean experiment for
CL-010. The `CFG-REPLAY` to `CFG-4BANK` ladder comparison changes both bank count and store-buffer
enablement; it cannot establish a bank-only effect. Preserve the one-axis sweep and report the
store-buffer intervention separately.

The BARS proposal addresses bank conflicts by adding a parity bank that can reconstruct conflicted
reads. Its source reports preliminary CACTI results and also identifies added control, parity-write,
and power costs [S3]. This is a research alternative, not a recommendation for the present design:
first show that conflicts are a limiting cause on relevant traces, then compare the simpler bank
count sweep against a more complex port-emulation design.

### 5.5 Treat load/store support as a separate correctness problem

The project has one mixed store/load trace, so it does not yet support broad claims about forwarding
or store-buffer behavior. BOOM's load/store-unit documentation illustrates the additional state and
checks used in an out-of-order core, including load and store queues, address/data validity,
store-to-load forwarding, and replay after ordering failures [S6]. That design is not a performance
proxy for this controller and should not be transplanted wholesale.

The appropriate next step is narrower: add directed same-address and different-address store/load
sequences, verify returned values and ordering, and measure store-buffer effects with bank count
fixed. Expand to more realistic queues only if the intended processor model requires them
[judgement].

### 5.6 Defer refill-response optimizations

The existing results include critical-word-first and early-restart model runs, but they are not
represented as supported claims in the claim ledger. Keep them explicitly exploratory. The model
indicates that their response-time effects vary by trace. An earlier version of this report said that
early restart needs per-word return state the RTL lacks; that is wrong, and it matters because it
justified excluding the mechanism from the comparison. `cache_pipeline.sv` keeps a valid bit per word
and answers a request as soon as that word has arrived, so the correspondence run used the model's
early-restart configuration as the one that describes the RTL. Add either mechanism to the claim
ledger only after measuring its data-valid and refill behaviour separately from total cycle count.

### 5.7 Recommended order

1. Reconcile report tables with claim IDs and the matching JSON artifacts; mark model-only results
   as such.
2. Add a refill-bandwidth term to the model, or give the harness a memory that accepts concurrent
   bursts, and rerun the four failing correspondence sequences; complete the remaining EXP-005
   checks alongside it. The simulator is available and the transaction-level comparison has run.
3. Expand trace length, store/load coverage, and workload provenance; preserve matched controls.
4. Instrument the next bottleneck and run targeted one-variable experiments.
5. Consider hierarchical MSHRs, alternative bank structures, or refill-response optimizations only
   when those experiments identify the mechanism they address.

[judgement] This order spends effort first on whether the measurements describe the RTL, then on
whether the trace family supports the intended claim, and only then on added hardware complexity.
[gap] No current evidence establishes area, timing closure, power, or performance on an application.

## 6. CPU instruction-pipeline hazards in the MIPS RTL

This section analyzes the separate MIPS CPU described in the [MIPS implementation report](./mips-report/report.tex). It is not the RTL implementation of the non-blocking cache model in Sections 2–5. The supplied hazard lecture provides useful categories and candidate techniques, but its worked examples use a RISC-V pipeline; its cycle counts are not used as measurements of this MIPS design [S7].

| Hazard | Handling visible in the MIPS RTL | Assessment |
|---|---|---|
| Structural conflict between instruction fetch and data access | Separate instruction and data memories, with separate I-cache and D-cache paths | Avoids contention for one shared memory port in this design. It is resource separation, not a general structural-hazard detector. |
| RAW data dependency | Forwarding selects results from EX, MEM, or WB and supplies operands to ID | The path is present in the RTL. Its placement differs from the common textbook bypass-to-EX diagram, so tests must follow this implementation rather than assume that diagram. |
| Load-use dependency | When an EX-stage load targets a source used in ID, the controller holds the dependent instruction and inserts a bubble into ID/EX | This interlock protects the dependent instruction, but end-to-end hazard cases have not been verified by self-checking tests. |
| Control dependency | Predict not taken, resolve the branch in EX, redirect on a mismatch, and insert a bubble | This is a simple mitigation. The project has no measured branch penalty or branch-prediction accuracy result. |
| D-cache read miss | `dcache_ready` deasserts and the CPU holds all pipeline registers until the read is ready | This is a blocking response. It prevents younger instructions from progressing, so the abstract model's MSHR, merge, and replay results do not describe this CPU. |

These mechanisms do not all prevent hazards in the same sense. Separate instruction and data paths avoid one resource conflict; forwarding resolves many RAW dependencies; an interlock inserts bubbles when data is not ready; branch recovery redirects after a wrong prediction; and the cache-miss path stalls the entire in-order pipeline. The course material also surveys static instruction scheduling, branch tables, and dynamic scheduling, but those mechanisms are not evidenced in this RTL [S7, S8].

The immediate CPU-side improvement is verification, not a deeper pipeline. Add self-checking tests for adjacent and separated ALU dependencies, producer priority when multiple stages target the same register, load-use with both cache hits and misses, branch taken/not-taken redirects, jumps, and a cache miss while dependent instructions are held. Check architectural register and memory results and ensure wrong-path instructions do not commit side effects. The existing CPU testbench waits for a fixed interval and prints a success marker unconditionally, so it cannot establish that these hazard cases work [S8].

Only after these tests pass should the design compare optional changes such as earlier branch resolution or a more capable predictor. A non-blocking D-cache would be a larger CPU-architecture change: adding MSHRs to the abstract cache model alone cannot create overlap while this CPU freezes its pipeline on a read miss. Any such design would need request tracking, response association, ordering rules, and tests for the interaction between outstanding loads and dependent instructions [judgement].

## 7. Limitations and unfinished work

- **Synthetic scope:** nine deterministic traces, 256 requests each, with only one store-bearing trace. There are no application traces, multiprogrammed workloads, or measured MLP distributions from a processor.
- **Single geometry and timing point:** the results use one cache geometry and one miss latency. No sensitivity study establishes how the conclusions change under other geometries or memory systems.
- **No repeated-run uncertainty:** the traces are deterministic and the reported values are single-run outputs. No confidence intervals or statistical tests are available.
- **Model–RTL correspondence is partial:** three of seven directed sequences pass every functional test and four fail on hit-versus-merge, with two causes identified. One of them is a defect in the model: its early restart shortens a response but does not turn a merge into a hit, so it over-reports merges whenever a lookup is deferred past its word. The model is one cycle fast wherever nothing stalls, so it is not cycle accurate and no aggregate cycle match is claimed. The refusal path under overlapping fills is untested.
- **No RTL correctness gate:** the accounting invariant is now checked every cycle on both sides, but EXP-005’s exactly-once response property, directed coverage including reset during activity, and randomized tests are not complete.
- **No self-checking CPU hazard suite:** the separate MIPS testbench does not validate expected register or memory outcomes for forwarding, load-use, branch recovery, or cache-miss interactions.
- **No port-causality result:** EXP-003 is not ready to run. The report cannot claim that port bandwidth explains any model–RTL difference.
- **Limited related work:** [REFERENCES.md](./REFERENCES.md) and the sources below provide a focused, scoped comparison, not a systematic literature review or a venue-calibrated novelty assessment.
- **Unmeasured system outcomes:** IPC, frequency, area, energy, and out-of-order execution are outside the model.

## 8. Next experiments

### Cache-controller model
1. Fix the model's early-restart classification so a request whose word has arrived is recorded as a hit, not a merge; `exp002g` is the sequence that shows the defect.
2. Give the model a refill-bandwidth term, or give the harness a memory that accepts concurrent bursts, then rerun the four failing sequences to decide CL-015 on the refusal path.
3. Complete EXP-005’s exactly-once response property and the directed coverage it still lacks, including reset during activity; the accounting invariant is already a gate.
4. Only after correspondence on the refusal path, finalize EXP-003’s port intervention and preregister its prediction.
5. Align each reported table with its claim ID and source artifact; keep bank count and store-buffer state as separate interventions.
6. Expand workload and geometry coverage before making claims beyond the current synthetic family.
7. Expand the literature review before making a venue-level novelty claim.

### MIPS CPU pipeline
1. Replace the fixed-time success-marker test with a self-checking testbench for registers, memory, and control-flow outcomes.
2. Cover forwarding priority, load-use stalls, taken and not-taken branches, jumps, and D-cache-miss freezes with directed cases.
3. Keep CPU pipeline results separate from the abstract cache-controller sweeps unless a shared transaction-level model is implemented and validated.

## 9. Reproduction record

The current outputs were regenerated with `python experiments/sweep.py` and `python experiments/manifest.py`. On Windows, the manifest command required `PYTHONIOENCODING=utf-8` because its console summary contains Vietnamese text. `python experiments/check_preload.py` passed: all six preloaded capacities were all-hit, and the default ladder matched all 54 golden cells. `python check/check_docs.py` passed its identifier, status, catalogue, alias, and experiment checks; it does not validate numerical result tables.

The MSHR table in [results.md](./results.md) was previously malformed because its rows were emitted under the early-restart heading. The generator ordering is corrected, and the regenerated output now places all six rows under the MSHR heading. The bank sweep also now holds `store_buf=False` across the sweep; the selected read-only TRACE-RANDOM and TRACE-BURST endpoints in CL-010 are unchanged.

The correspondence result of Section 3.5 is reproduced with three commands per sequence, which is also the order they must run in because the comparator reads both sides' records:

```
python experiments/exp002_model.py trace/directed/exp002a.trace
powershell -NoProfile -File harness/exp002_rtl.ps1 trace/directed/exp002a.trace
python experiments/exp002_compare.py exp002a
```

Substituting `b` through `g` runs the remaining six. Each side writes its records under `results/compare/<sequence>/`, and the comparator writes `verdict.json` there and exits non-zero on a functional fail. Rerunning either side on the same trace produced byte-identical record files. The simulator is Icarus Verilog 14 at `C:\iverilog\bin`; it is not on `PATH` in this environment, so the runner uses the full path.

## 10. Sources consulted for solution analysis

| ID | Source | Use and scope |
|---|---|---|
| [S1] | Tuck, Ceze, and Torrellas, “Scalable Cache Miss Handling for High Memory-Level Parallelism,” MICRO 2006, pp. 409–422. [DOI](https://doi.org/10.1109/MICRO.2006.44) | Hierarchical per-bank and shared MSHR structures; a high-MLP simulator study, not evidence for this controller’s best configuration. |
| [S2] | Asiatici and Ienne, “Request, Coalesce, Serve, and Forget: Miss-Optimized Memory Systems for Bandwidth-Bound Cache-Unfriendly Applications on FPGAs,” ACM TRETS, vol. 15, no. 2, 2021. [DOI](https://doi.org/10.1145/3466823) | Alternative miss-table organization for FPGA workloads; its design assumptions differ from a CPU L1 controller. |
| [S3] | Fisher-Ogden, “Putting Bank Conflicts Behind BARS.” [PDF](https://cseweb.ucsd.edu/~jfisherogden/bars.pdf) | Parity-bank conflict reconstruction; the [project reference record](./REFERENCES.md) describes preliminary CACTI results and added control, write, and power costs. |
| [S4] | YosysHQ, SymbiYosys overview and “Getting started.” [Overview](https://symbiyosys.readthedocs.io/en/latest/) and [quickstart](https://symbiyosys.readthedocs.io/en/latest/quickstart.html) | Bounded and unbounded safety checks, cover generation, and liveness tasks; does not establish compatibility with this RTL. |
| [S5] | SPEC, “SPEC CPU 2017 Overview / What’s New?” [Documentation](https://www.spec.org/cpu2017/Docs/overview.html) | Benchmark quality, reproducibility, correctness checks, and limits of substituting a standard suite for the target workload. |
| [S6] | Berkeley Out-of-Order Machine (BOOM), “The Load/Store Unit.” [Documentation](https://docs.boom-core.org/en/latest/sections/load-store-unit.html) | Example of load/store queues, forwarding, and replay in a specific out-of-order RISC-V core; used for design vocabulary, not performance transfer. |
| [S7] | User-provided course material, “Pipeline hóa cache và phòng tránh hazard trong bộ xử lý pipeline,” section 3. | Survey of interlocks, forwarding, static scheduling, branch prediction, and dynamic scheduling. Its worked examples are RISC-V and their cycle counts are not transferred to the MIPS RTL. |
| [S8] | [MIPS implementation report](./mips-report/report.tex) and its [bibliography](./mips-report/refs.bib). | Source-grounded description of the separate MIPS RTL and its hazard-control paths; not an independent functional verification result. |

[S1]: https://doi.org/10.1109/MICRO.2006.44
[S2]: https://doi.org/10.1145/3466823
[S3]: https://cseweb.ucsd.edu/~jfisherogden/bars.pdf
[S4]: https://symbiyosys.readthedocs.io/en/latest/
[S5]: https://www.spec.org/cpu2017/Docs/overview.html
[S6]: https://docs.boom-core.org/en/latest/sections/load-store-unit.html
