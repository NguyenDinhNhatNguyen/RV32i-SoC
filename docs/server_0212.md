# Bộ lệnh server ngày 02/12 (V2-14, V2-08, V2-09)

Chạy trong MobaXterm, đã source môi trường Cadence như các Lab. Mở `bash` trước khi dán lệnh.
Không `checkout`, `reset` hay `pull` trong `~/RV32i-SoC`.

## 0. Chuẩn bị

```bash
cd ~/rv32i-push && git status --short | head && git pull --rebase && git log --oneline -1
cd ~ && [ -d rv32i-v1 ] || git clone -b v1-signoff https://github.com/NguyenDinhNhatNguyen/RV32i-SoC.git rv32i-v1
cd ~/rv32i-v1 && git log --oneline -1
git checkout origin/main -- pnr/scripts/run_all.tcl && git status --short
df -h ~
```

Đúng khi: commit của `rv32i-v1` là `0f98e28`, và `git status` chỉ có `M  pnr/scripts/run_all.tcl`.
Dùng `origin/main`, không dùng `main`: clone từ tag không có nhánh `main` cục bộ.

## 1. V2-14: 8 report checklist (chỉ đọc database)

```bash
cd ~/rv32i-push && bash pnr/run_signoff_reports.sh
```

Đúng khi: 8 dòng `PASS`. Có dòng `FAIL` thì gửi `pnr/run_signoff/signoff.log`.

```bash
bash scripts/save_reports.sh pnr/out_signoff/reports/pnr appendix/signoff_v1
```

## 2. Kiểm thư viện và Pegasus (đưa kết quả cho Phát)

```bash
which pegasus
find /home/eda/library/cadence \( -iname '*lvt*' -o -iname '*hvt*' \) 2>/dev/null | head -30
find /home/eda/library/cadence/gpdk045_v_6_0 -iname '*pegasus*' 2>/dev/null | head -30
```

Chỉ tìm file. Chưa chạy DRC Pegasus vì chưa biết rule deck.

## 3. V2-08: trần tần số lõi cũ (Phát, hoặc chạy hộ)

```bash
cd ~/rv32i-v1 && PERIODS="6.667 5.5 5" make synth-soc-sweep
cat syn/out_soc_sweep/summary.md
```

Đúng khi: 3 hàng có số, `Macro` = 8, `Scan flop` = 0.

## 4. V2-09: PnR ở 150 MHz, skew 50 ps

```bash
cd ~/rv32i-v1 && mkdir -p syn/out_soc
cp syn/out_soc_sweep/p6.667/soc_top_netlist.v syn/out_soc_sweep/p6.667/soc_top_synth.sdc syn/out_soc/
grep create_clock syn/out_soc/soc_top_synth.sdc
make pnr-soc TAG=_v2_p6p667 CORE_W=420.0 CORE_H=420.7 SKEW=0.050
```

Đúng khi: `create_clock` có chu kỳ 6.667 trước khi chạy PnR.

```bash
R=pnr/out_soc_v2_p6p667/reports
cat $R/slack_summary.txt
zcat $R/postroute_setup/*.summary.gz | grep -E 'WNS|max_fanout'
grep -A6 'Skew Group Summary' $R/cts_skew_groups.rpt
grep -i violations $R/drc.rpt $R/drc_after_eco.rpt
```

So với V1 ở 100 MHz: `max_fanout` 134, skew 131 ps.

Nếu 150 MHz sạch thì chạy tiếp 5,5 ns: chép netlist `p5.5` rồi đổi `TAG=_v2_p5p5`. Chạy lần lượt,
vì mọi lần PnR đọc chung `syn/out_soc/`.

## 5. Cất report

```bash
cd ~/rv32i-push
bash scripts/save_reports.sh ~/rv32i-v1/syn/out_soc_sweep appendix/synth_soc_v2_sweep
cp ~/rv32i-v1/syn/out_soc_sweep/summary.md appendix/synth_soc_v2_sweep/
bash scripts/save_reports.sh ~/rv32i-v1/pnr/out_soc_v2_p6p667/reports appendix/pnr_soc_v2_p6p667
git status --short | head -40
```

Xem `git status` trước khi commit: không có netlist, SDC, SPEF, SDF, GDS hay `.lib`.
