# Kết quả STA của SoC

Bảng tóm tắt các lần chạy STA của `soc_top` (STA-01 đến STA-06). Chỉ ghi con số và đường dẫn tới report gốc trong `appendix/`. Giải thích SDC ở `docs/design/soc_top_integration.md` mục 4.7.

Số liệu ở trường (GPDK45, Genus, Tempus) là số chính thức cho report. Số liệu ở nhà (Nangate45, Yosys, OpenSTA) chỉ để xem xu hướng.

## Cách ghi

- Slack tính bằng ns. WNS là slack xấu nhất, TNS là tổng các slack âm.
- Setup và hold là nhóm `clk`. Recovery và removal là nhóm đường reset bất đồng bộ.
- Diện tích là cell chuẩn, chưa tính 8 macro SRAM (64 000 µm²), trừ khi ghi rõ.
- Mỗi lần chạy có giữ report một dòng, thêm ở cuối bảng.

## 1. Ở trường (chính thức)

Chung cho mọi dòng: Genus 21.10, Tempus 23.14, cell chuẩn corner slow 0,9 V 125 °C cho setup và recovery, fast cho hold và removal. `sram_2k_macro.lib` chỉ có corner typical nên đường qua macro hơi lạc quan. Chu kỳ 20 ns, BTB 8 entry. Các dòng 29/10 đến 31/10 có `ENABLE_DMA = 0`, chưa có SPI, PWM, I2C. Dòng 12/11 theo mặc định hiện tại của `soc_top`: DMA, SPI, PWM, I2C đều bật. Unconstrained bằng 0 ở mọi lần.

| Ngày | Netlist | Flop / ICG | Setup | Hold WNS (số đường) | Recovery | Removal | Diện tích | Report gốc |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 29/10 | Genus đầu tiên | 3574 / 112 | +2,179 | Chưa kiểm | Chưa kiểm | Chưa kiểm | 52 757 | `appendix/synth_soc/` |
| 30/10 | Giữ flop cho LEC | 3663 / 115 | +2,071 | -0,147 (1080) | -25,261 | +7,022 | 53 408 | `appendix/synth_soc_keepflop/`, `appendix/sta_soc/` |
| 31/10 | Mạng reset có buffer, cấm `CLKBUFX2`, giao cho PnR | 3663 / 115 | +2,392 | -0,147 (1081) | +18,292 | +0,006 | 53 889 | `appendix/synth_soc_reset/`, `appendix/sta_soc_reset/` |
| 12/11 | Có DMA, SPI, PWM, I2C (commit `eced27a`), giao cho PnR | 4079 / 137 | +0,529 | -0,143 (1241) | +18,281 | +0,028 | 58 843 | `appendix/synth_soc_i2c/`, `appendix/sta_soc_i2c/` |
| 14/11 | Netlist chính thức STA-04 (commit `e60437a`, bỏ bit hằng ở UART, SPI, I2C, core), Genus 9 ns, Tempus 10 ns, giao cho PnR | 4068 / 136 | +0,978 | -0,141 (1201) | +8,677 | +0,020 | 60 188 | `appendix/synth_soc_e60437a/`, `appendix/sta_soc_e60437a/` |
| 09/12 | V2-12 (commit `31de447`, RTL freeze), Genus và Tempus 6,667 ns, giao cho PnR V2-13 | 4276 / 142 | -0,036 | -0,144 (1169) | +5,188 | -0,041 | 64 419 | `appendix/synth_soc_v2_12/`, `appendix/sta_soc_v2_12_pre/c3/` |

Setup ở dòng 29/10 là số của Genus, các dòng sau là số của Tempus. Dòng 14/11 khác chu kỳ: Genus ở 9 ns, Tempus ở 10 ns (signoff, mục 5), nên recovery nhỏ hơn các dòng 20 ns. Dòng 09/12 ở 6,667 ns, Tempus 4 view (mục 10). Genus và Tempus chênh dưới 0,04 ns.

Ghi chú:
- Đường găng setup: từ CLK của macro IMEM qua bộ cộng ALU (so sánh nhánh) tới `u_core.if_pc_q_reg[31]`, đúng như dự đoán ở `docs/spec/core.md` mục 4.5.
- Mạng reset: Genus mặc định coi chân set/reset bất đồng bộ là ideal (`ideal_seq_async_pins`), nên ở lần 29/10 và 30/10 flop `u_rst_sync_q_reg` lái thẳng khoảng 3500 chân, recovery âm khoảng 25 ns. Từ 31/10, `soc.sdc` có `set_max_transition 0.5`, `set_max_fanout 32` và `synth_soc.tcl` đặt `ideal_seq_async_pins false`. Flop chỉ còn lái 7 cell đảo đầu cây buffer.
- Removal 31/10 chỉ dư 6 ps (chân `RN` của `u_imem.rom_sel_q_reg`). 12/11 dư 28 ps (chân `RN` của một flop tag trong BTB). Sau route thử 12/11 (PD-04, Tempus) dư 29 ps, xem `docs/implementation/place_and_route.md` mục 4. Layout thử u70 ngày 14/11 dư 33 ps (mục 6). Trên layout chính thức `_p9` (STA-05, 18/11 và 19/11) dư 23 ps sau route và 19 ps sau CTS ở cả 4 view (mục 6).
- 12/11: setup còn +0,529 ns (31/10 là +2,392), cùng đường găng IMEM → ALU → `if_pc_q_reg[31]`. Ở 20 ns Genus chỉ tối ưu tới khi đạt, nên số này không cho biết F_max. F_max phải quét lại (mục 4) sau RTL freeze. Sau route thử 12/11 ở 20 ns, setup chỉ còn +0,007 ns (Tempus) và −0,027 ns (Innovus), nên STA-04 tổng hợp ở chu kỳ chặt hơn để layout còn biên.
- 12/11: 3881/4079 flop (95,2%) qua clock gating. Genus báo 0 vi phạm max_transition, max_capacitance, max_fanout, 0 assign, 0 `CLKBUFX2`.
- Hold vi phạm ở chân `CEN` của macro IMEM và các cặp flop nối thẳng, vì trước CTS clock còn lý tưởng. Innovus sửa bằng `optDesign -postCTS -hold`.
- Giữ flop (như `synth_core.tcl`, D-042) thêm 89 flop, diện tích +0,56%.
- Tempus báo 242 endpoint unconstrained, đều vô hại: chân `SE` của cell clock gating (nối cố định vì không có scan) và chân `RN` của 6 flop (2 flop `reset_sync` do false path `rst_n`, 4 flop hằng được giữ lại). Mỗi chân đếm 2 lần (view setup và hold). Ngày 12/11 là 298 = 274 chân `SE` (137 ICG) và 24 chân `RN` (12 flop), cùng hai loại trên.
- Genus lint chỉ báo false path từ `rst_n` "no effect", vì Genus không tính đường vào chân reset bất đồng bộ. Exception vẫn có tác dụng trong Tempus.

## 2. Ở nhà (chỉ xem xu hướng)

OpenSTA 3.1 với Nangate45 typical, netlist Yosys (`make sta-soc-nangate`), macro SRAM là hộp đen nên đường qua macro không được tính. Chu kỳ 20 ns.

| Ngày | Netlist | Setup | Hold | Recovery | Removal | Diện tích |
| --- | --- | --- | --- | --- | --- | --- |
| 26/10 | Kiểm `soc.sdc` (STA-01) | +14,994 | +0,004 | +4,909 | -2,561 | 51 955 |
| 29/10 | BTB 8 entry | +14,994 | +0,004 | +2,279 | -2,983 | 56 719 |
| 07/11 | Có SPI, PWM | +14,925 | +0,004 | +1,517 | -3,105 | 58 648 |
| 07/11 | Có SPI, PWM, DMA bật mặc định | +14,880 | +0,004 | +0,529 | -3,264 | 60 426 |
| 10/11 | Có SPI, PWM, DMA, I2C (4 chân mới) | +14,897 | +0,004 | +0,157 | -3,324 | 61 561 |

Removal âm vì Yosys không buffer mạng reset (cùng nguyên nhân như mục 1). Setup tốt vì đường găng qua macro không được tính.

## 3. Tổng hợp từng khối trên Genus (STA-02, ở trường)

Chạy bằng `make synth-blocks` (`syn/scripts/synth_block.tcl`), clock gating bật, chu kỳ 20 ns. Lõi `rv32_core` dùng flow riêng của Nhân (`make synth-core`, `docs/implementation/core_synthesis.md`). Diện tích của `imem_port`, `sram_wrap` gồm cả macro.

