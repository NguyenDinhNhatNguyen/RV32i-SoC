#!/bin/bash
# run_lec_soc.sh - LEC-01: Conformal run of soc_top, RTL against the Genus netlist.
# Runs on the school server (needs the lec command). From anywhere inside the repo:
#   bash lec/run_lec_soc.sh                                   foreground
#   nohup bash lec/run_lec_soc.sh > ~/lec_soc_run.txt 2>&1 &  background
#
# Environment (all optional):
#   SRC_DIR=syn/out_soc       where make synth-soc wrote the netlist
#   LEC_DIR=syn/out_soc_lec   private copy of the netlist and the results, so a new
#                             make synth-soc by someone else cannot change the netlist mid-run
#   ONE_LINE=1                write the golden read design as one long line (like
#                             core_rtl2gate.do) instead of lines continued with a backslash
#   MACRO_MODE=undef|lib|verilog   how sram_2k_macro is declared before read design
#                             undef    set undefined cell black_box (default). Worked in the 13/11
#                                      check run, but it hides ANY undefined module
#                             lib      read library -append -liberty sram_2k_macro.lib (not tried)
#                             verilog  read library -append -verilog sram_2k_macro.v (not tried)
#   THREADS=N                 add "set parallel option -threads N" before compare (syntax from
#                             help on the server, effect and licence not tried). Not set by default
#   SEQ_FEEDBACK=1            add "set flatten model -seq_constant_feedback" after the other
#                             flatten options, for flops that only reload their reset constant
#                             (the 11 Non-equivalent points of docs/implementation/equivalence_checking.md 4). Tried 20/11 on
#                             LEC-02 (syn/out_soc_lec4): same result as without it
#   SEQ_EFFORT=high           add "set flatten model -seq_constant_effort high" (deeper search for
#                             flops that are constant over all reachable states), tried for the
#                             last Non-equivalent point of LEC-02 (clk_cnt_reg[15], 21/11)
#   LEC_XL=1                  start lec with -xl and run "analyze datapath -module -verbose"
#                             before compare (licence not tried on the server yet)
#   DRY_RUN=1                 only check the inputs and write the dofile, do not start lec
#   CORE1=0|1                 second core (V2-26). Default: the core1= field of summary.txt, so the
#                             golden RTL gets the same SOC_ENABLE_CORE1_DEFAULT as the netlist. A
#                             CORE1 that differs from summary.txt stops the script
#   CORE5=1, CORE5_OVERLAP=1, CORE5_DEFS="..."   same meaning as in synth_soc.tcl (5-stage core)
#   EXTRA=1, SOC_HAS_IPC_FIFO=1, SOC_HAS_SHA256=1, SOC_HAS_PMU=1, SHA_ROUND_CYCLES=N
#                             same meaning as in synth_soc.tcl (extra blocks, off by default).
#                             summary.txt does not record these, so set them exactly as for
#                             make synth-soc. One -define was checked on Conformal 24.1 (08/12,
#                             -define NAME=VALUE works); several -define options in one read
#                             design were not tried yet
#
# The script stops before lec while a TODO_MACRO marker is in the dofile template.
# The netlist copy and the results stay in LEC_DIR and must not go to git.

set -u
cd "$(dirname "$0")/.." || { echo "ERROR: cannot change to the repo root"; exit 1; }

SRC_DIR=${SRC_DIR:-syn/out_soc}
LEC_DIR=${LEC_DIR:-syn/out_soc_lec}
ONE_LINE=${ONE_LINE:-0}
MACRO_MODE=${MACRO_MODE:-undef}
DRY_RUN=${DRY_RUN:-0}
SEQ_FEEDBACK=${SEQ_FEEDBACK:-0}
SEQ_EFFORT=${SEQ_EFFORT:-}
LEC_XL=${LEC_XL:-0}
NETLIST_SRC=$SRC_DIR/soc_top_netlist.v
TEMPLATE=lec/soc_rtl2gate.do.in
DO=lec/soc_rtl2gate.do

die() { echo "ERROR: $*"; exit 1; }

# 1. Inputs
[ -f "$TEMPLATE" ]    || die "$TEMPLATE not found"
[ -f "$NETLIST_SRC" ] || die "$NETLIST_SRC not found, run make synth-soc first (or set SRC_DIR)"
if [ "$DRY_RUN" != 1 ]; then
    command -v lec > /dev/null || die "lec (Conformal) not found, this runs on the school server"
fi
[ -f "$HOME/PDK_GPDK45/lib/slow_vdd1v0_basiccells.v" ] || \
    echo "WARNING: ~/PDK_GPDK45/lib/slow_vdd1v0_basiccells.v not found, read library will fail"

echo "== Inputs"
echo "repo commit : $(git log -1 --format='%h %s' 2> /dev/null || echo 'no git here')"
echo "netlist     : $NETLIST_SRC ($(wc -c < "$NETLIST_SRC") bytes, $(date -r "$NETLIST_SRC" '+%d/%m %H:%M'))"
if [ -f "$SRC_DIR/summary.txt" ]; then
    echo "synth summary: $(cat "$SRC_DIR/summary.txt")"
