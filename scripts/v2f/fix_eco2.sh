#!/bin/bash
# fix_eco2.sh - fix the Pegasus via stack (VIAk) and antenna errors and the hold of a V2 layout by
# an Innovus ECO, then run every check again (N36, 14/12).
# Usage: bash ~/n36/fix_eco2.sh <src_tag> <new_tag> <step>
#   A: v212eco v212eco2     B: opt52 opt52fix     C: v2c2 v2c2fix (two cores, layout of Phuc)
#   step: probe | eco | pv | sta | signoff | gls | all   (all = eco pv sta signoff gls, no probe)
#   probe saves nothing. It tries every command whose syntax is not sure and prints an OK/FAIL table
# Each step needs the step before it. A failed step makes the later ones skip, and rc is not 0.
# Optional environment:
#   PERIODS    Tempus periods in ns (A "6.75 6.8 6.85 6.9", B "5.80 5.85 5.90 5.95 6.00 6.10",
#              C "7.2 7.3 7.4 7.5 7.6")
#   TARGET     period of the Innovus session in ns (A 6.75, B 5.90, C 7.2)
#   ANT_MODES  antenna fix of round 1 and round 2, from diode, layer, buffer, none
#              (default "buffer layer"). diode: ANTENNA cell at the receiver next to the error box.
#              layer: top routing layer below the layer of the error. buffer: BUFX4 in the middle
#              of the long wire, next to the output pin when an SRAM macro drives the net. A clock net
#              never gets a buffer, it gets the layer method, or it stays and the summary names it
#   VIA_CAP    top routing layer of the nets with a via stack error (default 5, 0 = leave them)
#   TRAN_LIMIT max_tran nets allowed at the end of the ECO (default 0)
#   SRC_DB     C only: source database (default: newest DBS/route*.enc.dat of run_soc_v2c2)
#   GLS_CORNERS  C only: "max min" (default), or one of them. GLS_CORNERS=min with step gls runs
#              only the min corner and keeps the max results
#   DUAL_IMG   C only: folder with the dual_*.hex and .tohost files (default: search in ~/*/)
# Works in ~/v212_eval. Only reads ~/rv32i-phuc and the folders of the source tag. Every output
# has the new tag in its path: pnr/fix_<new>/ (state, logs, SDC, rounds), pnr/run_soc_v214_<new>/,
# pnr/out_soc_v214_<new>/, pnr/run_pv_*_v214_<new>/, sta/out_<new>_p*/, syn/v214_<new>/,
# power/run_ir_<new>_act0.1/, power/run_post_meas_v214_<new>/. C also has pnr/run_*_v214_<new>_src/
# (copy of the source and its Pegasus run) and syn/out_soc_<new>/ (copy of the Genus netlist). The
# only other files it writes are missing dual_* images in tb/soc/out/soc/fw/.
set -u
export LC_ALL=C
die() { echo "ERROR: $*"; exit 1; }
[ $# = 3 ] || { sed -n '2,/^set -u/p' "$0" | sed '$d'; exit 1; }
SRC=$1; NEW=$2; STEP=$3

# CORE1=1 in the environment of make changes BUILD_KEY of the Makefile, which deletes every memory
# image (docs/sta_results.md 10.6). Only gls_soc.sh of layout C gets it
unset CORE1 EXTRA

PH=$HOME/rv32i-phuc
NM=8                 # SRAM macros
ST=$SRC              # Tag of the source in the folder names
case $SRC in
v212eco) KIND=A; NT=v212;  TARGET=${TARGET:-6.75}; PERIODS=${PERIODS:-6.75 6.8 6.85 6.9}; REFP=6.8 ;;
opt52)   KIND=B; NT=opt52; TARGET=${TARGET:-5.90}
         PERIODS=${PERIODS:-5.80 5.85 5.90 5.95 6.00 6.10}; REFP= ;;
v2c2)    KIND=C; NT=$NEW; NM=9; ST=${NEW}_src; TARGET=${TARGET:-7.2}
         PERIODS=${PERIODS:-7.2 7.3 7.4 7.5 7.6}; REFP=
         C_RUN=$PH/pnr/run_soc_v2c2; C_OUT=$PH/pnr/out_soc_v2c2; C_SYN=$PH/syn/out_soc_core1_bak
         C_DB=${SRC_DB:-$(ls -dt "$C_RUN"/DBS/route*.enc.dat 2>/dev/null | head -1)} ;;
*) die "source tag must be v212eco, opt52 or v2c2" ;;
esac
export NT
[[ $NEW =~ ^[a-z0-9_]{5,}$ ]] || die "bad new tag '$NEW'"
[[ "$SRC" != *"$NEW"* ]] || die "the new tag must differ from the source tag"
case $STEP in probe|eco|pv|sta|signoff|gls|all) ;; *) die "unknown step $STEP" ;; esac
for p in $TARGET $PERIODS; do [[ $p =~ ^[0-9]+(\.[0-9]+)?$ ]] || die "bad period '$p'"; done

R=$HOME/v212_eval
V214=$HOME/n36/v214.sh
F=$R/pnr/fix_$NEW
RUN=$R/pnr/run_soc_v214_$NEW
OUT=$R/pnr/out_soc_v214_$NEW
W=$R/syn/v214_$NEW
SRUN=$R/pnr/run_soc_v214_$ST
SDB=$SRUN/DBS/route.enc.dat
[ $KIND != C ] || SDB=$SRUN/DBS/$(basename "${C_DB:-none}")
GOLD=$R/syn/out_soc_$NT/soc_top_netlist.v
IR=$R/power/run_ir_${NEW}_act0.1
POST=$R/power/run_post_meas_v214_$NEW
SUM=$F/summary_$NEW.txt
IR_TECH_FILE=/home/eda/library/cadence/gpdk045_v_6_0/qrc/typical/qrcTechFile
ANT_DECK=/home/eda/library/cadence/gpdk045_v_6_0/pvs/pvlAnt.rul
STR=/home/eda/cadence/STRATUS2401/share/stratus/techlibs/GPDK045/gsclib045_svt/verilog
PDK=${PDK_DIR:-$HOME/PDK_GPDK45}
ANT_MODES=${ANT_MODES:-buffer layer}
VIA_CAP=${VIA_CAP:-5}
TRAN_LIMIT=${TRAN_LIMIT:-0}
GLS_CORNERS=${GLS_CORNERS:-max min}
for c in $GLS_CORNERS; do case $c in max|min) ;; *) die "GLS_CORNERS takes max and min" ;; esac; done
SKIPF=$F/skip.txt    # Commands that ended an Innovus session (name and options), not used again
BUDGET=410          # Minutes for one job. The goal is 7 h, the queue stops a job at 8 h
ECO_MAX=110         # Minutes for one Innovus session
T0=$(date +%s)

