# Chương Z. Ngoại vi APB, LEC, IR drop và sign-off vật lý

**Phần V1 và V2 (V2-18), Phúc.** Chương này tả các ngoại vi APB của V1 và V2, kiểm tra tương đương logic (LEC) bằng Conformal, phân tích IR drop tĩnh và động bằng Voltus, và sign-off vật lý bằng Pegasus (DRC, antenna, LVS) trên layout V1 cuối và các layout V2. Mọi con số có ghi file nguồn trong repo. Số chính thức là số chạy ở trường (GPDK45, Genus 21.10, Conformal 24.1, Innovus và Voltus 21.19, Pegasus 24.10).

Quy ước dẫn nguồn:

- "periph mục x" là `docs/spec/periph.md`, "lec mục x" là `docs/implementation/equivalence_checking.md`.
- "ir mục x" là `docs/implementation/ir_drop.md`, "pv mục x" là `docs/implementation/physical_verification.md`.
- "sta mục x" là `docs/implementation/timing_results.md`, "regress" là `docs/verification/regression.md`.

V1 là RTL của tag `v1-signoff`, layout cuối `route_trim` (PD-08), sign-off 100 MHz (STA-06). Phần V2 (SYSCTRL, tổng hợp khối ngoại vi V2, LEC V2-12, V2-13 và bản nộp `s63eco3`, IR động và EM, Pegasus V2-09, V2-13 và bản nộp `s63eco3`) nằm ở mục Z.9. Bản nộp là layout `s63eco3` (một lõi, 150 MHz, RTL `31de447`).

## Z.1 Tổng quan

Sáu ngoại vi và bộ gom ngắt nằm sau cầu `apb_bridge`, mỗi khối một khe APB 4 KB (periph mục 1 đến 10):

| Khe | Khối | Địa chỉ gốc | Chức năng | Ngắt |
| --- | --- | --- | --- | --- |
| 0 | `timer_apb` | `0x2000_0000` | Timer kiểu CLINT: `mtime`, `mtimecmp` 64 bit, `MSIP` | `irq_timer`, `irq_software` thẳng vào lõi |
| 1 | `uart_apb` | `0x2000_1000` | UART 8N1, FIFO TX và RX 8 byte | IRQC bit 0 |
| 2 | `gpio_apb` | `0x2000_2000` | 32 chân, hướng chọn từng chân | Không có ở V1 |
| 3 | `spi_apb` | `0x2000_3000` | SPI master, 4 chế độ CPOL/CPHA | Không có ở V1 |
| 4 | `i2c_apb` | `0x2000_4000` | I2C master open drain, repeated START | Không có |
| 5 | `pwm_apb` | `0x2000_5000` | PWM một kênh, chu kỳ và độ rộng 32 bit | Không có |
| 6 | `irqc_apb` | `0x2000_6000` | Gom ngắt ngoại vi thành `irq_external` của lõi | Ra lõi |

SPI, PWM và I2C bật bằng `ENABLE_SPI`, `ENABLE_PWM`, `ENABLE_I2C` (mặc định 1). Khi tắt, `soc_top` không khởi tạo khối và khe trả lỗi bus.

Bốn bước kiểm tra sau tổng hợp và layout trong chương này:

| Bước | Công cụ | Câu hỏi trả lời | Kết quả V1 (100 MHz) | Kết quả bản nộp `s63eco3` (150 MHz) |
| --- | --- | --- | --- | --- |
| LEC-02 | Conformal | Netlist có cùng chức năng với RTL không | 0 Non-eq thật, 1 điểm đã chứng minh, 112 Abort (Z.4) | RTL ↔ layout: 0 Non-eq, 115 Abort ở `u_muldiv` và `u_apb` (Z.9.2) |
| LEC-05 | Conformal | Layout cuối có cùng logic với netlist tổng hợp không | PASS, 4078 Equivalent (Z.4) | PASS, 4285 Equivalent (Z.9.2) |
| LEC-06 | Voltus | Lưới nguồn có đủ không | VDD sụt lớn nhất 1,69 mV, ngưỡng 45 mV (Z.5) | VDD tĩnh 1,07 / 3,27 mV, động 18,9 / 21,3 mV, VSS 1,12 / 12,4 mV, 0 vi phạm (Z.9.3) |
| V2-31 | Pegasus | GDS có đúng luật PDK và khớp netlist không | DRC 32, antenna 23, LVS MATCH (Z.6) | DRC 0, antenna 0, LVS MATCH (Z.9.4) |

## Z.2 Ngoại vi APB

### Quy ước chung (periph mục 0)

- Chỉ truy cập theo word (`addr[1:0] = 0`). Địa chỉ lệch hoặc offset không định nghĩa trả `PSLVERR`, cầu APB chuyển thành lỗi bus, lõi nhận access fault.
- Mỗi khối giải mã bằng `PADDR[11:2]`, không có wait state (`PREADY = 1`).
- Ngắt ra là dạng mức, qua 1 flop. Phần mềm xoá ngắt tại chính ngoại vi, IRQC không giữ trạng thái.

### Timer (periph mục 1)

- `mtime` 64 bit tăng mỗi chu kỳ clock. `irq_timer = (mtime >= mtimecmp)`, nối thẳng `irq_timer_i` của lõi. Bit 0 của `MSIP` nối `irq_software_i`.
- `MTIMECMP` reset về `0xFFFF_FFFF_FFFF_FFFF`, nên ngắt không bật ngay sau reset.
- Firmware ghi `mtimecmp` theo thứ tự HI = `0xFFFF_FFFF`, LO, rồi HI thật để không gây ngắt giả giữa hai lần ghi 32 bit. Đọc `mtime` theo thứ tự HI, LO, HI và so hai lần HI để bắt lúc nhớ sang word cao.

