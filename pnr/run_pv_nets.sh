#!/bin/bash
# run_pv_nets.sh - which nets carry the Pegasus DRC and antenna results of a layout, and which
# antenna and via rules the tech LEF gives Innovus (to compare with the Pegasus deck).
# Only reads the database and the result files. From the repo on the school server:
#   PV_DB=<route.enc.dat> PV_TAG=<tag of run_pegasus.sh> bash pnr/run_pv_nets.sh
# Example (final V1 layout, GDS with macro pins only):
#   PV_DB=$HOME/RV32i-SoC/pnr/run_soc_p9/DBS/route_trim.enc.dat PV_TAG=v1pins bash pnr/run_pv_nets.sh
# Uses pnr/run_pv_drc_<tag>/ and pnr/run_pv_ant_<tag>/ if they exist.
# Output: pnr/run_pv_nets_<tag>/ (boxes.txt, nets.txt, innovus.log, tech_lef_rules.txt).
set -u
cd "$(dirname "$0")/.." || exit 1
REPO=$PWD
: "${PV_DB:?set PV_DB to the routed database}"
case "$PV_DB" in /*) ;; *) PV_DB=$REPO/$PV_DB ;; esac
[ -e "$PV_DB" ] || { echo "ERROR: $PV_DB not found"; exit 1; }
PV_TAG=${PV_TAG:-v1pins}
PV_TOP=${PV_TOP:-soc_top}
TECH_LEF=${TECH_LEF:-${PDK_DIR:-$HOME/PDK_GPDK45}/lef/gsclib045_tech.lef}
RUN=$REPO/pnr/run_pv_nets_$PV_TAG
mkdir -p "$RUN" || exit 1
PY="env -u LD_LIBRARY_PATH python3 -I"

: > "$RUN/boxes.txt"
for flow in drc ant; do
    rdb=$REPO/pnr/run_pv_${flow}_$PV_TAG/$PV_TOP.$flow.ascii
    if [ -s "$rdb" ]; then
        $PY "$REPO/pnr/pv_drc_report.py" "$rdb" --boxes "$RUN/boxes_$flow.txt" > /dev/null
        cat "$RUN/boxes_$flow.txt" >> "$RUN/boxes.txt"
        echo "== $flow: $(wc -l < "$RUN/boxes_$flow.txt") result boxes from $rdb"
    fi
done
[ -s "$RUN/boxes.txt" ] || { echo "ERROR: no results found for tag $PV_TAG"; exit 1; }

echo "== Tech LEF rules that Innovus uses ($TECH_LEF)"
{
    echo "# Antenna and via related statements of $TECH_LEF"
    grep -n -E "^LAYER|ANTENNA|MINIMUMCUT|MAXVIASTACK|ENCLOSURE|ARRAYSPACING|STACK" "$TECH_LEF"
} > "$RUN/tech_lef_rules.txt"
grep -c ANTENNA "$TECH_LEF" | sed 's/^/   ANTENNA lines: /'
grep -n -E "MAXVIASTACK|MINIMUMCUT" "$TECH_LEF" | head -5 | sed 's/^/   /'
grep -n -E "ANTENNA" "$TECH_LEF" | grep -i -E "metal5|cum|ratio" | head -8 | sed 's/^/   /'

command -v innovus > /dev/null || { echo "ERROR: innovus not found"; exit 1; }
cd "$RUN" || exit 1
rm -f innovus.log* innovus.cmd*
export PV_DB PV_TOP PV_BOXES=$RUN/boxes.txt PV_OUT=$RUN/nets.txt
echo "== $(date '+%H:%M') innovus batch (read only), log: $RUN/innovus.log"
innovus -batch -files "$REPO/pnr/scripts/pv_nets.tcl" -log innovus.log < /dev/null > /dev/null 2>&1 || true
echo "== $(date '+%H:%M') done"
grep '^PV:' innovus.log
[ -s nets.txt ] || { echo "== No nets.txt, errors:"; grep -E '\*\*ERROR' innovus.log | head -10; exit 1; }

echo "== Objects per rule and net (count, rule, type, layer or via, net)"
sed 's/ {[^}]*}//' nets.txt | awk '{print $1, $2, $3, $4}' | sort | uniq -c | sort -k2,2 -k1,1rn | head -60
echo "== Boxes with no object found"
grep -c ' none ' nets.txt
