#!/usr/bin/env python3
"""Waveform figures of accel_wave_test, drawn from the VCD files that run_edge.sh writes.

    python3 wave_fig.py <base wave.vcd> <variant wave.vcd> <output directory>

accel_run.png: one run with interrupt, and a write to A_BUF while BUSY (submitted RTL).
accel_pslverr.png: PSLVERR on undefined offsets, submitted RTL and experimental patch.
Labels are in Vietnamese because the figures go into the report.
"""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../../../docs/figures"))
from figstyle import GRID, INK, INK2, S1, S2, plt  # noqa: E402

CLK = 10000     # Clock period in ps


def read_vcd(path):
    """{signal name: [(time, value string)]} with the first signal of each name."""
    ids, sig, scope, t = {}, {}, [], 0
    for line in open(path):
        w = line.split()
        if not w:
            continue
        if w[0] == "$scope":
            scope.append(w[2])
        elif w[0] == "$upscope":
            scope.pop()
        elif w[0] == "$var":
            name = ("u_wrap." if "u_wrap" in scope else "") + w[4]
            if w[2] == "1" and w[5].startswith("["):    # Questa splits vector nets into bits
                name += w[5]
            ids.setdefault(w[3], []).append(name)
            sig.setdefault(name, [])
        elif line[0] == "#":
            t = int(line[1:])
        elif line[0] in "01xzXZ" and line[1:].strip() in ids:
            for n in ids[line[1:].strip()]:
                sig[n].append((t, line[0].lower()))
        elif line[0] in "bB" and len(w) == 2 and w[1] in ids:
            for n in ids[w[1]]:
                sig[n].append((t, w[0][1:].lower()))
    for vec, width in (("paddr", 12), ("pwdata", 32), ("prdata", 32)):
        bits = [sig["%s[%d]" % (vec, i)] for i in reversed(range(width))]
        times = sorted({t for b in bits for t, _ in b})
        sig[vec] = [(t, "".join(value(b, t) or "x" for b in bits)) for t in times]
    return sig


def value(tr, t):
    v = None
    for tt, x in tr:
        if tt > t:
            break
        v = x
    return v


def segments(tr, t0, t1):
    """[(start, end, value)] inside the window, equal neighbours joined."""
    cut = [t0] + [t for t, _ in tr if t0 < t < t1] + [t1]
    out = []
    for a, b in zip(cut, cut[1:]):
        v = value(tr, a)
        if a == b:
            continue
        if out and out[-1][2] == v:
            out[-1] = (out[-1][0], b, v)
        else:
            out.append((a, b, v))
    return out


def rising(tr, v="1"):
    return [t for t, x in tr if x == v and t > 0]


def draw(ax, rows, t0, t1, title):
    """rows: (label, trace, kind, formatter), kind is bit or bus, colour per row."""
    n = len(rows)
    edge = 5000
    while edge < t1:
        if edge >= t0:
            ax.axvline((edge - t0) / CLK, color=GRID, lw=0.7, zorder=0)
        edge += CLK
    for i, (label, tr, kind, fmt, col) in enumerate(rows):
        y = n - 1 - i
        ax.text(-0.25, y + 0.3, label, ha="right", va="center", fontsize=10, color=INK)
        prev = None
        for a, b, v in segments(tr, t0, t1):
            xa, xb = (a - t0) / CLK, (b - t0) / CLK
            if kind == "bit":
                lv = y + (0.62 if v == "1" else 0.0)
                if prev is not None:
                    ax.plot([xa, xa], [prev, lv], color=col, lw=1.5)
                ax.plot([xa, xb], [lv, lv], color=col, lw=1.5)
                if v == "1":
                    ax.fill_between([xa, xb], y, lv, color=col, alpha=0.12, lw=0)
                prev = lv
            else:
                txt = fmt(v)
                k = min(0.1, (xb - xa) / 2)
                ax.fill([xa, xa + k, xb - k, xb, xb - k, xa + k],
                        [y + .31, y + .62, y + .62, y + .31, y, y],
                        fc="white" if txt else "#f3f2ee", ec=col, lw=1.1)
                if txt:
                    ax.text((xa + xb) / 2, y + 0.3, txt, ha="center", va="center", fontsize=8.2,
                            color=INK)
    ax.set_xlim(0, (t1 - t0) / CLK)
    ax.set_ylim(-0.25, n - 0.1)
    ax.set_yticks([])
    ax.spines["left"].set_visible(False)
    ax.set_title(title, loc="left", fontsize=11, color=INK, fontweight="bold")
    ax.set_xlabel("Chu kỳ clock (10 ns)", color=INK2)


