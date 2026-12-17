# Bản đồ địa chỉ và thanh ghi mới của V2 (V2-25)

Nháp ngày 30/11 của Nguyên. Phát chốt mục 5 và 6 ngày 01/12 (bộ nhớ, IMEM1, Timer của lõi 2, tên macro). Chưa chốt thì chưa viết RTL cho các khối còn **TBD**. Bản V1 giữ nguyên ở `soc_spec.md`. Bậc S1, S2, S3 theo `../v2_plan.md`.

## 1. Slot APB mới

Bản V1 giải mã vùng `0x2` bằng `addr[15:12]`, slot trùng với số đó và chỉ nhận 0 đến 6. Slot 7 là accelerator, slot 8 là DMA (`rtl/bus/soc_map.vh`, `rtl/bus/apb_bridge.v`). Vì vậy địa chỉ mới từ `0x2000_7000` phải được ánh xạ riêng sang slot từ 9.

| Địa chỉ | Khối | Slot APB | Bậc | Người làm |
| --- | --- | --- | --- | --- |
| `0x2000_7000` | SYSCTRL | 9 | S2 | Phúc (V2-06) |
| `0x2000_8000` | CRC32 | 10 | S2 | Nguyên (V2-22) |
| `0x2000_9000` | Spinlock, mailbox (`smp_apb`, chỉ khi `ENABLE_CORE1 = 1`) | 11 | S3 | Phát làm thay Nhân 04/12 (V2-28) |
| `0x2000_A000` | Hàng đợi thông điệp `ipc_fifo_apb` (`SOC_HAS_IPC_FIFO = 1`) | 12 | Mở rộng (`EXTRA=1`) | Nhân (mục 9) |
| `0x2000_B000` | Gia tốc SHA-256 `sha256_apb` (`SOC_HAS_SHA256 = 1`) | 13 | Mở rộng (`EXTRA=1`) | Nhân (mục 9) |
| `0x2000_C000` | Quản lý enable-flop & đếm WFI `pmu_apb` (`SOC_HAS_PMU = 1`) | 14 | Mở rộng (`EXTRA=1`) | Nhân (mục 9; `SOC_APB_N = 12` mặc định, `15` khi `EXTRA = 1`) |

- `SOC_APB_N` chỉ tăng tới số slot đã có RTL. Slot chưa có RTL thì bit `APB_EN` bằng 0 và bridge trả lỗi như địa chỉ không ánh xạ.
- `fw/tests/bus/bus.S` và `fw/tests/soc/crc_irq.S` đã đổi địa chỉ không có slot từ `0x2000_7000` sang `0x2000_F000` (V2-06).

## 2. Ngắt

| Bit IRQC | Nguồn | Ghi chú |
| --- | --- | --- |
| 0, 1, 4 | UART, accelerator, DMA | Như V1 |
| 2 | GPIO | Đã chừa từ V1, V2-22 nối vào |
| 3 | SPI | Đã chừa từ V1, V2-22 nối vào |
| 5 | Watchdog | Đã nối 04/12: `SOC_IRQ_WDT`, bằng 0 khi `ENABLE_SYSCTRL = 0` (mục 3) |
| 6 | Mailbox 1 (lõi 2 gửi lõi 1) | Đã nối 04/12: `SOC_IRQ_MBOX`, `SOC_IRQ_N = 7` mặc định, bằng 0 khi không có lõi 2 (mục 8) |
| 7 | IPC FIFO (`ipc_fifo_apb`) | Tuỳ chọn `EXTRA = 1` (`SOC_HAS_IPC_FIFO = 1`): `SOC_IRQ_IPC_FIFO`, khe 12 (`0x2000_A000`, mục 9) |
| 8 | SHA-256 (`sha256_apb`) | Tuỳ chọn `EXTRA = 1` (`SOC_HAS_SHA256 = 1`): `SOC_IRQ_SHA256`, khe 13 (`0x2000_B000`); `SOC_IRQ_N = 7` mặc định, `9` khi `EXTRA = 1` (mục 9) |

Ngắt theo lõi ở bậc S3 (`ENABLE` riêng, mailbox) là **TBD** (V2-28) (đã chốt 04/12, mục 8: không nhân đôi IRQC. Lõi 2 có ngắt timer và phần mềm riêng trong Timer, ngắt ngoài của lõi 2 lấy thẳng từ mailbox 0. Các ngắt ngoại vi vẫn chỉ về lõi 1).