### UART (periph mục 2)

- Khung 8N1. Tốc độ `baud = f_clk / (16 × BAUDDIV)`, reset 27. Ở 100 MHz giá trị reset cho 230 400 baud, muốn 115 200 baud thì firmware ghi 54. Nhóm giữ giá trị reset 27 (chốt 18/11).
- RX lấy mẫu 16 lần mỗi bit, ở giữa bit. Chân `uart_rx` qua bộ đồng bộ 2 flop.
- Ba lỗi giữ tới khi ghi 1 để xoá: `OVR` (byte mới tới khi FIFO RX đầy), `FE` (bit stop bằng 0), `TXOVF` (ghi khi FIFO TX đầy).
- `irq = TXIE & TXE | RXIE & RXNE | ERRIE & (OVR | FE | TXOVF)`, vào IRQC bit 0. Bootloader UART của lõi (Chương X mục X.5) dùng khối này.

### GPIO (periph mục 3)

- Ba thanh ghi `DATA_OUT`, `DATA_IN`, `DIR`. `DATA_IN` đọc chân qua đồng bộ 2 flop, ghi vào trả `PSLVERR`.
- Không có tri-state bên trong. `gpio_o`, `gpio_oe`, `gpio_i` tách riêng, pad hai chiều thêm ở mức chip.
- Chân `gpio_i[0]` là chân strap của bootloader. Ở V1, GPIO chưa có ngắt, bit 2 của IRQC nối 0.

### IRQC (periph mục 4, RTL-11)

- `PENDING` (chỉ đọc) là mức hiện tại của từng nguồn, kể cả nguồn đang tắt. `ENABLE` giữ 5 bit thấp.
- `irq = |(PENDING & ENABLE)`, qua 1 flop, nối `irq_external_i` của lõi.
- Bit 0 UART, bit 1 accelerator, bit 4 DMA. Bit 2 (GPIO) và 3 (SPI) nối 0 ở V1, V2-22 nối sau.

### SPI, PWM, I2C (periph mục 8 đến 10, RTL-13, RTL-14)

- **SPI master:** khung 8 bit, gửi bit cao trước, `cs_n` do phần mềm điều khiển qua `CTRL[0]`. Bộ chia 8 bit: `sclk` đổi mức sau mỗi `DIV + 1` chu kỳ. `mosi` lấy từ flop, không đổi ở sườn lấy mẫu của slave ở cả 4 chế độ (sửa 10/11).
- **PWM:** `PERIOD` và `DUTY` 32 bit tính theo chu kỳ clock. `DUTY = 0` luôn thấp, `DUTY ≥ PERIOD` luôn cao, `EN = 0` hoặc `PERIOD = 0` thì ra 0.
- **I2C master:** open drain (`scl_oe`, `sda_oe` bằng 1 thì kéo đường dây xuống). Một lệnh gộp được `START`, `WRITE` hoặc `READ`, `STOP`. Có repeated START (sửa 10/11). Không có clock stretching và không có ngắt, nên chân `i2c_scl_i` không nối vào logic.

### Diện tích sau tổng hợp (STA-02, sta mục 3)

Genus từng khối, chu kỳ 20 ns, clock gating bật. Số của UART, SPI, I2C là bản 14/11 sau khi bỏ các bit hằng (Z.4).

| Khối | Diện tích (µm²) | Flop | ICG | Setup WNS (ns) |
| --- | ---: | ---: | ---: | ---: |
| `timer_apb` | 2 110,1 | 130 | 3 | +9,728 |
| `uart_apb` | 2 169,6 | 223 | 28 | +9,320 |
| `gpio_apb` | 1 293,1 | 128 | 2 | +9,968 |
| `irqc_apb` | 105,0 | 6 | 1 | +10,125 |
| `spi_apb` | 619,4 | 50 | 5 | +9,890 |
| `pwm_apb` | 1 377,6 | 98 | 2 | +9,827 |
| `i2c_apb` | 835,5 | 68 | 6 | +9,592 |
| **Tổng** | **8 510,3** | **703** | **47** | |

Mọi khối có 0 scan flop, 0 latch, 0 đường không ràng buộc. UART lớn nhất vì có hai FIFO 8 byte và bộ lấy mẫu 16 lần. Timer lớn thứ hai vì có hai thanh ghi 64 bit và bộ so sánh 64 bit.

## Z.3 Kiểm chứng ngoại vi

| Mức | Lệnh | Nội dung | Kết quả (17/11, `3289802`) |
| --- | --- | --- | --- |
| Lint | `make lint-all` | Verilator `-Wall` cho accel, core, bus, periph, `soc_top` | PASS 5/5 |
| Khối | `make unit-periph` | Testbench riêng của 7 khối, gồm 400 lệnh APB ngẫu nhiên cho Timer, GPIO, IRQC | 7/7 PASS |
| SoC | `make fw-soc` | `soc.S` (Timer, UART, IRQC), `spi_pwm.S` (SPI vòng `mosi` về `miso`, PWM đọc lại qua `gpio_i[15]`), `i2c.S` (slave mô phỏng ở địa chỉ 0x50) | 131/131 PASS |

Nội dung từng testbench khối (dòng `PASS` của `make unit-periph`):

