# Chương Y. Hệ thống SoC: bus, bộ nhớ, `soc_top`, DMA, SDC, tổng hợp và STA

**Bản nháp (V2-18).** Chương này tả phần hệ thống quanh lõi: bus, bộ nhớ, `soc_top`, DMA, ràng buộc thời gian, tổng hợp Genus và STA Tempus. Mục Y.1 đến Y.13 là V1, mục Y.14 là V2. Mọi con số có ghi file nguồn trong repo. Số chính thức là số chạy ở trường (GPDK45, Genus 21.10, Tempus 23.14). Số chạy ở nhà (Yosys, Nangate45, OpenSTA) chỉ để xem xu hướng.

Quy ước dẫn nguồn:

- "bus_mem mục x" là `docs/design/bus_and_memory.md`, "soc_top mục x" là `docs/design/soc_top_integration.md`.
- "sta mục x" là `docs/implementation/timing_results.md`, "macro mục x" là `docs/design/sram_macro_flow.md`.
- Đặc tả SoC ở `docs/spec/soc_spec.md`, thanh ghi ngoại vi ở `docs/spec/periph.md`.

V1 là RTL của tag `v1-signoff`, layout cuối `route_trim`, signoff 100 MHz (STA-06).

## Y.1 Tổng quan

![Các khối trên layout](../figures/s63eco3_blocks_drawn.png)

*Hình Y.1. Cell chuẩn tô màu theo khối trên layout cuối `s63eco3`. Đỏ là lõi, lục lam là accelerator, cam là DMA, các màu xanh lá, hồng, vàng nhạt và trắng là ngoại vi, hồng tím là bus và APB, vàng là boot ROM, xám là buffer. Các ô lớn là 8 macro SRAM.*

Sơ đồ nối (soc_top mục 3):

![Kiến trúc tổng thể SoC](../figures/soc_arch.svg)

*Hình Y.2. Kiến trúc tổng thể `soc_top`, cấu hình một lõi mặc định của V2. Khe APB theo `rtl/bus/soc_map.vh`, khe 9 và 10 được thêm ở V2. Hình sinh từ `docs/figures/soc_arch.py`.*

Chip có một miền clock `clk` và một reset ngoài `rst_n` tích cực thấp. Tổng cộng 109 chân tín hiệu: GPIO 32 bit (vào, ra, cho phép ra), UART, SPI, PWM, I2C open drain (soc_top mục 2).

Bộ nhớ gồm 8 macro `sram_2k_macro` (4 KB mỗi macro): IMEM 16 KB và DMEM 16 KB. Boot ROM 1 KB làm bằng logic.

## Y.2 Bản đồ địa chỉ

![Bản đồ địa chỉ](../figures/addr_map.svg)

*Hình Y.3. Bản đồ địa chỉ của cấu hình một lõi mặc định V2, theo `rtl/bus/soc_map.vh`. Hình sinh từ `docs/figures/addr_map.py`.*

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
- Boot ROM 1 KB chứa bootloader UART. Chân `gpio_i[0] = 0` thì nhảy thẳng về IMEM, bằng 1 thì nạp chương trình qua UART (`docs/design/boot_rom_and_loader.md`).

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
| GLS trên server | Netlist chính thức, Xcelium | 71/71 PASS, cả SDF sau layout và hai góc max, min (`docs/implementation/gate_level_simulation.md`) |

Nguồn: bus_mem mục 5, soc_top mục 5, `docs/verification/regression.md`.

Các testbench đơn vị dùng slave có wait state và trễ ngẫu nhiên, so dữ liệu và lỗi với mô hình tham chiếu. `tb_sys_bus` kiểm thứ tự round-robin: khi nhiều master cùng chờ, người thắng phải là master đang chờ đầu tiên sau master vừa được nhận. Bản trọng tài ưu tiên cố định thì FAIL. `tb_dma_apb` chạy 200 lần chép ngẫu nhiên có chồng vùng.

**Cấy lỗi** để kiểm độ nhạy của testbench:

| Phần | Số lỗi cấy | Bắt được |
| --- | --- | --- |
| Bus, cầu APB, wrapper, `imem_port`, boot ROM | 22 | 21 (lỗi còn lại tương đương về logic) |
| DMA và phần nối DMA | 15 | 15 |
| `soc_top`, `reset_sync`, IRQC | 22 | 22 |
| Phần nối I2C | 4 | 4 |

Lỗi không bắt được là "chốt bit chọn macro cả khi ghi". Lỗi này tương đương về logic, vì sau chu kỳ ghi wrapper không dùng `Q`.

### Code coverage của `soc_top` (V1)

Coverage được đo bằng Verilator trên `tb_soc` với 74 chương trình (`make cov-soc`), RTL V1 ngày 17/11. SYSCTRL và CRC32 được thêm ở V2 nên chưa có trong lần đo này, số của V2 ở mục kế tiếp. Accelerator được kiểm thêm bằng UVM và functional coverage, xem mục W.2.

Toàn `soc_top`: Line 95,4% (354/371), toggle 80,4% (18 112/22 532).

