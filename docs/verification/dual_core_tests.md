# Test hai lõi và boot của bậc S3 (V2-29)

Kiểm `soc_top` có lõi thứ hai (`CORE1=1`, V2-26, V2-28) theo mục 6 của `v2_plan.md`: hai lõi tranh bus và spinlock, boot đúng và ảnh sai bị từ chối. Ngày chạy: 04/12/2026, repo ở commit `11d98a1` cộng các thay đổi dưới đây.

## 1. Hạ tầng test

| File | Thay đổi |
| --- | --- |
| `fw/common/link_dual.ld` | Như `link.ld`, thêm section `.core1` ở IMEM1 (`0x0000_8000`, 4 KB). Test `dual_*.S` đặt code của lõi 2 vào đây |
| `scripts/elf2hex.py` | Tuỳ chọn `--imem1 <hex>`: ảnh thứ ba cho IMEM1, base và size lấy từ `SOC_IMEM1_*` của `soc_map.vh` |
| `Makefile` | Mọi `fw/tests/soc/dual_*.S` chỉ chạy khi `CORE1=1`, link bằng `link_dual.ld`, có thêm `<tên>.imem1.hex` |
| `scripts/soc_run.sh`, `scripts/gls_soc.sh` | Có `<tên>.imem1.hex` thì truyền `+imem1=` cho `tb_soc` |
| `tb/soc/tb_soc.v` | `+imem1=<hex>` nạp thẳng vào macro của IMEM1 (RTL và GLS). Nạp khi không có lõi 2 thì in `ERROR` |
| `scripts/gls_paths.py` | Nhận macro thứ 9 (`u_core1_imem`) và ghi `GLS_C1`. Trước đây script dừng với lỗi trên netlist 9 macro |
| `syn/yosys/gls_home.tcl`, `Makefile` | `make gls-soc-home CORE1=1` dựng netlist Yosys có lõi 2 ở `tb/soc/out/gls_home_core1/` |

- Nạp sẵn IMEM1 chỉ là lối tắt của testbench. Trên chip, lõi 1 phải chép code vào IMEM1 qua bus như `dual_core.S` và `dual_boot` làm.
- Test không có `.core1` (như `dual_core.S`) vẫn chạy như cũ, `imem1.hex` toàn 0.

## 2. Test mới

### 2.1 `fw/tests/soc/dual_bus.S`: tranh bus và spinlock

1. Lõi 2 chạy từ IMEM1 đã nạp sẵn ngay khi `CORE1_CTRL.RUN = 1`.
2. Hai lõi cùng ghi bộ đệm 128 word của mình bằng `sw`, hai `sh` hoặc bốn `sb` lần lượt, đọc lại, và đọc `mtime` (APB) sau mỗi word, 3 lượt. Bản M1W1 cho DMA chép 128 word cùng lúc. Kiểm: không word nào sai, `mtime` không lùi, lõi 2 có chạy trong lúc lõi 1 chạy vòng của mình, DMA chép đúng và không có `ERR`.
3. Hai lõi lấy `LOCK1` 40 lần mỗi lõi. Trong vùng găng ghi id vào `OWNER`, chờ, kiểm `OWNER` vẫn là id của mình, cộng bộ đếm chung. Bộ đếm phải là 80.
4. Khoá độc lập: lõi 1 giữ `LOCK2`. Lõi 2 đọc `LOCK2` ra 1 (bận), `LOCK3` ra 0 (lấy được), nhả rồi lấy lại `LOCK3`.

### 2.2 `fw/tests/soc/dual_wdt.S`: reset và chạy lại lõi 2

Chạy hai lần như `sysctrl.S`. Lõi 2 cộng 1 vào `START` mỗi lần bắt đầu ở `0x0000_8000`, rồi cộng `BEAT` liên tục.

- Lần 1 (reset từ chân): nhả lõi 2, `START = 1`, `BEAT` tăng. Watchdog reset (`RST_EN`) đúng lúc lõi 2 đang ghi DMEM.
- Lần 2 (`RESET_CAUSE = WDT`):
  - `CORE1_CTRL` về 0, lõi 2 bị giữ reset: `BEAT` đứng yên, `START` vẫn là 1.
  - IMEM1 giữ nội dung qua reset.
  - `RUN = 1` lần nữa: lõi 2 chạy lại từ đầu (`START = 2`), không chạy tiếp chỗ cũ.
  - `RUN = 0` giữa vòng ghi của lõi 2: lõi 2 dừng, bus vẫn phục vụ lõi 1. `RUN = 1` thì chạy lại (`START = 3`).

### 2.3 `dual_boot` trong `make sim-boot CORE1=1`

`tb/boot/dual_hello.S` được nạp qua UART bằng bootloader thật trong boot ROM. Host gửi 3 gói:

| Gói | Kết quả mong đợi |
| --- | --- |
| Đích `0x0000_8000` (IMEM1) | Header NAK: IMEM1 không phải đích của bootloader |
| Đích `0x0`, nhảy tới `0x0000_8000` | Header NAK: chỉ nhảy trong IMEM0 |
| Đích `0x0`, nhảy tới `0x0` | ACK, chương trình chạy |

Chương trình chép code của lõi 2 vào IMEM1, đặt `RUN`, chờ lõi 2 trả lời ở nửa trên DMEM rồi mới in `boot ok` và ghi `tohost`. Gói CRC sai vẫn do bài `badcrc` kiểm, chạy cả với `CORE1=1`.

## 3. Kết quả

Trong container, lõi 3 tầng trừ khi ghi `CORE5=1`:

| Lệnh | Kết quả |
| --- | --- |
| `make lint-soc` và `make lint-soc CORE1=1` | 11/11 OK, 0 warning |
| `make fw-soc` (`CORE1=0`) | 137 PASS, không chạy `dual_*` |
| `make fw-soc CORE1=1` | 143 PASS (thêm `dual_core`, `dual_bus`, `dual_wdt` ở M0W0 và M1W1) |
| `make fw-bus CORE1=1` | 124 PASS |
| `make sim-boot` và `make sim-boot CORE1=1` | 7 và 8 PASS |
| `make fw-soc CORE1=1 CORE5=1 T='dual_core dual_bus dual_wdt sysctrl soc'` | 10 PASS |
| `make sim-boot CORE1=1 CORE5=1 T=dual_boot` | PASS |
| `make gls-soc-home CORE1=1 T='dual_core dual_bus dual_wdt sysctrl soc rv32ui-p-add'` | 6 PASS, `gls_paths.py` tìm đủ 9 macro |
| `make gls-soc-home T='soc rv32ui-p-add'` | 2 PASS, 8 macro như cũ |
| `scripts/eda.sh check` | 2 PASS, lint accelerator 0 warning |

Số chu kỳ (lõi 3 tầng, M1W1):

| Test | Chu kỳ | Ghi chú |
| --- | --- | --- |
| `dual_bus` | 24 735 | DMA chép 128 word trong 422 chu kỳ bận, cùng lúc với hai lõi |
| `dual_wdt` | 3 420 | Đếm từ lần reset của watchdog |
| `dual_boot` | nhảy vào chương trình ở chu kỳ 43 603 | Gói cuối 209 byte |

GLS ở mức cổng ra đúng số chu kỳ RTL trừ 1, như các test khác (`docs/implementation/gate_level_simulation.md`).

## 4. Cấy lỗi

Mỗi lỗi sửa một dòng RTL trong bản sao, dựng lại `tb_soc` M1W1 với `CORE1=1`, chạy lại các test. Script ở `tb/soc/out/dbg/mut.sh` (không commit).

| Lỗi cấy | `dual_core` | `dual_bus` | `dual_wdt` | `dual_boot` |
| --- | --- | --- | --- | --- |
| `c1_run_latch`: `RUN = 0` không giữ lại được lõi 2 | PASS | PASS | **FAIL test 14** | |
| `c1_no_run`: lõi 2 chạy ngay sau reset, không chờ `RUN` | **FAIL test 5** | **FAIL test 1** | **FAIL test 2** | |
| `lock_no_take`: đọc `LOCKn` không chiếm khoá | **FAIL test 11** | **FAIL test 9** | PASS | |
| `imem1_no_write`: bỏ mọi lệnh ghi IMEM1 từ bus | **FAIL test 1** | PASS | PASS | **FAIL** (timeout) |

- Lỗi nào cũng bị ít nhất một test bắt.
- `c1_run_latch` chỉ `dual_wdt` bắt được. Đây là lý do cần bài dừng lõi 2 giữa chừng.
- `dual_bus` và `dual_wdt` không bắt `imem1_no_write` vì IMEM1 được testbench nạp sẵn. Đường ghi IMEM1 do `dual_core` và `dual_boot` kiểm.

## 5. Còn lại

- GLS trên netlist Genus 9 macro ở server (đã hoàn thành 09/12): netlist `CORE1=1` của Phúc, `CORE1=1 bash scripts/gls_soc.sh` với `OUT` tương đối, 85/85 PASS gồm 6 bài `dual_*` (`appendix/gls_soc_v2/core1/`, `docs/implementation/timing_results.md` mục 10.6).
- Không làm `HART_ID` (chốt 12/12, RTL đã đóng băng ở `31de447`). Các test phân biệt hai lõi bằng `RESET_PC`.
- Chưa có test C cho lõi 2 (`link_core1.ld`). Hạ tầng `+imem1` đã đủ để thêm.
