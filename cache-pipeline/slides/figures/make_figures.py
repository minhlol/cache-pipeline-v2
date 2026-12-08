"""Build every figure and every number table the slide deck uses.

Reads only artifacts under results/, so a figure cannot show a number that no run
produced. Run from the package root:

    python -X utf8 slides/figures/make_figures.py
"""

from __future__ import annotations

import csv
import json
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
RES = ROOT / "results"
OUT = ROOT / "slides" / "figures"

TRACES = ["hot-word", "sequential", "random", "line-burst", "same-bank", "store-load", "mshr-sat", "reuse"]
SHORT = {
    "hot-word": "hot-word",
    "sequential": "seq",
    "random": "random",
    "line-burst": "burst",
    "same-bank": "bank",
    "store-load": "st-ld",
    "mshr-sat": "sat",
    "reuse": "reuse",
}


def load_model() -> dict:
    return json.loads((RES / "model" / "model.json").read_text(encoding="utf-8"))


def model_trace_value(model: dict, trace: str, cfg: str, key: str) -> float | None:
    entry = model["traces"].get(trace, {})
    configs = entry.get("configs", {})
    if cfg in configs and key in configs[cfg]:
        return float(configs[cfg][key])
    if key in entry:
        return float(entry[key])
    return None


def fig_config_ladder(model: dict) -> None:
    cfgs = ["C0", "C1", "C2", "C3", "C4", "C5", "C6", "C7"]
    show = ["hot-word", "sequential", "line-burst", "mshr-sat"]
    fig, ax = plt.subplots(figsize=(6.4, 3.2))
    for trace in show:
        ys = [model_trace_value(model, trace, c, "cycles_per_request") for c in cfgs]
        if all(y is None for y in ys):
            continue
        ax.plot(cfgs, ys, marker="o", label=SHORT[trace])
    ax.set_xlabel("cáº¥u hÃ¬nh")
    ax.set_ylabel("chu ká»³ / yÃªu cáº§u")
    ax.set_yscale("log")
    ax.grid(True, which="both", alpha=0.3)
    ax.legend(ncol=4, fontsize=7, frameon=False)
    fig.tight_layout()
    fig.savefig(OUT / "ladder.pdf", metadata={"CreationDate": None, "ModDate": None, "Producer": None, "Creator": None})
    plt.close(fig)


def fig_mshr_sweep(model: dict) -> None:
    rows = model["sweeps"].get("mshr", [])
    if not rows:
        return
    xs = [r["mshr"] for r in rows]
    cyc = [r["cycles"] for r in rows]
    mlp = [r["mlp"] for r in rows]
    fig, ax = plt.subplots(figsize=(6.4, 3.0))
    ax.plot(xs, cyc, marker="o", label="tá»•ng chu ká»³")
    ax.set_xlabel("sá»‘ MSHR")
    ax.set_ylabel("tá»•ng chu ká»³")
    ax.set_xscale("log", base=2)
    ax2 = ax.twinx()
    ax2.plot(xs, mlp, marker="s", linestyle="--", label="MLP")
    ax2.set_ylabel("MLP")
    ax.grid(True, alpha=0.3)
    ax.set_title("QuÃ©t MSHR trÃªn trace mshr-sat", fontsize=9)
    fig.tight_layout()
    fig.savefig(OUT / "mshr.pdf", metadata={"CreationDate": None, "ModDate": None, "Producer": None, "Creator": None})
    plt.close(fig)


def fig_bank_sweep(model: dict) -> None:
    rows = model["sweeps"].get("banks", [])
    if not rows:
        return
    fig, ax = plt.subplots(figsize=(6.4, 3.0))
    for trace in sorted({r["trace"] for r in rows}):
        sel = [r for r in rows if r["trace"] == trace]
        ax.plot([r["banks"] for r in sel], [r["conflicts"] for r in sel],
                marker="o", label=f"{SHORT.get(trace, trace)}: tranh cháº¥p")
        ax.plot([r["banks"] for r in sel], [r["cycles"] for r in sel],
                marker="s", linestyle="--", label=f"{SHORT.get(trace, trace)}: chu ká»³")
    ax.set_xlabel("sá»‘ bank")
    ax.set_xscale("log", base=2)
    ax.grid(True, alpha=0.3)
    ax.legend(fontsize=6, ncol=2, frameon=False)
    ax.set_title("QuÃ©t sá»‘ bank", fontsize=9)
    fig.tight_layout()
    fig.savefig(OUT / "bank.pdf", metadata={"CreationDate": None, "ModDate": None, "Producer": None, "Creator": None})
    plt.close(fig)


def read_rtl_csvs() -> list[dict]:
    rows = []
    for path in sorted((RES / "rtl").glob("*.csv")):
        with path.open(encoding="utf-8", newline="") as fh:
            for row in csv.DictReader(fh):
                try:
                    row["cycles"] = int(row["cycles"])
                    row["requests"] = int(row["requests"])
                except (KeyError, ValueError):
                    continue
                rows.append(row)
    order = {name: i for i, name in enumerate(TRACES)}
    rows.sort(key=lambda r: (order.get(r["trace"], len(TRACES)), r["trace"]))
    return rows


