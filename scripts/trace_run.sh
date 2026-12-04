#!/usr/bin/env bash
# trace_run.sh - one test of make trace-core (V2-11): runs the 3-stage core once and the 5-stage
# core in one or more modes, all with +trace, and compares each 5-stage trace with the 3-stage
# one (scripts/trace_cmp.py).
#
#   trace_run.sh <out dir> <test dir>/<name>@<config>@<ref mode>@<mode>:<mode>...
#
# The vvp files are <out dir>/tb_core3_<config>.vvp and tb_core5_<config>.vvp. Mode plusargs
# come from CORE_PLUS_<mode> as in core_run.sh. Logs of passing runs are deleted unless
# TRACE_KEEP=1 (a CoreMark trace is about 100 MB). Prints one PASS or [FAIL] line per mode.
set -u

out=$1
run=$2
dt=${run%%@*}
rest=${run#*@}
cfg=${rest%%@*}
rest=${rest#*@}
ref_mode=${rest%%@*}
modes=${rest#*@}
dir=${dt%/*}
t=${dt##*/}

sim() {     # <3 or 5> <mode> <log>
    local plus_var=CORE_PLUS_$2
    # shellcheck disable=SC2086 # Splitting plusargs on spaces is intended
    ${VVP:-vvp} -n "$out/tb_core$1_$cfg.vvp" +imem="$dir/$t.imem.hex" +dmem="$dir/$t.dmem.hex" \
        +"$(cat "$dir/$t.tohost")" +test="$t/$cfg/$2/core$1" ${!plus_var:-} +trace > "$3" 2>&1 &&
        grep -q '^PASS' "$3" && ! grep -q '^FAIL' "$3"
}

ref=$out/$t.$cfg.c3.log
msg=""
keep=0
if ! sim 3 "$ref_mode" "$ref"; then
    msg="  [FAIL] $t/$cfg: 3-stage run failed (log: $ref)"
    keep=1
else
    for m in ${modes//:/ }; do
        log=$out/$t.$cfg.c5.$m.log
        if ! sim 5 "$m" "$log"; then
            line="  [FAIL] $t/$cfg/$m: 5-stage run failed (log: $log)"
            keep=1
        elif line=$(${PYTHON:-python3} scripts/trace_cmp.py "$ref" "$log" --name "$t/$cfg/$m"); then
            line="  $line"
            [ "${TRACE_KEEP:-0}" = 1 ] || rm -f "$log"
        else
            line="  [FAIL] ${line#FAIL: }"$'\n'"      (logs: $ref $log)"
            keep=1
        fi
        msg="$msg${msg:+$'\n'}$line"
    done
fi
[ "$keep" = 1 ] || [ "${TRACE_KEEP:-0}" = 1 ] || rm -f "$ref"
# A single printf so lines from parallel processes do not interleave
printf '%s\n' "$msg"
