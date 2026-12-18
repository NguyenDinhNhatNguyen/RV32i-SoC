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


def group(f, x, y, w, h, title, fc):
    """Module outline with its name at the top left, children are drawn inside it."""
    f.ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle="round,pad=0,rounding_size=0.2",
                                  fc=fc, ec=INK2, lw=1.1))
    f.text(x + 0.2, y + h - 0.32, title, size=10.5, color=INK, bold=True)


def finish(f, name):
    path = os.path.join(OUT, "top_%s" % name)
    save(f.fig, path + ".svg")
    # PNG copy for Google Docs, which cannot insert SVG
    f.fig.savefig(path + ".png", format="png", dpi=200, bbox_inches="tight",
                  metadata={"Software": None})
    plt.close(f.fig)


# --------------------------------------------------------------------------------------------
def bus():
    f = Fig(25.0, 12.6)
    f.text(0.2, 12.2, "Mục 3.5: bus hệ thống (sys_bus, apb_bridge)", size=12.5, color=INK,
           bold=True)
    # Masters
    f.box(0.2, 8.3, 3.2, 1.6, "cổng dữ liệu\nLSU", RED, title="rv32_core", size=9)
    f.box(0.2, 4.4, 3.2, 1.6, "cổng master\ntruyền khối", ORANGE, title="dma_apb", size=9)
    f.arrow([(3.4, 9.1), (5.2, 9.1)], both=True)
    f.text(3.5, 9.55, "master 0", size=8)
    f.arrow([(3.4, 5.2), (5.2, 5.2)], both=True)
    f.text(3.5, 5.65, "master 1", size=8)
    f.text(0.2, 3.6, "Mỗi master: m_req_valid, m_req_ready,\nm_addr, m_we, m_be, m_wdata,\n"
           "m_rsp_valid, m_rsp_err.\nm_rsp_rdata dùng chung.", size=7.8, va="top")

    # sys_bus
    group(f, 5.2, 1.0, 6.4, 10.4, "sys_bus (N_MASTER = 2)", PURPLE)
    f.box(5.5, 8.2, 5.8, 2.4, "chọn 1 master mỗi lần\ngiữ lựa chọn khi slave\nchưa nhận (ready = 0)",
          WHITE, title="Trọng tài round-robin", size=8.8)
    f.box(5.5, 5.4, 5.8, 2.3, "addr[31:28]: 0x0 IMEM, 0x1 DMEM\n0x2, 0x3, 0x4 APB\n"
          "còn lại, quá cỡ, boot ROM → lỗi", WHITE, title="Giải mã vùng địa chỉ", size=8.8)
    f.box(5.5, 3.3, 5.8, 1.6, "pend_q: tối đa 1 yêu cầu\nđang chờ phản hồi", WHITE,
          title="Theo dõi phản hồi", size=8.8)
    f.box(5.5, 1.3, 5.8, 1.5, "nhận ngay, chu kỳ sau\nrsp_err = 1, rdata = 0", WHITE,
          title="Error slave", size=8.8)
    f.arrow([(8.4, 8.2), (8.4, 7.7)])
    f.arrow([(8.4, 5.4), (8.4, 4.9)])

    # Slaves
    f.box(13.0, 9.0, 4.2, 1.8, "0x0000_0000, 16 KB\ncổng dữ liệu của IMEM", YELLOW,
          title="imem_port", size=8.8)
    f.box(13.0, 6.5, 4.2, 1.8, "0x1000_0000, 16 KB\nDMEM", GRAY, title="sram_wrap", size=8.8)
    f.arrow([(11.6, 9.9), (13.0, 9.9)], both=True)
    f.arrow([(11.6, 7.4), (13.0, 7.4)], both=True)
    f.arrow([(11.6, 4.2), (13.0, 4.2)], both=True)
    f.text(11.7, 10.35, "imem_req_*", size=7.6)
    f.text(11.7, 7.85, "dmem_req_*", size=7.6)
    f.text(11.7, 4.65, "apb_req_*", size=7.6)
    f.text(11.7, 11.0, "s_addr, s_we, s_be, s_wdata\ndùng chung cho mọi slave", size=7.6,
           va="bottom")

    group(f, 13.0, 1.0, 5.6, 5.0, "apb_bridge (vùng 0x2, 0x3, 0x4)", PURPLE)
    f.box(13.3, 3.5, 5.0, 1.8, "nhận ở t, SETUP ở t+1,\nACCESS tới khi PREADY = 1",
          WHITE, title="FSM IDLE → SETUP → ACCESS", size=8.6)
    f.box(13.3, 1.3, 5.0, 1.8, "khe 4 KB, PADDR = offset[11:0]\nlỗi ngay: khe trống hoặc\n"
          "be ≠ 1111 (APB3 không có PSTRB)", WHITE, title="Giải mã khe", size=8.6)
    f.arrow([(15.8, 3.5), (15.8, 3.1)])

    # APB slots
    x0 = 20.2
    f.arrow([(18.6, 4.2), (x0, 4.2)], both=True)
    f.text(18.7, 4.65, "APB3", size=7.6)
    f.text(18.7, 3.75, "psel[11:0]", size=7.6, va="top")
    slots = [("0", "timer_apb"), ("1", "uart_apb"), ("2", "gpio_apb"), ("3", "spi_apb"),
             ("4", "i2c_apb"), ("5", "pwm_apb"), ("6", "irqc_apb"), ("7", "accel_apb"),
             ("8", "dma_apb"), ("9", "sysctrl_apb"), ("10", "crc32_apb")]
    h, gap, top = 0.72, 0.12, 10.8
    f.line([(x0, top - h / 2), (x0, top - 10 * (h + gap) - h / 2)], lw=2.0)
    for i, (n, name) in enumerate(slots):
        y = top - i * (h + gap) - h
        fc = BLUE if name == "accel_apb" else ORANGE if name == "dma_apb" else GREEN
        f.box(x0 + 0.6, y, 3.6, h, "khe %s  %s" % (n, name), fc, size=8.4)
        f.arrow([(x0, y + h / 2), (x0 + 0.6, y + h / 2)])
    f.text(x0 + 0.6, top - 11 * (h + gap) - 0.1, "khe 11 (smp_apb) chỉ có\nkhi bật lõi thứ hai",
           size=7.6, va="top")
    f.text(13.0, 0.5, "Mỗi truy cập APB không có trạng thái chờ mất 3 chu kỳ. "
           "PSLVERR của slave thành rsp_err.", size=7.8)
    finish(f, "bus")