| Khối | Kiểm tra |
| --- | --- |
| `timer_apb` | `mtime`, `mtimecmp`, `irq_timer`, `MSIP`, `PSLVERR`, 400 lệnh ngẫu nhiên |
| `uart_apb` | TX và RX 8N1, baud, FIFO, các lỗi, ngắt, vòng TX về RX |
| `gpio_apb` | `DATA_OUT`, `DATA_IN`, `DIR`, `PSLVERR`, 400 lệnh ngẫu nhiên |
| `irqc_apb` | `PENDING`, `ENABLE`, `irq`, `PSLVERR`, 400 lệnh ngẫu nhiên |
| `spi_apb` | Đọc ghi APB, 4 chế độ CPOL/CPHA, `mosi` không đổi ở sườn lấy mẫu, vòng TX về RX |
| `pwm_apb` | Đọc ghi APB, chu kỳ, độ rộng, các giá trị biên, `PSLVERR` |
| `i2c_apb` | Khung ghi, đọc sau repeated START, ACK và NACK, sai địa chỉ, `ENABLE_I2C = 0` |

Độ phủ khi chạy toàn bộ chương trình SoC trên Verilator (regress, VER-05):

| Module | Line | Toggle |
| --- | ---: | ---: |
| `timer_apb`, `gpio_apb`, `irqc_apb` | 100% | 68,2% / 95,9% / 64,2% |
| `uart_apb` | 90,0% | 65,7% |
| `spi_apb`, `pwm_apb`, `i2c_apb` | 87,5% / 90,0% / 82,4% | 59,5% / 34,1% / 61,2% |

Các dòng chưa phủ là nhánh `default` của FSM hoặc bộ giải mã đọc, và vài tình huống chưa có test mức SoC (UART tắt cả TX và RX, I2C đọc ngay sau START không có ghi). Toggle thấp vì test chỉ ghi giá trị nhỏ vào các thanh ghi 32 và 64 bit (chu kỳ PWM, `mtimecmp`, bộ chia UART).

## Z.4 LEC (Conformal)

### Flow (lec mục 1 đến 3)

| Lần | Golden | Revised | Script |
| --- | --- | --- | --- |
| LEC-01, LEC-02 | RTL | Netlist Genus `soc_top_netlist.v` | `lec/run_lec_soc.sh`, mẫu `lec/soc_rtl2gate.do.in` |
| LEC-03, LEC-05 | Netlist Genus | Netlist sau layout `soc_top_pnr.v` | `lec/run_lec_g2g.sh`, mẫu `lec/soc_gate2gate.do.in` |

Các điểm chính của dofile:

- Macro `sram_2k_macro` không có model, nên phải khai `set undefined cell black_box -noascend -both` **trước** `read design`. Đặt `add black box` sau `read design` thì đã quá muộn. Vì lệnh này coi mọi module thiếu là hộp đen, dofile in `report black box -both` và danh sách phải chỉ có `sram_2k_macro`.
- `set flatten model -gated_clock` để Conformal mô hình 136 cell clock gating thành enable của flop.
- `compare effort high`. Không có `analyze datapath` vì trường không có license Conformal_Ultra.
- Tiêu chí của nhóm: 0 Non-equivalent. Abort và Unmapped phải giải thích được từng nhóm.

### LEC-01: tìm ra 11 bit thanh ghi hằng (14/11, lec mục 4)

Netlist 12/11: 3966 Equivalent, **11 Non-equivalent**, 112 Abort. Ở cả 11 điểm, Genus nối chân D của flop vào hằng số còn RTL có MUX giữ giá trị:

| Flop | Vì sao luôn hằng |
| --- | --- |
| `u_uart/tx_sh_reg[8]` | Mọi nhánh nạp đều đưa 1 vào bit stop |
| `u_spi/ctrl_div_reg[15:8]` (8 bit) | Chỉ nạp `{8'd0, PWDATA[15:8]}` |
| `u_i2c/state_reg[3]` | FSM chỉ có trạng thái 0 đến 6 |
| `u_core/wb_cause_q_reg[4]` | Mọi mã exception và interrupt đều nhỏ hơn 16 |

Đây không phải lỗi chức năng. Nhóm sửa RTL cho khớp (commit `e60437a`): thu `tx_sh` còn 8 bit, `ctrl_div` 8 bit, `state` 3 bit, `wb_cause_q` 4 bit, rồi tổng hợp lại netlist chính thức ngày 14/11.

### LEC-02: RTL ↔ netlist chính thức 14/11

| | Số điểm |
| --- | --- |
| Equivalent | 3965 (71 PO, 3886 DFF, 8 BBOX) |
| Non-equivalent | 1 |
| Abort | 112 |
| `report verification` | `FAIL:NONEQ` chỉ vì điểm Non-equivalent dưới đây |

- **1 Non-equivalent `u_spi/clk_cnt_reg[15]`.** Tác dụng phụ của bản sửa: `ctrl_div` còn 8 bit nhưng `clk_cnt` vẫn 16 bit. `clk_cnt` chỉ được reset về 0, nạp `{8'd0, ctrl_div}`, hoặc giảm 1 khi khác 0, nên luôn ≤ 255 và bit 15 luôn bằng 0. Genus nối `D = 0` là đúng. Conformal không chứng minh được bất biến quy nạp này, kể cả với `-seq_constant_feedback` (lần 4) và `-seq_constant_effort high` (lần 5, 25/11). Nhóm (Phát, 21/11) chấp nhận điểm này kèm chứng minh, không sửa RTL vì phải làm lại tổng hợp, PnR, ECO, STA, LEC và GLS.
- **112 Abort.** 68 điểm ở hai tích riêng của bộ nhân có dấu `u_muldiv` (`p_hi_q[47:15]`, `p_lo_q[48:14]`), giống hệt 68 Abort khi LEC riêng lõi (D-042), chỉ gỡ được bằng `analyze datapath`. Chức năng nhân chia đã được GLS kiểm (49/49 PASS). 44 điểm còn lại ở `u_apb`: LEC riêng khối `apb_bridge` cho 94/94 DFF Equivalent, 0 Abort, nên Abort ở mức SoC do cone quá lớn, không do logic của khối (lec mục 5).
- **Unmapped.** 69 flop rìa mảng PE không có tải (`unreachable` ở cả hai phía) và các latch của cell clock gating chỉ có ở netlist (`Gated-clock deglitching latch`).

