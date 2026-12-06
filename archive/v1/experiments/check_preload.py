"""Acceptance test for the preload feature, written before the feature was used.

    python experiments/check_preload.py

Two things must both be true:

A. With `preload_lines = 1` on TRACE-HOT, every request hits: zero misses, zero MSHR-full
   events, and the cycle count is identical at every MSHR capacity. This is the control
   CL-016 had to reject because a cold start put a 20-cycle fill inside the window.

B. With the default `preload_lines = 0`, the entire ladder reproduces the stored golden table
   cell for cell. A policy knob that silently changes an existing number is not a policy knob,
   it is a regression.

Exit code 1 if either fails.
"""
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "model"))

import cache_model as m          # noqa: E402

GOLDEN = os.path.join(ROOT, "results", "golden_before_preload.md")


def parse_md(text):
    """Build {(config, trace): [cells]} from the model's own markdown output."""
    out, cfg = {}, None
    for line in text.splitlines():
        head = re.match(r"### (.+)", line.strip())
        if head:
            cfg = head.group(1).strip()
            if not re.fullmatch(r"C[0-5] .+", cfg):
                cfg = None
            continue
        if line.startswith("|") and cfg:
            cells = [c.strip() for c in line.strip().strip("|").split("|")]
            if cells and cells[0] not in ("trace", "---") and not set(cells[0]) <= {"-"}:
                out[(cfg, cells[0].strip("`"))] = cells
    return out


def test_a():
    hot = m.traces()["hot-word"]
    rows = {}
    for k in (1, 2, 4, 8, 16, 32):
        r = m.run(m.Cfg("preload", mshr=k, preload_lines=1), hot)
        rows[k] = (r.cycles, r.misses, r.mshr_full, r.hits)
    print("A. TRACE-HOT với preload_lines=1")
    for k, (cyc, miss, full, hit) in rows.items():
        print("   mshr=%-2d cycles=%-4d misses=%-3d mshr_full=%-2d hits=%d" % (k, cyc, miss, full, hit))
    cycles = {v[0] for v in rows.values()}
    fails = []
    if any(v[1] for v in rows.values()):
        fails.append("A: còn miss trong chế độ preload")
    if any(v[2] for v in rows.values()):
        fails.append("A: còn sự kiện MSHR đầy trong chế độ preload")
    if len(cycles) != 1:
        fails.append("A: số chu kỳ khác nhau giữa các sức chứa: %s" % sorted(cycles))
    return fails, rows


def test_b():
    with open(GOLDEN, encoding="utf-8") as f:
        golden = parse_md(f.read())
    # main() cần cwd là ROOT vì nó ghi results.md; gọi qua subprocess cho đúng như người dùng chạy.
    subprocess.run([sys.executable, "model/cache_model.py"], cwd=ROOT,
                   capture_output=True, check=True)
    with open(os.path.join(ROOT, "results.md"), encoding="utf-8") as f:
        now = parse_md(f.read())
    diffs = [(k, golden[k], now.get(k)) for k in golden if now.get(k) != golden[k]]
    print("\nB. mặc định (preload_lines=0) so với golden")
    print("   ô trong golden: %d | ô khác: %d" % (len(golden), len(diffs)))
    for k, a, b in diffs[:5]:
        print("   ", k, a, "->", b)
    return (["B: %d ô lệch so với golden" % len(diffs)] if diffs else []), len(golden)


def main():
    # The console here is cp1252, which cannot encode the Vietnamese labels below.
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    fails, _ = test_a()
    fails_b, cells = test_b()
    fails += fails_b
    if fails:
        print("\nFAIL")
        for f in fails:
            print(" -", f)
        return 1
    print("\nPASS: preload làm TRACE-HOT thành toàn hit, và mặc định không xê dịch %d ô" % cells)
    return 0


if __name__ == "__main__":
    sys.exit(main())
