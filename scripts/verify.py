"""Portable simulator runner and independent byte-memory oracle (stdlib only)."""

from __future__ import annotations
from pathlib import Path
import argparse, hashlib, json, os, random, shutil, subprocess, sys, time

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "build" / "verified"
OUT = ROOT / "results" / "verified"


class Simulator:
    def __init__(self, iverilog=None, vvp=None, ivl=None):
        self.iverilog = iverilog or os.getenv("IVERILOG") or shutil.which("iverilog")
        self.vvp = vvp or os.getenv("VVP") or shutil.which("vvp")
        if not self.iverilog and Path("C:/iverilog/bin/iverilog.exe").exists():
            self.iverilog = "C:/iverilog/bin/iverilog.exe"
            self.vvp = "C:/iverilog/bin/vvp.exe"
        self.ivl = ivl or os.getenv("IVERILOG_IVL")
        if not self.iverilog or not self.vvp:
            raise RuntimeError(
                "Install Icarus Verilog 13+ and put iverilog/vvp on PATH. See docs/CAI_DAT_VA_CHAY.md."
            )
        BUILD.mkdir(parents=True, exist_ok=True)
        OUT.mkdir(parents=True, exist_ok=True)
        self.version = subprocess.run(
            [self.iverilog, "-V"], capture_output=True, text=True
        ).stdout.splitlines()[0]

    def command(self, args, name):
        r = subprocess.run(
            [str(x) for x in args],
            cwd=ROOT,
            capture_output=True,
            text=True,
            timeout=120,
        )
        (BUILD / (name + ".log")).write_text(
            r.stdout + r.stderr, encoding="utf-8", newline="\n"
        )
        if r.returncode:
            raise RuntimeError(
                f"{name} failed (exit {r.returncode}):\n{r.stdout[-2000:]}\n{r.stderr[-2000:]}"
            )
        return r.stdout

    def compile(self, top, sources, name, params=None):
        image = BUILD / (name + ".vvp")
        cmd = [self.iverilog]
        if self.ivl:
            cmd += ["-B", self.ivl]
        cmd += ["-g2012", "-s", top, "-o", image]
        for k, v in (params or {}).items():
            cmd += ["-P", f"{top}.{k}={v}"]
        self.command(cmd + [ROOT / p for p in sources], name + "-compile")
        return image

    def run(self, image, name, **plus):
        cmd = [self.vvp]
        if self.ivl:
            cmd += ["-M", self.ivl]
        return self.command(
            cmd + [image] + [f"+{k}={v}" for k, v in plus.items()], name
        )


def load_trace(path):
    rows = []
    for line in Path(path).read_text(encoding="utf-8").splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        p = line.split()
        rows.append(
            dict(
                id=int(p[0]),
                addr=int(p[1], 16),
                write=int(p[2]),
                data=int(p[3], 16),
                arrival=int(p[4]),
                be=int(p[5], 16) if len(p) > 5 else 15,
            )
        )
    if not rows or len({r["id"] for r in rows}) != len(rows):
        raise ValueError("Trace needs unique request IDs.")
    return rows


def check_transactions(trace, transactions):
    """ISA-independent sequential byte-memory specification, with exact event counts."""
    rows = load_trace(trace)
    tx = [
        json.loads(s)
        for s in Path(transactions).read_text(encoding="utf-8").splitlines()
        if s.strip()
    ]
    if len(rows) != len(tx):
        raise AssertionError(f"{len(rows)} requests, {len(tx)} completions")
    memory = {}
    seen = set()
    svc = []
    resp = []
    wait = []
    for r, t in zip(rows, tx):
        assert t["request_id"] == r["id"] and t["request_id"] not in seen
        seen.add(t["request_id"])
        assert t["address"] == r["addr"]
        assert (
            t["write"] == r["write"]
            and t["write_data"] == r["data"]
            and t["byte_enable"] == r["be"]
        )
        assert t["arrival"] == r["arrival"]
        assert r["arrival"] <= t["accept_cycle"] < t["complete_cycle"]
        if len(seen) > 1:
            prev = tx[len(seen) - 2]
            assert (
                prev["accept_cycle"] < t["accept_cycle"]
                and prev["complete_cycle"] < t["complete_cycle"]
            )
        assert t["error"] == int(bool(r["addr"] & 3))
        expected = 0
        if not (r["addr"] & 3):
            old = memory.get(r["addr"], r["addr"] ^ 0xA5A5A5E5)
            if r["write"]:
                mask = sum(255 << (8 * b) for b in range(4) if r["be"] & (1 << b))
                memory[r["addr"]] = (old & ~mask) | (r["data"] & mask)
            else:
                expected = old
        assert (
            t["response_data"] == expected
        ), f"id {r['id']}: expected {expected:x}, got {t['response_data']:x}"
        wait.append(t["accept_cycle"] - r["arrival"])
        svc.append(t["complete_cycle"] - t["accept_cycle"])
        resp.append(t["complete_cycle"] - r["arrival"])
    mean = lambda xs: sum(xs) / len(xs)
    assert all(w + s == r for w, s, r in zip(wait, svc, resp))
    return dict(
        passed=True,
        requests=len(rows),
        mean_wait=mean(wait),
        mean_service=mean(svc),
        mean_response=mean(resp),
        # Hash the normalized bytes: the simulator writes CRLF on Windows, and the
        # stored record must not depend on the host that produced it.
        transactions_sha256=hashlib.sha256(
            Path(transactions).read_bytes().replace(b"\r\n", b"\n")
        ).hexdigest(),
    )


