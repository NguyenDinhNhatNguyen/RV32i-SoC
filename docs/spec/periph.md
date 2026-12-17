# Đặc tả ngoại vi và boot ROM

Bản đồ thanh ghi của các khối nối sau cầu APB3. Địa chỉ gốc lấy từ `rtl/bus/soc_map.vh` (`docs/spec/soc_spec.md` mục 3). Accelerator có tài liệu riêng ở `docs/spec/accel.md`.

Quy ước chung cho mọi ngoại vi APB3:

- Chỉ truy cập theo word (`addr[1:0] = 0`). Địa chỉ lệch hoặc offset không định nghĩa trả `PSLVERR`, cầu APB chuyển thành `err` trên bus.
- Mỗi khối chiếm cửa sổ 4 KB, giải mã bằng `PADDR[11:2]`.
- Ngắt ra là dạng mức, qua 1 flop (trễ 1 chu kỳ). GPIO và SPI ra thẳng từ flop trạng thái và bit cho phép, IRQC mới chốt. Phần mềm xoá ngắt tại chính ngoại vi.

## 1. Timer (`rtl/periph/timer_apb.v`, 0x2000_0000)

Timer kiểu CLINT rút gọn, đếm mỗi chu kỳ clock.

| Offset | Tên | Truy cập | Reset | Ý nghĩa |
| --- | --- | --- | --- | --- |
| 0x00 | MTIME_LO | RW | 0 | 32 bit thấp của bộ đếm |
| 0x04 | MTIME_HI | RW | 0 | 32 bit cao |
| 0x08 | MTIMECMP_LO | RW | 0xFFFF_FFFF | 32 bit thấp của giá trị so sánh |
| 0x0C | MTIMECMP_HI | RW | 0xFFFF_FFFF | 32 bit cao |
| 0x10 | MSIP | RW | 0 | bit0 nối `irq_software_i` của lõi |
| 0x14 | MTIMECMP1_LO | RW | 0xFFFF_FFFF | Lõi 2, chỉ có khi `N_HART = 2` (`ENABLE_CORE1 = 1`) |
| 0x18 | MTIMECMP1_HI | RW | 0xFFFF_FFFF | Lõi 2 |
| 0x1C | MSIP1 | RW | 0 | bit0 nối `irq_software_i` của lõi 2 |

- `irq_timer = (mtime >= mtimecmp)`, nối thẳng `irq_timer_i` của lõi.
- Lõi 2 (V2-26, 04/12): tham số `N_HART` (mặc định 1). Với 2, `irq_timer1 = (mtime >= mtimecmp1)` và `irq_software1 = MSIP1` vào lõi 2, dùng chung `mtime`. Với 1, offset `0x14` đến `0x1C` trả `PSLVERR` như V1. Test: `tb_timer_hart1`, `fw/tests/soc/dual_core.S` test 8 và 9.
- Ghi mtimecmp 64 bit không gây ngắt giả: ghi HI = 0xFFFF_FFFF, rồi LO, rồi HI.
- Đọc mtime 64 bit: đọc HI, LO, HI rồi so hai lần HI để bắt trường hợp nhớ giữa chừng.

## 2. UART (`rtl/periph/uart_apb.v`, 0x2000_1000)

UART 8N1, FIFO TX và RX sâu `2**FIFO_AW` byte (mặc định 8).

| Offset | Tên | Truy cập | Reset | Ý nghĩa |
| --- | --- | --- | --- | --- |
| 0x00 | DATA | W | — | Đẩy byte `[7:0]` vào FIFO TX. FIFO đầy thì byte bị bỏ và bật TXOVF |
| 0x00 | DATA | R | — | Lấy byte `[7:0]` từ FIFO RX. FIFO rỗng trả 0, không báo lỗi |
| 0x04 | STATUS | R | — | bit0 TXF, bit1 TXE, bit2 TXB, bit3 RXF, bit4 RXNE, bit5 OVR, bit6 FE, bit7 TXOVF |
| 0x04 | STATUS | W | — | Ghi 1 vào bit 5..7 để xoá. Các bit khác bỏ qua |
| 0x08 | CTRL | RW | 0x03 | bit0 TXEN, bit1 RXEN, bit2 TXIE, bit3 RXIE, bit4 ERRIE |
| 0x0C | BAUDDIV | RW | 27 | `baud = f_clk / (16 × DIV)`. 27 cho 115200 baud ở 50 MHz (sai số +0,47%). Ở 100 MHz giá trị reset 27 cho 230 400 baud, muốn 115200 thì ghi 54. Chốt 18/11 giữ nguyên giá trị reset (`docs/spec/soc_spec.md` mục 1) |

Ý nghĩa các bit STATUS:

| Bit | Tên | Ý nghĩa |
| --- | --- | --- |
| 0 | TXF | FIFO TX đầy |
| 1 | TXE | FIFO TX rỗng |
| 2 | TXB | Đang dịch bit ra |
| 3 | RXF | FIFO RX đầy |
| 4 | RXNE | FIFO RX có dữ liệu |
| 5 | OVR | Có byte mới tới khi FIFO RX đầy (giữ tới khi xoá) |
| 6 | FE | Bit stop bằng 0 (giữ tới khi xoá) |
| 7 | TXOVF | Ghi DATA khi FIFO TX đầy (giữ tới khi xoá) |

