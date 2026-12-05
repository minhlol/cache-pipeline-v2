# References, fetched and read

Rule for this file: an entry exists only after the source was fetched and read here. A citation that
could not be fetched is listed under "not verified" and may not be cited in the report, not even by
title, until someone reads it.

Each entry records what the source actually claims, in its own scope, and what it does not license.
Numbers from a source are quoted with that source's scope and are never transferred to this design.

## LIT-02 Tuck, Ceze, Torrellas, MICRO 2006

*Scalable Cache Miss Handling for High Memory-Level Parallelism.* Fetched from
`iacoma.cs.uiuc.edu/iacoma-papers/micro06_mshr.pdf`, read in full for the abstract and Section 2.

Claims, as stated by the paper:

- State-of-the-art miss handling architectures are too small for high-MLP processors. The paper's
  motivating examples assume up to 128 outstanding L1 misses, and it cites the Pentium 4 as
  supporting 8 outstanding L1 misses.
- The design is hierarchical: one small MSHR file per cache bank, plus one larger MSHR file shared by
  all banks. The per-bank files supply bandwidth. The shared file limits lock-up when accesses are
  imbalanced across banks.
- A Bloom filter removes most unnecessary searches of the shared file.
- Reported speedups against a Pentium-4-like miss handling architecture: geometric mean 32 percent on
  SPECint, 50 percent on SPECfp, 95 percent on multiprogrammed workloads.
- Against two same-area extrapolations, 1 to 18 percent over a large monolithic MSHR file and 10 to
  21 percent over a large banked MSHR file.

Scope it does not license: it is a simulator study of a proposed high-MLP processor, not a
measurement on a real core. It does not report worst-case timing. And it does not claim that more
entries alone help. Its own argument is the opposite of "just add capacity", because it says a big
unified associative structure becomes a bandwidth bottleneck and a heavily banked one locks up.

Relevance to this report: the report's CL-006 shows achieved MLP falling short of capacity at 16
entries and stopping at 19.88 at 32. LIT-02 explains why a design would not simply scale one
associative file, and gives the vocabulary (per-bank versus shared, lock-up) that Part 2.7 needs.
It does not explain this report's own numbers, and Part 6 says so.

## LIT-03 Asiatici, Ienne, TRETS 15(2), 2021

*Request, Coalesce, Serve, and Forget: Miss-Optimized Memory Systems for Bandwidth-Bound
Cache-Unfriendly Applications on FPGAs.* Fetched from `epfl.ch/labs/lap`, read for abstract and
introduction.

Claims, as stated by the paper:

- Reuse of outstanding misses is traditionally implemented with an associative lookup, which limits
  the number of misses considered for reuse to a few tens at most.
- Their pipeline stores thousands of outstanding misses in cuckoo hash tables in on-chip SRAM with
  minimal stalls.
- Result: up to 25 percent speedup with a 24 times area reduction, across 15 sparse
  matrix-vector multiplication benchmarks, on an embedded and a datacenter FPGA.
- Variable-length bursts to memory raise delivered DRAM bandwidth.

Scope it does not license: FPGAs, bandwidth-bound, latency-insensitive, cache-unfriendly workloads.
The paper's own framing is that outstanding misses need no data array, so the area argument does not
carry over to a CPU L1 with a data array and a pipeline to feed.

Relevance: it is the strongest available counterexample to "MSHR lookup must be associative", and the
report uses it exactly that way, with the FPGA scope stated in the same sentence.

## LIT-04 Fisher-Ogden, BARS

*Putting Bank Conflicts Behind BARS.* Fetched from `cseweb.ucsd.edu/~jfisherogden/bars.pdf`.

Claims, as stated by the paper:

- Banking emulates multiple read ports only while accesses hit different banks. A conflict serialises
  them, and true dual-porting costs roughly twice the area of a single-ported array.
- BARS borrows RAID redundancy: a parity bank stores the XOR of corresponding addresses in the other
  banks, and a conflicted read is reconstructed from the other banks, conceptually like on-the-fly
  RAID reconstruction.
- Preliminary CACTI 4.0 results show up to 39 percent area improvement over a true multi-ported
  cache without compromising performance.
- Costs: additional control, parity update on every write, and higher power.

Scope it does not license: preliminary area, power and latency estimates from a cache model, not a
full-system performance result. No claim about hit latency in a pipelined controller.

Relevance: Part 2.8 compares banking, replication, prediction and true multiporting on cost, and
BARS is the entry that shows the cost of emulating ports rather than adding them.

## LIT-05 RISC-V BOOM documentation, Load/Store Unit

Fetched from `docs.boom-core.org`, load/store unit page.

Claims, as stated by the document:

- Two queues: a load queue and a store queue.
- A load generates a `uopLD`. A store may generate `uopSTA` for address generation and `uopSTD` for
  data.
- The page covers ordering of loads to the same address, memory ordering failures, and store-to-load
  forwarding.

Scope it does not license: it documents one out-of-order core's mechanism, not its performance, and
it is not a study. It is used in Part 2.9 for vocabulary and for the shape of forwarding and
ordering checks, nothing more.

## Not verified, and therefore not citable

- **Garg, Rashid, Huang, *Slackened Memory Dependence Enforcement*.** The DOI resolves to a 403 from
  this machine. Title and authors are known to the requester, but nothing in this report may depend
  on its content, including its numbers, until a copy is read. If it turns out to matter to Part 2.9,
  fetch it first and give it a numbered entry above.
- **Kroft 1981**, the original lock-up-free cache proposal, is cited secondhand through LIT-02, which
  describes it. Secondhand citation is marked as such in the text.

## Comparison frame used in Part 6

The comparison is by bottleneck addressed, because that is the only axis on which these mechanisms
are comparable at all.

| Mechanism class | Bottleneck it removes | What it costs | Applies to this design? |
|---|---|---|---|
| Pipelining | Acceptance rate of the controller | Latency per request rises. Control state per stage | Yes, implemented and measured |
| MSHR capacity | Outstanding misses | Lookup bandwidth, area, bank lock-up (LIT-02) | Yes, implemented and measured |
| Hierarchical MSHR | Lock-up and lookup bandwidth at high MLP | Two structures plus a filter (LIT-02) | No, out of scope |
| Cuckoo-hash miss table | Lookup bandwidth at thousands of misses | Hash pipeline, no data array (LIT-03) | No, FPGA-specific |
| Banking | Same-cycle access to different lines | Arbitration. Conflicts remain (LIT-04) | Yes, implemented and measured |
| Redundant banks | Conflicts, by reconstruction | Parity write, control, power (LIT-04) | No, out of scope |
| Store buffer and forwarding | Store-to-load wait | Ordering checks, queue capacity (LIT-05) | Partly, simplified |
| Load/store queues with speculation | Dependency stalls | Recovery on misprediction (LIT-05) | No, out of scope |
| Critical-word-first and early restart | Time to the needed word | Refill scheduling complexity | CWF modelled in `cache_model.py` only. Early restart both modelled (C7) and implemented in RTL as a per-word valid bit (`word_v` in `cache_pipeline.sv`) |

The table is the argument of Part 6 in one page. Scoped to its own nine rows: for these mechanisms,
each removes one bottleneck and none removed two. That is a statement about these rows, measured or
read from the cited sources at their own scope, and not a general claim about cache architecture.