fi
# Files newer than the netlist were changed after synthesis (for example by git pull).
newer=$(find rtl \( -name '*.v' -o -name '*.vh' \) -newer "$NETLIST_SRC" | sort)
if [ -n "$newer" ]; then
    echo "WARNING: these RTL files are newer than the netlist, check whether they changed the design"
    echo "         after make synth-soc:"
    echo "$newer" | sed 's/^/           /'
else
    echo "RTL check   : no RTL file is newer than the netlist"
fi

# 2. Private copy of the netlist and the output folder
mkdir -p "$LEC_DIR/reports"
cp "$NETLIST_SRC" "$LEC_DIR/soc_top_netlist.v"
cp "$SRC_DIR/summary.txt" "$LEC_DIR/synth_summary.txt" 2> /dev/null || true

# 2b. Defines of the golden RTL: the same list as synth_soc.tcl builds from the environment
sum_core1=""
if [ -f "$SRC_DIR/summary.txt" ]; then
    sum_core1=$(grep -o 'core1=[01]' "$SRC_DIR/summary.txt" | cut -d= -f2)
fi
if [ -z "${CORE1:-}" ]; then
    CORE1=${sum_core1:-0}
elif [ -n "$sum_core1" ] && [ "$CORE1" != "$sum_core1" ]; then
    die "CORE1=$CORE1 but $SRC_DIR/summary.txt has core1=$sum_core1"
fi
case "$CORE1" in
    0|1) ;;
    *) die "CORE1 must be 0 or 1" ;;
