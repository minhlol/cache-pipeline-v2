"""Draw the four report figures, one visual style.

    python figures/make_figures.py

Writes figures/fig1_pipeline.pdf, fig2_load_use.pdf, fig3_address.pdf and
fig4_mshr.pdf, plus a PNG next to each for a quick look.

Why a script and not four hand-made files: the four figures share one palette, one
stroke weight and one type size, and the only way to keep that true after an edit is
to keep the parameters in one place.
"""
import os

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import FancyArrowPatch, FancyBboxPatch, Rectangle

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = HERE

INK = "#1f2933"
MUTED = "#5f6b76"
BOX = "#eef2f5"
ACCENT = "#2f6f8f"
AGREE = "#2f7d5c"
WARN = "#b45309"
HAIR = "#c4ccd3"

FS = 9
FS_SMALL = 7.5

plt.rcParams.update({
    "font.family": "DejaVu Sans",
    "font.size": FS,
    "pdf.fonttype": 42,
    "axes.linewidth": 0,
})


def canvas(width_in, height_in):
    fig = plt.figure(figsize=(width_in, height_in))
    ax = fig.add_axes([0, 0, 1, 1])
    ax.set_xlim(0, width_in)
    ax.set_ylim(0, height_in)
    ax.axis("off")
    return fig, ax


def box(ax, x, y, w, h, text, fc=BOX, ec=INK, fs=FS, color=INK, lw=0.8):
    ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle="round,pad=0.02,rounding_size=0.04",
                                linewidth=lw, facecolor=fc, edgecolor=ec))
    ax.text(x + w / 2, y + h / 2, text, ha="center", va="center", fontsize=fs, color=color)


def arrow(ax, p, q, color=INK, lw=0.9, style="-|>", ls="-", rad=0.0):
    ax.add_patch(FancyArrowPatch(p, q, arrowstyle=style, mutation_scale=9, linewidth=lw,
                                 color=color, linestyle=ls,
                                 connectionstyle="arc3,rad=%s" % rad,
                                 shrinkA=1, shrinkB=1))


def save(fig, name):
    pdf = os.path.join(OUT, name + ".pdf")
    fig.savefig(pdf, format="pdf")
    fig.savefig(os.path.join(OUT, name + ".png"), dpi=170)
    plt.close(fig)
    print("wrote", os.path.relpath(pdf, os.path.dirname(HERE)))


def pipeline():
    fig, ax = canvas(6.6, 2.9)
    stages = [("IF\nnạp lệnh", "IF/ID"), ("ID\ngiải mã", "ID/EX"),
              ("EX\nthực thi", "EX/MEM"), ("MEM\nbộ nhớ", "MEM/WB"), ("WB\nghi kết quả", "")]
    x0, w, h, y = 0.20, 1.02, 0.58, 1.72
    xs = []
    for i, (label, _) in enumerate(stages):
        x = x0 + i * (w + 0.22)
        box(ax, x, y, w, h, label, fs=FS_SMALL)
        xs.append(x)
        if i < 4:
            ax.add_patch(Rectangle((x + w + 0.02, y + 0.07), 0.18, h - 0.14,
                                   facecolor="white", edgecolor=INK, linewidth=0.8))
            ax.text(x + w + 0.11, y + h + 0.06, stages[i][1], ha="center", va="bottom",
                    fontsize=FS_SMALL, color=MUTED)

    ex_c = xs[2] + w / 2
    # rail from EX/MEM back to EX
    ax.plot([xs[3] + w * 0.5, xs[3] + w * 0.5], [y, 1.10], color=ACCENT, linewidth=0.9)
    ax.plot([xs[3] + w * 0.5, ex_c + 0.16], [1.10, 1.10], color=ACCENT, linewidth=0.9)
    arrow(ax, (ex_c + 0.16, 1.10), (ex_c + 0.16, y), color=ACCENT)
    ax.text(xs[3] + w * 0.5 + 0.10, 1.15, "EX/MEM → EX", fontsize=FS_SMALL, color=ACCENT)

    # rail from MEM/WB back to EX
    ax.plot([xs[4] + w * 0.5, xs[4] + w * 0.5], [y, 0.80], color=AGREE, linewidth=0.9)
    ax.plot([xs[4] + w * 0.5, ex_c - 0.16], [0.80, 0.80], color=AGREE, linewidth=0.9)
    arrow(ax, (ex_c - 0.16, 0.80), (ex_c - 0.16, y), color=AGREE)
    ax.text(xs[4] + w * 0.5 + 0.10, 0.85, "MEM/WB → EX", fontsize=FS_SMALL, color=AGREE)

    box(ax, xs[1] + 0.06, 0.12, 1.16, 0.40,
        "phát hiện hazard\nstall, bubble", fc="#fdf3e3", ec=WARN, fs=FS_SMALL, color=WARN)
    arrow(ax, (xs[1] + w / 2, 0.52), (xs[1] + w / 2, y), color=WARN,
          style="<|-|>", lw=0.8, ls=(0, (3, 2)))
    ax.text(xs[1] + 1.30, 0.20, "giữ PC và IF/ID, chèn bubble vào ID/EX",
            fontsize=FS_SMALL, color=WARN, ha="left")
    save(fig, "fig1_pipeline")


