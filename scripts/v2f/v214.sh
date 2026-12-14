#!/bin/bash
# v214.sh - sign-off steps for one V2-14 layout candidate, one step per queue job (N36, 12/12).
# Usage: bash ~/n36/v214.sh <step> <tag>
#   tag : p48 | p52 | opt46
#   tag v212 (V2-12 layout of Phuc, P=<dir>) only for the steps dbg and sta_why
#   step: prep sta sta_why lec_g2g lec_rtl lec_rtl_pnr pv sdf gls_bench gls_all gls_min power power_meas dbg
# Reads only the PnR and Genus outputs, writes to syn/v214_<tag>/, sta/run_soc_v214_<tag>/,
# pnr/run_pv_*_v214_<tag>/ and power/run_post*_v214_<tag>/ of ~/v212_eval.
set -u
STEP=${1:?step}; TAG=${2:?tag}
R=$HOME/v212_eval
cd "$R" || { echo "ERROR: no $R"; exit 1; }
case $TAG in p48) NT=p48 ;; p52) NT=p52 ;; opt46) NT=opt_p46 ;;
    v212) NT=none; case $STEP in dbg|sta_why) ;; *) echo "ERROR: tag v212 only for dbg, sta_why"; exit 1 ;; esac ;;
    *) NT=${NT:-$TAG} ;; esac
N=pnr/out_soc_v214_$TAG             # soc_top_pnr.v, soc_top.spef, soc_top.sdf
RUN=pnr/run_soc_v214_$TAG           # DBS/, innovus.log
G=syn/out_soc_$NT                   # soc_top_netlist.v, soc_run.sdc, summary.txt
W=syn/v214_$TAG                     # output of this script, relative (gls_soc.sh needs it)
STR=/home/eda/cadence/STRATUS2401/share/stratus/techlibs/GPDK045/gsclib045_svt/verilog
BENCH3="coremark_rv32im dhrystone_rv32im accel_bench_rv32im"
DB=$(ls -d $RUN/DBS/route_drcfix.enc.dat 2>/dev/null || ls -d $RUN/DBS/route.enc.dat 2>/dev/null)
need() {
    for f in "$@"; do
        [ -n "$f" ] && { [ -s "$f" ] || [ -d "$f" ]; } || { echo "ERROR: missing input '$f'"; exit 1; }
    done
}
need_bench() {
    for b in $BENCH3; do
        need tb/core/out/bench_soc/$b.imem.hex tb/core/out/bench_soc/$b.dmem.hex tb/core/out/bench_soc/$b.tohost
    done
}
# Tests of gls_soc.sh that have an image (the 5 tests added after 31de447 have none)
tests_with_images() {
    bash scripts/gls_soc.sh --list | grep '\.tohost$' |
        while read -r f; do [ -f "$f" ] && basename "$f" .tohost; done | tr '\n' ' '
}
gls() {  # gls <out> <sdf> <mtm> <model> <tests> [extra env]
    local out=$1 sdf=$2 mtm=$3 lib=$4 t=$5; shift 5
    need $N/soc_top_pnr.v "$sdf" "$lib"
    env "$@" NETLIST=$N/soc_top_pnr.v SDF="$sdf" SDF_MTM=$mtm GLS_LIB="$lib" HALF=5 \
        T="$t" OUT="$out" bash scripts/gls_soc.sh
    echo "SDF warnings:"; grep -oE '\*[WE],SDF[A-Z]+' "$out/elab.log" | sort | uniq -c
}
mkdir -p "$W"
echo "== $STEP $TAG $(date '+%d/%m %H:%M'), commit $(git log -1 --format=%h), DB ${DB:-none}"
case $STEP in
prep)   # Once, before any other step. Without btb.cfg the first make deletes every *.tohost
    mkdir -p tb/core/out && echo '1/8/0/F0/S0/P0/RC1' > tb/core/out/btb.cfg
    if [ -n "${IMG_SRC:-}" ]; then   # clone with the 31de447 images (V2-12 GLS 79/79)
        (cd "$IMG_SRC" && bash scripts/gls_soc.sh --list | while read -r f; do [ -f "$f" ] && echo "$f"; done |
            tar czf "$HOME/gls_images_v212.tgz" -T -) && tar xzf "$HOME/gls_images_v212.tgz"
    fi
    need "$HOME/bench_v212.tgz"
    tar xzf "$HOME/bench_v212.tgz" -C tb/core/out && need_bench
    echo "images: $(tests_with_images | wc -w) tests" ;;
sta)    # Tempus 4 views, base (SDC uncertainty) and unc (0.05 / 0.03) as in sta_soc_v2_12
    need $N/soc_top_pnr.v $N/soc_top.spef $G/soc_run.sdc
    for u in base unc; do
        us=; uh=; [ $u = unc ] && { us=0.05; uh=0.03; }
        env NETLIST=$R/$N/soc_top_pnr.v SPEF=$R/$N/soc_top.spef SDC=$R/$G/soc_run.sdc VIEWS=cross \
            UNC_SETUP=$us UNC_HOLD=$uh STA_OUT=$R/sta/run_soc_v214_$TAG/$u make sta-soc
        grep -A12 'View:av_setup)' sta/run_soc_v214_$TAG/$u/analysis_summary.rpt | grep -E '^ +-?[0-9]' | head -2
    done ;;