| Khối | Line | Toggle |
| --- | ---: | ---: |
| `rv32_core` | 98,0% | 81,0% |
| `rv32_alu`, `rv32_lsu_align`, `rv32_muldiv` | 100% | 100% / 100% / 99,9% |
| `rv32_decoder` | 92,0% | 99,5% |
| `rv32_csr` | 96,4% | 55,0% |
| `rv32_btb` | 100% | 43,1% |
| `sys_bus`, `apb_bridge`, `sram_wrap` | 100% | 94,6% / 95,4% / 99,3% |
| `dma_apb` | 95,0% | 64,1% |
| `accel_wrapper`, `accelerator_top`, `pe` | 95,0% / 87,5% / 100% | 98,0% / 99,9% / 99,3% |
| `timer_apb`, `gpio_apb`, `irqc_apb` | 100% | 68,2% / 95,9% / 64,2% |
| `uart_apb` | 90,0% | 65,7% |
| `spi_apb`, `pwm_apb`, `i2c_apb` | 87,5% / 90,0% / 82,4% | 59,5% / 34,1% / 61,2% |

Toggle thấp ở một số khối chủ yếu do các bit cao của bộ đếm và thanh ghi rộng không lật trong các chương trình kiểm thử. Phân tích từng dòng chưa phủ ở `docs/verification/regression.md`.

### Code coverage và SVA của bản V2

Đo ngày 17/12 trên RTL V2 nộp (một lõi 3 tầng, không có khối EXTRA), cũng bằng `make cov-soc`. 88/88 chương trình PASS: 82 chương trình đã chạy GLS có SDF, 5 test biên thêm ngày 10/12, và `cov_gaps.S` viết riêng cho các tình huống còn thiếu (DMA đọc gặp lỗi, lỗi lấy lệnh, lệnh SYSTEM không hợp lệ, UART tắt cả hai chiều, DMA tranh bus với `sb` và `sh`).

| Bộ test | Line | Toggle |
| --- | ---: | ---: |
| 82 chương trình của GLS | 95,4% (772/809) | 79,9% (19 281/24 130) |
| Đủ 88 chương trình | **96,9%** (784/809) | **81,0%** (19 539/24 130) |

Bản Verilator của lần đo này (5.055) chia điểm line khác lần đo V1, nên không so trực tiếp phần trăm line giữa hai bảng.

| Khối | Line | Toggle |
| --- | ---: | ---: |
| `rv32_core` | 98,6% | 82,7% |
| `rv32_alu`, `rv32_lsu_align`, `rv32_muldiv` | 100% / 100% / 93,8% | 100% |
| `rv32_decoder` | 97,0% | 99,5% |
| `rv32_csr` | 96,4% | 58,4% |
| `rv32_btb` | 100% | 43,9% |
| `sys_bus`, `apb_bridge`, `sram_wrap` | 100% / 95,7% / 100% | 86,4% / 95,1% / 99,5% |
| `dma_apb` | 100% | 66,2% |
| `accel_wrapper`, `accelerator_top`, `pe` | 98,1% / 92,9% / 100% | 98,7% / 100% / 100% |
| `timer_apb`, `gpio_apb`, `irqc_apb` | 97,1% / 100% / 100% | 57,3% / 86,1% / 72,1% |
| `sysctrl_apb`, `crc32_apb` | 100% | 97,4% / 94,6% |
| `uart_apb` | 91,5% | 68,1% |
| `spi_apb`, `pwm_apb`, `i2c_apb` | 97,4% / 92,9% / 94,3% | 69,8% / 36,4% / 63,8% |

Còn 12 dòng chưa chạy tới. 7 dòng là `default` không tới được, 1 dòng chỉ dùng khi `ENABLE_HPM = 1`. 4 dòng còn lại là tình huống thật của UART (chờ đường dây sau khung lỗi) và I2C (STOP đứng riêng, START kèm READ).

**SVA.** `tb/sva/soc_sva.sv` gắn assertion vào `sys_bus`, `apb_bridge`, `rv32_core`, `dma_apb`, `sysctrl_apb` và `uart_fifo` bằng `bind`, không sửa RTL. Các assertion kiểm luật valid/ready của bus, giao thức APB3, lệnh ghi `x0`, PC sau trap, xử lý lỗi của DMA, khoá boot, watchdog và FIFO. Cả 88 chương trình không có vi phạm nào. Hai tình huống chưa từng xảy ra trong lần chạy này: APB có wait state (mọi slave đều có `PREADY = 1`) và lấy dữ liệu khi FIFO rỗng.

Cấy 14 lỗi vào bản sao RTL, SVA bắt 12. Trong đó 2 lỗi chỉ SVA thấy, còn các test tự kiểm mức SoC vẫn PASS: lỗi bus trả `rdata` khác 0, và FIFO UART nhận khi đầy. Hai lỗi SVA không bắt được thì `tb_sys_bus` và `tb_apb_bridge` bắt được.

Nguồn: `docs/verification/regression.md`, `appendix/cov_soc_v2/`.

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

![Lưu đồ từ RTL tới GDS](../figures/flow_rtl2gds.svg)

*Hình Y.4. Lưu đồ từ RTL tới GDSII và các bước kiểm tra sau mỗi giai đoạn. Hình sinh từ `docs/figures/flow_rtl2gds.py`.*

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

Không lấy 200 MHz và 110,8 MHz để tính mức suy giảm do layout. Hai số đo trên hai netlist khác nhau: số 200 MHz là netlist tổng hợp riêng ở 5 ns, số 110,8 MHz là netlist 9 ns đã đi qua layout (`docs/evaluation/ppa_results.md` mục 3).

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