def load_use():
    fig, ax = canvas(6.4, 2.35)
    instr = ["lw  x1, 0(x2)", "add x3, x1, x4", "sub x5, x3, x6", "beq x5, x0, L"]
    plan = [
        ["IF", "ID", "EX", "MEM", "WB", "", "", "", ""],
        ["", "IF", "ID", "ID", "EX", "MEM", "WB", "", ""],
        ["", "", "IF", "IF", "ID", "EX", "MEM", "WB", ""],
        ["", "", "", "", "IF", "ID", "EX", "MEM", "WB"],
    ]
    colour = {"IF": "#dbe7ee", "ID": "#e6eef2", "EX": "#cfe0e8", "MEM": "#bfd3de", "WB": "#aac6d4"}
    cw, ch = 0.50, 0.33
    x0, y0 = 1.66, 0.52
    for c in range(9):
        ax.text(x0 + c * cw + cw / 2, y0 + 4 * ch + 0.08, str(c + 1),
                ha="center", va="bottom", fontsize=FS_SMALL, color=MUTED)
    for r, row in enumerate(plan):
        y = y0 + (3 - r) * ch
        ax.text(x0 - 0.08, y + ch / 2, instr[r], ha="right", va="center", fontsize=FS_SMALL)
        for c, cell in enumerate(row):
            if not cell:
                continue
            ax.add_patch(Rectangle((x0 + c * cw, y), cw, ch, facecolor=colour[cell],
                                   edgecolor="white", linewidth=1.0))
            ax.text(x0 + c * cw + cw / 2, y + ch / 2, cell, ha="center", va="center",
                    fontsize=FS_SMALL, color=INK)
    ax.add_patch(Rectangle((x0 + 3 * cw, y0 + 2 * ch), cw, ch, fill=False,
                           edgecolor=WARN, linewidth=1.4, linestyle=(0, (2, 1.5))))
    ax.text(x0, 0.08,
            "Chu kỳ 4: add bị giữ ở ID và một bubble vào EX; từ chu kỳ 5, chuyển tiếp cấp x1.",
            fontsize=FS_SMALL, color=MUTED)
    save(fig, "fig2_load_use")