### LEC-03, LEC-05: netlist tổng hợp ↔ netlist sau layout

| | LEC-03 (`route_eco`, 20/11) | LEC-05 (`route_trim`, 26/11) |
| --- | --- | --- |
| Equivalent | 4078 (71 PO, 3999 DFF, 8 BBOX) | 4078 (71 PO, 3999 DFF, 8 BBOX) |
| Non-equivalent | 0 | 0 |
| Abort | 0 | 0 |
| `report verification` | `PASS` | `PASS` |

CTS, sửa hold, ECO và PD-08 không làm đổi logic. Trước mỗi lần chạy, script kiểm 8 macro ở cả hai phía, chỉ `sram_2k_macro` nằm ngoài thư viện cell, 0 instance filler trong netlist. So sánh mất khoảng 10 giây CPU, so với 106 phút của LEC RTL ↔ netlist. 69 flop rìa PE chỉ còn ở phía golden: netlist sau layout không còn các flop không có tải này, nên chức năng không đổi. Report ở `appendix/lec_soc/g2g_lec05/`.

## Z.5 IR drop tĩnh (Voltus, LEC-06)

### Điều kiện (ir mục 1, 6, 7)

| Mục | Giá trị |
| --- | --- |
| Database | `route_trim.enc.dat` (layout V1 cuối) |
| Phương pháp | Voltus `era_static`, accuracy `xd`, view `av_setup`, VDD 0,9 V |
| Nguồn cấp | 12 nguồn giả định trên vòng ring VDD: mỗi cạnh 3 điểm ở 1/4, 1/2, 3/4 chiều dài |
| Hoạt độ | A = 0,1 và B = 0,5, chu kỳ 10 ns (theo Lab 06) |
| Ngưỡng | 45 mV (5% của 0,9 V, chốt 25/11) |

Script `power/run_ir.sh` và `power/ir_static.tcl` chỉ đọc database. Các bước: ghi dòng điện từng cell (`report_power -rail_analysis_format VS`), đặt chế độ rail, đặt nguồn cấp từ hình học thật của vòng ring, `analyze_rail` cho VDD.

### Các lỗi đã gặp khi dựng flow (ir mục 4)

| Lỗi | Nguyên nhân | Cách xử lý |
| --- | --- | --- |
| `VOLTUS-5360` | File `gpdk045.tch` không đọc được | Dùng `qrc/typical/qrcTechFile` của PDK |
| `VOLTUS_RAIL-1152` | `report_power` không ghi file dòng điện `.ptiavg` | Thêm `-write_static_currents true` |
| `VOLTUS_RAIL-1261` | File nguồn sai định dạng, Voltus bỏ qua mọi dòng | Định dạng 4 cột có tiêu đề, tên lớp `metalN_conn` |
| Sụt áp thấp bất thường | Chế độ nguồn tự động tạo 1089 nguồn thay vì 12 | Không dùng chế độ tự động cho số báo cáo |

### Kết quả trên `route_trim` (26/11)

| | A (hoạt độ 0,1) | B (hoạt độ 0,5) |
| --- | --- | --- |
| Sụt áp lớn nhất | **0,693 mV** ở Metal1 | **1,69 mV** ở Metal1 |
| Sụt áp Metal2 đến Metal8 | khoảng 0,09 mV | khoảng 0,20 mV |
| Tổng công suất | 1,182 mW | 2,567 mW |
| Số vi phạm (ngưỡng 0,855 V) | 0 | 0 |

Kịch bản B dùng 3,8% ngưỡng. Phần lớn sụt áp nằm ở followpin Metal1, lưới Metal7 và Metal8 gần như không sụt. Kiểm tra chéo: ở A, 1,182 mW / 0,9 V ≈ 1,31 mA, khớp dòng tải 1,313 mA trong `VDD.main.rpt`. Report và hình phân bố sụt áp ở `appendix/ir_drop_trim/`.

## Z.6 Sign-off vật lý bằng Pegasus (V2-31)

Checklist buổi 10 yêu cầu DRC và antenna kiểm bằng Pegasus/PVS, 0 vi phạm. Trước đó nhóm chỉ có `verify_drc` và `verifyProcessAntenna` của Innovus (0 lỗi, PD-08), và chưa chạy LVS. Chạy trên GDS của `route_trim`, deck PVL của GPDK045 dùng nguyên (pv mục 1, 2).

### Macro SRAM không có GDS và CDL (pv mục 3)

Thầy xác nhận ngày 22/10 macro không có GDS và CDL. Cách xử lý:

1. GDS chính thức chỉ tham chiếu cell `sram_2k_macro` rỗng, Pegasus dừng với `missing_reference`. Script xuất lại GDS bằng `streamOut -outputMacros`, macro có hình từ LEF.
2. Map file của PDK đặt chân (`LEFPIN`) và vùng chặn (`LEFOBS`) của mỗi lớp vào cùng lớp GDS. OBS Metal1–3 thành một tấm kim loại 80 × 100 µm chập mọi chân Metal3 của macro, gây lỗi giả ở mép macro (DRC 60, antenna 737). Script bỏ các dòng `LEFOBS` khỏi bản sao map, macro chỉ còn chân.
3. LVS coi macro là hộp đen (`lvs_black_box sram_2k_macro -source_layout`), chỉ so chân macro và net nối vào từng chân.

### Kết quả trên `route_trim`

