# Đánh giá kết quả và hướng phát triển (EVA-05)

Chủ: Nhân. Đánh giá kết quả cuối của `soc_top`, đối chiếu với yêu cầu đề bài, so với thiết kế tương tự và nêu hướng phát triển. Số lấy từ các tài liệu kết quả đã có, không chạy lại tool. Mỗi số ghi rõ file và mục nguồn. Ngày 26/11.

## 1. Tóm tắt

- **Signoff 100 MHz** trên layout cuối `route_trim` (STA-06): Tempus 4 view, setup +0,977 ns, hold +0,020 ns, recovery +7,434 ns, removal +0,023 ns, 0 vi phạm (`docs/implementation/timing_results.md` mục 6).
- **F_max** khoảng 200 MHz sau tổng hợp và khoảng 110,8 MHz sau layout (chu kỳ nhỏ nhất 9,023 ns). Hai số đo trên hai netlist khác nhau, không so trực tiếp (mục 6). Signoff 100 MHz dư khoảng 10% (`docs/implementation/timing_results.md` mục 4 và 6).
- **Diện tích:** cell chuẩn 58,66 kGE sau tổng hợp, 69,98 kGE sau layout, cộng 64 000 µm² macro SRAM. Lõi chip 420 × 420,7 µm, mật độ 63,7% ngoài macro. Riêng `rv32_core` 29,46 kGE (`docs/evaluation/ppa_results.md` mục 1 và 2).
- **Công suất sau layout** theo 8 testcase: 0,580 đến 0,965 mW, EPI 8,69 đến 11,59 pJ/lệnh. CoreMark 0,907 mW và 10,23 pJ/lệnh (`docs/implementation/power_results.md` mục 9, `docs/evaluation/ppa_results.md` mục 4).
- **Hiệu năng:** CPI 1,094 với CoreMark, 3,210 CoreMark/MHz, 0,882 DMIPS/MHz. Ở 100 MHz là 321 CoreMark và 88,2 DMIPS (`docs/evaluation/benchmarks.md`, `docs/evaluation/ppa_results.md` mục 1).
- **Sign-off sạch:** LEC-05 0 Non-equivalent, GLS có SDF 71/71 PASS ở hai góc max và min, DRC 0, antenna 0, connectivity sạch, IR drop lớn nhất 1,69 mV so với ngưỡng 45 mV (mục 2).

## 2. Đối chiếu yêu cầu bắt buộc của đề bài

Danh sách yêu cầu theo `spec/requirements.md`.

