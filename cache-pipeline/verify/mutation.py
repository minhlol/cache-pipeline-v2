"""Injected defects. Each mutation must be caught by an existing test, otherwise the
suite has a gap, not a pass.

Each entry copies rtl/ to a temporary directory, applies one textual change, builds the
named testbench against the mutated copy, and requires that run to fail. A mutation that
survives is reported as a gap and makes this script exit non-zero.
"""

from __future__ import annotations

import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RTL = ROOT / "rtl"
TESTS = ROOT / "tests"

# (name, file, text to find, replacement, testbench that must catch it)
MUTATIONS = [
    (
        "store-buffer-forwards-oldest",
        "store_buffer.sv",
        "age_younger = ((delta >> (AGE_W - 1)) == {AGE_W{1'b0}}) && (delta != {AGE_W{1'b0}});",
        "age_younger = !(((delta >> (AGE_W - 1)) == {AGE_W{1'b0}}) && (delta != {AGE_W{1'b0}}));",
        "tb_storebuf",
    ),
    (
        "mshr-waiter-gets-word-zero",
        "mshr_controller.sv",
        "wbuf[fidx][fill_word] <= fill_data;",
        "wbuf[fidx][0] <= fill_data;",
        "tb_mshr",
    ),
    (
        "mshr-releases-on-every-beat",
        "mshr_controller.sv",
        "last_now[ci] = fill_valid && (fidx == ci) && fill_last;",
        "last_now[ci] = fill_valid && (fidx == ci);",
        "tb_mshr",
    ),
    (
        "pipeline-ignores-byte-mask",
        "cache_pipeline.sv",
        "(mem_q[s1_way*LINE_WORDS + s1_word] & ~be_mask(s1_wmask)) |",
        "(mem_q[s1_way*LINE_WORDS + s1_word] & ~be_mask(4'hf)) |",
        "tb_pipeline",
    ),
]


def build_and_run(work: Path, tb: str) -> tuple[int, str]:
    files = sorted(str(p) for p in (work / "rtl").glob("*.sv"))
    out = work / f"{tb}.vvp"
    cc = subprocess.run(
        ["iverilog", "-g2012", "-I", str(work / "rtl"), "-s", tb, "-o", str(out), *files,
         str(work / "tests" / f"{tb}.sv")],
        capture_output=True, text=True,
    )
    if cc.returncode != 0:
        return cc.returncode, cc.stdout + cc.stderr
    run = subprocess.run(["vvp", str(out)], capture_output=True, text=True)
    return run.returncode, run.stdout + run.stderr


def main() -> int:
    gaps = []
    caught = []
    report = ["# Mutation results", "",
              "Each row is one injected defect. A row with CAUGHT means an existing test failed",
              "against the mutated RTL, which is the only evidence that the test can fail at all.",
              ""]
    for name, filename, old, new, tb in MUTATIONS:
        with tempfile.TemporaryDirectory(prefix="mut-") as tmp:
            work = Path(tmp)
            shutil.copytree(RTL, work / "rtl")
            shutil.copytree(TESTS, work / "tests")
            target = work / "rtl" / filename
            text = target.read_text(encoding="utf-8")
            if old not in text:
                print(f"GAP {name}: pattern not found in {filename}")
                report.append(f"| {name} | {filename} | GAP, pattern not found |")
                gaps.append(name)
                continue
            target.write_text(text.replace(old, new, 1), encoding="utf-8")
            code, log = build_and_run(work, tb)
            failed = code != 0 or re.search(r"\bFAIL\b|\$fatal|ERROR", log) is not None
            if failed:
                first = next((ln.strip() for ln in log.splitlines()
                              if "FAIL" in ln or "fatal" in ln.lower()), "non-zero exit")
                print(f"CAUGHT {name} by {tb}: {first}")
                report.append(f"| {name} | {filename} | CAUGHT by {tb} | `{first}` |")
                caught.append(name)
            else:
                print(f"GAP {name}: {tb} passed against the mutated RTL")
                report.append(f"| {name} | {filename} | GAP, {tb} still passed | |")
                gaps.append(name)

    print(f"\nMUTATION summary: {len(caught)} caught, {len(gaps)} gaps")
    report.append("")
    report.append(f"Summary: {len(caught)} caught, {len(gaps)} gaps.")
    out = ROOT / "results" / "mutation.md"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text("\n".join(report) + "\n", encoding="utf-8")
    print(f"wrote {out.relative_to(ROOT)}")
    if gaps:
        print("gaps: " + ", ".join(gaps))
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