- `irq = TXIE & TXE | RXIE & RXNE | ERRIE & (OVR | FE | TXOVF)`.
- RX lấy mẫu 16 lần mỗi bit, ở giữa bit. Chân `uart_rx` đi qua bộ đồng bộ 2 flop.

## 3. GPIO (`rtl/periph/gpio_apb.v`, 0x2000_2000)

| Offset | Tên | Truy cập | Reset | Ý nghĩa |
| --- | --- | --- | --- | --- |
| 0x00 | DATA_OUT | RW | 0 | Giá trị xuất ra chân |
| 0x04 | DATA_IN | R | — | Giá trị chân (qua đồng bộ 2 flop). Ghi trả `PSLVERR` |
| 0x08 | DIR | RW | 0 | 1 là xuất, 0 là nhập |
| 0x0C | IRQ_EN | RW | 0 | Bit bằng 1 thì chân đó được phát ngắt (V2-22) |
| 0x10 | IRQ_STATUS | RW1C | 0 | Bật khi chân có sườn lên, ghi 1 để xoá (V2-22) |

- Không có tri-state bên trong. `gpio_o`, `gpio_oe`, `gpio_i` tách riêng, pad thêm ở mức chip.
- Ngắt: `irq = |(IRQ_STATUS & IRQ_EN)`, vào IRQC bit 2. Sườn lên được bắt sau đồng bộ 2 flop, và thắng lệnh xoá cùng chu kỳ. Chân đang cao lúc reset cũng bật bit, nên phần mềm xoá `IRQ_STATUS` trước khi bật.
- `ENABLE_IO_IRQ = 0`: không có 0x0C và 0x10 (trả `PSLVERR`).

## 4. Bộ gom ngắt IRQC (`rtl/periph/irqc_apb.v`, 0x2000_6000, RTL-11)

Thanh ghi đã chốt ở `docs/spec/soc_spec.md` mục 5:

| Offset | Tên | Truy cập | Reset | Ý nghĩa |
| --- | --- | --- | --- | --- |
| 0x00 | PENDING | R | — | Mỗi bit là mức hiện tại của một nguồn ngắt. Ghi trả `PSLVERR` |
| 0x04 | ENABLE | RW | 0 | Bật từng nguồn. Giữ `SOC_IRQ_N = 7` bit thấp mặc định (lên `9` bit khi `EXTRA = 1`) |

- `irq = |(PENDING & ENABLE)`, qua 1 flop, nối `irq_external_i` của lõi.
- `PENDING` đi theo mức của nguồn kể cả khi `ENABLE` tắt, nên phần mềm đọc được nguồn nào đang chờ.
- Không có ghi 1 để xoá. Phần mềm xoá ngắt tại chính ngoại vi: đọc `DATA` của UART, ghi 1 vào bit `DONE` của accelerator.

Gán bit nguồn ngắt (macro `SOC_IRQ_*` trong `rtl/bus/soc_map.vh`):

| Bit | Nguồn | Có sẵn ở `soc_top` |
| --- | --- | --- |
| 0 | UART | `uart_irq` |
| 1 | Accelerator | `accel_irq` |
| 2 | GPIO | `gpio_irq` khi `ENABLE_IO_IRQ = 1`, ngược lại 0 |
| 3 | SPI | `spi_irq` khi `ENABLE_IO_IRQ = 1` và `ENABLE_SPI = 1`, ngược lại 0 |
| 4 | DMA | `dma_irq` khi `ENABLE_DMA = 1`, ngược lại 0 |
| 5 | Watchdog | `irq` của `sysctrl_apb` (`TIMEOUT & IRQ_EN`) khi `ENABLE_SYSCTRL = 1`, ngược lại 0 (V2-06, nối 04/12) |
| 6 | Mailbox 1 | `irq1` của `smp_apb` (`FULL1 & IRQ_EN[1]`, lõi 2 gửi cho lõi 1) khi `ENABLE_CORE1 = 1`, ngược lại 0 (V2-28, 04/12) |
| 7 | IPC FIFO | `irq` của `ipc_fifo_apb` (`SOC_IRQ_IPC_FIFO`, khe APB 12, `0x2000_A000`) khi `SOC_HAS_IPC_FIFO = 1`, ngược lại 0 |
| 8 | SHA-256 | `irq` của `sha256_apb` (`SOC_IRQ_SHA256`, khe APB 13, `0x2000_B000`) khi `SOC_HAS_SHA256 = 1` (`SOC_IRQ_N = 7` mặc định, `9` khi `EXTRA = 1`) |

Khe APB 6 đã bật trong `soc_top`. Thêm nguồn mới thì nối vào bit tương ứng của `irq_src` trong `soc_top` và tăng `SOC_IRQ_N`.

## 5. Boot ROM (`rtl/mem/boot_rom.v`, 0x0001_0000)

