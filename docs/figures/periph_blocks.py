#!/usr/bin/env python3
"""Block diagrams of the DMA and the APB peripherals, one SVG per block: periph_<name>.svg,
plus a PNG copy (periph_<name>.png) for the Google Doc.

Each figure follows rtl/bus/dma_apb.v or rtl/periph/<name>_apb.v with the parameters soc_top
uses by default (GPIO_W = 32, ENABLE_IO_IRQ = 1, one core). Left to right: APB3 port, address
decode, register map, internal bus, main logic, then the pins and the interrupt line.
Coordinates are hand-written, edit them here and rerun:
    python3 docs/figures/periph_blocks.py [dma timer uart ...]
Labels stay in Vietnamese because the figures go into the report. Same style as soc_arch.py.
"""
import os
import sys

from figstyle import INK, INK2, MUTED, plt, save
from matplotlib.patches import FancyBboxPatch

RED, BLUE, ORANGE, GREEN, PURPLE, YELLOW, GRAY = (
    "#fbdcda", "#d8e8fa", "#fce3d3", "#d9f0e5", "#e8dff5", "#fbf0c4", "#ecebe7")
OUT = os.path.dirname(os.path.abspath(__file__))

REG_X, REG_W = 5.7, 4.3          # Register column
BUS_X = 10.5                     # Internal bus between the registers and the logic
LOG_X = 12.5                     # Left edge of the logic column
APB_PINS = "PSEL, PENABLE\nPWRITE\nPADDR[11:0]\nPWDATA[31:0]\nPRDATA[31:0]\nPREADY = 1\nPSLVERR"


