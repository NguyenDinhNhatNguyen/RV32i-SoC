# Bản đồ địa chỉ và thanh ghi mới của V2 (V2-25)

Nháp ngày 30/11 của Nguyên, Phát duyệt và chốt. Chưa chốt thì chưa viết RTL cho các khối còn **TBD**. Bản V1 giữ nguyên ở `soc_spec.md`. Bậc S1, S2, S3 theo `../v2_plan.md`.

## 1. Slot APB mới

Bản V1 giải mã vùng `0x2` bằng `addr[15:12]`, slot trùng với số đó và chỉ nhận 0 đến 6. Slot 7 là accelerator, slot 8 là DMA (`rtl/bus/soc_map.vh`, `rtl/bus/apb_bridge.v`). Vì vậy địa chỉ mới từ `0x2000_7000` phải được ánh xạ riêng sang slot từ 9.

| Địa chỉ | Khối | Slot APB | Bậc | Người làm |
| --- | --- | --- | --- | --- |
| `0x2000_7000` | SYSCTRL | 9 | S2 | Phúc (V2-06) |
| `0x2000_8000` | CRC32 | 10 | S2 | Nguyên (V2-22) |
| `0x2000_9000` | Spinlock, mailbox | 11 | S3 | Nhân (V2-28) |
| `0x2000_A000` | CLINT của lõi 2, nếu tách khỏi Timer | 12 | S3 | Nhân (V2-28) |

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
| IMEM1 (lõi 2) | 4 KB | 1 | **TBD** |
| DMEM, 2 bank xen kẽ | 16 KB | 4 | `0x1000_0000`, như V1 |

Ràng buộc đã biết: boot ROM ở `0x0001_0000`, IMEM tối đa 64 KB để không đè boot ROM (`rtl/bus/soc_map.vh`), `fw/common/link.ld` phải khớp.

## 6. Câu hỏi mở cho Phát

1. IMEM1 đặt ở địa chỉ nào, và lõi 1 có ghi được vào IMEM1 để nạp chương trình cho lõi 2 không?
2. DMEM xen kẽ theo `addr[2]` (mỗi word đổi bank) hay chia nửa địa chỉ?
3. `mtimecmp` và `msip` của lõi 2 nằm trong Timer hay ở slot riêng?
4. Tên instance của 9 macro (cần cho floorplan, V2-30).
