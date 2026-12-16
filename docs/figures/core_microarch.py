#!/usr/bin/env python3
"""Generate docs/figures/core_microarch.svg (rv32_core microarchitecture, block level).

Signal-level detail is in docs/spec/core.md section 4. Rerun after editing:
    python3 docs/figures/core_microarch.py
Labels stay in Vietnamese because the figure goes into the report.
"""
import os

from figstyle import INK, INK2, plt, save
from matplotlib.patches import FancyBboxPatch

BLUE, RED = "#2a78d6", "#d03b3b"
fig, ax = plt.subplots(figsize=(16, 10.5))
ax.set_xlim(-0.3, 26.3)
ax.set_ylim(-3.6, 16.6)
ax.axis("off")


def box(x, y, w, h, title, body, fc, size=10.5):
    ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle="round,pad=0,rounding_size=0.2",
                                fc=fc, ec=INK2, lw=0.9))
    if body:
        ax.text(x + w / 2, y + h - 0.52, title, ha="center", va="center", fontsize=size,
                fontweight="bold", color=INK)
        ax.text(x + w / 2, y + (h - 0.8) / 2, body, ha="center", va="center", fontsize=9,
                color=INK2, linespacing=1.4)
    else:
        ax.text(x + w / 2, y + h / 2, title, ha="center", va="center", fontsize=size,
                fontweight="bold", color=INK)


def arrow(pts, color=INK2, label=None, at=None, ha="center"):
    xs, ys = zip(*pts)
    ax.plot(xs[:-1], ys[:-1], color=color, lw=1.3, solid_capstyle="round")
    ax.annotate("", pts[-1], pts[-2], arrowprops=dict(
        arrowstyle="-|>", color=color, lw=1.3, shrinkA=0, shrinkB=5, mutation_scale=14))
    if label:
        ax.text(*at, label, ha=ha, va="center", fontsize=9, color=color, linespacing=1.4)


stages = [(0, "IF", "lấy lệnh", "#eef4fc"), (9.75, "EX", "giải mã và thực thi", "#edf7f1"),
          (19.5, "WB", "ghi kết quả", "#fdf1ea")]
for x, name, sub, fc in stages:
    ax.add_patch(FancyBboxPatch((x, 0.8), 6.5, 11.9, boxstyle="round,pad=0,rounding_size=0.35",
                                fc=fc, ec="none"))
    ax.text(x + 3.25, 12.0, "%s  ·  %s" % (name, sub), ha="center", va="center", fontsize=12,
            fontweight="bold", color=INK)

W = "#ffffff"
box(0.6, 8.6, 5.3, 2.3, "Dự đoán nhánh", "BTB 8 entry", W)
box(0.6, 5.3, 5.3, 2.3, "Chọn PC kế", "PC + 4, đích dự đoán,\nđích từ EX hoặc WB", W)
box(0.6, 2.0, 5.3, 2.3, "Thanh ghi PC", "if_pc_q", W)

box(10.35, 9.3, 5.3, 1.9, "Bộ giải mã", "rv32_decoder", W)
box(10.35, 6.6, 5.3, 1.9, "Tập thanh ghi", "31 × 32 bit, 2 cổng đọc", W)
box(10.35, 3.9, 5.3, 1.9, "ALU, so sánh nhánh", "tính toán, địa chỉ, đích nhảy", W)
box(10.35, 1.2, 5.3, 1.9, "Nhân chia, load/store", "MUL dừng 1, DIV dừng 33 chu kỳ", W)

box(20.1, 8.3, 5.3, 2.5, "CSR, ngắt, trap", "mstatus, mie, mip, mtvec, mepc\nMRET, WFI, FENCE.I", W)
box(20.1, 5.0, 5.3, 2.1, "Căn chỉnh dữ liệu load", "chọn byte, mở rộng dấu", W)
box(20.1, 1.7, 5.3, 2.1, "Chọn giá trị ghi rd", "ALU, load hoặc CSR", W)

arrow([(6.5, 7.6), (9.75, 7.6)], label="lệnh, PC", at=(8.1, 8.1))
arrow([(16.25, 7.6), (19.5, 7.6)], label="kết quả,\ncờ trap", at=(17.9, 8.4))
arrow([(19.5, 3.0), (16.25, 3.0)], BLUE, "forward\nvà ghi rd", (17.9, 4.0))

arrow([(13, 12.7), (13, 14.0), (4.3, 14.0), (4.3, 12.7)], RED,
      "chuyển hướng từ EX: nhánh, JAL, JALR (phạt 1 chu kỳ)", (8.65, 14.5))
arrow([(22.75, 12.7), (22.75, 15.6), (2.0, 15.6), (2.0, 12.7)], RED,
      "chuyển hướng từ WB: trap, MRET, FENCE.I, WFI (phạt 2 chu kỳ)", (12.4, 16.1))

G = "#ecebe7"
box(0, -3.3, 6.5, 1.8, "IMEM, boot ROM", "đọc đồng bộ", G)
box(9.75, -3.3, 16.25, 1.8, "Bus dữ liệu valid/ready", "tới DMEM, ngoại vi qua APB, accelerator", G)
arrow([(1.9, 0.8), (1.9, -1.5)], label="địa chỉ", at=(1.65, -0.35), ha="right")
arrow([(4.6, -1.5), (4.6, 0.8)], label="lệnh", at=(4.85, -0.35), ha="left")
arrow([(13, 0.8), (13, -1.5)], label="yêu cầu đọc, ghi", at=(13.3, -0.35), ha="left")
arrow([(22.75, -1.5), (22.75, 0.8)], label="dữ liệu load", at=(23.05, -0.35), ha="left")

save(fig, os.path.join(os.path.dirname(os.path.abspath(__file__)), "core_microarch.svg"))