| Kiểm tra | Innovus (PD-08) | Pegasus, macro có OBS | Pegasus, macro chỉ có chân |
| --- | ---: | ---: | ---: |
| DRC | 0 | 60 (29 ở mép macro) | **32** |
| Antenna | 0 | 737 (630 ở mép macro) | **23** |
| LVS | chưa chạy | | **MATCH** |

**DRC: 32 lỗi via chồng.** Tất cả thuộc luật `VIAk.X.3_VIAk.X.4`: chồng via từ Metal1 lên Metal6 phải có ít nhất 2 lỗ ở mọi tầng. Các chồng lỗi dùng via 2 lỗ ở tầng trên nhưng tầng dưới cùng là via đơn `M2_M1`. Tất cả trên net tín hiệu, khoảng một nửa ở logic boot ROM. Innovus báo 0 vì tech LEF chỉ có luật số lỗ theo độ rộng dây, không có luật cho chồng via, nên NanoRoute không biết luật này.

**Antenna: 23 lỗi** ở Metal5, Metal6, Metal7 (ngưỡng diện tích kim loại / diện tích cổng ≤ 475, bằng ngưỡng của tech LEF). 12 lỗi là dây ra dài 200–300 µm của bộ đồng bộ GPIO, 3 lỗi nối vào chân macro, 8 lỗi ở các net tín hiệu khác. Giả thuyết cho chênh lệch với Innovus: Innovus lấy diện tích cổng và diode từ LEF của cell, Pegasus đo trên hình GDS. Chưa kiểm chứng. 3 lỗi ở chân macro chưa kết luận được vì GDS không có phần bên trong macro.

**LVS: MATCH** (`soc_top.lvsrpt.cls`):

| Mục | Layout | Nguồn |
| --- | ---: | ---: |
| Transistor sau rút gọn | 196 713 | 196 713 |
| Macro (hộp đen, 79 chân) | 8 | 8 |
| Chân `soc_top` | 109 | 109 |
| Net | 65 775 | 65 775 |

Nguồn là `saveNetlist` từ cùng database (có chân nguồn và cell vật lý), cộng module Verilog rỗng của macro sinh từ LEF, cộng CDL cell chuẩn. Ba lỗi đã gặp trước khi ra MATCH:

1. Deck để trống tên file và cell layout, phải ghi vào file luật bọc ngoài.
2. Lệch 0 : 21 058 transistor, đúng số filler. Filler không có linh kiện nên phía layout không trích ra gì, script bỏ filler khỏi netlist nguồn.
3. Stub macro viết bằng CDL có chân từng bit, trong khi Innovus nối cả bus (`.A({...})`). Pegasus thả nổi bus A, D, Q của cả 8 macro (24 cảnh báo `NVN-13267`) mà vẫn báo MATCH. Script giờ sinh module Verilog có bus và in số cảnh báo `NVN-13267` (phải bằng 0).

Chân duy nhất không nối vào cell nào là `i2c_scl_i`, đúng thiết kế (I2C không có clock stretching, Z.2).

## Z.7 Các quyết định chính

| # | Quyết định | Lý do | Phương án đã loại |
| --- | --- | --- | --- |
| 1 | Ngoại vi chỉ truy cập theo word, sai thì `PSLVERR` | Giải mã đơn giản, firmware sai bị bắt bằng access fault | Cho phép truy cập byte và half (thêm logic ghi theo byte ở mọi thanh ghi) |
| 2 | Ngắt mức, xoá tại ngoại vi, IRQC không giữ trạng thái | IRQC chỉ 105 µm², ngắt còn chừng nào nguồn còn mức | IRQC chốt sườn có thanh ghi xoá (thêm flop và thêm một bước xoá trong firmware) |
| 3 | Timer 64 bit kiểu CLINT | Theo chuẩn RISC-V, không tràn trong thời gian chạy (bộ 32 bit tràn sau khoảng 43 giây ở 100 MHz) | Timer 32 bit |
| 4 | Bỏ các bit thanh ghi hằng trong RTL (`e60437a`) | LEC sạch mà không đổi chức năng | Giữ RTL, chấp nhận 11 Non-eq |
| 5 | Không thu `spi clk_cnt` về 8 bit ở V1 (đã sửa ở V2-07) | Điểm Non-eq còn lại đã chứng minh hằng 0, sửa ở V1 phải làm lại cả flow | Sửa RTL rồi chạy lại tổng hợp, PnR, STA, LEC, GLS cho V1 |
| 6 | 12 nguồn cấp trên vòng ring VDD | Gần với cách cấp nguồn thật qua pad ở rìa | Chế độ nguồn tự động (1089 nguồn khắp lưới, sụt áp bị đánh giá thấp) |
| 7 | GDS cho Pegasus bỏ OBS của macro | OBS là chỉ dẫn cho router, không phải kim loại thật | Giữ OBS (lỗi giả ở mép macro) |
| 8 | Stub macro cho LVS bằng Verilog có bus | Pegasus ghép được bus mà Innovus nối | Subckt CDL chân từng bit (bus bị thả nổi, MATCH giả) |
| 9 | Chèn cell `TIEHI`/`TIELO` và giới hạn `TOP_LAYER = 9` ở V2 (`3978e11`) | Cắt antenna trên lưới VSS (396 xuống 49) và loại lỗi 3 net OPEN ở Metal10–Metal11 | Nối hằng thẳng vào lưới VSS và để router đi lên Metal10–11 |
| 10 | PnR cuối V2 không bật `VIA_EFFORT` và `VIA_RESERVE` (V2-31) | Cả hai tùy chọn đều làm tăng lỗi `VIAk.X.3_VIAk.X.4` (40 lên 108 và 130) | Bật `VIA_EFFORT=high` hoặc `VIA_RESERVE=1` |
| 11 | Dùng view `Tech` cho IR động không vector (V2-10) | PDK không có thư viện PGV cell, view `Tech` thiên về bi quan nên an toàn | Tự sinh PGV từ SPICE cell (không kịp tiến độ) |

