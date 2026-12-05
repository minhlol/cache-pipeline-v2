# Architecture of the document

> Revision 2, after adversarial review. The review found three defects worth naming: the taxonomy
> called three different things by one word, the figure allocation contradicted the figure catalogue,
> and the document had no place for its own contribution, its related work, or its measurement
> methodology. All three are fixed below, and the fix for the figure contradiction is structural:
> the catalogue is the only place a figure is listed, and it carries a Part column, so a second
> count cannot disagree with it.

## Contribution and evidence status

This project does not propose a new cache mechanism. Its current empirical evidence is a model-based
ablation over nine synthetic traces:

1. **An ordered ablation in the cycle model.** The six-configuration ladder separates pipelining,
   MSHR capacity, merging and replay. On TRACE-RANDOM, pipelining at one MSHR changes total cycles
   from 5612 to 5613. Increasing capacity from one to four MSHRs changes the cost from 21.93 to 5.52
   cycles per request. The final C4-to-C5 step changes both bank count and store-buffer enablement,
   so its result is attributed to the pair. The ladder itself has not been run on the RTL. EXP-002
   runs the RTL at one correspondence configuration only.
2. **A narrow dependency control.** TRACE-DEP takes 5867 cycles under CFG-BLOCK and 5868 under the
   pipelined configurations. Each rounds to 22.92 cycles per request. This is a control result for
   one synthetic stream, not a general claim about dependent workloads.
3. **A model–RTL correspondence run.** The protocol in `PROTOCOL-EXP002.md` is specified and has
   been run on seven directed sequences of sixteen requests. Three sequences pass every functional
   test and four differ on the status test. See the Result section of that file. The correspondence
   is not established, and the reasons for the four differences are hypotheses read from the source,
   not results of an intervention.

These results do not establish performance on a real processor or application workloads, and do
not measure frequency, area or energy.

## Reader

An arXiv-style technical audience. The reader knows what a cache is. They do not know this
controller. Nothing is taught from zero, but no symbol is used before it is defined, and the
measurement contract is stated before any result.

## Two shapes, and the one that survives

**Shape A, claim-driven.** Sections are claims. Each carries its own evidence. Nothing can be
asserted without proof beside it, but the reader meets numbers before they have a model of the
machine, and every section re-teaches the pipeline.

**Shape B, mechanism-driven.** Sections are where contention appears. The reader builds the machine
in the order it fails, and numbers arrive attached to the mechanism they measure. Risk: numbers
scatter, so the ledger has to be enforced mechanically.

**Chosen: B**, with the taxonomy corrected. The earlier draft called resources, data and tracking
three kinds of contention, which hid the fact that two of them are capacity limits and one is a
dependency. The report uses the standard hazard vocabulary instead:

| Hazard class | What is short | Example in this design |
|---|---|---|
| Structural | Service capacity of a hardware resource | Refill write against lookup read on the same bank |
| Dependency | Required data is not yet available | Load of an address still in the store buffer |
| Outstanding-operation limit | Tracking capacity for work in flight | All MSHR entries occupied, new miss cannot be recorded |

Capacity appears twice with different consequences: a structural limit costs a cycle, a tracking
limit can cost the whole pipeline unless replay exists. That difference is the reason tracking and
banks are separate parts.

## Document tree

Every figure and table is named by its catalogue ID. Counts per part are derived from the catalogue
and are deliberately not restated anywhere, because a second statement of a count is a second chance
to be wrong.

### Part 1. Introduction and problem definition

- 1.1 Stakes, sized with AMAT and immediately qualified. AMAT prices one access on average and
  predicts neither throughput nor the cost of overlapping misses. The report therefore uses it only
  to show why the miss path matters, and switches to throughput, service time and MLP for the actual
  question. A cache can have worse AMAT and better throughput, and CL-003 demonstrates exactly that
  in this design, so the qualification is not pedantry.
- 1.2 The research questions, numbered RQ1 to RQ4, each mapped to the experiment that answers it.
- 1.3 Contributions, in the three sentences above.
- 1.4 Scope and origin, one paragraph: a course assignment on a five-stage core, kept because the
  RTL and the demo geometry come from it. One sentence on what is out of scope.

Figures: FIG-01, FIG-02. Tables: TAB-01.

### Part 2. Background and the machine

- 2.1 Cache organisation: address split, sets and ways, banks, and the array ports that make a
  refill compete with a lookup. Structural hazard.
- 2.2 The store buffer and read-after-write. Dependency hazard.
- 2.3 MSHRs: primary and secondary misses, merging, and the four outcomes when the table is full
  (allocate, merge, replay, stall). Outstanding-operation limit.
- 2.4 Request lifecycle: arrival, acceptance, lookup, miss, refill, response, with the cycle at which
  each metric starts and stops being counted.