class Fig:
    def __init__(self, w, h):
        self.fig, self.ax = plt.subplots(figsize=(w * 0.78, h * 0.78))
        self.ax.set_xlim(0, w)
        self.ax.set_ylim(0, h)
        self.ax.axis("off")

    def box(self, x, y, w, h, text, fc, size=9.5, title=None, align="center"):
        """Rounded box. With a title, the title is bold and the body sits below it."""
        self.ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle="round,pad=0,rounding_size=0.15",
                                         fc=fc, ec=INK2, lw=0.9))
        if title is None:
            self.ax.text(x + w / 2, y + h / 2, text, ha="center", va="center", fontsize=size,
                         color=INK, linespacing=1.3)
            return
        self.ax.text(x + w / 2, y + h - 0.3, title, ha="center", va="center",
                     fontsize=size + 0.5, fontweight="bold", color=INK)
        if align == "left":
            self.ax.text(x + 0.18, y + h - 0.58, text, ha="left", va="top",
                         fontsize=size - 0.8, color=INK, linespacing=1.35)
        else:
            self.ax.text(x + w / 2, y + (h - 0.55) / 2, text, ha="center", va="center",
                         fontsize=size - 0.8, color=INK, linespacing=1.35)

    def line(self, pts, color=INK2, lw=1.0):
        xs, ys = zip(*pts)
        self.ax.plot(xs, ys, color=color, lw=lw, solid_capstyle="round")

    def arrow(self, pts, label=None, at=None, both=False, ha="center"):
        if len(pts) > 2:
            self.line(pts[:-1])
        self.ax.annotate("", pts[-1], pts[-2], arrowprops=dict(
            arrowstyle="<|-|>" if both else "-|>", color=INK2, lw=1.0, shrinkA=0, shrinkB=0,
            mutation_scale=11))
        if label:
            self.ax.text(*at, label, ha=ha, va="bottom", fontsize=7.6, color=INK2,
                         linespacing=1.2)

    def text(self, x, y, s, size=8, ha="left", va="center", color=INK2, bold=False):
        self.ax.text(x, y, s, ha=ha, va=va, fontsize=size, color=color, linespacing=1.3,
                     fontweight="bold" if bold else "normal")

    def frame(self, title, regs, y0, y1, decode, note=None):
        """APB port, decode, register stack between y0 and y1, and the internal bus.

        regs: list of (offset, name, access, note). Returns the register y centers.
        """
        self.text(0.2, y1 + 0.85, title, size=12.5, color=INK, bold=True, va="bottom")
        mid = (y0 + y1) / 2
        self.box(0.2, mid - 1.6, 2.6, 3.2, APB_PINS, PURPLE, title="Cổng APB3", align="left")
        self.arrow([(2.8, mid), (3.4, mid)], both=True)
        self.box(3.4, y0, 1.75, y1 - y0, decode, PURPLE, size=8.3)
        n = len(regs)
        gap = 0.12
        h = (y1 - y0 - gap * (n - 1)) / n
        ys = []
        for i, (off, name, acc, sub) in enumerate(regs):
            yb = y1 - (i + 1) * h - i * gap
            yc = yb + h / 2
            self.ax.add_patch(FancyBboxPatch((REG_X, yb), REG_W, h,
                                             boxstyle="round,pad=0,rounding_size=0.08",
                                             fc=YELLOW, ec=INK2, lw=0.8))
            up = 0.13 if sub else 0
            self.ax.text(REG_X + 0.12, yc + up, off, ha="left", va="center", fontsize=8,
                         color=INK2, family="DejaVu Sans Mono")
            self.ax.text(REG_X + 0.85, yc + up, name, ha="left", va="center", fontsize=8.8,
                         color=INK, fontweight="bold")
            self.ax.text(REG_X + REG_W - 0.1, yc + up, acc, ha="right", va="center",
                         fontsize=7.6, color=INK2)
            if sub:
                self.ax.text(REG_X + 0.85, yc - 0.17, sub, ha="left", va="center",
                             fontsize=7.2, color=INK2)
            ys.append(yc)
            self.line([(5.15, yc), (REG_X, yc)], color=MUTED, lw=0.6)
            self.line([(REG_X + REG_W, yc), (BUS_X, yc)], lw=0.8)
        self.text(REG_X + REG_W / 2, y1 + 0.22, "Thanh ghi: offset, tên, quyền truy cập",
                  size=7.8, ha="center", va="bottom")
        if note:
            self.text(REG_X, y0 - 0.25, note, size=7.6, va="top")
        self.bus_lo, self.bus_hi = min(ys), max(ys)
        return ys

    def link(self, y, label=None, both=True, x_to=LOG_X):
        """Arrow from the internal bus to a logic block at height y, label above it."""
        self.bus_lo, self.bus_hi = min(self.bus_lo, y), max(self.bus_hi, y)
        self.arrow([(BUS_X, y), (x_to, y)], label, (BUS_X + 0.1, y + 0.05), both=both,
                   ha="left")

    def back(self, y, label=None):
        """Arrow from a logic block back to the internal bus (read data), label above it."""
        self.bus_lo, self.bus_hi = min(self.bus_lo, y), max(self.bus_hi, y)
        self.arrow([(LOG_X, y), (BUS_X, y)], label, (BUS_X + 0.1, y + 0.05), ha="left")

    def pin(self, x, y, name, out=True, length=1.0, size=8.5, both=False):
        """Pin or top-level signal leaving (out) or entering (in) the block edge at x."""
        pts = [(x, y), (x + length, y)] if out else [(x + length, y), (x, y)]
        self.arrow(pts, both=both)
        self.text(x + length + 0.1, y, name, size=size, color=INK)

    def save(self, name):
        self.line([(BUS_X, self.bus_lo), (BUS_X, self.bus_hi)], lw=2.2)
        path = os.path.join(OUT, "periph_%s" % name)
        save(self.fig, path + ".svg")
        # PNG copy for Google Docs, which cannot insert SVG
        self.fig.savefig(path + ".png", format="png", dpi=200, bbox_inches="tight",
                         metadata={"Software": None})
        plt.close(self.fig)


def decode(rows, extra=""):
    return ("Giải mã\nđịa chỉ\n\nPADDR[11:2]\n0x00–0x%02X\n\nPSLVERR khi\noffset ngoài\n"
            "dải hoặc\nPADDR[1:0] ≠ 0%s" % (rows * 4 - 4, extra))


