"""Area and energy against estimated frequency. Data: docs/evaluation/ppa_results.md sections 0 and 10.2."""
import os

from figstyle import GRID, INK2, MUTED, S1, S2, plt, save

# name, f (MHz, setup only for the survey layouts), std cell area (um2), pJ/inst or None
D = [("s63eco3 (bản nộp)", 150.0, 87001, 15.85), ("V2-13", 147.1, 82852, 15.0), ("p48", 152.1, 109627, 21.5), ("p52", 174.3, 106145, 20.7),
     ("opt46", 163.9, 113297, None), ("opt48", 149.3, 106562, 20.3),
     ("opt50", 152.5, 107146, 19.4), ("opt52", 171.8, 104819, 18.7)]
OFF = {"s63eco3 (bản nộp)": (8, 8), "opt48": (-42, -14), "p48": (10, 6), "opt50": (12, -14), "p52": (-8, 10),
       "opt52": (-30, -18), "opt46": (-14, 10), "V2-13": (10, 6)}

fig, axes = plt.subplots(1, 2, figsize=(13, 5))
for ax, col, scale, ylabel, title in (
        (axes[0], 2, 1e-3, "Diện tích cell chuẩn (nghìn µm²)", "(a) Tần số và diện tích"),
        (axes[1], 3, 1, "Năng lượng mỗi lệnh, CoreMark (pJ)", "(b) Tần số và năng lượng")):
    pts = [d for d in D if d[col] is not None]
    for i, d in enumerate(pts):
        ok = d[0] in ("V2-13", "s63eco3 (bản nộp)")
        ax.scatter(d[1], d[col] * scale, s=90, zorder=3, linewidths=1.8,
                   facecolor=S1 if ok else "white", edgecolor=S1 if ok else S2)
        ax.annotate(d[0], (d[1], d[col] * scale), OFF[d[0]], textcoords="offset points",
                    fontsize=9, color=INK2)
    ax.axvline(150, color=MUTED, lw=0.9, ls="--", zorder=1)
    ax.text(150.4, 0.02, "150 MHz", transform=ax.get_xaxis_transform(), fontsize=8, color=MUTED)
    ax.grid(True, color=GRID, lw=0.8)
    ax.set(xlabel="Tần số ước tính theo setup (MHz)", ylabel=ylabel, xlim=(143, 180))
    ax.set_title(title, loc="left", fontsize=11)
    ax.margins(y=0.15)
h = [axes[0].scatter([], [], s=90, facecolor=S1, edgecolor=S1),
     axes[0].scatter([], [], s=90, facecolor="white", edgecolor=S2, linewidths=1.8)]
fig.legend(h, ["Setup và hold đạt (đã sign-off)", "Hold còn âm, chưa sign-off"],
           loc="lower center", ncol=2, bbox_to_anchor=(0.5, -0.05))
fig.tight_layout(w_pad=3)
save(fig, os.path.join(os.path.dirname(os.path.abspath(__file__)), "layout_tradeoff.svg"))
