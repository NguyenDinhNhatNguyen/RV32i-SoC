"""Memory map of the default one-core build. Addresses follow rtl/bus/soc_map.vh."""
import os

from figstyle import INK, INK2, plt, save
from matplotlib.patches import FancyBboxPatch

fig, ax = plt.subplots(figsize=(13, 9.5))
ax.set_xlim(0, 23)
ax.set_ylim(-0.3, 17)
ax.axis("off")


def box(x, y, w, h, text, fc, size=10.5):
    ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle="round,pad=0,rounding_size=0.15",
                                fc=fc, ec=INK2, lw=0.9))
    ax.text(x + w / 2, y + h / 2, text, ha="center", va="center", fontsize=size)


regions = [("0x0000_0000", "IMEM, 16 KB", "#fbf0c4"), ("0x0001_0000", "Boot ROM, 1 KB", "#fbf0c4"),
           ("0x1000_0000", "DMEM, 16 KB", "#d8e8fa"), ("0x2000_0000", "Ngoại vi APB", "#d9f0e5"),
           ("0x3000_0000", "Accelerator, 4 KB", "#cfe0f7"), ("0x4000_0000", "DMA", "#fce3d3")]
ys = {}
for i, (addr, name, fc) in enumerate(regions):
    y = 1.0 + i * 2.6
    ys[name] = y + 0.9
    box(3.4, y, 6.2, 1.8, name, fc, 11)
    ax.text(3.1, y + 0.9, addr, ha="right", va="center", fontsize=10, family="DejaVu Sans Mono",
            color=INK)
ax.text(6.5, -0.05, "Vùng không vẽ: không ánh xạ", ha="center", fontsize=9, color=INK2)

slots = [("Timer", "0"), ("UART", "1"), ("GPIO", "2"), ("SPI", "3"), ("I2C", "4"), ("PWM", "5"),
         ("IRQC", "6"), ("SYSCTRL", "7"), ("CRC32", "8")]
top, h = 16.6, 1.62
for i, (name, d) in enumerate(slots):
    y = top - (i + 1) * h
    box(17.0, y + 0.14, 5.6, h - 0.28, "%s     0x2000_%s000" % (name, d), "#d9f0e5", 9.5)
y0 = ys["Ngoại vi APB"]
ax.annotate("", (17.0, y0), (9.6, y0), arrowprops=dict(
    arrowstyle="-|>", color=INK2, lw=1.2, shrinkA=6, shrinkB=6, mutation_scale=14))
ax.text(13.3, y0 + 0.35, "mỗi ngoại vi một cửa sổ 4 KB", ha="center", fontsize=9, color=INK2)
save(fig, os.path.join(os.path.dirname(os.path.abspath(__file__)), "addr_map.svg"))
