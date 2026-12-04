#!/bin/bash
# run_ir_dyn.sh - V2-10: vectorless dynamic IR drop of soc_top with Innovus/Voltus (era_dynamic).
# From the repo on the school server, after power/run_ir.sh (it reuses the pad file of the static run):
#   IR_DB=<path to route.enc.dat> IR_PERIOD=6.667 bash power/run_ir_dyn.sh               activity 0.1
#   IR_DB=<...> IR_PERIOD=6.667 IR_ACT=0.5 bash power/run_ir_dyn.sh                      activity 0.5
# Needs IR_TECH=/home/eda/library/cadence/gpdk045_v_6_0/qrc/typical/qrcTechFile (default below).
# IR_PADS defaults to power/run_ir_act0.1/reports/VDD.pp (12 sources on the VDD ring, written by run_ir.sh).
# Optional: IR_VIEW (default av_setup), IR_VOLT (default 0.9), IR_RES (time step in ps, default 50).
# Output: power/run_ir_dyn_act<ACT>/ (ignored by .gitignore through power/run*/).
set -u
cd "$(dirname "$0")/.." || exit 1
REPO=$PWD
: "${IR_DB:?set IR_DB to the routed database (route.enc.dat)}"
[ -e "$IR_DB" ] || { echo "ERROR: $IR_DB not found"; exit 1; }
case "$IR_DB" in /*) ;; *) IR_DB=$REPO/$IR_DB ;; esac
IR_PADS=${IR_PADS:-$REPO/power/run_ir_act0.1/reports/VDD.pp}
[ -f "$IR_PADS" ] || { echo "ERROR: pad file $IR_PADS not found, run power/run_ir.sh on the same database first"; exit 1; }
case "$IR_PADS" in /*) ;; *) IR_PADS=$REPO/$IR_PADS ;; esac
export IR_DB IR_PADS IR_ACT=${IR_ACT:-0.1} IR_PERIOD=${IR_PERIOD:-10.0}
export IR_TECH=${IR_TECH:-/home/eda/library/cadence/gpdk045_v_6_0/qrc/typical/qrcTechFile}
export IR_VIEW=${IR_VIEW:-av_setup} IR_VOLT=${IR_VOLT:-0.9} IR_RES=${IR_RES:-50}
RUN=$REPO/power/run_ir_dyn_act$IR_ACT
export IR_OUT=$RUN/reports
mkdir -p "$RUN" && cd "$RUN" || exit 1
command -v innovus > /dev/null || { echo "ERROR: innovus not found"; exit 1; }
echo "== $(date '+%H:%M') innovus batch, DB=$IR_DB, activity=$IR_ACT, period=$IR_PERIOD ns, log: $RUN/innovus.log"
rm -f innovus.log* innovus.cmd* rail_missing_files
innovus -batch -files "$REPO/power/ir_dyn.tcl" -log innovus.log < /dev/null > /dev/null 2>&1 || true
echo "== Steps"
cat "$IR_OUT/steps.txt" 2>/dev/null || echo "(no steps.txt)"
echo "== Errors (first 15)"
grep -E '\*\*ERROR' innovus.log | head -15
r=$(find "$IR_OUT/rail" -path '*Reports/VDD/VDD.main.rpt' 2>/dev/null | head -1)
if [ -n "$r" ]; then
    d=$(dirname "$r")
    echo "== IR drop per layer ($d/VDD.layerbased_ir.rpt)"
    head -12 "$d/VDD.layerbased_ir.rpt"
    echo "== VDD.main.rpt"
    sed -n '/IR DROP ANALYSIS/,/Number of Violations/p' "$r"
    echo "== Power-grid views (expect only Tech, the PDK has no cell PGV library)"
    awk 'NR > 2 {print $3}' "$d/VDD.pgv_table.rpt" | sort | uniq -c
fi
echo "== Dynamic power"
grep -E '^Total \(' "$IR_OUT/power/power_dyn.rpt" 2>/dev/null