| Ngày | Khối | Diện tích (µm²) | Flop | ICG | Setup WNS (ns) | Ghi chú |
| --- | --- | --- | --- | --- | --- | --- |
| 29/10 | `sys_bus` | 585,2 | 3 | 0 | +9,562 | |
| 29/10 | `apb_bridge` | 1 435,0 | 94 | 4 | +13,713 | |
| 29/10 | `dma_apb` | 2 318,8 | 191 | 7 | +9,524 | Bật mặc định trong `soc_top` từ 07/11 |
| 29/10 | `imem_port` | 33 649,8 | 38 | 1 | +10,044 | 4 macro, logic 1 649,8 |
| 29/10 | `sram_wrap` | 32 725,5 | 5 | 0 | +10,556 | 4 macro, logic 725,5 |
| 29/10 | `timer_apb` | 2 110,1 | 130 | 3 | +9,728 | |
| 29/10 | `uart_apb` | 2 165,9 | 223 | 28 | +9,321 | |
| 29/10 | `gpio_apb` | 1 293,1 | 128 | 2 | +9,968 | |
| 29/10 | `irqc_apb` | 105,0 | 6 | 1 | +10,125 | |
| 29/10 | `accel_apb` | 15 283,3 | 792 | 14 | +9,209 | |
| 29/10 | `sram_wrap1` | 8 298,6 | 3 | 0 | +10,556 | 1 macro, để luyện flow macro |
| 12/11 | `spi_apb` | 682,6 | 58 | 5 | +9,624 | RTL-13 |
| 12/11 | `pwm_apb` | 1 377,6 | 98 | 2 | +9,827 | RTL-13 |
| 12/11 | `i2c_apb` | 882,7 | 69 | 7 | +9,890 | RTL-14, sau khi đưa `localparam` ra ngoài `generate` |
| 14/11 | `uart_apb` | 2 169,6 | 223 | 28 | +9,320 | Commit `e60437a` (`tx_sh` 8 bit), Genus đọc được RTL mới |
| 14/11 | `spi_apb` | 619,4 | 50 | 5 | +9,890 | Commit `e60437a` (`ctrl_div` 8 bit, bớt 8 flop) |
| 14/11 | `i2c_apb` | 835,5 | 68 | 6 | +9,592 | Commit `e60437a` (`state` 3 bit, bớt 1 flop) |
| 01/12 | `sysctrl_apb` | 1 098,8 | 78 | 4 | +9,811 | V2-06 |
| 04/12 | `crc32_apb` | 1 202,5 | 32 | 1 | +9,951 | V2-22 |
| 04/12 | `spi_apb` | 541,0 | 42 | 5 | +9,673 | V2 với `ENABLE_IRQ = 0` mặc định của module. `clk_cnt` 8 bit (V2-07) bớt 8 flop so với 14/11 |
| 04/12 | `spi_apb_irq` | 579,7 | 44 | 6 | +9,628 | `spi_apb` với `ENABLE_IRQ = 1` như `soc_top` V2 (V2-22): thêm `DONE`, `IE` |
| 04/12 | `gpio_apb_irq` | 2 347,5 | 224 | 3 | +9,656 | `gpio_apb` với `ENABLE_IRQ = 1` như `soc_top` V2 (V2-22): thêm 96 flop (`irq_en`, `irq_st`, `in_s3` bắt sườn) |

Mọi khối đạt tiêu chí: 0 scan flop, 0 latch, 0 unconstrained, setup ≥ 0. Ba khối 12/11 có report trong `appendix/synth_blocks/<khối>/`. Ba dòng 14/11 có report trong `appendix/synth_blocks_e60437a/<khối>/` (chép về 19/11). So với 12/11, `spi_apb` bớt 63 µm² và `i2c_apb` bớt 47 µm² nhờ bỏ các bit hằng. Chạy lại 30/10 sau khi thêm driving cell cho cổng reset: số liệu không đổi, lint sạch. Report trong `appendix/synth_blocks/` là của lần này (trừ `sram_wrap1`). Các dòng 01/12 và 04/12 (V2) có report trong `appendix/synth_blocks_v2/<khối>/`. Hai mục `spi_apb_irq` và `gpio_apb_irq` của bảng khối trong `synth_block.tcl` chỉ đặt `ENABLE_IRQ = 1`, các mục `spi_apb`, `gpio_apb` giữ mặc định của module (cấu hình V1).

### So với PicoRV32 cùng flow Genus (EVA-02, 19/11)

`make synth-block B=picorv32`, `B=picorv32_I`, `B=picorv32_IM` trên server: lõi tham chiếu `ref/picorv32` (commit `ef203c2`, không sửa), ba cấu hình như `docs/yosys_compare.md`. Cùng Genus 21.1, `slow_vdd1v0`, 20 ns, có clock gating, giữ mọi flop, cấm scan flop như `rv32_core`. Cả ba: 0 scan flop, 0 latch, timing đạt. Report ở `appendix/synth_picorv32/<cấu hình>/`.

| Lõi | Cấu hình | Flop | ICG | Cell | Diện tích (µm²) | Công suất Genus (mW) | DMIPS/MHz |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `rv32_core` (28/10, `appendix/core_signoff/`) | IM, BTB 8 entry | 2163 | 58 | 9 974 | **30 226** | 0,219 | 0,88 (`docs/evaluation/benchmarks.md`) |
| PicoRV32 | mặc định | 1728 | 41 | 5 618 | 17 991 | 0,129 | - |
| PicoRV32 | I (barrel shifter, IRQ) | 1957 | 49 | 7 022 | 21 257 | 0,161 | - |
| PicoRV32 | IM (thêm nhân nhanh, chia) | 2295 | 54 | 10 009 | **29 529** | 0,188 | 0,516 (README PicoRV32, không đo lại) |

Kết luận:
- Cùng tính năng RV32IM, hai lõi gần bằng diện tích: `rv32_core` lớn hơn PicoRV32 IM khoảng 2,4%, dù có thêm BTB 8 entry và CSR M-mode đầy đủ hơn.
- Hiệu năng trên mỗi MHz của `rv32_core` cao hơn khoảng 1,7 lần (0,88 so với 0,516 DMIPS/MHz), nên hiệu năng trên diện tích cũng hơn khoảng 1,7 lần.
- Không so F_max bằng slack ở 20 ns: `rv32_core` dùng `core.sdc` có delay macro SRAM và Genus chỉ tối ưu tới khi vừa đạt (slack +0,32 ns), còn PicoRV32 dùng SDC chung của khối (24% và 20% chu kỳ, slack +6,6 đến +12,6 ns). Muốn so F_max phải quét chu kỳ cả hai với cùng kiểu ràng buộc chân.
- Công suất Genus dùng activity mặc định, chỉ để tham khảo. Số `rv32_core` là lần 28/10, trước khi bỏ bit hằng `wb_cause_q[4]` (14/11), sai khác không đáng kể.
- Đường găng PicoRV32 mặc định và I tới `reg_next_pc`, IM tới `pcpi_mul_rd` (bộ nhân nhanh).
- So sánh thêm với Ibex và SERV, quy về kGE: `docs/evaluation/core_comparison.md`.

## 4. Quét chu kỳ trên Genus (STA-03, ở trường)

`make synth-soc-sweep`. Đây là setup sau tổng hợp: chưa có delay dây, skew clock, macro dùng `.lib` typical. Report ở `appendix/synth_soc_sweep/p<chu kỳ>/`.

| Chu kỳ (ns) | Tần số (MHz) | WNS | Diện tích gồm macro (µm²) | Đường găng |
| --- | --- | --- | --- | --- |
| 20 | 50 | +2,179 ns | 116 757 | IMEM → ALU → `if_pc_q` |
| 18 | 56 | +0,632 ns | 116 738 | |
| 16 | 63 | +0,273 ns | 116 758 | |
| 14 | 71 | +0,027 ns | 116 877 | |
| 13 | 77 | +3,5 ps | 117 044 | |
| 12 | 83 | +1,9 ps | 117 164 | |
| 11 | 91 | +0,5 ps | 117 317 | |
| 10 | 100 | +6,3 ps | 117 293 | |
| 8 | 125 | +0,2 ps | 118 560 | IMEM → bộ nhân `u_muldiv` |
| 6 | 167 | +0,3 ps | 119 789 | IMEM → `if_pc_q` |
| 5 | 200 | 0 (0 đường vi phạm) | 124 406 | DMEM → `if_pc_q` |
| 4 | 250 | -0,693 ns | 130 738 | IMEM → `if_pc_q` |

Từ 20 tới 6 ns là netlist 29–30/10 (trước khi giữ flop). 5 và 4 ns là netlist cuối 31/10.

Kết luận:
- **F_max sau tổng hợp khoảng 200 MHz.** Đường găng luôn nằm trong lõi, từ macro qua so sánh nhánh tới `if_pc_q`.
- Diện tích tăng chậm tới 10 ns (+0,46%), rồi tăng nhanh: +5,5% ở 5 ns, +10,9% ở 4 ns. Tần số chốt ở STA-04 nên để dư nhiều so với 200 MHz.
- Quét lại trên RTL đầy đủ (đã hoàn thành 14/11), xem bảng dưới. Tempus ở chu kỳ chọn: mục 5.

