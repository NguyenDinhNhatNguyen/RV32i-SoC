"""PPA trade-off of the V2 candidates. Data: C10_ppa_tradeoff.csv."""
import csv
import os

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

HERE = os.path.dirname(os.path.abspath(__file__))
# marker, colour, label offset in points
STYLE = [("x", "#7f8c8d", (14, 6)), ("s", "#3498db", (14, -22)),
         ("*", "#1b4f72", (14, 6)), ("^", "#c0392b", (-160, -34))]

with open(os.path.join(HERE, "C10_ppa_tradeoff.csv"), encoding="utf-8-sig") as fh:
    rows = list(csv.DictReader(fh))
plt.rcParams["svg.hashsalt"] = "c10"
fig, ax = plt.subplots(figsize=(8.3, 5))
for r, (marker, colour, off) in zip(rows, STYLE):
    x, y = float(r["StdCell_k_um2"]), float(r["Tan_so_MHz"])
    ax.scatter(x, y, marker=marker, color=colour, s=380 if marker == "*" else 160, zorder=3)
    name = r["Phien_ban"].replace(" (", "\n(", 1)
    ax.annotate(f"{name}\nEPI = {float(r['EPI_CoreMark_10ns_pJ']):.2f} pJ", (x, y), off,
                textcoords="offset points", fontsize=9, color=colour)
ax.set(xlim=(78, 112), ylim=(143, 153), xlabel="Diện tích standard cell không filler (×10³ µm²)",
       ylabel="Tần số đánh giá (MHz)")
ax.set_title("Đánh đổi PPA giữa các ứng viên V2 (tần số, diện tích, EPI @10 ns SDF)", fontsize=10, weight="bold")
ax.grid(True, ls="--", alpha=0.4)
fig.tight_layout()
for ext in ("png", "svg"):
    fig.savefig(os.path.join(HERE, "C10_ppa_tradeoff." + ext), dpi=300)