# --------------------------------------------------------------------------------------------
def dma():
    # Narrow canvas: the figure is printed at page width, so 11 pt here is about 7.5 pt on paper
    f = Fig(12.0, 11.2)
    regs = [("0x00", "SRC", "RW", "địa chỉ nguồn, bit 1:0 đọc 0"),
            ("0x04", "DST", "RW", "địa chỉ đích, bit 1:0 đọc 0"),
            ("0x08", "LEN", "RW", "số word [15:0]"),
            ("0x0C", "CTRL", "W / R", "W: bit0 START, bit1 IRQ_EN"),
            ("0x10", "STATUS", "R / W1C", "bit0 BUSY, bit1 DONE, bit2 ERR")]
    f.box(0.1, 7.3, 2.6, 3.2, APB_PINS, PURPLE, title="Cổng APB3", size=12, align="left")
    f.arrow([(2.7, 8.9), (3.3, 8.9)], both=True)
    f.box(3.3, 6.8, 2.3, 4.2, decode(5), PURPLE, size=11)
    for i, (off, name, acc, sub) in enumerate(regs):
        y = 11.0 - (i + 1) * 0.84 + 0.1
        f.box(6.1, y, 5.8, 0.74, "", YELLOW)
        f.text(6.25, y + 0.52, off, size=11)
        f.text(7.1, y + 0.52, name, size=12, color=INK, bold=True)
        f.text(11.75, y + 0.52, acc, size=11, ha="right")
        f.text(7.1, y + 0.2, sub, size=11)
        f.line([(5.6, y + 0.37), (6.1, y + 0.37)])

    # Internal bus between the registers and the logic
    f.line([(0.9, 6.3), (10.2, 6.3)], lw=2.2)
    f.line([(9.0, 6.9), (9.0, 6.3)])
    f.arrow([(0.9, 6.3), (0.9, 5.2)], both=True)
    f.text(1.05, 5.75, "START, BUSY,\nDONE, ERR", size=11)
    f.arrow([(5.2, 6.3), (5.2, 5.2)])
    f.text(5.35, 5.75, "SRC, DST, LEN", size=11)
    f.arrow([(10.2, 6.3), (10.2, 5.2)])
    f.text(10.35, 5.75, "IRQ_EN,\nDONE", size=11)

    f.box(0.1, 3.0, 4.1, 2.2, "IDLE → RD → RD_W →\nWR → WR_W\nWR_W → RD_W (word tiếp)\n"
          "hoặc IDLE (hết LEN, lỗi bus)", ORANGE, title="FSM truyền", size=11.6)
    f.box(4.7, 3.4, 3.7, 1.8, "cur_src, cur_dst:\n+4 sau mỗi word\ncnt: −1 sau mỗi word",
          ORANGE, title="Địa chỉ và bộ đếm", size=12)
    f.box(8.9, 4.1, 3.0, 1.1, "irq = DONE & IRQ_EN\n(1 flop)", ORANGE, size=11)
    f.arrow([(10.2, 4.1), (10.2, 3.6)])
    f.text(10.2, 3.4, "irq → IRQC bit 4", size=11.5, color=INK, ha="center")
    f.arrow([(4.2, 4.3), (4.7, 4.3)], both=True)
    f.box(8.9, 2.2, 3.0, 0.9, "buf_q[31:0]\nword vừa đọc", ORANGE, size=11)

    f.arrow([(2.1, 3.0), (2.1, 1.7)], both=True)
    f.arrow([(6.5, 3.4), (6.5, 1.7)])
    f.arrow([(10.2, 2.2), (10.2, 1.7)], both=True)
    f.box(0.1, 0.3, 11.8, 1.4, "m_req_valid, m_req_ready, m_addr[31:0], m_we, m_be = 1111, "
          "m_wdata[31:0]\nm_rsp_valid, m_rsp_rdata[31:0], m_rsp_err. "
          "1 yêu cầu mỗi lần, mỗi word đọc rồi ghi", PURPLE,
          title="Cổng master, nối sys_bus master 1", size=11.6)
    f.text(0.1, 0.1, "Ghi SRC, DST, LEN, CTRL khi BUSY = 1 bị bỏ qua.\n"
           "START xoá DONE và ERR. LEN = 0 đặt DONE ngay.", size=10.8, va="top")
    path = os.path.join(OUT, "periph_dma")
    save(f.fig, path + ".svg")
    f.fig.savefig(path + ".png", format="png", dpi=200, bbox_inches="tight",
                  metadata={"Software": None})
    plt.close(f.fig)