### Quét lại 14/11 trên RTL đầy đủ

Netlist cùng RTL với dòng 12/11 ở mục 1 (DMA, SPI, PWM, I2C, BTB 8 entry). `make synth-soc-sweep PERIODS="10 9 5 4.5"`. Report ở `appendix/synth_soc_sweep_1411/`. Cả bốn chu kỳ có 0 lỗi trong log Genus, 0 vi phạm max_transition, max_capacitance, max_fanout.

| Chu kỳ (ns) | Tần số (MHz) | WNS | Flop / ICG | Cell chuẩn (µm²) | Gồm macro (µm²) | Đường găng |
| --- | --- | --- | --- | --- | --- | --- |
| 10 | 100 | +3,7 ps | 4079 / 137 | 59 624 | 123 624 | IMEM → `if_pc_q` |
| 9 | 111 | +0,7 ps | 4068 / 136 | 60 188 | 124 187 | `u_muldiv` → `wb_result_q` |
| 5 | 200 | 0 (0 đường vi phạm) | 4068 / 136 | 65 708 | 129 708 | IMEM → `if_pc_q` |
| 4,5 | 222 | -0,208 ns | 4068 / 136 | 70 722 | 134 722 | IMEM → chân `CEN` của macro IMEM |

Kết luận:
- **F_max sau tổng hợp vẫn khoảng 200 MHz** trên RTL đầy đủ, như lần 31/10.
- Cell chuẩn ở 9 ns tăng 0,95% so với 10 ns và 2,3% so với 58 843 µm² ở 20 ns (12/11).
- Từ 9 ns trở xuống Genus xóa thêm khoảng 10 flop có đầu vào hằng mà ở 10 ns còn giữ: số chân tuần tự nối hằng trong `post_syn_design_lint.rpt` giảm từ 12 xuống 2, số clock gating giảm 1. Chức năng không đổi, nhưng LEC trên netlist 9 ns phải chấp nhận các flop hằng đã bị xóa.

## 5. Chọn chu kỳ (STA-04, ở trường, chốt 100 MHz ngày 18/11)

**Chốt: tổng hợp và PnR ở 9 ns, signoff Tempus ở 10 ns (100 MHz).** Tempus sau layout `_p9` ở 10 ns dư setup 0,977 ns, hold, recovery, removal đều dương (mục 6). Netlist tổng hợp ở chu kỳ chặt hơn để layout còn biên khi có delay dây và skew clock. Ngày 14/11 chạy Tempus trước layout (clock lý tưởng) trên netlist của mục 4. Report ở `appendix/sta_soc_p9/`.

| Netlist | SDC | Setup WNS (số đường vi phạm) | Hold WNS (số đường) | Recovery | Removal |
| --- | --- | --- | --- | --- | --- |
| 9 ns | 9 ns | -0,022 (31) | -0,141 (1201) | +7,677 | +0,020 |
| 9 ns | 10 ns | **+0,978 (0)** | -0,141 (1201) | +8,677 | +0,020 |
| 10 ns | 10 ns | -0,009 (1) | -0,143 (1222) | +8,712 | +0,011 |

Ghi chú:
- Netlist 9 ns đem kiểm ở 10 ns dư gần 1 ns setup. Netlist 10 ns ở 10 ns đã âm 9 ps ngay trước PnR. Đường găng vẫn là IMEM → `if_pc_q`.
- Tempus bi quan hơn Genus khoảng 0,02 ns ở cùng chu kỳ, cùng mức chênh như mục 1.
- Hold không xấu đi khi siết chu kỳ: 1201 đường (mốc 12/11 là 1241). Đây là hold trước CTS, Innovus sửa sau CTS. Nhóm clock gating có 1 đường hold -0,006 ns, cũng do clock lý tưởng.
- `check_timing`: no_drive 76 như 12/11. Unconstrained 278 = 272 chân `SE` (136 ICG) và 6 chân `RN`, ít hơn 298 của 12/11 vì netlist 9 ns có ít flop hằng hơn (mục 4).
- Độ rộng xung của macro: `sram_2k_macro.lib` có `min_pulse_width` 0,45 ns, coverage báo 0 vi phạm PulseWidth, nên macro không chặn 9 ns.
- 14/11: Netlist chính thức trên RTL `e60437a` (Genus 9 ns) cho đúng các số trên: 4068 flop, 136 ICG, 0 DRV, Tempus 10 ns setup +0,978. Report Genus và Tempus giống hệt netlist p9, vì ở 9 ns Genus đã tự xóa các bit hằng mà RTL mới bỏ. Netlist ở `syn/out_soc/` trên server, đã giao cho PnR (`make pnr-soc TAG=_p9 CORE_W=420.0 CORE_H=420.7`), LEC-02 và GLS.
- 18/11: Tempus sau layout ở 10 ns trên `pnr/out_soc_p9` (sau ECO) đạt cả bốn loại kiểm (mục 6), chốt 100 MHz.
- Hệ quả cho UART: giữ nguyên RTL và boot ROM, nên ở 100 MHz baud mặc định là 230 400 (chốt 18/11, `docs/spec/soc_spec.md` mục 1).

### Có và không có clock gating (14/11, 9 ns)

Cùng RTL, cùng chu kỳ 9 ns, chỉ khác `CG`. CG=1 là netlist p9 của mục 4, CG=0 chạy riêng vào `syn/out_soc_cg0_p9` (không đụng `syn/out_soc`). Report CG=0 ở `appendix/synth_soc_cg0_p9/`. Cả hai lần: 0 lỗi Genus, 0 DRV, 4068 flop, 0 scan flop, 0 latch.

| Chỉ số | CG=0 | CG=1 | Chênh lệch |
| --- | --- | --- | --- |
| WNS | +1,6 ps | +0,7 ps | Cả hai đạt |
| Cell chuẩn (µm²) | 66 337 | 60 188 | **−9,3%** |
| Logic (µm²) | 39 730 | 32 687 | −7 043 |
| Flop (µm²) | 25 022 | 25 355 | +333 |
| ICG | 0 | 136 (884 µm²) | |
| Flop được gate | 0 | 3880/4068 (95,4%) | |

Công suất Genus (mW), activity mặc định:

| Nhóm | CG=0 | CG=1 | Chênh lệch |
| --- | --- | --- | --- |
| Flop | 1,400 | 0,361 | −74% |
| Logic | 0,617 | 0,345 | −44% |
| Clock (ICG) | 0 | 0,065 | |
| Macro | 0,045 | 0,045 | Không đổi |
| **Tổng** | **2,062** | **0,817** | **−60,4%** |

Ghi chú:
- Diện tích giảm vì flop có enable không cần mux hồi tiếp nữa: 136 ICG thay cho khoảng 3 900 mux.
- Phần giảm lớn nhất là công suất internal của flop (1,361 xuống 0,347 mW), vì flop không nhận clock khi giữ giá trị. Leakage gần như không đổi (0,011 mW).
- Trước CTS chưa có cây clock thật, nên công suất mạng clock chưa tính ở cả hai bản. Sau CTS clock gating còn tiết kiệm thêm phần cây clock phía sau ICG.
- Số công suất chỉ để so CG=0 và CG=1. Công suất theo testcase là PWR-01.
- Nếu chu kỳ chốt khác 9 ns thì chạy lại phép so này ở chu kỳ đó.

## 6. Sau layout (STA-05, ở trường)

**Trạng thái (26/11):** STA-05 xong trên layout `_p9`. Sau CTS và sau route, 4 view, 0 vi phạm, không cần ECO. Nếu PD-08 đổi layout thì chạy lại ở STA-06 (đã hoàn thành 26/11, dòng dưới).

**Trạng thái (26/11):** STA-06 xong. Layout cuối sau PD-08 (`DBS/route_trim.enc`), Tempus 4 view, 10 ns: setup +0,977, hold +0,020, recovery +7,434, removal +0,023 ns, 0 vi phạm. Report ở `appendix/sta_soc_p9_trim/`. Không chạy lại sau CTS vì PD-08 chỉ sửa lưới VSS sau route, cây clock không đổi. Removal +0,023 ns vẫn dương.

Tempus đọc netlist, SPEF của Innovus và SDC do Genus ghi (`syn/out_soc/soc_top_synth.sdc`). Corner RC typical, clock propagated.

