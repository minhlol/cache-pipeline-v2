# Plan and state

**Phase: M1, in progress. Not complete.** The earlier draft printed "Phase: M1" while five claims
were unproven, which read as a completed phase. Each milestone below now carries its acceptance
criteria with numbers, and a milestone is complete only when every criterion passes.

Structure lives in `ARCHITECTURE.md`. Claims and their status live in `CLAIMS.md`. This file is the
schedule, the experiment protocols and the state.

## What the review changed

| Finding | Change |
|---|---|
| Claim IDs collided with configuration IDs | Namespaces split: `CL-nnn`, `CFG-name`, `TRACE-name`, `EXP-nnn`, `FIG-nn`, `TAB-nn` |
| C9 stated capacity as a law, with a wrong tolerance | Split into CL-005 (measurement), CL-006 (MLP against capacity, falsifiable), CL-007 (REJECTED), CL-008 (identity, reported as a harness check) |
| C10 named the next limiter without evidence | CL-009 is INCONCLUSIVE, with candidates listed and none asserted |
| The port experiment assumed its own conclusion | EXP-003 redesigned: correspondence first, prediction before measurement, stall-cause histogram as the acceptance test |
| A falsified hypothesis sat in the pending list | Pending list is gone. Status vocabulary is PROPOSED, TESTED, SUPPORTED, REJECTED, INCONCLUSIVE, and the rejected claim is kept with its reason |
| Figure counts contradicted the catalogue | Part counts deleted. The catalogue carries a Part column and is the only listing |
| No contribution, no related work, no methodology | Part 1.3 contribution, Part 2.5 related work, Part 4 methodology, Part 7 conclusion |
| "Evidence before prose" was too rigid | Narrowed: methodology, definitions, design and hypotheses may be drafted at any time. Only measured results and conclusions wait for a SUPPORTED claim |
| Acceptance criteria were absent | Every experiment now states a number that decides pass or fail |
| A missing simulator was to be excused in prose | Replaced with an assertion, directed-test and coverage plan (EXP-005). Evidence is not substituted by an explanation |
| The claim checker was asked to do too much | Three separate gates with separate jobs, and an explicit statement of what they cannot check |
| Traces were "seven variations" | Characterised in the manifest, with a matched dependency pair, and the limitation stated with numbers |

## State

Done, with the command that shows it:

- Model reproduces the ladder, deterministic, seed 2506. `python model/cache_model.py`.
- Arrival semantics fixed. Two bugs found while applying the review: `arrival` was 0 for every
  request, so the fourth reported column was not a latency at all, and the blocking branch ignored
  arrival entirely. Both fixed. The fix moved no cycle count, which was verified by diffing the full
  table before and after (142 changed lines, all in the `resp` column, zero in `cycles`, `cyc/req`
  and `svc`).
- One-axis sweeps: MSHR 1 to 32, banks 1 to 8. `python experiments/sweep.py`.
- Manifest with configuration matrix, trace hashes, trace characterisation, metric contract and
  toolchain. `python experiments/manifest.py`.
- Dependency control returns zero improvement under every mechanism (CL-011).
- EXP-002 correspondence harness, built and run on five directed sequences plus two controls.
  `python experiments/exp002_model.py <trace>`, `powershell -File harness/exp002_rtl.ps1 <trace>`,
  `python experiments/exp002_compare.py exp002a`. Result in `results/compare/*/verdict.json`:
  functional PASS on `exp002a`, `exp002d` and the control `exp002f`, and FAIL on `exp002b`, `exp002c`,
  `exp002e` and the control `exp002g`. Two causes: refill bandwidth, which the model does not have and
  the RTL serialises (fills at 21/22/23/24 against 22/39/56/73), and the order in which a fill and a
  lookup resolve one bank. The second cause exposed a real model defect: the model counts as a merge a
  request the RTL serves from the array as soon as its word has arrived, so it over-reports merges
  whenever a lookup is deferred past its word. Every checkpoint in the RTL is one cycle later wherever
  nothing stalls. CL-015 is INCONCLUSIVE and CL-018 records the offset.
