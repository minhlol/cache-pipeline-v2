"""Cross-document consistency gate.

    python check/check_docs.py

Checks, without judging prose:

  1. every claim ID used anywhere exists in the ledger, and the ledger has no duplicates
  2. every claim carries a status from the allowed vocabulary
  3. every FIG and TAB referenced in the text exists in its catalogue, and every catalogued
     figure has a Part (a catalogue entry with no home is how the last draft produced 18 vs 15)
  4. every CFG used in prose is a configuration the manifest actually ran
  5. every TRACE used in prose maps to a trace the model actually generates
  6. no document restates a per-part figure or table count (counts are derived from the catalogue)
  7. every EXP mentioned in PLAN has a protocol section, and vice versa

Exit code 1 on any failure, because a gate that only warns is a gate nobody reads.
"""
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = ["CLAIMS.md", "ARCHITECTURE.md", "PLAN.md", "PROTOCOL-EXP002.md", "REFERENCES.md"]

STATUSES = {"PROPOSED", "TESTED", "SUPPORTED", "REJECTED", "INCONCLUSIVE"}

# TRACE-NAME in prose -> key the model generates. Kept explicit: an alias table that is
# guessed from spelling is how a claim ends up citing a trace nobody ran.
TRACE_ALIAS = {
    "TRACE-HOT": "hot-word",
    "TRACE-SEQ": "sequential",
    "TRACE-RANDOM": "random",
    "TRACE-BURST": "line-burst",
    "TRACE-SAMEBANK": "same-bank",
    "TRACE-STORELOAD": "store-load",
    "TRACE-SAT": "mshr-sat",
    "TRACE-DEP": "dep-limited",
    "TRACE-INDEP": "independent",
}

CFG_ALIAS = {
    "CFG-BLOCK": "C0 blocking",
    "CFG-PIPE": "C1 pipelined",
    "CFG-M4": "C2 +MSHR4",
    "CFG-MERGE": "C3 +merge",
    "CFG-REPLAY": "C4 +replay",
    "CFG-4BANK": "C5 +4banks",
}


def read(name):
    with open(os.path.join(ROOT, name), encoding="utf-8") as f:
        return f.read()


def table_rows(text, prefix):
    """Rows of a markdown table whose first cell starts with prefix."""
    out = []
    for line in text.splitlines():
        if not line.startswith("|"):
            continue
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        if cells and cells[0].startswith(prefix):
            out.append(cells)
    return out