| Ngày | Layout | Chu kỳ | Setup | Hold | Recovery | Removal | Report gốc |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 14/11 | `pnr/out_soc_u70`, lõi 420 × 420,7 µm (PD-07, netlist 12/11) | 20 ns | +0,190 | +0,014 | +17,817 | +0,033 | `appendix/sta_soc_u70/` |
| 18/11 | `pnr/out_soc_p9` sau ECO, lõi 420 × 420,7 µm, netlist chính thức `e60437a` (Genus 9 ns, PnR 9 ns) | **10 ns (signoff)** | **+0,977** | **+0,020** | **+7,434** | **+0,023** | `appendix/sta_soc_p9_post/sdc_10/`, `appendix/pnr_soc_p9/` |
| 18/11 | Như trên, đối chiếu ở chu kỳ PnR | 9 ns | -0,023 (5 đường) | +0,020 | +6,434 | +0,023 | `appendix/sta_soc_p9_post/sdc_9/` |
| 19/11 | `_p9` sau CTS (`DBS/cts.enc`), 4 view, SDC mới | 10 ns | +0,984 | +0,020 | +7,378 | +0,019 | `appendix/sta_soc_p9_sta05/cts_10_cross/` |
| 19/11 | `_p9` sau route (sau ECO), 4 view, SDC mới | **10 ns** | **+0,977** | **+0,020** | **+7,434** | **+0,023** | `appendix/sta_soc_p9_sta05/route_10_cross/` |
| 26/11 | `_p9` layout cuối sau PD-08 (`DBS/route_trim.enc`), 4 view | **10 ns** | **+0,977** | **+0,020** | **+7,434** | **+0,023** | `appendix/sta_soc_p9_trim/` |

Ghi chú:
- 18/11, layout `_p9`: Tempus 10 ns dùng `soc_10ns.sdc` (`soc.sdc` với chu kỳ 10 ns), 9 ns dùng SDC do Genus ghi. Ở 9 ns Tempus báo -0,023 ns, Innovus sau ECO báo -0,047 ns, cùng mức chênh như các lần trước. Setup sau layout ở 10 ns (+0,977) gần bằng trước layout (+0,978), nghĩa là delay dây và skew clock nằm gọn trong biên 1 ns. Coverage: 0 vi phạm hold trên 4351 điểm kiểm, unconstrained 278 và no_drive 76 như trước layout.
- 18/11, đường găng ở 10 ns: setup từ Q của macro IMEM bank 3 tới `u_muldiv.p_lo_q_reg[48]`, removal ở chân `RN` của `u_muldiv.p_hi_q_reg[33]`, hold ở `u_dma.cur_dst_reg[24]`. Vẫn có `SPEF-1152` ở `i2c_scl_i` như layout u70.
- 19/11, nhiều corner (STA-05): `make sta-soc VIEWS=cross` kiểm 4 view, setup và recovery ở slow và fast, hold và removal ở fast và slow. Server chỉ có `.lib` slow và fast cho cell chuẩn (không có typical), một corner RC (`rc_typ`), và `sram_2k_macro.lib` chỉ có corner typical. Đây là mức nhiều corner tối đa với PDK hiện có.
- 19/11, lần chạy đầu với 4 view báo hold -0,199 ns ở view `av_hold_slow`, 50 đường, đều từ chân vào: 32 `gpio_i` và 1 `uart_rx` vào flop đầu của bộ đồng bộ, 8 `spi_miso` vào `u_spi.rx_data`, 9 `i2c_sda_i` vào `u_i2c.rx_data` và `ack_in` (`appendix/sta_soc_p9_sta05/route_10_cross_before_fix/`). Ở corner slow cây clock dài hơn `input_delay -min` 0,3 ns. Đây là vi phạm giả: `gpio_i`, `uart_rx` bất đồng bộ, còn `spi_miso`, `i2c_sda_i` chỉ đổi sau sườn lấy mẫu ít nhất 1 chu kỳ clock. Sửa trong `soc.sdc` bằng false path (`docs/design/soc_top_integration.md` mục 4.7), không phải tổng hợp hay PnR lại. Sau khi sửa: 0 vi phạm ở cả 4 view. `check_timing` báo unconstrained 688 = 278 × 2 (4 view thay vì 2) + 33 chân D của flop đồng bộ × 4, no_drive 152 = 76 × 2.
- 19/11, F_max sau layout: Tempus trên SPEF sau route ở 9, 8,5 và 8 ns cho setup -0,023, -0,523, -1,023 ns (`appendix/sta_soc_p9_sta05/fmax_<chu kỳ>/`). Cùng một đường găng, chu kỳ nhỏ nhất 9,023 ns, **F_max sau layout khoảng 110,8 MHz** (corner slow, RC typical). Hold, recovery, removal đạt ở mọi chu kỳ đã thử. Signoff 100 MHz dư khoảng 10%.
- 19/11, sau CTS: netlist và SPEF xuất từ `pnr/run_soc_p9/DBS/cts.enc` (Innovus `saveNetlist`, `extractRC`, `rcOut`) vào `sta/run_soc/cts_p9/`. Setup sau CTS (+0,984) gần bằng sau route (+0,977), route và ECO gần như không làm tụt biên.
- 26/11, layout cuối (Nguyên chạy, hỗ trợ STA-06): netlist giống bản sau ECO. Report giống `route_10_cross` ngoài phần header. Còn lại chỉ có `max_fanout`.
- 14/11, layout u70: Đây là lần chạy thử, chưa phải layout chính thức. Số của Tempus lệch Innovus dưới 0,03 ns. Coverage: 0 vi phạm hold, unconstrained 298 như trước layout.
- Đường găng setup vẫn là IMEM → `if_pc_q_reg[31]`. Removal xấu nhất ở chân `RN` của `minstret_q_reg[38]` trong CSR.
- Tempus báo `SPEF-1152` ở net `i2c_scl_i`: net này trong SPEF thiếu kết nối so với netlist, Tempus nối phần thiếu bằng RC rất nhỏ. Chỉ ảnh hưởng đường vào I2C (đi qua bộ đồng bộ). Báo phía PnR kiểm lại pin của port này. Nguyên nhân có thể là port này không có tải: `i2c_apb` không đọc `scl_i` vì chưa có clock stretching (`rtl/periph/i2c_apb.v` dòng 213, `docs/design/soc_top_integration.md`), nên net chỉ có port mà không có chân cell nhận.
- Không chạy được trên `pnr/out_soc` (lõi 405 µm) vì `soc_top_pnr.v` đã bị xóa khi chạy lại ngày 13/11.

## 7. Quét lại 02/12 cho V2 (lõi 3 tầng, tag `v1-signoff`, Genus)

Chạy bằng `PERIODS="6.667 5.5 5" make synth-soc-sweep` trong một bản clone riêng của tag `v1-signoff` (RTL của V1, V2-08). Report ở `appendix/synth_soc_v2_sweep/p<chu kỳ>/`. Chu kỳ 5 ns phải chạy lại lần hai, vì lần đầu bị ngắt giữa chừng bởi Ctrl-C.

| Chu kỳ (ns) | Tần số (MHz) | WNS | Gồm macro (µm²) | Cell chuẩn (µm²) | Đường găng |
| --- | --- | --- | --- | --- | --- |
| 6,667 | 150 | +0,2 ps | 125 363 | 61 363 | macro IMEM → `u_muldiv.p_hi_q_reg[47]` |
| 5,5 | 182 | +0,2 ps | 126 807 | 62 807 | macro IMEM → `u_muldiv.p_hi_q_reg[38]` |
| 5 | 200 | 0,0 ps | 129 698 | 65 698 | macro IMEM → `if_pc_q_reg[12]` |

Cả ba: 8 macro, 0 scan flop, 0 latch, 4068 flop, 136 ICG.

- Cell chuẩn bằng diện tích gồm macro trừ 64 000 µm² (8 macro × 8 000 µm²).
- Từ 150 lên 182 MHz (tăng 21% tần số) diện tích cell chuẩn tăng 2,4%. Từ 182 lên 200 MHz (tăng 10%) tăng thêm 4,6%.
- Số 5 ns khớp lần quét 14/11 (65 708 µm², mục 4).
- Cả ba đường găng đều **bắt đầu từ chân `CLK` của macro IMEM**, đi qua `CLK→Q` 1,20 ns của macro (`docs/design/sram_macro_flow.md` mục 6), rồi vào bộ nhân hoặc bộ so sánh nhánh.
- Đây là kết quả tổng hợp, chưa có dây, skew và sửa hold. V1 mất 23 ps ở layout (mục 6).
- Layout V2-09 ở 5,5 ns, lõi 420 µm: không hội tụ. Mật độ lên 91% và WNS cứ quanh -0,5 ns trong tám vòng tối ưu, nên đã dừng. Lõi 450 µm ở 5,5 ns và lõi 420 µm ở 6,667 ns đang chạy, kết quả sẽ ghi sau khi xong.

## 8. So sánh lõi 3 tầng và lõi 5 tầng ở `soc_top` (03/12, V2-12)

