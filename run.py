#!/usr/bin/env python3
"""Entry point for the cache + five-stage CPU teaching demonstrator (stdlib only)."""

from pathlib import Path
import argparse
from datetime import datetime, timezone
import json
import subprocess
import sys
import unittest
import webbrowser

ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT / "scripts"))
from provenance import normalize_outputs, source_fingerprint
from verify import Simulator, OUT


def run_script(name):
    subprocess.run([sys.executable, str(ROOT / "scripts" / name)], cwd=ROOT, check=True)


def read_result(name):
    return json.loads((OUT / name).read_text(encoding="utf-8"))


def verify_all():
    # Remove the previous verdict first: a failed rerun must not leave a PASS verdict.
    OUT.mkdir(parents=True, exist_ok=True)
    verdict = OUT / "validation.json"
    verdict.unlink(missing_ok=True)
    fingerprint = source_fingerprint()
    suite = unittest.defaultTestLoader.discover(
        str(ROOT / "tests"), pattern="test_*.py"
    )
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    if not result.wasSuccessful():
        raise RuntimeError("Python oracle checks failed.")
    run_script("verify.py")
    run_script("verify_cpu.py")
    cache = read_result("test-summary.json")
    cpu = read_result("cpu-test-summary.json")
    if not cache["all_passed"] or not cpu["all_passed"]:
        raise RuntimeError("A test suite did not pass.")
    if fingerprint != source_fingerprint():
        raise RuntimeError("Sources changed during verification; rerun tests.")
    data = dict(
        schema=1,
        verified_at=datetime.now(timezone.utc).isoformat(),
        source=fingerprint,
        base_commit="640c397dc81ccb725ddf8713e56c21737a780f5b",
        simulator=cache["simulator"],
        python=sys.version.split()[0],
        counts=dict(
            cache=len(cache["tests"]), cpu=len(cpu["tests"]), oracle=result.testsRun
        ),
        all_passed=True,
    )
    verdict.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
    print(
        f"PASS: {sum(data['counts'].values())} tests. See results/verified/validation.json",
        flush=True,
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "command", choices=["doctor", "test", "bench", "demo", "all", "program"]
    )
    parser.add_argument(
        "assembly", nargs="?", help="Assembly file for the program command"
    )
    parser.add_argument("--forwarding", type=int, choices=[0, 1], default=1)
    parser.add_argument(
        "--open", action="store_true", help="Open the offline dashboard"
    )
    args = parser.parse_args()
    if args.command == "doctor":
        sim = Simulator()
        print("Python:", sys.version.split()[0])
        print("Simulator:", sim.version)
        print("iverilog:", sim.iverilog)
        print("vvp:", sim.vvp)
        print("Ready. Run: python run.py all")
    if args.command in ("test", "all"):
        verify_all()
    if args.command in ("bench", "all"):
        run_script("benchmark.py")
    if args.command in ("demo", "all"):
        run_script("build_report.py")
        run_script("build_demo.py")
        if args.open:
            webbrowser.open((ROOT / "demo" / "index.html").as_uri())
    if args.command in ("test", "bench", "demo", "all"):
        normalize_outputs()
    if args.command == "program":
        if not args.assembly:
            parser.error("program requires a .s assembly file")
        from verify_cpu import run_program

        sim = Simulator()
        image = sim.compile(
            "tb_cpu",
            [
                "rtl/rv32_pipeline.sv",
                "rtl/cache_top.sv",
                "tests/memory_model.sv",
                "tests/tb_cpu.sv",
            ],
            "user-program",
            {"FORWARDING": args.forwarding},
        )
        result = run_program(
            sim,
            image,
            "user-program",
            Path(args.assembly).read_text(encoding="utf-8"),
            timeline=True,
        )
        print(
            f"PASS: {result['retired']} instructions, {result['measurement_cycles']} measurement cycles, "
            f"halt cause {result['halt_cause']}. Results: results/verified/user-program.cpu.json"
        )
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (
        RuntimeError,
        AssertionError,
        ValueError,
        OSError,
        subprocess.SubprocessError,
    ) as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        print("See docs/CAI_DAT_VA_CHAY.md and build/verified/*.log.", file=sys.stderr)
        sys.exit(1)
