#!/bin/bash
# eco_v212.sh - V2-13 layout of Phuc: Tempus at 6.8 ns, then an ECO of its 5 max_tran nets and
# the sign-off of the ECO layout (N36, 13/12, asked by Phat).
# Usage: bash ~/n36/eco_v212.sh <step>     no step: print the two queue commands
#   sta68    Tempus 4 views at 6.8 ns on the V2-13 layout as it is, base and unc
#   eco      copy the V2-13 database, resize the drivers of the 5 nets, reroute, write the files
#   signoff  every check of the ECO layout (needs a finished eco step)
#   all      eco, then signoff (one queue job)
# Works in ~/v212_eval and only reads ~/rv32i-phuc. Tag of the ECO layout: v212eco.
# FORCE=1 runs the eco step again when a finished one exists.
set -u
export LC_ALL=C
STEP=${1:-help}
R=$HOME/v212_eval
PH=$HOME/rv32i-phuc
P=$PH/pnr/out_soc_v2_12
PDB=$PH/pnr/run_soc_v2_12/DBS/route.enc.dat     # final V2-13 database (0 DRC, so no route_drcfix)
PNET=$PH/syn/out_soc/soc_top_netlist.v          # Genus netlist, golden of lec_soc/g2g_v2_12
V214=$HOME/n36/v214.sh
TAG=v212eco
RUN=$R/pnr/run_soc_v214_$TAG
OUT=$R/pnr/out_soc_v214_$TAG
SYN=$R/syn/out_soc_v212
PERIOD=6.667
PERIOD68=6.8
IR_TECH_FILE=/home/eda/library/cadence/gpdk045_v_6_0/qrc/typical/qrcTechFile

die() { echo "ERROR: $*"; exit 1; }
now() { date '+%d/%m %H:%M:%S'; }
need() { for f in "$@"; do [ -s "$f" ] || [ -d "$f" ] || die "missing input $f"; done; }

# soc.sdc with another period, the same replacement as syn/scripts/synth_soc.tcl
mk_sdc() {  # mk_sdc <period> <file>
    sed "s/^set SOC_PERIOD .*/set SOC_PERIOD $1/" "$R/syn/constraints/soc.sdc" > "$2"
    [ "$(grep -c "^set SOC_PERIOD $1\$" "$2")" = 1 ] || die "SOC_PERIOD not replaced in $2"
}

# One line per view and path group: WNS:TNS:paths. summary.txt leaves out the ICG enable group
show_sta() {  # show_sta <analysis_summary.rpt>
    [ -s "$1" ] || { echo "  (no $1)"; return 1; }
    awk '/^REPORT ANALYSIS SUMMARY/ { match($0, /View:[A-Za-z_0-9]+/); v = substr($0, RSTART + 5, RLENGTH - 5) }
         /^GroupType:/ { g = $1; sub(/GroupType:/, "", g) }
         /^ +-?[0-9.]+:-?[0-9.]+:[0-9]+ / { n++; printf "  %-14s %-10s %s\n", v, g, $1 }
         END { if (!n) print "  no violating group in any view" }' "$1"
}

tempus_run() {  # tempus_run <netlist> <spef> <sdc> <base|unc> <output folder>
    local us= uh= rc
    [ "$4" = unc ] && { us=0.05; uh=0.03; }
    need "$1" "$2" "$3"
    rm -rf "$5"; mkdir -p "$5"
    (cd "$R" && env NETLIST="$1" SPEF="$2" SDC="$3" VIEWS=cross UNC_SETUP=$us UNC_HOLD=$uh \
        STA_OUT="$5" make sta-soc)
    rc=$?
    cp "$R/sta/run_soc/tempus.log" "$5/" 2>/dev/null
    show_sta "$5/analysis_summary.rpt"
    return $rc
}

check_phuc_untouched() {
    local f
    f=$(find "$P" "$PH/pnr/run_soc_v2_12" "$PH/syn/out_soc" -newer "$STAMP" 2>/dev/null | head -5)
    [ -z "$f" ] && echo "Inputs in $PH: unchanged" || { echo "WARNING: changed during this job:"; echo "$f"; }
    rm -f "$STAMP"
}