- 2.5 Lockup-free caches and MSHR-based miss handling: the original idea, what an MSHR records, and
  the three claims the literature makes for it. Source LIT-02, secondhand for Kroft.
- 2.6 Pipelining, non-blocking cache and hazard control are three different things, and the report
  treats them as three. Pipelining raises the acceptance rate of the controller. A non-blocking cache
  lets several misses stay in flight. Hazard control keeps simultaneous requests from violating a
  resource limit or a data-order rule. A design can be pipelined and still block on a miss, and
  non-blocking and still limited by a bank conflict. This section exists because conflating the three
  is the most common error in student treatments of the topic, including the earlier draft of this
  report.
- 2.7 Scalable miss handling: why capacity alone does not scale. Per-bank against shared MSHR files,
  bank lock-up, and Bloom-filtered lookup (LIT-02). Hash-based tracking of thousands of misses on FPGA
  (LIT-03), with that scope stated in the same sentence and not generalised to a CPU L1.
- 2.8 Banking, replication and multiporting: what banking actually buys, why a conflict survives any
  bank count, and the cost of emulating ports by redundancy (LIT-04). The report does not claim that
  more banks remove structural hazards, and it does not attribute CFG-4BANK's result to banks alone,
  because that configuration changed two fields.
- 2.9 Dependency hazards: store buffer against load and store queues, forwarding, and the ordering
  checks a real out-of-order core performs (LIT-05). Speculative dependence handling is described as
  a design direction. The report implements none of it and says so.
- 2.10 Refill scheduling and miss latency: critical-word-first and early restart, what each one
  shortens (time to the needed word, not miss count), and what decides whether that time turns into
  throughput.
- 2.11 MSHR contention in multicore systems: partitioning, per-core quotas, and average against
  worst-case optimisation. Placed here as an extension because this design is single-core and the
  report has no measurement for it.

The three tiers the reader must be able to tell apart, stated once in Part 2 and used throughout:

| Tier | What it means | How the text marks it |
|---|---|---|
| Implemented and measured | In this model and RTL, with a claim ID | Cites CL-nnn and a configuration |
| Described, not fully verified | In the design or the model but not covered by a passing experiment | Says "modelled, not measured" |
| Out of scope, analysed from literature | Not built here, compared on principle, cost and preconditions | Cites LIT-nn and states the source's own scope |

Figures: FIG-03 to FIG-07 and FIG-18. Tables: TAB-02.

### Part 3. Design and implementation

- 3.1 Pipeline specification as a contract, not a diagram: can a stage accept every cycle, what
  happens when the next stage blocks, are registers elastic, can a refill and a lookup share a
  cycle, who wins when they cannot, and whether an MSHR entry frees on response arrival or on
  consumption.
- 3.2 Module boundaries: six modules, one job each, with the interface and handshake of each.
  Listings: the controller interface and the MSHR interface, nothing longer.
- 3.3 Arbitration and simultaneous events: a table of the combinations the controller can see in one
  cycle and the priority it applies.
- 3.4 Deliberate simplifications, each with what it costs in the measurements.

Figures: FIG-08 to FIG-10. Tables: TAB-03, TAB-04.

### Part 4. Experimental methodology

- 4.1 The measurement contract from `CLAIMS.md`, restated with the two consequences a reader needs
  (diluted MLP, and `svc` against `resp`).
- 4.2 Configurations: the full matrix, with the note that the last row differs in two fields.
- 4.3 Traces: characterisation, the matched dependency pair, and the explicit statement that this is
  a synthetic family of nine streams.
- 4.4 Experiment protocol, one block per experiment: hypothesis, independent variable, controlled
  variables, dependent variables, expected behaviour, acceptance criterion with a number, and what a
  failure would mean.
- 4.5 Validation ladder: provenance, computation, experimental validity, interpretive validity, and
  which of the four each result has passed.
- 4.6 Environment and reproduction: manifest, hashes, versions.

Figures: FIG-11. Tables: TAB-05, TAB-06.

### Part 5. Results

Numbered by hypothesis class, not by convenience, so a reader can tell which graph tests what.

- 5.1 Mechanism isolation: CFG-BLOCK, CFG-PIPE, CFG-M4, CFG-MERGE, CFG-REPLAY, one field apart each.
- 5.2 Parameter sensitivity: MSHR sweep, bank sweep, and the identity check of CL-008 reported as a
  harness check rather than a result.
- 5.3 Workload sensitivity: the dependency control, the independent stream, and the per-trace table.
- 5.4 Model against RTL: correspondence, divergence, and only then any claim about cause.

Figures: FIG-12 to FIG-16. Tables: TAB-07, TAB-08.

### Part 6. Discussion and threats to validity