def fig_rtl(rows: list[dict]) -> None:
    if not rows:
        return
    names = [r["trace"] for r in rows]
    cpr = [r["cycles"] / r["requests"] if r["requests"] else 0.0 for r in rows]
    fig, ax = plt.subplots(figsize=(6.4, 3.0))
    ax.bar(range(len(names)), cpr, color="#3a6ea5")
    ax.set_xticks(range(len(names)))
    ax.set_xticklabels([SHORT.get(n, n) for n in names], rotation=30, ha="right", fontsize=8)
    ax.set_ylabel("chu ká»³ / yÃªu cáº§u")
    ax.set_title("RTL, hÃ¬nh há»c lá»›n 128x4x16", fontsize=9)
    ax.grid(True, axis="y", alpha=0.3)
    fig.tight_layout()
    fig.savefig(OUT / "rtl.pdf", metadata={"CreationDate": None, "ModDate": None, "Producer": None, "Creator": None})
    plt.close(fig)


def table_config(model: dict) -> str:
    lines = [r"\begin{tabular}{lrr}", r"\toprule",
             r"trace & C1 & C5 \\", r"\midrule"]
    for trace in TRACES:
        c1 = model_trace_value(model, trace, "C1", "cycles_per_request")
        c5 = model_trace_value(model, trace, "C5", "cycles_per_request")
        if c1 is None or c5 is None:
            continue
        lines.append(f"{SHORT[trace]} & {c1:.2f} & {c5:.2f} \\\\")
    lines += [r"\bottomrule", r"\end{tabular}"]
    return "\n".join(lines)


def table_mshr(model: dict) -> str:
    rows = model["sweeps"].get("mshr", [])
    lines = [r"\begin{tabular}{rrrr}", r"\toprule",
             r"MSHR & chu ká»³ & chu ká»³/yÃªu cáº§u & MLP \\", r"\midrule"]
    for r in rows:
        lines.append(f"{r['mshr']} & {r['cycles']} & {r['cycles_per_request']:.2f} & {r['mlp']:.2f} \\\\")
    lines += [r"\bottomrule", r"\end{tabular}"]
    return "\n".join(lines)


def table_rtl(rows: list[dict]) -> str:
    if not rows:
        return r"\emph{(chÆ°a cÃ³ káº¿t quáº£ RTL)}"
    lines = [r"\begin{tabular}{lrrrrrr}", r"\toprule",
             r"trace & yÃªu cáº§u & pháº£n há»“i & Ä‘á»c & ghi & láº·p & máº¥t \\", r"\midrule"]
    for r in rows:
        lines.append(
            f"{SHORT.get(r['trace'], r['trace'])} & {r['requests']} & {r['responses']} & "
            f"{r['mem_reads']} & {r['mem_writes']} & {r['duplicate']} & {r['lost']} \\\\")
    lines += [r"\bottomrule", r"\end{tabular}"]
    return "\n".join(lines)


def read_demo_log() -> list[str]:
    path = RES / "demo.log"
    if not path.exists():
        return []
    keep = []
    text = path.read_text(encoding="utf-8-sig", errors="replace")
    for line in text.splitlines():
        line = line.strip()
        if not line:
            continue
        if line.startswith(("ACCEPT", "FILL", "RESP", "TRACE", "DEMO", "PASS", "FAIL")):
            keep.append(line)
        if len(keep) >= 10:
            break
    return keep


def latex_escape(text: str) -> str:
    for a, b in (("\\", r"\textbackslash{}"), ("&", r"\&"), ("%", r"\%"), ("#", r"\#"),
                 ("_", r"\_"), ("{", r"\{"), ("}", r"\}"), ("$", r"\$"), ("^", r"\^{}")):
        text = text.replace(a, b)
    return text


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    model = load_model()
    fig_config_ladder(model)
    fig_mshr_sweep(model)
    fig_bank_sweep(model)
    rtl = read_rtl_csvs()
    fig_rtl(rtl)

    suite = {}
    suite_path = RES / "suite.json"
    if suite_path.exists():
        suite = json.loads(suite_path.read_text(encoding="utf-8"))

    demo = read_demo_log()
    demo_tex = r"\\".join(latex_escape(ln) for ln in demo) if demo else r"\emph{(chÆ°a cÃ³ log)}"

    tables = [
        "% Generated by slides/figures/make_figures.py. Do not edit by hand.",
        r"\newcommand{\tabConfig}{" + "\n" + table_config(model) + "}",
        r"\newcommand{\tabMshr}{" + "\n" + table_mshr(model) + "}",
        r"\newcommand{\tabRtl}{" + "\n" + table_rtl(rtl) + "}",
        r"\newcommand{\demoLog}{" + demo_tex + "}",
        f"\\newcommand{{\\numTraces}}{{{len(TRACES)}}}",
        f"\\newcommand{{\\numRtlTraces}}{{{len(rtl)}}}",
        f"\\newcommand{{\\numChecks}}{{{suite.get('cases', 0)}}}",
        f"\\newcommand{{\\numSuites}}{{{len(suite.get('suites', []))}}}",
    ]
    (OUT / "tables.tex").write_text("\n\n".join(tables) + "\n", encoding="utf-8")

    made = sorted(p.name for p in OUT.glob("*.pdf"))
    print(f"figures: {', '.join(made) if made else 'none'}")
    print(f"tables: tables.tex with {len(rtl)} RTL rows")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