# ---- helpers -------------------------------------------------------------------------------
now() { date '+%d/%m %H:%M:%S'; }
elapsed() { echo $((($(date +%s) - T0) / 60)); }
left() { local m=$((BUDGET - $(elapsed))); [ $m -gt 1 ] && echo $m || echo 1; }
need() { local f; for f in "$@"; do [ -s "$f" ] || [ -d "$f" ] || die "missing input $f"; done; }
rm_new() {  # Delete only paths of the new tag inside ~/v212_eval
    local d
    for d in "$@"; do
        case $d in "${R:?}"/*"${NEW:?}"*) rm -rf "${d:?}" ;; *) die "refuse to delete '$d'" ;; esac
    done
}
disk_ok() {
    local d u
    for d in "$R" "$HOME" /tmp; do
        u=$(df -P "$d" | awk 'NR == 2 { print $5 + 0 }')
        [ "${u:-100}" -lt 90 ] || die "disk of $d is ${u:-?}% full (limit 90%)"
    done
}
py() { env -u LD_LIBRARY_PATH python3 -I "$@"; }
lt() { awk -v a="$1" -v b="$2" 'BEGIN { exit !(a + 0 < b + 0) }'; }
key() { sed -n "s/.*\b$2=\([^ ]*\).*/\1/p" "$1" 2>/dev/null | tail -1; }   # key <file> <name>
diodes_in() { grep -cE '^[[:space:]]*ANTENNA[[:space:]]' "$1" 2>/dev/null; }

# soc.sdc with another period, the same replacement as eco_v212.sh, never the SDC of Genus
mk_sdc() {  # mk_sdc <period>, prints the file name
    local f=$F/sdc/soc_$1.sdc
    mkdir -p "$F/sdc"
    sed "s/^set SOC_PERIOD .*/set SOC_PERIOD $1/" "$R/syn/constraints/soc.sdc" > "$f"
    [ "$(grep -c "^set SOC_PERIOD $1\$" "$f")" = 1 ] || { echo "SOC_PERIOD not replaced" >&2; return 1; }
    echo "$f"
}
show_sta() {  # show_sta <analysis_summary.rpt>: violating groups per view, rc 1 when there is one
    [ -s "$1" ] || { echo "  (no $1)"; return 1; }
    awk '/^REPORT ANALYSIS SUMMARY/ { match($0, /View:[A-Za-z_0-9]+/); v = substr($0, RSTART + 5, RLENGTH - 5) }
         /^GroupType:/ { g = $1; sub(/GroupType:/, "", g) }
         /^ +-?[0-9.]+:-?[0-9.]+:[0-9]+ / { split($1, a, ":")
                                            if (a[3] > 0) { n++; printf "  %-14s %-10s %s\n", v, g, $1 } }
         END { if (!n) print "  no violating group in any view"; exit (n > 0) }' "$1"
}
tempus_run() {  # tempus_run <netlist> <spef> <sdc> <base|unc> <output folder>
    local us= uh= rc
    [ "$4" = unc ] && { us=0.05; uh=0.03; }
    need "$1" "$2" "$3"
    rm_new "$5"; mkdir -p "$5"
    (cd "$R" && env NETLIST="$1" SPEF="$2" SDC="$3" VIEWS=cross UNC_SETUP=$us UNC_HOLD=$uh \
        STA_OUT="$5" timeout -k 60 30m make sta-soc)
    rc=$?
    cp "$R/sta/run_soc/tempus.log" "$5/" 2>/dev/null
    [ $rc = 0 ] && [ -s "$5/summary.txt" ]
}
v214() { (cd "$R" && timeout -k 60 "$(left)m" bash "$V214" "$1" "$NEW"); }
# Name, size and time of every source file, compared at the start and at the end of the job
inputs() {
    if [ $KIND = C ]; then set -- "$C_OUT" "$C_RUN" "$C_SYN"
    else set -- "$PH/pnr/out_soc_v2_12" "$PH/pnr/run_soc_v2_12" "$PH/syn/out_soc" "$SRUN" "$R/pnr/out_soc_v214_$SRC" \
        "$R/pnr"/run_pv_*_v214_"$SRC" "$R/sta/run_soc_v214_$SRC" "$R/syn/v214_$SRC" "$R/syn/out_soc_$NT"; fi
    find "$@" -printf '%p %s %T@\n' 2>/dev/null | sort
}
check_inputs_untouched() {
    local f
    f=$(inputs | diff "$STAMP" - | grep '^[<>]' | head -5)
    if [ -z "$f" ]; then echo "== Inputs ($PH and tag $SRC): unchanged, $(wc -l < "$STAMP") files"
    else echo "== WARNING: changed during this job:"; echo "$f"; fi
    rm -f "$STAMP"
}
# Pegasus totals. ant and drc come from "Total DRC Results" of Pegasus, lvs from the .cls report
pv_total() {  # pv_total <drc|ant> <tag>
    local d=$R/pnr/run_pv_$1_v214_$2 n
    n=$(sed -n 's/^Total DRC Results *: *\([0-9]*\).*/\1/p' "$d/result.sum" "$d/pegasus.log" 2>/dev/null | head -1)
    [ -n "$n" ] && [ -s "$d/soc_top.$1.ascii" ] && echo "$n" || echo none
}
pv_lvs() {
    ls "$R/pnr/run_pv_lvs_v214_$1"/*.cls > /dev/null 2>&1 || { echo "no report"; return; }
    grep -qhE 'Run Result +: +MATCH' "$R/pnr/run_pv_lvs_v214_$1"/*.cls 2>/dev/null && echo MATCH || echo "NOT MATCH"
}
pv_viak() { py "$F/rdb_boxes.py" count "$R/pnr/run_pv_drc_v214_$1/soc_top.drc.ascii"; }

# Parser of the Pegasus ASCII results (layout described in pnr/pv_drc_report.py)
write_py() {
    cat > "$F/rdb_boxes.py" <<'EOF'
"""rdb_boxes.py fix <ant.ascii> <drc.ascii>: one line per result for fix_eco2.tcl,
     "<rule> <metal layer, 0 for VIAk> {x0 y0 x1 y1} ..." in um. An antenna polygon is cut into
     rectangles, largest first, because the bounding box of a long wire also covers other nets.
   rdb_boxes.py count <drc.ascii>: number of VIAk results."""
import re
import sys

DATE = re.compile(r'^\s*(\d+)\s+(\d+)\s+\d+\s+[A-Z][a-z]{2}\s')
SHAPE = re.compile(r'^\s*[pe]\s+\d+\s+(\d+)\s*$')
PAIRS = re.compile(r'^\s*-?\d+(\s+-?\d+)+\s*$')


def results(path):
    with open(path) as f:
        lines = f.read().splitlines()
    dbu = float(lines[0].split()[1])
    rule, pts, out = None, None, []
    for i, ln in enumerate(lines[1:], 1):
        if i + 1 < len(lines) and DATE.match(lines[i + 1]):
            rule, pts = ln.strip(), None
        elif DATE.match(ln):
            continue
        elif SHAPE.match(ln):
            pts = []
            out.append((rule, pts))
        elif pts is not None and PAIRS.match(ln):
            v = [int(x) / dbu for x in ln.split()]
            pts.extend(zip(v[0::2], v[1::2]))
    return out


def rects(p):
    """Horizontal slabs of a rectilinear polygon."""
    edges = [(p[i], p[(i + 1) % len(p)]) for i in range(len(p))]
    ys = sorted({y for _, y in p})
    out = []
    for y0, y1 in zip(ys, ys[1:]):
        m = (y0 + y1) / 2
        xs = sorted(a[0] for a, b in edges if a[0] == b[0] and min(a[1], b[1]) < m < max(a[1], b[1]))
        out += [(x0, y0, x1, y1) for x0, x1 in zip(xs[0::2], xs[1::2])]
    return sorted(out, key=lambda r: -(r[2] - r[0]) * (r[3] - r[1]))


def bbox(p):
    xs, ys = [q[0] for q in p], [q[1] for q in p]
    return (min(xs), min(ys), max(xs), max(ys))


if sys.argv[1] == 'count':
    print(sum(1 for r, _ in results(sys.argv[2]) if r.startswith('VIAk')))
    sys.exit()
for rule, p in results(sys.argv[2]) + results(sys.argv[3]):
    if not p:
        continue
    m = re.match(r'ANT\.4\.M(\d+)$', rule)
    if m:
        lay, rs = int(m.group(1)), rects(p) or [bbox(p)]
    elif rule.startswith('VIAk'):
        lay, rs = 0, [bbox(p)]
    else:
        lay, rs = -1, [bbox(p)]
    print(rule, lay, ' '.join('{%.4f %.4f %.4f %.4f}' % r for r in rs))
EOF
}

# ---- Innovus -------------------------------------------------------------------------------
write_tcl() {
    cat > "$F/fix_eco2.tcl" <<'EOF'
# fix_eco2.tcl - written by fix_eco2.sh. FIX_STEP: probe, eco, or resume (finish the saved database
# DBS/fixed.enc when the setup optimization of layout A is not kept).
set fp [open $env(FIX_OUT)/started w]    ;# innovus_run of fix_eco2.sh checks this file
close $fp
set REPO $env(FIX_REPO)
source $REPO/pnr/scripts/config.tcl
set TOP  soc_top
set OUT  $env(FIX_OUT)
set RPT  $OUT/reports
set KIND $env(FIX_KIND)
set ANT  $env(FIX_ANT)
set VCAP $env(FIX_VIA)
set STEP $env(FIX_STEP)
set DIODE ANTENNA
set PLACE_CMDS {{refinePlace -eco true} {refinePlace -preserveRouting true} refinePlace}
file mkdir $RPT

proc ecolog {msg} {
    puts "ECO: $msg"
    set fp [open $::OUT/eco_steps.txt a]
    puts $fp "ECO: $msg"
    close $fp
}
# Some errors of Innovus end the whole batch session although the command is inside catch
# (IMPTCM-48 of setOptMode, 14/12). So every command first writes its name and options to
# last_cmd. When the session ends there, fix_eco2.sh adds them to skip.txt and starts again
proc sig {cmd} {
    set r [lindex $cmd 0]
    foreach w [lrange $cmd 1 end] { if {[regexp {^-[A-Za-z_]+$} $w]} { lappend r $w } }
    return $r
}
proc put_file {f mode txt} { set fp [open $f $mode] ; puts $fp $txt ; close $fp }
set SKIP {}
catch { set fp [open $env(FIX_SKIP) r] ; set SKIP [split [string trim [read $fp]] \n] ; close $fp }
proc step {cmd} {
    if {[lsearch -exact $::SKIP [sig $cmd]] >= 0} {
        ecolog "FAIL $cmd : skipped, it ended an earlier session"
        return 0
    }
    put_file $::OUT/last_cmd w [sig $cmd]
    set rc [catch {uplevel #0 $cmd} msg]
    file delete $::OUT/last_cmd
    if {$rc} { ecolog "FAIL $cmd : $msg" ; return 0 }
    ecolog "OK   $cmd"
    return 1
}
proc step_any {cmds} {
    foreach c $cmds { if {[step $c]} { return 1 } }
    return 0
}
proc stop {msg} { ecolog "STOP: $msg" ; exit 1 }
# The report procs of run_all.tcl, so the reports have the same format (as in eco_v212.sh)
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
# dbGet that never stops the script. A wrong attribute gives an empty result and one log line
proc dbg {args} {
    if {[catch {dbGet {*}$args} v]} {
        if {![info exists ::DBG_SEEN($v)]} { set ::DBG_SEEN($v) 1 ; ecolog "FAIL dbGet $args : $v" }
        return ""
    }
    return $v
}
# dbGet returns a list, so a name with brackets comes back in braces
proc nameof {ptr} { return [lindex [dbg $ptr.name] 0] }
proc net_ptr {name} {
    foreach p [dbg -e -p top.nets.name [string map {\[ ? \] ?} $name]] {
        if {[nameof $p] eq $name} { return $p }
    }
    return ""
}
proc n_diodes {} { return [llength [dbg -e top.insts.cell.name $::DIODE]] }
proc n_insts {} { return [llength [dbg -e top.insts]] }
# Highest metal of the wires of a net, 0 without wires
proc net_top {name} {
    set top 0
    set p [net_ptr $name]
    if {$p eq ""} { return 0 }
    foreach l [lsort -unique [dbg -e $p.wires.layer.name]] {
        if {[regexp {(\d+)$} $l -> n] && $n > $top} { set top $n }
    }
    return $top
}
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
# Setup is the worst of the data paths and the clock gating checks. Hold covers both hold views.
# M(tran) is 999 when the report is missing, n/a slacks count as negative
proc measure {label} {
    global M RPT
    step "timeDesign -postRoute -outDir $RPT/$label"
    set M(tran) 999
    if {[catch {tran_nets $RPT/$label} n]} { ecolog "FAIL $n" } else { set M(tran) [llength $n] }
    set M(setup) [worst_slack setup]
    set icg [worst_slack clock_gating_setup]
    if {[string is double -strict $icg] && [string is double -strict $M(setup)] && $icg < $M(setup)} {
        set M(setup) $icg
    }
    set M(hold) [worst_slack hold]
    set M(removal) [worst_slack removal]
    ecolog "RESULT $label setup=$M(setup) hold=$M(hold) removal=$M(removal) tran=$M(tran) (clock gating setup $icg)"
}
# Hold or removal negative. optDesign -hold repairs both, the async checks are on by default
proc neg_hold {} {
    global M
    return [expr {[neg $M(hold)] || ([string is double -strict $M(removal)] && $M(removal) < 0)}]
}
proc neg {v} { return [expr {![string is double -strict $v] || $v < 0}] }

# ---- constraints ----
# The flow checked hold only at the fast library (av_hold), but the sign-off also checks hold at
# the slow library (av_hold_slow of Tempus), the worst hold of opt52. av_setup is the same mode
# and slow corner, so it is added as a hold view here.
set LOAD_CMDS [list \
    [list update_constraint_mode -name func -sdc_files [list $env(FIX_SDC)]] \
    {set_analysis_view -setup {av_setup} -hold {av_hold av_setup}} \
    {set_interactive_constraint_modes [all_constraint_modes -active]} \
    {set_propagated_clock [all_clocks]} \
    {set_interactive_constraint_modes {}}]
proc load_constraints {run} {  # run: step in the ECO, try in the probe
    foreach c $::LOAD_CMDS { $run $c }
    set per "n/a"
    catch {set per [get_property [get_clocks clk] period]}
    ecolog "clock period now $per ns (SDC $::env(FIX_SDC))"
    return $per
}

# Modes of run_all.tcl, set again in case the database did not keep them
set MODE_CMDS {
    {setDelayCalMode -SIAware true}
    {setNanoRouteMode -routeTopRoutingLayer 9}
    {setRouteMode -earlyGlobalMaxRouteLayer 9}
    {setNanoRouteMode -route_with_timing_driven true -route_with_si_driven true}
    {setAnalysisMode -analysisType onChipVariation -cppr both}
    {setOptMode -fixFanoutLoad true}
}
# Hold repair, only the legacy option names: Innovus 21.19 in legacy mode has no -opt_* options.
# Called after restoreDesign, the cells must be in the database
proc hold_cmds {} {
    set cells {}
    foreach c {DLY1X1 DLY1X4 DLY2X1 DLY2X4 DLY3X1 DLY3X4 DLY4X1 DLY4X4 BUFX3 BUFX4 CLKBUFX3} {
        if {[dbg -e head.libCells.name $c] ne ""} { lappend cells $c }
    }
    set r {{setOptMode -holdTargetSlack 0.02} {setOptMode -fixHoldAllowSetupTnsDegrade false}}
    if {[llength $cells]} { lappend r [list setOptMode -holdFixingCells $cells] }
    return $r
}

# ---- error boxes to nets ----
# Net with the most objects of one type in a box. layer 0 takes every layer
proc net_in_box {box type layer} {
    array set cnt {}
    if {[catch {dbQuery -area $box -objType $type} objs]} { return "" }
    foreach o $objs {
        if {$o eq "" || $o eq "0x0"} { continue }
        if {$layer > 0 && [dbg $o.layer.name] ne "Metal$layer"} { continue }
        set n [lindex [dbg $o.net.name] 0]
        if {$n in [list "" 0x0 $::PWR_NET $::GND_NET]} { continue }
        incr cnt($n)
    }
    set best ""
    foreach n [lsort [array names cnt]] {
        if {$best eq "" || $cnt($n) > $cnt($best)} { set best $n }
    }
    return $best
}
# Nearest input pin to the rectangles, standard cells first. Only they have a gate in the GDS
proc pick_sink {net rects} {
    set p [net_ptr $net]
    if {$p eq ""} { return "" }
    foreach want {0 1} {
        set best "" ; set bestd 1e9
        foreach t [dbg -e $p.instTerms] {
            if {![string is true -strict [dbg $t.isInput]]} { continue }
            set i [dbg $t.inst]
            if {([dbg $i.cell.baseClass] eq "block") != $want} { continue }
            if {[dbg $i.cell.name] eq $::DIODE} { continue }
            lassign [lindex [dbg $i.box] 0] a b c d
            set x [expr {($a + $c) / 2.0}] ; set y [expr {($b + $d) / 2.0}]
            foreach r $rects {
                lassign $r x0 y0 x1 y1
                set dist [expr {hypot(max($x0 - $x, 0, $x - $x1), max($y0 - $y, 0, $y - $y1))}]
                if {$dist < $bestd} {
                    set bestd $dist
                    set best [list [nameof $i] [lindex [dbg $t.cellTerm.name] 0] [dbg $i.cell.name] \
                                   [format %.1f $dist]]
                }
            }
        }
        if {$best ne ""} { return $best }
    }
    return ""
}
proc driver_cell {net} {
    set p [net_ptr $net]
    if {$p eq ""} { return "?" }
    foreach t [dbg -e $p.instTerms] {
        if {[string is true -strict [dbg $t.isOutput]]} { return [dbg $t.inst.cell.name] }
    }
    return port
}
# ANTL: {net layer rects box} per antenna polygon. VIAN: nets with a via stack error
proc read_boxes {} {
    global ANTL VIAN NBOX
    set ANTL {} ; set VIAN {}
    array set NBOX {ant 0 via 0 other 0 nonet 0}
    set fo [open $::RPT/fix_nets.txt w]
    set fp [open $::env(FIX_BOXES) r]
    while {[gets $fp line] >= 0} {
        set rule [lindex $line 0]
        set lay [lindex $line 1]
        set rects [lrange $line 2 end]
        if {$lay < 0} { incr NBOX(other) ; puts $fo "$rule - [lindex $rects 0]" ; continue }
        set net ""
        if {$lay > 0} {
            incr NBOX(ant)
            foreach r [lrange $rects 0 3] {
                lassign $r x0 y0 x1 y1
                set box [list [expr {$x0 + 0.01}] [expr {$y0 + 0.01}] [expr {$x1 - 0.01}] [expr {$y1 - 0.01}]]
                set net [net_in_box $box wire $lay]
                if {$net ne ""} { break }
            }
            if {$net ne ""} { lappend ANTL [list $net $lay $rects] }
        } else {
            incr NBOX(via)
            lassign [lindex $rects 0] x0 y0 x1 y1
            set box [list [expr {$x0 - 0.02}] [expr {$y0 - 0.02}] [expr {$x1 + 0.02}] [expr {$y1 + 0.02}]]
            set net [net_in_box $box via 0]
            if {$net ne "" && [lsearch -exact $VIAN $net] < 0} { lappend VIAN $net }
        }
        if {$net eq ""} { incr NBOX(nonet) ; set net "(no net)" }
        puts $fo "$rule $net [lindex $rects 0]"
    }
    close $fp
    close $fo
}

# ---- fixes ----
# A command can fail with only a message, so count the cells after each form. The first form that
# adds a cell is used for the rest of the session
proc diode_forms {inst term} {
    return [list [list attachDiode -diodeCell $::DIODE -pin $inst $term] \
                 [list attachDiode -diodeCell $::DIODE -pin [list $inst $term]] \
                 [list attachDiode -diodeCell $::DIODE -pin $inst/$term]]
}
proc macro_driven {net} { return [string match sram* [driver_cell $net]] }
# The GDS of a macro has no diffusion, so its whole net counts as an antenna. A buffer next to the
# output pin leaves only a short wire there, and the diffusion of the buffer protects the long one.
# soc_floorplan.tcl has no rows within 5 um (HALO) of a macro, so the buffer goes 7 um from the edge
proc macro_boxes {} {
    global MBOX
    if {![info exists MBOX]} {
        set MBOX {}
        foreach i [dbg -e top.insts] c [dbg -e top.insts.cell.name] {
            if {[string match sram* $c]} { lappend MBOX [lindex [dbg $i.box] 0] }
        }
    }
    return $MBOX
}
# Place next to the macro pin that drives the net, "" when it is not found. The nearest edge with a
# free place is taken: inside the core and not in the halo of another macro
proc macro_pin_loc {net} {
    set gap 7.0 ; set halo 5.0
    foreach t [dbg -e [net_ptr $net].instTerms] {
        if {![string is true -strict [dbg $t.isOutput]]} { continue }
        lassign [lindex [dbg $t.pt] 0] px py
        lassign [lindex [dbg $t.inst.box] 0] a b c d
        lassign [lindex [dbg top.fPlan.coreBox] 0] cx0 cy0 cx1 cy1
        foreach v [list $px $py $a $b $c $d $cx0 $cy0 $cx1 $cy1] {
            if {![string is double -strict $v]} { return "" }
        }
        foreach e [lsort -real -index 0 [list \
                [list [expr {abs($px - $a)}] [expr {$a - $gap}] $py] \
                [list [expr {abs($px - $c)}] [expr {$c + $gap}] $py] \
                [list [expr {abs($py - $b)}] $px [expr {$b - $gap}]] \
                [list [expr {abs($py - $d)}] $px [expr {$d + $gap}]]]] {
            lassign $e dist x y
            set free [expr {$x > $cx0 + 2 && $x < $cx1 - 2 && $y > $cy0 + 2 && $y < $cy1 - 2}]
            foreach m [macro_boxes] {
                lassign $m x0 y0 x1 y1
                if {$x > $x0 - $halo && $x < $x1 + $halo && $y > $y0 - $halo && $y < $y1 + $halo} { set free 0 }
            }
            if {$free} { return [list [format %.4f $x] [format %.4f $y]] }
        }
    }
    return ""
}
# Middle of the error box, or next to the output pin when an SRAM macro drives the net
proc buffer_loc {net rects} {
    if {[macro_driven $net]} {
        set loc [macro_pin_loc $net]
        if {$loc ne ""} { return $loc }
        ecolog "WARNING: no place next to the SRAM pin of $net, the buffer goes to the error box"
    }
    return [mid_box $rects]
}
proc buffer_forms {net loc} {  # relativeDistToSink: 0 at the receiver, 1 at the driver
    set d [expr {[macro_driven $net] ? 0.9 : 0.5}]
    return [list [list ecoAddRepeater -net $net -cell BUFX4 -loc $loc] \
                 [list ecoAddRepeater -net $net -cell BUFX4 -relativeDistToSink $d]]
}
proc layer_forms {net layer} {
    return [list \
        [list setAttribute -net $net -top_preferred_routing_layer $layer -preferred_routing_layer_effort hard] \
        [list setAttribute -net $net -top_preferred_routing_layer $layer]]
}
array set FORM {diode -1 buffer -1}
proc add_cell {kind forms} {
    global FORM
    set k 0
    foreach c $forms {
        if {$FORM($kind) < 0 || $FORM($kind) == $k} {
            set before [n_insts]
            step $c
            if {[n_insts] > $before} { set FORM($kind) $k ; return 1 }
        }
        incr k
    }
    return 0
}
proc attach_diode {inst term} { return [add_cell diode [diode_forms $inst $term]] }
proc cap_layer {net layer} { return [step_any [layer_forms $net $layer]] }
proc mid_box {rects} {
    lassign [lindex $rects 0] x0 y0 x1 y1
    return [list [format %.4f [expr {($x0 + $x1) / 2.0}]] [format %.4f [expr {($y0 + $y1) / 2.0}]]]
}
# 1 for a net of the clock tree: the isClock flag, or a clock pin that the net reaches directly or
# through buffers and inverters. The second check does not need the flag (net clk: CK of a TLATNTSCA)
proc is_clock {net} {
    global CLKNET
    if {[info exists CLKNET($net)]} { return $CLKNET($net) }
    set todo [list [net_ptr $net]]
    set CLKNET($net) [string is true -strict [dbg [lindex $todo 0].isClock]]
    array set seen {}
    while {[llength $todo] && !$CLKNET($net)} {
        set p [lindex $todo end]
        set todo [lrange $todo 0 end-1]
        if {$p in {"" 0x0} || [info exists seen($p)]} { continue }
        set seen($p) 1
        foreach t [dbg -e $p.instTerms] {
            if {![string is true -strict [dbg $t.isInput]]} { continue }
            if {[regexp -nocase {^(CK|CKN|CLK)\d*$} [lindex [dbg $t.cellTerm.name] 0]]} {
                set CLKNET($net) 1
                break
            }
            if {![regexp {^(CLK)?(BUF|INV)X} [dbg $t.inst.cell.name]]} { continue }
            foreach o [dbg -e $t.inst.instTerms] {
                if {[string is true -strict [dbg $o.isOutput]]} { lappend todo [dbg $o.net] }
            }
        }
    }
    return $CLKNET($net)
}

if {[catch {load_procs $REPO/pnr/scripts/run_all.tcl {try_cmd worst_slack slack_reports pd_checks fix_drc_boxes}} msg]} {
    stop $msg
}
set db [expr {$STEP eq "resume" ? "DBS/fixed.enc.dat" : $env(FIX_DB)}]
if {![step [list restoreDesign $db $TOP]]} { stop "no database" }
set HAS_DIODE [expr {[dbg -e head.libCells.name $DIODE] ne ""}]

# ---- probe ----
# Every try goes to env(FIX_TRIES): BEGIN before the command, OK or FAIL after it. When a command ends
# the session, fix_eco2.sh marks it FAIL and starts the next session, which skips every finished try.
# The last line is FINISHED. Innovus 21.19 writes the output of puts only to stdout, not to the -log
# file, so nothing here may depend on a puts line in innovus*.log (wrong "did not finish" of 14/12)
if {$STEP eq "probe"} {
    proc say {msg} { if {$::env(FIX_SESSION) eq "1"} { put_file $::OUT/say.txt a "== probe $msg" } }
    array set DONE {}
    catch {
        set fp [open $env(FIX_TRIES) r]
        foreach line [split [read $fp] \n] {
            lassign [split $line \t] res cmd
            if {$res in {OK FAIL}} { set DONE($cmd) $res }
        }
        close $fp
    }
    # These must run again in every session, the later tries need them
    set REPLAY {update_constraint_mode set_analysis_view set_interactive_constraint_modes set_propagated_clock deleteFiller}
    proc try {cmd {check ""}} {  # check: expression that must be true after the command
        global DONE
        set name [string map {\n " " \t " "} $cmd]
        if {[info exists DONE($name)]} {
            if {$DONE($name) eq "OK" && [lindex $cmd 0] in $::REPLAY} { catch {uplevel #0 $cmd} }
            return [expr {$DONE($name) eq "OK"}]
        }
        put_file $::env(FIX_TRIES) a "BEGIN\t$name"
        puts "== try BEGIN $name"
        set ::N0 [n_insts]
        set rc [catch {uplevel #0 $cmd} msg]
        puts "\n== try END"
        if {!$rc} {
            set msg ""
            if {$check ne "" && ![uplevel #0 [list expr $check]]} { set rc 1 ; set msg "returned without an error, but had no effect" }
        }
        set res [expr {$rc ? "FAIL" : "OK"}]
        set DONE($name) $res
        put_file $::env(FIX_TRIES) a "$res\t$name\t[string range [string map {\n { } \t { }} $msg] 0 200]"
        return [expr {!$rc}]
    }
    set added {[n_insts] > $::N0}

    say "diode cell $DIODE in the database: [expr {$HAS_DIODE ? "yes" : "NO, the diode method cannot be used"}]"
    say "$DIODE instances now: [n_diodes], all instances: [n_insts]"
    read_boxes
    say "boxes: antenna $NBOX(ant), VIAk $NBOX(via), other rules $NBOX(other), without a net $NBOX(nonet)"
    set anets [lsort -unique [lmap e $ANTL {lindex $e 0}]]
    say "nets: antenna [llength $anets], VIAk [llength $VIAN]"
    foreach e [lrange $ANTL 0 9] {
        lassign $e net lay rects
        say "antenna Metal$lay [lindex $rects 0] -> $net, driver [driver_cell $net], receiver [pick_sink $net $rects][expr {[is_clock $net] ? ", clock net, no buffer" : ""}]"
    }
    foreach n [lrange $VIAN 0 9] { say "VIAk net $n, top Metal[net_top $n], driver [driver_cell $n]" }
    set mac 0
    foreach n $anets { if {[string match sram* [driver_cell $n]]} { incr mac } }
    say "antenna nets driven by an SRAM macro (no diffusion in the GDS): $mac"
    foreach n $anets { if {[macro_driven $n]} { say "SRAM net $n: buffer place next to the pin: [macro_pin_loc $n]" } }
    foreach c {attachDiode setAttribute editDelete ecoRoute ecoAddRepeater refinePlace update_constraint_mode \
               set_analysis_view set_propagated_clock setOptMode optDesign deleteFiller} {
        say "command $c: [expr {[llength [info commands $c]] ? "exists" : "MISSING"}]"
    }

    # The commands of the ECO, from the same lists. Long ones that already ran on this server
    # (ecoRoute, optDesign, addFiller, verify_drc, the output files) are left out
    foreach c {ecoAddRepeater attachDiode setAttribute setOptMode} { try [list help $c] }
    foreach c $MODE_CMDS { try $c }
    foreach c [hold_cmds] { try $c }
    say "period after the new SDC: [load_constraints try] ns"
    foreach t {setup clock_gating_setup hold recovery removal} {
        try "set SLACK \[worst_slack $t\]" {[string is double -strict $SLACK]}
        catch {say "worst $t: $SLACK"}
    }
    try {deleteFiller -prefix FILLER} {[n_insts] < $::N0}
    # One net per form: the first buffer splits its net. Antenna nets first, then the VIAk nets
    set cand {}
    foreach e $ANTL {
        lassign $e net lay rects
        if {![is_clock $net] && [lsearch -exact -index 0 $cand $net] < 0} { lappend cand [list $net $rects] }
    }
    foreach n $VIAN {
        if {[is_clock $n] || [lsearch -exact -index 0 $cand $n] >= 0} { continue }
        set w [dbg -e [net_ptr $n].wires.box]
        if {[llength $w]} { lappend cand [list $n [lrange $w 0 0]] }
    }
    if {![llength $cand]} { say "no net to try ecoAddRepeater, setAttribute, editDelete and attachDiode on" } else {
        for {set k 0} {$k < 2} {incr k} {
            lassign [lindex $cand [expr {$k % [llength $cand]}]] net rects
            try [lindex [buffer_forms $net [buffer_loc $net $rects]] $k] $added
        }
        lassign [lindex $cand end] net rects
        foreach c [layer_forms $net 5] { try $c }
        if {$HAS_DIODE && [set s [pick_sink $net $rects]] ne ""} {
            foreach c [diode_forms [lindex $s 0] [lindex $s 1]] { if {[try $c $added]} { break } }
        }
        try [list editDelete -net $net] {[net_top $net] == 0}
    }
    foreach c $PLACE_CMDS { if {[try $c]} { break } }
    try "checkPlace $RPT/placement_check.rpt"
    put_file $env(FIX_TRIES) a FINISHED
    exit
}

foreach c $MODE_CMDS { step $c }
foreach c [lsort -unique [concat $DONT_USE_CELLS $CTS_DONT_USE]] { step [list setDontUse $c true] }
set per [load_constraints step]
if {![string is double -strict $per] || abs($per - $env(FIX_TARGET)) > 0.0005} {
    stop "the clock period is $per, expected $env(FIX_TARGET)"
}

if {$STEP eq "eco"} {
    file delete -force $RPT/slack_summary.txt
    measure preeco
    step "slack_reports $RPT preeco_async"
    read_boxes
    ecolog "boxes: antenna $NBOX(ant), VIAk $NBOX(via), other rules $NBOX(other), without a net $NBOX(nonet)"
    ecolog "VIAk nets: [llength $VIAN]: $VIAN"
    # Fillers cover every row, so no cell can be added until they are gone
    step {deleteFiller -prefix FILLER}

    # Antenna. Every polygon gives one receiver, the same receiver gets one diode
    array set CAP {}
    proc layer_cap {net lay} {  # 0 when the layer method cannot be used
        global CAP
        # Metal1 and Metal2 alone cannot route a long net
        if {$lay < 4} { ecolog "antenna $net Metal$lay: left as it is, no room below Metal3" ; return 0 }
        if {![info exists CAP($net)] || $CAP($net) > $lay - 1} { set CAP($net) [expr {$lay - 1}] }
        return 1
    }
    set nd 0 ; set nb 0
    if {$ANT eq "diode" && !$HAS_DIODE} {
        ecolog "$DIODE is not in the database, using the layer method"
        set ANT layer
    }
    if {$ANT eq "diode"} {
        array set seen {}
        foreach e $ANTL {
            lassign $e net lay rects
            set s [pick_sink $net $rects]
            if {$s eq ""} { ecolog "antenna $net Metal$lay: no receiver found" ; continue }
            lassign $s inst term cell dist
            if {[info exists seen($inst/$term)]} { continue }
            set seen($inst/$term) 1
            set ok [attach_diode $inst $term]
            incr nd $ok
            ecolog "antenna $net Metal$lay driver [driver_cell $net]: diode at $inst/$term ($cell, $dist um) [expr {$ok ? "added" : "NOT added"}]"
            if {!$ok && $nd == 0} { break }
        }
        if {$nd == 0 && [llength $ANTL]} {
            ecolog "attachDiode added no diode, using the layer method"
            set ANT layer
        }
    }
    if {$ANT eq "layer"} {
        foreach e $ANTL {
            lassign $e net lay rects
            layer_cap $net $lay
        }
    }
    if {$ANT eq "buffer"} {
        array set seen {}
        foreach e $ANTL {
            lassign $e net lay rects
            # write_summary of fix_eco2.sh prints the CLOCK lines
            if {[is_clock $net]} {
                if {[layer_cap $net $lay]} {
                    ecolog "CLOCK $net antenna Metal$lay: no buffer, layer method"
                } else {
                    ecolog "CLOCK $net antenna Metal$lay: SKIPPED, the error stays"
                }
                continue
            }
            if {[info exists seen($net)]} { continue }
            set seen($net) 1
            set loc [buffer_loc $net $rects]
            set drv [driver_cell $net]
            set before [n_insts]
            incr nb [add_cell buffer [buffer_forms $net $loc]]
            ecolog "antenna $net Metal$lay driver $drv: buffer at $loc, instances +[expr {[n_insts] - $before}]"
        }
    }

    # Via stacks: a net that stays at Metal5 or below cannot have a Metal1 to Metal6 stack
    if {$VCAP > 0} {
        foreach n $VIAN { if {![info exists CAP($n)] || $CAP($n) > $VCAP} { set CAP($n) $VCAP } }
    }
    set nc 0
    foreach n [lsort [array names CAP]] {
        set old [net_top $n]
        if {![cap_layer $n $CAP($n)]} {
            ecolog "FAIL no layer limit on $n, its wires stay"
            if {[is_clock $n]} { ecolog "CLOCK $n: SKIPPED, the layer limit failed, the error stays" }
            unset CAP($n)
            continue
        }
        step [list editDelete -net $n]
        incr nc
        ecolog "limit $n: top Metal$old -> Metal$CAP($n), wires left [net_top $n], driver [driver_cell $n]"
    }
    ecolog "COUNT diodes=$nd buffers=$nb limited_nets=$nc antenna_mode=$ANT via_cap=$VCAP"

    # Place the new cells, then route only what is open
    step_any $PLACE_CMDS
    step "checkPlace $RPT/placement_check.rpt"
    step ecoRoute
    set high {}
    foreach n [array names CAP] {
        if {[net_top $n] <= $CAP($n)} { continue }
        lappend high $n
        if {[is_clock $n]} { ecolog "CLOCK $n: still on Metal[net_top $n] after ecoRoute, limit Metal$CAP($n)" }
    }
    ecolog "limited nets above their layer after ecoRoute: [llength $high] $high"
    measure afterfix

    foreach c [hold_cmds] { step $c }
    if {$KIND ne "A"} {
        step {optDesign -postRoute -hold}
        measure hold1
        if {[neg $M(setup)]} {
            step {optDesign -postRoute -setup}
            measure setup1
        }
        if {[neg_hold]} {
            step {optDesign -postRoute -hold}
            measure hold2
        }
        if {[neg_hold]} { ecolog "WARNING: hold $M(hold) or removal $M(removal) is still negative" }
    } elseif {[neg $M(hold)]} {
        # Layout A has only 12 ps of hold room, the new wires can use it up
        ecolog "hold is negative after the reroute, one hold repair before the setup step"
        step {optDesign -postRoute -hold}
        measure hold1
    }
    for {set k 1} {$k <= 2 && $M(tran) > 0} {incr k} {
        step {optDesign -postRoute -drv}
        measure drv$k
    }
    if {$KIND eq "A"} {
        if {![step {saveDesign DBS/fixed.enc}]} { stop "checkpoint not saved" }
        set s0 $M(setup) ; set t0 $M(tran)
        step {optDesign -postRoute -setup}
        measure setup1
        if {[neg $M(hold)] || $M(tran) > $t0 || [neg $M(setup)] && $M(setup) < $s0} {
            ecolog "RESUME: setup step not kept (setup $s0 -> $M(setup), hold $M(hold), max_tran $t0 -> $M(tran))"
            exit
        }
        ecolog "setup step kept (setup $s0 -> $M(setup), hold $M(hold), max_tran $M(tran))"
    }
}

# ---- end of the session, same order and commands as eco_v212.sh ----
step ecoRoute
step {addFiller -cell [dbGet [dbGet -p head.libCells.name FILL*].name] -prefix FILLER}
step "verify_drc -report $RPT/drc.rpt"
if {[catch {fix_drc_boxes $RPT/drc.rpt $RPT/drc_after_eco.rpt} nfix]} {
    ecolog "FAIL fix_drc_boxes: $nfix"
} else {
    ecolog "ecoRoute -fix_drc on $nfix box(es)"
}
set saved [step {saveDesign DBS/route.enc}]
step "pd_checks $RPT/pd_checks.rpt {$DONT_USE_CELLS $CTS_DONT_USE}"
step "checkPlace $RPT/placement_check.rpt"
step "verifyConnectivity -report $RPT/connectivity.rpt"
step_any [list "verifyProcessAntenna -reportfile $RPT/antenna.rpt" \
               "verifyProcessAntenna -report $RPT/antenna.rpt"]
measure postroute_setup
step "timeDesign -postRoute -hold -outDir $RPT/postroute_hold"
step "slack_reports $RPT postroute_async"
step "reportGateCount -outfile $RPT/area.rpt"
step "report_power -outfile $RPT/power.rpt"
step "summaryReport -outdir $RPT/summary"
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
ecolog "FINAL setup=$M(setup) hold=$M(hold) removal=$M(removal) max_tran=$M(tran) diode_cells=[n_diodes]"
if {$saved} { ecolog "finished" }
exit
EOF
}

# Layout C: copy the database, its log and the Genus netlist into folders of the new tag, then get
# the Pegasus results of the layout as it is. Done once, a later step uses the same copy again
src_pegasus() {  # Reports of Phuc for this database if there are any, else one run on the copy
    local k d from= gds=$R/pnr/run_pv_stream_v214_$ST/soc_top_pv.gds
    for d in "$SRC" "_$SRC"; do
        [ "$PH/pnr/run_pv_drc_$d/soc_top.drc.ascii" -nt "$C_DB" ] &&
            [ "$PH/pnr/run_pv_ant_$d/soc_top.ant.ascii" -nt "$C_DB" ] && from=$d
    done
    if [ -n "$from" ]; then
        for k in drc ant lvs; do
            mkdir -p "$R/pnr/run_pv_${k}_v214_$ST"
            for d in "$PH/pnr/run_pv_${k}_$from"/{*.ascii,result.sum,pegasus.log,*.cls}; do
                [ ! -f "$d" ] || cp -L "$d" "$R/pnr/run_pv_${k}_v214_$ST/"
            done
        done
        case "$(pv_total drc "$ST")$(pv_total ant "$ST")" in
            *none*) echo "== the Pegasus reports $PH/pnr/run_pv_*_$from are not complete" ;;
            *) echo "== Pegasus reports of the source: copied from $PH/pnr/run_pv_*_$from"; return ;;
        esac
    fi
    echo "== $(now) no Pegasus report of $SRC, running it on the copy, log $F/log_pegasus_src.txt"
    rm_new "$R/pnr"/run_pv_{stream,drc,ant,lvs}_v214_"$ST"
    (   # Same four commands as step pv of v214.sh
        cd "$R" || exit 1
        export PV_DB=$SDB PV_GDS=$gds PV_TAG=v214_$ST PV_MACRO_LOG=$SRUN/innovus.log
        bash pnr/run_pv_stream.sh
        [ -s "$gds" ] || exit 1
        bash pnr/run_pegasus.sh
        PV_FLOW=ant bash pnr/run_pegasus.sh
        bash pnr/run_pv_lvs.sh
    ) > "$F/log_pegasus_src.txt" 2>&1
    rm_new "$gds"
    case "$(pv_total drc "$ST")$(pv_total ant "$ST")" in
        *none*) die "Pegasus gave no result for the source, see $F/log_pegasus_src.txt" ;;
    esac
}
prepare_src() {
    local id f n
    [ $KIND = C ] || return 0
    need "$C_DB" "$C_OUT/soc_top_pnr.v" "$C_SYN/soc_top_netlist.v"
    echo "== route databases of $SRC (used: ${C_DB##*/}, SRC_DB=<path> takes another one):"
    ls -ldt --time-style=long-iso "${C_DB%/*}"/route*.enc.dat | awk '{ print "   " $6, $7, $8 }'
    if [ $(($(stat -c %Y "$C_DB") - $(stat -c %Y "$C_OUT/soc_top_pnr.v"))) -gt 1800 ]; then
        echo "WARNING: the database is newer than $C_OUT/soc_top_pnr.v, so the numbers of"
        echo "         docs/sta_results.md 10.4 can be of another layout"
    fi
    for f in "$C_OUT/soc_top_pnr.v" "$C_SYN/soc_top_netlist.v"; do
        n=$(grep -cE '^ *sram_2k_macro ' "$f")
        [ "$n" = $NM ] || die "$f has $n macros, expected $NM"
    done
    id="$C_DB $(stat -c %Y "$C_DB") $(stat -c %Y "$C_SYN/soc_top_netlist.v")"
    if [ "$(cat "$SRUN/source.txt" 2>/dev/null)" != "$id" ] || [ ! -d "$SDB" ] || [ ! -s "$GOLD" ]; then
        rm_new "$SRUN" "${GOLD%/*}" "$R/pnr"/run_pv_{stream,drc,ant,lvs}_v214_"$ST"
        mkdir -p "${SDB%/*}" "${GOLD%/*}"
        cp -rL "$C_DB" "${SDB%/*}/" || die "copy of $C_DB failed (disk quota?)"
        cp -L "$C_SYN/soc_top_netlist.v" "$GOLD" || die "copy of the Genus netlist failed"
        for f in summary.txt soc_run.sdc; do [ ! -f "$C_SYN/$f" ] || cp -L "$C_SYN/$f" "${GOLD%/*}/"; done
        # Macro places for the Pegasus summary
        f=$(grep -l placeInstance "$C_RUN"/innovus.log* 2>/dev/null | tail -1)
        if [ -n "$f" ]; then cp -L "$f" "$SRUN/innovus.log"
        else echo "WARNING: no placeInstance line in $C_RUN/innovus.log*"; fi
        chmod -R u+w "$SRUN" "${GOLD%/*}"
        echo "$id" > "$SRUN/source.txt"
        echo "== copied ${C_DB##*/} and the Genus netlist of $C_SYN"
    fi
    case "$(pv_total drc "$ST")$(pv_total ant "$ST")" in *none*) src_pegasus ;; esac
}
prepare() {  # Scripts, boxes and SDC of the new tag, then a copy of the source database in $1
    need "$SDB" "$R/pnr/run_pv_ant_v214_$ST/soc_top.ant.ascii" "$R/pnr/run_pv_drc_v214_$ST/soc_top.drc.ascii"
    [ $KIND = C ] || [ ! -e "${SDB%/*}/route_drcfix.enc.dat" ] ||
        echo "WARNING: $SRC has route_drcfix.enc.dat, the fix starts from route.enc.dat"
    write_py; write_tcl
    py "$F/rdb_boxes.py" fix "$R/pnr/run_pv_ant_v214_$ST/soc_top.ant.ascii" \
        "$R/pnr/run_pv_drc_v214_$ST/soc_top.drc.ascii" > "$F/boxes.txt" || die "cannot read the Pegasus results"
    [ -s "$F/boxes.txt" ] || [ "$(pv_total drc "$ST")$(pv_total ant "$ST")" = 00 ] ||
        die "no error box found in the Pegasus results of $SRC"
    mkdir -p "$1"
    cp -rL "$SDB" "$1/" || die "copy of $SDB failed (disk quota?)"
    chmod -R u+w "$1"
    echo "Database copy: $(du -sh "$1" | cut -f1), error boxes: $(wc -l < "$F/boxes.txt")"
}
show_end() {  # show_end <log name without .log>: last lines of the log and of stdout
    local f
    for f in "$1.log" "$1.out"; do
        echo "== last lines of $f ($(wc -l < "$f" 2>/dev/null || echo 0) lines)"
        tail -n 25 "$f" 2>/dev/null | cut -c1-200
    done
}
# innovus_run <folder> <output folder> <database> <probe|eco|resume> <ant> <via> <log>
# A session that ends before the first line of fix_eco2.tcl (probe of A, 14/12: 5 s, only the license
# lines in the log) has not read the design, so it is started again after a pause
innovus_run() {
    local sdc k rc f log=${7%.log}
    sdc=$(mk_sdc "$TARGET") || die "no SDC"
    for k in 1 2 3 4; do
        rm -f "$2/started"
        (cd "$1" && env FIX_REPO="$R" FIX_OUT="$2" FIX_DB="$3" FIX_STEP="$4" FIX_ANT="$5" FIX_VIA="$6" \
            FIX_KIND=$KIND FIX_SDC="$sdc" FIX_TARGET="$TARGET" FIX_BOXES="$F/boxes.txt" FIX_SKIP="$SKIPF" \
            FIX_TRIES="$1/tries.txt" FIX_SESSION="${SESSION:-1}" \
            timeout -k 60 ${ECO_MAX}m innovus -batch -files "$F/fix_eco2.tcl" -log "$7" < /dev/null > "$log.out" 2>&1)
        rc=$?
        [ ! -e "$2/started" ] || return 0
        echo "== $(now) WARNING: Innovus ended before the script started (start $k, exit code $rc)"
        show_end "$1/$log"
        [ $k -lt 4 ] || break
        # Keep the files. With an old log in the folder Innovus takes another log name
        for f in log out; do [ ! -e "$1/$log.$f" ] || mv "$1/$log.$f" "$1/${log}_start$k.$f"; done
        sleep "${START_WAIT:-$((k * 120))}"
    done
    echo "ERROR: Innovus did not start 4 times, see $1/$log.out"
}
# innovus_run again when a wrong option ended the session (IMPTCM messages), without that command.
# Any other end (crash, time limit) is not repeated
innovus_safe() {
    local k log=$7
    for k in 2 3 4; do       # All checks here read files of fix_eco2.tcl or messages of Innovus
        rm -f "$2/last_cmd"
        innovus_run "${@:1:6}" "$log"
        [ -s "$2/last_cmd" ] && tail -q -n 40 "$1/$log" "$1/${log%.log}.out" 2>/dev/null | grep -q 'ERROR.*IMPTCM-' || return 0
        cat "$2/last_cmd" >> "$SKIPF"
        echo "== $(now) WARNING: \"$(cat "$2/last_cmd")\" ended the Innovus session, session $k runs without it"
        [ "$(elapsed)" -lt 200 ] || return 0
        [ "$4" != eco ] || mv "$2/eco_steps.txt" "$2/eco_steps_session$((k - 1)).txt"
        log=${7%.log}_$k.log
    done
}

