"""Run every unit suite, count the cases that actually passed, and write the result.

Writes results/suite.md and results/suite.json. Exits non-zero if any suite fails, so
the same command is a gate as well as a report.
"""

from __future__ import annotations

import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RTL = ROOT / "rtl"
TESTS = ROOT / "tests"
BUILD = ROOT / "build"

SUITES = [
    ("tb_pipeline", "cache_pipeline: lookup, per-word valid, byte write, refill reservation"),
    ("tb_mshr", "mshr_controller: alloc, merge, waiter words, last-beat release"),
    ("tb_arbiter", "bank_arbiter: one grant per bank, no starvation"),
    ("tb_replay", "replay_queue: full, simultaneous push and pop, wrap"),
    ("tb_storebuf", "store_buffer: byte forwarding, drain, squash"),
    ("tb_top", "cache_top end to end against a reference memory"),
]


def run_suite(tb: str) -> tuple[int, list[str], str]:
    BUILD.mkdir(exist_ok=True)
    files = sorted(str(p) for p in RTL.glob("*.sv"))
    out = BUILD / f"suite_{tb}.vvp"
    cc = subprocess.run(
        ["iverilog", "-g2012", "-I", str(RTL), "-s", tb, "-o", str(out), *files,
         str(TESTS / f"{tb}.sv")],
        capture_output=True, text=True,
    )
    if cc.returncode != 0:
        return cc.returncode, [], cc.stdout + cc.stderr
    run = subprocess.run(["vvp", str(out)], capture_output=True, text=True)
    log = run.stdout + run.stderr
    passes = [ln.strip() for ln in log.splitlines() if re.match(r"\s*PASS\b", ln)]
    return run.returncode, passes, log


def main() -> int:
    rows = []
    failed = []
    total = 0
    for tb, what in SUITES:
        code, passes, log = run_suite(tb)
        ok = code == 0 and not re.search(r"\bFAIL\b", log)
        total += len(passes)
        rows.append({"suite": tb, "what": what, "cases": len(passes), "passed": ok})
        print(f"{'PASS' if ok else 'FAIL'} {tb}: {len(passes)} cases")
        if not ok:
            failed.append(tb)
            tail = "\n".join(log.splitlines()[-6:])
            print(tail)

    md = ["# Unit suites", "",
          "Produced by `python -X utf8 verify/suite_report.py`. Every row comes from a run,",
          "not from a count written by hand.", "",
          "| suite | what it proves | cases that printed PASS | result |",
          "| --- | --- | --- | --- |"]
    for r in rows:
        md.append(f"| `{r['suite']}` | {r['what']} | {r['cases']} | {'PASS' if r['passed'] else 'FAIL'} |")
    md += ["", f"Total cases that printed PASS: {total}. Suites: {len(rows)}."]
    (ROOT / "results" / "suite.md").write_text("\n".join(md) + "\n", encoding="utf-8")
    (ROOT / "results" / "suite.json").write_text(
        json.dumps({"suites": rows, "cases": total}, indent=2) + "\n", encoding="utf-8")
    print(f"\nSUITE summary: {total} cases in {len(rows)} suites, {len(failed)} failing")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