## 3. SYSCTRL

Phúc đề xuất, Phát chốt 01/12. Thanh ghi ở `periph.md` mục 12, RTL `rtl/periph/sysctrl_apb.v`, tham số `ENABLE_SYSCTRL` (mặc định 1, `0` để tắt). Địa chỉ trống dùng trong test lỗi bus đổi từ `0x2000_7000` sang `0x2000_F000` (`bus.S`, `crc_irq.S`).

| Thanh ghi | Offset | Chốt |
| --- | --- | --- |
| `SOC_ID` | 0x00 | `0x0036_0200`, chỉ đọc |
| `RESET_CAUSE` | 0x04 | bit0 PIN, bit1 WDT, ghi 1 để xoá. Flop dùng reset chỉ từ chân `rst_n`, không bị reset của watchdog xoá |
| `BOOT_LOCK` | 0x08 | bit0, ghi 1 để bật, giữ tới reset. Reset 0 nên không chặn `tohost` và `fence_i` của riscv-tests. Khi bật, lệnh ghi IMEM bị bỏ (không báo lỗi bus). Khoá cả IMEM1 khi có |
| `WDT_CTRL`, `WDT_LOAD`, `WDT_KICK`, `WDT_COUNT`, `WDT_STATUS` | 0x0C đến 0x1C | Watchdog hai giai đoạn, khoá kick `0x5A5A_A5A5`. Reset AND với `rst_n` ở đầu vào `reset_sync` |
| `CORE1_CTRL` | 0x20 | bit0 RUN, reset 0 giữ lõi 2 đứng (bậc S3) |

Ngắt watchdog (IRQC bit 5) đã nối ngày 04/12 (`wdt_irq.S`; sau khi thêm mailbox 1 cùng ngày, `SOC_IRQ_N = 7` mặc định và `9` khi `EXTRA = 1`, `soc.S` kiểm theo `SOC_IRQ_N`. `tb_sysctrl_apb` thêm 4 trường hợp biên: `WDT_LOAD = 0` mỗi tầng 1 chu kỳ, kick trùng chu kỳ về 0 thì kick thắng và không xoá `TIMEOUT`, set trùng chu kỳ với W1C thì set thắng, `WDT_LOAD` mới chỉ có hiệu lực ở lần nạp lại kế tiếp).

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
### 7.1 Việc cụ thể của bước 1 (đọc code ngày 02/12)