- Eighteen claims recorded: thirteen SUPPORTED, two INCONCLUSIVE, two REJECTED, one PROPOSED.

Open:

- The model's early-restart accounting is wrong against the RTL and the three failing status tests
  follow from it. Fix the classification, not the counts: a request whose word has arrived must be
  reported as a hit, not a merge. Then decide CL-015 with a model that also has a refill bandwidth
  term, or a harness memory that accepts concurrent bursts.
- EXP-003 port intervention not designed in enough detail to run.
- EXP-005 RTL properties and the accounting invariant not written. The invariant itself is now
  checked every cycle on both sides by the EXP-002 comparator, which is the check and not the
  property suite.
- The submitted report is `REPORT-VI.md`: nine chapters, three appendices, nineteen references and
  four figures. It carries the correspondence result in `sec-model-rtl` and builds in both styles
  (`report-final/build_report.ps1`, 56 pages APA and 34 arxiv). The eighteen-figure catalogue in
  `ARCHITECTURE.md` is the full-document plan; four figures are drawn. The report is complete as a
  document, while it discloses that the refusal path, EXP-003 and EXP-005 remain open in the product.

## Experiment protocol

Every experiment is specified with these seven fields before it runs. An experiment with a missing
field is not run.

| Field | Meaning |
|---|---|
| Hypothesis | The sentence the experiment could falsify |
| Independent variable | The one field that changes |
| Controlled variables | Everything held fixed, listed explicitly |
| Dependent variables | Which metrics from the contract are read |
| Expected behaviour | What the hypothesis predicts, written before the run |
| Acceptance criterion | A number that decides pass or fail |
| Failure interpretation | What a failure would mean for the claim, not just that it failed |

### EXP-001, one-axis sweeps. Done.

Hypothesis: capacity, not latency, bounds throughput while achieved MLP is below the latency.
Variable: MSHR entries. Controls: geometry, latency 20, issue one per cycle, one bank, merge off,
replay off, seed, 256 requests. Acceptance: achieved MLP must be reported at every point, not only
cycles. Result: CL-005, CL-006, CL-007.

### EXP-002, model against RTL correspondence. Run. Result recorded.

Full specification in `PROTOCOL-EXP002.md`. In one paragraph: both sides consume the same trace file,
emit a per-request record and a per-checkpoint event stream, and are compared in two layers that are
never mixed. Functional equivalence is mandatory and covers accounting, identity, data, status,
ordering and phantom traffic. A single failure ends the experiment as FAIL. Temporal equivalence is
reported separately per checkpoint, and the first divergence is reported with the last matching
event, the first non-matching event, the first differing state field, the governing rule from Part
3.1, and the root cause or the word unknown.

Result, five pre-registered sequences of sixteen requests plus two control sequences:

| Sequence | Functional | Failing test | Model cycles | Lookup mismatches |
|---|---|---|---|---|
| `exp002a` primary and secondary | PASS | none | 67 | 16 of 16 |
| `exp002b` exhaustion | FAIL | status | 52 | 16 of 16 |
| `exp002c` refill against lookup | FAIL | status | 68 | 16 of 16 |
| `exp002d` store and load | PASS | none | 105 | 16 of 16 |
| `exp002e` allocate and release | FAIL | status | 90 | 16 of 16 |
| `exp002f` single fill, control | PASS | none | 62 | 16 of 16 |
| `exp002g` merge under one fill, control | FAIL | status | 60 | 16 of 16 |

Four failures, all on the status test, and they run in both directions: in `exp002b` and `exp002e`
the RTL merges where the model hits, and in `exp002c` and `exp002g` the model merges where the RTL
hits. Two causes.