def timer():
    f = Fig(19.9, 8.6)
    regs = [("0x00", "MTIME_LO", "RW", "reset 0"),
            ("0x04", "MTIME_HI", "RW", "reset 0"),
            ("0x08", "MTIMECMP_LO", "RW", "reset 0xFFFF_FFFF"),
            ("0x0C", "MTIMECMP_HI", "RW", "reset 0xFFFF_FFFF"),
            ("0x10", "MSIP", "RW", "bit0, reset 0")]
    f.frame("timer_apb: khe APB 0 (kiểu CLINT, N_HART = 1)", regs, 1.6, 7.2, decode(5),
            note="0x14–0x1C (MTIMECMP1, MSIP1) chỉ có khi N_HART = 2.")
    lw = 3.6
    f.box(LOG_X, 5.0, lw, 2.2, "mtime_lo: +1 mỗi chu kỳ\nmtime_hi: +1 khi mtime_lo tràn",
          ORANGE, title="Bộ đếm mtime 64 bit")
    f.box(LOG_X, 2.7, lw, 1.8, "mtime ≥ mtimecmp\n(1 flop, trễ 1 chu kỳ)", ORANGE,
          title="So sánh 64 bit")
    f.box(LOG_X, 1.3, lw, 0.9, "msip (1 flop)", ORANGE, size=8.8)
    f.link(6.1, "MTIME")
    f.link(3.6, "MTIMECMP")
    f.link(1.75, "MSIP")
    f.arrow([(LOG_X + 1.8, 5.0), (LOG_X + 1.8, 4.5)], "mtime", (LOG_X + 1.9, 4.6), ha="left")
    x = LOG_X + lw
    f.pin(x, 6.1, "mtime_o[63:0] → lõi (CSR time)", length=0.9)
    f.pin(x, 3.6, "irq_timer → lõi", length=0.9)
    f.pin(x, 1.75, "irq_software → lõi", length=0.9)
    f.text(x + 0.1, 0.8, "Hai ngắt nối thẳng vào lõi, không qua IRQC.", size=7.6)
    f.save("timer")


def uart():
    f = Fig(22.9, 9.4)
    regs = [("0x00", "DATA", "W / R", "W: vào TX FIFO, R: lấy từ RX FIFO"),
            ("0x04", "STATUS", "R / W1C", "TXF TXE TXB RXF RXNE OVR FE TXOVF"),
            ("0x08", "CTRL", "RW", "TXEN RXEN TXIE RXIE ERRIE, reset 0x03"),
            ("0x0C", "BAUDDIV", "RW", "DIV[15:0], reset 27")]
    f.frame("uart_apb: khe APB 1 (UART 8N1)", regs, 1.7, 8.0, decode(4),
            note="baud = f_clk / (16 × DIV).\nSTATUS: ghi 1 xoá OVR, FE, TXOVF.\n"
                 "Ghi DATA khi TX FIFO đầy: bỏ byte, đặt TXOVF.")
    f.box(LOG_X, 6.9, 2.6, 1.1, "Bộ tạo baud\ntick = 16 × baud", ORANGE, size=8.6)
    f.box(LOG_X, 4.9, 2.6, 1.3, "TX FIFO\n8 × 8 bit", ORANGE, size=8.8)
    f.box(LOG_X + 3.2, 4.9, 2.8, 1.3, "Bộ phát\ndịch 8N1, LSB trước", ORANGE, size=8.6)
    f.box(LOG_X, 2.5, 2.6, 1.3, "RX FIFO\n8 × 8 bit", ORANGE, size=8.8)
    f.box(LOG_X + 3.2, 2.5, 2.8, 1.3, "Bộ thu\nlấy mẫu 16×, giữa bit", ORANGE, size=8.6)
    f.box(LOG_X + 6.6, 2.65, 1.5, 1.0, "Đồng bộ\n2 flop", ORANGE, size=8.4)
    f.box(LOG_X, 0.5, 6.0, 1.2, "irq = TXIE & TXE | RXIE & RXNE\n| ERRIE & (OVR | FE | TXOVF)"
          "   (1 flop)", ORANGE, size=8.4)
    f.link(7.45, "BAUDDIV\nTXEN, RXEN", both=False)
    f.link(5.55, "DATA (ghi)", both=False)
    f.back(3.15, "DATA (đọc)")
    f.link(1.1, "CTRL, STATUS", both=False)
    f.arrow([(LOG_X + 2.6, 5.55), (LOG_X + 3.2, 5.55)])
    f.arrow([(LOG_X + 3.2, 3.15), (LOG_X + 2.6, 3.15)])
    f.arrow([(LOG_X + 6.6, 3.15), (LOG_X + 6.0, 3.15)])
    f.arrow([(LOG_X + 2.6, 7.45), (LOG_X + 4.6, 7.45), (LOG_X + 4.6, 6.2)], "tick",
            (LOG_X + 2.75, 7.5), ha="left")
    f.arrow([(LOG_X + 2.9, 7.45), (LOG_X + 2.9, 4.4), (LOG_X + 4.6, 4.4), (LOG_X + 4.6, 3.8)])
    f.pin(LOG_X + 6.0, 5.55, "uart_txd", length=2.6)
    f.pin(LOG_X + 8.1, 3.15, "uart_rxd", out=False, length=0.9)
    f.pin(LOG_X + 6.0, 1.1, "irq → IRQC bit 0", length=1.0)
    f.save("uart")


