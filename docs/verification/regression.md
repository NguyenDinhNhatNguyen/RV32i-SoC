# Regression và coverage (VER-05)

Chạy toàn bộ test của RTL bằng một lệnh, đo coverage của `soc_top`, xác nhận RTL freeze 15/11.

## Cách chạy

Ở nhà, trong Docker của nhóm. Cần đủ submodule (`riscv-tests`, `riscv-arch-test`, `coremark`).

```sh
cd ~/eda/designs/rv32i-soc
git submodule update --init --recursive
scripts/eda.sh start
scripts/eda.sh run "make regress CLEAN=1"
scripts/eda.sh run "make cov-soc"
```

- `make regress` chạy lần lượt 15 target, mỗi target một log trong `tb/regress/`. Bảng kết quả ở `tb/regress/summary.txt`. Đạt khi dòng cuối là `REGRESS PASS`.
- `CLEAN=1` xoá hết kết quả mô phỏng cũ trước khi chạy, nên mọi thứ được build lại từ mã nguồn. Mất khoảng 12 phút.
- `QUICK=1` bỏ 3 target chậm (`arch-core-dut`, `bench-core`, `bench-soc`), còn khoảng 4 phút. Dùng sau mỗi lần merge.
- `LIST="fw-soc sim-boot"` chỉ chạy các target đã chọn.
- Một target lỗi thì các target sau vẫn chạy. Target đạt khi `make` trả về 0 và log không có dòng bắt đầu bằng `FAIL`.
- `make cov-soc` chạy sau `make regress`, vì nó dùng lại các file hex mà `fw-soc`, `fw-soc-c` và `bench-soc` tạo ra.

## Các target trong regression

| Target | Phủ | Mô phỏng |
| --- | --- | --- |
| `lint-all` | Verilator `-Wall` cho accel, core, bus, periph, `soc_top` (9 cấu hình) | Verilator |
| `unit-core` | ALU, regfile, decoder, imm_gen, lsu_align, CSR, muldiv, BTB | Icarus |
| `unit-bus` | `sys_bus`, `apb_bridge`, `sram_wrap`, `imem_port`, `dma_apb` | Icarus |
| `unit-periph` | Timer, GPIO, UART, IRQC, SPI, PWM, I2C | Icarus |
| `sim-accel`, `sim-accel-apb` | Accelerator so với golden, qua wrapper và qua APB | Icarus |
| `fw-core` | Test assembly của core trên `tb_core` (hazard, trap, ngắt, WFI, nhân chia) | Icarus |
| `isa-core` | riscv-tests rv32ui, rv32mi, rv32um trên `tb_core`, 4 chế độ bus | Icarus |
| `fw-bus` | Test assembly và riscv-tests qua `sys_bus` và SRAM | Icarus |
| `fw-soc` | `soc.S`, `spi_pwm.S`, `i2c.S`, `dma.S`, `bus.S` và riscv-tests trên `soc_top` | Icarus |
| `fw-soc-c` | Firmware C trên `soc_top` (`docs/design/firmware_tests.md`) | Icarus |
| `sim-boot` | Bootloader UART: nạp, ELF C, CRC sai, địa chỉ sai, timeout, strap | Icarus |
| `arch-core-dut` | riscv-arch-test 3.10.0, phía core, chạy và ghi signature | Icarus |
| `bench-core`, `bench-soc` | Dhrystone, CoreMark tự kiểm CRC, accelerator so phần mềm | Icarus |

`arch-core-dut` không so signature với Spike vì trong Docker chưa có `riscof`. Lần so với Spike gần nhất ở `docs/verification/riscof.md` (`make arch-core`).

## Kết quả regression (17/11/2026)

