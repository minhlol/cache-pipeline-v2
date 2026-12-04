"""EXP-002 comparator: two record sets in, one verdict out.

    python experiments/exp002_compare.py exp002a

Reads results/compare/<seq>/ from both sides and applies the two layers of
PROTOCOL-EXP002.md separately: functional equivalence is mandatory and any single failure
ends the sequence as FAIL; temporal equivalence is reported per checkpoint and never
turned into a functional verdict.

Two comparison rules exist because the two implementations expose different detail, and
pretending otherwise would manufacture divergences:

  * `stage` is informational. It names the pipeline stage on one side and the module on
    the other; it is not a property of the machine.
  * `mshr.state.entry` is a slot number. The model never reuses a slot and the RTL does,
    so slot numbers are compared only as "was this an allocate, a merge or a refusal".

Refill beats: the model has one fill event per line, with beat = words per line. Only that
final beat is compared; the RTL's earlier beats are counted, not diffed.
"""

import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CMP = os.path.join(ROOT, "results", "compare")

FUNCTIONAL = ["accounting", "identity", "data", "status", "ordering", "phantom"]

# The rule that governs each checkpoint. Part 3.1 of the report is not written yet, so
# these are quoted from the protocol itself, which is the operative specification today.
GOVERNING = {
    "accept": "PROTOCOL-EXP002.md, checkpoints: the controller takes the request into "
              "stage 1 on the cycle it is accepted",
    "lookup": "PROTOCOL-EXP002.md, checkpoints: tag compare completes, bank selected",
    "mshr": "PROTOCOL-EXP002.md, merge mapping rule: a secondary miss keeps its own "
            "identity and records the primary's request_id",
    "mem_issue": "PROTOCOL-EXP002.md, checkpoints: memory request leaves the controller",
    "refill": "PROTOCOL-EXP002.md, checkpoints: fill write into the data array",
    "complete": "PROTOCOL-EXP002.md, checkpoints: response leaves the controller",
}


def load_jsonl(path):
    out = []
    if not os.path.exists(path):
        return out
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if line:
                out.append(json.loads(line))
    return out


def load_trace(path):
    trace = {}
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            p = line.split()
            rid = int(p[0], 0)
            trace[rid] = {"address": int(p[1], 16), "write": int(p[2], 0) == 1}
    return trace





def accounting(events, trace):
    """accepted = completed + outstanding, every cycle, counted over requests and not
    over events: a refused request is accepted twice at stage 1 and is still one
    transaction."""
    first_accept, complete_cycle = {}, {}
    for e in events:
        rid = e["request_id"]
        if e["event_type"] == "accept":
            if rid not in first_accept or e["cycle"] < first_accept[rid]:
                first_accept[rid] = e["cycle"]
        elif e["event_type"] == "complete":
            complete_cycle[rid] = e["cycle"]
    fails = []
    a = c = 0
    for cyc in sorted(set(first_accept.values()) | set(complete_cycle.values())):
        a = sum(1 for v in first_accept.values() if v <= cyc)
        c = sum(1 for v in complete_cycle.values() if v <= cyc)
        if c > a:
            fails.append("cycle %d: %d completions against %d acceptances" % (cyc, c, a))
            break
    total_acc = len(first_accept)
    total_done = len(complete_cycle)
    if total_done != total_acc:
        fails.append("end: accepted %d, completed %d, outstanding %d"
                     % (total_acc, total_done, total_acc - total_done))
    if total_acc != len(trace):
        fails.append("accepted %d of %d trace requests" % (total_acc, len(trace)))
    return {
        "ok": not fails,
        "accepted": total_acc,
        "completed": total_done,
        "outstanding": total_acc - total_done,
        "failures": fails,
    }


def check_identity(model, rtl, trace):
    fails = []
    m = [t["request_id"] for t in model]
    r = [t["request_id"] for t in rtl]
    if len(m) != len(set(m)):
        fails.append("model has duplicate request records")
    if len(r) != len(set(r)):
        fails.append("rtl has duplicate request records")
    if set(m) != set(r):
        only_m = sorted(set(m) - set(r))
        only_r = sorted(set(r) - set(m))
        fails.append("request sets differ: model-only %s, rtl-only %s" % (only_m, only_r))
    if len(m) != len(trace):
        fails.append("model records %d of %d trace requests" % (len(m), len(trace)))
    if len(r) != len(trace):
        fails.append("rtl records %d of %d trace requests" % (len(r), len(trace)))
    return {"ok": not fails, "failures": fails}