## Z.8 Giới hạn đã biết

- **Ngoại vi:** I2C không có clock stretching và không có ngắt. UART không có kiểm tra chẵn lẻ, chỉ 8N1. Ở V1, GPIO và SPI chưa có ngắt (V2 đã bổ sung qua `ENABLE_IO_IRQ = 1`).
- **LEC:** ở V1, điểm `spi clk_cnt_reg[15]` chỉ được chấp nhận kèm chứng minh bằng tay (V2 đã hết điểm này sau V2-07). Các điểm Abort ở bộ nhân `u_muldiv` và `u_apb` cần license Conformal_Ultra (bản nộp `s63eco3`: 115 điểm, 69 ở `u_muldiv` và 46 ở `u_apb`). Bên trong macro SRAM không được kiểm. LEC giữa hai netlist không thay được GLS có SDF.
- **IR drop và EM:** 12 nguồn là giả định vì thiết kế chưa có pad thật. Hoạt độ 0,1 và 0,5 theo Lab, không lấy từ mô phỏng. IR động không vector ở V2 dùng view `Tech` (không có tụ nội của cell nên sụt áp thiên về bi quan). EM không kiểm được ở cả V1 và V2: Voltus không đọc bảng `DCCURRENTDENSITY` của tech LEF và file ICT của PDK không có mục EM.
- **Pegasus:** layout V1 còn 32 lỗi DRC via chồng và 23 lỗi antenna, layout V2-09 `_ctrl` còn 40 lỗi DRC via chồng và 49 lỗi antenna, layout V2-13 `_v2_12` còn 57 lỗi DRC via chồng và 27 lỗi antenna mà Innovus không thấy (luật `VIAk.X.3_VIAk.X.4` không có trong tech LEF). Bản nộp `s63eco3` sạch Pegasus: DRC 0, antenna 0, LVS MATCH (mục Z.9.4). Phần bên trong macro không kiểm được DRC và LVS vì không có GDS và CDL.

## Z.9 Phần mở rộng và sign-off ở V2

Bản V2 trên commit đóng băng `31de447` (cấu hình mặc định một lõi 3 tầng, 8 macro, 6,667 ns) bổ sung ngoại vi mới, nâng flow LEC lên 0 Non-equivalent, thêm phân tích IR động không vector và hoàn thiện sign-off Pegasus trên layout 150 MHz.

### Z.9.1 Ngoại vi V2 và diện tích tổng hợp khối (V2-06, V2-22, sta mục 3)

- **SYSCTRL (`rtl/periph/sysctrl_apb.v`, khe 9 `0x2000_7000`, V2-06, Phúc, `0b196ea` và `27de883`):** gồm `SOC_ID` (`0x0036_0200`), `RESET_CAUSE` (R/W1C dùng miền reset riêng `POR_RESETn` từ chân `rst_n` để không bị reset watchdog xoá), `BOOT_LOCK` (R/W1S chặn lệnh ghi IMEM và IMEM1 từ bus dữ liệu mà không sinh lỗi bus), watchdog hai tầng (khoá kick `0x5A5A_A5A5`, tầng 1 phát ngắt vào IRQC bit 5, tầng 2 kéo `wdt_rst_n` xuống 0 trong 8 chu kỳ từ flop rồi AND với chân `rst_n` ở đầu vào `u_rst`), và `CORE1_CTRL.RUN` giữ reset lõi 2 ở cấu hình hai lõi. Kiểm chứng bằng `tb_sysctrl_apb` (gồm các biên `WDT_LOAD = 0`, kick trùng chu kỳ về 0, set thắng W1C) và `fw/tests/soc/sysctrl.S`, `wdt_irq.S`.
- **Các mở rộng ngoại vi khác trong V2:** `crc32_apb` (khe 10 `0x2000_8000`, Nguyên, V2-22), ngắt cho `gpio_apb` (IRQC bit 2) và `spi_apb` (IRQC bit 3, `ENABLE_IO_IRQ = 1`), thu `spi_apb clk_cnt` về 8 bit (V2-07), mở rộng `irqc_apb` lên 7 nguồn (`SOC_IRQ_N = 7`, thêm bit 5 watchdog và bit 6 mailbox 1), cùng `timer_apb` (`N_HART = 2`) và `smp_apb` (khe 11, 8 spinlock và 2 mailbox cho cấu hình mở rộng hai lõi `ENABLE_CORE1 = 1`, Phát, V2-28).

Diện tích tổng hợp từng khối ngoại vi mới ở V2 (Genus 20 ns, clock gating bật, 0 scan flop, 0 latch, report ở `appendix/synth_blocks_v2/`):

| Khối | Diện tích (µm²) | Flop | ICG | Setup WNS (ns) | Ghi chú |
| --- | ---: | ---: | ---: | ---: | --- |
| `sysctrl_apb` | 1 098,8 | 78 | 4 | +9,811 | V2-06 (01/12) |
| `crc32_apb` | 1 202,5 | 32 | 1 | +9,951 | V2-22 (04/12) |
| `spi_apb` (`ENABLE_IRQ = 0`) | 541,0 | 42 | 5 | +9,673 | Thu `clk_cnt` về 8 bit, bớt 8 flop so với V1 |
| `spi_apb_irq` (`ENABLE_IRQ = 1`) | 579,7 | 44 | 6 | +9,628 | Thêm `DONE` và `IE` (V2-22) |
| `gpio_apb_irq` (`ENABLE_IRQ = 1`) | 2 347,5 | 224 | 3 | +9,656 | Thêm 96 flop `irq_en`, `irq_st`, `in_s3` (V2-22) |