Commit `3289802` của `main`, có RTL bỏ các bit thanh ghi hằng của uart, spi, i2c và core (`513611d`, PR #12). Cộng thêm các script của VER-05 chưa commit lúc chạy (chỉ thêm `scripts/regress.sh`, `scripts/soc_cov.sh` và target Makefile, RTL không đổi). Verilator 5.052, Icarus 14.0, GCC 16.1. Lần chạy 13/11 trên `fa432dc` cũng ra 15/15 PASS.

| Target | Kết quả | Thời gian |
| --- | --- | ---: |
| `lint-all` | PASS 5/5 | 4 s |
| `unit-core` | 11/11 | 53 s |
| `unit-bus` | 8/8 | 2 s |
| `unit-periph` | 7/7 | 0 s |
| `sim-accel` | 40 phép nhân 4 × 4 khớp golden | 0 s |
| `sim-accel-apb` | 10 phép nhân và 4 lần PSLVERR đúng | 0 s |
| `fw-core` | 112/112 | 13 s |
| `isa-core` | 472/472 | 10 s |
| `fw-bus` | 124/124 | 3 s |
| `fw-soc` | 131/131 | 4 s |
| `fw-soc-c` | 2/2 | 25 s |
| `sim-boot` | 7/7 | 44 s |
| `arch-core-dut` | 118/118 | 28 s |
| `bench-core` | 4/4 | 195 s |
| `bench-soc` | 6/6 | 453 s |
| **Tổng** | **15/15 target PASS** | 834 s |

Bảng gốc ở `appendix/ver05_regress/regress_summary.txt`.

## Coverage `soc_top`

`make cov-soc` build `tb_soc` bằng Verilator với `--coverage-line --coverage-toggle`, cấu hình `ENABLE_M=1`, `ENABLE_WFI_SLEEP=1`, `ENABLE_DMA=1` (bản M1W1 của `fw-soc`). Nó chạy lại 74 chương trình của cấu hình này:

- `soc.S`, `spi_pwm.S`, `i2c.S`, `dma.S`, `bus.S`, `smoke`, `hazard`
- 63 riscv-tests (rv32ui, rv32mi, rv32um)
- Firmware C `soc_fw_rv32im`
- Dhrystone, CoreMark và `accel_bench` bản rv32im

Cả 74 chương trình đều PASS trên Verilator. Như vậy RTL chạy đúng trên hai trình mô phỏng khác nhau (Icarus và Verilator).

Dòng PASS của `tb_soc` dùng chuỗi ghép `{"...", "..."}` làm định dạng của `$display`. Verilator in dòng này thành số. `scripts/soc_cov.sh` vì vậy coi một lần chạy là đạt khi tới `$finish` mà không có dòng `FAIL` hay `ERROR`. `tb_soc` chỉ gọi `$finish` trong `end_test`, và mọi trường hợp lỗi (timeout, trap, UART) đều in `FAIL`. Đã thử với một firmware cố tình sai: Verilator in đúng `FAIL ... (test 8)`.

### Kết quả (17/11/2026, `3289802`)

| | Điểm phủ | Tỉ lệ |
| --- | ---: | ---: |
| Line (khối lệnh của Verilator) | 354/371 | **95,4%** |
| Toggle (mỗi bit 0→1 và 1→0) | 18 112/22 532 | **80,4%** |

| Module | Line | Toggle |
| --- | ---: | ---: |
| `rv32_core.v` | 98,0% | 81,0% |
| `rv32_alu.v`, `rv32_lsu_align.v`, `rv32_muldiv.v` | 100% | 100% / 100% / 99,9% |
| `rv32_csr.v` | 96,4% | 55,0% |
| `rv32_decoder.v` | 92,0% | 99,5% |
| `rv32_btb.v` | 100% | 43,1% |
| `sys_bus.v`, `apb_bridge.v`, `sram_wrap.v` | 100% | 94,6% / 95,4% / 99,3% |
| `dma_apb.v` | 95,0% | 64,1% |
| `accel_wrapper.v`, `accelerator_top.v`, `pe.v` | 95,0% / 87,5% / 100% | 98,0% / 99,9% / 99,3% |
| `timer_apb.v`, `gpio_apb.v`, `irqc_apb.v` | 100% | 68,2% / 95,9% / 64,2% |
| `uart_apb.v` | 90,0% | 65,7% |
| `spi_apb.v`, `pwm_apb.v`, `i2c_apb.v` | 87,5% / 90,0% / 82,4% | 59,5% / 34,1% / 61,2% |

Bảng đủ 30 module ở `appendix/ver05_regress/cov_soc_summary.txt`.

### 15 dòng chưa phủ (17 điểm)

7 dòng là nhánh `default` của `case` đã liệt kê đủ giá trị, không thể tới được:

| Chỗ | Lý do |
| --- | --- |
| `accel_wrapper.v:97`, `accelerator_top.v:131` | `default` của FSM, mọi trạng thái đã có nhánh riêng |
| `rv32_imm_gen.v:24` | `default` của `case` theo kiểu immediate, mọi kiểu đã có nhánh |
| `i2c_apb.v:205`, `pwm_apb.v:47`, `spi_apb.v:137`, `uart_apb.v:285` | `default` của FSM hoặc của bộ giải mã địa chỉ đọc |

8 dòng là tình huống thật mà test mức SoC chưa tạo ra. Cột cuối ghi test khác có tạo tình huống đó hay không (tra trong mã testbench, chưa đo coverage):

| Chỗ | Tình huống | Test khác |
| --- | --- | --- |
| `rv32_core.v:322` | Lấy lệnh bị lỗi bus | Có: `fw/tests/asm/trap.S` trên `tb_core` (`fw-core`) |
| `rv32_decoder.v:180` | Lệnh SYSTEM đặc quyền không hợp lệ (không phải ECALL, EBREAK, MRET, WFI) | Có thể: `tb_rv32_decoder` thử các mã illegal viết tay và ngẫu nhiên |
| `dma_apb.v:151` | DMA đọc nhận phản hồi lỗi | Có: `tb_dma_apb` (`unit-bus`) |
| `uart_apb.v:236` | RX chờ đường dây lên 1 sau lỗi khung | Có thể: `tb_uart_apb` gửi khung sai stop bit |
| `rv32_csr.v:237`, `:246` | Ghi `mcycle`, `mcycleh` | Chưa thấy test nào |
| `uart_apb.v:101` | Tắt cả TX và RX cùng lúc | Chưa thấy test nào |
| `i2c_apb.v:143` | Lệnh đọc ngay sau START, không có ghi | Chưa chắc. `i2c.S` và `tb_i2c_apb` đọc sau repeated START |

Unit test chạy bằng Icarus nên chưa đo coverage. Không có điểm nào cho thấy lỗi chức năng. 3 tình huống "chưa thấy test nào" nên thêm vào test của chủ khối nếu còn thời gian sau freeze (chỉ thêm test, không đổi RTL).

### Toggle thấp

Toggle thấp hầu hết do bit không bao giờ đổi trong hệ thống này, không phải do thiếu test:

- `rv32_btb.v` (43%), `rv32_csr.v` (55%): tag BTB và các thanh ghi địa chỉ (`mepc`, `mtval`) có nhiều bit cao. IMEM chỉ 16 KB, nên các bit trên bit 14 của PC luôn bằng 0.
- Ngoại vi APB: các bit cao của `PWDATA`, `PRDATA` và của thanh ghi cấu hình ít khi dùng (chia tần UART, chu kỳ PWM 32 bit, giá trị so sánh timer 64 bit).
- `pwm_apb.v` (34%): bộ đếm 32 bit chỉ chạy vài chu kỳ PWM ngắn trong `spi_pwm.S`.

### Đo lại 04/12/2026 (`c95b5ef` cùng các sửa comment chưa commit)

RTL của V2 ở bản mặc định (lõi 3 tầng, có CRC32, ngắt GPIO và SPI, `imem_port` có `BASE`, `sys_bus` có `ENABLE_IMEM1 = 0`). 75/75 chương trình PASS trên Verilator.

| | Điểm phủ | Tỉ lệ |
| --- | ---: | ---: |
| Line | 372/390 | **95,4%** |
| Toggle | 18 728/23 496 | **79,7%** |

- `crc32_apb` line 100%, toggle 85,0%. `gpio_apb` line 100% (có cả phần ngắt).
- 18 điểm chưa phủ trên 16 dòng: 7 dòng `default` không tới được, hàm `is_hpm` (chỉ dùng khi `ENABLE_HPM = 1`), và 8 dòng là tình huống thật chưa có test mức SoC: DMA gặp lỗi khi đọc (`dma_apb.v:151`, đã có ở `tb_dma_apb`), lỗi lấy lệnh `ex_ferr` (`rv32_core.v:322`), lệnh SYSTEM không hợp lệ (`rv32_decoder.v:180`), ghi `mcycle` và `mcycleh` (`rv32_csr.v:276`, `285`), I2C START kèm READ trong một lệnh (`i2c_apb.v:143`), UART tắt cả TX và RX (`uart_apb.v:101`), UART chờ đường dây lên 1 sau khung lỗi (`uart_apb.v:236`).
- Toggle thấp nhất: `pwm_apb` 34,1%, `rv32_btb` 43,1%, `rv32_csr` 54,5%, `i2c_apb` 61,2%, `dma_apb` 64,1%. Phần lớn do thanh ghi 32 bit chỉ được ghi giá trị nhỏ trong test.

### Đo lại 17/12/2026 trên RTL V2, có SVA (`8e493c4`)

RTL không đổi. Cấu hình mặc định (lõi 3 tầng, một lõi, không có khối EXTRA). Chạy ở nhà bằng Verilator 5.055 và GCC 10.2.

| Bộ test | PASS | Line | Toggle |
| --- | --- | ---: | ---: |
| 82 chương trình của GLS có SDF (`appendix/gls_soc_v2_12_sdf/`) | 82/82 | 772/809 (95,4%) | 19 281/24 130 (79,9%) |
| Thêm 5 test biên ngày 10/12 | 87/87 | 780/809 (96,4%) | 19 452/24 130 (80,6%) |
| Thêm `cov_gaps.S` | **88/88** | 784/809 (**96,9%**) | 19 539/24 130 (**81,0%**) |

Verilator 5.055 chia điểm line khác bản dùng ngày 17/11 và 04/12 (809 điểm, trước là 371 và 390). Vì vậy không so trực tiếp phần trăm line với hai lần đo đó, chỉ so danh sách dòng chưa phủ.

`fw/tests/soc/cov_gaps.S` tạo các tình huống mà lần đo 04/12 còn thiếu: DMA gặp lỗi khi đọc, lỗi lấy lệnh, lệnh SYSTEM không hợp lệ, UART tắt cả TX và RX. Test này còn cho DMA chép 128 word trong lúc lõi ghi `sb` và `sh`. Hai dòng ghi `mcycle` và `mcycleh` đã được `csr_edge.S` phủ.

Còn 12 dòng chưa chạy tới:

- 7 dòng là `default` không tới được, như các lần trước.
- `is_hpm` (`rv32_csr.v:76`) chỉ dùng khi `ENABLE_HPM = 1`.
- `uart_apb.v:236` và `237`: chờ đường dây lên 1 sau khung lỗi. `tb_soc` nối vòng TX về RX nên không tạo được khung lỗi.
- `i2c_apb.v:124` và `143`: lệnh STOP đứng riêng, và START kèm READ trong một lệnh.

#### SVA

`tb/sva/soc_sva.sv` gắn 6 bộ kiểm vào RTL bằng `bind`, không sửa file RTL. `make cov-soc` bật `--assert`. Vi phạm in dòng `FAIL: SVA ...` và làm chương trình đó FAIL.

| Khối | Assertion kiểm gì |
| --- | --- |
| `sys_bus` | Yêu cầu giữ nguyên khi chờ (phía master và phía slave), chỉ một master và một slave được chọn, phản hồi về đúng master, tối đa 1 yêu cầu đang chờ, `err` đi kèm `rdata = 0`, phản hồi tới trong 200 chu kỳ |
| `apb_bridge` | APB3: `PSEL` tối đa 1 bit và chỉ ở khe đang bật, SETUP 1 chu kỳ rồi ACCESS, tín hiệu giữ nguyên, kết thúc khi `PREADY` |
| `rv32_core` | Địa chỉ lấy lệnh căn 4 byte, `be` khớp địa chỉ, không ghi `x0`, PC sau trap hoặc MRET đúng đích |
| `dma_apb` | Lỗi bus thì dừng và bật `DONE`, `ERR`. Cấu hình không đổi khi đang chạy. Kết thúc luôn có `DONE` |
| `sysctrl_apb` | `BOOT_LOCK` không tự xoá. Watchdog chỉ reset ở lần hết hạn thứ hai khi có `RST_EN` |
| `uart_fifo` | Cờ `full`, `empty` khớp số byte, không tràn, không đọc khi rỗng |

88 chương trình không có vi phạm nào. Mỗi assertion có một `cover` đếm số lần tình huống cần kiểm thật sự xảy ra. Hai `cover` bằng 0:

- `wait_stable` của APB: ở cấu hình mặc định mọi slave đều có `PREADY = 1`, không có wait state.
- `no_underflow` của FIFO: `uart_apb` không bao giờ lấy khi FIFO rỗng.

#### Cấy lỗi

Cấy 14 lỗi vào bản sao RTL, mỗi lỗi chạy 85 chương trình (không có 3 benchmark):

| Lỗi | Test tự kiểm FAIL | SVA FAIL | Assertion bắt được |
| --- | ---: | ---: | --- |
| Phản hồi luôn về master 0 | 4 | 4 | `rsp_owner` |
| Lỗi bus trả `rdata` khác 0 | 0 | 3 | `err_rdata` |
| `PENABLE` không hạ | 8 | 85 | `psel_legal`, `access_end` |
| `PADDR` đổi giữa SETUP và ACCESS | 15 | 85 | `setup_access` |
| `be` sai khi `sh` ở nửa cao | 6 | 11 | `data_be` |
| Cho ghi `x0` | 26 | 85 | `no_write_x0` |
| PC sau trap lệch 4 | 81 | 83 | `redirect_pc` |
| Ghi được `SRC` khi DMA đang chạy | 1 | 1 | `cfg_locked` |
| DMA đọc lỗi không bật `ERR` | 1 | 1 | `err_stops` |
| Watchdog reset ngay lần đầu | 1 | 2 | `fire_cause` |
| Xoá được `BOOT_LOCK` | 1 | 1 | `lock_sticky` |
| FIFO UART nhận khi đầy | 0 | 2 | `level`, `no_overflow` |
| Bỏ giữ grant của `sys_bus` | 0 | 0 | Không có, `tb_sys_bus` bắt |
| Bỏ qua `APB_EN` | 0 | 0 | Không có, `tb_apb_bridge` bắt |

- SVA bắt 12/14 lỗi. Hai lỗi (`rdata` khi lỗi bus, FIFO tràn) chỉ SVA thấy, các test tự kiểm mức SoC đều PASS.
- Lỗi bỏ giữ grant cần hai lõi mới xảy ra: với một lõi và DMA, không master nào phát yêu cầu mới giữa lúc master kia đang chờ. Không có chương trình nào trong bộ này truy cập khe bị tắt (`SMP`).
- `none` (bản sao không cấy lỗi) không có FAIL nào.

Bảng gốc ở `appendix/cov_soc_v2/`.

## Xác nhận RTL freeze

Ngày 17/11/2026, trên commit `3289802` của `main` (sau PR #12 bỏ bit hằng):

- 15/15 target regression PASS, build lại từ đầu.
- 74/74 chương trình SoC PASS trên Verilator, giống kết quả Icarus.
- Lint Verilator 0 warning (`docs/verification/regression.md`). HAL không có lỗi ngoài `CBPAHI` đã waive.
- Line coverage `soc_top` 95,4%. 7 dòng chưa phủ là `default` không tới được, 8 dòng là tình huống hiếm, phần lớn đã có test riêng ngoài mức SoC.

RTL đủ điều kiện freeze. Sau 15/11, mọi thay đổi RTL phải chạy lại `make regress` và `make cov-soc`, rồi thêm một dòng vào bảng dưới.

| Ngày | Commit | Regression | Coverage line / toggle | Ghi chú |
| --- | --- | --- | --- | --- |
| 13/11 | `fa432dc` | 15/15 PASS | 95,4% / 80,3% | Lần đầu |
| 17/11 | `3289802` | 15/15 PASS | 95,4% / 80,4% | Sau `513611d` (bỏ bit thanh ghi hằng ở uart, spi, i2c, core). Cùng 15 dòng chưa phủ. Xác nhận RTL freeze |

## Lint status

Mục tiêu: toàn bộ RTL lint sạch (0 warning) sau mỗi lần merge vào `main`, giữ tới RTL freeze 15/11.

### Cách chạy

Luôn chạy trong Docker của nhóm (Verilator 5.052). Verilator cài thẳng trên máy thường cũ hơn và báo sai, ví dụ không biết mã `UNUSEDSIGNAL`.

```sh
cd ~/eda/designs/rv32i-soc
git pull
scripts/eda.sh start
scripts/eda.sh run "make lint-all"
```

Đạt khi dòng cuối là `LINT-ALL PASS`. `make lint-all` chạy lần lượt:

| Target | Phủ |
| --- | --- |
| `lint-accel` | `rtl/accel`, top `accel_apb` |
| `lint-core` | Từng khối `rtl/core`, các tổ hợp `ENABLE_M`, `ENABLE_WFI_SLEEP`, `ENABLE_BTB` |
| `lint-bus` | Từng khối `rtl/bus` và `rtl/mem`, các giá trị `N_MASTER`, `BANK_W` |
| `lint-periph` | Từng khối `rtl/periph`, tham số mặc định |
| `lint-soc` | `soc_top` với `ENABLE_M` × `ENABLE_WFI_SLEEP` × `ENABLE_DMA` (8 cấu hình), thêm 1 cấu hình tắt SPI, PWM, I2C, DMA |

Một target lỗi thì các target sau vẫn chạy, cuối cùng in bảng tổng kết.

### Khi có warning

1. Không tự sửa RTL của người khác. Gửi dòng `%Warning` cho chủ khối (bảng phân công trong `README.md`).
2. Ghi một dòng FAIL vào bảng dưới, kèm tên khối và mã warning.
3. Chạy lại sau khi chủ khối sửa xong, ghi thêm một dòng PASS.

Waiver chỉ dùng khi có lý do và phải có comment giải thích ngay cạnh. Hiện có (12/11):

- `lint_off UNUSEDSIGNAL`: 2 chỗ trong `accel_wrapper.v` (`s_addr[1:0]` vì chỉ truy cập word, `core_busy`/`core_done` vì wrapper tự đếm LAT).
- Dây `unused_ok` gom các bit cố ý không dùng: `rv32_regfile.v`, `rv32_btb.v`, `soc_top.v`, `uart_apb.v`, `irqc_apb.v`, `spi_apb.v`, `i2c_apb.v`.
- `gpio_apb` chỉ lint sạch với `W = 32` (ghi chú ở `soc_top.v`).

Khi thêm waiver mới, cập nhật danh sách này.

### HAL trên server (trước RTL freeze)

HAL là công cụ lint của Cadence, có sẵn trong Xcelium 24.03 trên server. Chạy một lần trước 15/11 để có thêm góc nhìn cho báo cáo. Tiêu chí của nhóm vẫn là 0 warning Verilator, warning HAL chỉ ghi lại và báo chủ khối nếu là lỗi thật.

Trên server, trong thư mục repo:

```sh
git pull
make lint-hal
bash scripts/save_reports.sh lint/run_hal appendix/lint_hal
```

- `make lint-hal` chạy `xrun -hal` trên `soc_top` (cùng file với `lint-soc`, tham số mặc định), in số thông báo theo mức (`*F`, `*E`, `*W`, `*N`) và theo rule, lưu ở `lint/run_hal/summary.txt`.
- Lệnh báo lỗi khi có `*F`, hoặc `*E` của rule không nằm trong danh sách waive. Khi đó xem `lint/run_hal/xrun.log` và báo chủ khối như mục trên.
- Danh sách waive mặc định chỉ có `CBPAHI` (biến `WAIVE` trong `scripts/hal_lint.sh`). `make lint-hal WAIVE=` thì mọi `*E` đều làm FAIL.
- Nếu báo `no HAL log` thì bản `xrun` này không nhận `-hal`. Thử `hal -help` để xem lệnh HAL riêng và ghi lại vào đây.
- Lệnh thứ ba copy `summary.txt` và log vào `appendix/lint_hal/` để commit. RTL không chứa gì của PDK nên log commit được.

#### Waiver HAL: `CBPAHI`

`xmhelp hal CBPAHI`: thanh ghi hoặc cổng ra được lái bởi một đường tổ hợp đi qua nhiều cấp module. Đây là hướng dẫn để dễ đóng timing, không phải lỗi chức năng. Mức mặc định của Cadence là `E`.

Lần chạy 13/11 có 576 thông báo `CBPAHI` và không có `*E` nào khác. Nhiều nhất ở `accel_wrapper.v` (259), `pe.v` (128), `rv32_btb.v` (40), `rv32_regfile.v` (31), `rv32_core.v` (27). Ví dụ ở core: tín hiệu chờ của bus (`wb_wait`) qua `pipe_stall` và `ex_go` tới các flop `ex_*_q`. Đường này cố ý có trong thiết kế: pipeline phải dừng ngay trong chu kỳ bus chưa sẵn sàng.

Nhóm không sửa RTL theo rule này. Lý do:

- Muốn hết `CBPAHI` phải chèn flop vào đường stall và đường giải mã APB. Việc đó đổi hành vi theo chu kỳ của core và accelerator ngay trước RTL freeze.
- Timing của các đường này đã được kiểm bằng STA (Genus và Tempus, `docs/implementation/timing_results.md`).

Waiver nằm ở `WAIVE` trong `scripts/hal_lint.sh`. `summary.txt` vẫn đếm `CBPAHI` theo từng file để đưa vào báo cáo.

### Kết quả HAL

| Ngày | Commit | Xcelium | `*F` | `*E` | `*W` | `*N` | Kết quả | Ghi chú |
| --- | --- | --- | ---: | ---: | ---: | ---: | --- | --- |
| 13/11 | `7008da2` | 24.03-s013 | 0 | 576 | 1931 | 707 | PASS sau waiver | Cả 576 `*E` là `CBPAHI`. `*W` nhiều nhất: `MAXLEN` 343 (dòng dài), `STYVAL` 319, `SYNPRT` 175, `NBGEND` 149. Report ở `appendix/lint_hal/` |

### Kết quả

| Ngày | Commit `main` | Verilator | Kết quả | Ghi chú |
| --- | --- | --- | --- | --- |
| 28/10 | `b00b132` | 5.052 | PASS 5/5 | Lần đầu. Thêm `lint-periph` và `lint-all` |
| 07/11 | `19d79c6` | 5.052 | PASS 5/5 | Có SPI, PWM (lint riêng và trong `soc_top`). `i2c_apb.v` rỗng nên SKIP, chờ Phúc push RTL (RTL-14) |
| 10/11 | `2b7c6bf` | 5.052 | FAIL | `spi_apb` mất dây `unused_ok` khi merge (`lint-soc`), `i2c_apb` có 3 warning (`lint-periph`) |
| 10/11 | `cba0199` | 5.052 | PASS 5/5 | Phát sửa `spi_apb`, `i2c_apb` và ghép I2C vào `soc_top` |
| 11/11 | `eb84067` | 5.052 | PASS 5/5 | `lint-soc` thêm cấu hình tắt SPI, PWM, I2C, DMA (9 cấu hình) |
| 12/11 | `16b790b` | 5.052 | PASS 5/5 | Sau `eced27a` (localparam của `i2c_apb` ra ngoài generate) và `b3c6518`. Waiver không đổi |
| 13/11 | `c92f53c` | 5.052 | PASS 5/5 | Sau PD-07 và HAL. So với `16b790b` RTL chỉ đổi 1 dòng ở `accel_apb.v`. Waiver không đổi |

## riscv-tests status

Cập nhật sau mỗi phase của core. Bảng riscv-tests sinh bằng `python3 scripts/isa_status.py` sau `make isa-core`.

- riscv-tests: submodule `fw/riscv-tests`, ghim commit `3df703cd52d5` (19/10/2026), env `p` (submodule con `env` ở `6de71edb142b`). Lấy về: `git submodule update --init --recursive fw/riscv-tests`.
- Link bằng `fw/common/link_isa.ld` (mọi section ở IMEM, xem D-029).
- Cấu hình tb_core: `M<ENABLE_M>W<ENABLE_WFI_SLEEP>`. Mỗi ô là số chế độ đạt trên 4 chế độ (nominal có `+strict_timing`, stall1, stall2, stall3).

### Kết quả hiện tại (sau P7, RV32M)

Tổng: rv32ui-p 41/41, rv32mi-p 14/14 và rv32um-p 8/8 test áp dụng được, 472/472 lần chạy đạt. rv32um chỉ chạy với ENABLE_M=1.

Lịch sử: P4 đạt 440/440 (rv32ui, rv32mi). P7 thêm rv32um.

#### riscv-tests

| Test | M0W0 | M1W1 | Kết quả |
| --- | --- | --- | --- |
| rv32ui-p-add | 4/4 | 4/4 | PASS |
| rv32ui-p-addi | 4/4 | 4/4 | PASS |
| rv32ui-p-and | 4/4 | 4/4 | PASS |
| rv32ui-p-andi | 4/4 | 4/4 | PASS |
| rv32ui-p-auipc | 4/4 | 4/4 | PASS |
| rv32ui-p-beq | 4/4 | 4/4 | PASS |
| rv32ui-p-bge | 4/4 | 4/4 | PASS |
| rv32ui-p-bgeu | 4/4 | 4/4 | PASS |
| rv32ui-p-blt | 4/4 | 4/4 | PASS |
| rv32ui-p-bltu | 4/4 | 4/4 | PASS |
| rv32ui-p-bne | 4/4 | 4/4 | PASS |
| rv32ui-p-fence_i | 4/4 | 4/4 | PASS |
| rv32ui-p-jal | 4/4 | 4/4 | PASS |
| rv32ui-p-jalr | 4/4 | 4/4 | PASS |
| rv32ui-p-lb | 4/4 | 4/4 | PASS |
| rv32ui-p-lbu | 4/4 | 4/4 | PASS |
| rv32ui-p-ld_st | 4/4 | 4/4 | PASS |
| rv32ui-p-lh | 4/4 | 4/4 | PASS |
| rv32ui-p-lhu | 4/4 | 4/4 | PASS |
| rv32ui-p-lui | 4/4 | 4/4 | PASS |
| rv32ui-p-lw | 4/4 | 4/4 | PASS |
| rv32ui-p-or | 4/4 | 4/4 | PASS |
| rv32ui-p-ori | 4/4 | 4/4 | PASS |
| rv32ui-p-sb | 4/4 | 4/4 | PASS |
| rv32ui-p-sh | 4/4 | 4/4 | PASS |
| rv32ui-p-simple | 4/4 | 4/4 | PASS |
| rv32ui-p-sll | 4/4 | 4/4 | PASS |
| rv32ui-p-slli | 4/4 | 4/4 | PASS |
| rv32ui-p-slt | 4/4 | 4/4 | PASS |
| rv32ui-p-slti | 4/4 | 4/4 | PASS |
| rv32ui-p-sltiu | 4/4 | 4/4 | PASS |
| rv32ui-p-sltu | 4/4 | 4/4 | PASS |
| rv32ui-p-sra | 4/4 | 4/4 | PASS |
| rv32ui-p-srai | 4/4 | 4/4 | PASS |
| rv32ui-p-srl | 4/4 | 4/4 | PASS |
| rv32ui-p-srli | 4/4 | 4/4 | PASS |
| rv32ui-p-st_ld | 4/4 | 4/4 | PASS |
| rv32ui-p-sub | 4/4 | 4/4 | PASS |
| rv32ui-p-sw | 4/4 | 4/4 | PASS |
| rv32ui-p-xor | 4/4 | 4/4 | PASS |
| rv32ui-p-xori | 4/4 | 4/4 | PASS |
| rv32mi-p-csr | 4/4 | 4/4 | PASS |
| rv32mi-p-illegal | 4/4 | 4/4 | PASS |
| rv32mi-p-instret_overflow | 4/4 | 4/4 | PASS |
| rv32mi-p-lh-misaligned | 4/4 | 4/4 | PASS |
| rv32mi-p-lw-misaligned | 4/4 | 4/4 | PASS |
| rv32mi-p-ma_addr | 4/4 | 4/4 | PASS |
| rv32mi-p-ma_fetch | 4/4 | 4/4 | PASS |
| rv32mi-p-mcsr | 4/4 | 4/4 | PASS |
| rv32mi-p-sbreak | 4/4 | 4/4 | PASS |
| rv32mi-p-scall | 4/4 | 4/4 | PASS |
| rv32mi-p-sh-misaligned | 4/4 | 4/4 | PASS |
| rv32mi-p-shamt | 4/4 | 4/4 | PASS |
| rv32mi-p-sw-misaligned | 4/4 | 4/4 | PASS |
| rv32mi-p-zicntr | 4/4 | 4/4 | PASS |
| rv32um-p-div | - | 4/4 | PASS |
| rv32um-p-divu | - | 4/4 | PASS |
| rv32um-p-mul | - | 4/4 | PASS |
| rv32um-p-mulh | - | 4/4 | PASS |
| rv32um-p-mulhsu | - | 4/4 | PASS |
| rv32um-p-mulhu | - | 4/4 | PASS |
| rv32um-p-rem | - | 4/4 | PASS |
| rv32um-p-remu | - | 4/4 | PASS |

#### Test bị loại

| Test | Lý do |
| --- | --- |
| rv32ui-p-ma_data | Cần load/store lệch địa chỉ chạy đúng (bằng phần cứng hoặc trình xử lý trap giả lập). Core gây ngoại lệ lệch địa chỉ theo mục 4.1, env `p` không có trình giả lập nên test dừng ở trap mcause 4 ngay lệnh đầu tiên. Các test rv32mi `ma_addr`, `lh/lw/sh/sw-misaligned` kiểm tra đúng hành vi trap này và đều đạt |
| rv32mi-p-breakpoint | Cần debug trigger (`tselect`, `tdata1`). Core không có Sdtrig nên `csrw tselect` là illegal và test 2 báo lỗi |
| rv32mi-p-pmpaddr | Cần PMP (`pmpcfg0`, `pmpaddr0`). Core không có PMP |

#### Test assembly (`make fw-core`)

| Test | M0W0 | M0W1 | M1W0 | M1W1 | Nội dung |
| --- | --- | --- | --- | --- | --- |
| smoke | 4/4 | 4/4 | 4/4 | 4/4 | Mọi lệnh RV32I với toán hạng biên (P3) |
| hazard | 4/4 | 4/4 | 4/4 | 4/4 | Forward, load-use, nhánh, thanh ghi giữ (P3) |
| trap | 4/4 | 4/4 | 4/4 | 4/4 | Giá trị reset và mặt nạ CSR, CSR không tồn tại và ghi CSR chỉ đọc, mọi ngoại lệ đồng bộ (mcause, mepc, mtval, rd và bộ nhớ không đổi), mstatus khi trap và MRET, mcycle, minstret, time |
| irq | 4/4 | 4/4 | 4/4 | 4/4 | mip theo cổng, MIE và mie chặn ngắt, ưu tiên MEI > MSI > MTI, ngắt chính xác (90 thời điểm ngắt khác nhau trong đoạn tính toán), không nhận ngắt sau lệnh tắt MIE / mie |
| wfi | 4/4 | 4/4 | 4/4 | 4/4 | WFI với MIE = 0 và MIE = 1, nguồn bị tắt trong mie không đánh thức, ngắt chờ sẵn thì không ngủ, số chu kỳ ngủ, mepc = PC(WFI)+4 |
| muldiv | 4/4 | 4/4 | 4/4 | 4/4 | M0: lệnh M là illegal, mtval = mã lệnh, rd không đổi. M1: forward vào và ra M-unit, load ngay trước lệnh M, kết quả M làm địa chỉ/dữ liệu store và điều kiện nhánh, rd = x0, ngắt rơi vào giữa phép chia ở 60 thời điểm |
| wfi_pending | 4/4 | 4/4 | 4/4 | 4/4 | Ngắt chờ sẵn (D-038): MIE = 0 thì WFI như NOP, 0 chu kỳ ngủ. `csrs mstatus` ngay trước WFI thì trap ở WFI. Cửa sổ `csrs` rồi `csrc mstatus` nhận ngắt ở `csrc`. Vòng chờ không race kết thúc sau một ngắt. `csrs mie` khi MIE = 1 nhận ngắt ở lệnh kế |

Tổng `make fw-core`: 7 bài × 4 cấu hình × 4 chế độ = 112/112 lần chạy đạt (96/96 trước khi thêm `wfi_pending` ở D-038).

Số chu kỳ ngủ của `wfi` (nominal): với W1 core ngủ 801 trên 1003 chu kỳ và chỉ chạy 177 lệnh. Với W0 (WFI là NOP, chờ bằng vòng lặp) cùng test chạy 625 lệnh trong 954 chu kỳ.