Cùng một commit `52adfcc` (RTL giống `d65f301`), Genus ở góc slow, chạy bằng `scripts/server_v2_batch.sh` (`docs/server_0212.md` mục 10). Mỗi biến thể một clone riêng. Biến thể lõi 5 tầng: mặc định, `LOAD_FWD=0` (`RV5_LOAD_FWD_DEFAULT=0`) và `MEM_OVERLAP=1` (`CORE5_OVERLAP=1`). Đây là kết quả tổng hợp, chưa có dây, skew và sửa hold.

### 8.1 Diện tích (µm², gồm 8 macro)

| Biến thể | 6,667 ns | 5,5 ns | Flop | ICG |
| --- | --- | --- | --- | --- |
| Lõi 3 tầng | 127 616 | 129 314 | 4193 | 138 |
| Lõi 5 tầng | 139 634 | 140 662 | 5674 | 165 |
| Lõi 5 tầng, `LOAD_FWD=0` | 139 749 | 140 800 | 5674 | 165 |
| Lõi 5 tầng, `MEM_OVERLAP=1` | 139 797 | 140 807 | | |

Cell chuẩn bằng số trên trừ 64 000 µm² của 8 macro. Lõi 5 tầng lớn hơn lõi 3 tầng khoảng 12 000 µm² cell chuẩn (+18,9% ở 6,667 ns, +17,4% ở 5,5 ns) và nhiều hơn 1481 flop. Hai núm `LOAD_FWD` và `MEM_OVERLAP` không đổi diện tích đáng kể (dưới 0,3%).

### 8.2 WNS (ps) theo chu kỳ

Số dương hoặc bằng 0: đạt. Số âm: trượt.

| Biến thể | 6,667 | 5,5 | 5 | 4,5 | 4,2 | 4 | 3,8 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Lõi 3 tầng | +0,2 | 0,0 | 0,0 | -295,2 | -625,3 | | |
| Lõi 5 tầng | +0,4 | 0,0 | 0,0 | 0,0 | -306,1 | -549,0 | -710,2 |
| Lõi 5 tầng, `LOAD_FWD=0` | 0,0 | +0,4 | 0,0 | 0,0 | -285,3 | -437,6 | -677,1 |
| Lõi 5 tầng, `MEM_OVERLAP=1` | +0,1 | +0,1 | | | | | |

- Lõi 3 tầng có chu kỳ nhỏ nhất khoảng 4,80 ns (4,5 + 0,295 và 4,2 + 0,625), tức khoảng 208 MHz.
- Lõi 5 tầng đạt 4,5 ns và trượt từ 4,2 ns trở xuống. Chu kỳ nhỏ nhất (chu kỳ + độ trượt) ở ba điểm trượt là 4,51, 4,55 và 4,51 ns, khoảng **4,5 ns (222 MHz)**. Bản `LOAD_FWD=0`: 4,49, 4,44 và 4,48 ns, khoảng 4,47 ns.
- Chu kỳ nhỏ nhất gần như không đổi dù ép chu kỳ từ 4,2 xuống 3,8 ns, nghĩa là công cụ đã chạm một giới hạn.
- Diện tích lõi 5 tầng khi ép: 148 243 µm² ở 4 ns và 149 160 µm² ở 3,8 ns (140 662 µm² ở 5,5 ns, tăng khoảng 5 đến 6%), cho cùng chu kỳ nhỏ nhất.

### 8.3 Ngưỡng để lõi 5 tầng đáng chọn

Lõi 5 tầng chạy nhiều chu kỳ hơn lõi 3 tầng ở cùng chương trình (bench trên `soc_top`, `docs/v2_cpi_estimate.md`). Muốn thắng, F_max phải cao hơn đúng bằng tỉ lệ đó.

| Chương trình | Tỉ lệ chu kỳ (lõi 5 tầng / lõi 3 tầng) | Chu kỳ lõi 5 tầng phải đạt (lõi 3 tầng 4,80 ns) |
| --- | --- | --- |
| CoreMark rv32im | 1,178 | 4,07 ns trở xuống |
| Dhrystone rv32i | 1,239 | 3,87 ns trở xuống |

Sau layout lõi mất thêm khoảng 40 ps so với tổng hợp (lõi 3 tầng ở 150 MHz thiếu 38 ps, `docs/implementation/place_and_route.md` mục 9), nên cần để dư.

### 8.4 Kết luận

- Lõi 3 tầng: chu kỳ nhỏ nhất khoảng 4,81 ns (208 MHz). Đường găng bắt đầu từ `CLK` của macro IMEM và kết thúc ở `CEN` của chính macro đó.
- Lõi 5 tầng: khoảng 4,52 ns (221 MHz), `LOAD_FWD=0` khoảng 4,47 ns (224 MHz). Nhanh hơn lõi 3 tầng khoảng 1,06 và 1,08 lần.
- Cả 40 đường găng của lõi 5 tầng (cả hai biến thể) kết thúc ở `u_muldiv.p_hi_q` và `p_lo_q`. Đường đi: Q của macro, căn chỉnh byte của LSU, mux `rs1_fwd`, rồi `a_i` của `rv32_muldiv` trong cùng chu kỳ (`rtl/core5/rv32_core5.v` dòng 397, 402, 512, 1013). `LOAD_FWD=0` không gỡ được vì mux vẫn còn.
- Cần 1,18 lần (CoreMark) hoặc 1,24 lần (Dhrystone). Lõi 5 tầng đạt khoảng 1,06 đến 1,08 lần, nên **chậm hơn lõi 3 tầng khoảng 9% ở CoreMark và 14% ở Dhrystone**, và cell chuẩn lớn hơn khoảng 18%. Ở bước tổng hợp, lõi 5 tầng không đáng chọn.
- Trace CoreMark rv32im trên lõi 5 tầng (1 vòng, `+trace`): 9 546 lệnh `MUL`, 0 lệnh dùng kết quả load cách 1 hoặc 2 lệnh, 6 481 lệnh cách 3 lệnh. Nên cắt riêng đường load không tốn chu kỳ ở CoreMark. Chốt toán hạng cho mọi `MUL` (nhánh `muldiv-pipe`, e2ab430) tốn khoảng 2,6% chu kỳ, ngưỡng thắng khi đó là 3,97 ns.
- Cắt bộ nhân bằng false path (Nhân, 03/12, khối `core5`, `core.sdc`, b24e707): chu kỳ nhỏ nhất 4,81 ns (còn bộ nhân), 4,47 ns (đường tệ tiếp theo: lỗi bus, khôi phục RAS), 4,30 ns (tắt thêm RAS, đường tệ tiếp theo: load, so sánh nhánh, cập nhật BTB). Đây là số cấp khối, chưa so thẳng với 4,80 ns của `soc_top` (cùng bản có bộ nhân: khối 4,81, `soc_top` khoảng 4,5 ns). Độ lệch khối so với `soc_top` ngược chiều giữa hai lõi (lõi 3 tầng khối 4,66 và `soc_top` 4,80, lõi 5 tầng khối 4,81 và `soc_top` khoảng 4,50), nên không ngoại suy chung được.
- Chốt lõi (04/12, Nhân, `soc_top`, cùng flow `synth_soc.tcl`): lõi 3 tầng P ≈ 4,8 ns (4,6 ns trượt 207 ps, 4,4 ns trượt 359 ps), 135,4k µm², đường găng IMEM → `if_pc` và CEN của macro IMEM. Lõi 5 tầng `MUL_PIPE=1` P ≈ 4,12 ns (nhanh hơn khoảng 16%), 144,5k đến 145,7k µm² (+7%), chu kỳ CoreMark thêm 18 đến 21%. Hiệu năng lõi 3 tầng nhỉnh hơn khoảng 1 đến 4%, diện tích nhỏ hơn 7%. **Chốt lõi 3 tầng là lõi chính**, lõi 5 tầng là phần mở rộng.
- Chu kỳ lõi 5 tầng (`tb_core`, rv32im, CoreMark và Dhrystone, Nhân): RAS bật `MUL_PIPE=0` 1 160 547 và 384 059 (mốc). RAS tắt 1 176 189 (+1,35%) và 388 559 (+1,17%). RAS bật `MUL_PIPE=1` 1 188 735 (+2,43%) và 385 059 (+0,26%). RAS tắt `MUL_PIPE=1` 1 204 377 (+3,78%) và 389 559 (+1,43%).

### 8.5 Giới hạn

- Macro SRAM có `CLK→Q` 1,20 ns (`docs/design/sram_macro_flow.md` mục 6), chiếm 30% chu kỳ ở 4 ns.
- Chu kỳ nhỏ nhất ở bước tổng hợp chưa phải F_max sau layout.
- `MEM_OVERLAP=1` chỉ chạy tới 5,5 ns.

## 9. Thử uncertainty sau CTS và thư viện LVT (03/12, Phát)

Chạy trong clone riêng `~/rv32i-phat` (commit `1f52040`, RTL giống mục 8). Report ở `appendix/sta_soc_v2_unc/`, `appendix/synth_soc_v2_lvt/` và `appendix/synth_soc_v2_c3_p5p8/`.