| Yêu cầu | Kết quả | Bằng chứng |
| --- | --- | --- |
| Kiến trúc bắt buộc: core RV32I, SRAM hard macro, accelerator, interconnect, Timer, UART, GPIO | Đạt. Core RV32IM 3 tầng, 8 macro `sram_2k_macro` (IMEM 16 KB, DMEM 16 KB), accelerator 4 × 4 qua APB, Timer, UART, GPIO | `rtl/`, `docs/evaluation/ppa_results.md` mục 1. Testcase `soc` (UART, GPIO, timer, ngắt) PASS ở mức cổng (`docs/implementation/power_results.md` mục 2, `docs/implementation/gate_level_simulation.md` mục 5.1) |
| GPDK 45 nm, tần số tối thiểu 50 MHz | Đạt, signoff 100 MHz (gấp 2 lần yêu cầu) | `docs/implementation/timing_results.md` mục 5 và 6 |
| Thiết kế RTL và kiểm tra chức năng | Đạt. `isa-core` 472/472, `fw-soc` 131/131, `fw-soc-c` 2/2 | `docs/design/branch_prediction.md` mục 7, `docs/implementation/power_results.md` mục 6 |
| Bộ ràng buộc thiết kế | Đạt. `soc.sdc`, unconstrained chỉ còn chân `SE` của ICG và chân `RN` của flop hằng, đều vô hại | `syn/constraints/`, `docs/implementation/timing_results.md` mục 1 và 5 |
| Tổng hợp, tối ưu mức cổng, báo cáo | Đạt. Genus 9 ns, setup +0,7 ps, 4068 flop, 136 ICG, 0 DRV, 0 latch, 0 scan flop | `docs/implementation/timing_results.md` mục 4 và 5, `appendix/synth_soc_e60437a/` |
| Kiểm tra mức cổng: timing | Đạt. Tempus trước layout ở 10 ns, setup +0,978 ns. Hold −0,141 ns do clock lý tưởng, Innovus sửa sau CTS | `docs/implementation/timing_results.md` mục 5, `appendix/sta_soc_p9/` |
| Kiểm tra mức cổng: trùng khớp (LEC-02) | Đạt có ghi chú. 3965 Equivalent, 1 Non-equivalent (`clk_cnt_reg[15]` của SPI, đã chứng minh luôn bằng 0), 112 Abort ở bộ nhân và chia do thiếu license Conformal_Ultra | `docs/implementation/equivalence_checking.md` mục 4, `appendix/lec_soc/run5_seqeff/` |
| Kiểm tra mức cổng: chức năng (VER-07) | Đạt. GLS zero delay 71/71 PASS | `docs/implementation/gate_level_simulation.md` mục 5.1 |
| Thiết kế vật lý, báo cáo | Đạt. Layout `_p9`, 420 × 420,7 µm, 71 800 µm² cell chuẩn, mật độ 63,7%, skew 0,112 ns sau CTS và 0,131 ns trên layout cuối (góc slow) | `docs/implementation/place_and_route.md` mục 6, `appendix/pnr_soc_p9/` |
| Sign-off timing (STA-06) | Đạt. 4 view, 10 ns: setup +0,977, hold +0,020, recovery +7,434, removal +0,023 ns | `docs/implementation/timing_results.md` mục 6, `appendix/sta_soc_p9_trim/` |
| Sign-off trùng khớp (LEC-03, LEC-05) | Đạt. Netlist tổng hợp so với netlist sau ECO và netlist layout cuối: 4078 Equivalent, 0 Non-equivalent, 0 Abort, `PASS` | `docs/implementation/equivalence_checking.md` mục 4, `appendix/lec_soc/g2g/`, `appendix/lec_soc/g2g_lec05/` |
| Sign-off chức năng (GLS có SDF, VER-08, VER-09) | Đạt. 71/71 PASS ở góc max (slow, `av_setup`) và góc min (fast, `av_hold`), số chu kỳ bằng RTL, 0 vi phạm sau khi reset nhả | `docs/implementation/gate_level_simulation.md` mục 8.5 và 9.4, `appendix/gls_soc_sdf/`, `appendix/gls_soc_sdf_minmax/` |
| Sign-off luật thiết kế và kết nối (PD-08) | Đạt. DRC 0, antenna 0, connectivity không có vấn đề sau khi sửa lưới `VSS`. Không có LVS (mục 7) | `docs/implementation/place_and_route.md` mục 8, `appendix/pnr_soc_p9/trim/` |
| Sign-off lỗi điện (IR drop, LEC-06) | Đạt. Sụt áp VDD lớn nhất 0,693 mV (hoạt độ 0,1) và 1,69 mV (hoạt độ 0,5), ngưỡng 45 mV, 0 vi phạm | `docs/implementation/ir_drop.md` mục 7, `appendix/ir_drop_trim/` |
| Đánh giá kết quả, so sánh thiết kế tương tự | Đạt. Bảng PPA, so với PicoRV32, Ibex, SERV, tài liệu này | `docs/evaluation/ppa_results.md`, `docs/evaluation/core_comparison.md` |
| Thiết kế CLEAN, đạt chức năng và tần số | Đạt theo các dòng sign-off ở trên | Các dòng trên |
| Report có mọi bước, script, report, log ở phụ lục | Report và log từng bước đã ở `appendix/`. Report PDF đang biên tập, hạn nộp 20/12/2026 | `appendix/`, `spec/requirements.md` |

## 3. Điểm cộng

| Mục | Kết quả đo hoặc bằng chứng | Nguồn |
| --- | --- | --- |
| Tối ưu PPA (F_max, CPI, IPC, công suất theo testcase, EPI, area, GE, density) | Đủ các chỉ số, xem bảng "Đối chiếu với điểm cộng PPA của đề bài" | `docs/evaluation/ppa_results.md` mục 7 |
| Mở rộng lõi: RV32IM | CoreMark/MHz từ 1,260 (rv32i) lên 3,210 (rv32im) trên `soc_top`. riscv-tests rv32um PASS ở RTL và GLS | `docs/evaluation/benchmarks.md` (RTL chốt), `docs/implementation/gate_level_simulation.md` mục 5.1 |
| Mở rộng lõi: ngắt | Ngắt ngoài, timer, phần mềm, WFI ngủ (D-024, D-025, D-038). Bản accelerator irq nhận đúng 64 ngắt | `docs/design/core_decisions.md`, `docs/evaluation/benchmarks.md` mục Speedup accelerator |
| Mở rộng lõi: dự đoán nhánh (BTB 8 entry) | CoreMark/MHz +7,7%, DMIPS/MHz +7,1% (rv32im, `soc_top`) | `docs/design/branch_prediction.md` mục 3 |
| Mở rộng lõi: bootloader UART | Nạp IMEM và DMEM, nhiều segment, CRC-32, ROM 143/256 word. `sim-boot` 7/7 PASS | `docs/design/core_decisions.md` D-039, D-040 |
| Ngoại vi mở rộng: SPI, PWM, I2C | Genus: `spi_apb` 619,4 µm², `pwm_apb` 1 377,6 µm², `i2c_apb` 835,5 µm². Testcase `spi_pwm` và `i2c` PASS ở mức cổng, 0,6919 và 0,6161 mW sau layout | `docs/implementation/timing_results.md` mục 3, `docs/implementation/power_results.md` mục 2 và 9 |
| DMA | `dma_apb` 2 318,8 µm². Testcase `dma` PASS ở mức cổng, 12 539 chu kỳ, 0,7541 mW sau layout | `docs/implementation/timing_results.md` mục 3, `docs/implementation/power_results.md` mục 5 và 9 |
| Accelerator dùng ngắt | Nhân ma trận 16 × 16: bản irq nhanh hơn phần mềm 20,60 lần (rv32i) và 1,44 lần (rv32im). Lõi ngủ bằng WFI trong lúc chờ | `docs/evaluation/benchmarks.md` (RTL chốt) |

