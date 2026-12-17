# Đặc tả SoC (SP-01)

Chốt ngày 25/10. Phần lõi chi tiết nằm ở `docs/spec/core.md`, tài liệu này chỉ ghi những gì các khối phải thống nhất với nhau: clock, reset, bus, bản đồ địa chỉ, bộ nhớ, ngắt và giao diện accelerator. Thanh ghi của từng ngoại vi và chân ngoài của `soc_top` nằm ở `docs/spec/periph.md`.

Mục 7 ghi 5 điểm từng mâu thuẫn giữa Doc kế hoạch, spec lõi và kết quả kiểm tra server, cùng quyết định đã chốt. Cả 5 điểm đã được làm đúng như vậy trong RTL và đối chiếu với đề bài (FinalProject, 16/10): đề không quy định điểm nào trong số này.

## 1. Clock và reset

- Một miền clock `clk`, không có CDC. Đề yêu cầu tối thiểu 50 MHz (chu kỳ 20 ns). Nhóm chốt 100 MHz ngày 18/11: tổng hợp và PnR ở 9 ns, signoff ở 10 ns (`docs/implementation/timing_results.md` mục 5, 6).
- **Chốt 18/11: giữ nguyên RTL và boot ROM ở 100 MHz.** Giá trị reset `BAUDDIV = 27` và tham số bootloader (`BOOT_CLK_HZ`, `BOOT_BAUD`, `BOOT_TIMEOUT`) vẫn tính cho 50 MHz. Ở 100 MHz, UART sau reset và bootloader chạy 230 400 baud, timeout của bootloader là 0,5 s. Chương trình cần 115200 baud thì tự ghi `BAUDDIV = 54`. Không sửa vì boot ROM là logic, đổi nội dung là đổi netlist, phải tổng hợp, PnR, LEC, GLS lại. Nếu thầy yêu cầu 115200 ngay sau reset thì sửa trong vòng ECO cuối (STA-06, PD-08, trước 03/12).
- Reset `rst_n` tích cực mức thấp, bất đồng bộ khi assert, đồng bộ khi deassert.
- Một bộ đồng bộ reset 2 flop ở `soc_top`. Mọi khối dùng chung ngõ ra của bộ đồng bộ này.
- SDC: chỉ false path từ chân `rst_n` tới bộ đồng bộ. Đường deassert sau đó phải kiểm recovery/removal.

## 2. Bus hệ thống

Dùng đúng giao thức trong `docs/spec/core.md` mục 5.1, tóm tắt:

| Kênh | Tín hiệu | Hướng |
| --- | --- | --- |
| Yêu cầu | `req_valid`, `req_ready`, `addr[31:0]`, `we`, `be[3:0]`, `wdata[31:0]` | master → slave, riêng `req_ready` ngược lại |
| Phản hồi | `rsp_valid`, `rdata[31:0]`, `err` | slave → master |

- Yêu cầu được nhận khi `req_valid && req_ready`. `req_ready=0` là wait state.
- Mỗi yêu cầu có đúng một `rsp_valid`, sớm nhất ở chu kỳ sau, theo thứ tự. Tối đa 1 yêu cầu đang chờ.
- `err` chỉ có nghĩa khi `rsp_valid=1`, khi đó `rdata=0`.
- `sys_bus` có tham số `N_MASTER` (1 lúc đầu, 2 khi có DMA, 4 khi bật lõi 2 `ENABLE_CORE1 = 1`, trọng tài round-robin).

Ngoại vi tốc độ thấp nối qua một cầu `bus → APB3` (theo mục "Đối chiếu với phương án chuẩn" của Doc kế hoạch). Mỗi ngoại vi là một APB3 slave, `PSLVERR` của slave được cầu chuyển thành `err`.

## 3. Bản đồ địa chỉ

Giải mã bằng `addr[31:28]` chọn vùng, `addr[15:12]` chọn ngoại vi trong vùng `0x2`.

