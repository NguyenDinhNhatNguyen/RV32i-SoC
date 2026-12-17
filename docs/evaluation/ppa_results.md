# Bảng PPA của SoC (EVA-03)

Chủ: Nhân. Gom số power, performance, area chính thức của `soc_top` và `rv32_core` vào một chỗ, quy diện tích về GE và kiểm lại EPI. Số lấy từ report đã chép về `appendix/` và từ các tài liệu kết quả, không chạy lại tool. Ngày 26/11.

Số nào đổi khi có layout cuối (PD-08) và công suất sau layout (PWR-02) thì ghi ở mục 7. EVA-04 đã cập nhật các số đó ngày 26/11.

## 1. Bảng PPA chính

Chu kỳ chốt 10 ns (100 MHz). Tổng hợp và PnR ở 9 ns để layout còn biên (`docs/implementation/timing_results.md` mục 5).

| Nhóm | Chỉ số | Giá trị | Điều kiện đo | Nguồn |
| --- | --- | --- | --- | --- |
| Timing | Tần số signoff | **100 MHz** | Tempus trên layout cuối `route_trim` (STA-06), 4 view, setup +0,977 ns, hold +0,020 ns, recovery +7,434 ns, removal +0,023 ns | `docs/implementation/timing_results.md` mục 6 |
| Timing | F_max sau tổng hợp | **khoảng 200 MHz** | Genus quét chu kỳ, 5 ns đạt, 4,5 ns thiếu 0,208 ns | `docs/implementation/timing_results.md` mục 4 |
| Timing | F_max sau layout | **khoảng 110,8 MHz** | Tempus trên SPEF sau route, chu kỳ nhỏ nhất 9,023 ns, corner slow, RC typical | `docs/implementation/timing_results.md` mục 6 |
| Area | Cell chuẩn sau tổng hợp | 60 188 µm² = **58,66 kGE** | Genus 9 ns, netlist `e60437a`, 4068 flop, 136 ICG | `appendix/synth_soc_e60437a/` |
| Area | Cell chuẩn sau layout | 71 800 µm² = **69,98 kGE** | Innovus `_p9`, không tính filler. Layout cuối `route_trim` không đổi (mục 2) | `appendix/pnr_soc_p9/summary/` |
| Area | Macro SRAM | 64 000 µm² | 8 macro `sram_2k_macro` (IMEM 16 KB, DMEM 16 KB) | `gates.rpt`, summary Innovus |
| Area | Lõi chip, mật độ | 420 × 420,7 µm, **63,7%** ngoài macro | Innovus `_p9`, macro chiếm 36,2% lõi | `docs/implementation/place_and_route.md` mục 6 |
| Area | Riêng `rv32_core` | 30 226 µm² = **29,46 kGE** | Genus 20 ns, 28/10, IM, BTB 8 entry | `appendix/core_signoff/synthesis/` |
| Power | Công suất theo testcase, trước layout | 0,306 đến 0,478 mW | Genus, SAIF từ GLS, slow, 10 ns (PWR-01) | `docs/implementation/power_results.md` mục 5 |
| Power | Công suất theo testcase, sau layout | **0,580 đến 0,965 mW** | Innovus, SAIF của PWR-01, SPEF `route_eco`, slow, SAIF 10 ns, SDC 9 ns của PnR (PWR-02) | `docs/implementation/power_results.md` mục 9 |
| Power | Công suất theo testcase, sau layout, góc fast | 0,879 đến 1,452 mW, CoreMark 1,365 mW (EPI khoảng 14,93 pJ/lệnh) | Innovus, `fast_vdd1v0`, rail 1,1 V, SAIF của PWR-01, `route_eco`, cùng điều kiện PWR-02 trừ góc. EPI = P × 1,094 / 100 MHz (tính) | `appendix/power_soc_post_fast/summary.md` |
| Power | Công suất CoreMark | 0,456 mW trước layout, **0,907 mW** sau layout | Như trên, `coremark_rv32im` | `docs/implementation/power_results.md` mục 5 và 9 |
| Power | Static power (leakage) sau layout | **0,0179 đến 0,0211 mW** | Như PWR-02, chiếm khoảng 2 đến 3% tổng. Khoảng 91% là leakage của macro SRAM | `appendix/power_soc_post/summary.md`, `docs/implementation/power_results.md` mục 9.1 |
| Power | Công suất cây clock sau layout | **khoảng 0,17 mW**, 18 đến 28% tổng | Như PWR-02, nhóm `Clock` trong report Innovus | `docs/implementation/power_results.md` mục 9.1 |
| Power | EPI | 4,53 đến 5,86 pJ/lệnh trước layout, **8,69 đến 11,59 pJ/lệnh** sau layout, CoreMark 5,14 và 10,23 | EPI = P × CPI / f | Mục 4 |
| Perf | CPI (vùng đo), IPC = 1/CPI | CPI 1,094 (CoreMark), 1,206 (Dhrystone). IPC 0,914 và 0,829 | RTL `soc_top`, rv32im, M1W1 | `docs/evaluation/benchmarks.md` |
| Perf | DMIPS/MHz | **0,882** | Như trên | `docs/evaluation/benchmarks.md` |
| Perf | CoreMark/MHz | **3,210** | Như trên, 3 vòng | `docs/evaluation/benchmarks.md` |
| Perf | Ở 100 MHz | 88,2 DMIPS, 321 CoreMark | Nhân hai số trên với 100 | Tính |
| Clock gating | So với CG=0 | Cell chuẩn **−9,3%**, công suất **−60,4%** | Genus 9 ns, activity mặc định | `docs/implementation/timing_results.md` mục 5 |

## 2. Diện tích và GE

GE = diện tích cell chuẩn / diện tích NAND2X1. Trong `slow_vdd1v0`, NAND2X1 = **1,026 µm²**. Số này đọc được từ hai `gates.rpt`: `core_signoff` (400 cell, 410,400 µm²) và `synth_soc_e60437a` (1326 cell, 1 360,476 µm²). Innovus `area.rpt` cũng ghi `Gate area 1.0260 um^2`.