sta_why)  # V2-12 layout: ICG enable paths and setup room after the endpoints (useful skew)
    P=${P:-/home/s23521043/rv32i-phuc/pnr/out_soc_v2_12}
    S=$R/appendix/synth_soc_v2_12/soc_run.sdc
    need $P/soc_top_pnr.v $P/soc_top.spef $S
    o=$R/$W/sta_why; mkdir -p $o
    cat > $o/why.tcl <<'EOF'
set REPO $env(R)
source $REPO/pnr/scripts/config.tcl
set DESIGN_SDC $env(S)
set o $env(O)
read_view_definition $REPO/pnr/scripts/mmmc.view
read_verilog $env(P)/soc_top_pnr.v
set_top_module soc_top
read_spef -rc_corner rc_typ $env(P)/soc_top.spef
set_interactive_constraint_modes [all_constraint_modes -active]
set_propagated_clock [all_clocks]
update_timing -full
proc why_try {c} { if {[catch {uplevel 1 $c} m]} { puts "WHY: FAIL $c : $m" } }
why_try {report_timing -to [get_pins RC_CG_HIER_INST*/RC_CGIC_INST/E] -max_paths 14 > $o/icg_e.rpt}
foreach g {68 11 6 9 86 7 5 12} {
    why_try {puts "WHY: ICG $g gates [lrange [get_object_name [all_fanout -from [get_pins RC_CG_HIER_INST$g/RC_CGIC_INST/ECK] -endpoints_only -only_cells]] 0 3]"}
}
foreach {n pat} {p_lo *u_muldiv_p_lo_q_reg* p_hi *u_muldiv_p_hi_q_reg* pc *u_core_if_pc_q_reg* btb *u_btb_g_entry*cnt_q_reg*} {
    why_try {report_timing -from [get_cells $pat] -max_paths 3 > $o/from_$n.rpt}
}
why_try {report_timing -to [get_pins *u_imem_u_sram*/CEN] -max_paths 4 > $o/to_imem_cen.rpt}
exit
EOF
    (cd $o && env R=$R S=$S O=$o P=$P tempus -nowin -files why.tcl -log tempus.log < /dev/null > tempus.out 2>&1)
    cat $o/tempus.log $o/tempus.out 2>/dev/null | grep '^WHY' | sort -u
    for f in $o/*.rpt; do echo "$(basename $f): $(grep -m1 -E 'Slack Time' $f) | $(grep -m1 Beginpoint $f)"; done ;;
lec_g2g)  # Genus netlist vs layout netlist, as V2-13 (lec_soc/g2g_v2_12)
    need $G/soc_top_netlist.v $N/soc_top_pnr.v
    GOLDEN=$G/soc_top_netlist.v REVISED=$N/soc_top_pnr.v LEC_DIR=$W/lec_g2g bash lec/run_lec_g2g.sh ;;
lec_rtl)  # RTL main vs Genus netlist, as V2-12 (lec_soc/v2_12), no -define (CORE1=0, EXTRA=0)
    need $G/soc_top_netlist.v $G/summary.txt
    env -u EXTRA -u CORE1 SRC_DIR=$G LEC_DIR=$W/lec_rtl bash lec/run_lec_soc.sh ;;
lec_rtl_pnr)  # RTL main vs layout netlist directly (not tried before)
    need $N/soc_top_pnr.v $G/summary.txt
    mkdir -p $W/lec_src && cp $N/soc_top_pnr.v $W/lec_src/soc_top_netlist.v && cp $G/summary.txt $W/lec_src/
    env -u EXTRA -u CORE1 SRC_DIR=$W/lec_src LEC_DIR=$W/lec_rtl_pnr bash lec/run_lec_soc.sh ;;
pv)     # Pegasus DRC, antenna, LVS, same scripts as pv_signoff_v2_12
    need "$DB" $RUN/innovus.log
    PV_DB=$R/$DB PV_TAG=v214_$TAG bash pnr/run_pv_stream.sh
    gds=pnr/run_pv_stream_v214_$TAG/soc_top_pv.gds; need $gds
    PV_GDS=$gds PV_TAG=v214_$TAG PV_MACRO_LOG=$R/$RUN/innovus.log bash pnr/run_pegasus.sh
    PV_GDS=$gds PV_TAG=v214_$TAG PV_MACRO_LOG=$R/$RUN/innovus.log PV_FLOW=ant bash pnr/run_pegasus.sh
    PV_DB=$R/$DB PV_GDS=$gds PV_TAG=v214_$TAG bash pnr/run_pv_lvs.sh ;;
sdf)    # Tempus SDF: soc_top_hold.sdf (av_hold) and soc_top_setup.sdf (av_setup)
    need $N/soc_top_pnr.v $N/soc_top.spef
    make sdf-soc-hold GLS_PNR=$N GLS_SDF_DIR=$W/sdf ;;
gls_bench)  # 3 benchmarks, Innovus SDF, slow model with specify, SAIF for power
    need_bench
    gls $W/gls_sdf_max_bench $N/soc_top.sdf MAXIMUM $STR/slow_vdd1v0_basicCells.v "$BENCH3" SAIF=1 ;;
gls_all)    # Every test with an image + 3 benchmarks (BENCH=1), SAIF=1
    need_bench
    gls $W/gls_sdf_max_all $N/soc_top.sdf MAXIMUM $STR/slow_vdd1v0_basicCells.v "$(tests_with_images)" SAIF=1 ;;
gls_min)    # Hold corner: Tempus av_hold SDF, fast model, MINIMUM
    gls $W/gls_sdf_min $W/sdf/soc_top_hold.sdf MINIMUM $STR/fast_vdd1v0_basicCells.v "$(tests_with_images)" ;;
power|power_meas)  # Innovus power after layout from the SAIF of gls_bench, clock 10 ns
    act=$W/gls_sdf_max_bench; need "$DB" $N/soc_top.spef $act/saif
    s=power/run_power_post.sh; o=power/run_post_v214_$TAG
    [ $STEP = power_meas ] && { s=power/run_power_post_meas.sh; o=power/run_post_meas_v214_$TAG; need $s; }
    DB=$DB PNR=$N ACT_DIR=$act OUT=$o PERIOD=10 MEAS_PERIOD=10 T="$BENCH3" bash $s ;;
dbg)    # Task 4: 5000 cycles of the V2-12 layout with its SDF, Stratus model vs PDK model
    P=${P:-/home/s23521043/rv32i-phuc/pnr/out_soc_v2_12}
    B=tb/core/out/bench_soc/coremark_rv32im
    need $P/soc_top_pnr.v $P/soc_top.sdf $STR/slow_vdd1v0_basicCells.v $B.imem.hex
    ls -la --time-style=long-iso $P/soc_top_pnr.v $P/soc_top.sdf $P/soc_top.spef
    grep -nE 'u_rst_(meta|sync)_q_reg|u_core_if_pc_q_reg\[2\] ' $P/soc_top_pnr.v | head -4
    for c in CLKBUFX3 CLKBUFX6 DLY1X1 INVX1 BUFX3 DFFRHQX1; do
        printf '  %-9s ' $c
        awk -v c=$c '$1 == "module" { m = $2; sub(/[ (].*/, "", m) } m == c && /specify/ { f = 1 }
                     END { print (f ? "specify" : "NO specify") }' $STR/slow_vdd1v0_basicCells.v
    done
    cat > $W/dbg.tcl <<'EOF'
