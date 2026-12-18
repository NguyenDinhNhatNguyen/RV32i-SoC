#!/usr/bin/env bash
# WSL/Linux. Usage: bash run.sh /path/to/RV32i-SoC [--uvm]
# Runs on copies only. Neither git index nor checkout is modified.
set -euo pipefail
umask 077
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "${1:-.}" && pwd)
mode=${2:---rtl}
[[ "$mode" == --rtl || "$mode" == --uvm ]] || exit 2
rev=0ccc9bbd50afbf0e9b6fd91c23ce343d05629dcb
out=$(mktemp -d "$PWD/accel_check_XXXXXXXX")
echo "Outputs: $out"
temp=$(mktemp -d)
trap 'rm -rf -- "$temp"' EXIT
mkdir "$temp/base"
cd "$temp/base"
while read -r hash path; do
    mkdir -p "$(dirname "$path")"
    if git -C "$repo" cat-file -e "$rev:$path" 2>/dev/null; then
        git -C "$repo" show "$rev:$path" > "$path"
    else
        cp -- "$repo/$path" "$path"
    fi
done < "$here/inputs.sha256"
sha256sum -c "$here/inputs.sha256" | tee "$out/input_check.log"
cp -r "$temp/base" "$temp/variant"
cd "$temp/variant"
git apply --check "$here/accel_apb_pslverr.patch"
git apply "$here/accel_apb_pslverr.patch"
cp rtl/accel/accel_apb.v "$out/accel_apb.candidate.v"
if [[ "$mode" == --uvm ]]; then
    # Use the unmodified project test and scoreboard. Needs an installed QuestaSim.
    rc=0
    TESTS='accel_random_test accel_corner_test accel_acc_irq_test accel_error_test' bash tb/uvm_accel/run.sh > "$out/questa.log" 2>&1 || rc=$?
    if [[ -d tb/uvm_accel/out ]]; then cp -r tb/uvm_accel/out "$out/questa_details"; fi
    cat "$out/questa.log"
    [[ $rc == 0 ]] || exit "$rc"
    for test in accel_random_test accel_corner_test accel_acc_irq_test accel_error_test; do
        grep -Eq "^PASS +$test$" "$out/questa.log"
        log="$out/questa_details/$test.log"
        grep -Eq 'UVM_ERROR +: +0([[:space:]]|$)' "$log"
        grep -Eq 'UVM_FATAL +: +0([[:space:]]|$)' "$log"
        grep -Fq '[SB]' "$log"
        if grep -Eq 'Assertion error|\*\* (Error|Fatal):' "$log"; then exit 1; fi
    done
    echo 'UVM suite PASS, see logs in output directory'
    exit
fi
V=$(command -v verilator || command -v verilator-cli) || { echo 'Need Verilator 5 with --timing.'; exit 2; }
"$V" --version | tee "$out/verilator.log"
cd "$temp"
cp "$here"/tb_accel_*.sv .
rtl=(variant/rtl/accel/{accelerator_top,accel_wrapper,pe}.v)
"$V" --lint-only --top-module accel_apb "${rtl[@]}" variant/rtl/accel/accel_apb.v > "$out/rtl_lint.log" 2>&1 || { cat "$out/rtl_lint.log"; exit 1; }
echo "PASS: default RTL lint" >> "$out/rtl_lint.log"
build() {
    local ver="$1" top="$2" file="$3"
    local dir="obj_${ver}_$top"
    local opts=()
    if [[ "$file" == variant/tb/unit/* ]]; then opts=(-Wno-fatal); fi
    "$V" --binary --timing -j 2 "${opts[@]}" --top-module "$top" --Mdir "$dir" "${rtl[@]}" "$ver/rtl/accel/accel_apb.v" "$file" > "$dir.log" 2>&1 || { tail -40 "$dir.log"; exit 1; }
    grep '^%Warning' "$dir.log" >> "$out/build_notes.log" || true
}
build base tb_accel_decode tb_accel_decode.sv
./obj_base_tb_accel_decode/Vtb_accel_decode > "$out/baseline.log"
grep -x 'RESULT transfers=2048 read_mismatch=168 write_mismatch=120 wrapper_valid_mismatch=288' "$out/baseline.log"
grep -qx 'FAIL: APB decode' "$out/baseline.log"
build variant tb_accel_decode tb_accel_decode.sv
./obj_variant_tb_accel_decode/Vtb_accel_decode > "$out/variant.log"
grep -x 'RESULT transfers=2048 read_mismatch=0 write_mismatch=0 wrapper_valid_mismatch=0' "$out/variant.log"
grep -x 'PASS: APB decode' "$out/variant.log"
for top in tb_accel_apb tb_accel_wrapper; do
    build variant "$top" "variant/tb/unit/$top.v"
    "./obj_variant_$top/V$top" > "$out/$top.log"
    grep '^PASS:' "$out/$top.log"
done
build variant tb_accel_stress tb_accel_stress.sv
for seed in 36 434 20261218; do
    ./obj_variant_tb_accel_stress/Vtb_accel_stress "+SEED=$seed" > "$out/stress_$seed.log"
    grep "^PASS: stress seed=$seed starts=2834 result_words=45344 " "$out/stress_$seed.log"
done
echo 'CANDIDATE BLOCK RTL PASS. Baseline errors reproduced. No UVM or physical sign-off in --rtl mode.'
