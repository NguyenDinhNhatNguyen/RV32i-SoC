"""Floorplan of soc_top, to scale. Coordinates: appendix/pnr_soc_v2_12/pd_checks.rpt."""
import os

from figstyle import INK, INK2, MUTED, plt, save
from matplotlib.patches import Rectangle

fig, ax = plt.subplots(figsize=(10, 9))
ax.set_aspect("equal")
ax.set_xlim(-135, 585)
ax.set_ylim(-75, 515)
ax.axis("off")
ax.add_patch(Rectangle((0, 0), 450, 450.68, fc="#f4f3f0", ec=INK2, lw=1.1))
ax.add_patch(Rectangle((15, 15.01), 420, 420.66, fc="white", ec=MUTED, lw=0.9, ls="--"))
for i, x in enumerate((20, 110, 200, 290)):
    for name, y, fc in (("IMEM%d", 330.67, "#fbf0c4"), ("DMEM%d", 20.01, "#d8e8fa")):
        ax.add_patch(Rectangle((x, y), 80, 100, fc=fc, ec=INK2, lw=0.9))
        ax.text(x + 40, y + 50, (name % i) + "\nSRAM 4 KB", ha="center", va="center", fontsize=8.5)
ax.text(225, 225, "Vùng cell chuẩn\nlõi CPU, bus, ngoại vi,\nDMA, accelerator, boot ROM",
        ha="center", va="center", fontsize=10.5, color=INK, linespacing=1.6)


def dim(a, b, label, at, rot=0):
    ax.annotate("", b, a, arrowprops=dict(arrowstyle="<->", color=INK2, lw=0.9,
                                          shrinkA=0, shrinkB=0))
    ax.text(*at, label, ha="center", va="center", fontsize=9, color=INK2, rotation=rot)


dim((0, 485), (450, 485), "Die 450 µm", (225, 501))
dim((15, -28), (435, -28), "Lõi 420 µm", (225, -46))
dim((555, 15), (555, 435.7), "Lõi 420,7 µm", (573, 225), 90)
ax.text(-20, 225, "45 chân", ha="right", va="center", fontsize=10, color=INK)
ax.text(470, 225, "64 chân", ha="left", va="center", fontsize=10, color=INK)
save(fig, os.path.join(os.path.dirname(os.path.abspath(__file__)), "floorplan.svg"))