# ---- probe ---------------------------------------------------------------------------------
probe_table() {  # probe_table <tries.txt> <probe.txt>: OK or FAIL per command
    # A command can return without an error and still print **ERROR, that is a FAIL too
    awk -F'\t' 'FNR == NR { if (/^== try BEGIN /) { c = substr($0, 14); next }
                             if (/^== try END/) c = ""
                             if (c != "" && /\*\*ERROR/ && !(c in e)) e[c] = substr($0, 1, 160)
                             next }
        $1 == "OK" || $1 == "FAIL" {
            res = $1; msg = $3
            if ($2 in e) { if (res == "OK") msg = "no Tcl error, but: " e[$2]; else if (msg == "") msg = e[$2]; res = "FAIL" }
            n[res]++
            printf "  %-4s  %s\n", res, substr($2, 1, 170)
            if (res == "FAIL" && msg != "") printf "        %s\n", msg }
        END { printf "  total: %d OK, %d FAIL\n", n["OK"], n["FAIL"] }' "$2" "$1"
}
do_probe() {
    local d=$F/probe f c k n last
    command -v innovus > /dev/null || die "innovus not found"
    rm_new "$d"; mkdir -p "$d/out/reports"
    prepare_src
    prepare "$d/DB"
    echo "== probe source: DRC $(pv_total drc "$ST"), antenna $(pv_total ant "$ST"), LVS $(pv_lvs "$ST")"
    echo "== probe antenna deck, lines about the diode (a rule that uses only metal1_wo_diode takes a"
    echo "   diode into account only on the Metal1 shape of the gate itself):"
    grep -n 'diode' "$ANT_DECK" 2>/dev/null | grep -i 'metal1' | head -8
    for f in "$PDK/lib/slow_vdd1v0_basiccells.v" "$STR/slow_vdd1v0_basicCells.v" "$STR/fast_vdd1v0_basicCells.v"; do
        c=$(grep -cE '^ *module +ANTENNA *(\(|$)' "$f" 2>/dev/null)
        echo "== probe module ANTENNA in $f: ${c:-file missing}"
    done
    set -- "$GOLD" "$V214"
    if [ $KIND = C ]; then (dual_images); else set -- "$@" "$R/power/run_power_post_meas.sh" "$R/tb/core/out/bench_soc/coremark_rv32im.tohost"; fi
    echo "== probe inputs of later steps: $(for f in "$@" "$R/power/ir_static.tcl"; do
        [ -s "$f" ] && printf 'ok ' || printf 'MISSING %s ' "$f"; done)"
    : > "$d/tries.txt"; : > "$d/probe.txt"; : > "$SKIPF"
    # One more session for every command that ends one. n: lines of tries.txt, to see the progress
    for k in $(seq 1 15); do
        n=$(wc -l < "$d/tries.txt")
        SESSION=$k innovus_run "$d" "$d/out" "$d/DB/${SDB##*/}" probe diode 5 "innovus_$k.log"
        # stdout has the "== try" lines and the messages of Innovus. The prompt can stand in front
        sed 's/^innovus [0-9]*> *//' "$d/innovus_$k.out" >> "$d/probe.txt"
        echo "== try END" >> "$d/probe.txt"
        grep -q '^FINISHED' "$d/tries.txt" && break
        [ -e "$d/out/started" ] || break
        last=$(tail -1 "$d/tries.txt")
        case $last in
            BEGIN*) last=$(echo "$last" | cut -f2-)
                    printf 'FAIL\t%s\tended the Innovus session (session %s)\n' "$last" "$k" >> "$d/tries.txt"
                    # The ECO must not use it: name and options, as proc sig of fix_eco2.tcl
                    echo "$last" | awk '{ s = $1; for (i = 2; i <= NF; i++) if ($i ~ /^-[A-Za-z_]+$/) s = s " " $i; print s }' >> "$SKIPF" ;;
            *) [ "$(wc -l < "$d/tries.txt")" -gt "$n" ] || break ;;
        esac
        [ "$(elapsed)" -lt 120 ] || break
    done
    cat "$d/out/say.txt" 2>/dev/null
    for c in ecoAddRepeater attachDiode setAttribute setOptMode; do
        echo "== help $c"
        awk -v c="== try BEGIN help $c" '$0 == c { p = 1; next } /^== try END/ { p = 0 } p' "$d/probe.txt" |
            if [ $c = setOptMode ]; then grep -i hold; else cat; fi | cut -c1-180 | head -60
    done
    echo "== probe table ($k Innovus session(s))"
    probe_table "$d/tries.txt" "$d/probe.txt"
    rm_new "$d/DB"
    grep -q '^FINISHED' "$d/tries.txt" || { show_end "$d/innovus_$k"; die "the probe did not finish, see $d/innovus_$k.out"; }
    echo "== probe finished, nothing was saved"
}

