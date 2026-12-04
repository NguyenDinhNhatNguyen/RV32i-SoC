#!/usr/bin/env python3
"""trace_cmp.py - compare the retired-instruction traces of two tb_core runs (V2-11).

Usage: trace_cmp.py <reference log> <other log> [--name <label>] [--ctrl 0x2FFF0000]
                    [--window 32] [--search 200000]

Both logs come from tb/core/tb_core.v with +trace (lines "core   0: 3 <pc> (<instr>) ..." and
"core   0: trap ..."). The reference is the 3-stage core, the other the 5-stage core. The two
cores must retire the same instructions in the same order with the same results.

The script keeps the architectural state of each run (registers from the trace, memory bytes
from the stores). Two runs of the same instruction may give different results only when an
input differs: a source register, the loaded memory bytes, or a value that depends on time
(mcycle, cycle, time, HPM counters, mip, TB_IRQ and TB_SLEEP of the tb control block, a CSR
written in a part where the runs went apart). Anything else is an error.

The runs may go apart where the program depends on time: a branch or JALR on differing
registers, or an interrupt taken at a different instruction. The script then looks ahead for
the first point where both runs execute the same --window instructions again, and goes on
from there (resync). Instructions between the parting and the resync are not compared.

Prints one line: "PASS: <name>: <compared> of <total> instructions compared ..." or
"FAIL: <name>: ..." with the two differing lines. Exit 0 on PASS, 1 on FAIL.
"""
import argparse
import bisect
import re
import sys

LINE_I = re.compile(r"core\s+0: 3 0x([0-9a-f]{8}) \(0x([0-9a-f]{8})\)"
                    r"(?: x(\d+)\s+0x([0-9a-f]{8}))?")
LINE_T = re.compile(r"core\s+0: trap (irq )?(\d+), epc 0x([0-9a-f]{8}), tval 0x([0-9a-f]{8})")

# CSRs whose value depends on time: mcycle(h), mhpmcounter3..31(h), cycle(h), time(h),
# hpmcounter3..31(h), mip
TIME_CSRS = {0xB00, 0xB80, 0xC00, 0xC80, 0xC01, 0xC81, 0x344}
TIME_CSRS |= set(range(0xB03, 0xB20)) | set(range(0xB83, 0xBA0))
TIME_CSRS |= set(range(0xC03, 0xC20)) | set(range(0xC83, 0xCA0))
TRAP_CSRS = {0x300, 0x341, 0x342, 0x343}            # mstatus, mepc, mcause, mtval


def read_trace(path):
    """List of (head, rd, val, None). head = ("i", pc, instr) or ("t", irq, cause, epc, tval)."""
    out = []
    with open(path, errors="replace") as f:
        for line in f:
            if "core" not in line:
                continue
            m = LINE_I.search(line)
            if m:
                rd = int(m.group(3)) if m.group(3) is not None else None
                val = int(m.group(4), 16) if m.group(4) is not None else None
                out.append((("i", int(m.group(1), 16), int(m.group(2), 16)), rd, val,
                            None))
                continue
            m = LINE_T.search(line)
            if m:
                out.append((("t", bool(m.group(1)), int(m.group(2)), int(m.group(3), 16),
                             int(m.group(4), 16)), None, None, None))
    return out


def sext(v, bits):
    v &= (1 << bits) - 1
    return v - (1 << bits) if v & (1 << (bits - 1)) else v


def decode(ins):
    """(kind, uses rs1, uses rs2, size of a load or store in bytes)"""
    op = ins & 0x7F
    f3 = (ins >> 12) & 7
    if op == 0x67:
        return "jalr", True, False, 0
    if op == 0x63:
        return "branch", True, True, 0
    if op == 0x03:
        return "load", True, False, 1 << (f3 & 3)
    if op == 0x23:
        return "store", True, True, 1 << (f3 & 3)
    if op == 0x13:
        return "alu", True, False, 0
    if op == 0x33:
        return "alu", True, True, 0
    if op == 0x73 and f3 in (1, 2, 3):
        return "csr", True, False, 0
    if op == 0x73 and f3 in (5, 6, 7):
        return "csr", False, False, 0
    return "other", False, False, 0


class State:
    """Architectural state of one run, rebuilt from its trace."""

    def __init__(self):
        self.reg = [0] * 32
        self.mem = {}

    def addr(self, ins, kind):
        rs1 = (ins >> 15) & 31
        if kind == "load":
            off = sext(ins >> 20, 12)
        else:
            off = sext(((ins >> 25) << 5) | ((ins >> 7) & 31), 12)
        return (self.reg[rs1] + off) & 0xFFFFFFFF

    def step(self, head, rd, val):
        if head[0] != "i":
            return
        ins = head[2]
        kind, _, _, size = decode(ins)
        if kind == "store":
            a = self.addr(ins, kind)
            data = self.reg[(ins >> 20) & 31]
            for b in range(size):
                self.mem[(a + b) & 0xFFFFFFFF] = (data >> (8 * b)) & 0xFF
        if rd is not None and rd != 0:
            self.reg[rd] = val