def gpio():
    f = Fig(20.1, 8.8)
    regs = [("0x00", "DATA_OUT", "RW", "giá trị đưa ra chân, reset 0"),
            ("0x04", "DATA_IN", "RO", "giá trị chân sau đồng bộ"),
            ("0x08", "DIR", "RW", "1 = ra, 0 = vào, reset 0"),
            ("0x0C", "IRQ_EN", "RW", "bit i cho phép ngắt chân i"),
            ("0x10", "IRQ_STATUS", "R / W1C", "đặt bởi sườn lên của chân")]
    f.frame("gpio_apb: khe APB 2 (W = 32, ENABLE_IRQ = 1)", regs, 1.6, 7.4,
            decode(5, "\nhoặc ghi\nDATA_IN"),
            note="Không có tri-state bên trong. Pad nằm ở mức chip.")
    lw = 3.4
    f.box(LOG_X, 6.3, lw, 1.1, "gpio_o = DATA_OUT\ngpio_oe = DIR", ORANGE, size=8.8)
    f.box(LOG_X, 4.2, lw, 1.3, "Đồng bộ 2 flop\n32 bit", ORANGE, size=8.8)
    f.box(LOG_X, 2.5, lw, 1.2, "Bắt sườn lên\nin_s2 & ~in_s3", ORANGE, size=8.8)
    f.box(LOG_X, 0.6, lw, 1.2, "irq = |(IRQ_STATUS & IRQ_EN)\n(mức, không qua flop)", ORANGE,
          size=8.3)
    f.link(6.85, "DATA_OUT, DIR", both=False)
    f.back(4.85, "DATA_IN")
    f.link(3.1, "IRQ_STATUS (W1C)", both=True)
    f.link(1.2, "IRQ_EN", both=False)
    f.arrow([(LOG_X + 1.7, 4.2), (LOG_X + 1.7, 3.7)])
    x = LOG_X + lw
    f.pin(x, 7.05, "gpio_o[31:0]", length=1.0)
    f.pin(x, 6.65, "gpio_oe[31:0]", length=1.0)
    f.pin(x, 4.85, "gpio_i[31:0]", out=False, length=1.0)
    f.pin(x, 1.2, "irq → IRQC bit 2", length=1.0)
    f.save("gpio")