GE chỉ tính cell chuẩn. Macro SRAM không làm từ cổng logic nên không quy về GE, ghi riêng µm².

| Dòng | Cell chuẩn (µm²) | GE | kGE | Flop | ICG | Report |
| --- | ---: | ---: | ---: | ---: | ---: | --- |
| `rv32_core`, Genus 20 ns | 30 226,4 | 29 460 | 29,46 | 2163 | 58 | `appendix/core_signoff/synthesis/` |
| `soc_top`, Genus 9 ns, CG=1 (chính thức) | 60 187,5 | 58 662 | 58,66 | 4068 | 136 | `appendix/synth_soc_e60437a/` |
| `soc_top`, Genus 9 ns, CG=0 (đối chiếu) | 66 336,9 | 64 656 | 64,66 | 4068 | 0 | `appendix/synth_soc_cg0_p9/` |
| `soc_top`, sau layout `_p9` | 71 800,2 | 69 981 | 69,98 | - | - | `appendix/pnr_soc_p9/` |

Ghi chú:
- Diện tích tổng của Genus (124 187,5 µm²) và Innovus `area.rpt` (135 800,2 µm²) đều gồm 64 000 µm² macro. Bảng trên đã trừ macro.
- Số sau layout lấy dòng `Total area of Standard cells(Subtracting Physical Cells)` trong summary Innovus, tức là không tính filler. Mật độ 63,7% là dòng `Pure Gate Density #4` (trừ macro và filler). Cùng số với 71 800 / (176 677 − 64 000).
- Layout cuối `route_trim` (PD-08) chỉ sửa lưới `VSS`, netlist không đổi (`docs/implementation/place_and_route.md` mục 8). Vì vậy diện tích cell, GE, mật độ và F_max sau layout giữ như `_p9`. Signoff 100 MHz đo lại trên layout cuối vẫn +0,977 ns (STA-06, `appendix/sta_soc_p9_trim/`).
- Sau layout cell chuẩn tăng 19,3% so với sau tổng hợp. Phần tăng là cây clock của CTS, buffer sửa hold và buffer của tối ưu sau route.
- Lõi `rv32_core` chiếm khoảng 50% cell chuẩn của SoC sau tổng hợp. Phần còn lại là accelerator, DMA, ngoại vi, bus.
- Số `rv32_core` khớp `docs/evaluation/core_comparison.md` (29,46 kGE). Hiệu năng trên diện tích của lõi: 3,210 / 29,46 = 0,109 CoreMark/MHz/kGE.
- Số `rv32_core` là lần tổng hợp riêng ở 20 ns ngày 28/10. Trong SoC, lõi được tổng hợp cùng netlist 9 ns nên có thể lớn hơn một chút. Repo không có report diện tích riêng của lõi trong netlist 9 ns.

## 3. Timing

| Bước | Chu kỳ | Setup | Hold | Report |
| --- | --- | --- | --- | --- |
| Genus, netlist chính thức | 9 ns | +0,7 ps | Chưa kiểm (clock lý tưởng) | `appendix/synth_soc_e60437a/qor.rpt` |
| Tempus trước layout | 10 ns | +0,978 ns | −0,141 ns (trước CTS, Innovus sửa sau) | `appendix/sta_soc_p9/` |
| Innovus sau ECO | 9 ns | −0,047 ns | +0,020 ns | `appendix/pnr_soc_p9/eco/` |
| Tempus sau route, 4 view | 10 ns | +0,977 ns | +0,020 ns | `appendix/sta_soc_p9_sta05/route_10_cross/` |
| **Tempus layout cuối `route_trim`, 4 view (signoff, STA-06)** | **10 ns** | **+0,977 ns** | **+0,020 ns** | `appendix/sta_soc_p9_trim/` |

- F_max sau tổng hợp khoảng 200 MHz lấy từ lần quét chu kỳ, không lấy từ slack ở 9 ns. Genus chỉ tối ưu tới khi vừa đạt, nên 1 / (9 − 0,0007) ≈ 111 MHz không phải F_max.
- Không lấy hai số 200 MHz và 110,8 MHz để tính mức suy giảm do layout. Hai số đo trên hai netlist khác nhau. Số 200 MHz là netlist tổng hợp riêng ở 5 ns (65 708 µm² cell chuẩn), clock lý tưởng, chưa có delay dây, macro dùng `.lib` typical. Số 110,8 MHz là netlist 9 ns (60 188 µm²) đã đưa vào layout, clock propagated, có tải dây thật. Netlist 9 ns chưa bao giờ được tối ưu cho 200 MHz.
- F_max sau layout khoảng 110,8 MHz là số Tempus. Innovus ở 9 ns cho −0,047 ns, tức khoảng 110,5 MHz, chênh dưới 0,03 ns như các lần trước.
- Signoff 100 MHz dư khoảng 10% so với F_max sau layout.

## 4. Công suất và EPI (PWR-01, PWR-02)

PWR-01: Genus đọc SAIF của GLS (netlist STA-04, zero delay), corner slow, clock 10 ns. Trước layout, chưa có cây clock thật và tải dây thật. PWR-02: Innovus, cùng SAIF, SPEF sau ECO của `route_eco`, góc slow, SAIF ở 10 ns nhưng database giữ SDC 9 ns của PnR (`docs/implementation/power_results.md` mục 9 và 9.1). Instret lấy từ mô phỏng RTL, chu kỳ lấy từ GLS (`docs/implementation/power_results.md` mục 2 và 5).

