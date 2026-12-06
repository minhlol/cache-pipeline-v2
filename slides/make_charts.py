"""Draw the three result charts for the deck, in the report's palette.

    python slides/make_charts.py

Reads only the files the deck spec allows:

- results/cpi.json          -> cycles per request for C0..C5 on the random trace
- results/sweep_mshr.json   -> cycles per request and MLP against MSHR capacity
- results/sweep_banks.json  -> cycles per request and bank conflicts against bank count

The random trace is the only one used. No value is interpolated; every point is read
from the JSON. figures/make_figures.py and the four report figures are left untouched.
"""
import json
import os

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
OUT = os.path.join(HERE, "figures")

INK = "#141414"
MUTED = "#6b665c"
ACCENT = "#141414"
AGREE = "#6b665c"
WARN = "#6b665c"
HAIR = "#dad5cb"

plt.rcParams.update({
    "font.family": "DejaVu Sans",
    "font.size": 8.5,
    "pdf.fonttype": 42,
    "axes.edgecolor": HAIR,
    "axes.linewidth": 0.7,
    "axes.labelcolor": INK,
    "xtick.color": MUTED,
    "ytick.color": MUTED,
    "savefig.bbox": "tight",
    "savefig.pad_inches": 0.02,
})

SIZE = (6.2, 2.7)


def load(name):
    with open(os.path.join(ROOT, "results", name), encoding="utf-8") as fh:
        return json.load(fh)


def ladder():
    rows = load("cpi.json")["rows"]
    labels = [r["config"].split()[0] for r in rows]
    vals = [r["cyc_per_req"] for r in rows]
    fig, ax = plt.subplots(figsize=SIZE)
    colors = [MUTED] + [ACCENT] * (len(vals) - 1)
    bars = ax.bar(labels, vals, color=colors, width=0.62)
    for bar, v in zip(bars, vals):
        ax.annotate(f"{v:.2f}", (bar.get_x() + bar.get_width() / 2, v),
                    ha="center", va="bottom", fontsize=7.5, color=INK, xytext=(0, 2),
                    textcoords="offset points")
    ax.set_ylabel("chu kỳ / yêu cầu")
    ax.set_ylim(0, max(vals) * 1.18)
    ax.spines["top"].set_visible(False)
    ax.spines["right"].set_visible(False)
    ax.grid(axis="y", color=HAIR, linewidth=0.5)
    ax.set_axisbelow(True)
    fig.savefig(os.path.join(OUT, "chart_ladder.pdf"))
    plt.close(fig)


def mshr():
    data = load("sweep_mshr.json")
    caps = sorted(int(k) for k in data)
    cyc = [data[str(c)]["random"]["cyc_per_req"] for c in caps]
    mlp = [data[str(c)]["random"]["mlp"] for c in caps]
    fig, ax = plt.subplots(figsize=SIZE)
    ax.plot(caps, cyc, marker="o", color=ACCENT, linewidth=1.4, markersize=4,
            label="chu kỳ / yêu cầu")
    ax.set_xscale("log", base=2)
    ax.set_xticks(caps)
    ax.set_xticklabels([str(c) for c in caps])
    ax.set_xlabel("số MSHR")
    ax.set_ylabel("chu kỳ / yêu cầu")
    ax.spines["top"].set_visible(False)
    ax.grid(color=HAIR, linewidth=0.5)
    ax.set_axisbelow(True)
    ax2 = ax.twinx()
    ax2.plot(caps, mlp, marker="s", color=AGREE, linewidth=1.4, markersize=4,
             label="MLP")
    ax2.set_ylabel("MLP", color=AGREE)
    ax2.tick_params(axis="y", colors=AGREE)
    ax2.spines["top"].set_visible(False)
    for c, v in zip(caps, cyc):
        if c in (caps[0], caps[-1]):
            ax.annotate(f"{v:.2f}", (c, v), ha="center", va="bottom", fontsize=6.8,
                        color=ACCENT, xytext=(0, 2), textcoords="offset points")
    fig.savefig(os.path.join(OUT, "chart_mshr.pdf"))
    plt.close(fig)


def banks():
    data = load("sweep_banks.json")
    counts = sorted(int(k) for k in data)
    cyc = [data[str(b)]["random"]["cyc_per_req"] for b in counts]
    conf = [data[str(b)]["random"]["bconf"] for b in counts]
    fig, ax = plt.subplots(figsize=SIZE)
    ax.plot(counts, cyc, marker="o", color=ACCENT, linewidth=1.4, markersize=4)
    ax.set_xticks(counts)
    ax.set_xlabel("số bank")
    ax.set_ylabel("chu kỳ / yêu cầu")
    ax.set_ylim(min(cyc) * 0.97, max(cyc) * 1.02)
    ax.spines["top"].set_visible(False)
    ax.grid(color=HAIR, linewidth=0.5)
    ax.set_axisbelow(True)
    ax2 = ax.twinx()
    ax2.plot(counts, conf, marker="s", color=WARN, linewidth=1.4, markersize=4)
    ax2.set_ylabel("xung đột bank", color=WARN)
    ax2.tick_params(axis="y", colors=WARN)
    ax2.spines["top"].set_visible(False)
    for b, v in zip(counts, cyc):
        if b in (counts[0], counts[-1]):
            ax.annotate(f"{v:.2f}", (b, v), ha="center", va="bottom", fontsize=6.8,
                        color=ACCENT, xytext=(0, 3), textcoords="offset points")
    fig.savefig(os.path.join(OUT, "chart_bank.pdf"))
    plt.close(fig)


def main():
    os.makedirs(OUT, exist_ok=True)
    ladder()
    mshr()
    banks()
    for name in ("chart_ladder.pdf", "chart_mshr.pdf", "chart_bank.pdf"):
        path = os.path.join(OUT, name)
        print(f"wrote {path} ({os.path.getsize(path)} bytes)")


if __name__ == "__main__":
    main()
