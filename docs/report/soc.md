# Chương Y. Hệ thống SoC: bus, bộ nhớ, `soc_top`, DMA, SDC, tổng hợp và STA

**Bản nháp phần V1 (V2-18).** Chương này tả phần hệ thống quanh lõi của V1: bus, bộ nhớ, `soc_top`, DMA, ràng buộc thời gian, tổng hợp Genus và STA Tempus. Mọi con số có ghi file nguồn trong repo. Số chính thức là số chạy ở trường (GPDK45, Genus 21.10, Tempus 23.14). Số chạy ở nhà (Yosys, Nangate45, OpenSTA) chỉ để xem xu hướng.

Quy ước dẫn nguồn:

- "bus_mem mục x" là `docs/bus_mem.md`, "soc_top mục x" là `docs/soc_top.md`.
- "sta mục x" là `docs/sta_results.md`, "macro mục x" là `docs/macro_notes.md`.
- Đặc tả SoC ở `docs/spec/soc_spec.md`, thanh ghi ngoại vi ở `docs/spec/periph.md`.

V1 là RTL của tag `v1-signoff`, layout cuối `route_trim`, signoff 100 MHz (STA-06).

## Y.1 Tổng quan

![Các khối trên layout](../figures/soc_top_modules.png)

*Hình Y.1. Cell chuẩn tô màu theo khối trên layout cuối. Đỏ là lõi, xanh lam là accelerator, cam là DMA, xanh lá là ngoại vi, tím là bus và APB, vàng là boot ROM, xám là buffer.*

Sơ đồ nối (soc_top mục 3):

```text
 rst_n ─► reset_sync ─► rst_n_sync (mọi khối)

 rv32_core ── cổng lệnh ──────────────► imem_port (IMEM 4 macro + boot ROM)
     └─ cổng dữ liệu ─► sys_bus ─┬─► imem_port (cổng dữ liệu)
                                 ├─► sram_wrap (DMEM 4 macro)
                                 └─► apb_bridge ─┬─ khe 0 Timer
                                                 ├─ khe 1 UART
                                                 ├─ khe 2 GPIO
                                                 ├─ khe 3 SPI
                                                 ├─ khe 4 I2C
                                                 ├─ khe 5 PWM
                                                 ├─ khe 6 IRQC ─► irq_external của lõi
                                                 ├─ khe 7 accel_apb
                                                 └─ khe 8 dma_apb
 dma_apb ── cổng master ─► sys_bus master 1 (trọng tài round-robin)
```

Chip có một miền clock `clk` và một reset ngoài `rst_n` tích cực thấp. Tổng cộng 109 chân tín hiệu: GPIO 32 bit (vào, ra, cho phép ra), UART, SPI, PWM, I2C open drain (soc_top mục 2).

Bộ nhớ gồm 8 macro `sram_2k_macro` (4 KB mỗi macro): IMEM 16 KB và DMEM 16 KB. Boot ROM 1 KB làm bằng logic.

## Y.2 Bản đồ địa chỉ

`sys_bus` chọn slave bằng `addr[31:28]` (bus_mem mục 3).

| Vùng | Slave | Điều kiện, ngoài ra trả lỗi |
| --- | --- | --- |
| 0x0 | IMEM (cổng dữ liệu của `imem_port`) | offset < 16 KB |
| 0x1 | DMEM | offset < 16 KB |
| 0x2, 0x3, 0x4 | `apb_bridge` | Cầu tự giải mã khe |
| Còn lại | Slave lỗi | Luôn lỗi |

Khe APB:

| Địa chỉ | Khe | Khối |
| --- | --- | --- |
| 0x2000_0000 + n × 0x1000, n = 0..6 | 0 đến 6 | Timer, UART, GPIO, SPI, I2C, PWM, IRQC |
| 0x3000_0000 | 7 | Accelerator (`accel_apb`) |
| 0x4000_0000 | 8 | DMA (`dma_apb`) |

Boot ROM ở 0x0001_0000 là reset vector của lõi. Bus dữ liệu không đọc được boot ROM, chỉ cổng lệnh đọc được.

Mọi hằng địa chỉ nằm trong một file `rtl/bus/soc_map.vh`. Bus, cầu APB, `soc_top` và firmware cùng lấy từ đây nên không lệch nhau.

