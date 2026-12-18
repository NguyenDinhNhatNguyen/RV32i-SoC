#!/usr/bin/env bash
# Edge-case UVM tests of accel_apb in QuestaSim, on copies of the RTL.
#   bash run_edge.sh base       # submitted RTL
#   bash run_edge.sh variant    # RTL with accel_apb_pslverr.patch
#   bash run_edge.sh mutants    # patched RTL with one injected bug at a time
#   bash run_edge.sh mutants start_while_busy    # only this one
# On WSL with a Windows install of QuestaSim, set QUESTA_BIN to its win64 directory.
# Logs go to $OUT (default ./edge_<mode>).
set -u
mode=${1:-variant}
case "$mode" in base|variant|mutants) ;; *) sed -n 2,8p "$0"; exit 2 ;; esac
here=$(cd "$(dirname "$0")" && pwd)
exp=$(cd "$here/.." && pwd)
repo=$(cd "$exp/../../.." && pwd)
out=${OUT:-$PWD/edge_$mode}
mkdir -p "$out" && out=$(cd "$out" && pwd)
tests="accel_undef_access_test accel_accum_limit_test accel_busy_write_test accel_irq_test accel_reset_test"
ext=""; bin=""
if command -v vsim > /dev/null; then
    work=$(mktemp -d)
else
    bin="${QUESTA_BIN:-/mnt/c/questasim64_10.2c/win64}/"; ext=".exe"
    [ -x "${bin}vsim.exe" ] || { echo "ERROR: vsim not found, set QUESTA_BIN"; exit 1; }
    work=$(mktemp -d /mnt/c/uvm_accel_edge.XXXXXX)   # Windows binaries need a Windows path
fi
[ -n "$work" ] || exit 1
trap 'cd /; rm -rf -- "$work"' EXIT
(cd "$repo" && grep -E ' (rtl/accel|tb/uvm_accel)/' "$exp/inputs.sha256" | sha256sum -c --quiet) \
    || { echo "ERROR: inputs differ from inputs.sha256"; exit 1; }
mkdir -p "$work/rtl/accel"
cp "$repo"/rtl/accel/{pe.v,accelerator_top.v,accel_wrapper.v,accel_apb.v} "$work/rtl/accel/"
cp "$repo"/tb/uvm_accel/{apb_if.sv,accel_uvm_pkg.sv} "$here"/*.sv "$work/"
cd "$work" || exit 1
[ "$mode" = base ] || patch -s -p1 < "$exp/accel_apb_pslverr.patch" || exit 1
run() { "$@" < /dev/null 2>&1 | tr -d '\r'; return "${PIPESTATUS[0]}"; }

build() {   # log file
    run "${bin}vlib$ext" work > /dev/null
    run "${bin}vlog$ext" +cover=bcesf -timescale 1ns/1ps rtl/accel/{pe,accelerator_top,accel_wrapper,accel_apb}.v > "$1" \
    && run "${bin}vlog$ext" -sv apb_if.sv rst_if.sv accel_uvm_pkg.sv accel_edge_pkg.sv accel_edge_sva.sv tb_edge_top.sv >> "$1" \
    || { grep -E 'Error' "$1"; echo "ERROR: compile failed"; return 1; }
}
sim() {     # test, log, extra arguments
    local t=$1 log=$2; shift 2
    run "${bin}vsim$ext" -c -coverage -assertdebug tb_edge_top +UVM_TESTNAME="$t" +UVM_NO_RELNOTES \
        +UVM_MAX_QUIT_COUNT=0 -sv_seed 1 "$@" -do "coverage save -onexit $t.ucdb; run -all; quit -f" > "$log"
    errs=$(grep -cE '^# UVM_(ERROR|FATAL) [^:]' "$log")
    aerr=$(grep -c 'Assertion error' "$log")
    grep -q 'UVM Report Summary' "$log" && [ "$errs" = 0 ] && [ "$aerr" = 0 ]
}

if [ "$mode" = mutants ]; then
    W=rtl/accel/accel_wrapper.v; P=rtl/accel/accelerator_top.v; B=rtl/accel/accel_apb.v
    missed=0
    while IFS='^' read -r name file from to; do
        [ -n "$name" ] || continue
        [ -z "${2:-}" ] || [ "$2" = "$name" ] || continue
        cp "$file" keep.v
        FROM=$(printf '%b' "$from") TO=$(printf '%b' "$to") perl -0pi -e 's/\Q$ENV{FROM}\E/$ENV{TO}/' "$file"
        if cmp -s "$file" keep.v; then echo "ERROR  $name: pattern not found"; missed=1; continue; fi
        build "$out/$name.compile.log" || exit 1
        hit=""
        for t in $tests; do
            sim "$t" "$out/$name.$t.log" || hit="$hit ${t#accel_}($errs UVM, $aerr SVA)"
        done
        cp keep.v "$file"
        if [ -n "$hit" ]; then echo "CAUGHT $name:$hit"; else echo "MISSED $name"; missed=1; fi
    done <<LIST
ab_write_while_busy^$W^end else if (acc_w && !busy) begin^end else if (acc_w) begin
irq_en_write_while_busy^$W^if (wr_ctrl & ~busy)^if (wr_ctrl)
start_while_busy^$W^s_wdata[0] & ~busy;^s_wdata[0];
start_keeps_done^$W^else if (start || (wr_status^else if ((wr_status
clear_beats_done^$W^if (state == S_RUN && cnt == LAT-1)\n                done^if (state == S_RUN && cnt == LAT-1 && !wr_status)\n                done
irq_while_busy^$W^assign irq = done & irq_en;^assign irq = (done | busy) & irq_en;
keep_ignored^$W^keep_q <= s_wdata[2];^keep_q <= 1'b0;
one_run_cycle_short^$W^S_RUN:  if (cnt == LAT-1) state^S_RUN:  if (cnt == LAT-2) state
sum_19_bits^$W^s_rdata = SIGNED ? {{(32-AW){c_sel[AW-1]}}, c_sel}^s_rdata = SIGNED ? {{13{c_sel[18]}}, c_sel[18:0]}
b_decode_missing^$B^(region == 4'h1 || region == 4'h2)^(region == 4'h1)
error_reaches_wrapper^$B^(access & ~bad)^(access)
LIST
    exit $missed
fi

build "$out/compile.log" || exit 1
fail=0
for t in $tests; do
    if sim "$t" "$out/$t.log"; then echo "PASS  $t"; else echo "FAIL  $t  ($errs UVM errors, $aerr assertion errors)"; fail=1; fi
    grep -E '\[(SB|COV)\]' "$out/$t.log" | grep -v '^# \[' | sed -E 's/.*\[(SB|COV)\]/      \1:/'
done
run "${bin}vcover$ext" merge -out merged.ucdb ./accel_*_test.ucdb > /dev/null
run "${bin}vcover$ext" report -assert -directive -cvg -details merged.ucdb > "$out/coverage_detail.txt"
run "${bin}vcover$ext" report merged.ucdb > "$out/coverage_summary.txt"
grep -E '^(TOTAL|Total Coverage)' "$out/coverage_summary.txt"
sim accel_wave_test "$out/accel_wave_test.log" +VCD -voptargs=+acc
cp wave.vcd "$out/" 2> /dev/null
exit $fail
