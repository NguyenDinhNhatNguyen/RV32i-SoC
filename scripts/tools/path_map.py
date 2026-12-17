#!/usr/bin/env python3
"""Apply the file renames of the repository reorganisation and rewrite every reference.

Usage: path_map.py docs        move docs/*.md into docs/<topic>/ and rename them
       path_map.py check       report broken relative links and references to old names

The script runs once. It reads the old tree, moves files with `git mv`, merges the small
documents listed in MERGE into their primary document, and rewrites markdown links and plain
path mentions in all tracked text files so that nothing points at an old name.
"""
import os
import posixpath
import re
import subprocess
import sys

ROOT = subprocess.check_output(["git", "rev-parse", "--show-toplevel"], text=True).strip()

DOCS_MAP = {
    "docs/core_decisions.md": "docs/design/core_decisions.md",
    "docs/bus_mem.md": "docs/design/bus_and_memory.md",
    "docs/soc_top.md": "docs/design/soc_top_integration.md",
    "docs/boot.md": "docs/design/boot_rom_and_loader.md",
    "docs/macro_notes.md": "docs/design/sram_macro_flow.md",
    "docs/pd02_floorplan.md": "docs/design/floorplan.md",
    "docs/fw_soc_c.md": "docs/design/firmware_tests.md",
    "docs/v2_hpm.md": "docs/design/performance_counters.md",
    "docs/btb_eval.md": "docs/design/branch_prediction.md",
    "docs/genus_core.md": "docs/implementation/core_synthesis.md",
    "docs/sta_results.md": "docs/implementation/timing_results.md",
    "docs/pnr_soc_status.md": "docs/implementation/place_and_route.md",
    "docs/ir_drop.md": "docs/implementation/ir_drop.md",
    "docs/lec_soc.md": "docs/implementation/equivalence_checking.md",
    "docs/pv_signoff.md": "docs/implementation/physical_verification.md",
    "docs/power_soc.md": "docs/implementation/power_results.md",
    "docs/gls_soc.md": "docs/implementation/gate_level_simulation.md",
    "docs/flow_notes.md": "docs/implementation/flow_guide.md",
    "docs/regression.md": "docs/verification/regression.md",
    "docs/riscof.md": "docs/verification/riscof.md",
    "docs/v2_dual_test.md": "docs/verification/dual_core_tests.md",
    "docs/v2_trace_cmp.md": "docs/verification/trace_comparison.md",
    "docs/eva02_compare.md": "docs/evaluation/core_comparison.md",
    "docs/eva03_ppa.md": "docs/evaluation/ppa_results.md",
    "docs/eva05_eval.md": "docs/evaluation/evaluation.md",
    "docs/eva06_compare.md": "docs/evaluation/performance_comparison.md",
    "docs/bench_soc.md": "docs/evaluation/benchmarks.md",
    "docs/v2_bench_flags.md": "docs/evaluation/benchmark_flags.md",
    "docs/v2_ppa_survey.md": "docs/evaluation/ppa_survey.md",
    "docs/v2_accel_power.md": "docs/evaluation/accelerator_energy.md",
}

# (secondary, primary, heading of the appended section). The secondary file is removed.
MERGE = [
    ("docs/v2_btb_eval.md", "docs/btb_eval.md", "BTB size on the 3-stage and 5-stage cores"),
    ("docs/bench_core.md", "docs/bench_soc.md", "Core-only benchmarks"),
    ("docs/lint_status.md", "docs/regression.md", "Lint status"),
    ("docs/riscv-tests-status.md", "docs/regression.md", "riscv-tests status"),
]

CHART_NAMES = {
    "C01_tan_so_qua_cac_phien_ban": "C01_frequency_by_version",
    "C02_setup_hold_slack": "C02_setup_hold_slack",
    "C03_dien_tich_stdcell": "C03_stdcell_area",
    "C04_cong_suat_benchmark_150mhz": "C04_power_by_benchmark_150mhz",
    "C05_thanh_phan_cong_suat": "C05_power_breakdown",
    "C06_epi_cac_phien_ban": "C06_energy_per_instruction",
    "C07_hieu_nang_tren_dien_tich": "C07_performance_per_area",
    "C08_qua_trinh_giam_drc_antenna": "C08_drc_antenna_reduction",
    "C09_so_sanh_cac_phien_ban_eco": "C09_eco_version_comparison",
    "C10_quan_he_ppa_tradeoff": "C10_ppa_tradeoff",
}
TABLE_NAMES = {
    "SO_LIEU_CHINH_THUC.xlsx": "official_numbers.xlsx",
    "BANG_SO_SANH_PHIEN_BAN.xlsx": "version_comparison.xlsx",
    "DANH_MUC_HINH_ANH.xlsx": "figure_index.xlsx",
}

TEXT_EXT = {".md", ".sh", ".py", ".tcl", ".do", ".in", ".v", ".vh", ".sv", ".txt", ".mk", ".json"}
SKIP_PREFIX = ("fw/riscv-tests/", "fw/riscv-arch-test/", "ref/picorv32/", "graphify-out/")


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT, text=True)


def tracked():
    return [p for p in git("ls-files").splitlines() if os.path.exists(os.path.join(ROOT, p))]