## Y.3 Bus hệ thống `sys_bus`

Giao thức là valid/ready của lõi (`docs/spec/core.md` mục 5.1). Phản hồi đến ít nhất 1 chu kỳ sau khi yêu cầu được nhận. Timing diagram ở `docs/timing_bus.md`.

Các điểm thiết kế (bus_mem mục 4.1):

- **Cả bus chỉ có 1 yêu cầu chờ phản hồi.** Yêu cầu mới được nhận khi bus rảnh hoặc ngay trong chu kỳ có phản hồi. Với 1 master thì không mất chu kỳ nào so với nối thẳng, load liên tiếp vẫn 1 lệnh mỗi chu kỳ.
- **Trọng tài round-robin** giữa lõi (master 0) và DMA (master 1). Khi slave chưa nhận yêu cầu (wait state của SB, SH), quyền được giữ cho master đó. Nhờ vậy slave luôn thấy yêu cầu giữ nguyên tới khi nhận.
- **Lỗi bus riêng từng master** và bằng 0 khi không có phản hồi. Lõi đọc tín hiệu lỗi mà không AND với valid, nên bus phải tự chặn.
- **Không có đường tổ hợp từ ready của slave về valid của slave.** Điều này tránh vòng tổ hợp khi ghép nhiều slave.
- Địa chỉ không ánh xạ đi vào slave lỗi, trả lỗi ở chu kỳ sau. Lõi biến lỗi này thành access fault.

Tham số `N_MASTER` nhận 1, 2 hoặc 4. V1 dùng 2. Bản 4 master đã có sẵn cho V2.

## Y.4 Cầu APB `apb_bridge`

- Chuyển yêu cầu bus thành giao dịch APB3 hai pha SETUP và ACCESS, chờ `PREADY`, đưa `PSLVERR` về thành lỗi bus.
- 9 khe `PSEL`. `PADDR` là 12 bit offset trong khe.
- Cầu trả lỗi mà không tạo giao dịch APB khi: địa chỉ không thuộc khe nào, khe bị tắt bằng tham số (`APB_EN = 0`), hoặc truy cập không đủ word (`be != 4'b1111`).
- APB3 không có `PSTRB`, nên firmware truy cập ngoại vi bằng `lw` và `sw`. Ví dụ `putchar` phải ghi UART bằng `sw`.

Tắt một ngoại vi bằng tham số (`ENABLE_SPI`, `ENABLE_PWM`, `ENABLE_I2C`, `ENABLE_DMA`) thì `soc_top` không khởi tạo khối đó, nối khe về trạng thái rảnh và giữ chân ra ở mức nghỉ.

## Y.5 Bộ nhớ

### Macro SRAM

| Thông số | Giá trị |
| --- | --- |
| Tên | `sram_2k_macro` |
| Tổ chức | 1024 word × 32 bit = 4 KB, 1 cổng đọc ghi |
| Kích thước | 80 × 100 µm |
| Chân | `CLK`, `CEN`, `WEN` (tích cực thấp), `A[9:0]`, `D[31:0]`, `Q[31:0]` |
| Ghi theo byte | Không có |
| `CLK` tới `Q` | 1,20 ns |
| Setup, hold | Setup 0,30 đến 0,40 ns, hold 0,20 ns |
| Corner của `.lib` | Chỉ typical (1,0 V, 25 °C) |

Nguồn: macro mục 1 và mục 6.

### Wrapper (bus_mem mục 4.2)

- `sram_array` ghép 4 macro thành 16 KB. Bit địa chỉ cao chọn macro. Chỉ macro được chọn có `CEN = 0`, các macro khác tắt để tiết kiệm công suất.
- Mux chọn `Q` dùng bit chọn **đã chốt ở chu kỳ đọc**, vì `Q` ra ở chu kỳ sau.
- `sram_wrap` là slave của DMEM. Đọc và SW mất 1 chu kỳ. SB, SH phải đọc, sửa, ghi trong 2 chu kỳ vì macro không ghi theo byte.
- Lệnh ghi trả `rsp_rdata = 0`. Sau chu kỳ ghi, `Q` của macro thật giữ giá trị cũ chứ không phải dữ liệu vừa ghi, nên wrapper không dùng `Q` lúc đó.
- `imem_port` dùng chung 4 macro IMEM cho cổng lệnh và bus dữ liệu. Bus được ưu tiên, cổng lệnh dừng 1 chu kỳ. Lấy lệnh ở boot ROM không bị bus chặn.
- Boot ROM 1 KB chứa bootloader UART. Chân `gpio_i[0] = 0` thì nhảy thẳng về IMEM, bằng 1 thì nạp chương trình qua UART (`docs/boot.md`).