- 1 KB (256 word), làm bằng logic tổng hợp, không dùng macro.
- Là reset vector của lõi (`RESET_PC = 0x0001_0000`). Chỉ cổng nạp lệnh đọc được, cổng dữ liệu không thấy.
- Đọc đồng bộ như SRAM: dữ liệu có ở chu kỳ sau.
- Nội dung ở `rtl/mem/boot_rom_init.vh`: bootloader UART của Nhân (`fw/boot/boot.S`), sinh bằng `scripts/gen_boot_rom.py` (`make boot-gen`). Chân `gpio_i[0] = 0` thì nhảy thẳng về đầu IMEM, bằng 1 thì nạp chương trình qua UART. Giao thức ở `docs/design/boot_rom_and_loader.md`.

## 6. Chân ngoài của `soc_top`

| Chân | Hướng | Độ rộng | Ý nghĩa |
| --- | --- | --- | --- |
| `clk` | vào | 1 | Clock hệ thống, chốt 100 MHz (18/11), đề yêu cầu tối thiểu 50 MHz |
| `rst_n` | vào | 1 | Reset ngoài, tích cực thấp, bất đồng bộ |
| `gpio_i` | vào | 32 | Chân GPIO đọc vào |
| `gpio_o` | ra | 32 | Giá trị GPIO xuất ra |
| `gpio_oe` | ra | 32 | 1 khi chân là ngõ ra |
| `uart_rx` | vào | 1 | UART nhận |
| `uart_tx` | ra | 1 | UART phát |
| `spi_sclk`, `spi_mosi`, `spi_cs_n` | ra | 1 mỗi chân | SPI master (mục 8) |
| `spi_miso` | vào | 1 | SPI nhận |
| `pwm_o` | ra | 1 | Ngõ ra PWM (mục 9) |
| `i2c_scl_i`, `i2c_sda_i` | vào | 1 mỗi chân | Mức thật trên đường dây I2C (mục 10) |
| `i2c_scl_oe`, `i2c_sda_oe` | ra | 1 mỗi chân | 1 = pad kéo đường dây xuống 0, 0 = nhả (điện trở kéo lên ở ngoài) |

Tổng 109 chân tín hiệu. Vị trí chân trên die: `pnr/scripts/soc_floorplan.tcl` (cạnh trái và phải).

## 7. DMA (`rtl/bus/dma_apb.v`, 0x4000_0000, RTL-15, Tầng 2)

Chỉ có khi `soc_top` dựng với `ENABLE_DMA = 1`. Khi đó DMA là master thứ 2 của `sys_bus`, chia bus với core qua trọng tài round-robin. Với `ENABLE_DMA = 0` mọi truy cập vào 0x4000_0000 trả `err`.

| Offset | Tên | Truy cập | Reset | Ý nghĩa |
| --- | --- | --- | --- | --- |
| 0x00 | SRC | RW | 0 | Địa chỉ byte nguồn. Bit 1:0 luôn đọc 0 |
| 0x04 | DST | RW | 0 | Địa chỉ byte đích. Bit 1:0 luôn đọc 0 |
| 0x08 | LEN | RW | 0 | Số word cần chép, 16 bit |
| 0x0C | CTRL | W | — | bit0 START (chỉ nhận khi rảnh), bit1 IRQ_EN |
| 0x0C | CTRL | R | 0 | bit1 IRQ_EN |
| 0x10 | STATUS | R | 0 | bit0 BUSY, bit1 DONE, bit2 ERR |
| 0x10 | STATUS | W | — | Ghi 1 vào bit1 hoặc bit2 để xoá |

- Chép theo word (`be = 4'b1111`), cả nguồn và đích tăng 4 sau mỗi word, chép tiến từng word.
- Ghi SRC, DST, LEN, CTRL khi BUSY bị bỏ qua. SRC, DST, LEN giữ giá trị đã ghi, địa chỉ đang chạy nằm bên trong.
- START xoá DONE và ERR. `LEN = 0` thì DONE bật ngay, không có giao dịch bus.
- Lỗi bus khi đọc hoặc ghi dừng DMA với ERR = 1 và DONE = 1. Các word trước lỗi đã được chép.
- `irq = DONE & IRQ_EN`, qua 1 flop, vào IRQC bit 4. Phần mềm xoá bằng cách ghi 1 vào bit DONE của STATUS.
- Quy trình: ghi SRC, DST, LEN, ghi CTRL = 1 (hoặc 3 nếu dùng ngắt), chờ DONE hoặc ngắt, đọc ERR, ghi STATUS = 2 để xoá DONE.

## 8. SPI (`rtl/periph/spi_apb.v`, 0x2000_3000, RTL-13)

SPI master, khung 8 bit, gửi bit cao trước. Truy cập theo word, offset khác trả PSLVERR. Bản đồ thanh ghi theo RTL (chốt 07/11).