# ---- eco -----------------------------------------------------------------------------------
eco_round() {  # eco_round <antenna mode> <via cap>: from the source database to files in OUT
    local n f
    rm_new "$RUN" "$OUT"
    clean_step pv
    mkdir -p "$RUN/DBS" "$OUT/reports"
    prepare "$RUN/DBS/src"
    echo "== $(now) Innovus, antenna $1, via cap $2, target $TARGET ns, log $RUN/innovus.log"
    innovus_safe "$RUN" "$OUT" "$RUN/DBS/src/${SDB##*/}" eco "$1" "$2" innovus.log
    if grep -q '^ECO: RESUME' "$OUT/eco_steps.txt" 2>/dev/null; then
        echo "== $(now) the setup step was not kept, finish from DBS/fixed.enc"
        innovus_safe "$RUN" "$OUT" - resume "$1" "$2" innovus_resume.log
    fi
    echo "== $(now) Innovus ended, steps:"
    cat "$OUT/eco_steps.txt" 2>/dev/null || echo "(no eco_steps.txt)"
    echo "== Errors in the log (first 15)"
    grep -hE '\*\*ERROR' "$RUN"/innovus*.log | sort | uniq -c | head -15
    grep -q '^ECO: finished' "$OUT/eco_steps.txt" 2>/dev/null ||
        { show_end "$(ls -t "$RUN"/innovus*.out | head -1 | sed 's/\.out$//')"
          echo "ERROR: the ECO did not finish$([ ! -s "$OUT/last_cmd" ] || echo ", last command: $(cat "$OUT/last_cmd")")"; return 1; }
    for f in "$RUN/DBS/route.enc.dat" "$OUT/soc_top_pnr.v" "$OUT/soc_top.spef" "$OUT/soc_top.sdf"; do
        [ -e "$f" ] || { echo "ERROR: no $f"; return 1; }
    done
    # run_pegasus.sh reads the macro places from placeInstance lines of innovus.log (eco_v212.sh)
    sed -nE 's/^Macro (\{[^}]*\}|[^ ]+) at \{([^}]*)\} ([A-Z0-9]+).*/placeInstance \1 \2 \3 -fixed/p' \
        "$OUT/reports/pd_checks.rpt" 2>/dev/null >> "$RUN/innovus.log"
    n=$(grep -c '^placeInstance' "$RUN/innovus.log")
    [ "$n" = $NM ] || echo "WARNING: $n macro places found for Pegasus, expected $NM"
    for f in tran summary; do
        gzip -dc "$OUT/reports/postroute_setup/soc_top_postRoute.$f.gz" > "$OUT/reports/postroute_$f.txt" 2>/dev/null
    done
    echo "== Slack, before (preeco) and after (postroute)"; cat "$OUT/reports/slack_summary.txt" 2>/dev/null
    for f in drc drc_after_eco; do
        [ -f "$OUT/reports/$f.rpt" ] && echo "== Innovus $f.rpt: $(grep -c 'Bounds' "$OUT/reports/$f.rpt") error(s)"
    done
    echo "== Connectivity: $(grep -ciE 'open|unconnected|special wires|dangling' "$OUT/reports/connectivity.rpt" 2>/dev/null) line(s), tail:"
    tail -4 "$OUT/reports/connectivity.rpt" 2>/dev/null
    grep -hE 'COUNT|FINAL' "$OUT/eco_steps.txt" | sed 's/^ECO:/==/'
    n=$(key "$OUT/eco_steps.txt" max_tran)
    [ "${n:-999}" -le "$TRAN_LIMIT" ] || { echo "ERROR: $n max_tran nets at the end (limit $TRAN_LIMIT)"; return 1; }
}
do_eco() {
    command -v innovus > /dev/null || die "innovus not found"
    rm_new "$F/round1" "$F/round2" "$F/rounds.txt"
    prepare_src
    [ $KIND != C ] || (dual_images) || echo "== WARNING: the gls step will fail until the images are there"
    set -- $ANT_MODES
    eco_round "$1" "$VIA_CAP" || die "ECO round 1 failed, see $RUN/innovus.log"
    echo "$1 $VIA_CAP" > "$F/modes"
}

