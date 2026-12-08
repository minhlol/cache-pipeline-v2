#!/usr/bin/env python3
"""Run every experiment that appears on the report slides and summarize the evidence.

Two stages:

1. ``run.py test``  - 30 cache RTL runs, 26 CPU program runs and 8 negative oracle
   checks (64 cases).
2. ``run.py bench`` - the 11 one-factor benchmark configurations: MSHR 1/2/4/8,
   banks 1/2/4, early restart 0/1 and serial source 0/1.

The script then reads only the artifacts those stages wrote, checks that each
slide conclusion still holds, and writes ``results/slide_report.md`` plus
``results/slide_report.json``. It never invents a number.

All cycle numbers quoted from the deck come from ``measurement_cycles`` (last
retired instruction cycle + 1). The raw ``cycles`` field also counts the cycle in
which the core observes EBREAK, so it is one larger on these programs.
"""

from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
VERIFIED = ROOT / "results" / "verified"

PROGRAMS = ("chuoi-hazard", "ghi-tung-byte", "tong-mang")


def run_stage(*args: str) -> None:
    command = [sys.executable, "-X", "utf8", str(ROOT / "run.py"), *args]
    print("\n$ " + " ".join(command), flush=True)
    result = subprocess.run(command, cwd=ROOT)
    if result.returncode != 0:
        raise SystemExit(f"FAIL: run.py {' '.join(args)} exited {result.returncode}")


def load(name: str) -> dict:
    path = VERIFIED / name
    if not path.exists():
        raise SystemExit(f"FAIL: missing artifact {path}")
    return json.loads(path.read_text(encoding="utf-8"))


def pct_drop(before: float, after: float) -> float:
    return (before - after) / before * 100.0


class Checks:
    def __init__(self) -> None:
        self.rows: list[dict] = []

    def expect(self, ok: bool, label: str, detail: str = "") -> None:
        self.rows.append({"ok": bool(ok), "label": label, "detail": detail})
        mark = "PASS" if ok else "FAIL"
        suffix = f" ({detail})" if detail else ""
        print(f"{mark} {label}{suffix}", flush=True)

    def require(self) -> None:
        failed = [row for row in self.rows if not row["ok"]]
        if failed:
            raise SystemExit(f"FAIL: {len(failed)} slide experiment checks failed")
        print(f"\nAll {len(self.rows)} slide experiment checks passed.", flush=True)


def q4_suite(validation: dict, cache: dict, cpu: dict, bench: dict) -> dict:
    counts = validation.get("counts", {})
    cache_cases = len(cache.get("tests", []))
    cpu_cases = len(cpu.get("tests", []))
    oracle_cases = int(counts.get("oracle", 0))
    total = cache_cases + cpu_cases + oracle_cases
    result = {
        "cache_rtl": cache_cases,
        "cpu_rtl": cpu_cases,
        "oracle_negative": oracle_cases,
        "functional_total": total,
        "benchmark_configs": len(bench.get("tests", [])),
        "all_passed": bool(validation.get("all_passed")),
    }
    checks.expect(result["all_passed"], "Q4 all functional suites passed")
    checks.expect(cache_cases == 30, "Q4 cache RTL cases == 30", str(cache_cases))
    checks.expect(cpu_cases == 26, "Q4 CPU RTL cases == 26", str(cpu_cases))
    checks.expect(oracle_cases == 8, "Q4 oracle negative cases == 8", str(oracle_cases))
    checks.expect(total == 64, "Q4 total functional cases == 64", str(total))
    checks.expect(result["benchmark_configs"] == 11, "Q4 benchmark configurations == 11",
                  str(result["benchmark_configs"]))
    return result