### 3.1 Ba khối mở rộng tuỳ chọn (`EXTRA=1`, V2)

Thêm ngày 09/12, bổ sung diện tích, LEC và nguyên nhân hai chênh lệch ngày 11/12. Số đo trên server ngày 07/12 và 08/12, LEC ngày 10/12. File nguồn ở `appendix/extra_blocks_v2/` (viết tắt `xb/`), điều kiện chạy và nguồn RTL của netlist ghi ở `xb/README.md`.

**Chức năng.**

| Khối | Việc |
| --- | --- |
| `ipc_fifo_apb` | Hàng đợi 4 word giữa hai lõi, có ngắt ngưỡng |
| `sha256_apb` | Băm SHA-256 bằng phần cứng, boot ROM `boot_sec.S` dùng để kiểm ảnh khi boot (secure boot) |
| `pmu_apb` | Tắt hai khối trên bằng enable, đếm chu kỳ ngủ WFI của lõi 1 |

Chi tiết ở `report/core.md` mục X.11 và `spec/periph.md` mục 14 đến 16. Cả ba **mặc định tắt** (opt-in), bật bằng `EXTRA=1`. Bản mặc định giữ nguyên boot ROM, 12 khe APB và 7 nguồn ngắt, nên layout cuối và các số ở mục 1, 2 và 4 không bị ảnh hưởng.

**Kiểm chứng.**

| Mức | Kết quả | Nguồn |
| --- | --- | --- |
| RTL | Kết quả `fw-soc`, `sim-boot` với `EXTRA=1` | `report/core.md` mục X.11 |
| Mức cổng, toàn bộ | GLS zero delay trên netlist `EXTRA=1`: 79/79 PASS (gồm riscv-tests, firmware, `soc_fw_rv32im`) | `xb/gls_extra_on_79.txt` |
| Mức cổng, 3 test riêng | `ipc_fifo` 247 chu kỳ, `pmu` 370 chu kỳ, `sha256` 1 667 chu kỳ, cả 3 PASS | `xb/gls_extra_on_saif3.txt` |
| Netlist so với RTL | Conformal LEC RTL `main` (có `fbf81ab`, `EXTRA=1`) với netlist `out_soc_extra_on`: 5 193 Equivalent (71 PO, 5 114 DFF, 8 BBOX), 0 Non-equivalent, 119 Abort (`u_core` 69, `u_apb` 50). `sha256_apb`, `ipc_fifo_apb`, `pmu_apb` không có điểm Non-equivalent hay Abort | `xb/lec_extra_on/` |

- Theo reflog của `~/extra_eval`, các netlist này tổng hợp từ `d7044c2` (nhánh `extra-features`, `xb/README.md`). LEC cho thấy netlist `out_soc_extra_on` tương đương RTL đã freeze khi `EXTRA=1`, trừ 119 điểm Abort. Vì vậy GLS 79/79 và các số công suất bên dưới áp dụng cho RTL đã freeze.
- Abort ở bộ nhân chia và `u_apb` cũng có ở LEC V2-12 một lõi (mục 10.6 của `docs/implementation/timing_results.md`). Bản tắt `out_soc_extra_off` chưa chạy LEC.

**Diện tích (Genus `soc_top`, gồm macro).** Lấy dòng `soc_top` trong `area.rpt` của từng `syn/out_*` (`xb/genus_area_runs.txt`). Phần trăm so với bản tắt cùng chu kỳ và cùng số lõi (tính).

| Cấu hình | Thư mục `syn/` | Diện tích (µm²) | So với bản tắt |
| --- | --- | ---: | ---: |
| 1 lõi, 4,8 ns, tắt | `out_soc_extra_off` | 135 121 | |
| 1 lõi, 4,8 ns, bật cả 3 | `out_soc_extra_on` | 146 982 | +11 862 (+8,8%) |
| 1 lõi, 4,8 ns, chỉ `ipc_fifo_apb` | `out_only_IPC_FIFO_p4.8` | 136 005 | +884 (+0,7%) |
| 1 lõi, 4,8 ns, chỉ `sha256_apb` | `out_only_SHA256_p4.8` | 145 084 | +9 963 (+7,4%) |
| 1 lõi, 4,8 ns, chỉ `pmu_apb` | `out_only_PMU_p4.8` | 134 877 | −244 (−0,2%) |
| 1 lõi, 6,667 ns, tắt | `out_off_6667` | 128 419 | |
| 1 lõi, 6,667 ns, bật cả 3 | `out_on_6667` | 140 364 | +11 945 (+9,3%) |
| 2 lõi (`CORE1=1`), 6,667 ns, tắt | `out_c1_off_6667` | 171 604 | |
| 2 lõi, 6,667 ns, bật cả 3 | `out_c1_on_6667` | 184 227 | +12 623 (+7,4%) |
| 2 lõi, 6,667 ns, chỉ IPC và PMU | `out_c1_ipcpmu_6667` | 174 116 | +2 513 (+1,5%) |

