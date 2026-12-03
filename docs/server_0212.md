# Bộ lệnh server ngày 02/12 (V2-14, V2-08, V2-09)

Chạy trong MobaXterm, đã source môi trường Cadence như các Lab. Mở `bash` trước khi dán lệnh.
Không `checkout`, `reset` hay `pull` trong `~/RV32i-SoC`.
Thứ tự: ngày 02/12 chạy mục 0, 6, 1 đến 5. Ngày 03/12 chạy mục 7, 8 và 9.
Mục 8 và 9 phải cùng một commit: ghi `git log --oneline -1` trước mục 8, không `pull` giữa hai mục.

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

## 6. Backup database V1 (làm ngay sau mục 0)

V1 là đường lui, database và GDS chỉ nằm trên server. Chép sang thư mục riêng, chỉ đọc bản gốc.

```bash
cd ~/RV32i-SoC && du -sh pnr/run_soc_p9/DBS pnr/out_soc_p9 && df -h ~
mkdir -p ~/backup_v1
tar czf ~/backup_v1/v1_layout.tar.gz pnr/run_soc_p9/DBS pnr/out_soc_p9
tar tzf ~/backup_v1/v1_layout.tar.gz | grep -E 'route_trim.enc$|soc_top_final.gds$'
sha256sum ~/backup_v1/v1_layout.tar.gz | tee ~/backup_v1/v1_layout.sha256
```

Đúng khi: lệnh `grep` ra cả `route_trim.enc` và `soc_top_final.gds`. File này chứa dữ liệu dựng từ
PDK, không đưa vào git hay Drive công khai. Nếu `~/backup_v1/v1_layout.tar.gz` đã có thì không chạy
lại lệnh `tar`.

## 7. V2-04: accelerator mới (tổng hợp, LEC, GLS)

```bash
cd ~/rv32i-push && git log --oneline -1
make synth-accel && make lec-accel && make gls-accel
grep -E '^ *accel_wrapper' syn/out_accel/reports/synthesis/area.rpt
grep -i slack syn/out_accel/reports/synthesis/timing.rpt | head -3
```

Đúng khi: LEC không có điểm non-equivalent và GLS ra dòng `PASS`. LEC lần trước mất khoảng 9 phút.
So với V1 (`appendix/synth_accel/cg1`): 4720 cell, 14665,370 µm². SDC của accelerator đứng riêng là
20 ns, nên timing ở 150 MHz xem ở mục 8.

```bash
bash scripts/save_reports.sh syn/out_accel/reports appendix/synth_accel_v2
cp syn/out_accel/lec.txt syn/out_accel/gls/xrun.log appendix/synth_accel_v2/
```

### 7b. Chạy lại sau khi tắt gộp flop (03/12)

Lần chạy 02/12 (9f49d87) LEC FAIL 63 Non-eq. Nguyên nhân đã xác nhận trên log và netlist cũ (03/12):

- Cả 4 hàng của mảng có `valid_in = busy`, nên 4 flop `valid_out` cùng một cột tương đương nhau.
- Log Genus có 3 lần `GLO-42` (Equivalent sequential instances have been merged). Netlist thiếu 3 flop
  `ROW[1..3].COL[0].u_pe_valid_out_reg`, gộp vào `ROW[0].COL[0]`. Đây đúng là 3 flop LEC không ghép được.
- Flop `valid_out` của `COL[3]` không nối đi đâu nên bị xoá như V1 (`GLO-34`, 68 flop gồm cả `a_out`
  ở cột cuối và `b_out` ở hàng cuối). Phần này không ảnh hưởng LEC.
- Các dòng `Merged ... CDN_DP_region` (`RTLOPT-30`) là chia sẻ bộ cộng, không liên quan.

`synth_accel.tcl` giờ tắt `optimize_merge_flops` giống `synth_soc.tcl` (commit `ae0c3eb`). `git pull`, kiểm
`git log --oneline -1` có commit này, rồi chạy lại các lệnh của mục 7 (cả bước cất report). Sau đó kiểm:

```bash
grep -c "GLO-42" syn/run_accel/genus.log
grep -B2 -A8 "Mapped points" syn/out_accel/lec.txt | head -12
```

Đúng khi: LEC 0 Non-eq, GLS `PASS`, lệnh đầu ra 0, số DFF được ghép của Golden và Revised bằng nhau.
Không đếm flop theo tên trong netlist, vì Genus đổi tên một số flop `valid_out` nên `grep` theo tên thiếu.

Kết quả chạy lại 03/12 (`ae0c3eb`, report ở `appendix/synth_accel_v2/`):

| Kiểm | 02/12 | 03/12 |
| --- | --- | --- |
| LEC | FAIL, 63 Non-eq | PASS, 830 điểm Equivalent, 0 Abort |
| Ghép DFF (Golden / Revised) | thiếu 3 | 796 / 796 |
| `GLO-42` | 3 | 0 |
| GLS | PASS 40/40 | PASS 40/40 |
| Diện tích | 4 931 cell, 15 373,6 µm² | 4 935 cell, 15 393,8 µm² |
| Slack ở 20 ns | +9 291 ps | +9 291 ps |

