# Năng lượng nhân ma trận theo từng chế độ của accelerator (V2-04, V2-19)

Đo năng lượng của một phép nhân ma trận 16 × 16 int8 trên `soc_top` ở mức cổng, riêng cho từng cách làm: phần mềm, accelerator chờ bằng polling, accelerator chờ bằng ngắt và WFI, và chế độ tự cộng dồn mới của V2-04 (`ACC_KEEP`). Kết quả dùng cho V2-04 (công suất của accelerator mới) và V2-19 (polling so với WFI).

## 1. Vì sao phải tách chế độ

`accel_bench` chạy cả 4 cách liền nhau trong một chương trình. Flow PWR-01 (`docs/power_soc.md`) lấy SAIF từ lúc nhả reset tới lúc ghi `tohost`, nên chỉ ra công suất trung bình của cả chương trình, không tách được từng cách.

Vì vậy `accel_bench.c` có thêm tuỳ chọn `-DACCEL_MODE=<k>`. Mỗi ảnh chỉ chạy một cách:

| Ảnh | `ACCEL_MODE` | Nội dung |
| --- | --- | --- |
| `accel_mode0_rv32im` | 0 | Chỉ sinh ma trận và tính checksum (bản nền) |
| `accel_mode1_rv32im` | 1 | Phần mềm, lệnh MUL |
| `accel_mode2_rv32im` | 2 | Accelerator, polling `STATUS.DONE` |
| `accel_mode3_rv32im` | 3 | Accelerator, ngắt qua IRQC, lõi ngủ bằng WFI |
| `accel_mode4_rv32im` | 4 | Accelerator tự cộng dồn (`ACC_KEEP`), đọc C một lần mỗi khối |

- Các ảnh không in gì ra UART. UART tốn khoảng 250 chu kỳ mỗi byte và sẽ lấn át phần cần đo.
- Ảnh nào cũng sinh ma trận và tính checksum giống nhau. Kết quả so với checksum của bản đầy đủ (`52119321`), sai thì `tohost` khác 1.
- **Năng lượng của một cách = năng lượng cả ảnh đó − năng lượng ảnh `accel_mode0`.**
- Bản `accel_bench` đầy đủ không đổi (186 673 chu kỳ, speedup acc 4,527 như trước).

## 2. Mô phỏng RTL (ở nhà, 03/12)

```sh
make bench-soc-accel-modes
```

Cả 5 ảnh PASS trên `tb_soc` (lõi 3 tầng, M1W1).

| Ảnh | Chu kỳ cả ảnh | Trừ bản nền | Chu kỳ vùng đo (monitor) |
| --- | --- | --- | --- |
| `accel_mode0_rv32im` | 7 056 | | |
| `accel_mode1_rv32im` (sw) | 42 274 | 35 218 | 35 219 |
| `accel_mode2_rv32im` (poll) | 28 899 | 21 843 | 21 826 |
| `accel_mode3_rv32im` (irq) | 31 585 | 24 529 | 24 485 |
| `accel_mode4_rv32im` (acc) | 14 840 | 7 784 | 7 782 |

GLS ở nhà (`make gls-soc-home T='accel_mode0_rv32im accel_mode4_rv32im'`, netlist Yosys, iverilog) cũng PASS: 7 055 và 14 839 chu kỳ, ít hơn RTL 1 chu kỳ như ở PWR-01.

Phần trừ bản nền khớp số chu kỳ vùng đo, lệch tối đa 44 chu kỳ (bản irq có thêm phần cài ngắt). Vậy phép trừ năng lượng ở mục 4 chỉ còn lại đúng phần nhân ma trận.

## 3. Chạy trên server

Ở nhà, trong container, đóng gói 15 file hex và `tohost` của 5 ảnh rồi chép lên server:

```sh
make bench-soc-accel-modes
tar czf tb/soc/out/accel_modes.tgz tb/core/out/bench_soc/accel_mode{0,1,2,3,4}_rv32im.{imem.hex,dmem.hex,tohost}
scp tb/soc/out/accel_modes.tgz s23521043@192.168.26.26:rv32i-push/
```

Trên server, trong `~/rv32i-push` (sau `git pull`). Netlist tổng hợp ở 9 ns giống netlist STA-04 mà PWR-01 dùng, GLS và Genus power ở 10 ns:

```bash
tar xzf accel_modes.tgz
M="accel_mode0_rv32im accel_mode1_rv32im accel_mode2_rv32im accel_mode3_rv32im accel_mode4_rv32im"
nohup bash -c "PERIOD=9 make synth-soc && \
  NETLIST=syn/out_soc/soc_top_netlist.v make gls-soc-saif PWR_TESTS='$M' && \
  NETLIST=syn/out_soc/soc_top_netlist.v T='$M' make power-soc" > ~/v2_accel_power.log 2>&1 &
```

Kết quả ở `syn/out_soc/power/summary.md`, công suất theo khối ở `syn/out_soc/power/<ảnh>/power_hier.rpt`.

## 4. Kết quả

Chưa chạy trên server.
