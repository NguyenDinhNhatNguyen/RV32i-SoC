# Bản đồ địa chỉ và thanh ghi mới của V2 (V2-25)

Nháp ngày 30/11 của Nguyên. Phát chốt mục 5 và 6 ngày 01/12 (bộ nhớ, IMEM1, Timer của lõi 2, tên macro). Chưa chốt thì chưa viết RTL cho các khối còn **TBD**. Bản V1 giữ nguyên ở `soc_spec.md`. Bậc S1, S2, S3 theo `../v2_plan.md`.

## 1. Slot APB mới

Bản V1 giải mã vùng `0x2` bằng `addr[15:12]`, slot trùng với số đó và chỉ nhận 0 đến 6. Slot 7 là accelerator, slot 8 là DMA (`rtl/bus/soc_map.vh`, `rtl/bus/apb_bridge.v`). Vì vậy địa chỉ mới từ `0x2000_7000` phải được ánh xạ riêng sang slot từ 9.

| Địa chỉ | Khối | Slot APB | Bậc | Người làm |
| --- | --- | --- | --- | --- |
| `0x2000_7000` | SYSCTRL | 9 | S2 | Phúc (V2-06) |
| `0x2000_8000` | CRC32 | 10 | S2 | Nguyên (V2-22) |
| `0x2000_9000` | Spinlock, mailbox | 11 | S3 | Nhân (V2-28) |

- `SOC_APB_N` chỉ tăng tới số slot đã có RTL. Slot chưa có RTL thì bit `APB_EN` bằng 0 và bridge trả lỗi như địa chỉ không ánh xạ.
- `fw/tests/bus/bus.S` đang dùng `0x2000_7000` làm địa chỉ không có slot. Khi bật SYSCTRL phải đổi địa chỉ này sang `0x2000_F000`.

## 2. Ngắt

| Bit IRQC | Nguồn | Ghi chú |
| --- | --- | --- |
| 0, 1, 4 | UART, accelerator, DMA | Như V1 |
| 2 | GPIO | Đã chừa từ V1, V2-22 nối vào |
| 3 | SPI | Đã chừa từ V1, V2-22 nối vào |
| 5 | Watchdog | Đề xuất, **TBD** (Phúc) |

Ngắt theo lõi ở bậc S3 (`ENABLE` riêng, mailbox) là **TBD** (V2-28).

## 3. SYSCTRL

Tên thanh ghi theo phương án N36-X. Offset, độ rộng, giá trị reset là **TBD**, Phúc đề xuất và Phát chốt.

| Thanh ghi | Việc | Cần chốt |
| --- | --- | --- |
| `SOC_ID` | Mã nhận dạng, chỉ đọc | Giá trị |
| `RESET_CAUSE` | Nguyên nhân reset gần nhất (chân `rst_n`, watchdog) | Flop này không được xoá bởi reset của watchdog |
| `BOOT_LOCK` | Khoá ghi IMEM từ bus dữ liệu | Không chặn đường ghi `tohost` và `fence_i` của riscv-tests (`../gls_soc.md` mục 1) |
| `WDT_*` | Bật, nạp giá trị, "kick", đọc bộ đếm | Danh sách thanh ghi, mạch reset (duyệt trước khi viết RTL) |
| `CORE1_CTRL` | Thả lõi 2 chạy (bậc S3) | Reset phải giữ lõi 2 đứng |

## 4. CRC32

Chi tiết thanh ghi ở `periph.md` mục 11. CRC-32 như zlib (đa thức đảo `0xEDB88320`), cùng loại với bootloader (`fw/boot/boot.S`).

## 5. Bộ nhớ (bậc S3)

| Vùng | Kích thước | Số macro `sram_2k_macro` | Địa chỉ |
| --- | --- | --- | --- |
| IMEM0 (lõi 1) | 16 KB | 4 | `0x0000_0000`, như V1 |
| IMEM1 (lõi 2) | 4 KB | 1 | `0x0000_8000` đến `0x0000_8FFF` |
| DMEM, 2 bank chia đôi theo `addr[13]` | 16 KB | 4 | Bank 0 `0x1000_0000` đến `0x1000_1FFF`, bank 1 `0x1000_2000` đến `0x1000_3FFF` |