- Trong bản bật 4,8 ns, riêng 3 khối là `sha256_apb` 9 761, `ipc_fifo_apb` 1 446, `pmu_apb` 351 µm², cộng 11 557 µm² (tính). Phần còn lại của mức tăng, 305 µm² (tính), nằm ngoài 3 khối.
- `out_repeat_on` (chạy lại bản bật) ra đúng 146 982,435 µm² như `out_soc_extra_on`, nên cùng đầu vào thì Genus cho cùng kết quả.
- Bản chỉ PMU nhỏ hơn bản tắt 244 µm², dù riêng `pmu_apb` chiếm 348 µm². Khi RTL đổi, Genus tối ưu phần còn lại của `soc_top` khác đi, nên chênh lệch cỡ vài trăm µm² không tách được cho riêng một khối. Cộng phần tăng của 3 bản chỉ một khối được 10 603 µm² (tính), ít hơn 11 862 µm² của bản bật cả 3.
- Với 2 lõi, phần tăng tuyệt đối gần như bản 1 lõi nhưng phần trăm thấp hơn vì nền lớn hơn. `out_c1_ipcpmu_6667` không có trong log hàng đợi, nên không rõ commit (`xb/README.md`).
- Các số này khớp bảng ở `spec/periph.md` mục 16.1 sau khi làm tròn.

**Flop, timing (Genus `soc_top`, 1 lõi).** Tóm tắt Genus trong `xb/genus_gls_power_runs.txt` có số flop, ICG và WNS.

| Cấu hình, 4,8 ns | Flop | ICG | WNS (ps) |
| --- | ---: | ---: | ---: |
| Tắt (`soc_extra_off`) | 4 276 | 142 | 0,0 |
| Bật cả 3 (`soc_extra_on`, chạy lại `repeat_on` ra cùng số) | 5 303 | 156 | 0,0 |
| Chỉ `ipc_fifo_apb` | 4 453 (+177) | 149 | 0,0 |
| Chỉ `sha256_apb` | 5 092 (+816) | 147 | 0,0 |
| Chỉ `pmu_apb` | 4 314 (+38) | 144 | 0,0 |
| Bật cả 3, `SHA_ROUND_CYCLES=2` (`on_rc2`) | 5 336 | 157 | 0,0 |

- Bật cả 3 thêm 1 027 flop (+24,0%, tính). Riêng từng khối cộng lại là 1 031 flop (tính). `sha256_apb` chiếm phần lớn.
- `on_rc2` hơn bản thường 33 flop, khớp với `t1_q` 32 bit và `ph_q` 1 bit (`rtl/periph/sha256_apb.v`).
- Ở 6,667 ns cả hai bản đều đạt: off WNS 0,1 ps, on WNS 0,1 ps.

Quét chu kỳ Genus, WNS (ps):

| Chu kỳ (ns) | 1 lõi, tắt | 1 lõi, bật | 2 lõi (`CORE1=1`), tắt | 2 lõi, bật |
| --- | ---: | ---: | ---: | ---: |
| 4,4 | −444,4 | −588,1 | −1 035,7 | −931,3 |
| 4,5 | −356,5 | −307,7 | | |
| 4,6 | −168,0 | −224,2 | −878,4 | −791,0 |
| 4,7 | −69,1 | −126,2 | | |
| 4,8 | 0,0 | 0,0 | −826,7 | −533,5 |
| 6,667 | 0,1 | 0,1 | 0,0 | 0,1 |

- Với 1 lõi, cả hai bản đạt 4,8 ns. Dưới 4,8 ns bản bật lúc tệ hơn, lúc tốt hơn (4,5 ns), nên chênh lệch nằm trong mức dao động giữa các lần chạy Genus. Với 2 lõi, bản bật còn tốt hơn ở cả 3 điểm.
- Ở 4,4 ns, `SHA_ROUND_CYCLES=2` (`e1rc2_p4.4`) cho −595,1 ps, không tốt hơn bản 1 chu kỳ (−588,1 ps). Cắt đôi đường `T1` của SHA không cải thiện WNS, nên `sha256_apb` không nằm trên đường găng.
- 2 lõi ở 6,667 ns: off 6 589 flop, on 7 616 flop.
- Bỏ các lần chạy `_hvt` vì `hvt_cells=0`, không hợp lệ (`xb/README.md`).

Nguồn: `xb/genus_gls_power_runs.txt`.

**Công suất toàn SoC (Genus, góc slow, 10 ns, SAIF từ GLS).** CoreMark và Dhrystone không dùng 3 khối, nên phần tăng là chi phí của 3 khối khi nghỉ.

| Benchmark | Bản | Chu kỳ | Leakage (mW) | Total (mW) | Năng lượng (µJ) |
| --- | --- | ---: | ---: | ---: | ---: |
| CoreMark rv32im | Tắt | 1 121 245 | 0,0199 | 0,5539 | 6,2108 |
| CoreMark rv32im | Bật | 1 121 256 | 0,0201 | 0,5611 | 6,2918 |
| Dhrystone rv32im | Tắt | 387 778 | 0,0207 | 0,4874 | 1,8900 |
| Dhrystone rv32im | Bật | 387 789 | 0,0210 | 0,4960 | 1,9233 |

