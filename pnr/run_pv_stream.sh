#!/bin/bash
# run_pv_stream.sh - export a GDS for Pegasus DRC from a routed Innovus database, with the
# sram_2k_macro LEF geometry written in (streamOut -outputMacros), because the macro has no GDS.
# Only reads the database. From the repo on the school server:
#   PV_DB=<route.enc.dat> bash pnr/run_pv_stream.sh
# Final V1 layout (PD-08): PV_DB=$HOME/RV32i-SoC/pnr/run_soc_p9/DBS/route_trim.enc.dat
# Optional: PV_TOP (default soc_top), PV_TAG (default v1), PV_MAP and PV_MERGE (default: the same
# map file and standard cell GDS as pnr/scripts/config.tcl), PV_KEEP_OBS=1 (keep the LEF obstructions).
# By default the LEFOBS lines are removed from a copy of the map file, so the macro is written with
# its pins only, and Metal10, Metal11, Via9, Via10 are added (the PDK map stops at Metal9). The PDK map puts LEFPIN and LEFOBS of a layer on the same GDS layer: the Metal3 OBS
# (the whole 80 x 100 um macro) then merges with every Metal3 signal pin, which Pegasus reads as one
# huge shape that shorts all pins of the macro (false DRC width/spacing and antenna results, 01/12).
# Output: pnr/run_pv_stream_<tag>/soc_top_pv.gds (ignored by .gitignore), streamOut_pv.map, innovus.log.
# Then: PV_GDS=pnr/run_pv_stream_<tag>/soc_top_pv.gds bash pnr/run_pegasus.sh
set -u
cd "$(dirname "$0")/.." || exit 1
REPO=$PWD
: "${PV_DB:?set PV_DB to the routed database, for example \$HOME/RV32i-SoC/pnr/run_soc_p9/DBS/route_trim.enc.dat}"
case "$PV_DB" in /*) ;; *) PV_DB=$REPO/$PV_DB ;; esac
[ -e "$PV_DB" ] || { echo "ERROR: $PV_DB not found"; exit 1; }
PV_TOP=${PV_TOP:-soc_top}
PV_TAG=${PV_TAG:-v1}
PV_MAP=${PV_MAP:-/home/eda/library/cadence/gpdk045_v_6_0/soce/streamOut.map}
PV_MERGE=${PV_MERGE:-/home/eda/library/cadence/gsclib045_all_v4.7/gsclib045/gds/gsclib045.gds}
[ -r "$PV_MAP" ]   || { echo "ERROR: map file $PV_MAP not readable"; exit 1; }
[ -r "$PV_MERGE" ] || { echo "ERROR: standard cell GDS $PV_MERGE not readable"; exit 1; }
command -v innovus > /dev/null || { echo "ERROR: innovus not found"; exit 1; }

RUN=$REPO/pnr/run_pv_stream_$PV_TAG
mkdir -p "$RUN" && cd "$RUN" || exit 1
# Map file for this run: a copy of the PDK map, (1) without LEFOBS lines unless PV_KEEP_OBS=1,
# (2) with the layers above Metal9 added. The PDK streamOut.map stops at Metal9, so streamOut drops
# every Metal10, Metal11, Via9 and Via10 shape. The V2-09 router used them (n_8383, n_4536, n_9599
# go up to Metal11), and Pegasus LVS saw each of those nets cut in two (3 OPEN, 02/12). The GDS
# numbers are the ones the Pegasus decks read (pvlLVS.rul layer_def 1029/1030/1060/1061, layer
# map soc_top.lmap: Metal10 152, Metal11 162, Via9 151, Via10 161). Each new layer copies the lines
# of the layer below it (Metal9 or Via8) with the new name and GDS number.
# PV_TOP_LAYERS="<from>:<to>:<gds> ..." changes the list, PV_TOP_LAYERS=none adds nothing.
PV_TOP_LAYERS=${PV_TOP_LAYERS:-Metal9:Metal10:152 Metal9:Metal11:162 Via8:Via9:151 Via8:Via10:161}
MAP_RUN=$RUN/streamOut_pv.map
if [ "${PV_KEEP_OBS:-0}" != 1 ]; then
    grep -v -E '^[[:space:]]*[A-Za-z0-9_]+[[:space:]]+LEFOBS[[:space:]]' "$PV_MAP" > "$MAP_RUN"
    echo "== Map without LEFOBS ($(grep -c LEFOBS "$PV_MAP") lines removed)"
else
    cp "$PV_MAP" "$MAP_RUN"
fi
if [ "$PV_TOP_LAYERS" != none ]; then
    for t in $PV_TOP_LAYERS; do
        IFS=: read -r from to gds <<< "$t"
        if grep -q -E "^[[:space:]]*$to[[:space:]]" "$MAP_RUN"; then
            echo "== Map already has $to, not added"; continue
        fi
        awk -v s="$from" -v d="$to" -v g="$gds" '
            $1 == s && NF >= 4 { $1 = d; $3 = g; print }
            $1 == "NAME" && index($2, s "/") == 1 { sub("^" s "/", d "/", $2); $3 = g; print }' \
            "$MAP_RUN" > "$RUN/add_$to.map"
        if [ -s "$RUN/add_$to.map" ]; then
            cat "$RUN/add_$to.map" >> "$MAP_RUN"
            echo "== Map: $to added as GDS $gds ($(wc -l < "$RUN/add_$to.map") lines copied from $from)"
        else
            echo "WARNING: no $from lines in the map, $to not added"
        fi
        rm -f "$RUN/add_$to.map"
    done
fi
PV_MAP=$MAP_RUN
export PV_DB PV_TOP PV_MAP PV_MERGE PV_OUTGDS=$RUN/${PV_TOP}_pv.gds
rm -f "$PV_OUTGDS" innovus.log* innovus.cmd*

echo "== Map file lines for LEF pins and obstructions (how the macro shapes are written)"
grep -i -E "LEFPIN|LEFOBS|^ *Metal[1-4] " "$PV_MAP" | head -20
echo "== Map file lines for the layers above Metal9"
grep -E "^[[:space:]]*(Metal1[01]|Via(9|10))[[:space:]]|^NAME[[:space:]]+(Metal1[01]|Via(9|10))/" "$PV_MAP"

echo "== $(date '+%H:%M') innovus batch, DB=$PV_DB, log: $RUN/innovus.log"
innovus -batch -files "$REPO/pnr/scripts/pv_stream.tcl" -log innovus.log < /dev/null > /dev/null 2>&1 || true
echo "== $(date '+%H:%M') done"

echo "== PV lines"
grep '^PV:' innovus.log
echo "== Errors (first 15)"
grep -E '\*\*ERROR' innovus.log | head -15
echo "== Warnings about streamOut or macros (first 15)"
grep -E '\*\*WARN' innovus.log | grep -i -E 'stream|macro|sram|merge|map|layer' | head -15
if [ -s "$PV_OUTGDS" ]; then
    echo "== GDS: $PV_OUTGDS ($(stat -c %s "$PV_OUTGDS") bytes)"
    echo "Next: PV_GDS=$PV_OUTGDS bash pnr/run_pegasus.sh"
else
    echo "== No GDS written"
fi