## Y.13 Giới hạn đã biết

- Macro chỉ có `.lib` corner typical, nên mọi đường qua macro lạc quan hơn thực tế ở corner slow. Đường găng của V1 đều bắt đầu từ macro IMEM.
- Bus chỉ có 1 yêu cầu chờ. Khi lõi và DMA cùng dùng bus, mỗi bên chậm lại. Với hai lõi ở V2 thì đây là điểm nghẽn, cần crossbar.
- Removal của mạng reset chỉ dư 19 đến 23 ps sau layout.
- GPIO và SPI chưa có ngắt ở V1, bit 2, 3 của IRQC nối 0. I2C chưa có clock stretching.
- Uncertainty setup 0,15 ns của SDC vẫn áp dụng sau CTS, trong khi Tempus đã tính skew thật từ cây clock. Skew bị tính hai lần, nên số signoff hơi bi quan.
- Tempus báo `SPEF-1152` ở net `i2c_scl_i`. Port này không có tải vì I2C chưa dùng `scl_i`, nên SPEF thiếu kết nối. Chỉ ảnh hưởng đường vào I2C qua bộ đồng bộ.

## Y.14 Bản V2

![Tần số, diện tích và năng lượng của các layout đã thử](../figures/layout_tradeoff.svg)

*Hình Y.5. Diện tích cell chuẩn và năng lượng mỗi lệnh theo tần số của bản nộp s63eco3 và bảy layout cùng RTL (khảo sát 13/12, `docs/evaluation/ppa_results.md` mục 10.2). Với sáu layout hold còn âm, tần số chỉ tính theo setup và không phải tần số sign-off. `opt46` chưa đo công suất. Hình sinh từ `docs/figures/layout_tradeoff.py`.*

Các mục trên tả V1. Mục này tả phần hệ thống, tổng hợp và STA của V2. Phần lõi và hai lõi ở mục X.11, ngoại vi mới, LEC, IR và Pegasus ở mục Z.9, PnR ở chương W.

V2 là RTL đóng băng ở commit `31de447`: một lõi 3 tầng, thư viện chuẩn, 8 macro. Quy ước dẫn nguồn thêm cho mục này:

- "map mục x" là `docs/spec/v2_map.md`, "ppa mục x" là `docs/evaluation/ppa_survey.md`, "eva mục x" là `docs/evaluation/ppa_results.md`.
- "gls mục x" là `docs/implementation/gate_level_simulation.md`, "power mục x" là `docs/implementation/power_results.md`.
- `base` là uncertainty của `soc.sdc` (setup 0,15 ns, hold 0,08 ns). `unc` là uncertainty chỉ còn jitter (0,05 và 0,03 ns).

### Y.14.1 Thay đổi ở bus, bộ nhớ và `soc_top`

| Phần | V1 | V2 (bản nộp) | Nguồn |
| --- | --- | --- | --- |
| Khe APB | 9 | 12, thêm SYSCTRL (khe 9) và CRC32 (khe 10). Khe 11 (spinlock, mailbox) trả lỗi khi chỉ có một lõi | soc_top mục 4.3 |
| Nguồn ngắt của IRQC | 5 bit, dùng 3 (UART, accelerator, DMA) | 7 bit, thêm GPIO (bit 2), SPI (bit 3), watchdog (bit 5). Bit 6 (mailbox) bằng 0 khi chỉ có một lõi | soc_top mục 4.2 |
| Reset | `rst_n` vào `u_rst` | `rst_n` AND với `wdt_rst_n` của watchdog rồi vào `u_rst`. Thêm bộ đồng bộ `u_rst_por` để reset do watchdog không xoá `RESET_CAUSE` | soc_top mục 4.1 |
| Ghi IMEM từ bus dữ liệu | Luôn được | `BOOT_LOCK = 1` thì lệnh ghi bị bỏ, không báo lỗi bus | soc_top mục 4.3 |
| Macro SRAM | 8 | 8 (9 khi bật lõi 2) | map mục 7.1 |

`wdt_rst_n` lấy từ flop, nên đường vào `u_rst` được kiểm recovery và removal như các đường reset khác. Ràng buộc trong `soc.sdc` không đổi so với V1, chỉ đổi chu kỳ và chú thích.

### Y.14.2 Bus cho cấu hình hai lõi (`CORE1=1`)

Hai lõi là phần mở rộng, không nằm trong bản nộp. Phần bus làm như sau (map mục 7):

- **Dùng lại `sys_bus` với 4 cổng master:** lõi 1, DMA, lõi 2 và một cổng bỏ trống. Trọng tài round-robin giữ nguyên.
- **Thêm slave IMEM1** 4 KB ở `0x0000_8000`. Lõi 1 chép chương trình của lõi 2 vào đây qua bus dữ liệu.
- **`imem_port` có thêm `BASE` và `BOOT_EN`**, nên IMEM1 dùng lại đúng khối này, chỉ dời cửa sổ lấy lệnh và bỏ boot ROM.
- **Mỗi lõi có cổng lệnh riêng** vào IMEM của mình, không đi qua `sys_bus`. Chỉ truy cập dữ liệu mới tranh bus.
- **Spinlock nguyên tử nhờ bus.** Bus chỉ có 1 yêu cầu chờ, nên đọc khoá và chiếm khoá là một giao dịch, không cần phần mở rộng A.