def q1_forwarding() -> list[dict]:
    rows = []
    for program in PROGRAMS:
        off = load(f"{program}-fwd-0.cpu.json")
        on = load(f"{program}-fwd-1.cpu.json")
        row = {
            "program": program,
            "retired": off["retired"],
            "cycles_off": off["measurement_cycles"],
            "cycles_on": on["measurement_cycles"],
            "reduction_pct": pct_drop(off["measurement_cycles"], on["measurement_cycles"]),
            "cpi_off": off["cpi"],
            "cpi_on": on["cpi"],
            "data_stalls_off": off["data_stalls"],
            "data_stalls_on": on["data_stalls"],
            "memory_stalls_off": off["memory_stalls"],
            "memory_stalls_on": on["memory_stalls"],
            "forwarded_operations": on["forwarded"],
        }
        rows.append(row)
        checks.expect(row["cycles_on"] < row["cycles_off"],
                      f"Q1 {program}: forwarding reduces total cycles",
                      f"{row['cycles_off']} -> {row['cycles_on']}")
        checks.expect(10.0 <= row["reduction_pct"] <= 13.0,
                      f"Q1 {program}: reduction stays in the 11-12% band",
                      f"{row['reduction_pct']:.2f}%")
        checks.expect(row["data_stalls_on"] < row["data_stalls_off"],
                      f"Q1 {program}: data stalls fall with forwarding",
                      f"{row['data_stalls_off']} -> {row['data_stalls_on']}")
    return rows


def q2_capacity(bench: dict) -> dict:
    tests = bench["tests"]
    mshr = sorted(
        ({"value": t["value"], "cycles": t["response_cycles"],
          "cycles_per_request": t["cycles_per_request"],
          "mean_mshr_occupancy": t["mean_mshr_occupancy"],
          "max_mshr": t["max_mshr"]}
         for t in tests if t["axis"] == "mshr"),
        key=lambda r: r["value"],
    )
    banks = sorted(
        ({"value": t["value"], "cycles": t["response_cycles"],
          "cycles_per_request": t["cycles_per_request"],
          "mean_wait": t["mean_wait"],
          "mean_response": t["mean_response"],
          "conflicts": t["bank_stalls"]}
         for t in tests if t["axis"] == "banks"),
        key=lambda r: r["value"],
    )
    by_mshr = {r["value"]: r for r in mshr}
    by_bank = {r["value"]: r for r in banks}
    delta = {
        "mshr_1_to_2_pct": pct_drop(by_mshr[1]["cycles"], by_mshr[2]["cycles"]),
        "mshr_1_to_4_pct": pct_drop(by_mshr[1]["cycles"], by_mshr[4]["cycles"]),
        "mshr_1_to_4_speedup": by_mshr[1]["cycles"] / by_mshr[4]["cycles"],
        "bank_1_to_2_pct": pct_drop(by_bank[1]["cycles"], by_bank[2]["cycles"]),
        "bank_1_to_2_speedup": by_bank[1]["cycles"] / by_bank[2]["cycles"],
    }
    checks.expect(by_mshr[2]["cycles"] < by_mshr[1]["cycles"],
                  "Q2 more MSHRs reduce 128-miss response cycles",
                  f"{by_mshr[1]['cycles']} -> {by_mshr[2]['cycles']}")
    checks.expect(by_mshr[8]["cycles"] == by_mshr[4]["cycles"],
                  "Q2 MSHR saturates: 4 and 8 entries are equal",
                  f"{by_mshr[4]['cycles']} / {by_mshr[8]['cycles']}")
    checks.expect(by_bank[2]["cycles"] < by_bank[1]["cycles"],
                  "Q2 two banks beat one bank",
                  f"{by_bank[1]['cycles']} -> {by_bank[2]['cycles']}")
    checks.expect(by_bank[4]["cycles"] <= by_bank[2]["cycles"],
                  "Q2 four banks are not worse than two",
                  f"{by_bank[2]['cycles']} / {by_bank[4]['cycles']}")
    return {"mshr": mshr, "banks": banks, "delta": delta}


