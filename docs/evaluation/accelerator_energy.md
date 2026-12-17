# Năng lượng nhân ma trận theo từng chế độ của accelerator (V2-04, V2-19)

Đo năng lượng của một phép nhân ma trận 16 × 16 int8 trên `soc_top` ở mức cổng, riêng cho từng cách làm: phần mềm, accelerator chờ bằng polling, accelerator chờ bằng ngắt và WFI, và chế độ tự cộng dồn mới của V2-04 (`ACC_KEEP`). Kết quả dùng cho V2-04 (công suất của accelerator mới) và V2-19 (polling so với WFI).

## 1. Vì sao phải tách chế độ

`accel_bench` chạy cả 4 cách liền nhau trong một chương trình. Flow PWR-01 (`docs/implementation/power_results.md`) lấy SAIF từ lúc nhả reset tới lúc ghi `tohost`, nên chỉ ra công suất trung bình của cả chương trình, không tách được từng cách.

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

## 4. Kết quả (server, 03/12)

Chạy trên `~/rv32i-push` ở commit `f6e5590`, lõi 3 tầng. Netlist `soc_top` tổng hợp ở 9 ns. GLS zero delay và Genus power ở 10 ns, góc slow (0,9 V, 125 °C), activity từ SAIF. Cả 5 ảnh PASS ở mức cổng. Report ở `appendix/power_accel_v2/`.

| Ảnh | Chu kỳ GLS | Leakage | Internal | Switching | Tổng (mW) | Năng lượng (nJ) |
| --- | --- | --- | --- | --- | --- | --- |
| `accel_mode0_rv32im` (nền) | 7 055 | 0,0198 | 0,3400 | 0,1273 | 0,4872 | 34,4 |
| `accel_mode1_rv32im` (sw) | 42 273 | 0,0199 | 0,3836 | 0,1449 | 0,5485 | 231,9 |
| `accel_mode2_rv32im` (poll) | 28 898 | 0,0199 | 0,3548 | 0,1343 | 0,5090 | 147,1 |
| `accel_mode3_rv32im` (irq) | 31 584 | 0,0198 | 0,3458 | 0,1294 | 0,4950 | 156,3 |
| `accel_mode4_rv32im` (acc) | 14 839 | 0,0194 | 0,3509 | 0,1258 | 0,4961 | 73,6 |

Năng lượng = công suất tổng × chu kỳ × 10 ns. Trừ ảnh nền để ra phần của một phép nhân 16 × 16:

| Cách làm | Chu kỳ | Năng lượng một phép nhân | Công suất trung bình | Năng lượng so với phần mềm |
| --- | --- | --- | --- | --- |
| Phần mềm (MUL) | 35 218 | 197,5 nJ | 0,561 mW | 1 |
| Accelerator, poll | 21 843 | 112,7 nJ | 0,516 mW | ít hơn 1,75 lần |
| Accelerator, irq và WFI | 24 529 | 122,0 nJ | 0,497 mW | ít hơn 1,62 lần |
| **Accelerator, acc (V2-04)** | **7 784** | **39,2 nJ** | **0,504 mW** | **ít hơn 5,0 lần** |

Công suất của riêng 16 PE (cộng các instance `u_accel_u_wrap_u_core_ROW[i].COL[j].u_pe` trong `power_hier.rpt`):

| Ảnh | 16 PE | Cả SoC |
| --- | --- | --- |
| nền, sw | 0,0020 mW | 0,487 và 0,549 mW |
| poll | 0,0056 mW | 0,509 mW |
| irq | 0,0053 mW | 0,495 mW |
| acc | 0,0089 mW | 0,496 mW |

Genus chỉ giữ cấp hierarchy cho 16 PE. Phần APB, buffer A, B, C và FSM của accelerator bị gộp vào cấp `soc_top`, nên không tách riêng được.

## 5. Nhận xét

- **V2-04:** chế độ tự cộng dồn tốn 39,2 nJ cho một phép nhân, ít hơn poll 2,9 lần và ít hơn phần mềm 5,0 lần. Lợi gần như hoàn toàn đến từ thời gian ngắn hơn (7 784 so với 21 843 chu kỳ). Công suất trung bình của SoC gần như không đổi (0,50 đến 0,52 mW).
- **V2-19:** irq với WFI có công suất thấp hơn poll khoảng 4 %, nhưng chạy lâu hơn 12 % vì phải vào và ra ngắt 64 lần. Tổng năng lượng vì vậy cao hơn poll khoảng 8 %. Mỗi lần chờ accelerator chỉ khoảng 22 chu kỳ, quá ngắn để ngủ bằng WFI có lợi.
- Mảng PE dùng dưới 2 % công suất SoC, kể cả ở chế độ acc. PE có clock gating theo `busy` và chỉ chạy khoảng 64 × 22 = 1 408 trên 14 839 chu kỳ của ảnh acc. Phần lớn năng lượng là lõi, SRAM và clock tree, chạy suốt thời gian chờ. Muốn tiết kiệm năng lượng thì phải rút ngắn thời gian, như chế độ acc đã làm.
- Phần mềm có công suất cao nhất (0,561 mW) vì lõi tính liên tục, không có lúc chờ APB.

## 6. Giới hạn

- Số trước layout, góc slow, không có dây thật và clock tree thật. PWR-02 cho thấy sau layout công suất tăng khoảng gấp đôi (`docs/implementation/power_results.md` mục 9), nhưng tỉ lệ giữa các chế độ nên gần như giữ nguyên.
- Netlist ở 9 ns của `main` hiện tại (có CRC32, ngắt GPIO và SPI), khác netlist STA-04 của PWR-01, nên không so trực tiếp với số `accel_bench_rv32im` ở `docs/implementation/power_results.md`.
- Chưa đo với lõi 5 tầng.
