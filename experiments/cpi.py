"""Analytic CPI estimate from the measured cache cost.

    python experiments/cpi.py

Writes results/cpi.json and prints the table the report quotes.

Why an estimate and not a measurement: there is no CPU model here. The cache model
measures, per configuration, the number of cycles one request occupies the controller
(`cyc/req`). That number is the only measured input. Everything else in the CPI formula
is an assumption listed below and repeated in the report.

    CPI = 1 + f_branch * branch_penalty + f_mem * (cyc_per_req - 1)

The last term is the exposed cost per memory instruction: the controller accepts one
request per cycle, so `cyc_per_req - 1` is the average number of cycles a request keeps
the machine busy beyond its own acceptance. For a blocking configuration that is the whole
miss; for a pipelined one it is what the overlap failed to hide.

The formula deliberately has no separate load-use term. With hit latency 3 cycles, the
load-use stall is inside the measured per-request cost whenever the access hits; adding it
again would count the same cycles twice.
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, os.path.join(ROOT, "model"))

import cache_model as m          # noqa: E402

OUT = os.path.join(ROOT, "results", "cpi.json")

# Assumed instruction mixes. f_mem counts instructions that touch the data cache,
# f_branch counts branches, and the rest are ALU or register moves that never stall.
MIXES = {
    "balanced": {"f_mem": 0.30, "f_branch": 0.15},
    "load-heavy": {"f_mem": 0.45, "f_branch": 0.10},
    "branch-heavy": {"f_mem": 0.25, "f_branch": 0.25},
}

BRANCH_PENALTY = 2      # stall-until-resolved, branch decided in EX: IF/ID held for 2 cycles
TRACE = "random"        # almost every request misses, so the memory term is at its worst


def main():
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    tr = m.traces()[TRACE]
    rows = []
    for cfg in m.CONFIGS:
        res = m.run(cfg, tr)
        n = len(tr)
        cyc_per_req = res.cyc_per_req(n)
        exposed = cyc_per_req - 1.0
        cpi = {}
        for name, mix in MIXES.items():
            cpi[name] = 1.0 + mix["f_branch"] * BRANCH_PENALTY + mix["f_mem"] * exposed
        rows.append({
            "config": cfg.name,
            "cycles": res.cycles,
            "cyc_per_req": round(cyc_per_req, 2),
            "exposed_per_access": round(exposed, 2),
            "misses": res.misses,
            "hits": res.hits,
            "merges": res.merges,
            "mlp": round(res.mlp, 2),
            "cpi": {k: round(v, 2) for k, v in cpi.items()},
        })

    payload = {
        "estimated_by": "experiments/cpi.py",
        "formula": "CPI = 1 + f_branch * branch_penalty + f_mem * (cyc_per_req - 1)",
        "branch_penalty_cycles": BRANCH_PENALTY,
        "trace": TRACE,
        "requests": len(tr),
        "mixes": MIXES,
        "note": ("cyc_per_req is measured by the cache model; the mix and the branch "
                 "penalty are assumptions. No CPU was simulated."),
        "rows": rows,
    }
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        json.dump(payload, f, indent=1, ensure_ascii=False)

    head = "| Cấu hình | Chu kỳ/yêu cầu | Chu kỳ lộ ra mỗi truy cập | CPI cân bằng | CPI nhiều load | CPI nhiều nhánh |"
    print(head)
    print("|---|---:|---:|---:|---:|---:|")
    for r in rows:
        print("| %s | %.2f | %.2f | %.2f | %.2f | %.2f |" % (
            r["config"], r["cyc_per_req"], r["exposed_per_access"],
            r["cpi"]["balanced"], r["cpi"]["load-heavy"], r["cpi"]["branch-heavy"]))
    print("\nwrote", os.path.relpath(OUT, ROOT))


if __name__ == "__main__":
    main()