Ràng buộc đã biết: boot ROM ở `0x0001_0000`, IMEM tối đa 64 KB để không đè boot ROM (`rtl/bus/soc_map.vh`), `fw/common/link.ld` phải khớp.

## 6. Quyết định của Phát (01/12)

1. **IMEM1 ở `0x0000_8000`, 4 KB.** Trong vùng `0x0`, `addr[16] = 0` và `addr[15] = 1` chọn IMEM1. Khoảng `0x0000_4000` đến `0x0000_7FFF` vẫn trả lỗi, để IMEM0 có chỗ lớn thêm. Lõi 1 ghi được IMEM1 qua bus dữ liệu để nạp chương trình cho lõi 2, giống bootloader nạp IMEM0. Lõi 2 chỉ đọc lệnh từ IMEM1, reset vector của lõi 2 là `0x0000_8000`, và lõi 2 đứng yên tới khi `CORE1_CTRL.RUN = 1`. `BOOT_LOCK` khoá cả IMEM1.
2. **DMEM chia đôi theo `addr[13]`, không xen kẽ.** `sram_array` đã chọn macro theo word index `[11:10]` (bit cao), nên chia đôi chỉ là gộp 2 cặp macro: không phải sửa `sram_array`, logic bắt `tohost` của `tb_soc`, `scripts/gls_paths.py` hay cách LEC ghép macro. Mỗi lõi để stack và dữ liệu riêng ở nửa của mình. Dhrystone của lõi 1 dùng khoảng 12 KB nên đi qua cả hai nửa, hai lõi chỉ tranh nhau khi lõi 2 cũng dùng nửa trên.
3. **`mtimecmp` và `msip` của lõi 2 nằm trong Timer (slot 0).** Thêm `0x14` `MTIMECMP1_LO`, `0x18` `MTIMECMP1_HI` (reset `0xFFFFFFFF` như lõi 1), `0x1C` `MSIP1`, dùng chung `mtime`. Bỏ slot 12 (`0x2000_A000`) ở mục 1.
4. **Tên macro.** Giữ tên 8 macro cũ: IMEM0 là `u_imem.u_sram.u_arr.g_multi.g_bank[0..3].u_mac`, DMEM là `u_dmem.u_arr.g_multi.g_bank[0..3].u_mac`, để floorplan, `gls_paths.py` và LEC không đổi. IMEM1 đặt tên `u_core1_imem`, với 1 macro là `u_core1_imem.u_sram.u_arr.g_one.u_mac`. Không đặt `u_imem1`, vì `pnr/scripts/soc_floorplan.tcl` lọc macro bằng `*u_imem*` và sẽ xếp nhầm macro thứ 9 vào hàng IMEM (5 macro × 80 µm gần kín lõi 420 µm). V2-30 đặt riêng macro này.

## 7. Cách làm bus cho hai lõi (V2-26)

Đề xuất của Phát ngày 01/12, làm theo hai bước để kịp kiểm giữa S3 ngày 05/12:

1. **Bước 1: dùng lại `sys_bus` với `N_MASTER = 4`** (lõi 1, lõi 2, DMA, một cổng bỏ trống). `sys_bus` đã có trọng tài round-robin cho 1, 2, 4 master. Ngày 01/12 `tb_sys_bus` chạy ở `N_MASTER = 4` PASS 12 000 request (đọc, ghi, lỗi địa chỉ, lỗi APB). Testbench chưa kiểm thứ tự round-robin khi có hơn 2 master. Việc thêm vào `sys_bus` là slave IMEM1 cho đường ghi của lõi 1. Bus chỉ có 1 yêu cầu chờ phản hồi, nên hai lõi truy cập xen nhau, không song song.
2. **Bước 2, chỉ khi bước 1 đã qua kiểm giữa: crossbar** cho phép hai bank DMEM phục vụ hai master cùng lúc. Bước 1 vẫn là đường lui nếu crossbar không kịp.