# ---- sta68 ---------------------------------------------------------------------------------
do_sta68() {
    local u rc=0
    need "$P/soc_top_pnr.v" "$P/soc_top.spef"
    mkdir -p "$SYN"
    mk_sdc $PERIOD68 "$SYN/soc_6p8.sdc"
    for u in base unc; do
        echo "== $(now) Tempus V2-13 at $PERIOD68 ns, $u"
        tempus_run "$P/soc_top_pnr.v" "$P/soc_top.spef" "$SYN/soc_6p8.sdc" $u "$R/sta/out_v212_p68_$u" || rc=1
    done
    echo "Expected from the 6.667 ns runs (setup + 0.133): base about +0.021, unc about +0.121"
    return $rc
}

# ---- eco -----------------------------------------------------------------------------------
write_eco_tcl() {
    cat > "$RUN/eco_v212.tcl" <<'EOF'
# eco_v212.tcl - ECO of the 5 max_tran nets of the V2-13 layout (written by eco_v212.sh).
# Same steps as appendix/pnr_soc_p9/eco/scripts/eco_p9.tcl, but the drivers are resized one by
# one instead of optDesign -drv, so no other cell is optimized.
set REPO $env(ECO_REPO)
source $REPO/pnr/scripts/config.tcl
set TOP soc_top
set OUT $env(ECO_OUT)
set RPT $OUT/reports
file mkdir $RPT

proc ecolog {msg} {
    puts "ECO: $msg"
    set fp [open $::OUT/eco_steps.txt a]
    puts $fp "ECO: $msg"
    close $fp
}
# Run a command, log the result, return 1 when it worked
proc step {cmd} {
    if {[catch {uplevel #0 $cmd} msg]} { ecolog "FAIL $cmd : $msg" ; return 0 }
    ecolog "OK   $cmd"
    return 1
}
# First command of the list that works (option names differ between versions)
proc step_any {cmds} {
    foreach c $cmds { if {[step $c]} { return 1 } }
    return 0
}
# Take the report procs of run_all.tcl as they are, so the reports have the same format
proc load_procs {file names} {
    set fp [open $file r]
    set txt [read $fp]
    close $fp
    set buf ""
    foreach line [split $txt \n] {
        if {$buf eq ""} {
            if {![regexp {^proc (\S+) } $line -> n] || [lsearch -exact $names $n] < 0} { continue }
        }
        append buf $line \n
        if {[info complete $buf]} {
            uplevel #0 $buf
            set buf ""
        }
    }
    foreach n $names {
        if {[llength [info procs ::$n]] == 0} { error "proc $n not found in $file" }
    }
}
# dbGet returns a list, so a name with brackets comes back in braces. Brackets are also pattern
# characters: match them with ? and compare the exact name afterwards
proc inst_ptr {name} {
    set pat [string map {\[ ? \] ?} $name]
    foreach p [dbGet -e -p top.insts.name $pat] {
        if {[lindex [dbGet $p.name] 0] eq $name} { return $p }
    }
    return ""
}
proc inst_cell {name} {
    set p [inst_ptr $name]
    if {$p eq ""} { return "" }
    return [lindex [dbGet $p.cell.name] 0]
}
# Nets listed in the .tran report of timeDesign: their lines start in column 0
proc tran_nets {dir} {
    set f [lindex [glob -nocomplain $dir/*_postRoute.tran.gz $dir/*_postRoute.tran] 0]
    if {$f eq ""} { error "no .tran report in $dir" }
    if {[string match *.gz $f]} { set txt [exec gzip -dc $f] } else {
        set fp [open $f r]
        set txt [read $fp]
        close $fp
    }
    set nets {}
    foreach line [split $txt \n] {
        if {[regexp {^([^#* \t]\S*)\s*$} $line -> n]} { lappend nets $n }
    }
    return $nets
}

# Net, driver, driver cell of V2-13, what to try in order (appendix/pnr_soc_v2_12/postroute_tran.txt)
# Limit 0.280 ns. Falling slew: n_283 0.389, n_316 0.360, cur_src[10] 0.299, n_230 0.292, n_36 0.282
set ECO_NETS {
    {u_imem_g_boot.u_rom/n_283 u_imem_g_boot.u_rom/g12872 NAND3X1 {NAND3X2 NAND3X4 BUFFER}}
    {u_imem_g_boot.u_rom/n_316 u_imem_g_boot.u_rom/g12860 NAND2BX1 {NAND2BX2 NAND2BX4 BUFFER}}
    {g_dma.u_dma_cur_src[10] g_dma.u_dma_cur_src_reg[10] DFFRHQX1 {DFFRHQX2 DFFRHQX4 BUFFER}}
    {u_core_g_md.u_muldiv_mul_78_52_n_230 u_core_g_md.u_muldiv_mul_78_52_g14876 AOI22X1 {AOI22X2 AOI22X4 BUFFER}}
    {u_core_u_alu_srl_32_285_n_36 u_core_u_alu_srl_32_285_g3967 AOI22X1 {AOI22X2 AOI22X4 BUFFER}}
}
set ECO_BUF BUFX4

if {[catch {load_procs $REPO/pnr/scripts/run_all.tcl \
                {try_cmd worst_slack slack_reports pd_checks fix_drc_boxes}} msg]} {
    ecolog "STOP: $msg"
    exit 1
}
if {![step [list restoreDesign $env(ECO_DB) $TOP]]} { ecolog "STOP: no database" ; exit 1 }

# Wrong database or netlist: stop before any change
set bad 0
foreach e $ECO_NETS {
    lassign $e net inst old cands
    set c [inst_cell $inst]
    ecolog "before: $net driver $inst is [expr {$c eq "" ? "NOT FOUND" : $c}] (report: $old)"
    if {$c ne $old} { incr bad }
}
if {$bad} { ecolog "STOP: $bad driver(s) differ from the V2-13 report" ; exit 1 }

# Modes of run_all.tcl, set again in case the database did not keep them
step {setDelayCalMode -SIAware true}
step {setNanoRouteMode -routeTopRoutingLayer 9}
step {setRouteMode -earlyGlobalMaxRouteLayer 9}
step_any {{setNanoRouteMode -route_with_timing_driven true -route_with_si_driven true}
          {setNanoRouteMode -routeWithTimingDriven true -routeWithSiDriven true}}

file delete -force $RPT/slack_summary.txt
step "timeDesign -postRoute -outDir $RPT/preeco_setup"
step "slack_reports $RPT preeco_async"
if {[catch {tran_nets $RPT/preeco_setup} before]} { ecolog "FAIL $before" ; set before {} }
ecolog "max_tran nets before: [llength $before] (V2-13 report: 5): $before"

# Fillers cover every row, so a larger cell has no room until they are gone
step {deleteFiller -prefix FILLER}

# Up to 3 rounds. A net moves to its next candidate only when it still violates after reroute
array set pos {}
foreach e $ECO_NETS { set pos([lindex $e 0]) 0 }
set todo $ECO_NETS
for {set round 1} {$round <= 3 && [llength $todo] > 0} {incr round} {
    ecolog "---- round $round, [llength $todo] net(s)"
    step {setEcoMode -batchMode true}
    foreach e $todo {
        lassign $e net inst old cands
        set done 0
        while {!$done && $pos($net) < [llength $cands]} {
            set new [lindex $cands $pos($net)]
            incr pos($net)
            if {$new eq "BUFFER"} {
                set done [step [list ecoAddRepeater -net $net -cell $ECO_BUF]]
            } elseif {[dbGet -e head.libCells.name $new] eq ""} {
                ecolog "cell $new is not in the library, next candidate"
            } else {
                set done [step [list ecoChangeCell -inst $inst -cell $new]]
            }
        }
        if {!$done} { ecolog "FAIL no candidate left for $net" }
    }
    step {setEcoMode -batchMode false}
    step_any {{refinePlace -eco true} {refinePlace -preserveRouting true} refinePlace}
    step "checkPlace $RPT/placement_check.rpt"
    step ecoRoute
    step "timeDesign -postRoute -outDir $RPT/eco_round$round"
    if {[catch {tran_nets $RPT/eco_round$round} left]} {
        ecolog "FAIL $left"
        break
    }
    ecolog "max_tran nets after round $round: [llength $left]: $left"
    set next {}
    foreach e $todo { if {[lsearch -exact $left [lindex $e 0]] >= 0} { lappend next $e } }
    set todo $next
}
foreach e $ECO_NETS {
    lassign $e net inst old cands
    ecolog "after: $net driver $inst $old -> [inst_cell $inst]"
}

# Filler back and DRC, as in run_all.tcl
step {addFiller -cell [dbGet [dbGet -p head.libCells.name FILL*].name] -prefix FILLER}
step "verify_drc -report $RPT/drc.rpt"
if {[catch {fix_drc_boxes $RPT/drc.rpt $RPT/drc_after_eco.rpt} nfix]} {
    ecolog "FAIL fix_drc_boxes: $nfix"
} else {
    ecolog "ecoRoute -fix_drc on $nfix box(es)"
}
# v214.sh reads DBS/route.enc.dat. The V2-13 copy stays in DBS/v213_orig/
set saved [step {saveDesign DBS/route.enc}]

# Reports, same commands and names as run_all.tcl
step "pd_checks $RPT/pd_checks.rpt {$DONT_USE_CELLS $CTS_DONT_USE}"
step "verifyConnectivity -report $RPT/connectivity.rpt"
step_any [list "verifyProcessAntenna -reportfile $RPT/antenna.rpt" \
               "verifyProcessAntenna -report $RPT/antenna.rpt"]
step "timeDesign -postRoute -outDir $RPT/postroute_setup"
step "timeDesign -postRoute -hold -outDir $RPT/postroute_hold"
step "slack_reports $RPT postroute_async"
step "reportGateCount -outfile $RPT/area.rpt"
step "report_power -outfile $RPT/power.rpt"
step "summaryReport -outdir $RPT/summary"
if {[catch {tran_nets $RPT/postroute_setup} left]} { ecolog "FAIL $left" ; set left unknown }
ecolog "max_tran nets in the final database: [llength $left] $left"

# Output files, same commands as run_all.tcl. The DEF is extra, run_all.tcl writes none
step "saveNetlist $OUT/${TOP}_pnr.v"
step "saveNetlist $OUT/${TOP}_pnr_pg.v -includePowerGround"
step extractRC
step "rcOut -spef $OUT/${TOP}.spef -rc_corner rc_typ"
step "write_sdf -view av_setup $OUT/${TOP}.sdf"
step "defOut -floorplan -netlist -routing $OUT/${TOP}.def"
if {$GDS_MAP ne ""} {
    set cmd [list streamOut $OUT/${TOP}.gds -mapFile $GDS_MAP]
    if {$CELL_GDS ne ""} { lappend cmd -merge $CELL_GDS }
    step [concat $cmd {-units 2000 -mode ALL}]
} else {
    ecolog "FAIL GDS_MAP is empty, no GDS was written"
}
if {$saved} { ecolog "finished" }
exit
EOF
}

do_eco() {
    local f n
    if [ -f "$OUT/ECO_DONE" ] && [ "${FORCE:-0}" != 1 ]; then
        echo "ECO already finished ($(cat "$OUT/ECO_DONE")), FORCE=1 to run it again"
        return 0
    fi
    command -v innovus > /dev/null || die "innovus not found"
    need "$PDB" "$P/soc_top_pnr.v"
    [ -e "${PDB%/*}/route_drcfix.enc.dat" ] &&
        echo "WARNING: route_drcfix.enc.dat exists next to route.enc.dat, check which one is the final layout"
    # Both folders belong to this script only (tag v212eco), so a stopped run is cleaned first
    rm -rf "${RUN:?}" "${OUT:?}"
    mkdir -p "$RUN/DBS/v213_orig" "$OUT/reports"
    # -L: real copies, so nothing in the new database points back into the folder of Phuc
    cp -rL "$PDB" "$RUN/DBS/v213_orig/" || die "copy of $PDB failed (disk quota?)"
    chmod -R u+w "$RUN/DBS/v213_orig"
    echo "Database copy: $(du -sh "$RUN/DBS/v213_orig" | cut -f1)"
    write_eco_tcl
    echo "== $(now) Innovus ECO, log $RUN/innovus.log"
    (cd "$RUN" && env ECO_REPO="$R" ECO_OUT="$OUT" ECO_DB="$RUN/DBS/v213_orig/route.enc.dat" \
        innovus -batch -files eco_v212.tcl -log innovus.log < /dev/null > innovus.out 2>&1)
    echo "== $(now) Innovus ended, steps:"
    cat "$OUT/eco_steps.txt" 2>/dev/null || echo "(no eco_steps.txt)"
    echo "== Errors in the log (first 15)"
    grep -hE '\*\*ERROR' "$RUN"/innovus.log | head -15

    grep -q '^ECO: finished' "$OUT/eco_steps.txt" 2>/dev/null || die "the ECO did not finish, see $RUN/innovus.log"
    need "$RUN/DBS/route.enc.dat" "$OUT/soc_top_pnr.v" "$OUT/soc_top.spef" "$OUT/reports/slack_summary.txt"
    # run_pegasus.sh reads the macro places from placeInstance lines of innovus.log. An ECO log
    # has none, so write them from the pd_checks.rpt of this layout
    sed -nE 's/^Macro (\{[^}]*\}|[^ ]+) at \{([^}]*)\} ([A-Z0-9]+).*/placeInstance \1 \2 \3 -fixed/p' \
        "$OUT/reports/pd_checks.rpt" 2>/dev/null >> "$RUN/innovus.log"
    n=$(grep -c '^placeInstance' "$RUN/innovus.log")
    [ "$n" = 8 ] || echo "WARNING: $n macro places found for Pegasus, expected 8"
    for f in tran summary; do
        gzip -dc "$OUT/reports/postroute_setup/soc_top_postRoute.$f.gz" > "$OUT/reports/postroute_$f.txt" 2>/dev/null
    done
    echo "== Cells changed, V2-13 against ECO (number of instances per cell type)"
    diff <(cell_count "$P/soc_top_pnr.v") <(cell_count "$OUT/soc_top_pnr.v")
    echo "== Slack, before (preeco) and after (postroute)"
    cat "$OUT/reports/slack_summary.txt"
    awk '/^stage=postroute_async/ && match($0, /hold_ns=-/) { print "WARNING: hold is negative after the ECO" }' \
        "$OUT/reports/slack_summary.txt"
    echo "== max_tran after the ECO"
    grep -vE '^#' "$OUT/reports/postroute_tran.txt"
    echo "== Placement and Innovus DRC after the ECO (the last DRC report counts)"
    grep -iE 'overlap|unplaced|orientation|violat' "$OUT/reports/placement_check.rpt" 2>/dev/null | head -8
    for f in drc drc_after_eco; do
        [ -f "$OUT/reports/$f.rpt" ] && echo "$f.rpt: $(grep -c 'Bounds' "$OUT/reports/$f.rpt") error(s)"
    done
    now > "$OUT/ECO_DONE"
}
cell_count() { grep -oE '^ *[A-Z][A-Z0-9]*X[0-9L]+ ' "$1" | tr -d ' ' | sort | uniq -c; }

# ---- signoff -------------------------------------------------------------------------------
RESULT=""
run_step() {  # run_step <name> <command...>: log in OUT/signoff_<name>.log, go on after a failure
    local name=$1 s rc; shift
    s=$(date +%s)
    echo; echo "== $(now) $name"
    "$@" 2>&1 | tee "$OUT/signoff_$name.log"
    rc=${PIPESTATUS[0]}
    RESULT+="$(printf '%-6s %-6s %d min' "$name" "$([ "$rc" = 0 ] && echo ran || echo FAILED)" $((($(date +%s) - s + 30) / 60)))"$'\n'
}
v214() { NT=v212 bash "$V214" "$1" $TAG; }
sta_667() {     # v214.sh returns 0 even when Tempus wrote nothing
    v214 sta
    [ -s "$R/sta/run_soc_v214_$TAG/base/summary.txt" ] && [ -s "$R/sta/run_soc_v214_$TAG/unc/summary.txt" ]
}
lec_g2g() { v214 lec_g2g; grep -q 'Compare Results: *PASS' "$R/syn/v214_$TAG/lec_g2g/lec.txt"; }
sta_eco68() {
    local u rc=0
    for u in base unc; do
        echo "-- $PERIOD68 ns, $u"
        tempus_run "$OUT/soc_top_pnr.v" "$OUT/soc_top.spef" "$SYN/soc_6p8.sdc" $u \
            "$R/sta/out_${TAG}_p68_$u" || rc=1
    done
    return $rc
}
ir_static() {
    # run_ir.sh names its folder after IR_ACT only. 0.10 is the same activity as 0.1 but keeps
    # the results of the other layouts in power/run_ir_act0.1
    local src=$R/power/run_ir_act0.10 dst=$R/power/run_ir_${TAG}_act0.1
    rm -rf "$src" "$dst"
    (cd "$R" && env IR_DB="$RUN/DBS/route.enc.dat" IR_ACT=0.10 IR_PERIOD=$PERIOD \
        IR_TECH=$IR_TECH_FILE bash power/run_ir.sh)
    [ -d "$src" ] && mv "$src" "$dst"
    [ -n "$(find "$dst" -name VDD.main.rpt 2>/dev/null | head -1)" ]
}
do_signoff() {
    local u f
    [ -f "$OUT/ECO_DONE" ] || die "no finished ECO, run the eco step first"
    need "$V214" "$PNET" "$RUN/DBS/route.enc.dat"
    grep -qF 'NT=${NT:-$TAG}' "$V214" || die "$V214 does not take NT for an unknown tag yet (fix of 11/12)"
    [ ! -e "$RUN/DBS/route_drcfix.enc.dat" ] || die "route_drcfix.enc.dat in $RUN/DBS, v214.sh would check that one"
    [ "$(grep -cE '^ *sram_2k_macro ' "$PNET")" = 8 ] || die "$PNET does not have 8 macros, not the V2-12 netlist"
    mkdir -p "$SYN"
    ln -sfn "$PNET" "$SYN/soc_top_netlist.v"
    mk_sdc $PERIOD "$SYN/soc_run.sdc"
    mk_sdc $PERIOD68 "$SYN/soc_6p8.sdc"
    cmp -s "$SYN/soc_run.sdc" "$R/appendix/synth_soc_v2_12/soc_run.sdc" ||
        echo "WARNING: soc_run.sdc differs from the SDC of the V2-12 Genus run"

    run_step sta sta_667
    run_step sta68 sta_eco68
    run_step pv v214 pv
    run_step lec lec_g2g
    run_step ir ir_static

    echo; echo "==================== $TAG summary $(now)"
    printf '%s' "$RESULT"
    for u in base unc; do
        f=$R/sta/run_soc_v214_$TAG/$u
        echo "-- $PERIOD ns $u: $(cat "$f/summary.txt" 2>/dev/null)"; show_sta "$f/analysis_summary.rpt"
        f=$R/sta/out_${TAG}_p68_$u
        echo "-- $PERIOD68 ns $u: $(cat "$f/summary.txt" 2>/dev/null)"; show_sta "$f/analysis_summary.rpt"
    done
    echo "-- V2-13 for comparison: 6.667 ns setup -0.112 / -0.012, DRC 57, antenna 27, LVS MATCH, IR 1.47 mV"
    for f in drc ant; do
        echo "$f: $(head -1 "$R/pnr/run_pv_${f}_v214_$TAG/summary.txt" 2>/dev/null)"
    done
    echo "lvs: $(grep -h 'Run Result' "$R/pnr/run_pv_lvs_v214_$TAG"/*.cls 2>/dev/null | head -1)"
    echo "lec: $(grep -hE '^ *(Equivalent|Non-equivalent|Abort) |Compare Results:' "$R/syn/v214_$TAG/lec_g2g/lec.txt" 2>/dev/null | tr -s ' ' | tail -4 | tr '\n' ',')"
    f=$(find "$R/power/run_ir_${TAG}_act0.1" -name VDD.main.rpt 2>/dev/null | head -1)
    [ -n "$f" ] && grep -m2 -E 'IR drop: |Number of Violations' "$f"
}

# ---- main ----------------------------------------------------------------------------------
case $STEP in
sta68|eco|signoff|all)
    cd "$R" || die "no $R"
    echo "== eco_v212.sh $STEP, $(now), commit $(git log -1 --format=%h)"
    mkdir -p "$R/sta"
    STAMP=$(mktemp) || die "mktemp failed"
    rc=0
    case $STEP in
        sta68)   do_sta68 || rc=1 ;;
        eco)     do_eco ;;
        signoff) do_signoff ;;
        all)     do_eco; do_signoff ;;
    esac
    check_phuc_untouched
    echo "== eco_v212.sh $STEP ended $(now)"
    exit $rc ;;
esac

# No step: the two queue commands. The order in the queue does not matter, each job makes its own inputs
cat <<'EOF'
Paste these two lines:

~/bin/qsub_n36.sh v212_sta68 'bash ~/n36/eco_v212.sh sta68'
~/bin/qsub_n36.sh v212_eco 'bash ~/n36/eco_v212.sh all'

Time (1 CPU). m = measured on this server in an earlier run, e = estimate:
  sta68    Tempus 2 runs                           about 3 min   (m: 1 to 1.5 min per run, 10/12)
  eco      copy, restore, 1 to 3 rounds, files     15 to 40 min  (e)
  signoff  Tempus 6.667 and 6.8 ns, 4 runs         about 6 min   (m)
           stream, DRC, antenna, LVS               about 10 min  (m: under 2 min per step)
           LEC netlist against netlist             1 to 5 min    (m: under 1 min on V1)
           static IR at activity 0.1               about 5 min   (m: a few minutes)
  v212_eco in total                                40 to 70 min  (e)
EOF