| Vùng | Địa chỉ gốc | Kích thước | Ghi chú |
| --- | --- | --- | --- |
| IMEM | 0x0000_0000 | xem mục 7.2 | `.text`, đọc/ghi được từ bus để nạp chương trình |
| IMEM1 | 0x0000_8000 | 4 KB | V2-26 (`ENABLE_CORE1 = 1`), IMEM riêng của lõi 2 (`docs/spec/v2_map.md` mục 6) |
| Boot ROM | 0x0001_0000 | 1 KB | Reset vector (mục 7.1), chỉ cổng nạp lệnh đọc. Xem `docs/spec/periph.md` |
| DMEM | 0x1000_0000 | xem mục 7.2 | `.rodata`, `.data`, `.bss`, stack ở đỉnh |
| Timer | 0x2000_0000 | 4 KB | Khe APB 0: mtime/mtimecmp kiểu CLINT. Thanh ghi ở `docs/spec/periph.md` |
| UART | 0x2000_1000 | 4 KB | Khe APB 1, thanh ghi ở `docs/spec/periph.md` |
| GPIO | 0x2000_2000 | 4 KB | Khe APB 2, thanh ghi ở `docs/spec/periph.md` |
| SPI | 0x2000_3000 | 4 KB | Khe APB 3, tầng 1 |
| I2C | 0x2000_4000 | 4 KB | Khe APB 4, tầng 2 |
| PWM | 0x2000_5000 | 4 KB | Khe APB 5, tầng 1 |
| IRQ ctrl | 0x2000_6000 | 4 KB | Khe APB 6: bộ gom ngắt rút gọn (RTL-11), xem mục 5 |
| SYSCTRL | 0x2000_7000 | 4 KB | Khe APB 9: V2-06, watchdog, `BOOT_LOCK`, `CORE1_CTRL` (`docs/spec/periph.md` mục 12) |
| CRC32 | 0x2000_8000 | 4 KB | Khe APB 10: V2-22, thanh ghi ở `docs/spec/periph.md` mục 11 |
| SMP | 0x2000_9000 | 4 KB | Khe APB 11: V2-28 (`ENABLE_CORE1 = 1`), spinlock & mailbox (`docs/spec/periph.md` mục 13) |
| IPC FIFO | 0x2000_A000 | 4 KB | Khe APB 12 (tuỳ chọn `EXTRA = 1` / `SOC_HAS_IPC_FIFO = 1`), xem `docs/spec/periph.md` mục 14 |
| SHA-256 | 0x2000_B000 | 4 KB | Khe APB 13 (tuỳ chọn `EXTRA = 1` / `SOC_HAS_SHA256 = 1`), xem `docs/spec/periph.md` mục 15 |
| PMU | 0x2000_C000 | 4 KB | Khe APB 14 (tuỳ chọn `EXTRA = 1` / `SOC_HAS_PMU = 1`), xem `docs/spec/periph.md` mục 16 |
| Accelerator | 0x3000_0000 | 4 KB | Khe APB 7, bản đồ thanh ghi ở `docs/spec/accel.md` |
| DMA | 0x4000_0000 | 4 KB | Khe APB 8, tầng 2 (`ENABLE_DMA = 1`) |

`tb/core/core_tb_map.vh` và `fw/common/link.ld` phải khớp bảng này.

## 4. Bộ nhớ

Kết quả HT-01 (21/10): trên server có macro `sram_2k_macro`.

| Thông số | Giá trị |
| --- | --- |
| Tổ chức | 1024 word × 32 bit = 4 KB |
| Kích thước | 80 × 100 µm |
| Chân | `CLK`, `CEN` (tích cực thấp), `WEN` (tích cực thấp), `A[9:0]`, `D[31:0]`, `Q[31:0]` |
| Ghi theo byte | Không có |
| File | LEF, `.lib`, model `.v`. Không có GDS và CDL, thầy xác nhận không cần (22/10) |

Đọc đồng bộ: `Q` có ở chu kỳ sau, khớp luật `rsp_valid` ở chu kỳ sau của bus.

## 5. Ngắt

- Lõi có 3 ngõ vào mức: `irq_software_i`, `irq_timer_i`, `irq_external_i` (`docs/spec/core.md` mục 4.10).
- `irq_timer_i` lấy từ Timer (mtime ≥ mtimecmp).
- `irq_external_i` là OR của các nguồn ngoại vi qua bộ gom ngắt rút gọn (RTL-11): bit 0 UART, 1 accelerator (`irq` của wrapper), 2 GPIO và 3 SPI (V2-22), 4 DMA (`ENABLE_DMA = 1`), 5 watchdog (`ENABLE_SYSCTRL = 1`), 6 mailbox 1 (`ENABLE_CORE1 = 1`), cùng hai nguồn tuỳ chọn khi `EXTRA = 1`: bit 7 `ipc_fifo` (`SOC_HAS_IPC_FIFO = 1`) và bit 8 `sha256` (`SOC_HAS_SHA256 = 1`). Tổng số nguồn `SOC_IRQ_N = 7` mặc định và `9` khi `EXTRA = 1`. Gán bit chi tiết ở `docs/spec/periph.md` mục 4.
- Thanh ghi của bộ gom ngắt:
  - `PENDING` (0x00) chỉ đọc. Mỗi bit phản ánh trực tiếp mức của một nguồn ngắt.
  - `ENABLE` (0x04) đọc ghi.
  - `irq_external_i = OR(PENDING & ENABLE)`.
- Phần mềm xoá ngắt tại chính ngoại vi, ví dụ đọc `DATA` của UART, ghi 1 vào bit `DONE` của thanh ghi `STATUS` (0x004) của accelerator.
- Lý do: các nguồn ngắt là dạng mức. Nếu `PENDING` kiểu ghi 1 để xoá thì bit sẽ bật lại ngay khi nguồn vẫn còn giữ mức.

## 6. Accelerator