### 9.1 Uncertainty chỉ còn jitter sau CTS (layout 150 MHz của V2-09)

Tempus 4 view (`VIEWS=cross`) trên `pnr/out_soc_v2_p6p667` (netlist và SPEF của lần PnR 02/12), SDC là `soc.sdc` với `SOC_PERIOD 6.667`. Lần `base` giữ uncertainty của SDC, lần `unc` đặt `UNC_SETUP=0.05 UNC_HOLD=0.03` (`sta/README.md`).

| Lần chạy | Uncertainty setup / hold (ns) | Setup | Hold | Recovery | Removal |
| --- | --- | --- | --- | --- | --- |
| `base` | 0,15 / 0,08 (SDC) | -0,038 | +0,022 | +4,428 | +0,029 |
| `unc` | 0,05 / 0,03 | **+0,062** | +0,072 | +4,528 | +0,079 |

- Lần `base` ra đúng số của mục 7 và `docs/implementation/place_and_route.md` mục 9, nên hai lần so được với nhau.
- Mức tăng đúng bằng phần uncertainty bớt đi (0,100 ns cho setup và recovery, 0,050 ns cho hold và removal). Layout không đổi.
- Lý do: sau CTS clock là propagated, Tempus đã tính skew thật của cây clock (115 ps). Uncertainty 0,15 ns của `soc.sdc` có một phần dành cho skew, nên skew bị tính hai lần (`soc.sdc` mục 2).
- Với uncertainty chỉ còn jitter, lõi 3 tầng đóng sạch 150 MHz sau layout ở cả 4 view, không cần PnR lại.
- Đây là đổi cách sign-off. Nhóm phải đồng ý trước khi dùng. V1 đã sign-off với uncertainty của SDC, report ghi rõ con số nào dùng uncertainty nào.

### 9.2 Thư viện LVT (V2-20)

Genus `synth_soc.tcl` với `SYN_EXTRA_LIBS` là `gsclib045_lvt/timing/slow_vdd1v0_basicCells_lvt.lib`. File này cùng góc với thư viện chuẩn (`nom_voltage 0.9`, `nom_temperature 125`). Lõi 3 tầng, 4,5 ns. Mốc không LVT là bản của Nguyên ở mục 8 (`appendix/synth_soc_v2_core_compare/core3_p4.5/`).

| Chỉ số | Không LVT | Có LVT | Chênh lệch |
| --- | --- | --- | --- |
| WNS | -295,2 ps | **0,0 ps** | Đạt |
| Diện tích gồm macro (µm²) | 136 272 | **127 659** | -6,3% |
| Số cell | 29 454 | 22 871 (20 363 cell LVT, 89%) | |
| Leakage (mW) | 0,0114 | 0,0166 | +46% |
| Tổng công suất Genus (mW) | 1,875 | **1,610** | -14% |

- Cả hai: 8 macro, 0 scan flop, 0 latch. Bản LVT có 4193 flop và 138 ICG.
- Bản không LVT phải phóng to cell rất nhiều mà vẫn trượt. Cell LVT nhanh sẵn nên diện tích ở 4,5 ns gần bằng bản không LVT ở 6,667 ns (127 616 µm², mục 8.1).
- Genus dùng LVT ở gần như mọi chỗ, vì `synth_soc.tcl` chưa bật tối ưu leakage. Leakage tăng nhưng chỉ khoảng 1% tổng công suất. Công suất Genus dùng activity mặc định, chỉ để so tương đối.
- Muốn dùng LVT cho V2 phải sửa cả flow sau tổng hợp: `mmmc.view` và Tempus đọc `.lib` LVT ở góc slow và fast, Innovus đọc LEF LVT, map GDS và netlist LVS có cell LVT. Chưa làm.
- Lõi 3 tầng ở 5,8 ns không LVT (netlist để thử PnR 6,0 ns, ở `~/v2_syn/c3_p5p8/out/` trên server): WNS 0,0 ps, 128 427 µm² gồm macro, 4193 flop, 138 ICG, leakage 0,0110 mW, tổng 1,212 mW. Nằm giữa hai điểm 6,667 ns (127 616 µm²) và 5,5 ns (129 314 µm²) của mục 8.1.
- Công suất mỗi MHz gần bằng nhau: LVT 4,5 ns 1,610 mW / 222 MHz = 7,25 µW/MHz, không LVT 5,8 ns 1,212 mW / 172 MHz = 7,04 µW/MHz. Bản LVT ở 4,5 ns còn nhỏ hơn bản không LVT ở 5,8 ns.
- LVT ở 4,0 ns (250 MHz) cũng đạt: WNS 0,0 ps, 128 847 µm² gồm macro (23 819 cell), 4193 flop, 138 ICG, leakage 0,0168 mW, tổng 1,785 mW (7,14 µW/MHz). Diện tích chỉ hơn bản LVT 4,5 ns 0,9%.
- LVT ở 3,6 ns trượt 5,0 ps, nên trần của lõi 3 tầng có LVT khoảng **3,61 ns (277 MHz)** ở bước tổng hợp. 131 533 µm² gồm macro (25 535 cell), leakage 0,0173 mW, tổng 1,989 mW.
- Lõi 5 tầng có LVT ở 4,0 ns: **đạt** (WNS 0,0 ps), 139 978 µm² gồm macro (26 333 cell), 5674 flop, 165 ICG, leakage 0,0179 mW, tổng 2,614 mW. Không LVT ở cùng chu kỳ thì trượt 549 ps và 148 243 µm² (mục 8.2). Trần của lõi 5 tầng có LVT còn thấp hơn 4,0 ns, chưa tìm.
- So trên cùng thư viện LVT: lõi 3 tầng khoảng 3,61 ns. Để thắng ở CoreMark (tỉ lệ chu kỳ 1,178, mục 8.3), lõi 5 tầng phải đạt khoảng 3,06 ns, ở Dhrystone khoảng 2,91 ns. Lõi 5 tầng có LVT mới chắc chắn đạt 4,0 ns, nên khó thắng nếu không cắt thêm đường găng.
- Mọi so sánh lõi 3 tầng với lõi 5 tầng phải dùng cùng một bộ thư viện.

### 9.3 Đường găng 4 ns của lõi 5 tầng

Đọc `appendix/synth_soc_v2_core_compare/core5_p4/timing_paths.rpt` (slack -549 ps):

| Đoạn | Thời gian (ns) |
| --- | --- |
| `CLK→Q` của macro IMEM | 1,20 |
| Phản hồi bus, căn chỉnh load, mux forward | 0,94 |
| Bộ nhân `u_muldiv` tới `p_hi_q` | 2,14 |
| Setup và uncertainty | 0,27 |

- 39 trên 40 đường bắt đầu từ macro IMEM (dữ liệu đọc IMEM qua cổng bus của `imem_port`), không chỉ từ DMEM.
- Ở bản lõi 5 tầng vừa đạt 4,5 ns (`core5_p4.5`), ngoài bộ nhân còn 13 đường từ macro IMEM tới bộ đếm BTB và 6 đường tới RAS. Khi bộ nhân đã có thanh ghi toán hạng (nhánh `muldiv-pipe`), nhóm đường lấy lệnh này có thể là trần tiếp theo.

## 10. Bản V2 trên commit đóng băng `31de447` (09/12, Phát, V2-12)

Chạy trong clone riêng `~/rv32i-phat` ở commit `31de447` (RTL freeze, cấu hình mặc định, không bật khối mở rộng). Mọi lần Tempus dùng 4 view (`VIEWS=cross`) và `soc_6p667.sdc` (`soc.sdc` với `SOC_PERIOD 6.667`). Report ở các thư mục `appendix/` ghi trong từng mục.

### 10.1 Genus V2-12, lõi 3 tầng, 6,667 ns

`make synth-soc PERIOD=6.667`. Report ở `appendix/synth_soc_v2_12/`.

| Chỉ số | V2-12 (`31de447`) | V1 cùng chu kỳ (02/12, mục 7) |
| --- | --- | --- |
| WNS | +0,1 ps | +0,2 ps |
| Macro | 8 | 8 |
| Flop / ICG | 4276 / 142 | 4068 / 136 |
| Scan flop, latch | 0, 0 | 0, 0 |
| Diện tích gồm macro (µm²) | 128 419 | 125 363 |
| Cell chuẩn (µm²) | 64 419 | 61 363 |
| Tổng công suất Genus (mW) | 1,092 | 1,066 |

- Cell chuẩn tăng 5,0% so với V1, do thêm SYSCTRL, CRC32, ngắt GPIO và SPI, spinlock và mailbox, timer cho lõi 2.
- Đường găng vẫn từ CLK của macro IMEM tới `u_core.if_pc_q_reg`, giống V1 (mục 1).
- Netlist này giao cho PnR V2-13, nằm ở `~/v2_syn/v2_12_c3_p6p667/` trên server.