Refill bandwidth, for `exp002b` and `exp002e`. The model completes every fill 20 cycles after its own
miss, in parallel. The harness streams one word per cycle on the single memory response channel. On
`exp002b` the four early fills land at model cycles 21, 22, 23, 24 and at RTL cycles 22, 39, 56, 73.

Conflict resolution order, for `exp002c` and `exp002g`. The model delays the fill by one cycle. The
RTL raises `bank_busy` for the refilling bank and the arbiter grants nothing to that bank until the
burst ends, so the lookup is deferred instead. In `exp002g`, two secondary misses sit inside one fill:
the model compares at cycles 9 and 11 and records both as merges, while the RTL compares at 25 and 26,
by which time word 2 arrived at cycle 9 and the request is a plain hit. That is the sharpest finding
of the experiment: the model's early restart shortens the response of a request already classified as
a secondary miss, whereas the RTL's per-word valid bits make a later request a hit, so the model
over-reports merges whenever a lookup is deferred past its word.

`exp002f` and `exp002g` were added after the failures, each with its prediction in the trace file
before it ran. `exp002f` predicted agreement once the competing fills were removed and got it, which
confines the bandwidth cause. `exp002g` predicted that both sides would merge the two mid-fill
requests and **the prediction failed**. The trace was not adjusted afterwards, and the failure is what
identified the early-restart classification gap.

Temporal: all sixteen lookups diverge in every sequence, and so does every completion except four in
`exp002d` that coincide. In `exp002d` and `exp002f`, where the controller never stalls, every lookup is
exactly one cycle later. Where it does stall, the whole downstream shift moves with the stall, so the
gap at a later lookup reaches 10 cycles on `exp002a`, 29 on `exp002b`, 12 on `exp002c`, 30 on
`exp002e` and 16 on `exp002g`, with a largest completion gap of 64. The one-cycle floor has a named
cause, CL-018: the model folds the array read into the acceptance cycle, the RTL registers S1 and S2
separately, so its tag compare lands one cycle later. The widening is the serialised refills, which is
why the model is not described as cycle accurate against this RTL.

Sixteen requests are designed for what they exercise, not sampled from a random trace. Five
sequences, one scenario class each: EXP-002a primary and secondary miss with merge mapping, EXP-002b
MSHR exhaustion and the refusal path, EXP-002c refill against lookup on one port, EXP-002d
store-to-load with store buffer occupancy, EXP-002e response backpressure with simultaneous allocate
and release. `exp002f` and `exp002g` are not among the five: they are the controls for the two causes
named after the first run, and their predictions are written into the trace files, which is the only
way to add a sequence after seeing a failure without turning it into a retry until it passes.

Acceptance criteria are those of the protocol, and the experiment is not reported as a pass unless
all eight hold. Pre-registered, before any run: the accounting invariant must hold every cycle, and
`accepted = completed + outstanding` with `outstanding = 0` at the end of each sequence. Tuning the
model to match the RTL before the cause of a divergence is known is prohibited. If the RTL is wrong,
the model is the instrument that shows it. No model mechanism was changed to reach these numbers.
The configuration was fixed in the protocol before the run, and the only later change was to the
memory schedule, which belongs to the harness and is recorded there.


### EXP-003, port intervention. After EXP-002.

Hypothesis: array port contention, not arbitration, explains the residual gap between model and RTL.
Design, in order, with no step skipped:

1. Instrument both sides for per-transaction stall cause: bank conflict, port busy, MSHR full,
   replay, store-buffer hit, arbitration loss.
2. Compare the stall-cause histograms. If they differ, fix the model's arbitration until the causes
   match. Calibration is not allowed to hide a mechanism difference.
3. Predict the RTL cycle count from the model with the RTL's port width before running the RTL.
   The prediction is written down first.
4. Run. Accept only if the prediction is within 5 percent and the stall-cause histogram matches
   within 10 percent per cause.

Failure interpretation: if the prediction misses but the causes match, the gap is arithmetic, not
causal, and CL-014 becomes INCONCLUSIVE rather than SUPPORTED. If the causes do not match, CL-014 is
REJECTED and the report says the model cannot explain the RTL.