def check_data(model, rtl):
    fails = []
    rmap = {t["request_id"]: t for t in rtl}
    for t in model:
        o = rmap.get(t["request_id"])
        if o is None:
            continue
        if t["operation"] != o["operation"]:
            fails.append("request %d: operation model %s, rtl %s"
                         % (t["request_id"], t["operation"], o["operation"]))
        if t["write_data"] != o["write_data"]:
            fails.append("request %d: write_data model %r, rtl %r"
                         % (t["request_id"], t["write_data"], o["write_data"]))
        if t["response_data"] != o["response_data"]:
            fails.append("request %d: response_data model %r, rtl %r"
                         % (t["request_id"], t["response_data"], o["response_data"]))
    return {"ok": not fails, "failures": fails}


def check_status(model, rtl):
    fails = []
    rmap = {t["request_id"]: t for t in rtl}
    ids = set(rmap)
    for t in model:
        o = rmap.get(t["request_id"])
        if o is None:
            continue
        if t["response_status"] != o["response_status"]:
            fails.append("request %d: status model %s, rtl %s"
                         % (t["request_id"], t["response_status"], o["response_status"]))
        if t["mshr_primary"] != o["mshr_primary"]:
            fails.append("request %d: mshr_primary model %d, rtl %d"
                         % (t["request_id"], t["mshr_primary"], o["mshr_primary"]))
    for side, recs in (("model", model), ("rtl", rtl)):
        for t in recs:
            if t["response_status"] == "merged_into" and t["mshr_primary"] not in ids:
                fails.append("%s: request %d merged into a primary %d that has no record"
                             % (side, t["request_id"], t["mshr_primary"]))
            if t["response_status"] == "merged_into" and t["mshr_primary"] == t["request_id"]:
                fails.append("%s: request %d is merged into itself" % (side, t["request_id"]))
    return {"ok": not fails, "failures": fails}


def check_ordering(model, rtl, trace):
    """The ordering contract, applied to each side:
       a request completes no earlier than it is accepted, and never before its primary;
       accept_order and complete_order are permutations of 1..n."""
    fails = []
    for side, recs in (("model", model), ("rtl", rtl)):
        n = len(recs)
        ids = {t["request_id"]: t for t in recs}
        if sorted(t["accept_order"] for t in recs) != list(range(1, n + 1)):
            fails.append("%s: accept_order is not a permutation of 1..%d" % (side, n))
        if sorted(t["complete_order"] for t in recs) != list(range(1, n + 1)):
            fails.append("%s: complete_order is not a permutation of 1..%d" % (side, n))
        for t in recs:
            if t["complete_cycle"] < t["accept_cycle"]:
                fails.append("%s: request %d completed at %d before it was accepted at %d"
                             % (side, t["request_id"], t["complete_cycle"],
                                t["accept_cycle"]))
            if t["response_status"] == "merged_into":
                p = ids.get(t["mshr_primary"])
                if p is not None and t["complete_cycle"] < p["complete_cycle"]:
                    fails.append("%s: request %d (merged) completed at %d before its "
                                 "primary %d at %d"
                                 % (side, t["request_id"], t["complete_cycle"],
                                    p["request_id"], p["complete_cycle"]))
    return {"ok": not fails, "failures": fails}


def check_phantom(model, rtl, trace):
    fails = []
    for side, recs in (("model", model), ("rtl", rtl)):
        for t in recs:
            src = trace.get(t["request_id"])
            if src is None:
                fails.append("%s: request %d is not in the trace" % (side, t["request_id"]))
                continue
            if t["address"] != src["address"]:
                fails.append("%s: request %d address 0x%x, trace says 0x%x"
                             % (side, t["request_id"], t["address"], src["address"]))
            if (t["operation"] == "write") != src["write"]:
                fails.append("%s: request %d operation %s but the trace says %s"
                             % (side, t["request_id"], t["operation"],
                                "write" if src["write"] else "read"))
    return {"ok": not fails, "failures": fails}