| Testcase | Chu kỳ (GLS) | Instret | CPI | IPC | P PWR-01 (mW) | Năng lượng PWR-01 (µJ) | EPI = E / instret (pJ) | EPI = P × CPI / f (pJ) | P sau layout (PWR-02, mW) | Leakage sau layout (mW) | Năng lượng sau layout (µJ) | EPI sau layout (pJ) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `soc` | 2 458 | 1 604 | 1,532 | 0,653 | 0,3060 | 0,0075 | 4,69 | 4,69 | 0,5800 | 0,0179 | 0,0143 | 8,89 |
| `dma` | 12 539 | 8 963 | 1,399 | 0,715 | 0,3826 | 0,0480 | 5,35 | 5,35 | 0,7541 | 0,0195 | 0,0946 | 10,55 |
| `i2c` | 1 503 | 1 066 | 1,410 | 0,709 | 0,3214 | 0,0048 | 4,53 | 4,53 | 0,6161 | 0,0185 | 0,0093 | 8,69 |
| `spi_pwm` | 2 606 | 1 934 | 1,347 | 0,742 | 0,3584 | 0,0093 | 4,83 | 4,83 | 0,6919 | 0,0186 | 0,0180 | 9,32 |
| `soc_fw_rv32im` | 247 980 | 217 079 | 1,142 | 0,875 | 0,4776 | 1,1844 | 5,46 | 5,46 | 0,9647 | 0,0189 | 2,3923 | 11,02 |
| `coremark_rv32im` | 1 040 707 | 922 375 | 1,128 | 0,886 | 0,4557 | 4,7425 | 5,14 | 5,14 | 0,9069 | 0,0202 | 9,4384 | 10,23 |
| `dhrystone_rv32im` | 378 275 | 305 018 | 1,240 | 0,806 | 0,4090 | 1,5471 | 5,07 | 5,07 | 0,8071 | 0,0211 | 3,0530 | 10,01 |
| `accel_bench_rv32im` | 162 595 | 117 726 | 1,381 | 0,724 | 0,4245 | 0,6902 | 5,86 | 5,86 | 0,8389 | 0,0198 | 1,3640 | 11,59 |

Kiểm lại:
- EPI = P × CPI / f với f = 100 MHz và CPI = chu kỳ / instret. Cả 8 testcase ra đúng EPI ở `docs/implementation/power_results.md` mục 5. Hai cách tính trùng nhau vì P × (chu kỳ / instret) / f = (P × chu kỳ / f) / instret.
- Ví dụ CoreMark: 0,4557 mW × 1,128 / 100 MHz = 5,14 pJ/lệnh.
- `appendix/power_soc_pre/summary.md` ghi năng lượng CoreMark 4,7428 µJ, tính từ công suất chưa làm tròn. Từ 0,4557 mW ra 4,7425 µJ như `docs/implementation/power_results.md`. Chênh 0,01%, không ảnh hưởng EPI.
- CPI ở đây là của cả chương trình, kể cả khởi động và in kết quả. CPI ở mục 1 (1,094 cho CoreMark) chỉ tính vùng đo của benchmark, nên nhỏ hơn.
- Năng lượng mỗi chu kỳ của CoreMark: 0,4557 mW / 100 MHz = 4,56 pJ.
- IPC = 1 / CPI = instret / chu kỳ.
- Cột sau layout lấy từ `docs/implementation/power_results.md` mục 9 và `appendix/power_soc_post/summary.md`. Kiểm lại EPI = P × CPI / f với công suất chưa làm tròn trong `summary.md`: cả 8 testcase ra đúng EPI và năng lượng của `docs/implementation/power_results.md` mục 9, không lệch. Ví dụ CoreMark: 0,9069 mW × 1,128 / 100 MHz = 10,23 pJ/lệnh.
- Công suất sau layout bằng 1,90 đến 2,02 lần trước layout, nên EPI cũng tăng cùng tỉ lệ (CPI không đổi). Leakage sau layout 0,0179 đến 0,0211 mW, gần bằng trước layout (0,0173 đến 0,0205 mW).
- Phần tăng sau layout đến chủ yếu từ logic tổ hợp (56 đến 75% phần tăng), cây clock chiếm 24 đến 41%. Cây clock sau layout tốn khoảng 0,17 mW ở mọi testcase. Bảng tách theo nhóm ở `docs/implementation/power_results.md` mục 9.1.

Số công suất tham khảo, không dùng cho bảng chính:

| Trường hợp | P (mW) | Lý do không dùng |
| --- | ---: | --- |
| Genus, activity mặc định, 10 ns | 0,736 | Toggle mặc định của tool, bi quan hơn SAIF 35 đến 58% |
| Genus, activity mặc định, 9 ns (STA-04) | 0,817 | Như trên, chu kỳ 9 ns |
| Innovus `_p9`, activity 0,2, 9 ns | 3,235 | Toggle 0,2 cho mọi flop và chân vào, cao hơn thực tế nhiều. Switching chiếm 54% |
| `rv32_core` riêng, Genus mặc định, 20 ns | 0,219 | Chỉ lõi, activity mặc định, khác chu kỳ |

## 5. Hiệu năng (EVA-01)

RTL `soc_top` ở commit `6f02f2b` (12/11), trước RTL freeze. GCC 16.1, `-O2`. Chu kỳ và số lệnh trong vùng đo (`mcycle`, `minstret`).

| Benchmark | Cấu hình | CPI | Hiệu năng / MHz | Ở 100 MHz |
| --- | --- | ---: | --- | --- |
| Dhrystone | rv32i, M0W1 | 1,143 | 0,881 DMIPS/MHz | 88,1 DMIPS |
| Dhrystone | rv32im, M1W1 | 1,206 | **0,882 DMIPS/MHz** | 88,2 DMIPS |
| CoreMark | rv32i, M0W1 | 1,105 | 1,260 CoreMark/MHz | 126 |
| CoreMark | rv32im, M1W1 | 1,094 | **3,210 CoreMark/MHz** | 321 |

- Cấu hình chính của SoC là rv32im (`ENABLE_M=1`), cũng là cấu hình đo công suất.
- CoreMark chỉ chạy 3 vòng nên chưa phải điểm CoreMark chính thức (`docs/evaluation/benchmarks.md`, Giới hạn đo).
- Accelerator 16 × 16 nhanh hơn phần mềm 1,61 lần (rv32im) và 23,12 lần (rv32i), bản poll.

