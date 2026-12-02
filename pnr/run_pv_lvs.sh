#!/bin/bash
# run_pv_lvs.sh - Pegasus LVS of soc_top with the SRAM macro as a black box (V2-31).
# The macro has no GDS and no CDL (confirmed by the lecturer 22/10), so only its pins are compared:
#   layout  = GDS with the macro pins only (pnr/run_pv_stream.sh, no LEFOBS)
#   source  = Verilog of the same database (saveNetlist with power pins and physical cells, no
#             fillers) + an empty sram_2k_macro Verilog module made from the LEF pins, with bus
#             ports, + standard cell CDL of the PDK. The macro stub must be Verilog: the instances
#             connect whole buses (.A({...})), which Pegasus cannot map to bit pins of a CDL subckt
#             (NVN-13267, the bus is left floating).
#   rule    = lvs_black_box sram_2k_macro -source_layout, then the PDK deck pvlLVS.rul unchanged
# Only reads the database. From the repo on the school server:
#   PV_DB=<route.enc.dat> PV_GDS=<gds from run_pv_stream.sh> PV_TAG=<tag> bash pnr/run_pv_lvs.sh
# Example (final V1 layout):
#   PV_DB=$HOME/RV32i-SoC/pnr/run_soc_p9/DBS/route_trim.enc.dat \
#   PV_GDS=pnr/run_pv_stream_v1pins/soc_top_pv.gds PV_TAG=v1pins bash pnr/run_pv_lvs.sh
# Optional: PV_TOP (soc_top), PV_CDL (standard cell CDL), SRAM_LEF (macro LEF), PV_DECK_DIR,
#   PV_PARSE_ONLY=1 (build the inputs, check the rule file and stop), PV_LVS_EXCLUDE (cells left out
#   of the source Verilog, default the fillers FILL1..FILL64, which have no device in the layout).
#   The Verilog is written again when the database or pnr/scripts/pv_lvs_netlist.tcl is newer.
# Output: pnr/run_pv_lvs_<tag>/ (ignored by .gitignore): soc_top_lvs.v, sram_2k_macro_stub.v, rules.pvl,
#   source_lvs.v (macro stub + soc_top_lvs.v), pegasus.log, LVS report files.
set -u
cd "$(dirname "$0")/.." || exit 1
REPO=$PWD
: "${PV_DB:?set PV_DB to the routed database}"
: "${PV_GDS:?set PV_GDS to the GDS written by pnr/run_pv_stream.sh}"
for v in PV_DB PV_GDS; do case "${!v}" in /*) ;; *) printf -v "$v" '%s' "$REPO/${!v}" ;; esac; done
[ -e "$PV_DB" ]  || { echo "ERROR: $PV_DB not found"; exit 1; }
[ -r "$PV_GDS" ] || { echo "ERROR: $PV_GDS not readable"; exit 1; }
PV_TAG=${PV_TAG:-v1pins}
PV_TOP=${PV_TOP:-soc_top}
PV_DECK_DIR=${PV_DECK_DIR:-/home/eda/library/cadence/gpdk045_v_6_0/pvs}
PV_CDL=${PV_CDL:-/home/eda/library/cadence/gsclib045_all_v4.7/gsclib045/cdl/gsclib045.cdl}
SRAM_LEF=${SRAM_LEF:-${PDK_DIR:-$HOME/PDK_GPDK45}/lef/sram_2k_macro.lef}
DECK=$PV_DECK_DIR/pvlLVS.rul
for f in "$DECK" "$PV_DECK_DIR/pvs_control_file" "$PV_CDL" "$SRAM_LEF"; do
    [ -r "$f" ] || { echo "ERROR: $f not readable"; exit 1; }
done
command -v pegasus > /dev/null || { echo "ERROR: pegasus not found"; exit 1; }
command -v innovus > /dev/null || { echo "ERROR: innovus not found"; exit 1; }

RUN=$REPO/pnr/run_pv_lvs_$PV_TAG
mkdir -p "$RUN" && cd "$RUN" || exit 1

# 1. Source Verilog from the database
if [ ! -s soc_top_lvs.v ] || [ "$PV_DB" -nt soc_top_lvs.v ] || \
   [ "$REPO/pnr/scripts/pv_lvs_netlist.tcl" -nt soc_top_lvs.v ]; then
    rm -f innovus.log* innovus.cmd* soc_top_lvs.v
    PV_LVS_EXCLUDE=${PV_LVS_EXCLUDE:-FILL1 FILL2 FILL4 FILL8 FILL16 FILL32 FILL64}
    export PV_DB PV_TOP PV_LVS_EXCLUDE PV_OUTV=$RUN/soc_top_lvs.v
    echo "== $(date '+%H:%M') saveNetlist (read only), log: $RUN/innovus.log"
    innovus -batch -files "$REPO/pnr/scripts/pv_lvs_netlist.tcl" -log innovus.log < /dev/null > /dev/null 2>&1 || true
    grep '^PV:' innovus.log
fi
[ -s soc_top_lvs.v ] || { echo "ERROR: no source Verilog"; grep -E '\*\*ERROR' innovus.log | head; exit 1; }
echo "== Source Verilog: $(wc -l < soc_top_lvs.v) lines, modules: $(grep -c '^module' soc_top_lvs.v) (hierarchical, top $PV_TOP: $(grep -c "^module $PV_TOP" soc_top_lvs.v))"
echo "== Filler instances left in the source Verilog (expected 0): $(grep -c -E '^[[:space:]]*FILL[0-9]+[[:space:]]' soc_top_lvs.v)"

# 2. Macro stub: empty Verilog module, pins and directions from the LEF, bit pins NAME[i] grouped
# into buses [max:0] (the LEF may have Windows line ends: strip the carriage returns first)
awk '{ gsub(/\r/, "") }
     /^MACRO[ \t]+sram_2k_macro/ { m = 1 }
     m && /^[ \t]*PIN[ \t]/ { pin = $2; inpin = 1; next }
     m && inpin && /^[ \t]*DIRECTION[ \t]/ { dir[pin] = tolower($2) }
     m && inpin && /^[ \t]*END[ \t]/ && $2 == pin {
         inpin = 0; base = pin; idx = -1
         if (pin ~ /\[[0-9]+\]$/) { base = pin; sub(/\[.*$/, "", base)
                                      idx = pin; sub(/^.*\[/, "", idx); sub(/\]$/, "", idx); idx += 0 }
         if (!(base in seen)) { seen[base] = 1; order[++n] = base; bdir[base] = dir[pin]; msb[base] = -1 }
         if (idx > msb[base]) msb[base] = idx
     }
     m && /^END[ \t]+sram_2k_macro/ { m = 0 }
     END {
         printf "// sram_2k_macro: no netlist, empty module for the LVS black box\nmodule sram_2k_macro ("
         for (k = 1; k <= n; k++) printf "%s%s", (k > 1 ? ", " : ""), order[k]
         print ");"
         for (k = 1; k <= n; k++) {
             b = order[k]; d = bdir[b]
             if (d != "input" && d != "output") d = "inout"
             if (msb[b] >= 0) printf "  %s [%d:0] %s;\n", d, msb[b], b; else printf "  %s %s;\n", d, b
         }
         print "endmodule"; print ""
     }' "$SRAM_LEF" > sram_2k_macro_stub.v
cat sram_2k_macro_stub.v soc_top_lvs.v > source_lvs.v
echo "== Macro stub ports (LEF: VDD VSS CLK CEN WEN, A 10, D 32, Q 32 = 79 bits):"
grep -E '^  (input|output|inout)' sram_2k_macro_stub.v | sed 's/^/   /'
echo "== Macro stub bits: $(awk '/^  (input|output|inout)/ { if ($2 ~ /^\[/) { w = $2; gsub(/[\[\]]/, "", w); split(w, r, ":"); t += r[1] - r[2] + 1 } else t += 1 } END { print t + 0 }' sram_2k_macro_stub.v)"

# 3. Rule file: layout input and black box first, then the PDK deck (the layout statements of
# pvlLVS.rul are commented out, and pegasus -p needs them in the rule file; the deck includes
# ./pvs_control_file from the run folder). The source netlist goes on the command line.
cp "$PV_DECK_DIR/pvs_control_file" .
{
    echo "// Generated by pnr/run_pv_lvs.sh $(date '+%d/%m/%Y %H:%M')"
    echo "layout_path \"$PV_GDS\" gdsii;"
    echo "layout_primary \"$PV_TOP\";"
    echo "lvs_black_box sram_2k_macro -source_layout;"
    echo "include \"$DECK\";"
} > rules.pvl
if ! pegasus -p rules.pvl > parse.log 2>&1; then
    echo "ERROR: Pegasus could not parse rules.pvl, see $RUN/parse.log:"; tail -20 parse.log; exit 1
fi
echo "== Rule file parsed"
[ "${PV_PARSE_ONLY:-0}" = 1 ] && exit 0

# 4. LVS
echo "== $(date '+%H:%M') pegasus LVS, log: $RUN/pegasus.log"
pegasus -lvs \
        -source_verilog source_lvs.v -source_cdl "$PV_CDL" -source_top_cell "$PV_TOP" \
        -run_dir "$RUN" -log pegasus.log rules.pvl > stdout.log 2>&1
echo "== $(date '+%H:%M') pegasus exit code $?"
echo "== Bad pin mappings NVN-13267 (expected 0): $(grep -c 'NVN-13267' pegasus.log)"
echo "== Errors (first 15)"
grep -E '^(ERROR|WARNING)' pegasus.log | cut -c1-60 | sort | uniq -c | sort -rn | head -15
echo "== Last lines of the log"
tail -20 pegasus.log
echo "== Result lines in the run folder"
grep -l -i -E "correct|mismatch" ./* 2>/dev/null | head
grep -h -i -E "^ *(#.*)?(CORRECT|INCORRECT|Run Result|Final Result|LVS (Result|completed))" ./*.rep ./*.sum ./*.report ./*.lvsrpt 2>/dev/null | head -20
ls -la "$RUN" | head -40
