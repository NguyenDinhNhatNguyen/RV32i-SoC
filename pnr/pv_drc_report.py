#!/usr/bin/env python3
"""pv_drc_report.py - counts and places the results of a Pegasus ASCII DRC database.

Usage (run_pegasus.sh calls it):
  python3 -I pnr/pv_drc_report.py <top>.drc.ascii [--macros <innovus log>] [--macro-size 80x100]
              [--margin 1.0] [--show 3] [--boxes <file>]

ASCII database layout seen on the server (01/12):
  line 1             <top> <database units per um>
  per rule:          <rule name>
                     <results> <original results> <n> <date>
                     Rule File Pathname: ...
                     <description lines>
                     shapes: "p <id> <points>" then one "x y" line per point,
                             "e <id> <points>" then the edge points
Each result is placed by its bounding box. With --macros, the placeInstance lines of an Innovus
log give the macro origins (die coordinates, um); a result whose box touches a macro box grown by
--margin um counts as "at a macro", otherwise "standard cell area".
--boxes writes one line per result, "<rule> <x0> <y0> <x1> <y1>" in um, for pnr/pv_nets.tcl.
"""
import re
import sys
import argparse

DATE_RE = re.compile(r'^\s*(\d+)\s+(\d+)\s+\d+\s+[A-Z][a-z]{2}\s')
SHAPE_RE = re.compile(r'^\s*([pe])\s+\d+\s+\d+\s*$')
INT_LINE_RE = re.compile(r'^\s*-?\d+(\s+-?\d+)+\s*$')
PLACE_RE = re.compile(r'placeInstance\s+\{?(\S+?)\}?\s+(-?[\d.]+)\s+(-?[\d.]+)\s+(\S+)')


def parse_rdb(path):
    with open(path) as f:
        lines = f.read().splitlines()
    head = lines[0].split()
    dbu = float(head[1]) if len(head) > 1 else 1.0
    rules = []                      # (name, count, description, [boxes in um])
    i = 1
    while i < len(lines):
        if i + 1 < len(lines) and DATE_RE.match(lines[i + 1]):
            name = lines[i].strip()
            count = int(DATE_RE.match(lines[i + 1]).group(1))
            j = i + 2
            desc = ''
            boxes = []
            pts = None
            while j < len(lines):
                if j + 1 < len(lines) and DATE_RE.match(lines[j + 1]):
                    break                                   # next rule
                ln = lines[j]
                if SHAPE_RE.match(ln):
                    if pts:
                        boxes.append(pts)
                    pts = []
                elif pts is not None and INT_LINE_RE.match(ln):
                    nums = [int(v) for v in ln.split()]
                    pts.extend(zip(nums[0::2], nums[1::2]))
                elif pts is None and ln.startswith(name + ':'):
                    desc = ln[len(name) + 1:].strip()
                j += 1
            if pts:
                boxes.append(pts)
            ums = []
            for b in boxes:
                xs = [p[0] / dbu for p in b]
                ys = [p[1] / dbu for p in b]
                ums.append((min(xs), min(ys), max(xs), max(ys)))
            rules.append((name, count, desc, ums))
            i = j
        else:
            i += 1
    return rules


def read_macros(path, w, h):
    boxes = []
    with open(path, errors='replace') as f:
        for ln in f:
            m = PLACE_RE.search(ln)
            if m:
                x, y = float(m.group(2)), float(m.group(3))
                boxes.append((m.group(1), x, y, x + w, y + h))
    return boxes


def near(box, mac, margin):
    x0, y0, x1, y1 = box
    _, mx0, my0, mx1, my1 = mac
    return not (x1 < mx0 - margin or x0 > mx1 + margin or y1 < my0 - margin or y0 > my1 + margin)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('rdb')
    ap.add_argument('--macros', default='')
    ap.add_argument('--macro-size', default='80x100')
    ap.add_argument('--margin', type=float, default=1.0)
    ap.add_argument('--show', type=int, default=3)
    ap.add_argument('--boxes', default='')
    a = ap.parse_args()

    rules = parse_rdb(a.rdb)
    w, h = (float(v) for v in a.macro_size.lower().split('x'))
    macros = read_macros(a.macros, w, h) if a.macros else []

    total = sum(r[1] for r in rules)
    bad = [r for r in rules if r[1] > 0]
    print(f'Rules in database: {len(rules)}, rules with results: {len(bad)}, results: {total}')
    if macros:
        print(f'Macros read: {len(macros)} ({w:g} x {h:g} um), margin {a.margin:g} um')
    else:
        print('Macros: none given, no placement split')
    print()
    print(f'{"results":>7} {"at macro":>8} {"std area":>8}  rule: description')
    n_mac = n_std = 0
    for name, count, desc, boxes in sorted(bad, key=lambda r: -r[1]):
        m = sum(1 for b in boxes if any(near(b, mc, a.margin) for mc in macros)) if macros else 0
        s = len(boxes) - m if macros else 0
        n_mac += m
        n_std += s
        mtxt = f'{m:>8} {s:>8}' if macros else f'{"-":>8} {"-":>8}'
        print(f'{count:>7} {mtxt}  {name}: {desc}')
        if len(boxes) != count:
            print(f'{"":>26}(note: {len(boxes)} shapes read for {count} results)')
        for b in boxes[:a.show]:
            where = ''
            if macros:
                hit = [mc[0] for mc in macros if near(b, mc, a.margin)]
                where = f'  near {hit[0]}' if hit else '  std area'
            print(f'{"":>26}({b[0]:.3f}, {b[1]:.3f}) - ({b[2]:.3f}, {b[3]:.3f}){where}')
    if macros:
        print()
        print(f'Shapes at a macro: {n_mac}, in the standard cell area: {n_std}')
    if a.boxes:
        with open(a.boxes, 'w') as f:
            for name, count, desc, boxes in bad:
                for b in boxes:
                    f.write(f'{name} {b[0]:.3f} {b[1]:.3f} {b[2]:.3f} {b[3]:.3f}\n')
    return 0


if __name__ == '__main__':
    sys.exit(main())