## 6. Điều kiện đo

| Số | Tool | Corner | Chu kỳ | Activity | Ghi chú |
| --- | --- | --- | --- | --- | --- |
| Diện tích sau tổng hợp | Genus 21.10 | slow 0,9 V 125 °C | 9 ns | - | Wireload enclosed, chưa có dây |
| Diện tích, mật độ sau layout | Innovus 21.19 | - | 9 ns | - | Layout `_p9` sau ECO, không tính filler |
| F_max sau tổng hợp | Genus 21.10 | slow | Quét 20 đến 4 ns | - | Macro chỉ có `.lib` typical |
| Signoff, F_max sau layout | Tempus 23.14 | slow và fast, RC typical | 10 ns (quét 9 đến 8 ns) | - | 4 view, clock propagated |
| Công suất, EPI | Genus 21.1 | slow 0,9 V 125 °C | 10 ns | SAIF từ GLS zero delay | Trước layout, PDK không có `.lib` typical |
| Công suất, EPI sau layout | Innovus 21.19 | slow, RC typical | SAIF 10 ns, SDC 9 ns | SAIF của PWR-01 | `route_eco`, SPEF sau ECO (PWR-02) |
| Công suất sau layout, góc fast | Innovus 21.19 | fast (`fast_vdd1v0`, view `av_hold`), rail 1,1 V, RC typical | SAIF 10 ns, SDC 9 ns | SAIF của PWR-01 | `route_eco`, cùng điều kiện PWR-02 trừ góc |
| CPI, DMIPS, CoreMark | Icarus (RTL) | - | - | - | Số chu kỳ không đổi theo tần số, nhân với f để ra hiệu năng |
| Riêng `rv32_core` | Genus 21.10 | slow 0,9 V 125 °C | 20 ns | Mặc định | `core.sdc` có delay macro SRAM |

Mọi số đều ở 0,9 V: header của report Genus ghi `PVT_0P9V_125C`, report Innovus ghi rail VDD 0,9 V. Tên thư viện `slow_vdd1v0` chỉ là tên file, góc slow của thư viện này chạy ở 0,9 V. `docs/implementation/power_results.md` đã sửa từ 1,0 V thành 0,9 V ngày 26/11.

Riêng dòng góc fast chạy ở 1,1 V. Tiêu đề `appendix/power_soc_post_fast/summary.md` ghi "slow corner" do script ghi cứng. Report từng testcase ghi view `av_hold`, thư viện `fast_vdd1v0`, rail 1,1 V. Công suất góc fast bằng khoảng 1,5 lần góc slow, gần (1,1 / 0,9)² ≈ 1,49 (tính).

## 7. Đã cập nhật ở EVA-04 (26/11)

| Số | Trước EVA-04 | Sau EVA-04 (26/11) | Nguồn |
| --- | --- | --- | --- |
| Cell chuẩn sau layout, GE, mật độ | 71 800 µm², 69,98 kGE, 63,7% (`_p9`) | Không đổi trên layout cuối `route_trim`, vì PD-08 chỉ sửa `VSS` và netlist không đổi | `docs/implementation/place_and_route.md` mục 8 |
| Signoff 100 MHz, F_max sau layout | +0,977 ns, khoảng 110,8 MHz | STA-06 trên `route_trim`: setup +0,977, hold +0,020, recovery +7,434, removal +0,023 ns. F_max không đổi | `docs/implementation/timing_results.md` mục 6, `appendix/sta_soc_p9_trim/` |
| Công suất, EPI theo testcase | 0,306 đến 0,478 mW, 4,53 đến 5,86 pJ (trước layout) | Sau layout 0,580 đến 0,965 mW, 8,69 đến 11,59 pJ (PWR-02) | Mục 4, `docs/implementation/power_results.md` mục 9 |
| Static power (leakage) | 0,0173 đến 0,0205 mW (trước layout) | 0,0179 đến 0,0211 mW (sau layout) | `appendix/power_soc_post/summary.md` |
| IPC | Chưa ghi | IPC = 1/CPI, thêm vào mục 1 và mục 4 | Mục 1, mục 4 |
| Công suất cây clock | Ghi là chưa tách riêng | Khoảng 0,17 mW, 18 đến 28% tổng, đọc từ bảng `Group` của report Innovus | `docs/implementation/power_results.md` mục 9.1 |

Số không đổi ở EVA-04 (RTL đã freeze 15/11, netlist không đổi): diện tích và GE sau tổng hợp, F_max sau tổng hợp, CPI, DMIPS/MHz, CoreMark/MHz, số riêng của `rv32_core`, so sánh clock gating.

Giới hạn còn lại:
- Công suất SRAM có thể thấp hơn thực tế. Phần động của cả 8 macro chỉ 0,017 đến 0,021 mW (khoảng 0,2 pJ mỗi chu kỳ). Số này lấy từ `sram_2k_macro.lib` của môn, nhóm không kiểm được (`docs/implementation/power_results.md` mục 9.1).
- PWR-02 chạy trên `route_eco`, không phải `route_trim`. SPEF của layout cuối chỉ đổi tổng điện dung ở 2 trên 27 329 net (nhiều nhất 0,049%), nên nhóm không chạy lại.
- Công suất có góc slow và góc fast (RC typical). Chưa có góc typical vì PDK không có `.lib` typical.

### Đối chiếu với điểm cộng PPA của đề bài