### EXP-004, controls. Two run, one failed its criterion, one now passes.

Hypothesis: mechanisms that only expose concurrency must return zero on a stream that has none.

- **Passed.** TRACE-DEP under every pipelined configuration: 5868 cycles in four of them, 5867 under
  CFG-BLOCK, difference of one cycle across the whole ladder. CL-011.
- **Failed under a cold start, passes under preload.** MSHR sweep on TRACE-HOT required exactly zero
  difference and produced 279 cycles at one entry against 258 at 32. The trace was never miss-free:
  the line is cold at cycle 0 and every request inside the 20-cycle fill is a miss while merging is
  off. CL-016 records the failure. `preload_lines` now exists, and the same control under the policy
  `preloaded, 1 line` gives 258 cycles and zero MSHR-full events at all six capacities, with zero
  misses. CL-017. The acceptance test also proves the new knob moved none of the 54 cells in the
  stored ladder.
- **Not yet run.** Bank sweep on a stride that cannot collide, which needs a preload depth chosen so
  that every line is resident and no conflict is possible by construction.

Acceptance criterion stays exactly zero cycles, not a small number. A confounded control is worth
more than a vague one: the first version told us the model could not express "already resident", and
the second version shows that once it can, the control agrees.


### EXP-005, RTL properties. Parallel with EXP-002.

Not a simulator substitution, a stronger test that does not need one.

- Accounting invariant, checked every cycle: accepted = completed + outstanding.
- Exactly one response per accepted request, under stated progress assumptions.
- Directed tests: MSHR exhaustion, simultaneous allocate and free, secondary merge, store-to-load
  forwarding, refill against lookup on the same bank, backpressure from a slow memory response,
  reset during activity.
- Randomised test with a seed, plus a coverage report naming which of the above was reached.
- Independent reference model: the Python model, used as the oracle at transaction level for the
  directed tests only.

Only Icarus is installed on this machine. Verilator is not. That is recorded as a limitation in
Part 6, and it is not replaced by a sentence claiming equivalence.

## Milestones

**M1, evidence complete.** Criteria: every claim is SUPPORTED, or explicitly INCONCLUSIVE, or
REJECTED, and EXP-002, EXP-003, EXP-004 and EXP-005 each have a pass or fail recorded. The manifest
is regenerated after the last code change.

**M2, figures.** Eighteen figures from the catalogue. Criteria: each states one job, each passes all
21 checklist items, items 4 and 13 verified by script on the built PDF, zero figures without a
catalogue ID.

**M3, prose.** Parts 1 to 7. Criteria: every measured number is a `CL-nnn` with status SUPPORTED,
three gates pass, and Part 6 is written before Part 5.

**M4, build and budget.** Criteria: PDF builds in both styles (APA near 56 pages, arxiv near 34),
overfull boxes zero, no table that restates a number already in the text.

**M5, review.** Three independent seats with distinct briefs: computer architecture (is the design
right and is the interpretation right), experimental methodology (are the controls and the metric
contract adequate), technical writing (does the argument hold and is anything unsupported). Each
returns findings with severity, evidence and a proposed correction. The author keeps
`RESPONSE-TO-REVIEW.md`, with one row per finding and a disposition: accepted, rejected with reason,
or deferred with the experiment that would decide it. Reviewers do not rewrite. Findings are applied
by the author and re-verified by a fresh seat.

**M6, Vietnamese edition.** Derived from the finished English, gated on numbers, identifiers and
claim IDs.

## Working rules

- One unit per claim or figure, each ending in a check.
- A failing check stops the unit. No result sentence goes on top of an unverified number.
- Methodology, definitions, design and hypotheses may be drafted before the evidence exists. Only
  results and conclusions wait.
- The previous edition stays read-only at `C:\Users\Admin\Documents\bao-cao-cache-pipeline`.