def spi():
    f = Fig(20.1, 8.2)
    regs = [("0x00", "DATA", "W / R", "W: byte gửi và bắt đầu, R: byte nhận"),
            ("0x04", "STATUS", "R / W1C", "bit0 BUSY, bit1 DONE (W1C)"),
            ("0x08", "CTRL", "RW", "bit 0–3: CS_N CPOL CPHA IE, [15:8] DIV")]
    f.frame("spi_apb: khe APB 3 (SPI master, 8 bit, MSB trước)", regs, 1.6, 6.8, decode(3),
            note="Ghi DATA khi BUSY = 1 bị bỏ qua.\nCS_N do phần mềm điều khiển.")
    lw = 3.6
    f.box(LOG_X, 5.2, lw, 1.6, "clk_cnt 8 bit nạp DIV\nsclk đảo mỗi DIV + 1 chu kỳ", ORANGE,
          title="Chia xung")
    f.box(LOG_X, 2.7, lw, 2.0, "bit_cnt, phase, busy\nCPHA chọn sườn lấy mẫu\n"
          "tx_data → mosi, miso → rx_data", ORANGE, title="FSM dịch 8 bit")
    f.box(LOG_X, 0.6, lw, 1.3, "DONE: đặt khi xong byte\nirq = DONE & IE", ORANGE, size=8.6)
    f.link(6.0, "DIV, CPOL", both=False)
    f.link(3.7, "DATA, CPHA, BUSY")
    f.link(1.25, "IE, DONE")
    f.arrow([(LOG_X + 1.8, 5.2), (LOG_X + 1.8, 4.7)])
    f.arrow([(LOG_X + 1.8, 2.7), (LOG_X + 1.8, 1.9)], "xong byte", (LOG_X + 1.9, 2.2), ha="left")
    x = LOG_X + lw
    f.pin(x, 6.0, "sclk", length=1.0)
    f.pin(x, 4.1, "mosi", length=1.0)
    f.pin(x, 3.3, "miso", out=False, length=1.0)
    f.pin(x, 5.45, "cs_n = CTRL bit0", length=1.0)
    f.pin(x, 1.25, "irq → IRQC bit 3", length=1.0)
    f.save("spi")


def i2c():
    f = Fig(20.5, 8.6)
    regs = [("0x00", "DATA", "W / R", "W: byte gửi [7:0], R: byte nhận"),
            ("0x04", "CMD / STATUS", "W / R", "W: START STOP READ WRITE ACK"),
            ("0x08", "CTRL", "RW", "DIV[15:0]")]
    f.frame("i2c_apb: khe APB 4 (I2C master, open drain)", regs, 1.6, 7.2, decode(3),
            note="0x04 đọc: bit0 BUSY, bit1 ACK_IN.\nGhi DATA, CTRL khi BUSY = 1 bị bỏ qua.")
    lw = 4.0
    f.box(LOG_X, 5.6, lw, 1.6, "clk_cnt 16 bit nạp DIV\n4 pha (tick_cnt) cho mỗi bit", ORANGE,
          title="Chia xung")
    f.box(LOG_X, 2.7, lw, 2.4, "IDLE, START, WRITE, READ,\nACK_W, ACK_R, STOP\n"
          "tx_data, rx_data, bit_cnt, ack_in", ORANGE, title="FSM 7 trạng thái")
    f.box(LOG_X, 0.6, lw, 1.5, "scl_oe = ~scl_reg\nsda_oe = ~sda_reg\nscl_o = sda_o = 0",
          ORANGE, title="Ngõ ra open drain", size=8.8)
    f.link(6.4, "DIV", both=False)
    f.link(3.9, "CMD, DATA\nBUSY, ACK_IN")
    f.arrow([(LOG_X + 2.0, 5.6), (LOG_X + 2.0, 5.1)])
    f.arrow([(LOG_X + 2.0, 2.7), (LOG_X + 2.0, 2.1)], "scl_reg, sda_reg", (LOG_X + 2.1, 2.25),
            ha="left")
    x = LOG_X + lw
    f.pin(x, 1.6, "i2c_scl_oe", length=1.0)
    f.pin(x, 1.0, "i2c_sda_oe", length=1.0)
    f.pin(x, 3.6, "i2c_sda_i", out=False, length=1.0)
    f.pin(x, 4.4, "i2c_scl_i (không dùng)", out=False, length=1.0)
    f.text(x + 0.1, 6.4, "Không có ngắt, phần mềm hỏi BUSY.\nKhông hỗ trợ clock stretching.",
           size=7.8)
    f.save("i2c")