| Offset | Tên | R/W | Ý nghĩa |
| --- | --- | --- | --- |
| `0x00` | `DATA` | R/W | Ghi: byte [7:0] cần gửi, bắt đầu truyền ngay. Đọc: byte nhận được ở lần truyền gần nhất |
| `0x04` | `STATUS` | R | Bit 0 `BUSY`: 1 khi đang truyền. Ghi vào đây không có tác dụng |
| `0x08` | `CTRL` | R/W | [15:8] bộ chia clock (`sclk` đổi mức sau mỗi `DIV + 1` chu kỳ), [2] CPHA, [1] CPOL, [0] `cs_n` (phần mềm tự kéo xuống). Reset `0x1` |

- Phần mềm ghi `CTRL` để chọn chế độ và kéo `cs_n` xuống, ghi `DATA`, đợi `BUSY = 0`, đọc `DATA`.
- Ngắt (V2-22, `ENABLE_IO_IRQ = 1`): `STATUS` bit 1 `DONE` bật khi truyền xong, ghi 1 vào bit này hoặc bắt đầu lần truyền mới thì xoá. `CTRL` bit 3 `IE`. `irq = DONE & IE`, vào IRQC bit 3 (`SOC_IRQ_SPI`). Khi chờ truyền xong phải che bit 0 của `STATUS`. `ENABLE_IO_IRQ = 0` thì hai bit này đọc 0.
- `mosi` lấy từ flop. CPHA = 0: bit đầu có sẵn trước sườn đầu, bit sau đổi ở sườn sau, slave lấy mẫu ở sườn đầu. CPHA = 1: bit đổi ở sườn đầu, slave lấy mẫu ở sườn sau (sửa 10/11, trước đó `mosi` đổi đúng ở sườn lấy mẫu). `spi_apb` lấy mẫu `miso` ở cùng sườn với slave.
- `tb_soc` nối `spi_mosi` vòng về `spi_miso`, `fw/tests/soc/spi_pwm.S` kiểm đủ 4 chế độ. `tb/unit/tb_spi_apb.v` kiểm thêm `mosi` không đổi ở sườn lấy mẫu, ở cả 4 chế độ.

## 9. PWM (`rtl/periph/pwm_apb.v`, 0x2000_5000, RTL-13)

Truy cập theo word, offset khác trả PSLVERR. Bản đồ thanh ghi theo RTL (chốt 07/11).

| Offset | Tên | R/W | Ý nghĩa |
| --- | --- | --- | --- |
| `0x00` | `PERIOD` | R/W | Chu kỳ PWM, tính bằng số chu kỳ clock. Reset 0 |
| `0x04` | `DUTY` | R/W | Số chu kỳ mức cao trong một chu kỳ PWM. `DUTY = 0` luôn thấp, `DUTY ≥ PERIOD` luôn cao. Reset 0 |
| `0x08` | `CTRL` | R/W | Bit 0 `EN`: 1 = phát PWM. `EN = 0` hoặc `PERIOD = 0` thì `pwm_o = 0`. Reset 0 |

- `tb_soc` nối `pwm_o` vào chân `gpio_i[15]`, `spi_pwm.S` đọc lại qua GPIO `DATA_IN`.

## 10. I2C (`rtl/periph/i2c_apb.v`, 0x2000_4000, RTL-14, Tầng 2)

I2C master, open drain, gửi bit cao trước. Truy cập theo word, offset khác trả PSLVERR. Bản đồ thanh ghi theo RTL (10/11).

| Offset | Tên | R/W | Ý nghĩa |
| --- | --- | --- | --- |
| `0x00` | `DATA` | R/W | Ghi: byte [7:0] cần gửi (địa chỉ hoặc dữ liệu). Đọc: byte nhận ở lệnh `READ` gần nhất. Ghi khi đang bận bị bỏ qua |
| `0x04` | `CMD` / `STATUS` | R/W | Ghi (lệnh): [0] `START`, [1] `STOP`, [2] `READ`, [3] `WRITE`, [4] `ACK_OUT` (bit master gửi sau byte đọc, 1 = NACK). Đọc (trạng thái): [0] `BUSY`, [1] `ACK_IN` (bit slave trả sau byte ghi, 0 = ACK). Reset đọc ra `0x2` |
| `0x08` | `CTRL` | R/W | [15:0] bộ chia clock: mỗi bước của SCL dài `DIV + 1` chu kỳ, 1 bit SCL gồm 4 bước. Ghi khi đang bận bị bỏ qua. Reset 0 |

- Một lệnh có thể gộp nhiều bit, chạy theo thứ tự `START`, rồi `WRITE` hoặc `READ`, rồi `STOP`. Ví dụ ghi một byte có START là `0x09`, đọc byte cuối kèm NACK và STOP là `0x16`.
- `START` khi bus đang bận (sau ACK, SCL thấp) là repeated START: nhả SDA, nâng SCL, rồi kéo SDA xuống (sửa 10/11).
- Phần mềm ghi `DATA`, ghi `CMD`, đợi `BUSY = 0`, đọc `ACK_IN` hoặc `DATA`.
- Không có clock stretching (`scl_i` không dùng) và không có ngắt.
- `tb/models/i2c_slave_model.v` là slave mô phỏng ở địa chỉ 0x50. `tb_i2c_apb` và `fw/tests/soc/i2c.S` dùng nó để kiểm ghi, đọc có repeated START, ACK, NACK và sai địa chỉ.