| Mục PPA | Chỉ số | Số đã có | Nguồn |
| --- | --- | --- | --- |
| Performance | F_max | Khoảng 200 MHz sau tổng hợp, khoảng 110,8 MHz sau layout, signoff 100 MHz | Mục 1 và 3, `docs/implementation/timing_results.md` mục 4 và 6 |
| Performance | CPI, IPC | Vùng đo: CPI 1,094 và IPC 0,914 (CoreMark), CPI 1,206 và IPC 0,829 (Dhrystone). Cả chương trình: CPI 1,128 đến 1,532 | Mục 1, 4, 5, `docs/evaluation/benchmarks.md` |
| Power | Dynamic theo toggle rate 0,1 | Innovus trên `route_trim`: tổng 1,182 mW (internal 0,628 mW, switching 0,542 mW, leakage 0,0114 mW). Số cũ 1,975 mW của `route_eco` không khớp dòng tải, không dùng (xem `docs/implementation/ir_drop.md` mục 7) | `docs/implementation/ir_drop.md` mục 7, `appendix/ir_drop_trim/act0.1/power_total.txt` |
| Power | Dynamic theo toggle rate 0,5 | Innovus trên `route_trim`: tổng 2,567 mW (internal 1,192 mW, switching 1,364 mW, leakage 0,0114 mW) | `docs/implementation/ir_drop.md` mục 7, `appendix/ir_drop_trim/act0.5/power_total.txt` |
| Power | Theo 8 testcase | 0,306 đến 0,478 mW trước layout, 0,580 đến 0,965 mW sau layout | Mục 4, `docs/implementation/power_results.md` mục 5 và 9 |
| Power | Static (leakage) | 0,0179 đến 0,0211 mW sau layout | Mục 4, `appendix/power_soc_post/summary.md` |
| Power | EPI | 4,53 đến 5,86 pJ/lệnh trước layout, 8,69 đến 11,59 pJ/lệnh sau layout | Mục 4 |
| Area | Physical area | Lõi 420 × 420,7 µm, cell chuẩn 71 800 µm², macro 64 000 µm² | Mục 1 và 2, `appendix/pnr_soc_p9/summary/` |
| Area | GE | 58,66 kGE sau tổng hợp, 69,98 kGE sau layout | Mục 2 |
| Area | Density | 63,7% ngoài macro | Mục 2, `docs/implementation/place_and_route.md` mục 6 |

## 8. Chạy lại bảng

`scripts/ppa_table.py` đọc report trong `appendix/`, chạy ở nhà không cần tool EDA:

```sh
python3 scripts/ppa_table.py \
  --genus core=appendix/core_signoff/synthesis \
  --genus soc9=appendix/synth_soc_e60437a \
  --genus cg0=appendix/synth_soc_cg0_p9 \
  --innovus p9=appendix/pnr_soc_p9 \
  --saif appendix/power_soc_pre/summary.md \
  --instret soc=1604 --instret dma=8963 --instret i2c=1066 --instret spi_pwm=1934 \
  --instret soc_fw_rv32im=217079 --instret coremark_rv32im=922375 \
  --instret dhrystone_rv32im=305018 --instret accel_bench_rv32im=117726
```

Bảng thứ nhất là diện tích, GE, slack, công suất của tool theo từng lần chạy. Bảng thứ hai là công suất và EPI theo testcase (mục 4). Script tách diện tích macro ra khỏi cell chuẩn, lấy chu kỳ riêng của từng lần chạy, và lấy timing Innovus trong `eco/` nếu có.

Cột F_max của script là 1 / (chu kỳ − slack), chỉ là ước lượng. F_max chính thức lấy từ lần quét chu kỳ (mục 3). Cột công suất của script là activity mặc định của tool, không phải số SAIF.

PWR-02 đã có (26/11). Script chưa chạy lại với số sau layout. Số sau layout ở mục 4 và 7 lấy trực tiếp từ `appendix/power_soc_post/summary.md`. `appendix/power_soc_post/summary.md` không có cột `SAIF` như bảng trước layout, nên `--saif` chưa đọc được file này.

## 9. Số liệu bổ sung trên layout cuối (27/11)

Nguồn: `appendix/layout_trim_stats/`. Innovus 21.19 mở `route_trim.enc` ở chế độ chỉ đọc, không sửa layout.

### 9.1. Dây và via

Tổng chiều dài dây 548 172 µm, khoảng 548 mm (`wire.rpt`). Tổng số via 194 982.

| Lớp | Chiều dài dây (µm) | Via lên lớp trên | Số via |
| --- | ---: | --- | ---: |
| Metal1 | 21 521,56 | Via1 | 93 067 |
| Metal2 | 121 418,61 | Via2 | 69 554 |
| Metal3 | 161 500,73 | Via3 | 22 614 |
| Metal4 | 116 040,69 | Via4 | 7 245 |
| Metal5 | 78 769,92 | Via5 | 1 972 |
| Metal6 | 31 943,80 | Via6 | 485 |
| Metal7 | 15 889,12 | Via7 | 45 |
| Metal8 | 1 087,82 | Via8 | 0 |
| **Tổng** | **548 172,25** | | **194 982** |

Metal9 đến Metal11 không có dây. Metal3 dài nhất (khoảng 29% tổng).

### 9.2. Phân bố slack của 6000 endpoint xấu nhất

Lấy từ `hold_end.rpt` và `setup_end.rpt` (`report_timing -max_paths 6000 -nworst 1 -path_type end_slack_only`).

| | Hold (`av_hold`) | Setup (`av_setup`, SDC PnR 9 ns) |
| --- | --- | --- |
| Slack nhỏ nhất | +0,020 ns | −0,047 ns (`u_core_if_pc_q_reg[14]/D`) |
| Trung vị | 0,086 ns | 6,254 ns |
| Lớn nhất trong 6000 | 0,190 ns | 7,822 ns |
| Endpoint âm | 0 | 15 (12 ở `if_pc_q`, 3 ở bộ nhân) |

- Hold nhỏ nhất +0,020 ns, không endpoint âm, khớp sign-off.
- Setup đo theo SDC 9 ns của PnR, không phải chu kỳ sign-off. Xấu nhất −0,047 ns cho chu kỳ nhỏ nhất khoảng 9,05 ns (khoảng 110,5 MHz), gần F_max 110,8 MHz của Tempus (mục 3).
- Sign-off 10 ns của Tempus vẫn +0,977 ns (STA-06). Số Innovus 9 ns chỉ để xem biên F_max.