def address():
    fig, ax = canvas(6.4, 1.75)
    x0, y, h = 0.35, 0.95, 0.42
    total = 5.7
    parts = [("tag  19 bit  [31:13]", 19 / 32, "#cfe0e8"),
             ("index  7 bit  [12:6]", 7 / 32, "#e6eef2"),
             ("offset  6 bit  [5:0]", 6 / 32, "#fdf3e3")]
    x = x0
    for label, frac, colour in parts:
        w = total * frac
        ax.add_patch(Rectangle((x, y), w, h, facecolor=colour, edgecolor=INK, linewidth=0.8))
        ax.text(x + w / 2, y + h / 2, label, ha="center", va="center", fontsize=FS_SMALL)
        x += w
    for bit, xx in ((31, x0), (13, x0 + total * 19 / 32), (6, x0 + total * 26 / 32), (0, x0 + total)):
        ax.text(xx, y - 0.10, str(bit), ha="center", va="top", fontsize=FS_SMALL, color=MUTED)
    ax.annotate("", xy=(x0, y + h + 0.22), xytext=(x0 + total, y + h + 0.22),
                arrowprops=dict(arrowstyle="<|-|>", linewidth=0.6, color=MUTED))
    ax.text(x0 + total / 2, y + h + 0.27, "địa chỉ 32 bit", ha="center", va="bottom",
            fontsize=FS_SMALL, color=MUTED)
    ax.text(x0, 0.30, "0x12345678  →  tag 0x91A2, index 89, offset 56",
            fontsize=FS, color=INK)
    ax.text(x0, 0.12, "32 KiB, 4 đường, dòng 64 byte  →  128 tập",
            fontsize=FS_SMALL, color=MUTED)
    save(fig, "fig3_address")


def mshr():
    fig, ax = canvas(6.4, 2.75)
    box(ax, 0.15, 1.45, 0.95, 0.50, "yêu cầu\ntra cứu", fs=FS_SMALL)
    box(ax, 1.42, 1.45, 1.00, 0.50, "miss", fc="#fdf3e3", ec=WARN, fs=FS_SMALL, color=WARN)

    tx, ty, tw, th = 2.92, 1.10, 1.55, 1.10
    ax.add_patch(Rectangle((tx, ty), tw, th, facecolor="white", edgecolor=INK, linewidth=0.8))
    ax.text(tx + tw / 2, ty + th + 0.05, "bảng MSHR", ha="center", va="bottom",
            fontsize=FS_SMALL, color=MUTED)
    rows = [("dòng", "waiter"), ("0x1000", "2"), ("0x1040", "1"), ("0x2000", "1")]
    for i, (a, b) in enumerate(rows):
        yy = ty + th - (i + 1) * (th / 4)
        ax.text(tx + tw * 0.28, yy + th / 8, a, ha="center", va="center",
                fontsize=FS_SMALL, color=(MUTED if i == 0 else INK))
        ax.text(tx + tw * 0.72, yy + th / 8, b, ha="center", va="center",
                fontsize=FS_SMALL, color=(MUTED if i == 0 else INK))
        if i:
            ax.plot([tx, tx + tw], [yy + th / 4, yy + th / 4], color=HAIR, linewidth=0.5)
    ax.plot([tx + tw / 2, tx + tw / 2], [ty, ty + th], color=HAIR, linewidth=0.5)

    box(ax, 4.92, 1.55, 0.85, 0.50, "bộ nhớ", fs=FS_SMALL)
    box(ax, 2.92, 0.22, 1.55, 0.50, "fill từng beat,\ngộp waiter", fs=FS_SMALL)
    box(ax, 1.42, 0.70, 1.00, 0.50, "hết chỗ:\nreplay", fs=FS_SMALL)
    box(ax, 0.15, 0.22, 0.95, 0.50, "trả lời", fc="#e4f1e9", ec=AGREE, fs=FS_SMALL, color=AGREE)

    arrow(ax, (1.10, 1.70), (1.42, 1.70))
    arrow(ax, (2.42, 1.70), (2.92, 1.70))
    ax.text(2.47, 1.76, "cấp", fontsize=FS_SMALL, color=MUTED)
    arrow(ax, (1.92, 1.45), (1.92, 1.20))
    arrow(ax, (4.47, 1.70), (4.92, 1.76))
    ax.plot([5.77, 5.77], [1.55, 0.47], color=ACCENT, linewidth=0.9)
    arrow(ax, (5.77, 0.47), (4.47, 0.47), color=ACCENT)
    arrow(ax, (2.92, 0.47), (1.10, 0.47), color=AGREE)
    save(fig, "fig4_mshr")


if __name__ == "__main__":
    pipeline()
    load_use()
    address()
    mshr()