- CoreMark tăng 0,0072 mW (+1,3%, tính), Dhrystone tăng 0,0086 mW (+1,8%, tính). Năng lượng tăng +1,3% và +1,8% (tính).
- Bản bật chạy thêm 11 chu kỳ ở cả hai benchmark. Nguyên nhân là boot ROM, không phải 3 khối. Kiểm ngày 11/12 bằng `make bench-soc` trên RTL `main` (`bbb72c7`) ở máy nhà, `EXTRA=0` và `EXTRA=1`. Hex của CoreMark và Dhrystone giống hệt nhau giữa hai bản. Cả 6 lần chạy đều PASS và bản bật hơn đúng 11 chu kỳ, 8 lệnh:

| Chạy trên RTL | Chu kỳ, tắt | Chu kỳ, bật | instret, tắt | instret, bật |
| --- | ---: | ---: | ---: | ---: |
| `coremark_rv32im` M1W1 | 1 121 246 | 1 121 257 | 1 009 597 | 1 009 605 |
| `dhrystone_rv32im` M1W1 | 387 779 | 387 790 | 313 352 | 313 360 |
| `coremark_rv32i` M0W1 | 2 569 548 | 2 569 559 | 2 320 433 | 2 320 441 |
| `dhrystone_rv32i` M0W1 | 388 467 | 388 478 | 332 409 | 332 417 |
| `accel_bench_rv32im` M1W1 | 184 611 | 184 622 | 130 184 | 130 192 |
| `accel_bench_rv32i` M0W1 | 668 892 | 668 903 | 597 182 | 597 190 |

- Đếm lệnh trong ROM (disassemble hai ROM). Với strap 0, `boot.S` nhảy tới `run_imem` và chạy 1 lệnh (`li t0, 0`) rồi vào `handoff`. `boot_sec.S` nhảy tới `boot_imem` và chạy 9 lệnh: `li s8`, `li s0`, `lw` word đầu IMEM, `lui` và `addi` nạp `SECB_MAGIC`, `bne` tới `boot_go` (không có magic), `beqz s0` tới `boot_jump`, `mv t0, s8`, `j handoff`. Vậy thêm 8 lệnh và 3 lần nhảy. Mỗi lần nhảy quyết định ở EX bị phạt 1 chu kỳ (`spec/core.md` mục 4.4), BTB chưa có các nhánh này. Tổng 8 + 3 = 11 chu kỳ, khớp mô phỏng.
- Trên RTL, bản tắt CoreMark rv32im là 1 121 246 chu kỳ, GLS là 1 121 245. Dhrystone: RTL 387 779, GLS 387 778. GLS ít hơn RTL 1 chu kỳ ở cả hai bản, nên chênh lệch 11 chu kỳ giống nhau ở hai mức.
- Nguồn: `xb/genus_gls_power_runs.txt`, mục `POWER .../out_pwr_e0` và `out_pwr_e1`. Đây là số trước layout, không so trực tiếp với số sau layout ở mục 1.

Ba test của khối mở rộng, trên netlist bật (`xb/power_extra_on_tests.md`):

| Test | Chu kỳ | Leakage | Internal | Switching | Total (mW) | Năng lượng (µJ) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `sha256` | 1 667 | 0,0188 | 0,4047 | 0,1183 | 0,5418 | 0,0090 |
| `ipc_fifo` | 247 | 0,0173 | 0,2830 | 0,0785 | 0,3788 | 0,0009 |
| `pmu` | 370 | 0,0172 | 0,2750 | 0,0755 | 0,3678 | 0,0014 |

**Công suất riêng từng khối** (report Genus theo hierarchy của 3 test trên, đổi từ W sang mW, `xb/block_power_hier.txt`):

| Khối | Số cell | Đang dùng (mW) | Nghỉ (mW) |
| --- | ---: | ---: | --- |
| `sha256_apb` | 3 274 | 0,0848 (test `sha256`) | 0,0032 (test `ipc_fifo`). Test `pmu` có dùng SHA: 0,0100 |
| `ipc_fifo_apb` | 382 | 0,0052 (test `ipc_fifo`) | 0,0028 (test `sha256`). Test `pmu` có dùng FIFO: 0,0033 |
| `pmu_apb` | 123 | 0,0018 (test `pmu`) | 0,0014 (test `sha256`), 0,0012 (test `ipc_fifo`) |