- Nối như một APB3 slave, dùng `rtl/accel/accel_apb.v` đã có (APB3 chỉ truy cập word, `PSLVERR` cho địa chỉ không định nghĩa và khi ghi vào C_BUF).
- Bản đồ thanh ghi (base 0x3000_0000): CTRL 0x000, STATUS 0x004, INFO 0x008, A_BUF 0x100, B_BUF 0x200, C_BUF 0x300. Chi tiết ở `docs/spec/accel.md`.
- `irq` của accelerator vào bộ gom ngắt (mục 5).
- Firmware dùng `fw/accel.h`.

## 7. Các quyết định đã chốt (25/10)

### 7.1 Reset vector

- Doc kế hoạch: 0x0000_0000 (đầu IMEM).
- `rv32_core`: mặc định `RESET_PC = 0x0001_0000` (boot ROM).
- **Chốt:** giữ 0x0001_0000 như lõi (`SOC_BOOT_BASE` trong `rtl/bus/soc_map.vh`). RTL-08 đã có boot ROM nhỏ để nạp IMEM. Trong mô phỏng, tham số `RESET_PC` đặt lại 0x0000_0000 để chạy thẳng chương trình nạp bằng `$readmemh`.
- **Chân strap `gpio_i[0]`** (D-039, `docs/design/boot_rom_and_loader.md` mục 2): boot ROM đọc chân này ngay sau reset.

| `gpio_i[0]` | Hành vi |
| --- | --- |
| 0 | Nhảy thẳng về đầu IMEM (0x0000_0000), không đụng UART |
| 1 | Chờ bootloader UART tối đa `TIMEOUT_CYCLES`. Nạp xong hoặc hết giờ thì nhảy về 0x0000_0000 |

Board cần jumper kéo `gpio_i[0]` lên 1 khi muốn nạp chương trình. Sau khi boot, chân này dùng như GPIO bình thường. Bản build không có GPIO đọc chân bị lỗi bus, trap về nhánh nhảy IMEM, giống strap 0.

### 7.2 Dung lượng IMEM và DMEM

- Một macro chỉ 4 KB. `tb/core/core_tb_map.vh` đang giả định mỗi vùng 16 KB.
- CoreMark cần khoảng 12–16 KB cho `.text` và vài KB cho dữ liệu và stack. Dhrystone nhỏ hơn nhiều.
- Phương án:

| Phương án | IMEM | DMEM | Số macro | Diện tích macro | Chạy được |
| --- | --- | --- | --- | --- | --- |
| A | 4 KB | 4 KB | 2 | 0,016 mm² | Dhrystone, riscv-tests |
| B | 8 KB | 8 KB | 4 | 0,032 mm² | Dhrystone, có thể CoreMark bản thu gọn |
| C | 16 KB | 16 KB | 8 | 0,064 mm² | CoreMark, khớp testbench hiện tại |

- **Chốt:** C, 8 macro (`SOC_IMEM_BANK_W = SOC_DMEM_BANK_W = 2`). Khớp testbench và đủ cho CoreMark (điểm PPA). Đề bài chỉ yêu cầu SRAM hard macro, không giới hạn số macro. Die ước lượng ở `docs/design/floorplan.md`. Muốn đổi sang A hoặc B chỉ cần sửa `BANK_W` và `SIZE` trong `soc_map.vh`.

### 7.3 Ghi theo byte (SB, SH)

- Lõi phát `be[3:0]`, macro không có chân ghi theo byte.
- **Chốt:** wrapper SRAM (RTL-08, `rtl/mem/sram_wrap.v`) đọc–sửa–ghi khi `be != 4'b1111`. Chu kỳ 1 đọc word với `req_ready=0`, chu kỳ 2 ghép byte mới và ghi. Store byte/half mất thêm 1 chu kỳ, đúng luật wait state của bus. SW và mọi lệnh đọc vẫn 1 chu kỳ.

### 7.4 Địa chỉ không ánh xạ

- Doc kế hoạch: đọc trả 0, ghi bị bỏ qua.
- `docs/spec/core.md`: slave lỗi trả `err`, lõi gây access fault.
- **Chốt:** trả `err` như spec lõi (`sys_bus.v`, slave lỗi `S_ERR`). Lỗi phần mềm lộ ra ngay thay vì đọc ra 0 âm thầm, và `accel_apb` đã làm vậy với `PSLVERR`.

### 7.5 Đường nối accelerator

- Bus của lõi trả dữ liệu ở chu kỳ sau. `accel_wrapper` trả `s_rdata` ngay trong chu kỳ.
- **Chốt:** nối qua cầu APB bằng `accel_apb`, khe APB số 7 trong `soc_top.v` (mục 6). Không cần sửa wrapper, và ngoại vi nào cũng đi cùng một đường.

## 8. Trạng thái

| Mục | Trạng thái |
| --- | --- |
| 1. Clock, reset | Đã chốt, theo Doc kế hoạch |
| 2. Bus | Đã chốt, theo `docs/spec/core.md` 5.1 |
| 3. Bản đồ địa chỉ | Đã chốt |
| 4. Bộ nhớ | Đã chốt (7.2, 7.3) |
| 5. Ngắt | Đã chốt (IRQ ctrl, PENDING chỉ đọc, 23/10) |
| 6. Accelerator | Đã chốt (7.5) |