# ---- pv ------------------------------------------------------------------------------------
move_round() {  # move_round save|load <n>: the folders of one round to or from fix_<new>/round<n>
    local d a
    mkdir -p "$F/round$2"
    for d in run_soc out_soc run_pv_stream run_pv_drc run_pv_ant run_pv_lvs; do
        a=$R/pnr/${d}_v214_$NEW
        if [ "$1" = save ]; then rm_new "$F/round$2/$d"; [ ! -e "$a" ] || mv "$a" "$F/round$2/$d"
        else rm_new "$a"; [ ! -e "$F/round$2/$d" ] || mv "$F/round$2/$d" "$a"; fi
    done
}
pv_run() {  # Sets DRC, ANTN, LVS, VIAK
    v214 pv > "$F/log_pegasus.txt" 2>&1
    DRC=$(pv_total drc "$NEW"); ANTN=$(pv_total ant "$NEW"); LVS=$(pv_lvs "$NEW"); VIAK=$(pv_viak "$NEW" 2>/dev/null)
    echo "== $1: DRC $DRC (VIAk ${VIAK:-?}), antenna $ANTN, LVS $LVS   source: DRC $SD (VIAk $SV), antenna $SA"
    case "$DRC$ANTN" in *none*) echo "ERROR: Pegasus gave no result, see $F/log_pegasus.txt"; return 1 ;; esac
}
lower() { [ "$1" -lt "$2" ] || [ "$1" = 0 ]; }
do_pv() {
    local ant via a2 v2 best=1 t1 t2 l1
    read -r ant via < "$F/modes" || die "no $F/modes, run the eco step first"
    [ -d "$RUN/DBS/route.enc.dat" ] || die "no $RUN/DBS/route.enc.dat, run the eco step first"
    SD=$(pv_total drc "$ST"); SA=$(pv_total ant "$ST"); SV=$(pv_viak "$ST")
    case "$SD$SA" in *none*) die "no Pegasus total of $SRC" ;; esac
    pv_run "round 1 ($ant, via cap $via)" || return 1
    echo "1 $ant $via DRC=$DRC antenna=$ANTN LVS=$LVS" > "$F/rounds.txt"
    t1=$((DRC + ANTN)); l1=$LVS
    if lower "$DRC" "$SD" && lower "$ANTN" "$SA" && [ "$LVS" = MATCH ]; then
        echo "== DRC and antenna are both lower or 0, no second round"
    elif [ -d "$F/round1" ]; then
        echo "== WARNING: the second round was already used, run the eco step to start again"
    elif ! (disk_ok); then
        echo "== WARNING: disk too full for a second round"
    elif [ "$(elapsed)" -gt 130 ]; then
        echo "== WARNING: no time for a second round ($(elapsed) min used)"
    else
        a2=$ant; v2=$via
        if ! lower "$ANTN" "$SA" || [ "$LVS" != MATCH ]; then a2=${ANT_MODES##* }; fi
        if ! lower "$DRC" "$SD"; then
            # VIAk went down but other rules came up: the limit does harm, so leave it out
            if [ "${VIAK:-0}" -lt "$SV" ]; then v2=0; else v2=4; fi
        fi
        if [ "$a2 $v2" = "$ant $via" ]; then
            echo "== WARNING: no other method left for a second round (ANT_MODES=$ANT_MODES)"
        else
            echo "== $(now) round 2 from the source database: antenna $a2, via cap $v2"
            move_round save 1
            # Subshell: a die in round 2 must not lose round 1
            if (eco_round "$a2" "$v2") && pv_run "round 2 ($a2, via cap $v2)"; then
                echo "2 $a2 $v2 DRC=$DRC antenna=$ANTN LVS=$LVS" >> "$F/rounds.txt"
                t2=$((DRC + ANTN))
                if [ "$LVS" = MATCH ] && { [ "$l1" != MATCH ] || [ "$t2" -lt "$t1" ]; }; then best=2; fi
            else
                echo "== WARNING: round 2 failed, round 1 is kept"
                echo "2 $a2 $v2 failed" >> "$F/rounds.txt"
            fi
            if [ $best = 1 ]; then move_round save 2; move_round load 1; else echo "$a2 $v2" > "$F/modes"; fi
            find "${F:?}"/round[12] -name '*.gds' -delete 2>/dev/null
        fi
    fi
    DRC=$(pv_total drc "$NEW"); ANTN=$(pv_total ant "$NEW"); LVS=$(pv_lvs "$NEW")
    echo "== kept round $best ($(cat "$F/modes")): DRC $SD -> $DRC, antenna $SA -> $ANTN, LVS $LVS"
    lower $((DRC + ANTN)) $((SD + SA)) || echo "== WARNING: DRC + antenna is not lower than the source"
    [ "$LVS" = MATCH ] || die "LVS is not MATCH"
}