- Khi nghỉ, 3 khối cộng lại khoảng 0,007 mW (0,0032 + 0,0028 + 0,0012 đến 0,0014, tính), xấp xỉ mức tăng 0,0072 mW khi chạy CoreMark.
- Chỉ `sha256_apb` tốn đáng kể khi đang dùng, khoảng 0,085 mW. Trong đó internal 0,0746 mW, switching 0,0101 mW, leakage 0,0002 mW.
- Trong test `pmu`, `sha256_apb` tốn 0,0100 mW, cao hơn 0,0032 mW lúc nghỉ trong test `ipc_fifo`. Nguyên nhân: `fw/tests/soc/pmu.S` có dùng SHA ở bước 3. Test ghi `CTRL.INIT` (nạp IV vào 8 thanh ghi 32 bit `a..h` trong 8 chu kỳ), tắt `EN_SHA256` rồi thử 2 truy cập để nhận `PSLVERR`, bật lại và đọc `DIGEST` 8 lần. Mỗi lần nạp IV hoặc đọc `DIGEST` dịch cả 8 thanh ghi (`work_sh_en` trong `rtl/periph/sha256_apb.v`). Test `ipc_fifo` không truy cập `0x2000_B000`. Report hierarchy khớp với điều này: switching của `sha256_apb` là 1,08e-06 W trong test `pmu` so với 8,83e-08 W trong test `ipc_fifo` (`xb/block_power_hier.txt`). Vậy 0,0100 mW là mức của SHA khi hoạt động nhẹ (không băm khối nào) trong test dài 370 chu kỳ, không phải mức nghỉ.
- Tương tự, `pmu.S` dùng IPC FIFO ở bước 2 (đẩy 1 word, tắt và bật lại, đọc ra), nên 0,0033 mW của `ipc_fifo_apb` trong test `pmu` cũng không phải mức nghỉ.
- Cột % trong report Genus (10,25%, 1,20%, 0,39%) là % số cell trong `soc_top`, không phải % công suất.

## 4. Các tối ưu đã làm và hiệu quả đo được

| Tối ưu | Trước | Sau | Mức cải thiện | Nguồn |
| --- | --- | --- | --- | --- |
| Clock gating, diện tích (Genus 9 ns) | CG=0: 66 337 µm² | CG=1: 60 188 µm² | −9,3% | `docs/implementation/timing_results.md` mục 5 |
| Clock gating, công suất (Genus, activity mặc định) | 2,062 mW | 0,817 mW | −60,4% | `docs/implementation/timing_results.md` mục 5 |
| BTB 8 entry, CoreMark rv32im trên `soc_top` | CPI 1,158, 2,755 CoreMark/MHz | CPI 1,076, 2,967 CoreMark/MHz | CPI −7,1% (tính), hiệu năng +7,7% | `docs/design/branch_prediction.md` mục 3 |
| BTB 8 entry, Dhrystone rv32im trên `soc_top` | CPI 1,286, 0,800 DMIPS/MHz | CPI 1,201, 0,857 DMIPS/MHz | CPI −6,6% (tính), hiệu năng +7,1% | `docs/design/branch_prediction.md` mục 3 |
| Chu kỳ tổng hợp 9 ns thay cho 10 ns (Tempus 10 ns, trước layout) | Netlist 10 ns: setup −0,009 ns | Netlist 9 ns: setup +0,978 ns, sau layout vẫn +0,977 ns | Có biên khoảng 1 ns, cell chuẩn chỉ tăng 0,95% | `docs/implementation/timing_results.md` mục 4, 5 và 6 |
| Cỡ lõi (PD-07, 9 ns) | 412 × 413,8 µm: mật độ 67,1%, setup −0,062 ns | 420 × 420,7 µm: 63,7%, −0,043 ns. 430 × 429,2 µm: 59,5%, −0,039 ns | Setup chỉ tốt lên 23 ps từ 412 đến 430. Giữ 420 | `docs/implementation/place_and_route.md` mục 7 |
| Accelerator, nhân ma trận 16 × 16, rv32i | Phần mềm 505 265 chu kỳ | Poll 21 855 chu kỳ | 23,12 lần | `docs/evaluation/benchmarks.md` (RTL chốt) |
| Accelerator, nhân ma trận 16 × 16, rv32im | Phần mềm 35 218 chu kỳ | Poll 21 896 chu kỳ | 1,61 lần | `docs/evaluation/benchmarks.md` (RTL chốt) |

Ghi chú:
- Số BTB đo ngày 26/10 (GCC 13.2). Chi phí BTB khoảng 4 313 µm² (+15% core có RV32M, Nangate45, flow nhà) (`docs/design/branch_prediction.md` mục 4).
- CPI 1,076 của BTB đo bằng GCC 13.2 trước khi chốt RTL. Số chính thức 1,094 đo ngày 12/11 bằng GCC 16.1 trên RTL chốt (`docs/evaluation/benchmarks.md`). Hai lần đo khác trình biên dịch nên không so trực tiếp.
- Trong GPDK45 chưa đo riêng diện tích BTB. Ước lượng phần flop khoảng 480 flop × 5,472 đến 6,156 µm² ≈ 2 600 đến 3 000 µm² (tính).
- Phép so clock gating dùng activity mặc định và chưa có cây clock thật. Sau CTS clock gating còn tiết kiệm thêm phần cây clock phía sau ICG (`docs/implementation/timing_results.md` mục 5).
- Với rv32im, khoảng 95% thời gian của mỗi khối accelerator là chuyển dữ liệu qua APB, nên speedup thấp (`docs/evaluation/benchmarks.md` mục Speedup accelerator).

## 5. So sánh với thiết kế tương tự

Rút gọn từ `docs/evaluation/core_comparison.md` mục 2 và 3. Chỉ PicoRV32 chạy cùng flow Genus và cùng thư viện. Số Ibex và SERV là số công bố từ flow khác, nên chỉ so gần đúng.

