"""RTL to GDS flow with the checks run after each stage."""
import os

from figstyle import INK, INK2, plt, save
from matplotlib.patches import FancyBboxPatch

MAIN, CHECK = "#d8e8fa", "#f4f3f0"
fig, ax = plt.subplots(figsize=(12, 13))
ax.set_xlim(0, 17)
ax.set_ylim(-0.3, 18)
ax.axis("off")


def box(x, y, w, h, title, body, fc):
    ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle="round,pad=0,rounding_size=0.2",
                                fc=fc, ec=INK2, lw=0.9))
    ax.text(x + w / 2, y + h - 0.55, title, ha="center", va="center", fontsize=11,
            fontweight="bold", color=INK)
    ax.text(x + w / 2, y + (h - 0.9) / 2, body, ha="center", va="center", fontsize=9,
            color=INK2, linespacing=1.5)


def arrow(a, b, dashed=False):
    ax.annotate("", b, a, arrowprops=dict(
        arrowstyle="-|>", color=INK2, lw=1.1, shrinkA=5, shrinkB=5, mutation_scale=14,
        linestyle="--" if dashed else "-"))


rows = [
    (15.4, "Thiết kế RTL", "Verilog-2005", "Kiểm chứng RTL",
     "Lint\nUnit test, firmware\nriscv-tests, regression"),
    (10.8, "Tổng hợp", "Cadence Genus\nsoc.sdc, GPDK 45 nm", "Kiểm tra netlist",
     "LEC: RTL với netlist\nGLS zero delay\nSTA trước layout (Tempus)"),
    (5.4, "Place and route", "Cadence Innovus\nFloorplan, đặt cell\nCTS, đi dây",
     "Sign-off layout",
     "STA 4 view sau SPEF (Tempus)\nLEC: netlist với netlist sau layout\nGLS có SDF, hai góc\n"
     "DRC, antenna, LVS (Pegasus)\nIR tĩnh và động (Voltus)\nCông suất theo testcase"),
]
hs = [2.3, 2.3, 2.9]
for (y, t, b, ct, cb), h in zip(rows, hs):
    box(0.5, y, 5.3, h, t, b, MAIN)
    ch = h if h < 2.5 else 4.0
    box(10.2, y + h / 2 - ch / 2, 6.3, ch, ct, cb, CHECK)
    arrow((5.8, y + h / 2), (10.2, y + h / 2), dashed=True)
box(0.5, 0.0, 5.3, 1.9, "GDSII", "Layout bàn giao", "#d9f0e5")
arrow((3.15, 15.4), (3.15, 13.1))
arrow((3.15, 10.8), (3.15, 8.3))
arrow((3.15, 5.4), (3.15, 1.9))

save(fig, os.path.join(os.path.dirname(os.path.abspath(__file__)), "flow_rtl2gds.svg"))
