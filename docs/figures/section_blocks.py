#!/usr/bin/env python3
"""Top-level figures of report sections 3.5, 3.6 and 3.9: top_bus, top_mem, top_accel.

Each figure shows how the modules of one section connect, following rtl/bus/sys_bus.v,
rtl/bus/apb_bridge.v, rtl/mem/*.v and rtl/accel/*.v with the parameters soc_top uses by
default (one core, DMA on, IMEM and DMEM with BANK_W = 2). Writes an SVG and a PNG copy for
the Google Doc. Coordinates are hand-written, edit them here and rerun:
    python3 docs/figures/section_blocks.py [bus mem accel]
Labels stay in Vietnamese because the figures go into the report. Same style as soc_arch.py.
"""
import os
import sys

from figstyle import INK, INK2, plt, save
from matplotlib.patches import FancyBboxPatch
from periph_blocks import BLUE, GRAY, GREEN, ORANGE, PURPLE, RED, YELLOW, Fig

OUT = os.path.dirname(os.path.abspath(__file__))
WHITE = "#ffffff"


def group(f, x, y, w, h, title, fc, size=10.5):
    """Module outline with its name at the top left, children are drawn inside it."""
    f.ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle="round,pad=0,rounding_size=0.2",
                                  fc=fc, ec=INK2, lw=1.1))
    f.text(x + 0.2, y + h - 0.32, title, size=size, color=INK, bold=True)


def finish(f, name):
    path = os.path.join(OUT, "top_%s" % name)
    save(f.fig, path + ".svg")
    # PNG copy for Google Docs, which cannot insert SVG
    f.fig.savefig(path + ".png", format="png", dpi=200, bbox_inches="tight",
                  metadata={"Software": None})
    plt.close(f.fig)