# ---- sta -----------------------------------------------------------------------------------
period_note() {  # A warning when the period is longer than the one the source layout meets
    if [ -n "$REFP" ] && [ -n "$1" ] && lt "$REFP" "$1"; then
        echo " (WARNING: longer than the $REFP ns of $SRC)"
    fi
}
do_sta() {
    local p u d s h sdc best=
    need "$OUT/soc_top_pnr.v" "$OUT/soc_top.spef"
    unstub
    for p in $(printf '%s\n' $PERIODS | sort -n); do
        sdc=$(mk_sdc "$p") || die "no SDC for $p ns"
        for u in base unc; do
            d=$R/sta/out_${NEW}_p${p/./p}_$u
            tempus_run "$OUT/soc_top_pnr.v" "$OUT/soc_top.spef" "$sdc" $u "$d" > "$F/log_tempus.txt" 2>&1 ||
                { tail -5 "$F/log_tempus.txt"; die "Tempus failed at $p ns $u"; }
            s=$(key "$d/summary.txt" setup_ns); h=$(key "$d/summary.txt" hold_ns)
            echo "== $p ns $u: setup $s hold $h recovery $(key "$d/summary.txt" recovery_ns) removal $(key "$d/summary.txt" removal_ns)"
            # analysis_summary.rpt also has the clock gating checks, setup_ns does not
            if show_sta "$d/analysis_summary.rpt" && [ $u = base ] && [ -z "$best" ] &&
                [[ "$s$h" =~ ^[0-9.]+$ ]]; then best=$p; fi
        done
    done
    [ -n "$best" ] || die "no period of '$PERIODS' has setup and hold >= 0 in every group in base"
    echo "$best" > "$F/chosen_period"
    echo "== chosen period $best ns$(period_note "$best")"
}