def macros(f, x, y, label):
    """sram_wrap > sram_array > 4 macros, drawn at (x, y), 6.6 wide and 5.2 high."""
    group(f, x, y, 6.6, 5.2, label, GRAY)
    f.text(x + 0.2, y + 4.4, "valid/ready slave. Đọc, ghi word: 1 chu kỳ.\n"
           "Ghi byte, half: đọc, trộn theo be, ghi (2 chu kỳ).", size=7.8, va="top")
    group(f, x + 0.3, y + 0.3, 6.0, 3.0, "sram_array (BANK_W = 2)", WHITE)
    for i in range(4):
        f.box(x + 0.5 + i * 1.45, y + 0.55, 1.3, 1.5, "sram_2k\nmacro\n4 KB", YELLOW, size=7.8)
    f.text(x + 0.5, y + 2.55, "bit địa chỉ cao chọn macro (chỉ 1 CEN = 0)", size=7.4)


def mem():
    f = Fig(22.0, 11.6)
    f.text(0.2, 11.2, "Mục 3.6: bộ nhớ (imem_port, sram_wrap, sram_array, boot_rom)", size=12.5,
           color=INK, bold=True)
    # imem_port
    group(f, 3.6, 0.6, 9.4, 10.0, "imem_port (IMEM 16 KB và boot ROM)", YELLOW)
    f.box(3.9, 7.3, 8.8, 2.5, "IMEM 0x0000_0000: dùng chung với bus, bus được ưu tiên\n"
          "(if_gnt = 0 khi bus dùng IMEM)\nBoot ROM 0x0001_0000: luôn if_gnt = 1\n"
          "địa chỉ khác: if_err = 1 ở chu kỳ sau", WHITE, title="Giải mã và chia cổng lấy lệnh",
          size=8.6)
    macros(f, 3.9, 1.0, "sram_wrap u_sram")
    f.box(10.8, 1.0, 1.9, 5.2, "1 KB\n256 word\n\nlogic tổng\nhợp, chỉ\ncổng lấy\nlệnh đọc",
          WHITE, title="boot_rom", size=8.6)
    f.arrow([(7.2, 7.3), (7.2, 6.2)], both=True)
    f.text(7.3, 6.75, "cổng f_* (ưu tiên thấp)", size=7.6)
    f.arrow([(11.75, 7.3), (11.75, 6.2)])

    # Ports of imem_port
    f.arrow([(0.2, 9.1), (3.6, 9.1)], both=True)
    f.text(0.2, 9.55, "rv32_core (IF)", size=8.5, color=INK)
    f.text(0.2, 8.65, "if_req, if_addr\nif_gnt, if_rdata, if_err", size=7.6, va="top")
    f.arrow([(0.2, 4.0), (3.9, 4.0)], both=True)
    f.text(0.2, 4.45, "sys_bus (imem_req_*)", size=8.5, color=INK)
    f.text(0.2, 3.55, "ghi chương trình, FENCE.I\nBOOT_LOCK = 1 chặn ghi", size=7.6,
           va="top")

    # DMEM
    group(f, 14.4, 0.6, 7.2, 6.3, "DMEM 16 KB (0x1000_0000)", GRAY)
    macros(f, 14.7, 0.9, "sram_wrap u_dmem")
    f.text(14.6, 7.3, "f_req = 0, Genus bỏ phần cổng f_*", size=7.8)
    f.arrow([(18.0, 9.1), (18.0, 6.9)], both=True)
    f.text(18.1, 9.3, "sys_bus (dmem_req_*)", size=8.5, color=INK)
    f.text(0.2, 0.25, "Mọi lần đọc đồng bộ: dữ liệu ra ở chu kỳ sau. Bộ chọn Q dùng bit "
           "chọn macro đã chốt ở chu kỳ đọc.", size=7.8)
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
