# Đánh giá 3 khối mở rộng `EXTRA=1` (07/12 và 08/12, server)

Ba khối `ipc_fifo_apb`, `sha256_apb`, `pmu_apb`. Phân tích ở `docs/eva05_eval.md` mục 3.1.

| File | Nội dung | File gốc trên server |
| --- | --- | --- |
| `genus_gls_power_runs.txt` | Tóm tắt các lần chạy trong hàng đợi (07/12 và 08/12): Genus `soc_top` off và on, quét chu kỳ, từng khối riêng, `SHA_ROUND_CYCLES=2` (`rc2`), GLS và power CoreMark, Dhrystone, mã thoát từng job | `queue_logs/KETQUA_ALL.txt` |
| `gls_extra_on_79.txt` | `gls_soc.sh` trên netlist `EXTRA=1`, 79/79 PASS | `syn/out_glsx_on/summary.txt` |
| `gls_extra_on_saif3.txt` | GLS 3 test `ipc_fifo`, `pmu`, `sha256` có ghi SAIF, 3/3 PASS | `syn/out_glsx_on/gls_pwr/summary.txt` |
| `power_extra_on_tests.md` | Power `soc_top` của 3 test trên, theo SAIF | `syn/out_glsx_on/power/summary.md` |
| `block_power_hier.txt` | Dòng của 3 khối trong report power theo hierarchy của 3 test trên (08/12, file tạo 09/12) | `extra_block_power.txt` |

Điều kiện chạy:

- Netlist `~/extra_eval/syn/out_soc_extra_on/soc_top_netlist.v` (Genus 4,8 ns, 1 lõi, `EXTRA=1`), không đưa vào repo. Bản off là `out_soc_extra_off`.
- Hex của GLS build từ `b3f4b25` với `EXTRA=1`.
- `gls_soc.sh` zero delay. `power_soc.sh` dùng Genus, góc slow, xung 10 ns, activity theo SAIF của GLS.
- `block_power_hier.txt` giữ đơn vị gốc: công suất tính bằng W. Cột thứ hai là % số cell trong `soc_top`, không phải % công suất. Các cột theo thứ tự: số cell, % cell, leakage, internal, switching, total, cấp, instance.
- Các lần chạy có hậu tố `_hvt` không hợp lệ (`hvt_cells=0`), không dùng.
- `PWR02` trong `genus_gls_power_runs.txt` không có kết quả (`pwr02_gls` thoát `rc=1`, thiếu `summary.txt`), không dùng.

Nguồn RTL của netlist: netlist `out_soc_extra_on` tổng hợp ngày 07/12 từ nhánh `extra-features`, trước khi merge vào `main`. Đỉnh nhánh này trước khi rebase là `d7044c2` (06/12). `git diff d7044c2 b3f4b25 -- rtl/` chỉ khác comment ở `rtl/bus/soc_top.v` và `rtl/periph/irqc_apb.v`, nên với `EXTRA=1` logic giống nhau. Nhóm không lưu commit chính xác của bản clone trên server, nên kết luận này đúng với giả định server ở `d7044c2`. Commit sớm hơn trên nhánh (ví dụ `f2eca7a`) bật khối bằng cơ chế define khác (`SOC_NO_*`), chưa kiểm. GLS 79/79 với hex `b3f4b25` PASS trên netlist này là bằng chứng gián tiếp. Sau `b3f4b25`, `fbf81ab` chỉ dời khai báo `rnd_q` trong `sha256_apb.v`, không đổi logic.