# ---- signoff -------------------------------------------------------------------------------
lec_pass() { grep -q 'Compare Results: *PASS' "$W/$1/lec.txt" 2>/dev/null; }
do_signoff() {
    local rc=0 per n f
    per=$(cat "$F/chosen_period" 2>/dev/null) || die "no chosen_period, run the sta step first"
    need "$GOLD" "$R/power/ir_static.tcl"
    [ "$(grep -cE '^ *sram_2k_macro ' "$GOLD")" = $NM ] || die "$GOLD does not have $NM macros"
    unstub
    mkdir -p "$W"
    echo "== $(now) LEC netlist against netlist, golden $GOLD"
    v214 lec_g2g
    n=$(diodes_in "$OUT/soc_top_pnr.v")
    if lec_pass lec_g2g; then
        echo "PASS ($n ANTENNA cells in the revised netlist)" > "$W/lec_result"
    elif [ "$n" -gt 0 ]; then
        # A diode has one input pin and no logic. Take the ANTENNA instances out of a copy and
        # compare again
        f=$W/lec_g2g_nodiode/soc_top_pnr.v
        mkdir -p "$W/lec_g2g_nodiode"
        awk '/^[ \t]*ANTENNA[ \t]/ { skip = 1 } !skip { print } skip && /;/ { skip = 0 }' "$OUT/soc_top_pnr.v" > "$f"
        echo "== LEC differs with $n ANTENNA cells, second run on a copy without them ($(diodes_in "$f") left)"
        (cd "$R" && GOLDEN=$GOLD REVISED=$f LEC_DIR=$W/lec_g2g_nodiode timeout -k 60 60m bash lec/run_lec_g2g.sh)
        lec_pass lec_g2g_nodiode && echo "PASS without the $n ANTENNA cells (they have no logic function), FAIL with them" > "$W/lec_result"
    fi
    [ -s "$W/lec_result" ] || { echo "FAIL" > "$W/lec_result"; rc=1; }
    echo "== LEC: $(cat "$W/lec_result")"

    # Same job as power/run_ir.sh, but that script names its folder only after the activity
    echo "== $(now) static IR, activity 0.10, $per ns"
    mkdir -p "$IR/reports"
    (cd "$IR" && env IR_DB="$RUN/DBS/route.enc.dat" IR_TOP=soc_top IR_ACT=0.10 IR_EM=0 IR_OUT="$IR/reports" \
        IR_PADS= IR_VIEW=av_setup IR_VOLT=0.9 IR_TECH=$IR_TECH_FILE IR_PERIOD="$per" timeout -k 60 40m \
        innovus -batch -files "$R/power/ir_static.tcl" -log innovus.log < /dev/null > innovus.out 2>&1)
    f=$(find "$IR" -name VDD.main.rpt 2>/dev/null | head -1)
    if [ -n "$f" ]; then
        echo "== IR: $(grep -m1 'IR drop: ' "$f"), $(grep -m1 'Number of Violations' "$f")"
    else
        echo "ERROR: no VDD.main.rpt, see $IR/innovus.log"; rc=1
    fi
    return $rc
}

# ---- gls -----------------------------------------------------------------------------------
gls_line() { grep -h '^gls-soc: ' "$W/$1/summary.txt" 2>/dev/null | tail -1; }
gls_ok() { gls_line "$1" | grep -qE '^gls-soc: [1-9][0-9]* passed, 0 failed'; }
# Xcelium needs a module for the diode. Tempus and LEC are done, so add it to the netlist only now
stub_diode() {
    local s t=
    [ "$(diodes_in "$OUT/soc_top_pnr.v")" -gt 0 ] && ! grep -q '^module ANTENNA' "$OUT/soc_top_pnr.v" || return 0
    for s in slow fast; do
        grep -qE '^ *module +ANTENNA *(\(|$)' "$STR/${s}_vdd1v0_basicCells.v" || t=missing
    done
    if [ -n "$t" ]; then
        cp "$OUT/soc_top_pnr.v" "$OUT/soc_top_pnr_nostub.v"
        printf '\n// Added by fix_eco2.sh for GLS: the cell model has no ANTENNA module\nmodule ANTENNA (A);\n  input A;\nendmodule\n' >> "$OUT/soc_top_pnr.v"
        echo "== empty module ANTENNA added for GLS, the original is soc_top_pnr_nostub.v"
    fi
}