def normalise_event(e):
    """The comparable part of an event: cycle, type and the state fields that name
    mechanism. Slot numbers and stage labels are excluded (see module docstring)."""
    st = e.get("state") or {}
    if e["event_type"] == "mshr":
        keep = ("action", "primary")
    elif e["event_type"] == "refill":
        keep = ("line", "beat", "of")
    elif e["event_type"] == "lookup":
        keep = ("hit", "set", "way")
    elif e["event_type"] == "arrival":
        keep = ()          # a workload event; queue depth is an implementation detail
    else:
        keep = tuple(st.keys())
    return {k: st.get(k) for k in keep}


def compare_temporal(events_model, events_rtl):
    """Per checkpoint, per request. Only events present on both sides are compared, and a
    missing event is reported separately because it is a mechanism gap, not a cycle gap."""
    def index(events):
        idx = {}
        for e in events:
            if e["event_type"] == "refill" and e["state"].get("beat") != e["state"].get("of"):
                continue          # earlier beats: model has none to compare against
            idx.setdefault((e["request_id"], e["event_type"]), []).append(e)
        return idx

    mi, ri = index(events_model), index(events_rtl)
    per_type, divergences, missing = {}, [], []
    for key in sorted(set(mi) | set(ri), key=lambda k: (k[0], k[1])):
        ml = mi.get(key, [])
        rl = ri.get(key, [])
        etype = key[1]
        bucket = per_type.setdefault(etype, {"match": 0, "differ": 0, "missing": 0})
        if not ml or not rl:
            bucket["missing"] += 1
            side = "model" if not ml else "rtl"
            other = "rtl" if side == "model" else "model"
            missing.append({"request_id": key[0], "event_type": etype,
                            "absent_on": side, "present_on": other})
            continue
        m, r = ml[0], rl[0]
        if m["cycle"] == r["cycle"]:
            bucket["match"] += 1
        else:
            bucket["differ"] += 1
            ms, rs = normalise_event(m), normalise_event(r)
            first_field = None
            for k in ms:
                if ms.get(k) != rs.get(k):
                    first_field = {"field": k, "model": ms.get(k), "rtl": rs.get(k)}
                    break
            divergences.append({
                "request_id": key[0], "event_type": etype,
                "cycle_model": m["cycle"], "cycle_rtl": r["cycle"],
                "delta": r["cycle"] - m["cycle"],
                "first_differing_state_field": first_field,
            })
    divergences.sort(key=lambda d: (min(d["cycle_model"], d["cycle_rtl"]),
                                    d["request_id"], d["event_type"]))
    return per_type, divergences, missing


def root_cause(events_model, events_rtl, divergences):
    """An interpretation, and only when the record supports it.

    The one-cycle floor is not a mystery: if the acceptance sequence matches exactly and
    every lookup is exactly one cycle later in the RTL, the difference cannot be in
    acceptance or in the miss path, it is inside the stage that reads the array."""
    def first_accept(events):
        out = {}
        for e in events:
            if e["event_type"] == "accept":
                rid = e["request_id"]
                if rid not in out or e["cycle"] < out[rid]:
                    out[rid] = e["cycle"]
        return out

    same_accept = first_accept(events_model) == first_accept(events_rtl)
    look = [d for d in divergences if d["event_type"] == "lookup"]
    floor = bool(look) and all(d["delta"] == 1 for d in look)
    if same_accept and floor:
        return ("the model performs the array read in the cycle it accepts the request, "
                "while the RTL registers S1 and then S2, so its tag compare lands one "
                "cycle later. The evidence is in this record: the acceptance sequence is "
                "identical and every one of the lookups is exactly one cycle later.")
    return "unknown"


