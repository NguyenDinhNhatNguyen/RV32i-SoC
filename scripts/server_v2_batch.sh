#!/usr/bin/env bash
# server_v2_batch.sh - runs the Genus sweeps of V2-08/V2-12 for the old core and the variants of the
# 5-stage core on ONE commit, each variant in its own clone so the runs never overwrite each other.
# Server only (needs genus). Start it detached, then read the table when it is done:
#   setsid nohup bash scripts/server_v2_batch.sh [commit] > ~/v2_batch.log 2>&1 < /dev/null &
#   cat ~/v2_batch/<commit>/summary_all.md
# Environment (all optional):
#   JOBS      Genus runs at the same time, default 3 (the limit is the number of Genus licenses)
#   PERIODS   clock periods in ns, default "6.667 5.5"
#   VARIANTS  default "core3 core5 core5_lfwd0 core5_ovl1" (see variant_env)
#   BATCH_DIR default ~/v2_batch, REPO_URL default origin of this repo, MAKE_CMD default make
set -u

JOBS=${JOBS:-3}
PERIODS=${PERIODS:-"6.667 5.5"}
VARIANTS=${VARIANTS:-"core3 core5 core5_lfwd0 core5_ovl1"}
BATCH_DIR=${BATCH_DIR:-$HOME/v2_batch}
# No git -C and no remote get-url: the server has an old git
REPO_URL=${REPO_URL:-$(cd "$(dirname "$0")/.." && git config --get remote.origin.url)}
MAKE_CMD=${MAKE_CMD:-make}

# One define per variant only, a list would be split by the shell
variant_env() {
    case $1 in
        core3)       echo "" ;;
        core5)       echo "CORE5=1" ;;
        core5_lfwd0) echo "CORE5=1 CORE5_DEFS=RV5_LOAD_FWD_DEFAULT=0" ;;
        core5_ovl1)  echo "CORE5=1 CORE5_OVERLAP=1" ;;
        *)           echo "ERROR" ;;
    esac
}

HASH=${1:-$(git ls-remote "$REPO_URL" refs/heads/main | cut -f1)}
[ -n "$HASH" ] || { echo "ERROR: cannot find the commit, pass it as the first argument"; exit 1; }
SHORT=${HASH:0:7}
OUT=$BATCH_DIR/$SHORT
mkdir -p "$OUT" || exit 1

run_one() {
    v=$1
    dir=$OUT/$v
    envs=$(variant_env "$v")
    [ "$envs" != ERROR ] || { echo "ERROR: unknown variant $v"; return 1; }
    if [ ! -d "$dir/.git" ]; then
        # The network of the server drops now and then, so try the clone three times
        n=0
        until git clone -q "$REPO_URL" "$dir"; do
            n=$((n + 1))
            [ $n -lt 3 ] || { echo "ERROR: clone of $v failed"; return 1; }
            rm -rf "$dir"; sleep 5
        done
    fi
    ( cd "$dir" && git checkout -q "$HASH" ) || { echo "ERROR: commit $HASH not found for $v"; return 1; }
    echo "$(date +%H:%M) start $v ($envs) at $SHORT"
    ( cd "$dir" && env $envs PERIODS="$PERIODS" $MAKE_CMD synth-soc-sweep ) > "$OUT/$v.log" 2>&1
    echo "$(date +%H:%M) done  $v rc=$?"
}
export -f run_one variant_env
export OUT HASH SHORT PERIODS MAKE_CMD REPO_URL

echo "commit $HASH, variants: $VARIANTS, periods: $PERIODS, $JOBS at a time"
running=$(pgrep -u "$USER" -c genus 2>/dev/null)
echo "Genus jobs already running for this user: ${running:-0}"
printf '%s\n' $VARIANTS | xargs -P "$JOBS" -I{} bash -c 'run_one {}'

{
    echo "Commit $HASH"
    echo
    echo "| Biến thể | Chu kỳ (ns) | WNS (ns) | F_max ước lượng (MHz) | Diện tích gồm macro (µm²) | Macro | Scan flop |"
    echo "| --- | --- | --- | --- | --- | --- | --- |"
    for v in $VARIANTS; do
        f=$OUT/$v/syn/out_soc_sweep/summary.md
        if [ -f "$f" ]; then
            awk -F'|' -v v="$v" 'NR > 2 && NF >= 8 { gsub(/ +/, " "); printf "| %s |%s|%s|%s|%s|%s|%s|\n", v, $2, $3, $5, $6, $7, $8 }' "$f"
        else
            echo "| $v | chưa có kết quả, xem $OUT/$v.log | | | | | |"
        fi
    done
    echo
    echo "Defines của lõi 5 tầng (từ log Genus):"
    for v in $VARIANTS; do
        l=$(grep -h -m1 '^SYN: rv32_core5 defines' "$OUT"/"$v"/syn/run_soc_sweep/p*/genus.log 2>/dev/null | head -n 1)
        [ -n "$l" ] && echo "- $v: $l"
    done
} > "$OUT/summary_all.md"
echo "Table: $OUT/summary_all.md"
cat "$OUT/summary_all.md"