def pwm():
    f = Fig(18.9, 7.0)
    regs = [("0x00", "PERIOD", "RW", "chu kỳ, 32 bit"),
            ("0x04", "DUTY", "RW", "số chu kỳ mức 1, 32 bit"),
            ("0x08", "ENABLE", "RW", "bit0")]
    f.frame("pwm_apb: khe APB 5 (1 kênh)", regs, 1.4, 5.6, decode(3))
    lw = 3.6
    f.box(LOG_X, 3.9, lw, 1.7, "đếm 0 … PERIOD − 1\nchạy khi ENABLE = 1\nvà PERIOD > 0",
          ORANGE, title="Bộ đếm 32 bit")
    f.box(LOG_X, 1.4, lw, 1.7, "pwm = (counter < DUTY)\n(1 flop)", ORANGE, title="So sánh")
    f.link(4.75, "PERIOD, ENABLE", both=False)
    f.link(2.25, "DUTY", both=False)
    f.arrow([(LOG_X + 1.8, 3.9), (LOG_X + 1.8, 3.1)], "counter", (LOG_X + 1.9, 3.3), ha="left")
    x = LOG_X + lw
    f.pin(x, 2.25, "pwm_out", length=1.0)
    f.text(x + 0.1, 4.75, "Không có ngắt.", size=7.8)
    f.save("pwm")


def irqc():
    f = Fig(18.9, 6.6)
    regs = [("0x00", "PENDING", "RO", "bit i = mức hiện tại của irq_src[i]"),
            ("0x04", "ENABLE", "RW", "bit i cho phép nguồn i, reset 0")]
    f.frame("irqc_apb: khe APB 6 (N = 7 nguồn)", regs, 1.6, 4.8,
            decode(2, "\nhoặc ghi\nPENDING"),
            note="Ngắt mức, không có W1C.\nPhần mềm xoá ngắt tại ngoại vi nguồn.")
    lw = 3.4
    f.box(LOG_X, 1.6, lw, 3.2, "PENDING & ENABLE\ntừng bit\n\nOR 7 bit\n\n1 flop", ORANGE,
          title="Gộp ngắt")
    f.back(4.0, "PENDING")
    f.link(2.4, "ENABLE", both=False)
    x = LOG_X + lw
    f.pin(x, 3.2, "irq → lõi (irq_external_i)", length=1.0)
    f.arrow([(LOG_X + 1.7, 0.45), (LOG_X + 1.7, 1.6)])
    f.text(LOG_X + 1.9, 0.75, "irq_src[6:0]: 0 UART, 1 Accel, 2 GPIO, 3 SPI,\n"
           "4 DMA, 5 WDT (SYSCTRL), 6 mailbox 1", size=7.8, color=INK)
    f.save("irqc")


def crc32():
    f = Fig(18.5, 7.0)
    regs = [("0x00", "CTRL", "WO", "bit0 = 1: khởi động lại CRC"),
            ("0x04", "DATA_W", "WO", "thêm 4 byte, byte [7:0] trước"),
            ("0x08", "DATA_B", "WO", "thêm byte [7:0]"),
            ("0x0C", "RESULT", "RO", "CRC của các byte đã thêm")]
    f.frame("crc32_apb: khe APB 10 (CRC-32 như zlib)", regs, 1.4, 5.6,
            decode(4, "\nhoặc ghi\nRESULT"),
            note="Thanh ghi chỉ ghi đọc ra 0. Mỗi lần ghi xong trong 1 chu kỳ.")
    lw = 3.8
    f.box(LOG_X, 3.6, lw, 2.0, "đa thức đảo 0xEDB88320\n1 byte hoặc 4 byte mỗi chu kỳ\n"
          "(cây XOR)", ORANGE, title="Cập nhật tổ hợp")
    f.box(LOG_X, 1.4, lw, 1.6, "state[31:0]\nreset và khởi động lại: 0xFFFF_FFFF", ORANGE,
          title="Thanh ghi CRC", size=8.8)
    f.link(4.6, "CTRL, DATA_W\nDATA_B", both=False)
    f.back(1.9, "RESULT = ~state")
    f.arrow([(LOG_X + 1.4, 3.6), (LOG_X + 1.4, 3.0)])
    f.arrow([(LOG_X + 2.4, 3.0), (LOG_X + 2.4, 3.6)])
    f.text(LOG_X + lw + 0.2, 3.3, "Không có chân ra\nvà không có ngắt.", size=7.8)
    f.save("crc32")