# --------------------------------------------------------------------------------------------
def bus():
    # Narrow canvas: the figure is printed at page width, so 11 pt here is about 7.5 pt on paper
    f = Fig(12.0, 12.0)
    f.box(0.1, 10.7, 2.9, 1.2, "cổng dữ liệu LSU", RED, title="rv32_core", size=12)
    f.box(3.6, 10.7, 2.9, 1.2, "cổng truyền khối", ORANGE, title="dma_apb", size=12)
    f.arrow([(1.5, 10.7), (1.5, 9.9)], both=True)
    f.text(1.65, 10.3, "master 0", size=11)
    f.arrow([(5.0, 10.7), (5.0, 9.9)], both=True)
    f.text(5.15, 10.3, "master 1", size=11)
    f.text(6.9, 11.3, "Mỗi master: m_req_valid, m_req_ready,\nm_addr, m_we, m_be, m_wdata,\n"
           "m_rsp_valid, m_rsp_err.\nm_rsp_rdata dùng chung.", size=11)

    group(f, 0.1, 5.5, 11.8, 4.4, "sys_bus (N_MASTER = 2)", PURPLE, size=13)
    f.box(0.35, 7.7, 5.3, 1.6, "chọn 1 master mỗi lần\ngiữ lựa chọn khi slave\n"
          "chưa nhận (ready = 0)", WHITE, title="Trọng tài round-robin", size=12)
    f.box(6.35, 7.7, 5.3, 1.6, "addr[31:28]: 0x0 IMEM, 0x1 DMEM\n0x2, 0x3, 0x4 APB\n"
          "còn lại, quá cỡ, boot ROM → lỗi", WHITE, title="Giải mã vùng địa chỉ", size=12)
    f.box(0.35, 5.75, 5.3, 1.35, "nhận ngay, chu kỳ sau\nrsp_err = 1, rdata = 0", WHITE,
          title="Error slave", size=12)
    f.box(6.35, 5.75, 5.3, 1.35, "pend_q: tối đa 1 yêu cầu\nđang chờ phản hồi", WHITE,
          title="Theo dõi phản hồi", size=12)
    f.arrow([(5.65, 8.5), (6.35, 8.5)])
    f.arrow([(9.0, 7.7), (9.0, 7.1)])

    f.box(0.1, 3.45, 2.95, 1.3, "0x0000_0000, 16 KB\ncổng dữ liệu IMEM", YELLOW,
          title="imem_port", size=12)
    f.box(3.3, 3.45, 2.7, 1.3, "0x1000_0000\n16 KB, DMEM", GRAY, title="sram_wrap", size=12)
    f.arrow([(0.5, 5.5), (0.5, 4.75)], both=True)
    f.text(0.65, 5.12, "imem_req_*", size=11)
    f.arrow([(3.7, 5.5), (3.7, 4.75)], both=True)
    f.text(3.85, 5.12, "dmem_req_*", size=11)
    f.arrow([(6.9, 5.5), (6.9, 4.75)], both=True)
    f.text(7.05, 5.12, "apb_req_*", size=11)

    group(f, 6.5, 0.9, 5.4, 3.85, "apb_bridge (vùng 0x2, 0x3, 0x4)", PURPLE, size=11.8)
    f.box(6.7, 2.85, 5.0, 1.3, "nhận ở t, SETUP ở t+1\nACCESS tới khi PREADY = 1", WHITE,
          title="FSM IDLE → SETUP → ACCESS", size=12)
    f.box(6.7, 1.05, 5.0, 1.55, "khe 4 KB, PADDR = offset[11:0]\nlỗi ngay: khe trống hoặc\n"
          "be ≠ 1111 (APB3 không có PSTRB)", WHITE, title="Giải mã khe", size=12)
    f.arrow([(9.2, 2.85), (9.2, 2.6)])

    group(f, 0.1, 0.9, 5.9, 2.4, "Khe APB3, chọn bằng psel[11:0]", WHITE, size=12)
    f.arrow([(6.5, 1.8), (6.0, 1.8)], both=True)
    slots = ["0 timer_apb", "1 uart_apb", "2 gpio_apb", "3 spi_apb", "4 i2c_apb", "5 pwm_apb",
             "6 irqc_apb", "7 accel_apb", "8 dma_apb", "9 sysctrl_apb", "10 crc32_apb"]
    for i, name in enumerate(slots):
        fc = BLUE if "accel" in name else ORANGE if "dma" in name else GREEN
        f.box(0.2 + (i // 4) * 1.92, 2.28 - (i % 4) * 0.43, 1.86, 0.37, name, fc, size=11)
    f.text(0.1, 0.65, "Khe 11 (smp_apb) chỉ có khi bật lõi thứ hai. PSLVERR của slave thành rsp_err.\n"
           "Mỗi truy cập APB không có trạng thái chờ mất 3 chu kỳ.\n"
           "s_addr, s_we, s_be, s_wdata dùng chung cho mọi slave.", size=10.8, va="top")
    finish(f, "bus")


def mem():
    f = Fig(12.0, 10.6)
    group(f, 2.9, 2.5, 9.0, 8.0, "imem_port (IMEM 16 KB và boot ROM)", YELLOW, size=13)
    f.box(3.1, 7.8, 8.6, 2.1, "IMEM 0x0000_0000: dùng chung với bus, bus được ưu tiên\n"
          "(if_gnt = 0 khi bus dùng IMEM)\nBoot ROM 0x0001_0000: luôn if_gnt = 1\n"
          "địa chỉ khác: if_err = 1 ở chu kỳ sau", WHITE,
          title="Giải mã và chia cổng lấy lệnh", size=12)

    # sram_wrap > sram_array > 4 macros
    group(f, 3.1, 2.7, 6.55, 4.5, "sram_wrap u_sram", GRAY, size=12.5)
    f.text(3.3, 6.3, "Đọc, ghi word: 1 chu kỳ.\n"
           "Ghi byte, half: đọc, trộn theo be, ghi (2 chu kỳ).", size=11)
    group(f, 3.3, 2.9, 6.15, 2.95, "sram_array (BANK_W = 2)", WHITE, size=12)
    f.text(3.5, 5.0, "bit địa chỉ cao chọn macro (chỉ 1 CEN = 0)", size=11)
    for i in range(4):
        f.box(3.5 + i * 1.46, 3.1, 1.36, 1.55, "sram_2k\nmacro\n4 KB", YELLOW, size=11.5)
    f.box(9.85, 2.7, 1.85, 4.5, "1 KB\n256 word\n\nlogic\ntổng hợp\n\nchỉ cổng\nlấy lệnh\n"
          "đọc được", WHITE, title="boot_rom", size=12)
    f.arrow([(6.2, 7.8), (6.2, 7.2)], both=True)
    f.text(6.35, 7.5, "cổng f_* (ưu tiên thấp)", size=11)
    f.arrow([(10.8, 7.8), (10.8, 7.2)])

    f.arrow([(0.1, 8.9), (2.9, 8.9)], both=True)
    f.text(0.1, 9.2, "rv32_core (IF)", size=12, color=INK)
    f.text(0.1, 8.7, "if_req, if_addr\nif_gnt, if_rdata\nif_err", size=11, va="top")
    f.arrow([(0.1, 4.9), (3.1, 4.9)], both=True)
    f.text(0.1, 5.4, "sys_bus\n(imem_req_*)", size=12, color=INK)
    f.text(0.1, 4.7, "ghi chương trình,\nFENCE.I\nBOOT_LOCK = 1\nchặn ghi", size=11, va="top")

    f.box(2.9, 0.75, 9.0, 1.45, "sram_wrap u_dmem: cùng cấu trúc với u_sram, 4 macro 4 KB\n"
          "f_req = 0, Genus bỏ phần cổng f_*", GRAY, title="DMEM 16 KB (0x1000_0000)", size=12)
    f.arrow([(0.1, 1.3), (2.9, 1.3)], both=True)
    f.text(0.1, 1.8, "sys_bus\n(dmem_req_*)", size=12, color=INK)
    f.text(0.1, 0.3, "Mọi lần đọc đồng bộ: dữ liệu ra ở chu kỳ sau.\n"
           "Bộ chọn Q dùng bit chọn macro đã chốt ở chu kỳ đọc.", size=10.8)
    finish(f, "mem")


def accel():
    f = Fig(25.6, 11.8)
    f.ax.set_xlim(-1.3, 25.6)
    f.text(0.2, 11.4, "Mục 3.9: accelerator nhân ma trận 4 × 4 (khe APB 7, 0x3000_0000)",
           size=12.5, color=INK, bold=True)
    # accel_apb
    group(f, 0.2, 0.6, 25.2, 10.2, "accel_apb", BLUE)
    f.box(0.5, 5.0, 3.6, 4.6, "PSEL, PENABLE, PWRITE\nPADDR[11:0], PWDATA\nPRDATA, PREADY = 1\n\n"
          "PSLVERR khi:\noffset ≥ 0x400\n0x00C–0x0FC\nghi C_BUF", PURPLE, title="Cổng APB3",
          size=8.6)
    f.arrow([(-0.8, 7.3), (0.5, 7.3)], both=True)
    f.text(-0.8, 7.75, "apb_bridge", size=8, color=INK)
    f.box(0.5, 1.0, 3.6, 3.2, "chỉ truyền ở pha\nACCESS hợp lệ\nmọi lần ghi đủ 4 byte",
          WHITE, title="APB → valid/ready", size=8.6)
    f.arrow([(2.3, 5.0), (2.3, 4.2)])

    # accel_wrapper
    group(f, 4.8, 1.0, 20.2, 9.3, "accel_wrapper (N = 4, DW = 8, AW = 20)", WHITE)
    f.arrow([(4.1, 2.6), (5.1, 2.6)], both=True)
    f.text(4.15, 3.0, "s_*", size=7.6)
    f.box(5.1, 7.1, 3.4, 2.6, "0x000 CTRL\n0x004 STATUS\n0x008 INFO", YELLOW, title="Thanh ghi",
          size=8.6)
    f.box(5.1, 4.5, 3.4, 2.1, "0x100 A_BUF 16 B\n0x200 B_BUF 16 B", YELLOW, title="Bộ đệm A, B",
          size=8.6)
    f.box(5.1, 1.3, 3.4, 2.7, "0x300 C_BUF\n16 word 32 bit\nđọc từng hàng\nqua row_sel", YELLOW,
          title="Đọc kết quả", size=8.6)
    f.box(9.1, 7.1, 5.8, 2.6, "IDLE → CLR → RUN (LAT = 10 chu kỳ) → IDLE\n"
          "START chỉ nhận khi rảnh\nACC_KEEP: cộng dồn tối đa 7 lần", ORANGE,
          title="FSM điều khiển", size=8.6)
    f.box(9.1, 4.5, 5.8, 2.1, "chu kỳ t: hàng i nhận A[i][t − i]\ncột j nhận B[t − j][j]",
          ORANGE, title="Sinh chuỗi lệch (skew)", size=8.6)
    f.box(9.1, 2.0, 5.8, 2.0, "irq = DONE & IRQ_EN", ORANGE, title="Ngắt", size=8.6)
    f.arrow([(13.6, 2.0), (13.6, 0.1)])
    f.text(13.7, 0.3, "irq → IRQC bit 1", size=8.5, color=INK)
    f.arrow([(8.5, 8.4), (9.1, 8.4)], both=True)
    f.arrow([(8.5, 5.55), (9.1, 5.55)])
    f.arrow([(12.0, 7.1), (12.0, 6.6)])

    # accelerator_top with the PE grid, instance u_core inside accel_wrapper
    group(f, 15.8, 1.25, 8.9, 8.45, "accelerator_top (mảng systolic)", GREEN)
    gx, gy, s = 17.4, 2.75, 1.35
    top_in = gy + 3 * s + s * 0.75 + 0.6     # y of the b_col input line
    for i in range(4):
        for j in range(4):
            f.box(gx + j * s * 1.15, gy + (3 - i) * s, s * 0.9, s * 0.75, "pe", WHITE, size=8)
    for i in range(4):
        y = gy + (3 - i) * s + s * 0.375
        f.arrow([(gx - 0.7, y), (gx, y)])
        for j in range(3):
            x = gx + j * s * 1.15 + s * 0.9
            f.arrow([(x, y), (x + s * 0.25, y)])
    for j in range(4):
        x = gx + j * s * 1.15 + s * 0.45
        f.arrow([(x, gy + 3 * s + s * 0.75 + 0.6), (x, gy + 3 * s + s * 0.75)])
        for i in range(3):
            y = gy + (3 - i) * s
            f.arrow([(x, y), (x, y - s * 0.25)])
    f.text(gx, top_in + 0.15, "b_col0..3 (8 bit)", size=7.6, va="bottom")
    f.text(16.4, gy + 3 * s + s * 0.375 + 0.2, "a_row0..3", size=7.4, va="bottom")
    f.line([(14.9, 5.55), (16.3, 5.55)])
    f.line([(16.3, gy + 0.375 * s), (16.3, top_in)])
    f.line([(16.3, top_in), (gx + 3 * s * 1.15 + s * 0.45, top_in)])
    for i in range(4):
        f.line([(16.3, gy + (3 - i) * s + s * 0.375), (gx - 0.7, gy + (3 - i) * s + s * 0.375)])
    f.text(15.0, 5.65, "a_feed\nb_feed", size=7.4, va="bottom")
    f.text(20.4, top_in + 0.35, "step_cnt 0..10, busy, done", size=7.8, color=INK)
    f.text(16.0, 2.3, "pe: a × b (8 × 8 bit có dấu), cộng dồn\n20 bit, chuyển a sang phải, b "
           "xuống dưới", size=7.6, va="top")
    f.arrow([(15.8, 1.55), (8.5, 1.55)])
    f.text(9.2, 1.6, "res_out0..3 (hàng chọn bởi row_sel)", size=7.6, va="bottom")
    finish(f, "accel")


FIGS = {"bus": bus, "mem": mem, "accel": accel}

if __name__ == "__main__":
    for n in sys.argv[1:] or FIGS:
        FIGS[n]()
