#!/bin/bash
# ir.sh <tag> <period_ns> - static and dynamic IR drop of one V2-14 layout, same 4 runs as V2-13 (power/run_ir*.sh)
set -u; T=${1:?tag}; P=${2:?period}
cd $HOME/v212_eval || exit 1
DB=$(ls -d pnr/run_soc_v214_$T/DBS/route_drcfix.enc.dat 2>/dev/null || ls -d pnr/run_soc_v214_$T/DBS/route.enc.dat 2>/dev/null)
[ -n "$DB" ] || { echo "ERROR: no DB for $T"; exit 1; }
export IR_TECH=/home/eda/library/cadence/gpdk045_v_6_0/qrc/typical/qrcTechFile IR_PERIOD=$P
rm -rf power/run_ir_act0.1 power/run_ir_act0.5_em power/run_ir_dyn_act0.1 power/run_ir_dyn_act0.5
IR_DB=$DB IR_ACT=0.1 bash power/run_ir.sh
IR_DB=$DB IR_ACT=0.5 IR_EM=1 bash power/run_ir.sh
IR_DB=$DB IR_ACT=0.1 bash power/run_ir_dyn.sh
IR_DB=$DB IR_ACT=0.5 bash power/run_ir_dyn.sh
for d in run_ir_act0.1 run_ir_act0.5_em run_ir_dyn_act0.1 run_ir_dyn_act0.5; do [ -d power/$d ] && rm -rf power/${d}_v214_$T && mv power/$d power/${d}_v214_$T; done
ls -d power/run_ir*_v214_$T