esac
EXTRA=${EXTRA:-0}
defs=""
core5_files=""
if [ "${CORE5:-0}" != 0 ]; then
    core5_files=$(ls rtl/core5/*.v 2> /dev/null | sort)
    defs="$defs CORE5"
    [ "${CORE5_OVERLAP:-0}" != 0 ] && defs="$defs RV5_MEM_OVERLAP_DEFAULT=1"
    defs="$defs ${CORE5_DEFS:-}"
fi
[ "$CORE1" = 1 ] && defs="$defs SOC_ENABLE_CORE1_DEFAULT=1"
has_ipc=0; has_sha=0; has_pmu=0
[ "${SOC_HAS_IPC_FIFO:-$EXTRA}" != 0 ] && has_ipc=1
[ "${SOC_HAS_SHA256:-$EXTRA}" != 0 ] && has_sha=1
[ "${SOC_HAS_PMU:-$EXTRA}" != 0 ] && has_pmu=1
[ "$has_ipc" = 1 ] && defs="$defs SOC_HAS_IPC_FIFO=1"
if [ "$has_sha" = 1 ]; then
    defs="$defs SOC_HAS_SHA256=1"
    [ "${SHA_ROUND_CYCLES:-1}" != 1 ] && defs="$defs SOC_SHA_ROUND_CYCLES_DEFAULT=$SHA_ROUND_CYCLES"
fi
[ "$has_pmu" = 1 ] && defs="$defs SOC_HAS_PMU=1"
def_opts=""
n_defs=0
for d in $defs; do
    def_opts="$def_opts -define $d"
    n_defs=$((n_defs + 1))
done
echo "golden defs : ${defs:- (none)}"
[ "$n_defs" -gt 1 ] && echo "WARNING: $n_defs -define options in one read design, not tried on the server yet"

# 3. Golden file list: same set as synth_soc.tcl
files=""
add_files() {
    local f
    for f in "$@"; do
        [ -f "$f" ] || die "RTL file $f not found"
        files="$files $f"
    done
}
add_files $(ls rtl/core/rv32_*.v 2> /dev/null | sort)
add_files $(ls rtl/bus/*.v 2> /dev/null | sort)
add_files $(ls rtl/mem/*.v 2> /dev/null | sort)
# The extra blocks are read only when enabled. soc_top does not instantiate them otherwise, and
# Conformal stops on any read error even in a module that is never elaborated (08/12:
# VLG4.3 on rnd_q, used before its declaration under `default_nettype none in sha256_apb.v)
periph_files=""
for f in $(ls rtl/periph/*.v 2> /dev/null | sort); do
    case "$f" in
        rtl/periph/ipc_fifo_apb.v) [ "$has_ipc" = 1 ] || continue ;;
        rtl/periph/sha256_apb.v)   [ "$has_sha" = 1 ] || continue ;;
        rtl/periph/pmu_apb.v)      [ "$has_pmu" = 1 ] || continue ;;
    esac
    periph_files="$periph_files $f"
done
add_files $periph_files
add_files rtl/accel/pe.v rtl/accel/accelerator_top.v rtl/accel/accel_wrapper.v rtl/accel/accel_apb.v
[ -n "$core5_files" ] && add_files $core5_files

tmp_reads=$(mktemp)
trap 'rm -f "$tmp_reads"' EXIT
if [ "$ONE_LINE" = 1 ]; then
    echo "read design -golden -verilog$def_opts$files" > "$tmp_reads"
else
    # One file per line, each line but the last ends with a backslash
    echo "read design -golden -verilog$def_opts \\" > "$tmp_reads"
    set -- $files
    while [ $# -gt 1 ]; do
        echo " $1 \\" >> "$tmp_reads"
        shift
    done
    echo " $1" >> "$tmp_reads"
fi

# Optional parallel option, written before compare (see the template)
tmp_par=$(mktemp)
if [ -n "${THREADS:-}" ]; then
    case "$THREADS" in
        ''|*[!0-9]*) die "THREADS must be a number" ;;
    esac
    echo "set parallel option -threads $THREADS" > "$tmp_par"
fi

# Optional flatten option for constant flops with a hold mux (see the template)
tmp_seq=$(mktemp)
case "$SEQ_FEEDBACK" in
    1) echo "set flatten model -seq_constant_feedback" > "$tmp_seq" ;;
    0) ;;
    *) die "SEQ_FEEDBACK must be 0 or 1" ;;
esac
case "$SEQ_EFFORT" in
    high|medium) echo "set flatten model -seq_constant_effort $SEQ_EFFORT" >> "$tmp_seq" ;;
    '') ;;
    *) die "SEQ_EFFORT must be empty, medium or high" ;;
esac

# Macro declaration, written before read design (see the template)
tmp_macro=$(mktemp)
tmp_dp=$(mktemp)
lec_flags=""
case "$LEC_XL" in
    1) lec_flags="-xl"
       echo "analyze datapath -module -verbose" > "$tmp_dp" ;;
    0) ;;
    *) die "LEC_XL must be 0 or 1" ;;
esac
trap 'rm -f "$tmp_reads" "$tmp_macro" "$tmp_par" "$tmp_seq" "$tmp_dp"' EXIT
case "$MACRO_MODE" in
    lib)     echo "read library -both -append -liberty ~/PDK_GPDK45/lib/sram_2k_macro.lib" > "$tmp_macro" ;;
    verilog) echo "read library -both -append -verilog ~/PDK_GPDK45/lib/sram_2k_macro.v" > "$tmp_macro" ;;
    undef)   echo "set undefined cell black_box -noascend -both" > "$tmp_macro" ;;
    *)       die "MACRO_MODE must be lib, verilog or undef" ;;
esac

sed -e "s|@@NETLIST@@|$LEC_DIR/soc_top_netlist.v|g" \
    -e "s|@@OUTDIR@@|$LEC_DIR/reports|g" \
    -e "/@@RTL_READ@@/{r $tmp_reads" \
    -e "d}" \
    -e "/^\/\/ @@MACRO@@\$/{r $tmp_macro" \
    -e "d}" \
    -e "/^\/\/ @@PARALLEL@@\$/{r $tmp_par" \
    -e "d}" \
    -e "/^\/\/ @@DATAPATH@@\$/{r $tmp_dp" \
    -e "d}" \
    -e "/^\/\/ @@SEQ_FEEDBACK@@\$/{r $tmp_seq" \
    -e "d}" "$TEMPLATE" > "$DO"
echo "== Dofile written: $DO ($(echo $files | wc -w) golden RTL files, ONE_LINE=$ONE_LINE, MACRO_MODE=$MACRO_MODE, THREADS=${THREADS:-off}, SEQ_FEEDBACK=$SEQ_FEEDBACK, SEQ_EFFORT=${SEQ_EFFORT:-default}, LEC_XL=$LEC_XL, CORE1=$CORE1, defines:${defs:- none})"

if grep -q 'TODO_MACRO' "$DO"; then
    echo "STOP: a TODO_MACRO marker is still in the dofile, lec was not started."
    [ "$DRY_RUN" = 1 ] && exit 0
    exit 1
fi
if [ "$DRY_RUN" = 1 ]; then
    echo "DRY_RUN=1: lec not started"
    exit 0
fi

# 4. Run Conformal. < /dev/null so lec exits if the dofile stops midway
echo "== Starting lec at $(date '+%H:%M:%S'), log: $LEC_DIR/lec.txt"
start=$(date +%s)
lec $lec_flags -nogui -dofile "$DO" < /dev/null > "$LEC_DIR/lec.txt" 2>&1 || true
echo "== lec finished after $(( ($(date +%s) - start) / 60 )) min"

# 5. Summary: same grep as make lec-core, plus the lines about the black box command
echo "== Result lines"
grep -E 'Compare Results|Non-equivalent|Equivalent|Abort|Unmapped|// Error' "$LEC_DIR/lec.txt" | tail -20
echo "== Lines mentioning black box"
grep -n -i 'black box' "$LEC_DIR/lec.txt" | head -12

# 6. Safety: no netlist, SDF, SPEF or GDS may reach git
if git status --short 2> /dev/null | grep -E '_netlist\.v|\.sdf|\.spef|\.gds'; then
    echo "WARNING: the files above show up in git status. Do not add them (no git add -f)."
fi
echo "Done. Reports are in $LEC_DIR/reports, copy only the text reports to appendix/lec_soc/."