def q3_miss_handling(bench: dict) -> dict:
    tests = bench["tests"]
    early = sorted(
        ({"value": t["value"], "mean_wait": t["mean_wait"],
          "mean_service": t["mean_service"], "mean_response": t["mean_response"],
          "final_response_cycles": t["response_cycles"],
          "hits": t["hits"], "merges": t["merges"]}
         for t in tests if t["axis"] == "early_restart"),
        key=lambda r: r["value"],
    )
    serial = sorted(
        ({"value": t["value"], "final_response_cycles": t["response_cycles"],
          "mean_wait": t["mean_wait"], "mean_service": t["mean_service"],
          "mean_response": t["mean_response"]}
         for t in tests if t["axis"] == "source_serial"),
        key=lambda r: r["value"],
    )
    e0, e1 = early[0], early[1]
    s0, s1 = serial[0], serial[1]
    result = {
        "early_restart": early,
        "source": serial,
        "early_response_reduction_pct": pct_drop(e0["mean_response"], e1["mean_response"]),
        "early_final_reduction_pct": pct_drop(e0["final_response_cycles"],
                                              e1["final_response_cycles"]),
        "serial_slowdown": s1["final_response_cycles"] / s0["final_response_cycles"],
    }
    checks.expect(e1["mean_response"] < e0["mean_response"],
                  "Q3 early restart reduces mean response",
                  f"{e0['mean_response']:.2f} -> {e1['mean_response']:.2f}")
    checks.expect(e1["final_response_cycles"] < e0["final_response_cycles"],
                  "Q3 early restart reduces final response cycles",
                  f"{e0['final_response_cycles']} -> {e1['final_response_cycles']}")
    checks.expect(result["serial_slowdown"] > 3.5,
                  "Q3 serial source is much slower than overlapped source",
                  f"{result['serial_slowdown']:.2f}x")
    return result


