"""Draw the two figures of the current report into figures/current/.

    python figures/make_current_figures.py

- fig-arch.pdf: the two measurement paths, CPU and cache trace.
- fig-results.pdf: cycles to the last response against MSHR count and bank count,
  read from results/verified/benchmarks.json.

The four older figures in figures/ describe the archived v1 architecture and are left
untouched. One palette, one stroke weight, one type size, same as the rest of the
repository.
"""
import json
import os

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import FancyArrowPatch, FancyBboxPatch

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
OUT = os.path.join(HERE, "current")

INK = "#141414"
MUTED = "#6b665c"
PAPER = "#ffffff"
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
    "savefig.pad_inches": 0.03,
})


def canvas(w, h):
    fig = plt.figure(figsize=(w, h), facecolor=PAPER)
    ax = fig.add_axes([0, 0, 1, 1])
    ax.set_xlim(0, w)
    ax.set_ylim(0, h)
    ax.axis("off")
    return fig, ax


def box(ax, x, y, w, h, text, dashed=False, fs=8.2):
    ax.add_patch(FancyBboxPatch(
        (x, y), w, h, boxstyle="round,pad=0.02,rounding_size=0.06",
        linewidth=0.9, facecolor=PAPER, edgecolor=INK,
        linestyle=(0, (3, 2)) if dashed else "-"))
    ax.text(x + w / 2, y + h / 2, text, ha="center", va="center",
            fontsize=fs, color=INK)


def arrow(ax, p, q, dashed=False, color=INK):
    ax.add_patch(FancyArrowPatch(
        p, q, arrowstyle="-|>", mutation_scale=10, linewidth=0.9, color=color,
        linestyle=(0, (3, 2)) if dashed else "-", shrinkA=1, shrinkB=1))


def label(ax, x, y, text, fs=7.4, color=MUTED, ha="left"):
    ax.text(x, y, text, fontsize=fs, color=color, ha=ha, va="center")


def arch():
    fig, ax = canvas(6.6, 2.9)
    label(ax, 0.05, 2.72, "A · Đường CPU: kiểm tra kiến trúc từng lệnh", fs=8.6, color=INK)
    box(ax, 0.05, 1.86, 0.95, 0.55, "ROM lệnh")
    box(ax, 1.30, 1.86, 2.05, 0.55, "IF · ID · EX · MEM · WB")
    box(ax, 3.65, 1.86, 0.95, 0.55, "Cache")
    box(ax, 4.90, 1.86, 1.55, 0.55, "Bộ nhớ mô phỏng")
    arrow(ax, (1.00, 2.135), (1.30, 2.135))
    arrow(ax, (3.35, 2.135), (3.65, 2.135))
    arrow(ax, (4.60, 2.135), (4.90, 2.135))
    label(ax, 4.90, 1.70, "một giao dịch bộ nhớ tại MEM", fs=7.2)

    box(ax, 1.30, 0.98, 1.55, 0.42, "Oracle Python", dashed=True, fs=7.8)
    arrow(ax, (1.42, 1.40), (1.42, 1.80), dashed=True, color=MUTED)
    label(ax, 1.52, 1.60, "so từng commit", fs=7.0)

    label(ax, 0.05, 0.78, "B · Đường cache: đo nhiều miss đồng thời", fs=8.6, color=INK)
    box(ax, 0.05, 0.10, 1.55, 0.40, "Nguồn trace")
    box(ax, 1.95, 0.10, 0.95, 0.40, "Cache")
    box(ax, 3.25, 0.10, 1.45, 0.40, "Bộ nhớ mô phỏng")
    arrow(ax, (1.60, 0.30), (1.95, 0.30))
    arrow(ax, (2.90, 0.30), (3.25, 0.30))
    label(ax, 4.85, 0.30, "oracle byte-memory tuần tự", fs=7.2)
    label(ax, 1.62, 0.60, "phát liên tiếp khi ready", fs=7.0)
    fig.savefig(os.path.join(OUT, "fig-arch.pdf"))
    plt.close(fig)


def results():
    with open(os.path.join(ROOT, "results", "verified", "benchmarks.json"), encoding="utf-8") as fh:
        rows = json.load(fh)["tests"]
    by = {}
    for r in rows:
        by[(r["axis"], r["value"])] = r

    fig, axes = plt.subplots(1, 2, figsize=(6.4, 2.35), facecolor=PAPER)
    mshr = [1, 2, 4, 8]
    banks = [1, 2, 4]
    for ax, xs, title in (
        (axes[0], mshr, "Số MSHR"),
        (axes[1], banks, "Số bank"),
    ):
        ys = [by[("mshr" if title == "Số MSHR" else "banks", x)]["response_cycles"] for x in xs]
        ax.plot(xs, ys, marker="o", color=INK, linewidth=1.3, markersize=4.5)
        for x, y in zip(xs, ys):
            ax.annotate(str(y), (x, y), textcoords="offset points", xytext=(0, 5),
                        ha="center", fontsize=7.2, color=INK)
        ax.set_title(title, fontsize=8.6, color=INK, loc="left", pad=10)
        span = max(ys) - min(ys)
        ax.set_ylim(min(ys) - 0.08 * span, max(ys) + 0.18 * span)
        ax.set_xticks(xs)
        ax.set_xlabel("giá trị tham số", fontsize=7.6)
        ax.set_ylabel("chu kỳ tới phản hồi cuối", fontsize=7.6)
        ax.spines["top"].set_visible(False)
        ax.spines["right"].set_visible(False)
        ax.grid(axis="y", color=HAIR, linewidth=0.5)
        ax.set_axisbelow(True)
    fig.tight_layout()
    fig.savefig(os.path.join(OUT, "fig-results.pdf"))
    plt.close(fig)


def main():
    os.makedirs(OUT, exist_ok=True)
    arch()
    results()
    for name in ("fig-arch.pdf", "fig-results.pdf"):
        path = os.path.join(OUT, name)
        print(f"wrote {path} ({os.path.getsize(path)} bytes)")


if __name__ == "__main__":
    main()