Crossbar chưa làm. Bus chỉ có 1 yêu cầu chờ nên hai lõi và DMA truy cập dữ liệu xen nhau, không song song.

Kiểm chứng:

| Kiểm tra | Kết quả | Nguồn |
| --- | --- | --- |
| `make unit-bus`, có `tb_sys_bus` 4 master và IMEM1 | 11/11 PASS | bus_mem mục 5 |
| `make fw-soc`, một lõi | 156 PASS, 0 FAIL | Mục X.11 |
| `make fw-soc CORE1=1` | 172 PASS, 0 FAIL | Mục X.11 |
| GLS zero delay, netlist Genus một lõi | 79/79 PASS | sta mục 10.6 |
| GLS zero delay, netlist Genus hai lõi (9 macro) | 85/85 PASS, gồm 6 bài `dual_*` | sta mục 10.6 |

### Y.14.3 Chọn lõi 3 tầng hay 5 tầng

Hai lõi được tổng hợp trong cùng `soc_top`, cùng thư viện chuẩn và cùng flow (sta mục 8.4, chốt 04/12):

| Chỉ số | Lõi 3 tầng | Lõi 5 tầng (`MUL_PIPE=1`) |
| --- | ---: | ---: |
| Chu kỳ nhỏ nhất sau tổng hợp (ns) | khoảng 4,8 | khoảng 4,12 |
| Diện tích `soc_top` gồm macro (nghìn µm²) | 135,4 | 144,5 đến 145,7 |
| Chu kỳ CoreMark so với lõi 3 tầng | 1 | 1,18 đến 1,21 |

Lõi 5 tầng nhanh hơn khoảng 16% về tần số nhưng chạy thêm 18 đến 21% chu kỳ. Tính ra lõi 3 tầng nhỉnh hơn 1 đến 4% ở CoreMark và nhỏ hơn khoảng 7%. **Nhóm giữ lõi 3 tầng**, lõi 5 tầng là phần khảo sát.

### Y.14.4 Tổng hợp Genus V2-12

Chu kỳ 6,667 ns (150 MHz), so với RTL của V1 tổng hợp ở cùng chu kỳ (sta mục 10.1):

| Chỉ số | V1 ở 6,667 ns | V2-12 |
| --- | ---: | ---: |
| WNS (ps) | +0,2 | +0,1 |
| Flop / ICG | 4068 / 136 | 4276 / 142 |
| Scan flop, latch | 0, 0 | 0, 0 |
| Cell chuẩn (µm²) | 61 363 | 64 419 (+5,0%) |
| Công suất Genus, activity mặc định (mW) | 1,066 | 1,092 |

- Cell chuẩn tăng do khối mới và ngắt thêm vào ở mục Y.14.1.
- Netlist của bản nộp `s63eco3` tổng hợp lại cùng RTL ở 6,3 ns: WNS +0,5 ps, vẫn 4276 flop và 142 ICG, 0 scan flop, 0 latch, cell chuẩn 64 784 µm² (+0,6% so với V2-12), công suất Genus 1,122 mW với activity mặc định (`appendix/signoff_s63eco3/genus_6p3/`).
- Đường găng vẫn từ macro IMEM tới `if_pc_q`, giống V1.
- LEC RTL với netlist: 4170 Equivalent, 0 Non-equivalent, 115 Abort. Các điểm Abort chỉ nằm ở bộ nhân chia và `u_apb` (sta mục 10.6).

**Thử thư viện HVT và LVT** trên cùng RTL và chu kỳ (sta mục 10.5):

| Chỉ số | Chuẩn | HVT | LVT |
| --- | ---: | ---: | ---: |
| WNS (ps) | +0,1 | 0,0 | +0,4 |
| Diện tích gồm macro (µm²) | 128 419 | 133 068 (+3,6%) | 126 288 (-1,7%) |
| Leakage (mW) | 0,0110 | 0,0106 (-3,8%) | 0,0164 (+48,9%) |
| Tổng công suất Genus (mW) | 1,092 | 0,888 (-18,7%) | 1,139 (+4,3%) |

- HVT giảm công suất chủ yếu ở phần động. Leakage chỉ giảm 3,8%, vì phần lớn leakage nằm ở 8 macro SRAM và HVT không thay được macro.
- LVT không có lợi ở 150 MHz. LVT chỉ đáng dùng khi cần chu kỳ ngắn hơn: lõi 3 tầng có LVT đạt khoảng 3,61 ns sau tổng hợp, so với khoảng 4,8 ns của thư viện chuẩn (sta mục 8.4 và 9.2).
- Công suất ở đây là Genus với activity mặc định, chỉ để so tương đối.
- Bản nộp giữ thư viện chuẩn. Dùng HVT hay LVT thì phải sửa cả MMMC, LEF, map GDS và netlist LVS.

### Y.14.5 STA từ trước layout tới sau layout

Tempus 4 view, uncertainty `base`, đơn vị ns:

| Bước | Chu kỳ | Setup | Hold | Recovery | Removal | Nguồn |
| --- | ---: | ---: | ---: | ---: | ---: | --- |
| V2-12 trước layout, clock lý tưởng | 6,667 | -0,036 | -0,144 | +5,188 | -0,041 | sta mục 10.2 |
| V2-13 sau route (`_v2_12`) | 6,667 | -0,112 | +0,011 | +3,966 | +0,027 | sta mục 10.7 |
| **V2-13 sau route (`_v2_12`)** | **6,8** | **+0,021** | **+0,011** | **+4,099** | **+0,027** | sta mục 10.7 |

