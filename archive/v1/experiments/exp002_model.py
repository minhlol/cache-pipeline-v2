"""EXP-002, model side: one directed trace in, transaction and event streams out.

    python experiments/exp002_model.py trace/directed/exp002a.trace

The trace file is the only input, and the RTL testbench is handed the same bytes, which is
what makes the two record sets comparable at all. Configuration is the one fixed in
PROTOCOL-EXP002.md: four MSHRs, merging, replay, four banks, no store buffer, cold start.

Nothing here decides any timing. The observer only records what `run()` already does.
"""

import hashlib
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "model"))

import cache_model as cm  # noqa: E402

# PROTOCOL-EXP002.md, "Common configuration".
CORR = cm.Cfg("CORR", mshr=4, merge=True, replay=True, banks=4, store_buf=False,
              early=True)


class JsonlObserver:
    """Writes the two record streams. Field order follows the protocol and is fixed."""

    def __init__(self, events_path, txn_path):
        self.events_f = open(events_path, "w", encoding="utf-8")
        self.txn_f = open(txn_path, "w", encoding="utf-8")
        self.merged_into = 0

    def event(self, cycle, request_id, event_type, stage, state):
        rec = {"cycle": cycle, "request_id": request_id,
               "event_type": event_type, "stage": stage, "state": state}
        self.events_f.write(json.dumps(rec, separators=(",", ":")) + "\n")

    def txn(self, rec):
        if rec.get("response_status") == "merged_into":
            self.merged_into += 1
        self.txn_f.write(json.dumps(rec, separators=(",", ":")) + "\n")

    def close(self):
        self.events_f.close()
        self.txn_f.close()


def parse_trace(path):
    trace = []
    with open(path, encoding="utf-8") as f:
        for lineno, line in enumerate(f, 1):
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            parts = line.split()
            if len(parts) not in (4, 5):
                raise ValueError("%s:%d: expected 4 or 5 fields, got %d"
                                 % (path, lineno, len(parts)))
            rid = int(parts[0], 0)
            addr = int(parts[1], 16)
            we = int(parts[2], 0)
            wdata = int(parts[3], 16)
            arrival = int(parts[4], 0) if len(parts) == 5 else rid
            trace.append(cm.Req(rid, addr, is_store=bool(we),
                                arrival=arrival, wdata=wdata))
    return trace


def main(argv):
    if len(argv) != 2:
        print(__doc__.strip())
        return 2
    trace_path = argv[1]
    seq = os.path.splitext(os.path.basename(trace_path))[0]
    out_dir = os.path.join(ROOT, "results", "compare", seq)
    os.makedirs(out_dir, exist_ok=True)

    trace = parse_trace(trace_path)
    obs = JsonlObserver(os.path.join(out_dir, "events_model.jsonl"),
                        os.path.join(out_dir, "transactions_model.jsonl"))
    res = cm.run(CORR, trace, obs=obs)
    obs.close()

    with open(trace_path, "rb") as f:
        digest = hashlib.sha256(f.read()).hexdigest()
    accepted = len(trace)
    completed = res.served
    summary = {
        "side": "model",
        "sequence": seq,
        "trace": trace_path.replace("\\", "/"),
        "trace_sha256": digest,
        "config": {"name": CORR.name, "pipelined": CORR.pipelined, "mshr": CORR.mshr,
                   "merge": CORR.merge, "replay": CORR.replay, "banks": CORR.banks,
                   "store_buf": CORR.store_buf, "early": CORR.early,
                   "preload_lines": CORR.preload_lines},
        "geometry": {"sets": cm.SETS, "ways": cm.WAYS, "line_bytes": 64,
                     "words_per_line": cm.WORDS, "miss_latency": cm.MISS_LATENCY},
        "cycles": res.cycles,
        "requests": accepted,
        "completed": completed,
        "outstanding": accepted - completed,
        "accounting_holds": completed == accepted,
        "merges": obs.merged_into,
        "merges_first_lookup": res.merges,
        "mshr_full": res.mshr_full,
        "conflicts": res.conflicts,
    }
    with open(os.path.join(out_dir, "summary_model.json"), "w", encoding="utf-8") as f:
        json.dump(summary, f, indent=2)
        f.write("\n")

    print("%s: %d requests, %d completed, %d cycles, %d merges, %d mshr-full, %d conflicts"
          % (seq, accepted, completed, res.cycles, res.merges, res.mshr_full,
             res.conflicts))
    print("wrote %s" % os.path.join(out_dir, "transactions_model.jsonl").replace("\\", "/"))
    return 0 if completed == accepted else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