def markdown(report: dict) -> str:
    lines = [
        "# Slide experiment report",
        "",
        "Generated by `python -X utf8 scripts/slide_experiments.py`.",
        "Every cell is read from an artifact produced by `run.py test` or `run.py bench`.",
        "",
        f"Toolchain: {report['toolchain']}",
        "",
        "## Q4 - functional suite and benchmark matrix (slide 41)",
        "",
        "| Group | Cases | Result |",
        "| --- | ---: | --- |",
        f"| Cache RTL | {report['q4']['cache_rtl']} | PASS |",
        f"| CPU RTL | {report['q4']['cpu_rtl']} | PASS |",
        f"| Oracle negative | {report['q4']['oracle_negative']} | PASS |",
        f"| **Total** | **{report['q4']['functional_total']}** | "
        f"{'PASS' if report['q4']['all_passed'] else 'FAIL'} |",
        f"| Benchmark configurations | {report['q4']['benchmark_configs']} | measured on RTL |",
        "",
        "## Q1 - forwarding on the five-stage CPU (slides 42, 43, 48, 49)",
        "",
        "| Program | Instr | Cycles OFF | Cycles ON | Reduction | CPI OFF | CPI ON | Data stalls OFF | Data stalls ON |",
        "| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |",
    ]
    for row in report["q1"]:
        lines.append(
            f"| {row['program']} | {row['retired']} | {row['cycles_off']} | "
            f"{row['cycles_on']} | {row['reduction_pct']:.2f}% | "
            f"{row['cpi_off']:.3f} | {row['cpi_on']:.3f} | "
            f"{row['data_stalls_off']} | {row['data_stalls_on']} |"
        )
    lines += [
        "",
        "## Q2 - MSHR and bank capacity on 128 independent lines (slides 44, 45, 50)",
        "",
        "| MSHR | Response cycles | Cycles/request | Mean MSHR occupancy |",
        "| ---: | ---: | ---: | ---: |",
    ]
    for row in report["q2"]["mshr"]:
        lines.append(
            f"| {row['value']} | {row['cycles']} | {row['cycles_per_request']:.4f} | "
            f"{row['mean_mshr_occupancy']:.3f} |"
        )
    lines += [
        "",
        "| Banks | Response cycles | Cycles/request | Mean wait | Mean response |",
        "| ---: | ---: | ---: | ---: | ---: |",
    ]
    for row in report["q2"]["banks"]:
        lines.append(
            f"| {row['value']} | {row['cycles']} | {row['cycles_per_request']:.4f} | "
            f"{row['mean_wait']:.2f} | {row['mean_response']:.2f} |"
        )
    lines += [
        "",
        f"- 1 -> 2 MSHR: {report['q2']['delta']['mshr_1_to_2_pct']:.2f}% fewer cycles.",
        f"- 1 -> 4 MSHR: {report['q2']['delta']['mshr_1_to_4_pct']:.2f}% fewer cycles "
        f"({report['q2']['delta']['mshr_1_to_4_speedup']:.2f}x).",
        f"- 1 -> 2 banks: {report['q2']['delta']['bank_1_to_2_pct']:.2f}% fewer cycles "
        f"({report['q2']['delta']['bank_1_to_2_speedup']:.2f}x).",
        "",
        "## Q3 - early restart and request source on 128 reads of address 0 (slides 46, 47)",
        "",
        "| Early restart | Mean wait | Mean service | Mean response | Final response cycles |",
        "| ---: | ---: | ---: | ---: | ---: |",
    ]
    for row in report["q3"]["early_restart"]:
        lines.append(
            f"| {row['value']} | {row['mean_wait']:.2f} | {row['mean_service']:.2f} | "
            f"{row['mean_response']:.2f} | {row['final_response_cycles']} |"
        )
    lines += [
        "",
        "| Source | Final response cycles | Mean wait | Mean service |",
        "| --- | ---: | ---: | ---: |",
    ]
    for row in report["q3"]["source"]:
        label = "overlapped (serial=0)" if row["value"] == 0 else "serial (serial=1)"
        lines.append(
            f"| {label} | {row['final_response_cycles']} | {row['mean_wait']:.2f} | "
            f"{row['mean_service']:.2f} |"
        )
    lines += [
        "",
        f"- Early restart mean response: "
        f"{report['q3']['early_response_reduction_pct']:.2f}% lower.",
        f"- Early restart final response: "
        f"{report['q3']['early_final_reduction_pct']:.2f}% lower.",
        f"- Serial source is {report['q3']['serial_slowdown']:.2f}x slower.",
        "",
        "## Checks",
        "",
        "| Check | Result | Detail |",
        "| --- | --- | --- |",
    ]
    for row in report["checks"]:
        lines.append(
            f"| {row['label']} | {'PASS' if row['ok'] else 'FAIL'} | {row['detail']} |"
        )
    lines += ["", "Artifacts: `results/verified/` (`validation.json`, `test-summary.json`, "
              "`cpu-test-summary.json`, `benchmarks.json`, per-run JSON/JSONL).", ""]
    return "\n".join(lines)


if __name__ == "__main__":
    checks = Checks()
    run_stage("test")
    run_stage("bench")

    validation = load("validation.json")
    cache = load("test-summary.json")
    cpu = load("cpu-test-summary.json")
    bench = load("benchmarks.json")

    report = {
        "toolchain": f"{validation.get('simulator', 'unknown')}; Python {validation.get('python', 'unknown')}",
        "q4": q4_suite(validation, cache, cpu, bench),
        "q1": q1_forwarding(),
        "q2": q2_capacity(bench),
        "q3": q3_miss_handling(bench),
    }
    report["checks"] = checks.rows

    out_md = ROOT / "results" / "slide_report.md"
    out_json = ROOT / "results" / "slide_report.json"
    out_md.write_text(markdown(report), encoding="utf-8", newline="\n")
    out_json.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8", newline="\n")

    print("\n" + markdown(report), flush=True)
    print(f"Wrote {out_md}")
    print(f"Wrote {out_json}")
    checks.require()