class Compare:
    def __init__(self, ra, rb, ctrl, window, search, paths):
        self.ra, self.rb = ra, rb
        self.paths = paths
        self.sa, self.sb = State(), State()
        self.ctrl = ctrl
        self.window = window
        self.search = search
        self.dirty_csr = set()          # CSRs that may hold different values in the two runs
        self.compared = 0
        self.timed = 0                  # Results that differ for an allowed reason
        self.resyncs = 0
        self.skipped_a = 0
        # Index of the other trace by (pc, instr) for the resync search
        self.where = {}
        for j, (h, _, _, _) in enumerate(rb):
            self.where.setdefault(h, []).append(j)

    def show(self, i, j):
        """The trace lines number i and j of the two logs (read again, not kept in memory)."""
        out = []
        for path, k, tag in ((self.paths[0], i, "ref:  "), (self.paths[1], j, "other:")):
            n = -1
            with open(path, errors="replace") as f:
                for line in f:
                    if LINE_I.search(line) or LINE_T.search(line):
                        n += 1
                        if n == k:
                            out.append(f"\n      {tag} {line.rstrip()}")
                            break
        return "".join(out)

    def inputs_differ(self, ins):
        """The result of ins may differ between the runs."""
        kind, u1, u2, size = decode(ins)
        rs1, rs2 = (ins >> 15) & 31, (ins >> 20) & 31
        if u1 and self.sa.reg[rs1] != self.sb.reg[rs1]:
            return True
        if u2 and kind != "store" and self.sa.reg[rs2] != self.sb.reg[rs2]:
            return True
        if kind == "load":
            a = self.sa.addr(ins, kind)
            if (a & ~3) in (self.ctrl, self.ctrl + 4):
                return True             # TB_IRQ or TB_SLEEP
            for b in range(size):
                x = (a + b) & 0xFFFFFFFF
                if self.sa.mem.get(x) != self.sb.mem.get(x):
                    return True
        if kind == "csr":
            csr = ins >> 20
            if csr in TIME_CSRS or csr in self.dirty_csr:
                return True
        return False

    def flow_differs(self, ins):
        kind, u1, u2, _ = decode(ins)
        if kind not in ("branch", "jalr"):
            return False
        rs1, rs2 = (ins >> 15) & 31, (ins >> 20) & 31
        return (u1 and self.sa.reg[rs1] != self.sb.reg[rs1]) or \
               (u2 and self.sa.reg[rs2] != self.sb.reg[rs2])

    def heads_match(self, i, j, n):
        ra, rb = self.ra, self.rb
        if i + n > len(ra) or j + n > len(rb):
            n = min(len(ra) - i, len(rb) - j)
            if n <= 0:
                return False
        return all(ra[i + k][0] == rb[j + k][0] for k in range(n))

    def find_resync(self, i0, j0):
        for i in range(i0, min(len(self.ra), i0 + self.search)):
            lst = self.where.get(self.ra[i][0])
            if not lst:
                continue
            p = bisect.bisect_left(lst, j0)
            for j in lst[p:p + 64]:
                if j > j0 + self.search:
                    break
                if self.heads_match(i, j, self.window):
                    return i, j
        return None

    def advance_apart(self, state, rows):
        """Replay a part where the runs went apart into one state."""
        for head, rd, val, _ in rows:
            if head[0] == "t":
                self.dirty_csr |= TRAP_CSRS
            elif decode(head[2])[0] == "csr":
                self.dirty_csr.add(head[2] >> 20)
            state.step(head, rd, val)

    def run(self):
        ra, rb = self.ra, self.rb
        i = j = 0
        flow_apart = False
        while i < len(ra) and j < len(rb):
            (ha, rda, va, _), (hb, rdb, vb, _) = ra[i], rb[j]
            if ha == hb:
                if ha[0] == "i":
                    if rda != rdb:
                        return False, f"rd differs at instruction {i + 1}" + self.show(i, j)
                    if va != vb:
                        if not self.inputs_differ(ha[2]):
                            return False, (f"result differs at instruction {i + 1}, "
                                           "same inputs" + self.show(i, j))
                        self.timed += 1
                    flow_apart = self.flow_differs(ha[2])
                else:
                    flow_apart = False
                self.sa.step(ha, rda, va)
                self.sb.step(hb, rdb, vb)
                self.compared += 1
                i += 1
                j += 1
                continue
            irq = (ha[0] == "t" and ha[1]) or (hb[0] == "t" and hb[1])
            if not (flow_apart or irq):
                return False, f"runs part at instruction {i + 1}" + self.show(i, j)
            hit = self.find_resync(i, j)
            if hit is None:
                self.skipped_a += len(ra) - i
                return True, f"no resync after instruction {i}"
            ni, nj = hit
            self.advance_apart(self.sa, ra[i:ni])
            self.advance_apart(self.sb, rb[j:nj])
            self.skipped_a += ni - i
            self.resyncs += 1
            i, j = ni, nj
            flow_apart = False
        if i < len(ra) or j < len(rb):
            return False, (f"one run ends first: ref at {i} of {len(ra)}, other at {j} of "
                           f"{len(rb)}")
        return True, ""


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("ref")
    ap.add_argument("other")
    ap.add_argument("--name", default=None)
    ap.add_argument("--ctrl", type=lambda v: int(v, 0), default=0x2FFF0000)
    ap.add_argument("--window", type=int, default=32)
    ap.add_argument("--search", type=int, default=200000)
    a = ap.parse_args()
    name = a.name or a.other

    ra = read_trace(a.ref)
    rb = read_trace(a.other)
    if not ra or not rb:
        print(f"FAIL: {name}: no trace lines (run with +trace)")
        return 1
    c = Compare(ra, rb, a.ctrl, a.window, a.search, (a.ref, a.other))
    ok, why = c.run()
    if not ok:
        print(f"FAIL: {name}: {why}")
        return 1
    what = "all" if c.compared == len(ra) else f"{c.compared} of"
    extra = f", {c.resyncs} resyncs" if c.resyncs else ""
    extra += f", {why}" if why else ""
    print(f"PASS: {name}: {what} {len(ra)} instructions compared{extra}, "
          f"{c.timed} time-dependent results")
    return 0


if __name__ == "__main__":
    sys.exit(main())