### 9.3. Số cell theo khối

Tổng 25 616 cell (`gates.rpt`). Đếm theo tiền tố tên instance vì netlist đã làm phẳng (`module_cells.txt`, danh sách tiền tố ở `cell_prefixes.txt`).

| Khối | Màu trong hình | Số cell | Tỉ lệ |
| --- | --- | ---: | ---: |
| Core | đỏ | 5 721 | 22,3% |
| Accelerator | xanh lam | 3 849 | 15,0% |
| DMA | cam | 669 | 2,6% |
| Ngoại vi | xanh lá | 1 058 | 4,1% |
| Bus/APB | tím | 108 | 0,4% |
| Boot ROM | vàng | 662 | 2,6% |
| Buffer do Innovus chèn (`FE_*`, `CTS_*`) | xám (hình 1), xanh dương (hình 2) | 5 411 | 21,1% |
| Không gán được khối theo tên | xám | 8 138 | 31,8% |
| **Tổng** | | **25 616** | |

Phần không gán được là cell có tên không mang tiền tố của khối nào (tính = 25 616 − 17 478).

### 9.4. Hình

- `docs/figures/soc_top_modules.png`: cell tô màu theo khối, ẩn dây. Đỏ là core, xanh lam là accelerator, cam là DMA, xanh lá là ngoại vi, tím là bus/APB, vàng là boot ROM, xám là buffer và cell khác.
- `docs/figures/soc_top_modules_buf.png`: như trên, buffer `FE_*` và `CTS_*` tô xanh dương. Kích thước 2000 × 1800 px.

## 10. Khảo sát tần số V2-F (13/12)

Cùng RTL đóng băng `31de447`, lõi 3 tầng, thư viện chuẩn. Mục tiêu là tìm chu kỳ ngắn nhất mà layout còn sign-off được. Kết luận (14/12): giữ V2-13, không thay bằng sáu bản V2-F (mục 10.2). Bản nộp từ 14/12 là V2-13 ECO, tức V2-13 đã sửa `max_tran`.

Tần số sign-off của V2-13 là **147 MHz** (chu kỳ 6,8 ns, 147,06 MHz). Tempus 4 view, setup và hold dương ở mọi view:

| Chu kỳ | Uncertainty setup / hold (ns) | Setup (ns) | Hold (ns) | Ghi chú |
| --- | --- | ---: | ---: | --- |
| **6,8 ns** | 0,15 / 0,08 (SDC, `base`) | **+0,021** | **+0,011** | Sign-off, 14/12 |
| 6,8 ns | 0,05 / 0,03 (`unc`) | +0,121 | +0,061 | Chỉ còn jitter |
| 6,667 ns | 0,15 / 0,08 (SDC, `base`) | −0,112 | +0,011 | Lịch sử, chu kỳ PnR (10/12) |

Report ở `appendix/sta_soc_v2_12_p68/` (6,8 ns) và `appendix/sta_soc_v2_12/` (6,667 ns).

### V2-13 ECO max_tran (14/12)

**Trạng thái: bản nộp từ 14/12.** ECO này sửa 5 net `max_tran` của V2-13 bằng cách nâng driver từ X1 lên X2: hai cell `AOI22` (ALU và bộ nhân), một `DFFRHQ` (DMA), một `NAND2BX1` và một `NAND3X1` (boot ROM). Logic và sơ đồ đặt khối không đổi, chỉ đi lại dây cục bộ bằng `ecoRoute`.

| Mục | V2-13 | V2-13 ECO |
| --- | ---: | ---: |
| `max_tran` (Innovus) | 5 net, −0,109 ns | **0** |
| Tempus 6,8 ns `base`, setup / hold (ns) | +0,021 / +0,011 | +0,022 / +0,012 |
| Tempus 6,8 ns `unc`, setup / hold (ns) | +0,121 / +0,061 | +0,122 / +0,062 |
| Tempus 6,667 ns `base`, setup / hold (ns) | −0,112 / +0,011 | −0,111 / +0,012 |
| Tempus 6,667 ns `unc`, setup / hold (ns) | −0,012 / +0,061 | −0,011 / +0,062 |
| Std cell (µm²) | 82 852 | 82 859 |
| Pegasus DRC (`VIAk`) | 57 | 57 |
| Pegasus antenna | 27 | 27 |
| Innovus antenna | 0 | 0 |
| LVS | MATCH | MATCH |
| LEC g2g với netlist Genus V2-12 | PASS, 4206 DFF Equivalent | PASS, 4206 DFF Equivalent |
| IR tĩnh, hoạt độ 0,1 (mV) | 1,47 | 1,47 |
| GLS có SDF, max / min | 82/82, 82/82 | 82/82, 82/82 |
| CoreMark, SAIF có SDF (mW / µJ / pJ mỗi lệnh) | 1,329 / 13,832 / 15,00 | 1,333 / 13,875 / 15,04 |
| Dhrystone, SAIF có SDF (mW / µJ / pJ mỗi lệnh) | 1,179 / 4,461 / 14,63 | 1,175 / 4,447 / 14,58 |
| `accel_bench`, SAIF có SDF (mW / µJ) | chưa đo | 1,241 / 2,317 |

- ECO không làm đổi antenna. Số 0 là của `verifyProcessAntenna` trong Innovus, và V2-13 cũng là 0. Pegasus dùng bộ luật đầy đủ nên đếm 27 ở cả hai bản, cùng số lỗi ở từng luật (`ANT.4.M3` đến `ANT.4.M7`).
- IR lớn nhất nằm ở Metal1, điện áp thấp nhất 0,8985 V. Dòng tổng kết của tool làm tròn thành 0,899 V.
- GLS dùng model Stratus, clock 10 ns, SDF xuất từ layout sau ECO. Góc max 82/82 PASS, góc min 82/82 PASS, 0 vi phạm timing sau khi reset nhả. Lần chạy benchmark ghi SAIF 3/3 PASS (CoreMark, Dhrystone, `accel_bench`).
- Công suất đo với `MEAS_PERIOD=10`. So với V2-13, CoreMark tăng 0,31% và Dhrystone giảm 0,33%.
- IR động chưa chạy lại trên bản ECO, số 17,9 và 20,4 mV (`docs/implementation/ir_drop.md` mục 11) là của V2-13.
- Report ở `appendix/v2_13_eco/`, riêng GLS và công suất ở `gls_power/`.