## 11. CRC32 (`rtl/periph/crc32_apb.v`, 0x2000_8000, V2-22)

CRC-32 như zlib và bootloader: đa thức đảo `0xEDB88320`, giá trị đầu `0xFFFF_FFFF`, kết quả đảo bit. Truy cập theo word, offset khác trả `PSLVERR`. `ENABLE_CRC = 0` thì khe 10 tắt, truy cập trả lỗi bus.

| Offset | Tên | R/W | Ý nghĩa |
| --- | --- | --- | --- |
| `0x00` | `CTRL` | W | Bit 0 = 1: bắt đầu lại. Đọc ra 0 |
| `0x04` | `DATA_W` | W | Đưa 4 byte, byte `[7:0]` trước. Đọc ra 0 |
| `0x08` | `DATA_B` | W | Đưa byte `[7:0]`. Đọc ra 0 |
| `0x0C` | `RESULT` | R | CRC của các byte đã đưa từ lần bắt đầu lại gần nhất. Ghi trả `PSLVERR` |

- Mỗi lần ghi xử lý xong trong 1 chu kỳ, không có wait state và không có ngắt. Genus khối (04/12, `make synth-block B=crc32_apb`, 20 ns): 1 202,5 µm², 32 flop, 1 ICG, setup +9,951 ns. Report ở `appendix/synth_blocks_v2/crc32_apb/`.
- Test: `tb/unit/tb_crc32_apb.v`, `fw/tests/soc/crc_irq.S` (kiểm cả ngắt GPIO và SPI trên `soc_top`).

## 12. SYSCTRL (`rtl/periph/sysctrl_apb.v`, 0x2000_7000, V2-06)

Khối điều khiển hệ thống ở khe 9, bậc S2. Tham số `ENABLE_SYSCTRL` của `soc_top`, mặc định 1. Khi đặt 0, khe 9 trả lỗi bus, `wdt_rst_n = 1`, `boot_lock = 0`, logic của `soc_top` giống bản trước. Truy cập theo word, offset khác hoặc ghi vào thanh ghi chỉ đọc trả `PSLVERR`. Không có wait state.

| Offset | Tên | Truy cập | Reset | Ý nghĩa |
| --- | --- | --- | --- | --- |
| 0x00 | `SOC_ID` | R | `0x0036_0200` | Mã SoC (nhóm 36, V2.0), tham số `SOC_ID`. Ghi trả `PSLVERR` |
| 0x04 | `RESET_CAUSE` | R, W1C | `0x1` | bit0 PIN: lần reset gần nhất từ chân `rst_n`. bit1 WDT: từ watchdog. Ghi 1 để xoá. Chỉ chân `rst_n` đặt lại thanh ghi này, reset do watchdog thì không |
| 0x08 | `BOOT_LOCK` | R, W1S | 0 | bit0 LOCK. Ghi 1 để bật, ghi 0 bị bỏ qua, giữ tới lần reset sau. **Khi bật, mọi lệnh ghi IMEM từ bus dữ liệu (core và DMA) bị bỏ, không báo lỗi bus** (cổng IMEM không có đường trả lỗi, firmware không nhận trap). Reset về 0 nên riscv-tests (`tohost`, `fence_i`), bootloader và DMA ghi IMEM không bị ảnh hưởng nếu firmware không bật. IMEM1 của bậc S3 dùng chung bit này |
| 0x0C | `WDT_CTRL` | RW | 0 | bit0 EN, bit1 IRQ_EN, bit2 RST_EN. Ghi EN từ 0 lên 1 thì nạp `WDT_COUNT` từ `WDT_LOAD`. `IRQ_EN = 1` cho ngắt watchdog vào IRQC bit 5 (nối 04/12) |
| 0x10 | `WDT_LOAD` | RW | `0xFFFF_FFFF` | Giá trị nạp lại |
| 0x14 | `WDT_KICK` | W | — | Ghi đúng khoá `0x5A5A_A5A5` thì nạp `WDT_COUNT` từ `WDT_LOAD`, giá trị khác bị bỏ qua. Đọc ra 0 |
| 0x18 | `WDT_COUNT` | R | `0xFFFF_FFFF` | Bộ đếm, giảm 1 mỗi chu kỳ khi EN = 1. Ghi trả `PSLVERR` |
| 0x1C | `WDT_STATUS` | R, W1C | 0 | bit0 TIMEOUT |
| 0x20 | `CORE1_CTRL` | RW | 0 | bit0 RUN. Reset về 0: lõi 2 đứng yên tới khi firmware đặt RUN = 1 (bậc S3, nối vào lõi 2 từ 04/12 khi `ENABLE_CORE1 = 1`) |

Watchdog hai giai đoạn. Mỗi lần `WDT_COUNT` về 0 thì nạp lại từ `WDT_LOAD` và:

- `TIMEOUT = 0`: bật `TIMEOUT`. Ngõ `irq = TIMEOUT & IRQ_EN` (mức). Ngõ này nối vào IRQC bit 5 từ 04/12 (`SOC_IRQ_WDT`, test `fw/tests/soc/wdt_irq.S`). Handler xoá ngắt bằng cách ghi 1 vào `WDT_STATUS` bit 0, hoặc tắt `IRQ_EN`.
- `TIMEOUT = 1` (chưa xoá từ lần trước) và `RST_EN = 1`: reset do watchdog.

Mạch reset (`docs/design/soc_top_integration.md`):

- `wdt_rst_n` lấy từ flop, xuống 0 trong `RST_CYCLES` (8) chu kỳ. `soc_top` AND nó với chân `rst_n` ở đầu vào `u_rst`, nên mọi khối vẫn dùng `rst_n_sync` (assert bất đồng bộ, deassert đồng bộ) như V1. STA kiểm đường từ flop này tới hai flop của `u_rst` như đường recovery/removal thường.
- Flop tạo xung reset và `RESET_CAUSE` dùng reset riêng `POR_RESETn`, lấy từ chân `rst_n` qua bộ đồng bộ thứ hai `u_rst_por`. Vì vậy reset do watchdog không xoá chúng, xung không tự ngắt sớm. Các flop còn lại (`BOOT_LOCK`, watchdog, `CORE1_CTRL`) dùng `rst_n_sync`, nên sau reset do watchdog thì watchdog tắt và khoá IMEM mở.

Test: `tb/unit/tb_sysctrl_apb.v` (giá trị reset, `PSLVERR`, khoá IMEM, đếm và kick, hai giai đoạn, độ rộng xung, `RESET_CAUSE` sau reset do watchdog và do chân, `WDT_LOAD = 0`). Test mức SoC: `fw/tests/soc/sysctrl.S` (chạy trong `make fw-soc`): giá trị reset, lỗi bus, khoá IMEM với `sw` và `sb`, đếm và kick, `TIMEOUT`, rồi reset do watchdog thật, chương trình chạy lại và kiểm `RESET_CAUSE = WDT`, watchdog tắt, khoá IMEM mở, dữ liệu DMEM còn nguyên. Genus khối (01/12, `make synth-block B=sysctrl_apb`, 20 ns): 1 098,8 µm², 78 flop, 4 ICG, setup +9,811 ns. Report ở `appendix/synth_blocks_v2/sysctrl_apb/`.

## 13. Spinlock và mailbox (`rtl/periph/smp_apb.v`, 0x2000_9000, V2-28)

Chỉ có khi `ENABLE_CORE1 = 1` (khe 11). Phát chốt spec ngày 04/12. Truy cập theo word, offset khác trả `PSLVERR`.

| Offset | Tên | Truy cập | Reset | Ý nghĩa |
| --- | --- | --- | --- | --- |
| `0x00` đến `0x1C` | `LOCK0` đến `LOCK7` | R/W | 0 | Đọc là thử lấy khoá: trả 0 và chiếm khoá nếu đang rảnh, trả 1 nếu đã có người giữ. Ghi bit0 = 0 thì nhả, bit0 = 1 thì chiếm luôn không thử |
| `0x20` | `MBOX0` | R/W | 0 | Lõi 1 gửi cho lõi 2. Ghi thì lưu word và bật `FULL0`. Đọc thì trả word và xoá `FULL0` |
| `0x24` | `MBOX1` | R/W | 0 | Lõi 2 gửi cho lõi 1, như `MBOX0` với `FULL1` |
| `0x28` | `MBOX_STATUS` | R | 0 | bit0 `FULL0`, bit1 `FULL1`. Ghi trả `PSLVERR` |
| `0x2C` | `MBOX_IRQ_EN` | RW | 0 | bit0 cho `FULL0` ngắt lõi 2, bit1 cho `FULL1` ngắt lõi 1 |

- `irq0 = FULL0 & IRQ_EN[0]` nối thẳng `irq_external_i` của lõi 2. `irq1 = FULL1 & IRQ_EN[1]` vào IRQC bit 6 của lõi 1. Hai ngắt là mức.
- `sys_bus` chỉ có 1 yêu cầu chờ phản hồi, nên phép đọc `LOCKn` là nguyên tử giữa hai lõi và DMA. Lõi không cần lệnh atomic (RV32I không có phần mở rộng A).
- Ghi vào mailbox đang đầy thì ghi đè. Phần mềm đọc `MBOX_STATUS` trước khi gửi.

Test: `tb/unit/tb_smp_apb.v` (8 khoá, hai mailbox, ngắt, `PSLVERR`). Mức SoC: `fw/tests/soc/dual_core.S` test 11 (hai lõi cùng tăng bộ đếm chung 50 lần mỗi lõi dưới `LOCK0`, kết quả phải là 100, cấy lỗi đọc không chiếm khoá thì FAIL) và test 12 (mailbox 0 ngắt lõi 2, lõi 2 trả lời qua mailbox 1, lõi 1 thấy IRQC bit 6). `fw/tests/soc/dual_bus.S` (V2-29) thêm vùng găng dài dưới `LOCK1` và kiểm hai khoá độc lập.