Mô hình macro ở nhà (`tb/models/sram_2k_macro.v`) có đúng tên và chân của macro thật. Nó cho `Q` thành X khi ghi, chặt hơn macro thật. Trên server GLS dùng model thật của PDK.

## Y.6 `soc_top`

### Reset (soc_top mục 4.1)

- `reset_sync` có 2 flop. Assert bất đồng bộ: `rst_n` xuống 0 thì `rst_n_sync` xuống 0 ngay. Deassert đồng bộ: `rst_n_sync` lên 1 ở cạnh lên thứ hai.
- Mọi khối dùng `rst_n_sync`, không khối nào nối thẳng `rst_n`.
- Hai flop là hai thanh ghi riêng chứ không gộp thành vector, vì gộp thì Verilator báo `SYNCASYNCNET`.
- `tb_soc` kiểm bộ đồng bộ trước khi chạy chương trình: nhả reset giữa chu kỳ thì `rst_n_sync` lên đúng ở cạnh thứ hai.

### Ngắt (soc_top mục 4.2)

| Cổng của lõi | Nối với |
| --- | --- |
| `irq_timer_i` | Timer, khi mtime ≥ mtimecmp |
| `irq_software_i` | Timer, thanh ghi MSIP |
| `irq_external_i` | IRQC, gom UART (bit 0), accelerator (bit 1), DMA (bit 4) |
| `mtime_i` | mtime của Timer, để CSR `time` đọc đúng |

IRQC do Phát viết (RTL-11), thanh ghi theo `soc_spec.md` mục 5.

### Tham số (soc_top mục 4.4)

| Tham số | Mặc định | Ý nghĩa |
| --- | --- | --- |
| `ENABLE_M` | 1 | RV32M |
| `ENABLE_WFI_SLEEP` | 1 | WFI cho lõi ngủ thật |
| `ENABLE_DMA` | 1 | DMA và master thứ 2 của `sys_bus` |
| `ENABLE_SPI`, `ENABLE_PWM`, `ENABLE_I2C` | 1 | Ngoại vi khe 3, 5, 4 |

Kích thước IMEM, DMEM lấy từ `soc_map.vh` (0 là 1 macro, 1 là 2 macro, 2 là 4 macro).

## Y.7 DMA (`dma_apb`, RTL-15)

- Chép `LEN` word từ `SRC` sang `DST`, địa chỉ tăng 4 sau mỗi word. Chép tiến từng word nên chồng vùng vẫn cho kết quả xác định.
- Mỗi word là một lệnh đọc rồi một lệnh ghi trên `sys_bus`, đủ 4 byte. Vì vậy DMA chép được giữa DMEM, IMEM và các bộ đệm word của accelerator.
- Lệnh kế tiếp phát ngay trong chu kỳ có phản hồi. Khi chỉ có DMA dùng bus, mỗi word mất 2 chu kỳ.
- Lỗi bus dừng DMA với `ERR = 1` và `DONE = 1`. Ngắt qua IRQC bit 4.

Hiệu năng trong `dma.S` (soc_top mục 4.5):

| Cách chép 64 word DMEM sang DMEM | Số chu kỳ |
| --- | --- |
| Vòng lặp `lw`, `sw` của lõi | 448 |
| DMA, lõi đọc `STATUS` liên tục để chờ | 268 |
| DMA, lõi chờ bằng ngắt | Gần 2 chu kỳ mỗi word |

Khi lõi đọc `STATUS` liên tục, hai master tranh nhau một bus chỉ có 1 yêu cầu chờ, nên DMA chậm lại. Chờ bằng ngắt thì DMA gần như có bus riêng.