### Z.9.2 LEC trên bản V2 (V2-10, V2-12, sta mục 10.6, ir mục 10)

`lec/run_lec_soc.sh` được mở rộng ở `baa0680` để đọc trực tiếp `core1=` từ `summary.txt` và hỗ trợ các define của V2. Kết quả LEC trên V2:

| Lần kiểm | Golden ↔ Revised | Equivalent | Non-eq | Abort | Ghi chú và report |
| --- | --- | ---: | ---: | ---: | --- |
| RTL ↔ netlist V2-12 (09/12, Phát chạy giúp) | RTL `31de447` ↔ Genus V2-12 (6,667 ns) | 4170 | **0** | 115 | Abort chỉ ở `u_core/g_md` và `u_apb`, 47 phút, GLS 79/79 PASS (`appendix/lec_soc/v2_12/`) |
| Netlist ↔ layout V2-09 `_ctrl` (05/12) | Netlist 02/12 ↔ `out_soc_ctrl/soc_top_pnr.v` | 4078 | **0** | **0** | `PASS` (ir mục 10) |
| Netlist ↔ layout V2-13 `_v2_12` (10/12) | Netlist V2-12 ↔ `out_soc_v2_12/soc_top_pnr.v` | 4285 | **0** | **0** | `PASS` (71 PO, 4206 DFF, 8 BBOX, 0 filler) |
| Netlist ↔ layout bản nộp `s63eco3` (17/12) | Netlist tổng hợp lại ở 6,3 ns ↔ layout `s63eco3` | 4285 | **0** | **0** | `PASS`, 0 cell ANTENNA (`appendix/signoff_s63eco3/lec_g2g/`) |
| RTL ↔ layout bản nộp `s63eco3` (17/12) | RTL `31de447` ↔ layout `s63eco3` | 4170 | **0** | 115 | 69 ở `u_muldiv`, 46 ở `u_apb` (`psel_reg` 11, `rsp_rdata_reg` 32, `st_reg`, `rsp_err_reg`, `rsp_valid_reg`), cùng nhóm với V1 (`appendix/signoff_s63eco3/lec_rtl/`) |

Điểm Non-equivalent duy nhất của V1 (`u_spi/clk_cnt_reg[15]`) đã hết hoàn toàn ở V2-12 nhờ V2-07 thu `clk_cnt` về 8 bit.

### Z.9.3 IR drop tĩnh, IR động và EM ở V2 (V2-10, ir mục 9, 10, 12)

Flow IR ở V2 bổ sung phân tích **IR động không vector** (`power/run_ir_dyn.sh`, `power/ir_dyn.tcl`): công suất dùng `-method dynamic_vectorless` với bước thời gian 50 ps trong chu kỳ 6,667 ns, rail dùng `-method era_dynamic`, dùng lại file 12 nguồn `VDD.pp` của bước IR tĩnh. Vì PDK không có thư viện lưới nguồn PGV cho cell, ERA gán view `Tech` cho mọi cell và macro (không có tụ nội cell, kết quả thiên về bi quan).

Với **EM (`IR_EM=1`)**, đã thử cả ba cách nạp giới hạn trong `power/run_ir.sh`: chỉ bật `-avg_em_analysis true`, nạp `-ict_em_models GPDK045_typical.ict` (báo `Error in parsing EM rules` do file ICT của PDK không có mục EM), và `-process_techgen_em_rules true`. Cả ba đều để trống mục `J/Jmax`, vì ERA không đọc 22 bảng `DCCURRENTDENSITY` của tech LEF. Vì vậy EM được ghi nhận là không kiểm được với dữ liệu PDK trên server.

| Layout (6,667 ns, ngưỡng 45 mV) | IR tĩnh A / B (Metal1) | IR động A / B (Metal1) | VDD thấp nhất (động A / B) | Công suất động A / B | Vi phạm |
| --- | ---: | ---: | ---: | ---: | ---: |
| V2-09 `_ctrl` (netlist 02/12, 05/12) | 1,30 / 3,41 mV | 11,0 / 14,8 mV | 0,889 / 0,885 V | 1,733 / 3,865 mW | **0** |
| V2-13 `_v2_12` (netlist V2-12 `31de447`, 10/12) | 1,47 / 3,01 mV | 17,9 / 20,4 mV | 0,882 / 0,880 V | 1,825 / 4,15 mW | **0** |
| Bản nộp `s63eco3` (netlist 6,3 ns, 17/12) | 1,07 / 3,27 mV | 18,9 / 21,3 mV | 0,881 / 0,879 V | Không có trong phụ lục | **0** |

Trên `_v2_12`, sụt áp lớn nhất ở kịch bản động B (20,4 mV, bước 133 lúc 6,650 ns) chiếm 2,27% VDD, vẫn cách xa ngưỡng 45 mV (5% VDD). Ở kịch bản tĩnh trên `_v2_12`, tổng công suất là 1,847 mW (A, khớp dòng tải 2,052 mA) và 4,209 mW (B, khớp dòng tải 4,677 mA), sụt áp trên lớp Metal8 chỉ 0,133 mV (A) và 0,323 mV (B).

Trên bản nộp `s63eco3`, nhóm phân tích thêm lưới `VSS` ở kịch bản A: sụt áp tĩnh 1,12 mV và động 12,4 mV, cũng 0 vi phạm. Sụt áp lớn nhất của cả hai lưới là 21,3 mV (VDD, động B), bằng 47% ngưỡng 45 mV (ir mục 12, `appendix/signoff_s63eco3/ir/`). Phụ lục IR của `s63eco3` không xuất tổng công suất vectorless, công suất chính thức của bản nộp đo bằng SAIF có SDF ở chương Y.