| Lõi | ISA | kGE | CoreMark/MHz | DMIPS/MHz | CoreMark/MHz / kGE | Nguồn số |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| **`rv32_core`** | RV32IM | **29,46** | **3,22** | **0,93** | **0,109** | Genus cùng flow, đo trên `tb_core` |
| PicoRV32 IM | RV32IM | 28,78 | - | 0,516 | - | Genus cùng flow, DMIPS từ README |
| Ibex small | RV32IMC | 26,60 | 2,47 | - | 0,093 | Số công bố |
| Ibex maxperf | RV32IMC | 32,48 | 3,13 | - | 0,096 | Số công bố |
| SERV | RV32I | 2,1 | - | - | - | Số công bố, CPI khoảng 32 đến 64 |

Nhận xét:
- So với PicoRV32 IM (so trực tiếp được): diện tích lớn hơn 2,4% nhưng DMIPS/MHz cao hơn khoảng 1,7 lần, nhờ CPI khoảng 1,1 so với khoảng 4.
- So với Ibex: CoreMark/MHz ngang Ibex maxperf (3,22 so với 3,13), diện tích nằm giữa small và maxperf. Hiệu năng trên diện tích nhỉnh hơn một chút (0,109 so với 0,093 đến 0,104).
- SERV nhỏ hơn khoảng 14 lần nhưng chậm hơn khoảng 30 đến 60 lần ở cùng tần số. SERV hợp với điều khiển đơn giản, không hợp tính toán.
- Ibex dùng register file latch và có lệnh C, nên một phần chênh diện tích đến từ cách làm register file. Chi tiết và giới hạn ở `docs/evaluation/core_comparison.md` mục 4 và 5.

## 6. Đánh giá chung

Điểm mạnh:
- Hiệu năng trên mỗi MHz cao cho lõi 3 tầng: CPI 1,094, 3,210 CoreMark/MHz, ngang Ibex maxperf và gấp khoảng 1,7 lần PicoRV32 IM về DMIPS/MHz (mục 5).
- Sign-off sạch ở mọi mục đề bài yêu cầu: 0 vi phạm timing ở 4 view, LEC-05 0 Non-equivalent, GLS có SDF 71/71 ở hai góc, DRC 0, antenna 0 (mục 2).
- Biên điện tốt: IR drop lớn nhất 1,69 mV, khoảng 4% ngưỡng 45 mV (tính từ `docs/implementation/ir_drop.md` mục 7).
- Clock gating gate được 95,4% flop, giảm 9,3% diện tích và 60,4% công suất Genus (`docs/implementation/timing_results.md` mục 5).
- Làm đủ các điểm cộng nhóm chọn: RV32IM, ngắt, BTB, SPI, PWM, I2C, DMA, accelerator dùng ngắt (mục 3).

Điểm yếu:
- F_max sau layout chỉ khoảng 110,8 MHz, dư khoảng 10% so với signoff 100 MHz. Đường găng là IMEM → so sánh nhánh → `if_pc_q` và IMEM → bộ nhân (`docs/implementation/timing_results.md` mục 4 và 6). Số khoảng 200 MHz sau tổng hợp đo trên một netlist khác (tổng hợp riêng ở 5 ns, clock lý tưởng, chưa có dây, macro `.lib` typical), nên không dùng hai số này để tính mức suy giảm do layout (`docs/evaluation/ppa_results.md` mục 3).
- Lõi tốn diện tích ở flop: 2163 flop chiếm 44% diện tích lõi, riêng register file khoảng 6 kGE (`docs/evaluation/core_comparison.md` mục 4). Phần lớn diện tích register file nằm ở 2 bộ mux đọc 32:1, không chỉ ở flop.
- Accelerator chỉ nhanh hơn phần mềm rv32im 1,61 lần, vì khoảng 95% thời gian là chuyển dữ liệu qua APB (`docs/evaluation/benchmarks.md` mục Speedup accelerator).
- Công suất sau layout bằng 1,90 đến 2,02 lần trước layout. Phần tăng chủ yếu ở logic tổ hợp (56 đến 75%), cây clock chiếm 24 đến 41%. Cây clock tốn khoảng 0,17 mW, 18 đến 28% tổng (`docs/implementation/power_results.md` mục 9.1). Skew cây clock góc slow 0,131 ns, vượt mục tiêu 0,080 ns (`docs/implementation/place_and_route.md` mục 8).
- Macro không có chân ghi byte, nên mỗi SB/SH tốn thêm 1 chu kỳ. Dhrystone chậm 4,9% vì lý do này (`docs/evaluation/benchmarks.md` mục Giải thích chênh lệch).

## 7. Giới hạn của phép đo