proc v {s} { if {[catch {value $s} r]} { return "?" }; return $r }
set I0 {tb_soc.dut.\u_imem_u_sram_u_arr_g_multi.g_bank[0].u_mac }
set PC {tb_soc.dut.\u_core_if_pc_q_reg}
run
puts "DBG first stop (GLS_SAIF, reset release at 76 ns)"
for {set i 0} {$i < 40} {incr i} {
    set pc ""
    foreach k {6 5 4 3 2} { append pc [v "$PC\[$k\] .Q"] }
    puts "DBG $i rst_n=[v tb_soc.rst_n] meta=[v tb_soc.dut.u_rst_meta_q_reg.Q]\
 sync=[v tb_soc.dut.u_rst_sync_q_reg.Q] I0.CLK=[v "${I0}.CLK"] I0.CEN=[v "${I0}.CEN"]\
 I0.A=[v "${I0}.A"] I0.Q=[v "${I0}.Q"] pc\[6:2\]=$pc"
    run 10 ns
}
exit
EOF
    for m in stratus pdk; do
        lib=$STR/slow_vdd1v0_basicCells.v
        [ $m = pdk ] && lib=$HOME/PDK_GPDK45/lib/slow_vdd1v0_basiccells.v
        o=$W/dbg_$m
        env NETLIST=$P/soc_top_pnr.v SDF=$P/soc_top.sdf GLS_LIB=$lib HALF=5 T=coremark_rv32im \
            TIMEOUT=5000 TRACE=60 SAIF=1 OUT=$o bash scripts/gls_soc.sh
        (cd $o && xrun -64bit -R -snapshot gls_soc +imem=$R/$B.imem.hex +dmem=$R/$B.dmem.hex \
            +"$(cat $B.tohost)" +test=dbg +timeout=5000 -input $R/$W/dbg.tcl \
            -l $R/$W/dbg_$m.log > /dev/null 2>&1)
        echo "== $m: model $(grep -oE '[^ ]*basic[Cc]ells\.v' $o/elab.log | sort -u | head -1)"
        grep -oE '\*[WE],SDF[A-Z]+' $o/elab.log | sort | uniq -c
        grep -E '^TRACE (1|2|5|10|20|40|60) ' $o/coremark_rv32im.log
        grep '^DBG' $W/dbg_$m.log | sed -n '1,4p;12p;24p;41p'
    done ;;
*)  echo "ERROR: unknown step $STEP"; exit 1 ;;
esac