Kết luận: bản V2-13 ECO (`max_tran` 0) đủ sign-off như V2-13 và tốt hơn ở `max_tran`, nên từ 14/12 là bản nộp. Antenna 27 và DRC `VIAk` 57 không đổi.

Đêm 14/12 chạy 3 phương án: sửa lỗi Pegasus (`v212eco2`), `opt52` sửa hold (`opt52fix`) và layout hai lõi (`v2c2fix`). `opt52fix` hỏng ở ECO vòng 1 do lỗi script, Innovus cuối setup −1,593 ns, hold −0,148 ns, `max_tran` 43, chưa chạy Tempus. `v2c2fix` hỏng, setup −37 ns và `max_tran` 2176, nghi sai constraint. Số theo báo cáo của Nhân ngày 16/12, chưa có report trong `appendix/`.

### 10.1. Tổng hợp

Netlist V2 chính có 4276 flop, 142 ICG. WNS của Genus theo chu kỳ:

| Script | 4,8 ns | 4,7 ns | 4,6 ns |
| --- | ---: | ---: | ---: |
| `synth_soc.tcl` (effort medium) | 0 | −69 ps | −168 ps |
| `synth_soc_opt.tcl` (effort high) | - | - | 0 |

`synth_soc_opt.tcl` khác bản gốc ở ba chỗ: ba mức effort đặt `high`, thêm nhóm đường I2R, R2O, R2R, I2O trước `syn_generic`, và thêm `syn_opt -incremental`. RTL và SDC không đổi.

### 10.2. Layout

- `opt46` với lõi mặc định 405 × 405 µm (thư mục `_dense`): mật độ 95,19% theo `checkPlace` (`appendix/v2f_survey/opt46_dense/pnr/placement_check.rpt`), setup −2,777 ns. Lõi quá chật, bỏ.
- Sáu bản chạy tiếp đều dùng lõi 450 × 450 µm (`CORE_W=450 CORE_H=450`). `p48`, `p52` dùng `synth_soc.tcl` gốc (effort medium), `opt46`, `opt48`, `opt50`, `opt52` dùng `synth_soc_opt.tcl`. Hai chữ số là chu kỳ Genus.

| Bản | Genus | Chu kỳ đích (ns) | Innovus setup / hold (ns) | Tempus `base` setup / hold (ns) | f ước tính (MHz) | Std cell (µm²), so với V2-13 | GLS max / min | Pegasus DRC / antenna | LVS | LEC g2g | CoreMark (mW / EPI pJ) | EDP (pJ·ns) |
| --- | --- | ---: | --- | --- | ---: | --- | --- | --- | --- | --- | --- | ---: |
| **V2-13** (tham chiếu) | gốc | 6,667 | −0,143 / +0,007 | −0,112 / +0,011, ở 6,8 ns là **+0,021 / +0,011** | 147,5, sign-off **147,1** | 82 852 | 82/82, 82/82 | 57 / 27 | MATCH | 0 non-eq | 1,329 / 15,0 | **115** |
| `p48` | gốc | 4,8 | −1,818 / −0,231 | −1,776 / −0,530 | 152,1 | 109 627 (+32,3%) | bench 3/3, chưa chạy min | 51 / 43 | MATCH | 0 non-eq | 1,909 / 21,5 | 160 |
| `p52` | gốc | 5,2 | −0,635 / −0,096 | −0,537 / −0,092 | 174,3 | 106 145 (+28,1%) | 81/82, 81/82 | 52 / 39 | MATCH | 0 non-eq | 1,835 / 20,7 | 134 |
| `opt46` | opt | 4,6 | −1,581 / −0,229 | −1,501 / −0,530 | 163,9 | 113 297 (+36,7%) | bench FAIL, chưa chạy min | TBD | TBD | TBD | TBD | TBD |
| `opt48` | opt | 4,8 | −1,913 / −0,198 | −1,898 / −0,418 | 149,3 | 106 562 (+28,6%) | bench 3/3, chưa chạy min | 74 / 67 | MATCH | 0 non-eq | 1,798 / 20,3 | 153 |
| `opt50` | opt | 5,0 | −1,584 / −0,147 | −1,558 / −0,250 | 152,5 | 107 146 (+29,3%) | bench 3/3, chưa chạy min | 62 / 43 | MATCH | 0 non-eq | 1,720 / 19,4 | 144 |
| `opt52` | opt | 5,2 | −0,667 / −0,133 | −0,620 / −0,175 | 171,8 | 104 819 (+26,5%) | 82/82, 82/82 | 55 / 44 | MATCH | 0 non-eq | 1,656 / 18,7 | 123 |