# Layout C: tests of V2-29 on the server (dual_* with CORE1=1, the other SoC tests, riscv-tests), as in
# appendix/gls_soc_v2/core1, now with SDF. No benchmark and no power
core1_list() { (cd "$R" && CORE1=1 bash scripts/gls_soc.sh --list | grep -v '/bench_soc/'); }
dual_images() {  # v212_eval was made for one core, so the dual_* images can be missing
    local t d f need_t="dual_bus dual_clint_pmu dual_core dual_ipc_fifo dual_mbox_irq dual_wdt" miss
    local to=$R/tb/soc/out/soc/fw
    all_dual() { for t in $need_t; do for f in imem.hex dmem.hex imem1.hex tohost; do [ -s "$1/$t.$f" ] || return 1; done; done; }
    if ! all_dual "$to"; then
        for d in "${DUAL_IMG:-}" "$HOME"/*/tb/soc/out/soc/fw; do
            [ -n "$d" ] && [ "$d" != "$to" ] && all_dual "$d" || continue
            mkdir -p "$to" && cp -L "$d"/dual_*.{imem.hex,dmem.hex,imem1.hex,tohost} "$to/"
            echo "== dual_* images copied from $d"
            break
        done
    fi
    all_dual "$to" || { echo "ERROR: no dual_* images in $to and in ~/*/tb/soc/out/soc/fw, set DUAL_IMG"; return 1; }
    miss=$(core1_list | while read -r f; do [ -f "$R/$f" ] || echo "${f##*/}"; done | sed 's/\..*//' | sort -u | tr '\n' ' ')
    echo "== GLS images: dual_* ok, tests without an image (left out): ${miss:-none}"
}
do_gls_core1() {
    local rc=0 c d t sdf lib mtm t0 cost=0 n
    need "$OUT/soc_top.sdf" "$R/scripts/gls_soc.sh"
    unstub
    dual_images || return 1
    case $GLS_CORNERS in *min*) echo "== $(now) sdf"; v214 sdf || die "no Tempus SDF" ;; esac
    stub_diode
    t=$(core1_list | grep '\.tohost$' | while read -r c; do [ -f "$R/$c" ] && basename "$c" .tohost; done | tr '\n' ' ')
    for c in $GLS_CORNERS; do
        case $c in
            max) d=gls_sdf_max_all; sdf=$OUT/soc_top.sdf;        lib=slow; mtm=MAXIMUM ;;
            min) d=gls_sdf_min;     sdf=$W/sdf/soc_top_hold.sdf; lib=fast; mtm=MINIMUM ;;
        esac
        mkdir -p "$W/$d"
        if [ $c = min ] && [ "$(left)" -lt $((cost * 13 / 10 + 5)) ]; then
            echo "not run, only $(left) min left. Next job: GLS_CORNERS=min bash ~/n36/fix_eco2.sh $SRC $NEW gls" | tee "$W/$d/note.txt"
            continue
        fi
        echo "== $(now) gls $c corner, CORE1=1, $(echo $t | wc -w) tests ($(left) min left)"
        t0=$(elapsed)
        # OUT must be relative (docs/sta_results.md 10.6)
        (cd "$R" && timeout -k 60 "$(left)m" env CORE1=1 NETLIST="$OUT/soc_top_pnr.v" SDF="$sdf" SDF_MTM=$mtm \
            GLS_LIB="$STR/${lib}_vdd1v0_basicCells.v" HALF=5 T="$t" OUT="${W#"$R"/}/$d" bash scripts/gls_soc.sh)
        cost=$(($(elapsed) - t0))
        echo "SDF warnings:"; grep -oE '\*[WE],SDF[A-Z]+' "$W/$d/elab.log" 2>/dev/null | sort | uniq -c
        n=$(grep -cE 'PASS: dual_' "$W/$d/summary.txt" 2>/dev/null)
        gls_ok $d && [ "${n:-0}" -ge 6 ] || { echo "ERROR: gls $c corner failed: $(gls_line $d), ${n:-0} dual_* passed"; rc=1; }
        echo "== gls $c: $(gls_line $d), dual_* passed: ${n:-0}, $cost min"
    done
    gls_ok gls_sdf_max_all || { echo "ERROR: no passing max corner run"; rc=1; }
    return $rc
}
do_gls() {
    local rc=0 s d t
    if [ $KIND = C ]; then do_gls_core1; return; fi
    need "$OUT/soc_top.sdf" "$R/power/run_power_post_meas.sh"
    unstub
    echo "== $(now) sdf"
    v214 sdf || die "no Tempus SDF"
    stub_diode
    for s in gls_all:gls_sdf_max_all gls_min:gls_sdf_min gls_bench:gls_sdf_max_bench; do
        d=${s#*:}; s=${s%:*}
        echo "== $(now) $s ($(left) min left)"
        if [ $s = gls_bench ] && [ "$(left)" -lt 115 ] && gls_ok gls_sdf_max_all; then
            # gls_all already ran the 3 benchmarks with the same SDF, model and SAIF=1
            mkdir -p "$W/$d/saif"
            for t in coremark_rv32im dhrystone_rv32im accel_bench_rv32im; do
                cp "$W/gls_sdf_max_all/$t.log" "$W/$d/" && cp "$W/gls_sdf_max_all/saif/$t.saif" "$W/$d/saif/" || rc=1
            done
            echo "gls-soc: 3 passed, 0 failed (copied from gls_all, no time for another run)" > "$W/$d/summary.txt"
        else
            v214 $s
        fi
        gls_ok $d || { echo "ERROR: $s failed: $(gls_line $d)"; rc=1; }
        echo "== $s: $(gls_line $d)"
    done
    echo "== $(now) power_meas, MEAS_PERIOD=10"
    v214 power_meas
    grep -q '^| `coremark_rv32im`' "$POST/summary.md" 2>/dev/null || { echo "ERROR: no power of coremark"; rc=1; }
    return $rc
}

# ---- summary and main ----------------------------------------------------------------------
write_summary() {
    local p u d s
    {
        echo "fix_eco2 $SRC -> $NEW, $(now), commit $(cd "$R" && git log -1 --format=%h)"
        for s in eco pv sta signoff gls; do echo "step $s: $(cat "$F/state_$s" 2>/dev/null || echo 'not run')"; done
        p=$(cat "$F/chosen_period" 2>/dev/null)
        echo "chosen period: ${p:-none} ns$(period_note "$p")"
        echo "Innovus: $(grep -hE '^ECO: (COUNT|FINAL)' "$OUT/eco_steps.txt" 2>/dev/null | tail -2 | sed 's/^ECO: //' | tr '\n' ' ')"
        grep -h '^ECO: CLOCK' "$OUT/eco_steps.txt" 2>/dev/null | sort -u | sed 's/^ECO: CLOCK/Clock net/'
        echo "max_tran: $(key "$OUT/eco_steps.txt" max_tran)"
        for d in "$R"/sta/out_"${NEW}"_p*_base "$R"/sta/out_"${NEW}"_p*_unc; do
            [ -s "$d/summary.txt" ] || continue
            u=${d##*_}; p=${d##*_p}; p=${p%_$u}
            echo "STA ${p/p/.} ns $u: setup $(key "$d/summary.txt" setup_ns) hold $(key "$d/summary.txt" hold_ns) removal $(key "$d/summary.txt" removal_ns)"
        done
        echo "Pegasus, source $SRC: DRC $(pv_total drc "$ST"), antenna $(pv_total ant "$ST"), LVS $(pv_lvs "$ST")"
        echo "Pegasus, new $NEW: DRC $(pv_total drc "$NEW"), antenna $(pv_total ant "$NEW"), LVS $(pv_lvs "$NEW")"
        sed 's/^/  round /' "$F/rounds.txt" 2>/dev/null
        echo "LEC: $(cat "$W/lec_result" 2>/dev/null || echo 'not run')"
        d=$(find "$IR" -name VDD.main.rpt 2>/dev/null | head -1)
        echo "IR: $([ -n "$d" ] && grep -hE -m2 'IR drop: |Number of Violations' "$d" | tr '\n' ' ' || echo 'not run')"
        for d in gls_sdf_max_all gls_sdf_min gls_sdf_max_bench; do
            [ $KIND$d != Cgls_sdf_max_bench ] || continue
            s=$(gls_line $d); [ -n "$s" ] || s=$(cat "$W/$d/note.txt" 2>/dev/null)
            [ $KIND != C ] || s="${s:-not run} (dual_* passed: $(grep -cE 'PASS: dual_' "$W/$d/summary.txt" 2>/dev/null))"
            echo "GLS $d: ${s:-not run}"
        done
        [ ! -s "$SKIPF" ] || { echo "Innovus commands that ended a session:"; sort -u "$SKIPF" | sed 's/^/  /'; }
        [ $KIND != C ] || return 0
        echo "Power (mW, uJ):"; grep -h '^|' "$POST/summary.md" 2>/dev/null || echo "  not run"
    } > "$SUM"
}
STEPS="eco pv sta signoff gls"
clean_step() {  # Remove the results of these steps, so the summary never shows old numbers
    local s
    for s in "$@"; do
        rm -f "$F/state_$s"
        case $s in
            pv)      rm_new "$R/pnr"/run_pv_{stream,drc,ant,lvs}_v214_"$NEW" ;;
            sta)     rm -f "$F/chosen_period"; rm_new "$R"/sta/out_"${NEW}"_p* ;;
            signoff) rm_new "$W/lec_g2g" "$W/lec_g2g_nodiode" "$W/lec_result" "$IR" ;;
            gls)     rm_new "$W/sdf" "$W/gls_sdf_max_all" "$W/gls_sdf_min" "$W/gls_sdf_max_bench" "$POST" ;;
        esac
    done
}
unstub() {  # Take the empty ANTENNA module of the gls step out again before Tempus and LEC
    [ ! -s "$OUT/soc_top_pnr_nostub.v" ] || mv -f "$OUT/soc_top_pnr_nostub.v" "$OUT/soc_top_pnr.v"
}
run_step() {  # Runs do_<step> in a subshell, writes state_<step>, returns its rc
    local s=$1 prev= x rc why t
    for x in $STEPS; do [ "$x" = "$s" ] && break; prev=$x; done
    if [ -n "$prev" ] && ! grep -q '^OK' "$F/state_$prev" 2>/dev/null; then
        why=$(cat "$F/state_$prev" 2>/dev/null || echo 'not run')
        case $why in SKIP*) ;; *) why="SKIP, step $prev: $why" ;; esac
        clean_step "$s"
        echo "$why" > "$F/state_$s"
        echo "== $s: $why"
        return 1
    fi
    # eco and pv can change the layout, so every later result is old. A new period changes only IR
    case $s in
        eco) clean_step pv sta signoff gls ;;
        pv)  clean_step sta signoff gls ;;
        sta) clean_step signoff ;;
    esac
    if [ "$KIND$s" = Cgls ] && [ "$STEP" = gls ]; then
        rm -f "$F/state_gls"; rm_new "$W/sdf"      # Only the corners that run now
        case $GLS_CORNERS in *max*) rm_new "$W/gls_sdf_max_all" ;; esac
        case $GLS_CORNERS in *min*) rm_new "$W/gls_sdf_min" ;; esac
    else
        clean_step "$s"
    fi
    echo; echo "== $(now) step $s of $NEW, $(elapsed) min used"
    t=$(elapsed)
    (disk_ok; "do_$s") 2>&1 | tee "$F/log_$s.txt"
    rc=${PIPESTATUS[0]}
    if [ "$rc" = 0 ]; then echo "OK, $(($(elapsed) - t)) min" > "$F/state_$s"
    else
        why=$(grep '^ERROR' "$F/log_$s.txt" | tail -1)
        echo "FAIL, ${why:-rc $rc}" > "$F/state_$s"
    fi
    echo "== $s: $(cat "$F/state_$s")"
    return "$rc"
}

cd "$R" || die "no $R"
need "$V214" "$R/syn/constraints/soc.sdc" "$R/pnr/scripts/run_all.tcl"
grep -qF 'NT=${NT:-$TAG}' "$V214" || die "$V214 does not take NT for an unknown tag yet (fix of 11/12)"
# Never write over a layout that another script made
if [ ! -e "$F/.owner" ] && { [ -e "$RUN" ] || [ -e "$OUT" ] || [ -e "$W" ]; }; then
    die "a layout with tag $NEW exists and is not from this script"
fi
if [ -e "$F/.owner" ] && [ "$(cat "$F/.owner")" != "$SRC" ]; then die "$NEW was made from $(cat "$F/.owner")"; fi
mkdir -p "$F" && echo "$SRC" > "$F/.owner"
STAMP=$(mktemp) || die "mktemp failed"
inputs > "$STAMP"
disk_ok
echo "== fix_eco2.sh $SRC $NEW $STEP (layout $KIND), $(now), commit $(git log -1 --format=%h)"
rc=0
if [ "$STEP" = probe ]; then
    (do_probe) 2>&1 | tee "$F/log_probe.txt"; rc=${PIPESTATUS[0]}
else
    todo=$STEP
    [ "$STEP" = all ] && todo=$STEPS
    for s in $todo; do run_step "$s" || rc=1; done
    [ -s "$F/rdb_boxes.py" ] || write_py
    write_summary
    cp "$SUM" "$HOME/n36/" 2>/dev/null
    echo; echo "==================== $SUM"; cat "$SUM"
fi
check_inputs_untouched
echo "== fix_eco2.sh $SRC $NEW $STEP ended $(now), $(elapsed) min, rc $rc"
exit $rc
