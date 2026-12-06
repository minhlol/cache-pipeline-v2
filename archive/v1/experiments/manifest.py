"""Experiment manifest: the record a reader needs to reproduce a number.

    python experiments/manifest.py

Writes results/manifest.json and prints the configuration matrix.

Why this file exists. `python model/cache_model.py` is a provenance record, not a
reproduction record: it does not say which parameters were held constant, which trace
bytes were used, or what the metric actually counts. This script makes those things
explicit and machine-readable, so a claim can cite a manifest instead of a sentence.

The metric definitions below are the ones the code implements. If a definition here and
the code disagree, the code is right and this file is a bug.
"""
import hashlib
import json
import os
import platform
import shutil
import subprocess
import sys
from collections import Counter

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, os.path.join(ROOT, "model"))

import cache_model as m          # noqa: E402

METRIC_CONTRACT = {
    "interval": "cycle 0 to the cycle the last response is delivered; drain included, "
                "no warm-up, cache starts empty",
    "cycles": "length of the interval above, in cycles",
    "cyc_per_req": "cycles divided by the number of requests in the trace",
    "svc": "mean over requests of (response cycle - cycle accepted at stage 1 + 1); "
           "excludes queueing before acceptance",
    "resp": "mean over requests of (response cycle - arrival + 1); includes queueing, "
            "where arrival is the cycle the workload makes the request available",
    "mlp": "mean number of occupied MSHR entries per cycle over the whole interval, "
           "including cycles with no miss outstanding",
    "hit_rate": "(hits + merges) divided by requests, as a percentage, classified at first "
                "lookup only; retries after a full MSHR are never counted as hits",
    "not_measured": ["IPC", "clock frequency", "area", "energy", "out-of-order execution"],
}


def sha(obj):
    return hashlib.sha256(repr(obj).encode()).hexdigest()[:16]


def characterize(trace):
    lines = [r.addr >> 6 for r in trace]
    distinct = len(set(lines))
    reuse = Counter(lines)
    deltas = Counter(b - a for a, b in zip(lines, lines[1:]))
    gaps = [r.arrival for r in trace[:8]]
    trip = [r.addr & 3 for r in trace]
    return {
        "requests": len(trace),
        "store_share_pct": round(100 * sum(r.is_store for r in trace) / len(trace), 1),
        "distinct_lines": distinct,
        "accesses_per_line": round(len(trace) / distinct, 2),
        "max_reuse_of_one_line": max(reuse.values()),
        "top_line_strides": [d for d, _ in deltas.most_common(3)],
        "word_offset_constant": len(set(trip)) == 1,
        "first_arrivals": gaps,
        "arrival_span_cycles": trace[-1].arrival - trace[0].arrival,
        "sha256_16": sha([(r.rid, r.addr, r.is_store, r.arrival) for r in trace]),
    }


def toolchain():
    out = {"python": platform.python_version(), "machine": platform.machine()}
    for path in ("model/cache_model.py", "harness/tb_cache_top.sv"):
        full = os.path.join(ROOT, path)
        if os.path.exists(full):
            with open(full, "rb") as f:
                out[path + " sha256_16"] = hashlib.sha256(f.read()).hexdigest()[:16]
    # Same lookup order as harness/exp002_rtl.ps1: PATH first, then the default install root,
    # so the manifest records a version instead of blaming PATH.
    exe = shutil.which("iverilog") or r"C:\iverilog\bin\iverilog.exe"
    try:
        out["iverilog"] = subprocess.run(
            [exe, "-V"], capture_output=True, text=True, timeout=20
        ).stdout.splitlines()[0].strip()
    except Exception as exc:                       # noqa: BLE001
        out["iverilog"] = "unavailable: %s" % exc
    return out


def main():
    traces = m.traces()
    manifest = {
        "generated_by": "experiments/manifest.py",
        "geometry": {"sets": m.SETS, "ways": m.WAYS, "line_bytes": 64,
                     "address_bits": 32, "miss_latency_cycles": m.MISS_LATENCY,
                     "words_per_line": 16},
        "metric_contract": METRIC_CONTRACT,
        "configurations": [dict(vars(cfg)) for cfg in m.CONFIGS],
        "traces": {name: characterize(t) for name, t in traces.items()},
        "toolchain": toolchain(),
        "constants_not_swept": {
            "miss_latency_cycles": m.MISS_LATENCY,
            "issue_rate_per_cycle": 1,
            "refill_width_words": 16,
            "random_seed": 2506,
            "requests_per_trace": 256,
        },
    }
    # The console here is cp1252, which cannot encode the Vietnamese labels below.
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")

    path = os.path.join(ROOT, "results", "manifest.json")
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(manifest, f, indent=1, sort_keys=True)

    print("geometry:", manifest["geometry"])
    print("\ncấu hình: mọi tham số, không chỉ cái đang xét")
    fields = ["name", "pipelined", "mshr", "merge", "replay", "banks", "store_buf",
              "cwf", "early"]
    print(" | ".join(fields))
    for cfg in m.CONFIGS:
        d = vars(cfg)
        print(" | ".join(str(d.get(k, "")) for k in fields))
    print("\ntrace: độc lập hay phụ thuộc quyết định MLP trần")
    print("trace | req | store% | lines | reuse | stride | span | hash")
    for name, c in manifest["traces"].items():
        print("%-12s | %3d | %5.1f | %5d | %5.2f | %-8s | %5d | %s"
              % (name, c["requests"], c["store_share_pct"], c["distinct_lines"],
                 c["accesses_per_line"], c["top_line_strides"][0], c["arrival_span_cycles"],
                 c["sha256_16"]))
    print("\nwrote", os.path.relpath(path, ROOT))


if __name__ == "__main__":
    main()