### 10.2 Tempus trước layout (clock lý tưởng)

Netlist một lõi ở mục 10.1 và netlist hai lõi của Phúc (`CORE1=1`, 9 macro, 6 589 flop, 205 ICG, commit `b3f4b25` cùng RTL). Report ở `appendix/sta_soc_v2_12_pre/`.

| Netlist | Setup (số endpoint) | Hold (số endpoint) | Recovery | Removal |
| --- | --- | --- | --- | --- |
| `c3`, một lõi | -0,036 (32) | -0,144 (1169) | +5,188 | -0,041 |
| `core1`, hai lõi | -0,065 (66) | -0,151 (1345) | +5,060 | -0,042 |

- Hold và removal âm là bình thường trước CTS, giống V1 (-0,141 ns, mục 1). Innovus sửa hold sau CTS.
- Setup âm vài chục ps vì Tempus kiểm thêm view `av_setup_fast` và tính delay khác Genus một chút. Đường xấu nhất của bản một lõi là macro IMEM tới `if_pc_q_reg[9]`.
- Bản hai lõi chỉ kém bản một lõi 29 ps ở bước này. Đường xấu nhất là macro IMEM qua bộ nhân tới `u_muldiv.p_lo_q_reg[48]`.

### 10.3 Tempus sau layout `_ctrl` (layout chọn của V2-09)

Layout của Nguyên ngày 04/12 (`~/rv32i-v2b/pnr/out_soc_ctrl`, lõi 420 × 420,7 µm). Netlist của layout này là bản 02/12 tổng hợp từ tag `v1-signoff`, chưa phải netlist V2-12. Report ở `appendix/sta_soc_v2_ctrl/`.

| Lần chạy | Uncertainty setup / hold (ns) | Setup | Hold | Recovery | Removal |
| --- | --- | --- | --- | --- | --- |
| `base` | 0,15 / 0,08 (SDC) | -0,053 | +0,013 | +4,110 | +0,099 |
| `unc` | 0,05 / 0,03 | **+0,047** | +0,063 | +4,210 | +0,149 |

- Theo `soc.sdc`, `_ctrl` đạt khoảng 6,72 ns (149 MHz). 39 endpoint vi phạm setup: 22 ở `if_pc_q_reg`, 8 ở chân `E` của ICG, còn lại ở bộ nhân, BTB và chân vào của macro. Đường xấu nhất từ macro IMEM tới `if_pc_q_reg[6]`.
- Với uncertainty chỉ còn jitter, `_ctrl` sạch 150 MHz ở cả 4 view. Mức chênh giữa hai lần đúng bằng phần uncertainty bớt đi, như mục 9.1.
- So với layout V2-09 cũ (mục 9.1): setup kém 15 ps, hold kém 9 ps, removal tốt hơn 70 ps. Innovus báo -0,048 ns cho `_ctrl`, Tempus 4 view kém hơn 5 ps.
- Sign-off chính theo `soc.sdc`, số chỉ có jitter để tham khảo (nhóm chốt 05/12).
- SDF hai góc cho GLS của layout này: Innovus ghi `soc_top.sdf` (góc setup), `make sdf-soc-hold` ghi `soc_top_hold.sdf` và `soc_top_setup.sdf` (Tempus). Hai file góc setup của Innovus và Tempus chỉ lệch khoảng 860 byte trên 15,9 MB. Các file SDF ở `~/sdf_soc_ctrl/` trên server, không đưa vào git.

### 10.4 Tempus sau layout hai lõi `_v2c2` (Phúc)

Layout hai lõi của Phúc (`~/rv32i-phuc/pnr/out_soc_v2c2`, lõi 493 × 492,5 µm), netlist `CORE1=1` ở mục 10.2. Uncertainty của SDC. Report ở `appendix/sta_soc_v2c2/`.

| Nhóm | WNS | TNS | Số endpoint |
| --- | --- | --- | --- |
| Setup `clk` | -0,362 | -84,609 | 549 |
| Setup chân `E` của ICG | -0,372 | -9,492 | 31 |
| Hold `clk` (`av_hold`) | -0,084 | -5,263 | 298 |
| Removal | -0,031 | -0,137 | 22 |
| Recovery | +4,586 | | |

- Layout hai lõi đạt khoảng 7,04 ns (142 MHz), đúng khoảng Phúc dự đoán (7,0 đến 7,3 ns).
- Đường setup xấu nhất từ `u_muldiv.hi_q_reg` tới `wb_result_q_reg[29]` của lõi 1.
- Hold và removal còn âm sau route, layout này chưa sạch. Muốn dùng phải sửa hold và setup rồi chạy lại.
- `summary.txt` chỉ ghi nhóm `clk` (-0,362). WNS thật của setup là -0,372 ở chân `E` của ICG.

### 10.5 HVT và LVT ở 6,667 ns (V2-20)

Cùng RTL và chu kỳ với mục 10.1. Bản HVT dùng `SYN_EXTRA_LIBS` là `.lib` HVT slow và `SYN_LEAKAGE=1` (đặt `max_leakage_power 0` và `leakage_power_effort medium`). Bản LVT dùng `.lib` LVT slow, không bật `SYN_LEAKAGE`, giống mục 9.2. Report ở `appendix/synth_soc_v2_vt/`.

| Chỉ số | Chuẩn (10.1) | HVT | LVT |
| --- | --- | --- | --- |
| Cell đổi loại | 0 | 19 305 HVT | 20 715 LVT |
| WNS | +0,1 ps | 0,0 ps | +0,4 ps |
| ICG | 142 | 141 | 142 |
| Diện tích gồm macro (µm²) | 128 419 | 133 068 (+3,6%) | 126 288 (-1,7%) |
| Leakage (mW) | 0,0110 | 0,0106 (-3,8%) | 0,0164 (+48,9%) |
| Internal (mW) | 0,825 | 0,661 (-19,9%) | 0,858 (+4,0%) |
| Switching (mW) | 0,256 | 0,216 (-15,7%) | 0,265 (+3,5%) |
| Tổng Genus (mW) | 1,092 | **0,888 (-18,7%)** | 1,139 (+4,3%) |

- HVT: Genus thay phần lớn cell chuẩn bằng HVT mà vẫn đạt timing. Leakage chỉ giảm 3,8% vì phần lớn leakage nằm ở 8 macro SRAM, HVT không thay được macro. Tổng công suất giảm chủ yếu ở phần động. Đây là số Genus vectorless, cần SAIF để khẳng định.
- LVT: ở 150 MHz không có lợi. Leakage tăng 49% để đổi lấy 1,7% diện tích. LVT chỉ có ích khi cần chu kỳ ngắn hơn (mục 9.2).
- Genus HVT chỉ báo một cảnh báo `ENV_PA-36` (bản Genus sau này sẽ cần thêm lệnh để bật tối ưu leakage). Với Genus 21.10 lệnh vẫn có tác dụng, nên không ảnh hưởng kết quả.
- Dùng HVT hay LVT cho V2 đều phải sửa flow sau tổng hợp (mục 9.2). Sign-off V2 giữ thư viện chuẩn, HVT và LVT ghi vào report như phần khảo sát.

### 10.6 LEC và GLS trên netlist V2

| Kiểm tra | Netlist | Kết quả | Report |
| --- | --- | --- | --- |
| LEC RTL với netlist (`run_lec_soc.sh`) | V2-12 một lõi | 4170 Equivalent, **0 Non-equivalent**, 115 Abort, 47 phút | `appendix/lec_soc/v2_12/` |
| GLS zero delay (`gls_soc.sh`, Xcelium) | V2-12 một lõi | **79/79 PASS** | `appendix/gls_soc_v2/c3/` |
| GLS zero delay, `CORE1=1` | Hai lõi của Phúc (9 macro) | **85/85 PASS**, gồm 6 bài `dual_*` | `appendix/gls_soc_v2/core1/` |

- 115 điểm Abort chỉ nằm ở `u_core/g_md` (bộ nhân chia) và `u_apb`, giống lần LEC `CORE1=1` của Phúc (187 Abort, 140 ở bộ nhân chia của hai lõi, 47 ở `u_apb`). Đây là giới hạn của Conformal L, giống V1.
- Ảnh bộ nhớ build ở nhà trên `31de447` (`make fw-soc fw-soc-c bench-soc` và `make fw-soc CORE1=1`), chép lên server.
- Trên server, chạy GLS bằng `bash scripts/gls_soc.sh` với `OUT` là đường dẫn tương đối trong repo. Script ghi log bằng `-l "$REPO/$log"`, nên `OUT` tuyệt đối làm Xcelium không mở được log. `make gls-soc CORE1=1` trong clone vừa build ở cấu hình khác sẽ đổi `BUILD_KEY` của Makefile và xóa hết ảnh bộ nhớ.