def build_map(files):
    m = dict(DOCS_MAP)
    for f in files:
        if f.startswith("docs/ban_giao_s63eco3/"):
            rest = f[len("docs/ban_giao_s63eco3/"):]
            name = posixpath.basename(rest)
            stem, ext = posixpath.splitext(name)
            if rest.startswith("bang_so_lieu/") and name in TABLE_NAMES:
                m[f] = "docs/final_results/tables/" + TABLE_NAMES[name]
            elif rest.startswith("bieu_do_ppa/") and stem in CHART_NAMES:
                m[f] = "docs/final_results/charts/" + CHART_NAMES[stem] + ext
            else:
                raise SystemExit("unmapped file: " + f)
    for sec, pri, _ in MERGE:
        m[sec] = m.get(pri, pri)
    return m


def dir_map():
    return {"docs/ban_giao_s63eco3": "docs/final_results"}


def is_text(path):
    return posixpath.basename(path) == "Makefile" or posixpath.splitext(path)[1] in TEXT_EXT


def rewrite_links(text, old_dir, new_dir, m):
    def fix(match):
        label, target = match.group(1), match.group(2)
        if re.match(r"^[a-zA-Z][a-zA-Z0-9+.-]*:", target) or target.startswith("#"):
            return match.group(0)
        path, _, anchor = target.partition("#")
        resolved = posixpath.normpath(posixpath.join(old_dir, path))
        new = m.get(resolved)
        if new is None:
            for old_d, new_d in dir_map().items():
                if resolved == old_d or resolved.startswith(old_d + "/"):
                    new = new_d + resolved[len(old_d):]
        if new is None:
            new = resolved
        rel = posixpath.relpath(new, new_dir or ".")
        if path.endswith("/"):
            rel += "/"
        return f"{label}({rel}{'#' + anchor if anchor else ''})"

    return re.sub(r"(!?\[[^\]]*\])\(([^)\s]+)\)", fix, text)


def rewrite_plain(text, m):
    for old in sorted(m, key=len, reverse=True):
        text = text.replace(old, m[old])
    for old_d, new_d in dir_map().items():
        text = text.replace(old_d, new_d)
    for old in sorted(m, key=len, reverse=True):
        if not old.startswith("docs/") or old.count("/") != 1 or not old.endswith(".md"):
            continue
        base = posixpath.basename(old)
        text = re.sub(r"(?<![\w/.\-])" + re.escape(base) + r"(?![\w])", m[old], text)
    return text


def demote(text, heading):
    out, fence = [], False
    for line in text.splitlines():
        if line.startswith("```"):
            fence = not fence
        if not fence and line.startswith("#"):
            if line.startswith("# ") and not out:
                continue
            line = "#" + line
        out.append(line)
    body = "\n".join(out).strip("\n")
    return f"\n## {heading}\n\n{body}\n"


def apply_docs():
    files = tracked()
    m = build_map(files)
    merged = {s: (p, h) for s, p, h in MERGE}
    contents = {}
    for f in files:
        if f.startswith(SKIP_PREFIX) or not is_text(f):
            continue
        if f.startswith("appendix/") and posixpath.basename(f) != "README.md":
            continue
        with open(os.path.join(ROOT, f), encoding="utf-8") as fh:
            contents[f] = fh.read()
    new_text = {}
    for f, text in contents.items():
        new_loc = m.get(f, f)
        text = rewrite_links(text, posixpath.dirname(f), posixpath.dirname(new_loc), m)
        text = rewrite_plain(text, m)
        new_text[f] = text
    for f in files:
        if f in merged:
            continue
        if f in m and m[f] != f:
            os.makedirs(os.path.join(ROOT, posixpath.dirname(m[f])), exist_ok=True)
            git("mv", f, m[f])
    for f, text in new_text.items():
        if f in merged:
            continue
        dest = m.get(f, f)
        with open(os.path.join(ROOT, dest), "w", encoding="utf-8") as fh:
            fh.write(text)
    for sec, (pri, heading) in merged.items():
        dest = m[pri]
        with open(os.path.join(ROOT, dest), "a", encoding="utf-8") as fh:
            fh.write(demote(new_text[sec], heading))
        git("rm", "-q", sec)


def check():
    bad = 0
    old = list(DOCS_MAP) + [s for s, _, _ in MERGE]
    for f in tracked():
        if f.startswith(SKIP_PREFIX) or not is_text(f) or f == "scripts/tools/path_map.py":
            continue
        if f.startswith("appendix/") and posixpath.basename(f) != "README.md":
            continue
        with open(os.path.join(ROOT, f), encoding="utf-8") as fh:
            text = fh.read()
        for name in old:
            if name in text:
                print(f"{f}: old path {name}")
                bad += 1
        if f.endswith(".md"):
            for match in re.finditer(r"!?\[[^\]]*\]\(([^)\s]+)\)", text):
                t = match.group(1)
                if re.match(r"^[a-zA-Z][a-zA-Z0-9+.-]*:", t) or t.startswith("#"):
                    continue
                p = posixpath.normpath(posixpath.join(posixpath.dirname(f), t.partition("#")[0]))
                if not os.path.exists(os.path.join(ROOT, p)):
                    print(f"{f}: broken link {t}")
                    bad += 1
    print("problems:", bad)
    return 1 if bad else 0


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "docs":
        apply_docs()
    elif cmd == "check":
        sys.exit(check())
    else:
        sys.exit(__doc__)