## 14. Hàng đợi thông điệp IPC FIFO (`rtl/periph/ipc_fifo_apb.v`, 0x2000_A000, tuỳ chọn `EXTRA=1`)

IPC có hàng đợi 4 từ, bổ sung cho mailbox 1 từ của `smp_apb`. Khe APB 12, tắt mặc định (bật qua `EXTRA=1` hoặc `SOC_HAS_IPC_FIFO=1`). Dùng mảng 4 × 32 bit bằng flip-flop có clock-enable (không thêm macro SRAM), `PRDATA`, `PSLVERR` và `irq` đều xuất trực tiếp từ flop, 0 chu kỳ chờ.

| Offset | Tên | Truy cập | Reset | Ý nghĩa |
| --- | --- | --- | --- | --- |
| `0x00` | `DATA` | R/W | 0 | Khi `EN = 1`: ghi đẩy word vào FIFO (nếu đầy thì giữ nguyên dữ liệu cũ và bật `OVF`); đọc trả phần tử đầu và lấy ra (nếu rỗng trả 0 và bật `UDF`) |
| `0x04` | `STATUS` | R/W1C | `0x08` | `[2:0] LEVEL` (0..4), `[3] EMPTY`, `[4] FULL`, `[5] OVF` (W1C), `[6] UDF` (W1C) |
| `0x08` | `CTRL` | R/W | 0 | `[0] EN`, `[1] IE_NE` (`LEVEL > 0`), `[2] IE_WM` (`LEVEL >= WM + 1`), `[4:3] WM` (ngưỡng 1..4). Ghi bit `[8] = 1` xoá nhanh con trỏ và cờ |
| `0x0C` | `PEEK` | R | 0 | Đọc phần tử đầu mà không lấy ra; ghi trả `PSLVERR` |

Ngắt mức đăng ký qua flop nối vào IRQC bit 7 (`SOC_IRQ_IPC_FIFO`). Test: `tb/unit/tb_ipc_fifo_apb.v`, `fw/tests/soc/ipc_fifo.S`, `fw/tests/soc/dual_ipc_fifo.S` (`CORE1=1`).

## 15. Gia tốc phần cứng SHA-256 và Secure Boot (`rtl/periph/sha256_apb.v`, 0x2000_B000, tuỳ chọn `EXTRA=1`)

Khe APB 13, tắt mặc định (bật qua `EXTRA=1` hoặc `SOC_HAS_SHA256=1`). Xử lý 1 block 512 bit theo chuẩn FIPS 180-4 với tham số `SHA_ROUND_CYCLES = 1` mặc định (1 vòng/chu kỳ, 64 chu kỳ/block; đặt `SHA_ROUND_CYCLES = 2` tách phép cộng `T1` thành 2 tầng qua flop `t1_q`, 128 chu kỳ/block để dự phòng timing mà không cần đổi firmware vì đọc cờ `DONE`), lưu trữ `W[0..15]` và `[a..h]` bằng chuỗi dịch có enable-flop để triệt tiêu cây mux lớn và không toggle khi rảnh hoặc khi `pmu_en_i = 0`. `PRDATA`, `PSLVERR` và `irq` xuất trực tiếp từ flop, 0 chu kỳ chờ. Riêng lệnh ghi `CTRL.INIT = 1` được nhận (khi `!BUSY`) có 7 chu kỳ chờ: `PREADY` hạ tới khi nạp xong 8 hằng số IV (`rtl/periph/sha256_apb.v` dòng 124, 140, 238 đến 248, 290).

| Offset | Tên | Truy cập | Reset | Ý nghĩa |
| --- | --- | --- | --- | --- |
| `0x00` | `CTRL` | R/W | 0 | `[0] INIT` (nạp tuần tự 8 hằng số IV FIPS 180-4 vào chuỗi dịch `[a..h]` trong 8 chu kỳ khi `!BUSY`, không bật `DONE`), `[1] START` (chạy 64 vòng nén khi `!BUSY`), `[2] IRQ_EN` (bật ngắt mức khi `DONE = 1`) |
| `0x04` | `STATUS` | R/W1C | 0 | `[0] BUSY` (chỉ đọc), `[1] DONE` (ghi 1 để xoá) |
| `0x10` | `DIN_BE` | W | 0 | Dịch 1 từ 32 bit big-endian vào `W[0..15]` khi `!BUSY`; đọc trả 0 |
| `0x14` | `DIN_LE` | W | 0 | Dịch 1 từ 32 bit little-endian (đảo thứ tự byte phần cứng) vào `W[0..15]` khi `!BUSY`; đọc trả 0 |
| `0x18` | `STATE` | W | 0 | Dịch 1 từ 32 bit vào `[a..h]` (ghi 8 từ theo thứ tự `H7..H0` khi ghép nhiều block) khi `!BUSY`; đọc trả 0 |
| `0x20` | `DIGEST` | R | 0 | Đọc tuần tự 8 từ kết quả `H7..H0` và dịch vòng khôi phục `[a..h]`; ghi trả `PSLVERR` |