def write_trace(path, rows):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(
        "# id address write data arrival byte_enable\n"
        + "".join(
            f"{i} 0x{a:08x} {w} 0x{d:08x} {t} {be:x}\n"
            for i, (a, w, d, t, be) in enumerate(rows)
        ),
        encoding="utf-8",
        newline="\n",
    )


def generated_traces():
    dest = BUILD / "traces"
    dest.mkdir(exist_ok=True)
    found = {}
    for seed in [7, 2506, 2026]:
        rng = random.Random(seed)
        rows = []
        for i in range(900):
            # Mix hot words, same-set conflicts and a larger working set.
            addr = rng.choice(
                [
                    rng.randrange(16) * 4,
                    rng.randrange(32) * 128,
                    rng.randrange(4096) * 4,
                ]
            )
            rows.append(
                (
                    addr,
                    int(rng.random() < 0.28),
                    rng.getrandbits(32),
                    i,
                    rng.randrange(16),
                )
            )
        p = dest / f"mixed-{seed}.trace"
        write_trace(p, rows)
        found[p.stem] = p
    patterns = {
        "saturation": [(i * 64, 0, 0, i, 15) for i in range(160)],
        "merge": [((i % 16) * 4, 0, 0, i, 15) for i in range(96)],
        "hot": [(0, 0, 0, i, 15) for i in range(128)],
        "byte-order": [
            (0, 1, 0x11223344, 0, 15),
            (0, 1, 0xAABBCCDD, 1, 5),
            (0, 0, 0, 2, 15),
            (128, 0, 0, 3, 15),
            (256, 0, 0, 4, 15),
            (0, 0, 0, 5, 15),
        ],
        "alignment": [(1, 0, 0, 0, 15), (2, 1, 123, 1, 15), (0, 0, 0, 2, 15)],
    }
    for name, rows in patterns.items():
        p = dest / f"{name}.trace"
        write_trace(p, rows)
        found[name] = p
    return found


def cache_trace(sim, image, name, trace, waves=False):
    txn = OUT / (name + ".transactions.jsonl")
    summary = OUT / (name + ".summary.json")
    args = dict(TRACE=Path(trace).resolve(), TXN=txn, SUMMARY=summary)
    if waves:
        args["WAVES"] = BUILD / (name + ".vcd")
    sim.run(image, name, **args)
    result = json.loads(summary.read_text(encoding="utf-8"))
    result.update(check_transactions(trace, txn))
    result["name"] = name
    summary.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8", newline="\n")
    return result


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--quick", action="store_true")
    p.add_argument("--iverilog")
    p.add_argument("--vvp")
    p.add_argument("--ivl-dir")
    a = p.parse_args()
    sim = Simulator(a.iverilog, a.vvp, a.ivl_dir)
    rows = []
    image = sim.compile(
        "tb_review", ["rtl/cache_top.sv", "tests/tb_regression.sv"], "regressions"
    )
    for i in range(10):
        log = sim.run(image, f"regression-{i}", CASE=i)
        assert f"PASS case={i}" in log
        rows.append(dict(name=f"regression-{i}", passed=True))
        print(f"PASS regression {i}", flush=True)
    reset_image = sim.compile(
        "tb_reset",
        ["rtl/cache_top.sv", "tests/memory_model.sv", "tests/tb_reset.sv"],
        "cache-reset",
    )
    assert "PASS reset" in sim.run(reset_image, "cache-reset")
    rows.append(dict(name="shared-reset", passed=True))
    print("PASS shared reset", flush=True)
    image = sim.compile(
        "tb_cache_trace",
        ["rtl/cache_top.sv", "tests/tb_cache_trace.sv"],
        "cache-default",
    )
    for trace in sorted((ROOT / "trace/directed").glob("*.trace")):
        r = cache_trace(sim, image, "v2-" + trace.stem, trace)
        rows.append(r)
        print(f'PASS {r["name"]}', flush=True)
    traces = generated_traces()
    for name, trace in traces.items():
        if a.quick and name.startswith("mixed-"):
            continue
        r = cache_trace(sim, image, name, trace, waves=name == "byte-order")
        rows.append(r)
        print(f"PASS {name}", flush=True)
    if not a.quick:
        for name, params in [
            ("single", dict(SETS=2, WAYS=1, LINE_WORDS=1, MSHRS=1, QUEUE=3, BANKS=1)),
            ("large", dict(SETS=128, WAYS=4, LINE_WORDS=16, MSHRS=4)),
            ("full-line", dict(EARLY=0, MSHRS=2, INTERLEAVE=0)),
            ("one-set", dict(SETS=1, WAYS=2, LINE_WORDS=4, MSHRS=4, QUEUE=7)),
        ]:
            img = sim.compile(
                "tb_cache_trace",
                ["rtl/cache_top.sv", "tests/tb_cache_trace.sv"],
                "cache-" + name,
                params,
            )
            r = cache_trace(sim, img, "geometry-" + name, traces["mixed-2506"])
            rows.append(r)
            print(f"PASS geometry {name}", flush=True)
    manifest = dict(
        schema=1,
        base_commit="640c397dc81ccb725ddf8713e56c21737a780f5b",
        simulator=sim.version,
        python=sys.version.split()[0],
        all_passed=all(r["passed"] for r in rows),
        tests=rows,
    )
    (OUT / "test-summary.json").write_text(
        json.dumps(manifest, indent=2) + "\n", encoding="utf-8", newline="\n"
    )
    print(f"PASS {len(rows)} cache test runs. Results: {OUT}")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (RuntimeError, AssertionError, ValueError, subprocess.TimeoutExpired) as e:
        print(f"FAIL: {e}", file=sys.stderr)
        sys.exit(1)