- 69 flop Golden không ghép là loại Unreachable: 68 flop không nối ra đâu bị Genus xoá (`GLO-34`), giống V1.
- 17 DLAT Revised không ghép là latch của cell clock gating, dofile đã mô hình hoá thành enable.
- So với V1 (`appendix/synth_accel/cg1`, 14 665,4 µm²), diện tích tăng 5,0 %.

## 8. Timing RTL trên `main`, lõi 3 tầng (CRC32 và accelerator mới)

Lõi 3 tầng, RTL của `main`. Đây là lần đo đầu tiên cho CRC32 của V2-22.

```bash
cd ~/rv32i-push && PERIODS="6.667 5.5" make synth-soc-sweep
cat syn/out_soc_sweep/summary.md
grep -nE 'u_crc|u_accel' syn/out_soc_sweep/p6.667/reports/synthesis/timing_paths.rpt | head
```

Đúng khi: WNS không âm. Nếu WNS âm và đường găng đi qua `u_crc` thì ghi lại, gửi Nguyên sửa.

```bash
bash scripts/save_reports.sh syn/out_soc_sweep appendix/synth_soc_v2_main
cp syn/out_soc_sweep/summary.md appendix/synth_soc_v2_main/
git status --short | head -40
```

## 9. Lõi 5 tầng cùng chu kỳ (chạy sau mục 8)

Mục này ghi đè `syn/out_soc_sweep/`, nên chỉ chạy khi mục 8 đã chép report xong. Cờ `-define` trong
`synth_soc.tcl` chưa chạy thử trên Genus: có lỗi ở `read_hdl` thì gửi Nguyên log.

```bash
cd ~/rv32i-push && CORE5=1 PERIODS="6.667 5.5" make synth-soc-sweep
cat syn/out_soc_sweep/summary.md
grep -c rv32_core5 syn/out_soc_sweep/p6.667/soc_top_netlist.v
```

Đúng khi: lệnh `grep -c` ra số lớn hơn 0 (netlist dùng lõi mới). So F_max hai bảng của mục 8 và 9.
Theo mô phỏng trên bản 15d538c, lõi mới cần F_max cao hơn lõi cũ từ 1,18 lần (CoreMark, 2,725
so với 3,210) đến 1,24 lần (Dhrystone rv32i, 0,711 so với 0,881). Dùng 1,24 làm ngưỡng bảo thủ.

```bash
bash scripts/save_reports.sh syn/out_soc_sweep appendix/synth_soc_v2_core5
cp syn/out_soc_sweep/summary.md appendix/synth_soc_v2_core5/
git status --short | head -40
```

## 9b. Lõi 5 tầng với MEM_OVERLAP=1 (chạy sau mục 9, sau khi chép report của mục 9)

`CORE5_OVERLAP=1` đặt `RV5_MEM_OVERLAP_DEFAULT=1` cho `rv32_core5`. Theo `docs/spec/core5.md` và tin của
Nhân, bản này đổi hợp đồng timing, nên cần slack thật để quyết định bật. Cùng commit với mục 8 và 9.

```bash
cd ~/rv32i-push && CORE5=1 CORE5_OVERLAP=1 PERIODS="6.667 5.5" make synth-soc-sweep
cat syn/out_soc_sweep/summary.md
grep -c rv32_core5 syn/out_soc_sweep/p6.667/soc_top_netlist.v
bash scripts/save_reports.sh syn/out_soc_sweep appendix/synth_soc_v2_core5_overlap
cp syn/out_soc_sweep/summary.md appendix/synth_soc_v2_core5_overlap/
```

Báo Nhân hai slack: đường `LOAD_FWD` (từ `Q` của macro DMEM tới toán hạng EX) và đường PC kế tiếp tới
IMEM. Tìm trong `timing_paths.rpt` (40 đường) theo `d_rsp_rdata` và `if_pc_q`.

## 10. Chạy gom mục 8 và 9 bằng một script

`scripts/server_v2_batch.sh` chạy bốn biến thể (`core3`, `core5`, `core5_lfwd0`, `core5_ovl1`) ở 6,667 và
5,5 ns trên **một commit** (mặc định là `main` trên GitHub lúc bấm chạy). Mỗi biến thể có clone riêng trong
`~/v2_batch/<commit>/<tên>`, nên không ghi đè nhau và không đụng `rv32i-push`. Script phải có trong
repo trước (`git pull`), nếu không `bash` báo không thấy file.

```bash
cd ~/rv32i-push && git pull --rebase
setsid nohup bash scripts/server_v2_batch.sh > ~/v2_batch.log 2>&1 < /dev/null &
tail -n 5 ~/v2_batch.log
cat ~/v2_batch/*/summary_all.md
```

`JOBS=2` (hoặc 1) nếu thiếu license Genus. `VARIANTS="core3 core5"` để chạy bớt. Bảng cuối có cả dòng
`SYN: rv32_core5 defines` của log Genus để kiểm từng biến thể chạy đúng núm.