- **Trước layout:** hold và removal âm vì clock còn lý tưởng. Innovus sửa sau CTS.
- **Sau layout:** setup xấu đi 76 ps so với trước layout ở cùng chu kỳ.
- **Ở 6,667 ns** còn 64 endpoint vi phạm setup: 30 ở `if_pc_q`, 14 ở chân `E` của ICG, 8 ở BTB, 7 ở bộ nhân, 5 ở chân vào của macro. Đường xấu nhất từ macro IMEM bank 0 tới `if_pc_q_reg[29]`.
- V2-13 sign-off ở 6,8 ns (147 MHz). Hold không phụ thuộc chu kỳ, nên đổi từ 6,667 sang 6,8 ns chỉ giúp setup và recovery. Bản nộp s63eco3 (mục Y.14.6) sign-off ở 6,667 ns.

**Hai mức uncertainty.** Sau CTS, Tempus đã tính skew thật của cây clock, nên phần dành cho skew trong uncertainty của `soc.sdc` bị tính hai lần. Với `unc`, setup và recovery tăng 0,10 ns, hold và removal tăng 0,05 ns. Nhóm chốt ngày 05/12: sign-off theo `base`, số `unc` chỉ để tham khảo.

**Vì sao không nới đường găng bằng multicycle.** `if_pc_q` phải có PC đúng ngay ở cạnh clock kế tiếp, và bộ nhân chốt tích riêng ngay trong chu kỳ đầu. Khai multicycle thì Tempus hết báo lỗi nhưng chip chốt sai (`docs/report/core_qa.md` câu 66).

### Y.14.6 Bản nộp: s63eco3 (150 MHz)

Bản nộp là s63eco3: cùng RTL, tổng hợp lại ở 6,3 ns, rồi PnR và ECO sửa antenna, `max_tran` và hold. Hai bản V2-13 ở trên giữ lại để đối chiếu. Tempus 4 view, uncertainty `base`.

| Kiểm tra | V2-13 (`_v2_12`) | V2-13 ECO | s63eco3 (bản nộp) |
| --- | --- | --- | --- |
| Chu kỳ sign-off | 6,8 ns (147 MHz) | 6,8 ns (147 MHz) | **6,667 ns (150 MHz)** |
| Setup / hold (ns) | +0,021 / +0,011 | +0,022 / +0,012 | **+0,022 / +0,019** |
| Recovery / removal (ns) | +4,099 / +0,027 | +4,089 / +0,027 | +4,776 / +0,032 |
| `max_tran` (Innovus, Tempus) | 5 net | 0 | 0, 0 |
| Clock gating | | | 142/142 đạt |
| Cell chuẩn, không tính filler (µm²) | 82 852 | 82 859 | 87 000,7 |
| GLS có SDF, 10 ns, góc max / min | 82/82, 82/82 | 82/82, 82/82 | 82/82, 82/82 |
| GLS có SDF, 6,666 ns, góc max / min | | | 82/82, 82/82 |
| LEC netlist Genus với layout | 4285 Equivalent, 0 Non-eq | 4285 Equivalent, 0 Non-eq | PASS |
| LEC RTL với layout | | | 0 Non-eq, 115 Abort |
| LVS (Pegasus, macro là hộp đen) | MATCH | MATCH | MATCH |
| DRC Pegasus | 57 lỗi `VIAk` | 57 lỗi `VIAk` | **0** |
| Antenna Pegasus | 27 | 27 | **0** |
| IR VDD tĩnh / động (mV) | | 1,47 / 17,9 | 1,07 / 18,9 |
| IR VSS tĩnh / động (mV) | | | 1,12 / 12,4 |

Report V2-13 ở `appendix/sta_soc_v2_12_p68/` và `appendix/v2_13_eco/`. Số của s63eco3 ở `docs/final_results/tables/official_numbers.xlsx`, report gốc ở `appendix/signoff_s63eco3/`.

**Bản cập nhật s63g (21/12).** s63g là s63eco3 cộng ECO 4 cell, cùng RTL. Report ở `appendix/signoff_s63g/`.

| Hạng mục | s63g | s63eco3 |
| --- | --- | --- |
| Setup / hold có SI (ns) | +0,001 / +0,005 | setup -0,033 (report chưa có trong repo) |
| Setup / hold tắt SI (ns) | Chưa đo | +0,022 / +0,019 |
| Recovery / removal (ns) | +4,702 / +0,029 | +4,776 / +0,032 |
| Pegasus DRC / antenna / LVS | 0 / 0 / MATCH | 0 / 0 / MATCH |
| LEC RTL với netlist / netlist với layout | 4285 / 4285, 0 Abort | Chưa chạy / PASS |
| GLS có SDF, 150 MHz, max / min | 87/87, 87/87 | 82/82, 82/82 |
| IR VDD tĩnh / động (mV) | 1,07 / 18,9 | 1,07 / 18,9 |
| CoreMark 150 MHz | 2,113 mW, 15,89 pJ/lệnh | 2,097 mW, 15,77 pJ/lệnh |

Diện tích chưa đo lại sau ECO 4 cell nên giữ số s63eco3.

