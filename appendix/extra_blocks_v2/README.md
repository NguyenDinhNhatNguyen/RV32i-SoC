# Đánh giá 3 khối mở rộng `EXTRA=1` (07/12 đến 10/12, server)

Ba khối `ipc_fifo_apb`, `sha256_apb`, `pmu_apb`. Phân tích ở `docs/evaluation/evaluation.md` mục 3.1.

| File | Nội dung | File gốc trên server |
| --- | --- | --- |
| `genus_gls_power_runs.txt` | Tóm tắt các lần chạy trong hàng đợi (07/12 và 08/12): Genus `soc_top` off và on, quét chu kỳ, từng khối riêng, `SHA_ROUND_CYCLES=2` (`rc2`), GLS và power CoreMark, Dhrystone, mã thoát từng job | `queue_logs/KETQUA_ALL.txt` |
| `gls_extra_on_79.txt` | `gls_soc.sh` trên netlist `EXTRA=1`, 79/79 PASS | `syn/out_glsx_on/summary.txt` |
| `gls_extra_on_saif3.txt` | GLS 3 test `ipc_fifo`, `pmu`, `sha256` có ghi SAIF, 3/3 PASS | `syn/out_glsx_on/gls_pwr/summary.txt` |
| `power_extra_on_tests.md` | Power `soc_top` của 3 test trên, theo SAIF | `syn/out_glsx_on/power/summary.md` |
| `block_power_hier.txt` | Dòng của 3 khối trong report power theo hierarchy của 3 test trên (08/12, file tạo 09/12) | `extra_block_power.txt` |
| `genus_area_runs.txt` | `git reflog` của `~/extra_eval`, rồi dòng `soc_top` và dòng 3 khối (nếu có) trong `area.rpt` của từng `syn/out_*`. Diện tích tính bằng µm², gồm macro. Các cột: instance, module, số cell, cell area, net area, total area | `extra_area.txt` trong gói `nhan_1112.tgz` (11/12), đã bỏ phần PWR-02 `_ctrl` không thuộc đánh giá này |
| `lec_extra_on/` | Conformal LEC RTL `main` với `EXTRA=1` so với netlist `out_soc_extra_on` (Phúc chạy, file ghi ngày 10/12): `lec_verification.rpt` (bảng điểm so sánh), `lec_noneq.rpt`, `lec_abort.rpt`, `lec_unmapped.rpt` | `lec_extra/` trong gói `nhan_1112.tgz` |

Điều kiện chạy:

- Netlist `~/extra_eval/syn/out_soc_extra_on/soc_top_netlist.v` (Genus 4,8 ns, 1 lõi, `EXTRA=1`), không đưa vào repo. Bản off là `out_soc_extra_off`.
- Hex của GLS build từ `b3f4b25` với `EXTRA=1`.
- `gls_soc.sh` zero delay. `power_soc.sh` dùng Genus, góc slow, xung 10 ns, activity theo SAIF của GLS.
- `block_power_hier.txt` giữ đơn vị gốc: công suất tính bằng W. Cột thứ hai là % số cell trong `soc_top`, không phải % công suất. Các cột theo thứ tự: số cell, % cell, leakage, internal, switching, total, cấp, instance.
- Các lần chạy có hậu tố `_hvt` không hợp lệ (`hvt_cells=0`), không dùng.
- `PWR02` trong `genus_gls_power_runs.txt` không có kết quả (`pwr02_gls` thoát `rc=1`, thiếu `summary.txt`), không dùng.

Nguồn RTL của netlist:

- Commit lúc tổng hợp. Theo reflog (đầu `genus_area_runs.txt`), `~/extra_eval` được clone lúc 07/12 12:56:45 (+0700) ở `4a28461`. Một giây sau chuyển sang nhánh `extra-features` ở `d7044c2`. Đến 08/12 14:59:05 mới chuyển sang `b3f4b25`. Các lần Genus trong hàng đợi kết thúc từ 07/12 13:12:41 (`genus_extra_on`) đến 08/12 00:01:15 (`g_repeat_on`) (`genus_gls_power_runs.txt`). Log hàng đợi không ghi múi giờ, nhưng đọc theo +0700 hay UTC thì các mốc này đều nằm giữa hai lần checkout. Vậy các netlist này, gồm `out_soc_extra_on` và `out_soc_extra_off`, tổng hợp từ `d7044c2`. Reflog không cho biết có sửa file chưa commit hay không.
- Ngoại lệ: `out_c1_ipcpmu_6667` (2 lõi, chỉ IPC và PMU) không có trong log hàng đợi, nên không biết thời điểm và commit.
- LEC (`lec_extra_on/`). Phúc chạy Conformal so RTL `main` (đã có `fbf81ab`) với `EXTRA=1` và netlist `out_soc_extra_on`. Commit và đường dẫn netlist do người chạy ghi lại, trong report không có. Kết quả: 5 193 Equivalent (71 PO, 5 114 DFF, 8 BBOX), 0 Non-equivalent, 119 Abort, đều là DFF. Trong đó 69 Abort ở `u_core/g_md.u_muldiv` và 50 ở `u_apb` (đếm trong `lec_abort.rpt`). `sha256_apb`, `ipc_fifo_apb`, `pmu_apb` không có điểm nào trong `lec_noneq.rpt` và `lec_abort.rpt`. Abort ở bộ nhân chia và `u_apb` cũng có ở LEC V2-12 một lõi (`appendix/lec_soc/v2_12/`, 69 và 46).
- Kết luận: netlist `out_soc_extra_on` tương đương RTL đã freeze khi `EXTRA=1`, trừ 119 điểm Abort chưa chứng minh được. Vì vậy GLS 79/79, 3 test SAIF và các số power trên netlist này áp dụng cho RTL đã freeze. Bản tắt `out_soc_extra_off` chưa chạy LEC. `git diff d7044c2 fbf81ab -- rtl/` chỉ khác comment ở `rtl/bus/soc_top.v`, `rtl/periph/irqc_apb.v` và chỗ khai báo `rnd_q` trong `sha256_apb.v` (khối này không có khi `EXTRA=0`).