Ngắt mức nối vào IRQC bit 8 (`SOC_IRQ_SHA256`). Firmware Boot ROM (`fw/boot/boot_sec.S` khi `SOC_HAS_SHA256 = 1`, đóng gói bằng `scripts/uart_pack.py --secure`; khi `EXTRA = 0` giữ nguyên `fw/boot/boot.S` `143/256` word mặc định) kiểm tra magic `"SECB"` (`0x53454342`), băm payload bằng `sha256_apb`, so khớp hằng thời gian 8 từ digest tham chiếu, bật `SYSCTRL.BOOT_LOCK = 1` rồi nhảy vào `entry + 0x28`; nếu sai chữ ký băm hoặc thiếu khối phần cứng thì từ chối boot (`NAK` ở chế độ UART, dừng `WFI` ở chế độ strap 0 / timeout). Test: `tb/unit/tb_sha256_apb.v`, `fw/tests/soc/sha256.S`, `make sim-boot` (`secboot_ok`, `secboot_bad`).

## 16. Khối quản lý năng lượng PMU (`rtl/periph/pmu_apb.v`, 0x2000_C000, tuỳ chọn `EXTRA=1`)

Khe APB 14, tắt mặc định (opt-in qua `EXTRA=1` hoặc `SOC_HAS_PMU=1`; mặc định không truyền cờ loại bỏ khối và nối cứng `pmu_en_* = 1`). Dùng hoàn toàn enable-flop (không chèn cell clock-gating thủ công để tương thích luồng ICG tự động của Genus) nhằm đóng băng hoạt động chuyển mạch của `ipc_fifo_apb` và `sha256_apb` khi không dùng, đồng thời đếm số chu kỳ ngủ `WFI` của lõi qua đường `core_sleep` sẵn có trong `soc_top`. `PRDATA` và `PSLVERR` xuất trực tiếp từ flop, 0 chu kỳ chờ.

| Offset | Tên | Truy cập | Reset | Ý nghĩa |
| --- | --- | --- | --- | --- |
| `0x00` | `PERIPH_EN` | R/W | `0x03` | `[0] EN_IPC_FIFO`, `[1] EN_SHA256`. Khi bit tương ứng bằng 0, ngoại vi dừng toàn bộ flop nội bộ, hạ `irq = 0` và trả `PSLVERR` với mọi truy cập APB |
| `0x04` | `STATUS` | R | `0x03` | `[1:0]` trạng thái enable hiện hành, `[8] IPC_ACTIVE`, `[9] SHA_BUSY`; ghi trả `PSLVERR` |
| `0x08` | `SLEEP_CNT` | R/W1C | 0 | `[15:0]` bộ đếm 16 bit tăng khi `core_sleep = 1` (`WFI`), giữ nguyên khi lõi chạy; ghi bit `0 = 1` để xoá về 0 |

Test: `tb/unit/tb_pmu_apb.v`, `fw/tests/soc/pmu.S`, `fw/tests/soc/dual_clint_pmu.S` (`CORE1=1`).

### 16.1 Genus `soc_top`, slow (nguồn: Genus 08/12 trên `~/extra_eval`)

Bảng diện tích tổng hợp và timing của 3 khối mở rộng (`ipc_fifo_apb`, `sha256_apb`, `pmu_apb`) trên GPDK45 góc slow:

| Cấu hình `soc_top` (góc slow) | Tắt (`EXTRA=0`) | Bật cả 3 (`EXTRA=1`) | Tách từng khối / Ghi chú |
| --- | --- | --- | --- |
| 1 lõi, `4,8 ns` | `135 121 µm²`, WNS `0` | `146 982 µm²` (`+8,8%`), WNS `0` | Chỉ IPC: `136 005 µm²`; chỉ SHA-256: `145 084 µm²`; chỉ PMU: `134 877 µm²` |
| 1 lõi, `6,667 ns` | `128 419 µm²` | `140 364 µm²` | Đạt timing ở 150 MHz |
| 2 lõi (`CORE1=1`), `6,667 ns` | `171 604 µm²` | `184 227 µm²` | 9 macro SRAM |
| Quét 1 lõi `WNS (ps)` (`4,7 / 4,6 / 4,5 / 4,4 ns`) | `−69 / −168 / −357 / −444` | `−126 / −224 / −308 / −588` | SHA 2 chu kỳ/vòng (`SHA_ROUND_CYCLES=2`) ở `4,4 ns`: `−595 ps` (không cải thiện → SHA không nằm trên đường găng) |
| GLS SAIF `10 ns` (cùng bộ hex) | CoreMark `0,5539 mW`<br>Dhrystone `0,4874 mW` | CoreMark `0,5611 mW` (`+1,3%`)<br>Dhrystone `0,4960 mW` (`+1,8%`) | Công suất mức cổng với hoạt độ SAIF thực tế |

Layout cuối giữ `EXTRA=0` vì mật độ ở cấu hình 2 lõi (`CORE1=1`) đã `≈ 91%`.