### Z.9.4 Sign-off vật lý Pegasus, well-tap và filler ở V2 (V2-31, V2-32, pv mục 6, 8)

Trên layout 150 MHz đầu tiên (`route_drcfix`, 02/12), Pegasus phát hiện hai lỗi mới của V2:

1. **LVS báo 3 net OPEN** ở lớp Metal10 và Metal11 vì `streamOut.map` của PDK dừng ở Metal9 nên GDS bị rớt các đoạn dây phía trên. Khắc phục bằng giới hạn `TOP_LAYER = 9` trong `pnr/scripts/run_all.tcl` (`3978e11`) và bổ sung ánh xạ Metal10–11 vào bản sao map trong `pnr/run_pv_stream.sh`.
2. **Antenna tăng từ 23 (V1) lên 396**, trong đó khoảng 274 hộp nằm trên lưới `VSS` vì 137 chân hằng (chủ yếu chân `SE` của cell ICG) nối trực tiếp vào `VSS`. Khắc phục bằng chèn cell `TIEHI`/`TIELO` sau placement (`3978e11`), đưa số lỗi antenna xuống **49** và xoá sạch lỗi trên lưới `VSS`.

Nhóm thử 3 cấu hình multi-cut via trên cùng netlist 02/12 để xử lý lỗi `VIAk.X.3_VIAk.X.4` (pv mục 6.3). Kết quả cho thấy bật `VIA_EFFORT=high` và `VIA_RESERVE=1` làm tăng số lỗi `VIAk` thay vì giảm, nên PnR cuối V2-13 giữ cấu hình `_ctrl` (không đặt hai biến này):

| Layout | Cấu hình | DRC `VIAk` | Antenna | LVS |
| --- | --- | ---: | ---: | --- |
| V1 `route_trim` (100 MHz) | PD-08 | 32 | 23 | MATCH |
| V2-09 `route_drcfix` (02/12) | Trước `3978e11` | 50 | 396 | MATCH |
| V2-09 `_ctrl` (chọn làm V2-09) | `TOP_LAYER=9`, cell TIE, không option via | **40** | **49** | MATCH |
| V2-09 `_via_high` | Thêm `VIA_EFFORT=high` | 108 | 49 | MATCH |
| V2-09 `_via_res` | Thêm `VIA_EFFORT=high` và `VIA_RESERVE=1` | 130 | 49 | MATCH |
| V2-13 `_v2_12` (netlist `31de447`, 10/12) | Như `_ctrl` | **57** | **27** | MATCH |
| Bản nộp `s63eco3` (netlist 6,3 ns, 17/12) | ECO giới hạn lớp net lỗi chồng via ở Metal5, antenna, `max_tran`, hold | **0** | **0** | MATCH |

**Kết quả `_v2_12` và kiểm tra filler, well-tap (xác minh 10/12):** trên layout V2-13 `_v2_12`, toàn bộ 57 lỗi DRC nằm ở vùng standard cell (0 lỗi ở macro) và đều thuộc đúng nhóm luật `VIAk.X.3_VIAk.X.4` (37 + 13 + 6 + 1), số lỗi antenna giảm từ 49 xuống 27 (6 gần macro, 21 vùng standard cell), và LVS đạt `MATCH` (`ERC Empty`, `Extraction Clean`, 0 cảnh báo `NVN-13267`, 0 filler trong source Verilog). Báo cáo sau route ghi `Density: 81.022% (100.000% with Fillers)` trên `_ctrl` và `Density: 85.724% (100.000% with Fillers)` trên `_v2_12`, xác nhận `addFiller` (`FILL1` đến `FILL64`) phủ kín 100% mọi hàng. Về well-tap, kiểm tra trực tiếp `gsclib045_macro.lef` cho thấy thư viện không có cell well-tap rời (chỉ có `ANTENNA`, `FILL1..64`, `TIEHI`, `TIELO`), và trong `gsclib045.cdl` từng cell chuẩn nối thẳng bulk PMOS/NMOS vào `VDD`/`VSS` (thư viện tích hợp tap trong từng cell, không cần `addWellTap`), phù hợp với kết quả Pegasus DRC và LVS sạch well/substrate.

**Bản nộp `s63eco3` (17/12):** Pegasus DRC 0 trên 562 luật, antenna 0 trên 37 luật, LVS `MATCH` (`ERC Empty`, `Extraction Clean`), không dùng waiver. Vòng ECO cuối sửa antenna trên net clock `CTS_60` và `gpio_oe[0]`. Đây là layout đầu tiên của nhóm sạch toàn bộ bộ luật Pegasus (pv mục 8, `appendix/signoff_s63eco3/pegasus/`).

Lỗi `VIAk` được gỡ ở vòng ECO đầu (`s63` sang `s63eco`, DRC Pegasus từ 61 xuống 0). Script ECO đọc kết quả DRC của Pegasus, lấy danh sách net có lỗi chồng via, giới hạn lớp route cao nhất của các net đó ở Metal5 (`VIA_CAP=5`) rồi route lại bằng `ecoRoute`. Net không lên quá Metal5 thì không thể có chồng via từ Metal1 lên Metal6, nên luật `VIAk.X.3_VIAk.X.4` không còn kết quả. Cách này khác hai tùy chọn `VIA_EFFORT` và `VIA_RESERVE` đã thử ở V2-09: chỉ đổi lớp của các net có lỗi, không đổi cách NanoRoute chọn via trên toàn thiết kế (`appendix/signoff_s63eco3/pnr/eco_summary.txt`, `docs/final_results/charts/C08_drc_antenna_reduction.csv`).