def sysctrl():
    f = Fig(22.5, 11.4)
    regs = [("0x00", "SOC_ID", "RO", "0x0036_0200"),
            ("0x04", "RESET_CAUSE", "R / W1C", "bit0 PIN, bit1 WDT (miền POR)"),
            ("0x08", "BOOT_LOCK", "R / W1S", "bit0 LOCK, giữ tới reset"),
            ("0x0C", "WDT_CTRL", "RW", "bit0 EN, bit1 IRQ_EN, bit2 RST_EN"),
            ("0x10", "WDT_LOAD", "RW", "giá trị nạp, reset 0xFFFF_FFFF"),
            ("0x14", "WDT_KICK", "W", "ghi 0x5A5A_A5A5 để nạp lại"),
            ("0x18", "WDT_COUNT", "RO", "bộ đếm lùi"),
            ("0x1C", "WDT_STATUS", "R / W1C", "bit0 TIMEOUT"),
            ("0x20", "CORE1_CTRL", "RW", "bit0 RUN")]
    f.frame("sysctrl_apb: khe APB 9 (điều khiển hệ thống, watchdog)", regs, 1.6, 10.0,
            decode(9, "\nhoặc ghi\nSOC_ID,\nWDT_COUNT"))
    lw = 4.2
    f.box(LOG_X, 7.3, lw, 2.4, "−1 mỗi chu kỳ khi EN = 1\nnạp WDT_LOAD khi: EN 0 → 1,\n"
          "KICK đúng khoá, hoặc về 0", ORANGE, title="Bộ đếm watchdog 32 bit")
    f.box(LOG_X, 4.6, lw, 2.2, "về 0 lần 1: đặt TIMEOUT\nvề 0 lần 2 và RST_EN = 1:\n"
          "yêu cầu reset", ORANGE, title="Hai tầng watchdog")
    f.box(LOG_X, 1.6, lw, 2.5, "giữ wdt_rst_n = 0 trong\nRST_CYCLES = 8 chu kỳ\n"
          "ghi RESET_CAUSE", RED, title="Xung reset (miền POR)")
    f.link(8.5, "EN, LOAD, KICK\nWDT_COUNT")
    f.link(5.7, "RST_EN, IRQ_EN\nTIMEOUT")
    f.link(2.6, "RESET_CAUSE")
    f.arrow([(LOG_X + 2.1, 7.3), (LOG_X + 2.1, 6.8)], "về 0", (LOG_X + 2.2, 6.9), ha="left")
    f.arrow([(LOG_X + 2.1, 4.6), (LOG_X + 2.1, 4.1)], "fire", (LOG_X + 2.2, 4.2), ha="left")
    x = LOG_X + lw
    f.pin(x, 5.7, "irq = TIMEOUT & IRQ_EN → IRQC bit 5", length=1.0)
    f.pin(x, 3.2, "wdt_rst_n → AND với rst_n,\nvào reset_sync", length=1.0)
    f.pin(x, 2.2, "POR_RESETn (chỉ reset từ chân)", out=False, length=1.0)
    f.bus_lo = 0.4                  # BOOT_LOCK and CORE1_CTRL leave from the bus
    f.pin(BUS_X, 0.95, "boot_lock → chặn ghi IMEM (imem_port)", length=LOG_X + lw - BUS_X + 1.0)
    f.pin(BUS_X, 0.4, "core1_run → nhả reset lõi 2", length=LOG_X + lw - BUS_X + 1.0)
    f.save("sysctrl")


FIGS = {"dma": dma, "timer": timer, "uart": uart, "gpio": gpio, "spi": spi, "i2c": i2c,
        "pwm": pwm, "irqc": irqc, "crc32": crc32, "sysctrl": sysctrl}

if __name__ == "__main__":
    for n in sys.argv[1:] or FIGS:
        FIGS[n]()