Cách đọc bảng:
- Genus "gốc" là `synth_soc.tcl`, "opt" là `synth_soc_opt.tcl`. Genus báo WNS 0 ở cả bảy bản.
- f ước tính = 1 / (chu kỳ đích − setup của Tempus `base`). Số này chỉ xét setup, chưa xét hold, nên với sáu bản V2-F không phải tần số sign-off.
- Tempus `base` chạy 4 view với uncertainty của `soc.sdc`. Với uncertainty chỉ còn jitter (`unc`), setup tăng 0,10 ns và hold tăng 0,05 ns, hold của cả sáu bản vẫn âm.
- Script `pick2.sh` xếp hạng các bản bằng slack sau route của Innovus (V2-13 theo Innovus là −0,143 ns). Số đó chỉ dùng để chọn bản, f trong bảng tính từ Tempus.
- Sáu bản V2-F dùng lõi 202 464 µm², macro 64 000 µm². Mật độ ngoài macro từ 75,7% (`opt52`) đến 81,8% (`opt46`), V2-13 là 73,5%.
- Innovus sau route còn 0 antenna ở cả sáu bản và 0 DRC ở năm bản (`p48`, `opt50` sau ECO). `opt46` còn 1 lỗi spacing sau ECO. Cột Pegasus là số của bộ luật đầy đủ. Toàn bộ DRC Pegasus thuộc nhóm luật `VIAk`, giống V2-13.
- LEC RTL với netlist Genus của năm bản có chạy: 0 non-equivalent, 115 abort, bằng số của V2-12.
- GLS `bench` là CoreMark, Dhrystone và `accel_bench` ở góc max. `p52` hỏng `spi_pwm` ở cả hai góc (`docs/implementation/gate_level_simulation.md` mục 10.2). `opt46` hết giờ ở 2 000 000 chu kỳ với cả CoreMark và Dhrystone, có vi phạm timing, rồi chuỗi job bị cắt ở giới hạn 8 giờ (rc=124), nên không có power, Pegasus và LEC.
- CoreMark là công suất sau layout với SAIF của GLS có SDF, clock 10 ns (`docs/implementation/power_results.md` mục 10). EDP = EPI × CPI × chu kỳ, chu kỳ lấy theo f ước tính, riêng V2-13 lấy 6,8 ns.
- IR tĩnh (hoạt độ 0,1): `p52` và `opt52` sụt khoảng 2 mV, V2-13 là 1,47 mV.
- Report ở `appendix/v2f_survey/<bản>/`.

**Kết luận: giữ V2-13.**

- Hold âm ở cả sáu bản. Hai bản nhanh nhất là `p52` và `opt52` có f ước tính cao hơn V2-13 17 đến 19%, nhưng hold của Tempus là −0,09 và −0,18 ns. Bốn bản còn lại xấu hơn, từ −0,25 đến −0,53 ns. Innovus báo −0,10 đến −0,23 ns. Hold không phụ thuộc chu kỳ, nên hạ tần số không sửa được. Muốn sign-off phải ECO hold.
- Diện tích cell chuẩn lớn hơn 27 đến 37%. EPI của CoreMark cao hơn 25% (`opt52`), 38% (`p52`) và tới 44% (`p48`).
- EDP kém hơn: `opt52` khoảng 123, `p52` khoảng 134, so với 115 pJ·ns của V2-13. Phần nhanh hơn không bù được phần năng lượng tăng thêm.

Nhận xét:
- Genus báo WNS 0 nhưng sau route Innovus mất 0,6 đến 1,9 ns. Ở các chu kỳ này Genus quá lạc quan, vì clock còn lý tưởng và chưa có dây thật. Chu kỳ Genus ngắn hơn không cho layout nhanh hơn: hai bản 5,2 ns nhanh hơn mọi bản 4,6 đến 5,0 ns.
- Ở năm bản trừ `p52`, hold xấu nhất của Tempus nằm ở view `av_hold_slow`. Với view `av_hold`, hai tool chênh không quá 4 ps. Đường xấu nhất đều tới `if_pc_q`, từ `target_q` của BTB hoặc từ `ex_pc_q`.

### 10.3. Đường găng

Hai nhóm đường giới hạn chu kỳ, cả hai bắt đầu từ ngõ ra macro IMEM:
- IMEM → so sánh nhánh → chọn PC (`if_pc_q`).
- IMEM → bộ nhân chia (`p_lo_q`, `p_hi_q` của `rv32_muldiv`).

Đây cũng là nhóm đường găng của V2-13 (`docs/implementation/timing_results.md` mục 10.7). Không nới bằng SDC được, lý do ở `report/core_qa.md` câu 66.

### 10.4. Số lệnh, EPI và EDP

Số chu kỳ và số lệnh lấy từ mô phỏng RTL với bộ hex của Phát (09/12), cấu hình M1W1:

| Testcase | Chu kỳ | Số lệnh | CPI |
| --- | ---: | ---: | ---: |
| `coremark_rv32im` | 1 040 708 | 922 375 | 1,128 |
| `dhrystone_rv32im` | 378 276 | 305 018 | 1,240 |
| `accel_bench_rv32im` | 186 673 | 133 787 | 1,395 |

EPI (pJ/lệnh) = P (mW) × 10 ns × chu kỳ / số lệnh. 10 ns là chu kỳ clock của GLS đã ghi SAIF, không phải chu kỳ sign-off của layout.

Công suất và EPI của V2-13 (layout `_v2_12`, góc slow, clock đo 10 ns). Số chính thức dùng SAIF của GLS có SDF. Số zero delay chỉ để tham khảo:

| Testcase | SAIF | P (mW) | Năng lượng (µJ) | EPI (pJ/lệnh) |
| --- | --- | ---: | ---: | ---: |
| `coremark_rv32im` | **Có SDF** | **1,329** | 13,832 | **15,0** |
| `dhrystone_rv32im` | **Có SDF** | **1,179** | 4,461 | **14,6** |
| `coremark_rv32im` | Zero delay | 1,041 | 10,834 | 11,7 |
| `dhrystone_rv32im` | Zero delay | 0,925 | 3,499 | 11,5 |

EPI đo ở 10 ns. Leakage chỉ chiếm 1,5% (0,0204 mW), nên ở chu kỳ sign-off 6,8 ns EPI của CoreMark gần như không đổi, khoảng 14,9 pJ (tính).

EDP (pJ·ns) = EPI × CPI × chu kỳ sign-off, tính cho CoreMark, CPI 1,1283. V2-13 ở 6,8 ns là 7,67 ns/lệnh:

| Bản | Chu kỳ sign-off (ns) | SAIF | EPI (pJ) | EDP (pJ·ns) |
| --- | ---: | --- | ---: | ---: |
| V2-13 | 6,8 | Zero delay | 11,75 | 90,1 |
| V2-13 | 6,8 | Có SDF | 15,0 | **115** |

- Report ở `appendix/power_soc_v2_12/`.