Mọi thay đổi đặt sau tham số `ENABLE_CORE1` (mặc định 0), nên V1 và bậc S1, S2 không đổi. Lõi 2 dùng cùng loại lõi với lõi 1: build mặc định thì cả hai là `rv32_core` (3 tầng), `CORE5=1` thì cả hai là `rv32_core5`. Hai lõi có cùng cổng và cùng tham số `RESET_PC`, nên chỉ cần đặt lõi 2 trong cùng khối `` `ifdef CORE5 `` với lõi 1 (sửa 03/12, vì nhóm nghiêng về giữ lõi 3 tầng, `docs/implementation/timing_results.md` mục 8).

| File | Thay đổi | Người |
| --- | --- | --- |
| `rtl/bus/soc_map.vh` | `SOC_IMEM1_BASE` `0x0000_8000`, `SOC_IMEM1_SIZE` 4096, `SOC_DMEM_HALF` `0x1000_2000` (nửa trên của DMEM cho lõi 2). Đã hoàn thành 04/12, thêm `SOC_IMEM1_BANK_W` 0 và `SOC_ENABLE_CORE1_DEFAULT` (mặc định 0) | Phát |
| `rtl/mem/imem_port.v` | Tham số `BASE` (mặc định 0) để so địa chỉ fetch với `BASE` thay vì 0, và `BOOT_EN` (mặc định 1) để IMEM1 không có boot ROM. IMEM1 là `imem_port #(.BANK_W(0), .BASE(32'h8000), .BOOT_EN(0))` tên `u_core1_imem`. Đã hoàn thành 02/12: boot ROM và flop chọn ROM nằm trong khối `g_boot`, nên tên trong netlist đổi thành `u_imem/g_boot.*` | Phát |
| `rtl/bus/sys_bus.v` | Slave mới `imem1_*`, chọn khi vùng `0x0`, `addr[15] = 1` và địa chỉ dưới `0x0000_9000`, chỉ khi tham số `ENABLE_IMEM1 = 1`. Không đổi gì khi bằng 0. Đã hoàn thành 03/12: `soc_top` nối tạm 4 cổng `imem1_*` ở mức tắt, `tb_sys_bus` có cấu hình 4 master với IMEM1 | Phát |
| `rtl/bus/soc_top.v` | `ENABLE_CORE1`: thêm `u_core1` (`rv32_core` hoặc `rv32_core5` theo `CORE5`) với `RESET_PC = 32'h0000_8000`, fetch vào `u_core1_imem`, cổng dữ liệu là master 2 của `sys_bus` (`N_MASTER = 4`: 0 lõi 1, 1 DMA, 2 lõi 2, 3 bỏ trống). Lõi 2 bị giữ reset khi `CORE1_CTRL.RUN = 0`: reset của lõi 2 là `rst_n_sync` AND với `RUN`, `RUN` ra từ flop nên nhả reset đồng bộ, Tempus kiểm recovery/removal như các đường reset khác. Đã hoàn thành 04/12: reset của lõi 2 là flop `c1_rst_n_q` (reset bởi `rst_n_sync`, nạp `core1_run`), `BOOT_LOCK` chặn cả đường ghi IMEM1, lõi 2 chưa có ngắt (V2-28). Bật bằng `CORE1=1` ở Makefile và `synth_soc.tcl`, Genus khi đó đòi 9 macro (`N_MACRO` tự suy ra) | Phát |
| `rtl/core/rv32_csr.v`, `rtl/core5/rv32_core5.v` | Tham số `HART_ID` (mặc định 0) cho `mhartid`. Hiện `mhartid` luôn đọc 0 | Nhân (V2-27) |
| `rtl/periph/timer_apb.v`, IRQC | `MTIMECMP1`, `MSIP1` ở `0x14` đến `0x1C`, ngắt riêng cho lõi 2. Phần Timer đã hoàn thành 04/12 (Phát làm thay): tham số `N_HART`, `soc_top` nối `irq_timer1`, `irq_software1` vào lõi 2. Phần ngắt ngoài theo lõi đã chốt 04/12 (mục 8) | Nhân (V2-28) |
| `fw/common/link_core1.ld` | Chương trình lõi 2: `.text` ở IMEM1 `0x0000_8000`, dữ liệu và stack ở nửa trên DMEM. `link.ld` của lõi 1 giữ nguyên cho benchmark một lõi. Chương trình hai lõi dùng linker riêng cho lõi 1 với nửa dưới DMEM. Đã hoàn thành 02/12 | Phát |
| `tb/soc/tb_soc.v` | Nạp ảnh IMEM1 (`+imem1=`) và đường dẫn macro thứ 9 cho GLS. Đã hoàn thành 04/12: `elf2hex.py --imem1`, `link_dual.ld` (section `.core1` ở IMEM1), `gls_paths.py` ghi `GLS_C1`. Test hai lõi ở `docs/verification/dual_core_tests.md` | Hiếu (V2-29) |

Không cần đổi DMEM ở bước 1: `sys_bus` chỉ có 1 yêu cầu chờ phản hồi, nên chia bank chưa có tác dụng. Chia đôi theo `addr[13]` chỉ làm khi có crossbar.

Kiểm giữa S3 ngày 05/12:

1. `tb_sys_bus` 4 master PASS, có kiểm thứ tự round-robin (đã có từ 02/12).
2. Test đơn vị `imem_port` với `BASE = 0x8000`, `BOOT_EN = 0`: fetch trong IMEM1 đúng, ngoài vùng trả lỗi, đường ghi từ bus đúng (đã hoàn thành 02/12, `make unit-bus`).
3. Một chương trình hai lõi trên `tb_soc`: lõi 1 chép chương trình vào IMEM1 qua bus, ghi `CORE1_CTRL.RUN = 1`, lõi 2 ghi một giá trị vào nửa trên DMEM, lõi 1 đọc thấy rồi ghi `tohost`. Đã hoàn thành 04/12: `fw/tests/soc/dual_core.S` (`make fw-soc CORE1=1`), PASS ở M0W0, M1W1 với cả lõi 3 tầng và `CORE5=1`. Thêm bắt tay hai chiều và kiểm `BOOT_LOCK` chặn IMEM1. Cấy lỗi lõi 2 không ra khỏi reset thì FAIL ở test 5, `BOOT_LOCK` không chặn IMEM1 thì FAIL ở test 7.
4. `fw-soc`, `fw-bus`, `isa-core` với `ENABLE_CORE1 = 0` không đổi số PASS (đã hoàn thành 04/12: fw-soc 135, fw-bus 124, lint-all 0 warning ở cả `CORE1=0` và `CORE1=1`).

Phụ thuộc: `CORE1_CTRL` có trong SYSCTRL của Phúc (đã push 04/12). Chưa có `HART_ID` thì lõi 2 vẫn chạy được, phân biệt hai lõi bằng `RESET_PC`.

## 8. Spinlock, mailbox và ngắt theo lõi (Phát chốt 04/12)

Phát chốt và làm thay Nhân (V2-28). Thanh ghi ở `periph.md` mục 13.

| Phần | Chốt | RTL |
| --- | --- | --- |
| Spinlock | 8 khoá `LOCK0..7` ở `0x2000_9000`. Đọc là thử lấy (trả 0 khi lấy được), ghi 0 là nhả. Nguyên tử vì `sys_bus` chỉ có 1 yêu cầu chờ | `rtl/periph/smp_apb.v`, khe 11 |
| Mailbox | `MBOX0` (lõi 1 gửi lõi 2), `MBOX1` (lõi 2 gửi lõi 1), `MBOX_STATUS`, `MBOX_IRQ_EN`. Ghi thì đầy, đọc thì rỗng | Cùng khối |
| Ngắt theo lõi | Không nhân đôi IRQC. Lõi 2: timer và phần mềm qua `MTIMECMP1`, `MSIP1` (mục 6), ngắt ngoài từ mailbox 0. Lõi 1: thêm IRQC bit 6 cho mailbox 1. Mọi ngắt ngoại vi vẫn chỉ về lõi 1 | `timer_apb` (`N_HART`), `soc_top`, `soc_map.vh` (`SOC_IRQ_MBOX`, `SOC_IRQ_N = 7`) |

Mọi phần đều sau `ENABLE_CORE1` hoặc có mặc định giữ nguyên V1: với `CORE1=0` khe 11 trả lỗi như địa chỉ không ánh xạ, IRQC bit 6 bằng 0.

`HART_ID` (V2-27) chưa làm: muốn có thì phải sửa `rtl/core/rv32_core.v`, mà quy tắc repo đang cấm (`v2_plan.md` mục 4). Lõi 2 vẫn chạy được, hai lõi phân biệt bằng `RESET_PC`. Chờ nhóm quyết.

## 9. Ngoại vi mở rộng tuỳ chọn (mặc định tắt: `SOC_APB_N = 12`, `SOC_IRQ_N = 7`; bật qua `EXTRA=1` hoặc từng `SOC_HAS_*=1`)

| Địa chỉ | Khối | Khe APB | Bit IRQC | Cờ bật/tắt | Ghi chú |
| --- | --- | --- | --- | --- | --- |
| `0x2000_A000` | `ipc_fifo_apb` | 12 | 7 (`SOC_IRQ_IPC_FIFO`) | `SOC_HAS_IPC_FIFO` | Hàng đợi thông điệp 4 × 32 bit có ngắt ngưỡng, bổ sung cho mailbox 1 từ của `smp_apb` |
| `0x2000_B000` | `sha256_apb` | 13 | 8 (`SOC_IRQ_SHA256`) | `SOC_HAS_SHA256` | Gia tốc băm SHA-256 1 block 512 bit (1 vòng/chu kỳ, 64 vòng) phục vụ Secure Boot trong Boot ROM |
| `0x2000_C000` | `pmu_apb` | 14 | — | `SOC_HAS_PMU` | Quản lý enable-flop cho ngoại vi mới (`PERIPH_EN`) và đếm chu kỳ ngủ `WFI` (`SLEEP_CNT`) |