def apb_rows(s):
    def gated(name):
        """Bus shown only while psel is high."""
        ts = sorted({t for t, _ in s[name]} | {t for t, _ in s["psel"]})
        return [(t, value(s[name], t) if value(s["psel"], t) == "1" else None) for t in ts]

    def data():
        ts = sorted({t for n in ("pwdata", "prdata", "pwrite", "psel", "penable") for t, _ in s[n]})
        out = []
        for t in ts:
            if value(s["psel"], t) != "1":
                out.append((t, None))
            elif value(s["pwrite"], t) == "1":
                out.append((t, "W" + value(s["pwdata"], t)))
            elif value(s["penable"], t) == "1":
                out.append((t, "R" + value(s["prdata"], t)))
            else:
                out.append((t, None))
        return out

    def hx(v):
        return "" if v is None else "%03X" % int(v, 2)

    def dat(v):
        return "" if v is None else "%X" % int(v[1:], 2)
    return [("pclk", s["pclk"], "bit", None, INK2), ("psel", s["psel"], "bit", None, S1),
            ("penable", s["penable"], "bit", None, S1), ("pwrite", s["pwrite"], "bit", None, S1),
            ("paddr (hex)", gated("paddr"), "bus", hx, S1),
            ("pwdata / prdata (hex)", data(), "bus", dat, S1)]


def finish(fig, path):
    fig.savefig(path, format="png", dpi=200, bbox_inches="tight", metadata={"Software": None})
    print("Wrote", path)


def xfers(s):
    """Start time and address of every transfer."""
    return [(t, int(value(s["paddr"], t), 2)) for t in rising(s["psel"])]


def main():
    base, var, out = read_vcd(sys.argv[1]), read_vcd(sys.argv[2]), sys.argv[3]
    os.makedirs(out, exist_ok=True)
    names = {"0": "IDLE", "1": "CLR", "10": "RUN"}

    tr = xfers(base)
    start = next(t for t, a in tr if a == 0x000)
    last = [t for t, a in tr if a == 0x004][-1]
    rows = apb_rows(base) + [
        ("state", base["u_wrap.state"], "bus", lambda v: names.get(v.lstrip("0") or "0", v), S2),
        ("busy", base["u_wrap.busy"], "bit", None, S2),
        ("done", base["u_wrap.done"], "bit", None, S2), ("irq", base["irq"], "bit", None, S2)]
    fig, ax = plt.subplots(figsize=(11, 4.6))
    draw(ax, rows, start - CLK, last + 4 * CLK,
         "Một lần tính có ngắt, ghi A_BUF khi BUSY bị bỏ qua (RTL bản nộp)")
    finish(fig, os.path.join(out, "accel_run.png"))

    fig, axs = plt.subplots(2, 1, figsize=(11, 6.6))
    for ax, s, name in ((axs[0], base, "RTL bản nộp: đọc 0x110 và ghi 0x210 không báo lỗi"),
                        (axs[1], var, "Bản vá thử nghiệm: cả hai trả PSLVERR")):
        tr = xfers(s)
        t0 = next(t for t, a in tr if a == 0x110)
        t1 = next(t for t, a in tr if a == 0x210)
        draw(ax, apb_rows(s) + [("pready", s["pready"], "bit", None, S1),
                                ("pslverr", s["pslverr"], "bit", None, S2)],
             t0 - CLK, t1 + 4 * CLK, name)
    fig.tight_layout(h_pad=2)
    finish(fig, os.path.join(out, "accel_pslverr.png"))


if __name__ == "__main__":
    main()
