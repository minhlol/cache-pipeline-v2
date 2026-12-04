"""Paired differences between two configurations on the same trace.

    python experiments/pairs.py

Rule this enforces: a quantitative sentence in the report is a difference between two
configurations measured on the same trace, never an absolute value quoted on its own. The CWF
sweep showed why. After the arrival fix the absolute `resp` column moved by up to 127 cycles on
the random trace, while every CWF delta stayed exactly where it was, to the tenth of a cycle.

Each pair differs in exactly one field, and the field is named in the output so the table cannot
silently become a two-field comparison.
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "model"))

import cache_model as m          # noqa: E402

PAIRS = [
    # label, base, treatment, the field or fields that are allowed to differ
    ("pipe vs block", "C0 blocking", "C1 pipelined", ["pipelined"]),
    ("mshr4 vs pipe", "C1 pipelined", "C2 +MSHR4", ["mshr"]),
    ("merge vs mshr4", "C2 +MSHR4", "C3 +merge", ["merge"]),
    ("replay vs merge", "C3 +merge", "C4 +replay", ["replay"]),
    # Two fields, deliberately paired and labelled as such: this is the row the report must never
    # present as a pure bank effect.
    ("banks+storebuf vs replay", "C4 +replay", "C5 +4banks", ["banks", "store_buf"]),
    ("cwf vs banks", "C5 +4banks", "C6 +critical-word", ["cwf"]),
    ("early vs cwf", "C6 +critical-word", "C7 +early restart", ["early"]),
]


def find(name):
    for cfg in list(m.CONFIGS) + [m.C6, m.C7]:
        if cfg.name == name:
            return cfg
    raise KeyError(name)


def differ(a, b):
    fields = [f for f in vars(a) if f != "name" and getattr(a, f) != getattr(b, f)]
    return fields


def main():
    traces = m.traces()
    out = {}
    print("pair | trace | cycles base -> treatment (delta) | cyc/req (delta) | field")
    for label, base_name, tre, field in PAIRS:
        a, b = find(base_name), find(tre)
        changed = sorted(differ(a, b))
        if changed != sorted(field):
            print("NOTE pair %r differs in %s, expected %s" % (label, changed, sorted(field)))
        out[label] = {"base": base_name, "treatment": tre, "changed_fields": changed, "rows": {}}
        for tname, tr in traces.items():
            ra, rb = m.run(a, tr), m.run(b, tr)
            n = len(tr)
            d_cyc = rb.cycles - ra.cycles
            d_cpr = round(rb.cyc_per_req(n) - ra.cyc_per_req(n), 2)
            out[label]["rows"][tname] = {"cycles": [ra.cycles, rb.cycles, d_cyc],
                                         "cyc_per_req": [round(ra.cyc_per_req(n), 2),
                                                         round(rb.cyc_per_req(n), 2), d_cpr]}
            print("%-14s | %-12s | %5d -> %5d (%+d) | %6.2f -> %6.2f (%+6.2f) | %s"
                  % (label, tname, ra.cycles, rb.cycles, d_cyc,
                     ra.cyc_per_req(n), rb.cyc_per_req(n), d_cpr, field))
    path = os.path.join(ROOT, "results", "pairs.json")
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(out, f, indent=1, sort_keys=True)
    print("\nwrote", os.path.relpath(path, ROOT))


if __name__ == "__main__":
    main()
