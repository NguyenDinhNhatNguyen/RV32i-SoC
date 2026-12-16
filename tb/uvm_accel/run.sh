#!/usr/bin/env bash
# Runs the UVM tests of accel_apb in QuestaSim and prints one result line per test.
#   bash tb/uvm_accel/run.sh                                 # all tests
#   TESTS=accel_random_test bash tb/uvm_accel/run.sh         # one test
# On WSL with a Windows install of QuestaSim, set QUESTA_BIN to its win64 directory.
# Logs and coverage reports are copied to tb/uvm_accel/out/.
set -u
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
tests=${TESTS:-"accel_random_test accel_corner_test accel_acc_irq_test accel_error_test"}
ext=""
if command -v vsim > /dev/null; then
    bin=""
    work=$(mktemp -d)
else
    bin="${QUESTA_BIN:-/mnt/c/questasim64_10.2c/win64}/"
    ext=".exe"
    [ -x "${bin}vsim.exe" ] || { echo "ERROR: vsim not found, set QUESTA_BIN"; exit 1; }
    work=$(mktemp -d /mnt/c/uvm_accel.XXXXXX)   # Windows binaries need a Windows path
fi
[ -n "$work" ] || exit 1
trap 'cd /; rm -rf -- "$work"' EXIT
cp "$repo"/rtl/accel/{pe.v,accelerator_top.v,accel_wrapper.v,accel_apb.v} "$here"/*.sv "$work"/
cd "$work" || exit 1
run() { "$@" < /dev/null 2>&1 | tr -d '\r'; return "${PIPESTATUS[0]}"; }

run "${bin}vlib$ext" work > /dev/null
run "${bin}vlog$ext" +cover=bcesf -timescale 1ns/1ps pe.v accelerator_top.v accel_wrapper.v \
    accel_apb.v > compile.log || { cat compile.log; echo "ERROR: RTL compile failed"; exit 1; }
run "${bin}vlog$ext" -sv apb_if.sv accel_uvm_pkg.sv tb_top.sv >> compile.log \
    || { grep -E 'Error' compile.log; echo "ERROR: testbench compile failed"; exit 1; }

fail=0
for t in $tests; do
    run "${bin}vsim$ext" -c -coverage -assertdebug tb_top +UVM_TESTNAME="$t" +UVM_NO_RELNOTES \
        -sv_seed 1 -do "coverage save -onexit $t.ucdb; run -all; quit -f" > "$t.log"
    errs=$(grep -cE '^# UVM_(ERROR|FATAL) [^:]' "$t.log")
    aerr=$(grep -c 'Assertion error' "$t.log")
    if grep -q 'UVM Report Summary' "$t.log" && [ "$errs" = 0 ] && [ "$aerr" = 0 ]; then
        echo "PASS  $t"
    else
        echo "FAIL  $t  ($errs UVM errors, $aerr assertion errors)"
        fail=1
    fi
    grep -E '\[(SB|COV)\]' "$t.log" | sed -E 's/.*\[(SB|COV)\]/      \1:/'
done

ucdbs=$(ls ./*.ucdb 2> /dev/null)
if [ -n "$ucdbs" ]; then
    run "${bin}vcover$ext" merge -out merged.ucdb $ucdbs > /dev/null
    run "${bin}vcover$ext" report merged.ucdb > coverage_summary.txt
fi
mkdir -p "$here/out"
cp ./*.log coverage_summary.txt "$here/out/" 2> /dev/null
exit $fail
