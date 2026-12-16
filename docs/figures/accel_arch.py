"""Accelerator block diagram: APB shell, wrapper and the 4x4 systolic array."""
import os

from figstyle import INK, INK2, plt, save
from matplotlib.patches import FancyBboxPatch, Rectangle

BLUE, ORANGE = "#2a78d6", "#eb6834"
fig, ax = plt.subplots(figsize=(16, 8.5))
ax.set_xlim(0, 29)
ax.set_ylim(-0.6, 15)
ax.axis("off")


def box(x, y, w, h, title, body, fc):
    ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle="round,pad=0,rounding_size=0.2",
                                fc=fc, ec=INK2, lw=0.9))
    ax.text(x + w / 2, y + h - 0.6, title, ha="center", va="center", fontsize=10.5,
            fontweight="bold", color=INK)
    ax.text(x + w / 2, y + (h - 0.9) / 2, body, ha="center", va="center", fontsize=9,
            color=INK2, linespacing=1.5)


def arrow(pts, color=INK2, label=None, at=None):
    xs, ys = zip(*pts)
    ax.plot(xs[:-1], ys[:-1], color=color, lw=1.2, solid_capstyle="round")
    ax.annotate("", pts[-1], pts[-2], arrowprops=dict(
        arrowstyle="-|>", color=color, lw=1.2, shrinkA=0, shrinkB=5, mutation_scale=13))
    if label:
        ax.text(*at, label, ha="center", va="center", fontsize=9, color=color, linespacing=1.4)


W = "#ffffff"
box(0.3, 6.0, 4.6, 3.0, "Vỏ APB3", "accel_apb\nbase 0x3000_0000", "#e8dff5")
ax.add_patch(FancyBboxPatch((8.3, -0.2), 8.0, 15.0, boxstyle="round,pad=0,rounding_size=0.35",
                            fc="#eef4fc", ec="none"))
ax.text(12.3, 14.1, "accel_wrapper", ha="center", fontsize=12, fontweight="bold")
box(9.1, 10.2, 6.4, 2.9, "Thanh ghi điều khiển", "CTRL, STATUS, INFO\nFSM: IDLE, CLR, RUN", W)
box(9.1, 5.6, 6.4, 2.9, "Bộ đệm A, B", "16 byte mỗi ma trận\nbộ sinh lệch pha", W)
box(9.1, 1.0, 6.4, 2.9, "Đọc kết quả C", "16 word\n20 bit mở rộng dấu", W)
arrow([(4.9, 7.5), (8.3, 7.5)], label="đọc, ghi\nthanh ghi", at=(6.6, 8.5))
arrow([(9.1, 11.6), (2.6, 11.6), (2.6, 13.8)], ORANGE, "irq = DONE & IRQ_EN\ntới IRQC", (4.4, 12.7))

x0, y0, c, g = 20.6, 2.6, 1.55, 0.55
for i in range(4):
    for j in range(4):
        x, y = x0 + j * (c + g), y0 + (3 - i) * (c + g)
        ax.add_patch(Rectangle((x, y), c, c, fc="#d8e8fa", ec=BLUE, lw=1))
        ax.text(x + c / 2, y + c / 2, "PE\n%d,%d" % (i, j), ha="center", va="center", fontsize=8)
side = 4 * c + 3 * g
ax.text(x0 + side / 2, y0 - 0.75, "Mảng systolic 4 × 4", ha="center", fontsize=11,
        fontweight="bold")
ax.text(x0 + side / 2, y0 - 1.5, "mỗi PE: nhân 8 × 8 có dấu, tích luỹ 20 bit", ha="center",
        fontsize=9, color=INK2)
for k in range(4):
    yc = y0 + (3 - k) * (c + g) + c / 2
    arrow([(17.6, yc), (x0, yc)], BLUE)
    xc = x0 + k * (c + g) + c / 2
    arrow([(xc, y0 + side + 2.6), (xc, y0 + side)], ORANGE)
ax.plot([15.5, 17.6], [6.6, 6.6], color=BLUE, lw=1.2)
ax.plot([17.6, 17.6], [y0 + c / 2, y0 + side - c / 2], color=BLUE, lw=1.2)
ax.text(18.9, y0 + side + 0.55, "hàng của A", ha="center", fontsize=9, color=BLUE)
top = y0 + side + 2.6
ax.plot([15.5, 16.9, 16.9, x0 + 3 * (c + g) + c / 2], [7.8, 7.8, top, top], color=ORANGE, lw=1.2)
ax.text(x0 + side / 2, top + 0.5, "cột của B", ha="center", fontsize=9, color=ORANGE)
arrow([(x0 + c / 2, y0), (x0 + c / 2, 0.0), (15.5, 0.0), (15.5, 1.0)])
ax.text(18.2, -0.5, "kết quả theo hàng", ha="center", fontsize=9, color=INK2)
save(fig, os.path.join(os.path.dirname(os.path.abspath(__file__)), "accel_arch.svg"))