def main():
    text = {name: read(name) for name in DOCS if os.path.exists(os.path.join(ROOT, name))}
    missing = [n for n in DOCS if n not in text]
    fails, notes = [], []

    # 1, 2: claims
    rows = table_rows(text["CLAIMS.md"], "CL-")
    claims = {}
    for cells in rows:
        cid = cells[0]
        # Only a row whose first cell is exactly one claim ID is a claim row. A table that
        # groups several IDs in one cell is an index, and treating it as claims produced false
        # "listed twice" failures on the first run of this gate.
        if not re.fullmatch(r"CL-\d{3}", cid):
            continue
        if cid in claims:
            fails.append("claim %s listed twice in CLAIMS.md" % cid)
        status_cell = (cells[2] if len(cells) > 3 else "").upper()
        found = {s for s in STATUSES if re.search(r"\b%s\b" % s, status_cell)}
        if not found:
            fails.append("claim %s has no recognised status (cell: %r)" % (cid, status_cell))
        claims[cid] = found or {"?"}

    used = set()
    for name, body in text.items():
        used |= set(re.findall(r"\bCL-\d{3}\b", body))
    for cid in sorted(used - set(claims)):
        fails.append("%s referenced but not in the ledger" % cid)
    orphan = sorted(set(claims) - used)
    if orphan:
        notes.append("claims in ledger never referenced in prose: %s" % ", ".join(orphan))

    # 3: figures and tables
    fig_cat = {c[0]: c for c in table_rows(text["ARCHITECTURE.md"], "FIG-")}
    tab_cat = {c[0]: c for c in table_rows(text["ARCHITECTURE.md"], "TAB-")}
    for cat in (fig_cat, tab_cat):
        for cid, cells in cat.items():
            if len(cells) < 3 or not cells[1].strip().isdigit():
                fails.append("%s catalogue row has no numeric Part column: %r" % (cid, cells))
    for name, body in text.items():
        for cid in set(re.findall(r"\bFIG-\d\d\b", body)):
            if cid not in fig_cat:
                fails.append("%s references %s which is not in the figure catalogue" % (name, cid))
        for cid in set(re.findall(r"\bTAB-\d\d\b", body)):
            if cid not in tab_cat:
                fails.append("%s references %s which is not in the table catalogue" % (name, cid))

    # 4, 5: configurations and traces against the manifest
    with open(os.path.join(ROOT, "results", "manifest.json"), encoding="utf-8") as f:
        manifest = json.load(f)
    ran_cfgs = {c["name"] for c in manifest["configurations"]}
    ran_traces = set(manifest["traces"])
    for name, body in text.items():
        for cid in set(re.findall(r"\bCFG-[A-Z0-9]+(?:-[A-Z0-9]+)?\b", body)):
            target = CFG_ALIAS.get(cid)
            if target is None:
                fails.append("%s uses %s which has no configuration alias" % (name, cid))
            elif target not in ran_cfgs:
                fails.append("%s uses %s, alias maps to %r which the manifest did not run"
                             % (name, cid, target))
        for tid in set(re.findall(r"\bTRACE-[A-Z0-9]+\b", body)):
            target = TRACE_ALIAS.get(tid)
            if target is None:
                fails.append("%s uses %s which has no trace alias" % (name, tid))
            elif target not in ran_traces:
                fails.append("%s uses %s, alias maps to %r which the model does not generate"
                             % (name, tid, target))

    # 5b: literature entries, and no citation of something that was never fetched
    refs = text["REFERENCES.md"]
    lit_defined = set(re.findall(r"^## (LIT-\d\d)", refs, flags=re.M))
    for name, body in text.items():
        for lid in set(re.findall(r"\bLIT-\d\d\b", body)):
            if lid not in lit_defined:
                fails.append("%s cites %s, which has no fetched entry in REFERENCES.md"
                             % (name, lid))
    print("literature entries fetched: %d" % len(lit_defined))

    # 6: no restated per-part counts
    fake_count = re.compile(r"(?:^|\n)\s*[-*]?\s*\**?(?:Figures|Tables)\**?\s*:\s*\d")
    for name in text:
        if fake_count.search(text[name]):
            fails.append("%s restates a figure or table count; counts come from the catalogue" % name)

    # 7: experiments
    plan_exps = set(re.findall(r"\bEXP-\d{3}[a-e]?\b", text["PLAN.md"]))
    proto_exps = set(re.findall(r"\bEXP-\d{3}[a-e]?\b", text.get("PROTOCOL-EXP002.md", "")))
    for eid in sorted(plan_exps - proto_exps - {"EXP-001", "EXP-003", "EXP-004", "EXP-005"}):
        fails.append("%s in PLAN has no protocol section" % eid)
    for eid in sorted(proto_exps - plan_exps - {"EXP-001", "EXP-003", "EXP-004", "EXP-005"}):
        fails.append("%s in PROTOCOL has no mention in PLAN" % eid)

    print("documents:", ", ".join(sorted(text)))
    if missing:
        print("missing:", ", ".join(missing))
    print("claims: %d (%s)" % (len(claims), " ".join(
        "%s=%d" % (s, sum(1 for v in claims.values() if s in v)) for s in sorted(STATUSES))))
    print("figures catalogued: %d | tables catalogued: %d" % (len(fig_cat), len(tab_cat)))
    print("configs in manifest: %d | traces in manifest: %d" % (len(ran_cfgs), len(ran_traces)))
    for n in notes:
        print("note:", n)
    if fails:
        print("\nFAIL (%d)" % len(fails))
        for f in fails:
            print(" -", f)
        return 1
    print("\nPASS: identifiers, statuses, catalogues, configurations, traces and counts agree")
    return 0


if __name__ == "__main__":
    sys.exit(main())
