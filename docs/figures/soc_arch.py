"""SoC block diagram. Slot numbers follow rtl/bus/soc_map.vh, default one-core build."""
import os

from figstyle import INK, INK2, plt, save
from matplotlib.patches import FancyBboxPatch

RED, BLUE, ORANGE, GREEN, PURPLE, YELLOW, GRAY = (
    "#fbdcda", "#d8e8fa", "#fce3d3", "#d9f0e5", "#e8dff5", "#fbf0c4", "#ecebe7")

fig, ax = plt.subplots(figsize=(15.5, 9.5))
ax.set_xlim(0, 22)
ax.set_ylim(-0.4, 13)
ax.axis("off")


def box(x, y, w, h, text, fc, size=10):
    ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle="round,pad=0,rounding_size=0.18",
                                fc=fc, ec=INK2, lw=0.9))
    ax.text(x + w / 2, y + h / 2, text, ha="center", va="center", fontsize=size)


def arrow(pts, label=None, at=None):
    xs, ys = zip(*pts)
    ax.plot(xs[:-1], ys[:-1], color=INK2, lw=1.1, solid_capstyle="round")
    ax.annotate("", pts[-1], pts[-2], arrowprops=dict(
        arrowstyle="-|>", color=INK2, lw=1.1, shrinkA=0, shrinkB=5, mutation_scale=13))
    if label:
        ax.text(*at, label, ha="center", va="bottom", fontsize=8.5, color=INK2)


box(0.5, 9.7, 4.0, 2.2, "Lõi RV32IM\npipeline 3 tầng", RED, 11)
box(0.5, 4.9, 4.0, 1.7, "DMA\nmaster 1", ORANGE, 11)
box(8.3, 5.0, 2.4, 4.3, "Bus hệ thống\nsys_bus", PURPLE, 10.5)
box(15.0, 10.0, 6.5, 2.2, "imem_port\nIMEM 16 KB (4 macro SRAM)\nBoot ROM 1 KB", YELLOW)
box(15.0, 6.3, 6.5, 1.7, "DMEM 16 KB\n4 macro SRAM", GRAY)
box(15.0, 3.6, 6.5, 1.5, "Cầu APB3\napb_bridge", PURPLE)

arrow([(4.5, 11.3), (15.0, 11.3)], "lấy lệnh", (9.7, 11.45))
arrow([(2.5, 9.7), (2.5, 8.1), (8.3, 8.1)], "đọc, ghi dữ liệu", (5.4, 8.25))
arrow([(4.5, 5.75), (8.3, 5.75)], "truyền khối", (6.4, 5.9))
arrow([(10.7, 8.7), (18.2, 8.7), (18.2, 10.0)], "dữ liệu tới IMEM", (13.6, 8.85))
arrow([(10.7, 7.15), (15.0, 7.15)])
arrow([(10.7, 5.6), (12.6, 5.6), (12.6, 4.35), (15.0, 4.35)])

slots = [("Timer", 0, GREEN), ("UART", 1, GREEN), ("GPIO", 2, GREEN), ("SPI", 3, GREEN),
         ("I2C", 4, GREEN), ("PWM", 5, GREEN), ("IRQC", 6, GREEN), ("Accel\n4×4", 7, BLUE),
         ("DMA\ncấu hình", 8, ORANGE), ("SYSCTRL\nwatchdog", 9, GREEN), ("CRC32", 10, GREEN)]
step, w, rail = 1.98, 1.72, 2.65
xs = [0.25 + i * step + w / 2 for i in range(len(slots))]
ax.plot([xs[0], xs[-1]], [rail, rail], color=INK2, lw=1.1)
ax.plot([18.2, 18.2], [3.6, rail], color=INK2, lw=1.1)
ax.text(8.0, rail + 0.15, "bus APB", ha="center", fontsize=8.5, color=INK2)
for x, (name, n, c) in zip(xs, slots):
    arrow([(x, rail), (x, 1.15)])
    box(x - w / 2, -0.35, w, 1.5, "%s\nkhe %d" % (name, n), c, 8.5)

save(fig, os.path.join(os.path.dirname(os.path.abspath(__file__)), "soc_arch.svg"))