- 6.1 What the results do not establish, in the order a hostile reviewer would raise them.
- 6.2 Alternative explanations for each headline number, and which experiment separates them.
- 6.3 Workload generality: nine synthetic streams of 256 requests, eight read-only and one with
  stores and loads. No real application trace is used, and no conclusion generalises past this
  family.
- 6.4 The falsifier: the single measurement that would overturn the ordering claim, drawn as a
  decision path.
- 6.5 **Where this design sits among the architectures that solve the same problems.** Organised by
  the bottleneck each mechanism removes, not by technique name, because that is the only axis on
  which they compare. The claim is scoped to the rows of TAB-10 and to nothing wider: for the
  mechanisms listed there, each removes one bottleneck and none of them removed two, which is why
  the order in which they are added changes the result, and why CL-006 and CL-009 disagree about
  what limits a 32-entry design. It is not a claim about cache architecture in general, and Part 6
  says so in the same paragraph rather than leaving it to the reader. Sources are the entries in
  `REFERENCES.md`, each with its own scope restated inline.


Figures: FIG-17. Tables: TAB-09, TAB-10.

### Part 7. Conclusion

Direct answers to RQ1 to RQ4, each one sentence, each pointing at a claim ID. No new claims.

### Appendices

A symbols. B glossary. C configurations and traces in full. D reproduction, one command per claim.
E verification results: RTL properties exercised and the accounting invariant.

## Figure catalogue

The catalogue is the single source of truth. Every figure has exactly one job, and a figure that
cannot state its job in one line is cut. Each figure must pass the 21-point checklist. Items 4 (rendered
type size at final scale) and 13 (axis origin) are measured on the built PDF by script, not judged by
eye.

| FIG | Part | Job |
|---|---|---|
| FIG-01 | 1 | Show the machine in one page: pipeline, cache, memory, and the three places it can stall, unlabelled |
| FIG-02 | 1 | Separate average latency, throughput and MLP as three different axes, with the shapes that distinguish them |
| FIG-03 | 2 | Address split on a bit ruler, with set and way grid |
| FIG-04 | 2 | Bank map with a stride that collides, and the refill-versus-lookup conflict on one port |
| FIG-05 | 2 | MSHR as a table of in-flight misses, with the four outcomes of a full table |
| FIG-06 | 2 | Store buffer and the read-after-write hazard, as a timeline |
| FIG-07 | 2 | Request lifecycle with the start and stop point of each metric marked on it |
| FIG-18 | 2 | Three axes that are not the same axis: acceptance rate, misses in flight, hazard control, with four designs plotted on them |
| FIG-08 | 3 | Controller pipeline with registers and the accept, stall and replay paths |
| FIG-09 | 3 | Six modules and their interfaces |
| FIG-10 | 3 | Implemented miss state machine, including the paths the model does not have |
| FIG-11 | 4 | The measurement interval: what is inside and outside, with arrival, acceptance and response marked |
| FIG-12 | 5 | Mechanism ladder on all nine traces, zero origin, controls highlighted |
| FIG-13 | 5 | MSHR sweep: cycles per request and achieved MLP, with capacity as a reference line |
| FIG-14 | 5 | Bank sweep, two panels, random and burst |
| FIG-15 | 5 | Trace characterisation: distinct lines against reuse, stores flagged |
| FIG-16 | 5 | Model against RTL: first divergence in the transaction stream (EXP-002, run) |
| FIG-17 | 6 | Falsifier decision path |

## Table catalogue

Tables are catalogued, not budgeted. A table that restates a number the text already states is
deleted.

| TAB | Part | Contents |
|---|---|---|
| TAB-01 | 1 | Research questions against experiments |
| TAB-02 | 2 | Hazard class, example, consequence, cheapest fix |
| TAB-03 | 3 | Simultaneous-event priority |
| TAB-04 | 3 | Simplifications and what each costs |
| TAB-05 | 4 | Configuration matrix, every field |
| TAB-06 | 4 | Experiment protocols, seven fields each |
| TAB-07 | 5 | Per-trace results across the ladder |
| TAB-08 | 5 | Claim status summary, including rejections |
| TAB-09 | 6 | Threat, affected claims, what would settle it |
| TAB-10 | 6 | Mechanism class against bottleneck removed, cost, and applicability here |

## Claim anchors

Every measured number in the text is written as `CL-nnn`. Constants, parameters, equations and
figure numbers are not claims and are not anchored. Three gates were proposed, but only
`check/check_docs.py` is currently implemented. It checks identifiers, statuses, catalogues,
configuration and trace aliases, literature IDs, and experiment mentions. It does not reproduce
results or validate the numerical contents of `results.md`. Result-reproduction and full claim
gates remain unimplemented. No gate can determine whether a sentence means what it says. That
requires review.