## Y.8 Kiểm chứng phần hệ thống

| Lệnh | Kiểm gì | Kết quả |
| --- | --- | --- |
| `make lint-bus` | Verilator `-Wall`, 13 cấu hình | 0 warning |
| `make lint-soc` | 9 cấu hình của `soc_top` | 0 warning |
| `make unit-bus` | `sys_bus`, `apb_bridge`, `sram_wrap`, `imem_port`, `dma_apb` | PASS mọi lần chạy |
| `make fw-bus` | Lõi thật chạy trên bus và macro mô phỏng | 124/124 PASS |
| `make fw-soc` | `soc.S`, `dma.S`, `spi_pwm.S`, `i2c.S`, `bus.S`, riscv-tests trên `soc_top` | 131/131 PASS |
| `make sim-boot` | Nạp chương trình qua UART | PASS |
| GLS trên server | Netlist chính thức, Xcelium | 71/71 PASS, cả SDF sau layout và hai góc max, min (`docs/gls_soc.md`) |

Nguồn: bus_mem mục 5, soc_top mục 5, `docs/regression.md`.

Các testbench đơn vị dùng slave có wait state và trễ ngẫu nhiên, so dữ liệu và lỗi với mô hình tham chiếu. `tb_sys_bus` kiểm thứ tự round-robin: khi nhiều master cùng chờ, người thắng phải là master đang chờ đầu tiên sau master vừa được nhận. Bản trọng tài ưu tiên cố định thì FAIL. `tb_dma_apb` chạy 200 lần chép ngẫu nhiên có chồng vùng.

**Cấy lỗi** để kiểm độ nhạy của testbench:

| Phần | Số lỗi cấy | Bắt được |
| --- | --- | --- |
| Bus, cầu APB, wrapper, `imem_port`, boot ROM | 22 | 21 (lỗi còn lại tương đương về logic) |
| DMA và phần nối DMA | 15 | 15 |
| `soc_top`, `reset_sync`, IRQC | 22 | 22 |
| Phần nối I2C | 4 | 4 |

Lỗi không bắt được là "chốt bit chọn macro cả khi ghi". Lỗi này tương đương về logic, vì sau chu kỳ ghi wrapper không dùng `Q`.

## Y.9 Ràng buộc thời gian (`soc.sdc`)

Một file SDC dùng chung cho Genus, Innovus, Tempus và OpenSTA. Mỗi ràng buộc có chú thích lý do ngay trong file (soc_top mục 4.7).

| Ràng buộc | Giá trị | Lý do |
| --- | --- | --- |
| Clock `clk` | Biến `SOC_PERIOD`, duty 50% | Một miền clock. Tổng hợp 9 ns, signoff 10 ns |
| Uncertainty | Setup 0,15 ns, hold 0,08 ns | Như Lab 01 |
| Clock transition | 0,08 ns | Chỉ dùng trước CTS |
| Input delay | Max 24% chu kỳ, min 0,3 ns | Như Lab |
| Output delay | Max 20% chu kỳ, min 0,2 ns | Mọi ngõ ra đều lấy từ flop |
| Input slew, output load | `set_input_transition 0.1`, `set_load -pin_load 0.05` | Không ghi tên cell, để chạy được cả GPDK45 lẫn Nangate45 |
| Reset | `set_false_path -from rst_n` | `rst_n` chỉ vào 2 flop của `u_rst`. Đường từ `u_rst` tới chân reset các flop là đường thường, kiểm recovery và removal |
| Chân vào bất đồng bộ | False path cho `gpio_i`, `uart_rx`, `i2c_scl_i`. False path hold cho `spi_miso`, `i2c_sda_i` | Xem dưới |
| Design rules | `set_max_transition 0.5`, `set_max_fanout 32` | Để Genus buffer mạng reset |

False path ở chân vào thêm ngày 19/11. Lần STA nhiều corner đầu tiên báo 50 đường hold -0,199 ns ở view `av_hold_slow`, đều từ chân vào. Đây là vi phạm giả:

- `gpio_i`, `uart_rx` bất đồng bộ, đi thẳng vào bộ đồng bộ 2 flop.
- `spi_miso` chỉ đổi ở sườn SCLK ngược với sườn lấy mẫu, `i2c_sda_i` chỉ đổi khi SCL thấp. Cả hai đổi sau sườn lấy mẫu ít nhất 1 chu kỳ clock, nên vẫn kiểm setup nhưng bỏ kiểm hold.

Sửa bằng SDC, không phải tổng hợp hay PnR lại. Sau khi sửa, 0 vi phạm ở cả 4 view (sta mục 6).

## Y.10 Tổng hợp Genus

### Flow (`syn/scripts/synth_soc.tcl`)

Theo Lab 01: kiểm trước tổng hợp, `syn_generic`, `syn_map`, `syn_opt`, kiểm sau tổng hợp, ghi file.

Các điểm riêng của SoC:

- Đọc `.lib` của macro cùng thư viện cell. Macro là hộp đen có timing.
- **Cấm scan flop hai lớp.** Lớp 1: mọi cell `SDFF*` bị `dont_use`. Lớp 2: sau tổng hợp tìm `SDFF*` trong netlist, có thì báo ERROR.
- **Đếm macro.** Netlist phải có đúng 8 `sram_2k_macro`, không thì ERROR.
- **Giữ mọi flop** (tắt gộp flop, xóa flop hằng, xóa flop không tải) để LEC so được 1:1 với RTL. Giữ flop tăng diện tích 0,56%.
- **Clock gating** bật trước `elaborate`, tối thiểu 4 flop mỗi ICG.
- **Mạng reset có buffer.** Genus mặc định coi chân reset bất đồng bộ là ideal, nên flop `u_rst` lái thẳng khoảng 3 500 chân, recovery -25 ns (30/10). Đặt `ideal_seq_async_pins false` cùng `set_max_fanout 32` thì Genus dựng cây buffer, flop chỉ còn lái 7 cell đầu cây, recovery +18,3 ns (31/10).

### Lịch sử netlist (sta mục 1)

| Ngày | Netlist | Flop / ICG | Setup | Recovery | Removal | Cell chuẩn (µm²) |
| --- | --- | --- | --- | --- | --- | --- |
| 29/10 | Genus đầu tiên | 3574 / 112 | +2,179 | Chưa kiểm | Chưa kiểm | 52 757 |
| 30/10 | Giữ flop cho LEC | 3663 / 115 | +2,071 | -25,261 | +7,022 | 53 408 |
| 31/10 | Mạng reset có buffer | 3663 / 115 | +2,392 | +18,292 | +0,006 | 53 889 |
| 12/11 | Có DMA, SPI, PWM, I2C | 4079 / 137 | +0,529 | +18,281 | +0,028 | 58 843 |
| 14/11 | **Chính thức**, Genus 9 ns, Tempus 10 ns | 4068 / 136 | +0,978 | +8,677 | +0,020 | 60 188 |

Các dòng tới 12/11 ở 20 ns. Từ 30/10 setup, recovery, removal là số Tempus. Slack tính bằng ns.

### Quét chu kỳ tìm F_max (STA-03, sta mục 4)

| Chu kỳ (ns) | MHz | WNS | Cell chuẩn (µm²) | Đường găng |
| --- | --- | --- | --- | --- |
| 10 | 100 | +3,7 ps | 59 624 | IMEM → `if_pc_q` |
| 9 | 111 | +0,7 ps | 60 188 | `u_muldiv` → `wb_result_q` |
| 5 | 200 | 0 | 65 708 | IMEM → `if_pc_q` |
| 4,5 | 222 | -0,208 ns | 70 722 | IMEM → chân `CEN` của macro IMEM |

**F_max sau tổng hợp khoảng 200 MHz.** Đường găng luôn nằm trong lõi và đi qua macro IMEM. Ở 4,5 ns đường đi từ `Q` của macro IMEM, qua ALU và so sánh nhánh, quay lại chân `CEN` của chính macro đó. Macro chiếm 1,20 ns ở đầu và 0,40 ns setup ở cuối (macro mục 6).

### Clock gating (sta mục 5)

Cùng RTL, cùng 9 ns, chỉ khác `CG`:

| Chỉ số | CG=0 | CG=1 | Chênh lệch |
| --- | --- | --- | --- |
| Cell chuẩn (µm²) | 66 337 | 60 188 | **-9,3%** |
| Flop được gate | 0 | 3880/4068 (95,4%) | |
| Công suất Genus (mW) | 2,062 | 0,817 | **-60,4%** |

Diện tích giảm vì 136 ICG thay cho khoảng 3 900 mux hồi tiếp của flop có enable. Công suất giảm chủ yếu ở phần internal của flop (1,361 xuống 0,347 mW). Số công suất dùng activity mặc định, chỉ để so hai bản.

### Tổng hợp từng khối (STA-02, sta mục 3)

Chu kỳ 20 ns, clock gating bật. Diện tích `imem_port`, `sram_wrap` gồm 4 macro.

| Khối | Diện tích (µm²) | Flop | ICG |
| --- | --- | --- | --- |
| `sys_bus` | 585,2 | 3 | 0 |
| `apb_bridge` | 1 435,0 | 94 | 4 |
| `dma_apb` | 2 318,8 | 191 | 7 |
| `imem_port` | 33 649,8 (logic 1 649,8) | 38 | 1 |
| `sram_wrap` | 32 725,5 (logic 725,5) | 5 | 0 |
| `irqc_apb` | 105,0 | 6 | 1 |

Phần logic của bus và bộ nhớ nhỏ: `sys_bus`, `apb_bridge` và logic hai wrapper cộng lại khoảng 4 400 µm², khoảng 7% cell chuẩn của SoC. Mọi khối: 0 scan flop, 0 latch, 0 unconstrained, setup đạt.

## Y.11 STA Tempus

### Chọn chu kỳ (STA-04, sta mục 5)

Tempus trước layout, clock lý tưởng:

| Netlist | SDC | Setup WNS (số đường vi phạm) |
| --- | --- | --- |
| 9 ns | 9 ns | -0,022 (31) |
| 9 ns | 10 ns | **+0,978 (0)** |
| 10 ns | 10 ns | -0,009 (1) |

Netlist tổng hợp ở 10 ns đã âm ngay trước PnR. Netlist 9 ns kiểm ở 10 ns dư gần 1 ns. **Chốt: tổng hợp và PnR ở 9 ns, signoff ở 10 ns (100 MHz).** Biên 1 ns dành cho delay dây và skew clock.

Hold trước CTS có khoảng 1 200 đường vi phạm, xấu nhất -0,141 ns, ở chân `CEN` của macro IMEM và các cặp flop nối thẳng. Đây là hold với clock lý tưởng. Innovus sửa sau CTS.

### Sau layout (STA-05, STA-06, sta mục 6)

Tempus đọc netlist và SPEF của Innovus, clock propagated. `VIEWS=cross` kiểm 4 view: setup và recovery ở slow và fast, hold và removal ở fast và slow. Server chỉ có `.lib` slow và fast cho cell chuẩn, một corner RC, và macro chỉ có corner typical. Đây là mức nhiều corner tối đa với PDK hiện có.

| Layout | Chu kỳ | Setup | Hold | Recovery | Removal |
| --- | --- | --- | --- | --- | --- |
| `_p9` sau CTS, 4 view | 10 ns | +0,984 | +0,020 | +7,378 | +0,019 |
| `_p9` sau route, 4 view | 10 ns | +0,977 | +0,020 | +7,434 | +0,023 |
| **Layout cuối `route_trim`, 4 view (signoff)** | **10 ns** | **+0,977** | **+0,020** | **+7,434** | **+0,023** |

0 vi phạm ở mọi loại kiểm. Setup sau layout (+0,977) gần bằng trước layout (+0,978), nghĩa là delay dây và skew nằm gọn trong biên 1 ns.

**F_max sau layout.** Tempus trên SPEF sau route ở 9, 8,5 và 8 ns cho setup -0,023, -0,523, -1,023 ns trên cùng một đường găng. Chu kỳ nhỏ nhất 9,023 ns, **F_max sau layout khoảng 110,8 MHz**. Signoff 100 MHz dư khoảng 10%.

Không lấy 200 MHz và 110,8 MHz để tính mức suy giảm do layout. Hai số đo trên hai netlist khác nhau: số 200 MHz là netlist tổng hợp riêng ở 5 ns, số 110,8 MHz là netlist 9 ns đã đi qua layout (`docs/eva03_ppa.md` mục 3).