- **Công suất có góc slow 0,580 đến 0,965 mW và góc fast 0,879 đến 1,452 mW** (RC typical, `docs/evaluation/ppa_results.md`). Chưa có góc typical vì PDK không có thư viện typical cho cell chuẩn (`docs/implementation/power_results.md` mục 1 và 9).
- **PWR-02 chạy trên `route_eco`, không phải `route_trim`.** SPEF của layout cuối chỉ đổi tổng điện dung ở 2 trên 27 329 net (nhiều nhất 0,049%), nên nhóm không chạy lại (`docs/implementation/place_and_route.md` mục 8).
- **Công suất SRAM có thể thấp hơn thực tế.** Phần động của cả 8 macro chỉ 0,017 đến 0,021 mW, khoảng 0,2 pJ mỗi chu kỳ, dù IMEM được đọc gần như mỗi chu kỳ. Số này lấy từ `sram_2k_macro.lib` của môn, nhóm không kiểm được (`docs/implementation/power_results.md` mục 9.1).
- **Phân tách công suất theo nhóm giữa hai tool chỉ là ước lượng.** Genus chia `register`, `logic`, `clock`, `bbox`, Innovus chia `Sequential`, `Combinational`, `Clock`, `Macro`. Hai cách chia không trùng hẳn (`docs/implementation/power_results.md` mục 9.1).
- **IR drop chỉ phân tích VDD tĩnh.** VSS chỉ kiểm connectivity, sạch sau PD-08 (`docs/implementation/ir_drop.md` mục 7). Pad là giả định (12 điểm trên vòng ring) (`docs/implementation/ir_drop.md` mục 8).
- **Không làm EM**, vì đề bài yêu cầu sign-off "lỗi điện" và không ghi EM (`docs/implementation/ir_drop.md` mục 7). Voltus có mục `CURRENT DENSITY ANALYSIS` nhưng không tính J/Jmax (`docs/implementation/ir_drop.md` mục 8).
- **Không có LVS**, vì macro `sram_2k_macro` không có GDS và CDL. Thầy xác nhận không cần ngày 22/10 (`docs/design/sram_macro_flow.md` mục 3.7, `docs/implementation/place_and_route.md` mục 8).
- **Công suất động theo toggle rate:** Innovus trên `route_trim` cho 1,182 mW ở hoạt độ 0,1 và 2,567 mW ở hoạt độ 0,5 (`docs/implementation/ir_drop.md` mục 7). Số cũ 1,975 mW ở hoạt độ 0,1 là của `route_eco`, không khớp dòng tải nên không dùng. Ngoài ra có 8 testcase theo SAIF thật trước và sau layout (`docs/implementation/power_results.md` mục 5 và 9). Số theo testcase phản ánh hoạt động thật của SoC, còn hoạt độ 0,5 chỉ là kịch bản xấu.
- GLS có SDF không kiểm recovery/removal của chân reset và không có timing ở macro. Hai phần này do STA kiểm (`docs/implementation/gate_level_simulation.md` mục 9.4).
- CoreMark chỉ chạy 3 vòng nên chưa phải điểm CoreMark chính thức (`docs/evaluation/benchmarks.md` mục Giới hạn đo).

## 8. Hướng phát triển

Lợi ích dưới đây là dự kiến, chưa đo.

| Hướng | Lợi ích dự kiến |
| --- | --- |
| Register file dùng latch hoặc SRAM | Tính từ `slow_vdd1v0_basiccells.lib` (đọc trên server 26/11): DFFRHQX1 (flop có reset, đang dùng) 6,156 µm², DFFHQX1 (không reset) 5,472 µm², TLATX1 (latch) 5,472 µm². Latch không nhỏ hơn flop không reset. Đổi 992 bit sang latch hoặc bỏ reset chỉ tiết kiệm khoảng 0,684 × 992 ≈ 679 µm², khoảng 0,66 kGE (2,2% lõi 30 226 µm², tính). Latch còn cần thêm thanh ghi đệm dữ liệu ghi và ICG nên lợi ít hơn. Cách rẻ nhất là bỏ reset của register file. Muốn giảm nhiều hơn cần register file SRAM 2 cổng đọc, PDK của môn không có. |
| Lệnh nén C | Dự kiến code nhỏ hơn, để trống thêm IMEM (CoreMark rv32i chỉ còn khoảng 1,1 KB, `docs/evaluation/benchmarks.md`). CoreMark/MHz dự kiến thay đổi ít. |
| Cache hoặc prefetch cho bộ nhớ có wait state | Dự kiến giữ CPI gần mức hiện tại (khoảng 1,1) khi dùng bộ nhớ chậm hơn SRAM trên chip. |
| Tối ưu cây clock và logic tổ hợp sau layout | Cây clock tốn khoảng 0,17 mW (18 đến 28% tổng) và logic tổ hợp chiếm phần lớn mức tăng sau layout (`docs/implementation/power_results.md` mục 9.1). Dự kiến giảm được phần tăng 1,90 đến 2,02 lần, đồng thời đưa skew về gần mục tiêu 0,080 ns. |
| Thêm góc fast và typical cho công suất | Đã có góc fast. Còn thiếu typical vì PDK không có .lib typical. |
| EM và phân tích VSS | Dự kiến hoàn thiện sign-off lỗi điện cho cả hai lưới nguồn. |
| Multi-Vt hoặc power gating | Dự kiến giảm leakage và công suất khi chờ. Leakage hiện chỉ khoảng 2 đến 3% tổng ở 100 MHz (`docs/evaluation/ppa_results.md` mục 1), nên lợi ích chủ yếu ở chế độ chờ. Khoảng 91% leakage là của macro SRAM (`docs/implementation/power_results.md` mục 9.1), nên multi-Vt cho cell chuẩn giúp ít, power gating SRAM giúp nhiều hơn. |
