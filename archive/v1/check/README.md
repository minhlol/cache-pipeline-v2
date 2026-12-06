# check

One gate against drift between the planning documents.

```powershell
python check\check_docs.py
```

Exit code 0 means every check passed. A warning-only gate is a gate nobody reads.

## What it checks

| Check | Failure it catches |
|---|---|
| Claim identifiers | A `CL-nnn` used in prose that the ledger does not define, or a duplicate in the ledger |
| Claim statuses | A status outside `PROPOSED`, `TESTED`, `SUPPORTED`, `REJECTED`, `INCONCLUSIVE` |
| Catalogues | A `FIG-nn` or `TAB-nn` cited in prose with no catalogue entry, or a catalogued item with no Part |
| Configurations | A `CFG-name` in prose that the manifest never ran |
| Traces | A `TRACE-name` in prose with no model trace behind it |
| Counts | Any of the five documents that restates a per-part figure or table count |
| Experiments | An `EXP-nnn` in `PLAN.md` with no protocol section, or a protocol with no mention in `PLAN.md` |
| Literature | A `LIT-nn` cited in prose with no fetched entry in `REFERENCES.md` |

It reads five documents: `CLAIMS.md`, `ARCHITECTURE.md`, `PLAN.md`, `PROTOCOL-EXP002.md` and
`REFERENCES.md`.

## What it cannot check

It does not check whether a sentence means what it says, and it does not reproduce a result or
validate the numbers inside `results.md`. It compares identifiers and structure. The gap between
"the identifiers agree" and "the claim is true" is closed by review and by the experiments, not here.

## Adding a check

The checks live inline in `main()`, and each check appends its failures to one list. Add a numbered
block there, append to the same list, and print a line that names what the check compared. `main()`
returns 1 when the list is not empty, so nothing else has to change. A check that can only be answered
by reading prose does not belong here.