- Timing đạt ở cả 4 view. Biên setup 22 ps, hold 19 ps.
- Innovus sau route báo setup -0,045 ns ở cùng chu kỳ. Sign-off dùng Tempus trên SPEF trích xuất, cho +0,022 ns khi tắt SI. Với SI bật, Tempus trên SPEF cho setup -0,033 ns ở s63eco3 và +0,001 ns ở s63g.
- Pegasus sạch DRC và antenna, không dùng waiver. Innovus cũng 0 lỗi.
- GLS 150 MHz cả hai góc không vi phạm timing sau khi nhả reset.
- LEC RTL với layout: cả 115 điểm Abort nằm ở bộ nhân chia `u_muldiv` (69) và `u_apb` (46), giống V1 (112 điểm). Nguyên nhân là lần chạy này chưa dùng `analyze multiplier -cdp_info`. Bản s63g so RTL với netlist Genus rồi netlist Genus với layout, cả hai đều 4285 Equivalent, 0 Abort (mục "Bản cập nhật s63g" ở trên).
- IR theo ngưỡng 45 mV (5% của 0,9 V). Skew góc slow 175 ps, hold góc fast 58 ps.
- GLS có SDF phải dùng model cell của Stratus. Model của PDK không có khối `specify`, nên SDF không gán được delay cell (gls mục 10).

### Y.14.7 So sánh V1 và s63eco3 sau layout

| Chỉ số | V1 | s63eco3 | Thay đổi |
| --- | ---: | ---: | ---: |
| Tần số sign-off (MHz) | 100 | 150 | +50% |
| Setup / hold ở sign-off (ns) | +0,977 / +0,020 | +0,022 / +0,019 | |
| Cell chuẩn sau layout (µm²) | 71 800 | 87 001 | +21,2% |
| Cell chuẩn sau layout (kGE) | 70,0 | 84,8 | +21,2% |
| CoreMark/MHz (`soc_top`, rv32im) | 3,210 | 3,210 | 0 |
| CoreMark ở tần số sign-off | 321 | 481,5 | +50% |
| MIPS (CPI toàn chương trình 1,128) | 88,6 | 132,9 | +50% |
| MIPS/mm² (die 0,2028 mm²) | 437 | 656 | +50% |

- V1 sign-off ở 100 MHz với biên gần 1 ns, F_max sau layout là 110,8 MHz (mục Y.11). So với F_max này thì bản nộp nhanh hơn khoảng 35%.
- kGE lấy diện tích chia 1,026 µm² (NAND2X1, eva mục 2). CoreMark chỉ chạy 3 vòng nên chưa phải điểm chính thức.

**Công suất chỉ so được khi cùng loại SAIF.** Số chính thức của V1 dùng SAIF zero delay, số của V2 dùng SAIF có SDF nên có thêm glitch. CoreMark sau layout, góc slow, clock 10 ns:

| Layout | SAIF zero delay (mW) | SAIF có SDF (mW) | Nguồn |
| --- | ---: | ---: | --- |
| V1 | 0,907 | Chưa đo | power mục 9 |
| V2-13 (`_v2_12`) | 1,041 | 1,329 | power mục 10 |
| V2-13 ECO | Chưa đo | 1,333 | `appendix/v2_13_eco/gls_power/` |
| s63eco3 | Chưa đo | 1,405 (15,85 pJ/lệnh) | `docs/final_results/tables/official_numbers.xlsx` |

Cùng SAIF zero delay, V2-13 tốn hơn V1 khoảng 15%. Phép so này còn lệch một chút: SAIF của V1 ghi trên netlist Genus và chỉ gán được 80,7% net, SAIF của V2 ghi trên netlist layout và gán được 99,5% (power mục 10.2). Không lấy 1,405 so thẳng với 0,907. Cùng SAIF có SDF, s63eco3 tốn hơn V2-13 ECO 5,4% năng lượng mỗi lệnh (15,85 so với 15,04 pJ).

**Công suất đo thật ở 150 MHz** (GLS có SDF, clock 6,666 ns, góc max): CoreMark 2,097 mW (15,77 pJ/lệnh), Dhrystone 1,855 mW (15,34 pJ/lệnh), accelerator 2,038 mW. Các số công suất ở 100 MHz ở trên dùng clock 10 ns. Bản s63g đo cùng cách: CoreMark 2,113 mW (15,89 pJ/lệnh), Dhrystone 1,870 mW, accelerator 2,052 mW.

### Y.14.8 Khảo sát tần số cao hơn (V2-F)

Nhóm chạy thêm 6 layout từ cùng RTL, Genus ở 4,6 đến 5,2 ns, lõi 450 × 450 µm (eva mục 10.2). Hai bản nhanh nhất so với V2-13:

| Chỉ số | V2-13 (`_v2_12`) | `p52` | `opt52` |
| --- | ---: | ---: | ---: |
| Chu kỳ Genus (ns) | 6,667 | 5,2 | 5,2 |
| Tần số ước tính chỉ theo setup (MHz) | 147,5 | 174,3 | 171,8 |
| Hold Tempus `base` (ns) | +0,011 | **-0,092** | **-0,175** |
| Cell chuẩn (µm²) | 82 852 | 106 145 (+28,1%) | 104 819 (+26,5%) |
| EPI CoreMark, SAIF có SDF (pJ/lệnh) | 15,0 | 20,7 | 18,7 |
| EDP (pJ·ns) | 115 | 134 | 123 |

