"""Sweeps that the report's claims C8-C12 depend on.

    python experiments/sweep.py

Writes results/sweep_mshr.json, results/sweep_banks.json, results/sweep.json.

Why a separate script instead of editing cache_model.py: the model's CONFIGS list is the report's
ladder (C0..C5). A sweep is a different object, one axis at a time, and mixing the two is how the
last edition ended up quoting a baseline from two different configurations on adjacent pages.
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, os.path.join(ROOT, "model"))

import cache_model as m          # noqa: E402

OUT = os.path.join(ROOT, "results")


def measure(cfg, traces):
    rows = {}
    for name, tr in traces.items():
        res = m.run(cfg, tr)
        n = len(tr)
        rows[name] = {
            "cycles": res.cycles,
            "cyc_per_req": round(res.cyc_per_req(n), 2),
            "svc": round(res.avg_svc(), 2),
            "resp": round(res.avg_lat(), 2),
            "hit_rate": round(res.hit_rate(n), 2),
            "mlp": round(res.mlp, 2),
            "mshr_full": res.mshr_full,
            "stall": res.stall_cycles,
            "retry": res.retries,
            "bconf": res.conflicts,
            "merges": res.merges,
        }
    return rows


def write(name, data):
    path = os.path.join(OUT, name)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(data, f, indent=1, sort_keys=True)
    print("wrote", os.path.relpath(path, ROOT))


def main():
    tr = m.traces()

    # Một trục: chỉ số MSHR. Merge và replay tắt để phép đo nói về MSHR, không về ba thứ cùng lúc.
    mshr_axis = {}
    for n in (1, 2, 4, 8, 16, 32):
        cfg = m.Cfg("mshr=%d" % n, mshr=n)
        mshr_axis[str(n)] = measure(cfg, tr)
    write("sweep_mshr.json", mshr_axis)

    # Một trục: số bank, giữ MSHR=4 vì 4 là mức mà đường cong MSHR đã bão hoà một nửa.
    bank_axis = {}
    for b in (1, 2, 4, 8):
        cfg = m.Cfg("banks=%d" % b, mshr=4, merge=True, replay=True, banks=b,
                    store_buf=False)
        bank_axis[str(b)] = measure(cfg, tr)
    write("sweep_banks.json", bank_axis)

    # Bảng gọn để đọc bằng mắt, in ra stdout và lưu JSON song song.
    summary = {"mshr": {}, "banks": {}}
    for axis, data, label in (("mshr", mshr_axis, "MSHR"), ("banks", bank_axis, "bank")):
        print("\n%s | trace | cycles | cyc/req | MLP | mshr_full" % label)
        for k, rows in data.items():
            for tname in ("random", "line-burst", "mshr-sat"):
                r = rows[tname]
                print("%5s | %-10s | %6d | %6.2f | %5.2f | %5d"
                      % (k, tname, r["cycles"], r["cyc_per_req"], r["mlp"], r["mshr_full"]))
                summary[axis].setdefault(k, {})[tname] = r["cyc_per_req"]
    write("sweep.json", summary)


if __name__ == "__main__":
    main()