Đường găng sau layout ở 10 ns: từ `Q` của macro IMEM bank 3 tới `u_muldiv.p_lo_q_reg[48]`. Removal xấu nhất ở chân `RN` của `u_muldiv.p_hi_q_reg[33]`.

### Removal của mạng reset

Removal luôn dương nhưng biên mỏng qua mọi bước:

| Bước | Removal (ps) |
| --- | --- |
| Trước layout (12/11) | 28 |
| Route thử (12/11) | 29 |
| `_p9` sau CTS | 19 |
| Layout cuối | 23 |

Removal dương ở cả 4 view, nhưng biên chỉ khoảng 20 ps nên được theo dõi ở mọi lần STA.

## Y.12 Các quyết định chính

| # | Quyết định | Lý do | Phương án đã loại |
| --- | --- | --- | --- |
| 1 | Bus valid/ready, tối đa 1 yêu cầu chờ | Đơn giản, luôn đúng thứ tự, không mất chu kỳ với 1 master | Bus nhiều yêu cầu chờ (cần hàng đợi phản hồi theo master) |
| 2 | Round-robin, giữ quyền khi slave chưa nhận | Không đói master, slave thấy yêu cầu ổn định | Ưu tiên cố định (DMA có thể chiếm bus) |
| 3 | Ngoại vi qua APB3, truy cập theo word | Cầu nhỏ (1 435 µm²), ngoại vi theo khuôn chung | Đưa ngoại vi lên bus chính (thêm slave, thêm mux) |
| 4 | Địa chỉ không ánh xạ trả lỗi | Firmware sai bị bắt bằng access fault | Bỏ qua lệnh ghi, đọc ra 0 |
| 5 | SB, SH đọc sửa ghi 2 chu kỳ | Macro không ghi theo byte | Đổi macro (không có trong PDK) |
| 6 | IMEM dùng chung cho lệnh và dữ liệu, bus ưu tiên | Ghi được IMEM để nạp chương trình và chạy riscv-tests | IMEM chỉ đọc (không nạp được qua UART) |
| 7 | Bộ đồng bộ reset 2 flop, assert bất đồng bộ | Nhả reset đồng bộ, STA kiểm được recovery và removal | Reset đồng bộ hoàn toàn (thêm logic vào đường dữ liệu) |
| 8 | Một file SDC cho mọi tool | Không lệch ràng buộc giữa tổng hợp, PnR và STA | SDC riêng cho mỗi tool |
| 9 | Tổng hợp 9 ns, signoff 10 ns | Netlist 10 ns đã âm trước PnR, 9 ns để lại biên 1 ns cho layout | Tổng hợp và signoff cùng 10 ns |
| 10 | Clock gating bật | -9,3% diện tích, -60,4% công suất Genus | Không gate (mux hồi tiếp ở 3 900 flop) |

Cột "Phương án đã loại" là nháp, nhóm chưa ghi các phương án này vào nhật ký quyết định. Cần Phát xác nhận trước khi đưa vào report.

## Y.13 Giới hạn đã biết

- Macro chỉ có `.lib` corner typical, nên mọi đường qua macro lạc quan hơn thực tế ở corner slow. Đường găng của V1 đều bắt đầu từ macro IMEM.
- Bus chỉ có 1 yêu cầu chờ. Khi lõi và DMA cùng dùng bus, mỗi bên chậm lại. Với hai lõi ở V2 thì đây là điểm nghẽn, cần crossbar.
- Removal của mạng reset chỉ dư 19 đến 23 ps sau layout.
- GPIO và SPI chưa có ngắt ở V1, bit 2, 3 của IRQC nối 0. I2C chưa có clock stretching.
- Uncertainty setup 0,15 ns của SDC vẫn áp dụng sau CTS, trong khi Tempus đã tính skew thật từ cây clock. Skew bị tính hai lần, nên số signoff hơi bi quan.
- Tempus báo `SPEF-1152` ở net `i2c_scl_i`. Port này không có tải vì I2C chưa dùng `scl_i`, nên SPEF thiếu kết nối. Chỉ ảnh hưởng đường vào I2C qua bộ đồng bộ.