- **Không chọn bản nào** vì hold âm ở cả 6 layout. Hạ tần số không sửa được hold, phải ECO thêm.
- Phần nhanh hơn không bù được năng lượng tăng thêm, nên EDP của V2-13 vẫn tốt nhất.
- Genus báo WNS 0 ở cả 6 bản, nhưng sau route mất 0,6 đến 1,9 ns. Ép Genus ngắn hơn 5,2 ns không cho layout nhanh hơn.

### Y.14.9 Các quyết định của V2

| # | Quyết định | Lý do | Phương án đã loại |
| --- | --- | --- | --- |
| 1 | Giữ lõi 3 tầng | CoreMark nhỉnh hơn 1 đến 4%, nhỏ hơn khoảng 7% | Lõi 5 tầng (tần số tăng không bù được chu kỳ thêm) |
| 2 | Bus hai lõi dùng `sys_bus` 4 master | Có sẵn trọng tài và testbench, spinlock nguyên tử không cần thêm logic | Crossbar (để sau, chưa làm khi RTL đóng băng) |
| 3 | Nộp một lõi | Layout hai lõi (D9) chưa sign-off: ở 140 MHz còn hold -0,201 ns, DRC 69, antenna 37 | Layout hai lõi |
| 4 | Giữ thư viện chuẩn | Không phải sửa flow PnR, STA, LVS | HVT, LVT (ghi ở phần khảo sát) |
| 5 | Sign-off theo uncertainty của `soc.sdc` | Cùng chuẩn với V1, thiên về an toàn | Chỉ tính jitter (chỉ để tham khảo) |
| 6 | Sign-off ở 6,667 ns (150 MHz) bằng s63eco3 | Tổng hợp lại ở 6,3 ns cho đủ setup sau layout | V2-13 ở 6,8 ns (147 MHz, còn 57 lỗi Pegasus) |
| 7 | Nộp s63eco3, không dùng V2-F | Sạch Pegasus, hold dương, cell chuẩn chỉ +5,0% so với V2-13 | 6 bản V2-F (hold âm, cell chuẩn lớn hơn 27 đến 37%) |

### Y.14.10 Giới hạn của V2

- LEC RTL với layout ở s63eco3 còn 115 điểm Abort ở `u_muldiv` và `u_apb`. Bản s63g đã xử lý bằng `analyze multiplier -cdp_info`: RTL với netlist 4285/4285 và netlist với layout 4285/4285, 0 Abort.
- Biên sign-off mỏng hơn V1 nhiều: setup 22 ps so với 977 ps.
- Macro SRAM vẫn chỉ có corner typical. Đường setup xấu nhất của s63eco3 nằm trong accelerator, từ `state_reg[1]` của wrapper tới thanh ghi cộng dồn của một PE (+0,022 ns). Đường xấu thứ hai đi từ macro IMEM tới bộ nhân (+0,044 ns), nên số của đường này ở góc slow còn lạc quan.
- Skew góc slow là 175 ps, chưa đạt mục tiêu nội bộ 50 ps.
- Hai lõi đã pass RTL (20/20, fw-soc 180/180) nhưng layout D9 chưa sign-off. Bài `dual_work` trên mô phỏng RTL, cùng tần số: 335 680 chu kỳ một lõi, 184 225 chu kỳ hai lõi (nhanh hơn 1,82 lần).

## Y.15 Tổng kết, hướng phát triển và giới hạn

Số trong mục này theo layout nộp s63eco3 (17/12).

### Yêu cầu đề bài và kết quả đạt được

*Bảng Y.1. Đối chiếu yêu cầu trong `docs/spec/requirements.md` với kết quả.*

| Yêu cầu | Kết quả | Đánh giá | Nguồn |
| --- | --- | --- | --- |
| Lõi RV32I, SRAM hard macro, accelerator, interconnect, Timer, UART, GPIO | Đủ, thêm RV32M, DMA, SPI, PWM, I2C, SYSCTRL, CRC32 | Đạt | `rtl/` |
| Tần số tối thiểu 50 MHz, GPDK 45 nm | Sign-off 150 MHz (6,667 ns), setup +0,022 ns, hold +0,019 ns | Đạt | `appendix/signoff_s63eco3/sta_p6p667/base/` |
| Gắn SRAM hard macro | 8 macro, 32 KB | Đạt | `appendix/signoff_s63eco3/pnr/pd_checks.rpt` |
| Kiểm chứng RTL | riscv-tests 944/944 (4 cấu hình lõi), `make regress` 17 target pass | Đạt | `docs/report/core.md` mục X.11, `docs/verification/regression.md` |
| Tổng hợp và báo cáo | Genus V2-12 ở 6,667 ns, WNS +0,1 ps. Netlist nộp tổng hợp ở 6,3 ns, WNS +0,5 ps | Đạt | `appendix/synth_soc_v2_12/`, `appendix/signoff_s63eco3/genus_6p3/` |
| Trùng khớp (LEC) | 0 Non-equivalent. Netlist Genus với layout PASS. RTL với layout còn 115 điểm Abort | Đạt, còn 115 điểm Abort | `appendix/signoff_s63eco3/lec_g2g/`, `appendix/signoff_s63eco3/lec_rtl/`, mục Y.14.6 |
| Chức năng mức cổng | GLS có SDF 82/82 ở cả hai góc, ở 10 ns và ở 150 MHz | Đạt | `appendix/signoff_s63eco3/gls_power/` |
| Kết nối (LVS) | MATCH, macro là hộp đen | Đạt | `appendix/signoff_s63eco3/pegasus/lvs/` |
| Luật thiết kế | Innovus 0 lỗi. Pegasus DRC 0 và antenna 0 | Đạt | `appendix/signoff_s63eco3/pegasus/`, `appendix/signoff_s63eco3/pnr/innovus_drc.rpt` |
| Lỗi điện | IR VDD tĩnh 1,07 mV, động 18,9 mV. IR VSS tĩnh 1,12 mV, động 12,4 mV. Ngưỡng 45 mV. EM không kiểm được | Đạt phần IR | `appendix/signoff_s63eco3/ir/` |