### 10.7 Tempus sau layout V2 cuối `_v2_12` (V2-13)

Layout Phúc chạy thay Nguyên ngày 10/12 (`~/rv32i-phuc/pnr/out_soc_v2_12`). Netlist V2-12 ở mục 10.1, cấu hình giống `_ctrl`: lõi 420,0 × 420,7 µm, `SKEW=0.050`, không đặt `VIA_EFFORT` và `VIA_RESERVE`. Phúc chạy Tempus 4 view với `soc_6p667.sdc`. Phát kiểm lại số từ report ngày 11/12. Report Tempus ở `appendix/sta_soc_v2_12/`, report Innovus ở `appendix/pnr_soc_v2_12/`.

| Lần chạy | Uncertainty setup / hold (ns) | Setup (TNS, số endpoint) | Hold | Recovery | Removal |
| --- | --- | --- | --- | --- | --- |
| `base` | 0,15 / 0,08 (SDC) | -0,112 (-1,968, 50) | +0,011 | +3,966 | +0,027 |
| `unc` | 0,05 / 0,03 | -0,012 (-0,012, 1) | +0,061 | +4,066 | +0,077 |

- Bản `base` còn 64 endpoint vi phạm setup: 50 ở nhóm `clk` và 14 ở chân `E` của ICG (xấu nhất -0,089). Chia theo đích: 30 ở `if_pc_q_reg`, 14 ở ICG, 8 ở BTB, 7 ở bộ nhân, 5 ở chân vào của macro. Đường xấu nhất từ macro IMEM bank 0 tới `u_core.if_pc_q_reg[29]`, giống `_ctrl` và V1.
- Theo `soc.sdc`, layout này sign-off ở **6,8 ns (147 MHz)** với slack dương: setup +0,021, hold +0,011 ns (Tempus 14/12). Ở 6,667 ns chưa sạch. Số 6,78 ns (147,5 MHz) là ước tính từ WNS ở 6,667 ns. Với uncertainty chỉ còn jitter, cũng còn đúng 1 endpoint -0,012 ns (khoảng 149,7 MHz).
- Hold, recovery, removal dương ở cả hai lần. View `av_setup_fast`, `av_hold`, `av_hold_slow` không có vi phạm setup.
- So với `_ctrl` (mục 10.3): setup kém 59 ps, hold kém 2 ps, removal kém 72 ps. Netlist khác nhau: `_ctrl` dùng netlist V1 (02/12), `_v2_12` dùng netlist V2-12 có thêm SYSCTRL, CRC32, spinlock, mailbox, nên cell chuẩn tăng khoảng 5% (mục 10.1).
- Innovus sau route báo setup -0,143 ns (82 đường, 66 reg2reg, 16 reg2cgate), hold +0,007. Tempus 4 view tốt hơn Innovus 31 ps.
- Innovus: 0 DRC, 0 antenna, max_cap 0, max_fanout 0, max_tran 5 net (17 chân, xấu nhất -0,109 ns ở boot ROM. 2 net ở boot ROM, 1 ở DMA, 1 ở bộ nhân, 1 ở ALU). Cell chuẩn 82 852 µm², mật độ ngoài macro 73,5%.
- SDF hai góc của layout này ở `~/sdf_soc_v2_12/` trên server (`soc_top_setup.sdf` và `soc_top_hold.sdf`, Phúc xuất), không đưa vào git. SDF không phụ thuộc chu kỳ của SDC nên GLS dùng được ngay.
- Tempus 4 view ở chu kỳ sign-off 6,8 ns (14/12): `base` setup +0,021, hold +0,011, recovery +4,099, removal +0,027 ns. `unc` setup +0,121, hold +0,061 ns. Không còn vi phạm ở view nào. Tần số sign-off cho cổng G2 là 147 MHz. Report ở `appendix/sta_soc_v2_12_p68/`.

### 10.8 V2-13 ECO `max_tran` (14/12, Nhân chạy)

ECO trên bản sao database của `_v2_12`, sửa 5 net `max_tran` ở mục 10.7. Tempus 4 view, SPEF xuất lại sau ECO. Phát đối chiếu số với report ngày 15/12. Report ở `appendix/v2_13_eco/`.

| Net | Cell lái | Đổi |
| --- | --- | --- |
| Boot ROM `n_283` | `g12872` | `NAND3X1` → `NAND3X2` |
| Boot ROM `n_316` | `g12860` | `NAND2BX1` → `NAND2BX2` |
| DMA `cur_src[10]` | `cur_src_reg[10]` | `DFFRHQX1` → `DFFRHQX2` |
| Bộ nhân `n_230` | `g14876` | `AOI22X1` → `AOI22X2` |
| ALU `n_36` | `g3967` | `AOI22X1` → `AOI22X2` |

| Chu kỳ (ns) | Lần chạy | Setup (TNS, số endpoint) | Hold | Recovery | Removal |
| --- | --- | --- | --- | --- | --- |
| 6,667 | `base` | -0,111 (-1,919, 50) | +0,012 | +3,956 | +0,027 |
| 6,667 | `unc` | -0,011 (-0,011, 1) | +0,062 | +4,056 | +0,077 |
| **6,8** | **`base`** | **+0,022** | **+0,012** | **+4,089** | **+0,027** |
| 6,8 | `unc` | +0,122 | +0,062 | +4,189 | +0,077 |

- `max_tran` về 0 sau một vòng ECO. `max_cap` và `max_fanout` vẫn 0.
- Ở 6,667 ns bản `base` còn thêm 14 endpoint ở chân `E` của ICG, xấu nhất -0,087 ns, bằng số endpoint trước ECO.
- Timing đổi không quá 1 ps ở setup và hold, recovery kém 10 ps. Tần số sign-off giữ nguyên **147 MHz (6,8 ns)**.
- Cell chuẩn 82 859 µm², tăng 7 µm². Chỉ 5 cell đổi cỡ.
- GLS có SDF 82/82 PASS ở góc max và min, LEC g2g 4285 Equivalent và 0 Non-equivalent, LVS MATCH (`docs/evaluation/ppa_results.md` mục 10).
- Layout này chưa sạch Pegasus: còn 57 lỗi `VIAk` và 27 antenna, như trước ECO. Nhóm đang sửa tiếp, nếu đổi layout nộp thì thêm mục mới cho layout đó.

### 10.9 Tempus sau layout của V2-F (12/12 đến 14/12, Nhân chạy)

Sáu layout từ cùng RTL `31de447`, lõi 450 × 450 µm, Genus và PnR ở cùng chu kỳ. `p48`, `p52` dùng `synth_soc.tcl`, các bản `opt` dùng `synth_soc_opt.tcl` (effort high). Số dưới đây là lần `base`, tính bằng ns. Số endpoint gộp nhóm `clk` và chân `E` của ICG. Report ở `appendix/v2f_survey/<bản>/sta/`.

| Bản | Chu kỳ | Setup (số endpoint) | Hold `av_hold` (số endpoint) | Hold `av_hold_slow` (số endpoint) | Chu kỳ ước tính theo setup |
| --- | --- | --- | --- | --- | --- |
| `p48` | 4,8 | -1,776 (655) | -0,231 (42) | -0,530 (32) | 6,576 (152,1 MHz) |
| `p52` | 5,2 | -0,538 (467) | -0,092 (46) | -0,063 (6) | 5,738 (174,3 MHz) |
| `opt46` | 4,6 | -1,501 (930) | -0,226 (84) | -0,530 (36) | 6,101 (163,9 MHz) |
| `opt48` | 4,8 | -1,898 (686) | -0,195 (38) | -0,418 (31) | 6,698 (149,3 MHz) |
| `opt50` | 5,0 | -1,558 (558) | -0,145 (51) | -0,250 (28) | 6,558 (152,5 MHz) |
| `opt52` | 5,2 | -0,620 (496) | -0,130 (71) | -0,175 (32) | 5,820 (171,8 MHz) |

- **Không bản nào sign-off được.** Hold âm ở cả hai view và không phụ thuộc chu kỳ, nên hạ tần số không sửa được. Recovery và removal dương ở cả sáu bản.
- Với `unc`, hold tăng 0,05 ns nhưng vẫn âm ở cả sáu bản (từ -0,042 đến -0,480 ns).
- Cột cuối chỉ xét setup, không phải tần số sign-off.
- `summary.txt` của `p52` ghi setup -0,537 vì chỉ lấy nhóm `clk`. WNS thật là -0,538 ở chân `E` của ICG.
- Genus báo WNS 0 ở cả sáu bản, sau layout mất 0,5 đến 1,9 ns. Hai bản 5,2 ns nhanh hơn mọi bản 4,6 đến 5,0 ns, nên ép chu kỳ Genus ngắn hơn không có lợi.
- Nhóm giữ V2-13 (14/12). So sánh diện tích, EPI và EDP ở `docs/evaluation/ppa_results.md` mục 10.2.
