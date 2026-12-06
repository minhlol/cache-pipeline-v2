# refs

Copies of the sources the report cites, and one that it may not cite yet.

| File | Source | Status |
|---|---|---|
| `tuck-mshr.pdf` | Tuck, Ceze and Torrellas, *Scalable Cache Miss Handling for High Memory-Level Parallelism*, MICRO 2006 | Read: abstract and Section 2. `LIT-02` in [REFERENCES.md](../REFERENCES.md). |
| `asiatici.pdf` | Asiatici and Ienne, *Request, Coalesce, Serve, and Forget: Miss-Optimized Memory Systems for Bandwidth-Bound Cache-Unfriendly Applications on FPGAs*, ACM TRETS 15(2), 2021 | Read: abstract and introduction. `LIT-03`. |
| `bars.pdf` | Fisher-Ogden, *Putting Bank Conflicts Behind BARS* | Read. `LIT-04`. |
| `boom-lsu.html` | RISC-V BOOM documentation, load/store unit | Read. `LIT-05`. |
| `slackened.html` | Garg, Rashid and Huang, *Slackened Memory Dependence Enforcement* | **Not citable.** The DOI returned 403 from this machine. See the note in `REFERENCES.md`. |

## Rules for this folder

The rule is in `REFERENCES.md` and it applies here: a source is cited only after it was fetched and
read. A PDF in this folder is not evidence that its content supports a sentence. Each entry in
`REFERENCES.md` records what the paper actually claims, in the paper's own scope, and what it does not
license.

Two habits that keep this honest:

1. Numbers from a source are quoted with that source's scope and never transferred to this design.
   Tuck's 32 percent geometric-mean speedup on SPECint, for example, is a simulator result for a
   proposed high-MLP processor, not a prediction for this controller.
2. A secondhand citation says so. Kroft 1981 is cited through Tuck, which describes it, because the
   original was not read here.

## Adding a source

1. Fetch the source and read it.
2. Add an entry to `REFERENCES.md` with the claims and the limits.
3. Put the file in this folder.

An entry that cannot be verified goes under "Not verified" and stays out of the report text,
including the title.