### Hướng phát triển

*Bảng Y.2. Các hướng phát triển tiếp theo.*

| Hướng | Hiện trạng | Việc cần làm | Lợi ích | Đánh đổi |
| --- | --- | --- | --- | --- |
| Tăng 1 lõi lên khoảng 170 MHz | Layout khảo sát đủ setup cho khoảng 172 MHz, hold -0,175 ns | Sửa hold, `max_tran`, DRC, antenna rồi sign-off lại | Nhanh hơn khoảng 17% | Diện tích cell +26%, năng lượng mỗi lệnh +25% |
| Chạy 2 lõi ở 140 MHz | GLS SDF 96/96 ở 100 MHz, layout D9 còn hold -0,201 ns, DRC 69, antenna 37 | Sửa hold, DRC và antenna trên layout | `dual_work` nhanh hơn 1,82 lần (mô phỏng RTL) | Diện tích lớn hơn |
| Sửa `PSLVERR` của accelerator | UVM phát hiện 168 offset không định nghĩa chưa trả `PSLVERR` khi đọc, 120 offset khi ghi. RTL đã đóng băng | Sửa giải mã địa chỉ trong `accel_apb`, tổng hợp, PnR và sign-off lại | RTL khớp đặc tả, phần mềm truy cập sai bị báo lỗi ngay | Phải chạy lại toàn bộ flow sau RTL |
| Thay bus bằng crossbar | Chưa thực hiện | Thiết kế RTL mới | Hai lõi và DMA không phải chờ nhau | Phải kiểm chứng lại toàn bộ SoC |
| Tăng tốc nhân ma trận | 95% thời gian dành cho chuyển dữ liệu qua APB | Cho accelerator đọc SRAM qua đường dữ liệu rộng hơn | Giảm nút thắt chính của accelerator | Sửa bus và accelerator |
| Lõi 5 tầng | Có RTL, pass kiểm thử | PnR và sign-off | Tần số clock cao hơn | Số chu kỳ tăng 18-21%, chưa chắc nhanh hơn tổng thể |
| Giảm công suất bằng cell HVT | Đã thử ở mức tổng hợp, công suất giảm 18,7% | PnR và sign-off lại | Giảm công suất tiêu thụ | Cell chậm hơn. Dòng rò chỉ giảm 3,8% vì phần lớn nằm ở SRAM |

### Rủi ro và giới hạn

*Bảng Y.3. Rủi ro, giới hạn và hướng xử lý.*

| Rủi ro, giới hạn | Mức | Hướng xử lý |
| --- | --- | --- |
| Sửa lỗi vật lý này có thể sinh lỗi khác (sửa antenna làm dây dài, tín hiệu chuyển mức chậm) | Cao | Chạy lại DRC, antenna, LVS và timing sau mỗi lần sửa |
| Biên timing mỏng (setup +0,022 ns, hold +0,019 ns ở 150 MHz) | Trung bình | Không công bố tần số cao hơn mức đã sign-off |
| File timing của SRAM chỉ có góc typical | Trung bình | Timing qua SRAM ở góc slow có thể lạc quan. Cần thư viện đủ góc trước khi chế tạo |
| Các số công suất so giữa các bản đo ở clock 100 MHz | Trung bình | Ghi rõ điều kiện đo cạnh mỗi số. Số đo thật ở 150 MHz ghi riêng |
| LEC RTL với layout ở s63eco3 còn 115 điểm Abort (chưa dùng `analyze multiplier`) | Thấp, đã xử lý ở s63g | Cả 115 điểm ở `u_muldiv` và `u_apb`, giống V1. Netlist Genus với layout PASS, GLS có SDF 82/82 ở cả hai góc. Bản s63g: RTL với netlist và netlist với layout đều 4285/4285, 0 Abort, GLS 87/87 |
| `accel_apb` không trả `PSLVERR` khi đọc `0x110-0x1FC`, `0x210-0x2FC`, `0x340-0x3FC` và khi ghi hai khoảng đầu (phát hiện bằng UVM, mục W.2) | Thấp | Không ảnh hưởng kết quả tính và firmware của nhóm. Sửa ở phiên bản sau |
| Skew clock 175 ps (góc slow), mục tiêu nội bộ 50 ps | Thấp | Timing sign-off vẫn đạt. Tối ưu CTS ở phiên bản sau |
| Không kiểm được electromigration và bên trong SRAM | Thấp | Cần bộ luật EM, GDS và CDL của SRAM |