def first_divergence_report(events_model, events_rtl, divergences, missing):
    """The five items PROTOCOL-EXP002.md requires, in the order it requires them."""
    if not divergences and not missing:
        return None
    first = divergences[0] if divergences else {
        "request_id": missing[0]["request_id"], "event_type": missing[0]["event_type"],
        "cycle_model": None, "cycle_rtl": None, "first_differing_state_field": None,
    }
    cut = min([c for c in (first["cycle_model"], first["cycle_rtl"]) if c is not None]
              + [10 ** 9])
    # last event that matched on both sides, before the first mismatch
    matched = []
    for e in sorted(events_model, key=lambda x: (x["cycle"], x["request_id"])):
        if e["cycle"] >= cut:
            break
        for f in events_rtl:
            if (f["request_id"] == e["request_id"]
                    and f["event_type"] == e["event_type"]
                    and f["cycle"] == e["cycle"]):
                matched.append({"cycle": e["cycle"], "request_id": e["request_id"],
                                "event_type": e["event_type"]})
                break
    last = matched[-1] if matched else None
    if first["first_differing_state_field"]:
        item3 = first["first_differing_state_field"]
    elif missing and missing[0]["event_type"] == first["event_type"]:
        item3 = {"field": "<event absent>", "model": "present" if missing[0]["absent_on"] == "rtl" else "absent",
                 "rtl": "present" if missing[0]["absent_on"] == "model" else "absent"}
    else:
        item3 = None
    cause = root_cause(events_model, events_rtl, divergences)
    return {
        "1_last_matching_event": last,
        "2_first_non_matching_event": first,
        "3_first_differing_state_field": item3,
        "4_governing_rule": GOVERNING.get(first["event_type"], "unknown"),
        "5_root_cause": cause,
        "5_what_would_settle_it": (
            None if cause != "unknown" else
            "EXP-003 (per-transaction stall-cause instrumentation: bank conflict, port "
            "busy, MSHR full, replay, store-buffer hit, arbitration loss) compared cause "
            "by cause against the model's own stall accounting."),
    }


def main(argv):
    if len(argv) != 2:
        print(__doc__.strip())
        return 2
    seq = argv[1]
    d = os.path.join(CMP, seq)
    trace = load_trace(os.path.join(ROOT, "trace", "directed", seq + ".trace"))
    model = load_jsonl(os.path.join(d, "transactions_model.jsonl"))
    rtl = load_jsonl(os.path.join(d, "transactions_rtl.jsonl"))
    ev_m = load_jsonl(os.path.join(d, "events_model.jsonl"))
    ev_r = load_jsonl(os.path.join(d, "events_rtl.jsonl"))

    if not rtl or not ev_r:
        print("FAIL %s: the RTL side produced no records in %s" % (seq, d))
        return 2

    tests = {
        "accounting": {"model": accounting(ev_m, trace), "rtl": accounting(ev_r, trace)},
        "identity": check_identity(model, rtl, trace),
        "data": check_data(model, rtl),
        "status": check_status(model, rtl),
        "ordering": check_ordering(model, rtl, trace),
        "phantom": check_phantom(model, rtl, trace),
    }
    functional_ok = all(
        (v["model"]["ok"] and v["rtl"]["ok"]) if k == "accounting" else v["ok"]
        for k, v in tests.items())
    failed = [k for k in FUNCTIONAL if not (
        (tests[k]["model"]["ok"] and tests[k]["rtl"]["ok"]) if k == "accounting"
        else tests[k]["ok"])]

    per_type, divergences, missing = compare_temporal(ev_m, ev_r)
    report = first_divergence_report(ev_m, ev_r, divergences, missing)

    verdict = {
        "sequence": seq,
        "functional": {
            "verdict": "PASS" if functional_ok else "FAIL",
            "failed_tests": failed,
            "tests": tests,
        },
        "temporal": {
            "per_checkpoint": per_type,
            "divergences": divergences,
            "events_absent_on_one_side": missing,
        },
        "first_divergence": report,
    }
    out = os.path.join(d, "verdict.json")
    with open(out, "w", encoding="utf-8") as f:
        json.dump(verdict, f, indent=2)
        f.write("\n")

    print("%s: functional %s%s" % (seq, verdict["functional"]["verdict"],
                                   "" if functional_ok else " (%s)" % ", ".join(failed)))
    for etype in sorted(per_type):
        b = per_type[etype]
        print("  %-10s match %3d  differ %3d  missing %3d"
              % (etype, b["match"], b["differ"], b["missing"]))
    if report:
        print("  first divergence: request %s at %s, model cycle %s, rtl cycle %s"
              % (report["2_first_non_matching_event"]["request_id"],
                 report["2_first_non_matching_event"]["event_type"],
                 report["2_first_non_matching_event"]["cycle_model"],
                 report["2_first_non_matching_event"]["cycle_rtl"]))
    print("wrote %s" % out.replace("\\", "/"))
    return 0 if functional_ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
