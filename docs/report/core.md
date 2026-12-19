# Chương X. Core RV32I (`rv32_core`)

**Bản nháp.** Mọi con số có ghi file nguồn trong repo. Số chính thức của lõi lấy từ Genus, Conformal và Xcelium ở trường (`appendix/core_signoff/`).

Quy ước dẫn nguồn:

- "Dx" là quyết định trong `docs/design/core_decisions.md`.
- "mục x.y" là mục trong `docs/spec/core.md`.
- D-041 và `docs/design/branch_prediction.md` đã merge vào main, mặc định `ENABLE_BTB=1`, nhóm đã chốt bật ngày 07/11. Mục X.8 dẫn số từ đó.

## X.1 Mục tiêu và ISA

Mục tiêu:

- Core đúng chuẩn RISC-V, có bằng chứng tuân thủ chính thức (riscv-arch-test so với Spike).
- CPI thấp ở tần số đề bài yêu cầu (50 MHz, chu kỳ 20 ns trong SDC).
- Đi được tới GDS bằng flow Cadence của môn. RTL Verilog-2005, không latch, reset bất đồng bộ `rst_n` tích cực mức thấp.
- Hỗ trợ đo công suất lúc chờ ngắt (WFI ngủ thật để Genus gate clock).

ISA (mục 4.1, 4.7):

- RV32I, Zicsr, Zicntr, Zifencei. Chỉ machine mode.
- RV32M khi tham số `ENABLE_M=1`.
- FENCE là NOP. WFI cho core ngủ khi `ENABLE_WFI_SLEEP=1`, là NOP khi bằng 0.
- Load, store và nhảy lệch địa chỉ gây ngoại lệ, không xử lý bằng phần cứng.
- CSR M-mode: mstatus, misa, mie, mip, mtvec (direct), mepc, mcause, mtval, mscratch, mcycle(h), minstret(h), các bí danh chỉ đọc cycle, time, instret và nhóm ID.

Cổng của core (mục 4.10): cổng lấy lệnh `if_*` (đọc đồng bộ từ IMEM hoặc boot ROM), bus dữ liệu valid/ready `d_req_*`, `d_rsp_*`, 3 đường ngắt mức, `mtime_i[63:0]`, `core_sleep_o`. Tham số `ENABLE_M`, `ENABLE_WFI_SLEEP`, `RESET_PC` (mặc định 0x0001_0000, boot ROM). Thêm `ENABLE_BTB` (mặc định 1) và `BTB_ENTRIES` (mặc định 8), xem mục X.8.

Bản V2 (RV32IM, hai lõi và các khối tuỳ chọn): xem mục X.11.

## X.2 Vi kiến trúc 3 tầng

![Vi kiến trúc rv32_core](../figures/core_microarch.svg)

*Hình X.1. Vi kiến trúc `rv32_core`. Hình sinh từ `docs/figures/core_microarch.py` (D-034).*

| Tầng | Việc chính |
| --- | --- |
| IF | `if_pc_q` là flop, đưa thẳng ra chân địa chỉ IMEM. Chọn PC kế tiếp |
| EX | Nhận lệnh thẳng từ ngõ ra IMEM. Giải mã, đọc regfile, forward, ALU, so sánh nhánh, tính địa chỉ và kiểm tra lệch, phát yêu cầu bus dữ liệu, M-unit |
| WB | Nhận dữ liệu đọc, căn chỉnh và mở rộng dấu, ghi regfile, thực thi CSR, xử lý trap, MRET, FENCE.I, WFI |

Nguồn: mục 4.2.

Các điểm chính:

- **Không có thanh ghi lệnh IF/EX.** SRAM đọc đồng bộ nên chính ngõ ra IMEM đóng vai trò thanh ghi tầng. Khi dừng, lệnh được chốt vào `ex_instr_hold_q` (mục 4.3, D-014).
- **Forward WB → EX** cho mọi kết quả ghi rd, gồm cả dữ liệu load lấy thẳng từ bus sau căn chỉnh. Không có stall load-use (mục 4.5).
- **Chuyển hướng:** nhánh, JAL, JALR quyết định ở EX, phạt 1 chu kỳ. Trap, MRET, FENCE.I, WFI chuyển hướng từ WB, phạt 2 chu kỳ (mục 4.4, D-023).
- **Dừng:** `pipe_stall = wb_wait | ex_wait`, giữ IF và EX khi bus chậm hoặc M-unit chưa xong (D-014).
- **RV32M:** nhân 2 chu kỳ (EX dừng 1), chia restoring 1 bit mỗi chu kỳ (EX dừng 33) (mục 4.9, D-031).

## X.3 Các quyết định chính

Chọn 10 quyết định ảnh hưởng nhiều nhất tới CPI, timing và tính đúng. Danh sách đầy đủ ở `docs/design/core_decisions.md`.

| # | Quyết định | Lý do | Phương án đã loại |
| --- | --- | --- | --- |
| 1 | **3 tầng, không có thanh ghi IF/EX** (D-014, mục 4.3) | Tận dụng SRAM đọc đồng bộ làm thanh ghi tầng. Phạt nhánh chỉ 1 chu kỳ. Địa chỉ IMEM ra từ flop nên đường địa chỉ ngắn | Thêm tầng IF/EX (thêm 1 chu kỳ phạt nhánh). Phát lại PC khi dừng (địa chỉ IMEM đi tổ hợp từ `ready`) |
| 2 | **Forward dữ liệu load thẳng từ bus, không stall load-use** (mục 4.5, D-014) | CPI thấp hơn. 50 MHz cho đủ thời gian đi qua căn chỉnh load và mux forward | Stall 1 chu kỳ sau load |
| 3 | **ALU dùng chung cho địa chỉ và đích nhảy, bộ so sánh nhánh riêng** (D-007) | Tiết kiệm một bộ cộng. So sánh chạy song song với cộng đích, không nối tiếp | Dùng ALU SUB để so sánh rồi thêm bộ cộng đích (zero-detect kéo dài đường găng) |
| 4 | **Regfile bằng flop, enable riêng từng thanh ghi, không bypass bên trong** (D-011) | Reset xác định cho GLS. Genus gate clock theo nhóm. Bypass đã có ở mạng forward | Regfile bằng SRAM hoặc latch (cần macro, không reset được) |
| 5 | **Bus valid/ready, `d_req_valid_o` không phụ thuộc `ready`** (D-015, mục 5.1) | Đúng luật 5 của bus. Cho phát yêu cầu mới ngay chu kỳ nhận phản hồi nên load liên tiếp mỗi chu kỳ | Bus kiểu req/gnt có `valid` phụ thuộc `gnt` |
| 6 | **Ngoại lệ gắn cờ ở EX, xử lý ở WB, kiểm tra CSR ở EX** (D-016, D-021) | Một đường ngoại lệ chung. WB không thêm nguồn trap nên `d_req_valid_o` không phụ thuộc giải mã CSR | Kiểm tra CSR ở WB (kéo dài `wb_redirect` → `d_req_valid_o`) |
| 7 | **Ngoại lệ chính xác: chuyển hướng từ WB chặn tổ hợp yêu cầu bus của EX** (D-023, mục 4.8) | Lệnh sau lệnh trap không ghi bộ nhớ. Không vi phạm luật bus 1 vì lúc đó EX chưa có yêu cầu đang chờ | Cho lệnh sau trap chạy rồi khôi phục (không làm được với store) |
| 8 | **Ngắt nhận ở EX, forward MIE và mie từ WB, không ngắt yêu cầu đang wait state** (D-024, D-038) | Bật hoặc tắt ngắt có hiệu lực đúng từ lệnh kế tiếp. Giữ luật bus 1 | Chốt quyết định ngắt vào flop (chậm 1 chu kỳ). Nhận ngắt ở WB (mất chính xác với store). Chặn ngắt khi WB ghi mstatus (bản đầu, gây lỗi ở mục X.4) |
| 9 | **WFI ngủ thật bằng cách tắt enable** (D-025, mục 4.11) | `if_req_o = 0` từ flop, mọi flop pipeline giữ nguyên để Genus gate clock. Phục vụ phần so sánh công suất polling và WFI | WFI là NOP (vẫn hỗ trợ khi `ENABLE_WFI_SLEEP=0`) |
| 10 | **Nhân 2 chu kỳ bằng thanh ghi trung gian, chia 1 bit mỗi chu kỳ** (D-031) | Mỗi chu kỳ chỉ có nửa bộ nhân, không cần multicycle path trong SDC. Chia đơn giản, đủ cho 50 MHz | Nhân 33 × 33 một chu kỳ (cần multicycle path). Chia radix-4 (tốn bảng chọn thương) |

Hai quyết định nhỏ hơn nhưng đáng nêu trong báo cáo:

- **D-035:** mtval của EBREAK = PC, để khớp Spike trong riscv-arch-test (`docs/verification/riscof.md`).
- **D-037:** nửa cao của `mcycle` và `minstret` có enable riêng, khoảng 58 flop ít nhận clock hơn mỗi chu kỳ (ước lượng tay, `docs/timing_core.md`).
- **D-038:** forward MIE và mie cho kiểm tra ngắt, thay cho luật chặn ngắt của quyết định 8. Xem mục X.4.

## X.4 Ngắt và WFI

### Luật nhận ngắt

Core có 3 đường ngắt mức: MEI (từ bộ điều khiển ngắt IRQC, gom UART, accelerator, DMA), MTI (`mtime >= mtimecmp` của Timer), MSI (bit MSIP của Timer) (`rtl/bus/soc_top.v`). Ngắt được nhận ở EX, không chờ tới WB (mục 4.8, D-024).

- **Điều kiện:** `mstatus.MIE = 1` và `(mip & mie) != 0`. Ưu tiên MEI > MSI > MTI. Mã ngắt được chốt khi lệnh rời EX, vì đường ngắt có thể hạ trước khi lệnh tới WB.
- **Lệnh bị ngắt:** lệnh hợp lệ ở EX được đánh dấu "bị ngắt". Nó không thực thi, không phát yêu cầu bus. Tới WB thì nhận trap với mepc = PC của chính nó, nên sau MRET lệnh này chạy lại từ đầu.
- **Không nhận ngắt** khi WB đang chuyển hướng (lệnh ở EX sẽ bị huỷ), và khi lệnh ở EX có yêu cầu bus đang chờ `ready`. Luật bus 1 bắt master giữ nguyên yêu cầu đã hiện ra, nên lệnh đó phải hoàn thành trước (`ex_req_wait_q`, D-024).
- **Phép chia đang chạy vẫn bị ngắt** và chạy lại sau MRET. Nhờ vậy độ trễ ngắt không cộng thêm 33 chu kỳ (D-032).
- **Bật và tắt ngắt có hiệu lực ngay lệnh kế tiếp.** Khi WB đang ghi mstatus hoặc mie, EX dùng 4 bit MIE, MSIE, MTIE, MEIE sau lần ghi đó (forward từ WB, D-038). Sau `csrci mstatus, MIE` lệnh kế không bị ngắt. Sau `csrsi mstatus, MIE` lệnh kế bị ngắt nếu có ngắt chờ.

### Forward MIE (D-038) và câu chuyện `accel_bench`

Bản đầu (D-024) không forward mà chặn hẳn ngắt khi WB đang ghi mstatus hoặc mie (`wb_irq_block`). Tắt ngắt vì vậy vẫn đúng ngay lệnh kế. Bật ngắt thì chậm một lệnh. Đặc tả Privileged cho phép nhận ngắt trễ, và các test `irq`, `wfi` đều PASS.

Lỗi chỉ lộ ra khi chạy benchmark accelerator dùng ngắt (`fw/bench/accel_bench.c`, EVA-01). Firmware chờ ngắt bằng vòng không race, mẫu chuẩn của phần mềm nhúng:

```text
loop: csrc mstatus, MIE     # tắt ngắt
      kiểm irq_done         # handler đặt cờ
      wfi                   # ngủ, thức khi có ngắt chờ dù MIE = 0
      csrs mstatus, MIE     # bật ngắt, ngắt phải được nhận ở đây
      j loop
```

Vòng này không bao giờ vào được handler. Lệnh ngay sau `csrs mstatus` là `csrc mstatus` của vòng sau, và lệnh đó không ngắt được vì `wb_irq_block`. Vậy MIE chỉ bằng 1 trong đúng một lệnh không ngắt được. Handler không bao giờ chạy, `irq_done` không bao giờ bằng 1, nên bản `irq` của benchmark treo trong vòng chờ. Bản `poll` không dùng ngắt nên vẫn chạy đúng.

Cách xử lý:

- Bước đầu né lỗi bằng một `nop` sau `csrs mstatus` trong `accel_bench.c`. Cách này dễ quên và phần mềm chuẩn không làm (ví dụ `local_irq_enable` rồi tắt ngay của hệ điều hành).
- Sửa RTL (D-038): bỏ `wb_irq_block`. `rv32_csr` tính 4 bit bật ngắt sau lần ghi từ `wb_result_q` và mã lệnh ở WB, chỉ đi từ flop, không qua mux `rdata_o`. Lệnh CSR đã ở WB thì chắc chắn hoàn thành (lệnh CSR lỗi bị gắn cờ từ EX), nên dùng trước giá trị mới là an toàn.
- Viết test `fw/tests/asm/wfi_pending.S` tái hiện lỗi. Test FAIL trên RTL cũ (W1 ngủ thừa 1 chu kỳ ở test 2, W0 và W1 sai mepc ở test 8) và PASS sau khi sửa. Bỏ `nop` né lỗi trong `accel_bench.c`.
- Chi phí timing (flow nhà): ENABLE_M=0 2,856 ns (trước 2,855), ENABLE_M=1 3,113 ns (trước 3,007, +3,5%, sát mức nhiễu ±3% của abc). Đường găng ENABLE_M=1 vẫn ở bộ nhân, không đi qua logic forward (D-038).

Bài học: test đơn vị và test assembly chỉ kiểm điều người viết nghĩ tới. Chạy một chương trình thật dùng ngắt theo mẫu chuẩn mới lộ ra khoảng trống này.

### WFI (`ENABLE_WFI_SLEEP=1`)

- WFI xử lý ở WB như lệnh tuần tự hoá: huỷ lệnh ở EX, PC kế = PC(WFI)+4, đặt `sleep_q` (mục 4.11, D-025).
- Khi ngủ: `if_req_o = 0` từ flop `sleep_q`, mọi flop pipeline, regfile và M-unit giữ nguyên nhờ tắt enable, để Genus gate clock. `mcycle` và `mtime` vẫn chạy. `core_sleep_o` báo cho SoC.
- **Thức khi `(mip & mie) != 0`**, không xét mstatus.MIE, đúng đặc tả. MIE=1 thì ngắt được nhận ở lệnh kế với mepc = PC(WFI)+4. MIE=0 thì chạy tiếp lệnh sau WFI. Vòng chờ ở trên dùng đúng trường hợp MIE=0 này.
- **Ngắt đã chờ sẵn thì không ngủ** (D-038). Nếu `(mip & mie) != 0` lúc WFI ở WB thì WFI chỉ chuyển hướng tới PC+4, 0 chu kỳ ngủ. Nếu MIE=1 và ngắt đã chờ khi WFI còn ở EX thì chính WFI bị ngắt, mepc = PC(WFI).
- `ENABLE_WFI_SLEEP=0`: WFI là NOP. Cả hai cấu hình chạy cùng bộ test `wfi`, `wfi_pending`, `irq`.
- Số liệu (test `wfi`, nominal): với W1 core ngủ 801 trên 1003 chu kỳ và chỉ chạy 177 lệnh. Với W0 cùng test chạy 625 lệnh trong 954 chu kỳ (`docs/verification/regression.md`). Công suất polling so với WFI đo trên cả chip ở `docs/evaluation/accelerator_energy.md`: bản WFI thấp hơn khoảng 4%.

## X.5 Bootloader UART (D-039, D-040)

Boot ROM 1 KB (256 word) ở 0x0001_0000 là reset vector của core. Bootloader trong ROM nhận chương trình qua UART, ghi từng segment vào IMEM hoặc DMEM qua cổng dữ liệu rồi nhảy tới entry. Không cần sửa `soc_top`, vì IMEM ghi được từ cổng dữ liệu (`docs/design/boot_rom_and_loader.md`).

![Sơ đồ trạng thái bootloader](../figures/boot_fsm.svg)

*Hình X.2. Sơ đồ trạng thái bootloader trong `fw/boot/boot.S`. Hình sinh từ `docs/figures/boot_fsm.py`.*

### Chân strap `gpio_i[0]`

| `gpio_i[0]` | Hành vi |
| --- | --- |
| 0 | Nhảy ngay về 0x0000_0000, không đụng UART, giống boot ROM bản base |
| 1 | Boot qua UART: chờ MAGIC tối đa `TIMEOUT_CYCLES` (1 s ở 50 MHz), hết giờ thì nhảy về 0x0000_0000 |

- Cực tính 0 = chạy IMEM là bắt buộc. `tb_soc` có `PAD_IN[0] = 0` nên mọi test cũ chạy thẳng IMEM, chỉ thêm khoảng 35 chu kỳ. Bản build không có GPIO (`tb_core_bus`) đọc GPIO bị lỗi bus, trap về nhánh nhảy IMEM vì `mtvec` trỏ sẵn về đó (D-039).
- Cách làm giống chân BOOT0 của nhiều vi điều khiển. Silicon có cửa sổ chờ đủ dài cho người nhấn reset, còn mô phỏng không chậm đi.

### Giao thức

Mọi số nhiều byte là little endian, UART 8N1.

| Bước | Hướng | Nội dung |
| --- | --- | --- |
| 1 | PC → chip | MAGIC `0xA5`, lặp cách nhau khoảng 2 ms tới khi có READY |
| 2 | chip → PC | READY `0x3E` |
| 3 | PC → chip | SYNC `0x5A`, rồi header 12 byte: addr, len, entry |
| 4 | chip → PC | ACK `0x06` hoặc NAK `0x15` cho header |
| 5 | PC → chip | data (len byte), rồi CRC-32 (như `zlib.crc32`) của addr, len, entry và data |
| 6 | chip → PC | ACK hoặc NAK cho CRC |

- Mỗi segment là một gói từ SYNC tới CRC. `entry = 0xFFFF_FFFF` nghĩa là còn gói sau. Gói cuối mang địa chỉ nhảy thật (D-040).
- `scripts/uart_pack.py` đọc ELF và gửi mỗi section có nội dung (`.text`, `.rodata`, `.data`) thành một gói đúng địa chỉ chạy, gói cuối mang entry của ELF. `.bss` không gửi vì crt0 tự xoá.
- Header hợp lệ khi addr và len chia hết cho 4, len > 0, đoạn [addr, addr + len) nằm trọn trong IMEM hoặc trọn trong DMEM (lấy từ `rtl/bus/soc_map.vh`), entry là `0xFFFF_FFFF` hoặc chia hết cho 4 và nằm trong IMEM.
- Sau ACK của gói cuối, bootloader chờ ACK ra hết đường truyền, xoá `mtvec` và các thanh ghi đã dùng, chạy `fence.i` rồi nhảy.

### Xử lý lỗi

- **Header sai** (ngoài vùng, vượt cuối vùng, lệch, entry sai): NAK ngay sau header, bộ nhớ không bị ghi. PC không phải gửi cả gói vô ích.
- **CRC sai:** NAK sau dữ liệu. Dữ liệu đã được ghi vào bộ nhớ trong lúc nhận, nhưng gói lỗi không bao giờ được chạy. PC gửi lại cả gói từ SYNC.
- Sau NAK bootloader quay về chờ SYNC và không còn timeout.
- Byte rác trước MAGIC hoặc trước SYNC bị bỏ qua. MAGIC lặp có khoảng nghỉ để bộ thu UART đồng bộ lại nếu reset nhả giữa một byte.

### Kích thước và thời gian nạp

- Assembly thuần, chỉ dùng thanh ghi, không stack, không dùng DMEM. Cổng dữ liệu không đọc được ROM nên mọi hằng số nạp bằng `li`.
- ROM: **143 / 256 word** (572 byte, 56%). `scripts/gen_boot_rom.py` báo lỗi nếu vượt 256 word.
- CRC-32 tính từng bit, chỉ tốn 9 lệnh. Mỗi byte xử lý trong khoảng 100 chu kỳ, nhỏ hơn nhiều so với 4 320 chu kỳ của một byte ở 115200 baud và 50 MHz.

Ở 115200 baud mỗi byte mất 86,8 µs. Mỗi gói thêm 17 byte (SYNC, header, CRC), cả luồng thêm 1 byte MAGIC (`docs/design/boot_rom_and_loader.md` mục 6).

| Chương trình | Byte truyền | Thời gian |
| --- | ---: | ---: |
| `hello.S` (24 word), đo trong test `rtl_load` | 113 (SYNC tới ACK) | 496 232 chu kỳ = 9,9 ms ở 50 MHz |
| `cprog.c` (4 segment, 380 byte dữ liệu) | 449 | 39 ms |
| Đầy IMEM 16 KB | 16 402 | 1,42 s |

### Kiểm chứng

`make sim-boot` chạy 7 test trên `soc_top` thật, đều PASS: nạp `hello`, nạp chương trình C 4 segment (`celf`: biến toàn cục khởi tạo khác 0, mảng hằng, chuỗi hằng, `.bss` bằng 0), CRC sai rồi gửi lại, 8 kiểu header sai bị NAK, timeout, strap 0, nạp ở 115200 baud thật bằng ROM đã commit. Mỗi test còn kiểm số lần ghi IMEM/DMEM đúng bằng len / 4 và lần lấy lệnh đầu tiên ngoài ROM đúng địa chỉ. Cấy lỗi bỏ kiểm tra addr + len thì `badaddr` FAIL (D-039, D-040).

### Giới hạn

- Entry phải nằm trong IMEM, vì core chỉ lấy lệnh từ IMEM và boot ROM.
- Không xác thực chương trình (ngoài phạm vi, đề bài loại phần bảo mật). CRC chỉ bắt lỗi đường truyền.
- Sau NAK không còn timeout. Nếu PC ngắt kết nối giữa chừng thì phải nhấn reset.
- Tốc độ cố định lúc build (`BOOT_BAUD`, `BOOT_CLK_HZ`). Đổi clock của SoC thì phải chạy lại `make boot-gen` và `make sim-boot`.
- Board cần jumper kéo `gpio_i[0]` lên 1 khi muốn nạp. Sau khi boot, chân này dùng như GPIO bình thường.

## X.6 Phương pháp kiểm chứng

Kiểm chứng theo 5 lớp, từ khối nhỏ tới bằng chứng tuân thủ chính thức.

### Unit test từng khối (`make unit-core`)

- Testbench `tb/unit/tb_rv32_*.v` cho ALU, imm_gen, decoder, regfile, lsu_align, csr, muldiv. Decoder và csr chạy với `ENABLE_M=0` và 1 (`Makefile`, `CORE_UNIT_CFG_*`). Tổng 9/9 bài đạt (D-033).
- Mỗi testbench có mô hình tham chiếu viết khác RTL (D-012). Ví dụ decoder so với bảng MASK/MATCH của riscv-opcodes, mọi word không khớp bảng phải illegal. `tb_rv32_csr` quét đủ 4096 địa chỉ CSR (D-029). `tb_rv32_muldiv` chạy 144 cặp biên × 8 phép và 20 000 phép ngẫu nhiên, kiểm cả số chu kỳ (D-033).

### Test assembly trên `tb_core` (`make fw-core`)

- 7 bài trong `fw/tests/asm/`: `smoke`, `hazard`, `trap`, `irq`, `wfi`, `muldiv` (`docs/verification/regression.md`) và `wfi_pending` (D-038).
- Chạy với 4 cấu hình `M<ENABLE_M>W<ENABLE_WFI_SLEEP>`, mỗi cấu hình 4 chế độ. Tổng 112/112 (96/96 trước D-038, D-033).
- `tb_core` kiểm giao thức bus: yêu cầu giữ nguyên khi `ready=0`, không có yêu cầu thứ hai khi còn phản hồi chờ, không X trên valid, địa chỉ, dữ liệu ghi và rd (D-017).
- Chế độ nominal bật `+strict_timing`: tb tự tính số bubble đúng (1 sau nhánh nhảy, 2 sau chuyển hướng WB, 1 sau truy cập dữ liệu vào IMEM, 1 cho MUL, 33 cho DIV) và báo lỗi nếu lệch. Đây là bằng chứng không có stall load-use và load liên tiếp mỗi chu kỳ (D-017, D-028, D-033).

### Chế độ stall ngẫu nhiên

Ba bộ tham số trong `Makefile` (`CORE_PLUS_stall*`):

| Chế độ | Seed | Không cấp quyền lấy lệnh | `d_req_ready = 0` | Trễ phản hồi thêm |
| --- | ---: | ---: | ---: | ---: |
| stall1 | 1 | 25% | 30% | 0..3 chu kỳ |
| stall2 | 2 | 50% | 50% | 0..5 chu kỳ |
| stall3 | 3 | 10% | 70% | 0..1 chu kỳ |

Lỗi chỉ lộ khi bus chậm (thanh ghi giữ lệnh, chuyển hướng khi đang dừng) chỉ bị bắt ở các chế độ này (D-019).

### riscv-tests (`make isa-core`)

- Submodule `fw/riscv-tests` ghim commit `3df703cd52d5`, env `p`, không sửa file nào (D-029).
- Đạt rv32ui-p 41/41, rv32mi-p 14/14, rv32um-p 8/8. Tổng 944/944 lần chạy ở V2 (4 cấu hình × 4 chế độ) (`docs/verification/regression.md`).
- Loại 3 test có lý do: `rv32ui-p-ma_data` (cần load/store lệch chạy đúng), `rv32mi-p-breakpoint` (cần debug trigger), `rv32mi-p-pmpaddr` (cần PMP).

### riscv-arch-test so với Spike (`make arch-core`)

- riscv-arch-test 3.10.0 qua RISCOF 1.25.3, tham chiếu Spike 1.1.1-dev (`docs/verification/riscof.md`).

| Cấu hình | Số test | Passed | Failed |
| --- | ---: | ---: | ---: |
| M0W1 (ENABLE_M=0) | 55 | 55 | 0 |
| M1W1 (ENABLE_M=1) | 63 | 63 | 0 |

- Lần chạy đầu lệch 2 test. `privilege/ebreak` do mtval (sửa RTL, D-035). `privilege/misalign-jal-01` chỉ do khác địa chỉ nạp (dời IMEM của tb_core lên 0x8000_0000, không đụng RTL).
- 41 test `pmp32` bị lọc vì cần S/U-mode và PMP, RISCOF không loại được bằng ISA yaml (`docs/verification/riscof.md`).

### Cấy lỗi (kiểm độ nhạy của testbench)

Cấy lỗi vào bản sao RTL rồi chạy lại bộ test, xem test có bắt được không.

| Giai đoạn | Số lỗi cấy | Bị bắt | Nguồn |
| --- | ---: | ---: | --- |
| P2, khối cơ bản | 9 | 9 | D-012 |
| P3, pipeline và `rv32_lsu_align` | 22 | 22 | D-019 |
| P4, CSR, trap, ngắt, WFI | 24 (2 tương đương logic) | 22/22 lỗi không tương đương | D-030 |
| P7, RV32M | 11 | 10 | D-033 |

Lỗi P7 không bị bắt là "lệnh M bị ngắt vẫn giữ M-unit". Lỗi này chỉ làm ngắt chờ phép chia xong, kết quả vẫn đúng (D-033). Ở P4 có 2 lỗi chỉ bị bắt sau khi thêm kiểm tra mới vào tb_core (D-030).

### Kiểm tra tương đương hình thức (flow nhà)

Thay đổi bộ đếm của D-037 được chứng minh tương đương với bản cũ bằng Yosys `equiv_induct`, 0 điểm không chứng minh được, cả `ENABLE_M=0` và 1 (`docs/timing_core.md`).

### Kiểm tra trên netlist ở trường (LEC, GLS, 30/10)

Netlist Genus của `rv32_core` (`ENABLE_M=1`, BTB 8 entry) được kiểm bằng hai cách bổ sung cho nhau (`docs/implementation/core_synthesis.md` mục 6, D-042):

- **LEC** (Conformal 24.1, không có license Ultra): 2199 Equivalent, 0 Non-equivalent, 68 Abort. Mapping đủ: 2163 DFF ở RTL bằng ở netlist, cộng 58 latch ICG unreachable. 68 điểm abort là DFF thuộc khối nhân và chia 32×32, không chứng minh được khi thiếu analyze datapath của Ultra. Để key point khớp 1:1, Genus được dặn giữ mọi flop (không gộp flop, không bỏ flop hằng).
- **GLS** (Xcelium 24.03): `tb_core -DGLS` chạy 49/49 bài rv32ui và rv32um PASS trên netlist kèm SDF, clock 20 ns. Các bài rv32um kiểm chức năng của khối nhân và chia mà LEC để abort.

## X.7 Kết quả benchmark

### Trên `tb_core` (không wait state)

Đo trên `tb_core`, bộ nhớ không wait state, GCC 13.2 `-O2`, số chu kỳ và số lệnh lấy từ `mcycle` và `minstret` trong vùng đo (`docs/evaluation/benchmarks.md`, commit core 2193cd1).

| Benchmark | Cấu hình | Chu kỳ | Lệnh | CPI | Hiệu năng |
| --- | --- | ---: | ---: | ---: | --- |
| Dhrystone, 500 lần | rv32i, ENABLE_M=0 | 339 028 | 291 528 | 1,163 | 0,839 DMIPS/MHz |
| Dhrystone, 500 lần | rv32im, ENABLE_M=1 | 339 028 | 276 528 | 1,226 | 0,839 DMIPS/MHz |
| CoreMark, 3 vòng | rv32i, ENABLE_M=0 | 2 693 735 | 2 239 763 | 1,203 | 1,114 CoreMark/MHz |
| CoreMark, 3 vòng | rv32im, ENABLE_M=1 | 1 085 261 | 939 989 | 1,155 | 2,764 CoreMark/MHz |

Nhận xét:

- CPI từ 1,155 tới 1,226. Phần trên 1 đến từ phạt nhánh 1 chu kỳ, chuyển hướng WB 2 chu kỳ và dừng chờ M-unit ở bản rv32im. Không có stall load-use.
- RV32M làm CoreMark nhanh gấp khoảng 2,5 lần vì phần ma trận nhân nhiều (`docs/evaluation/benchmarks.md`).
- Dhrystone ra cùng số chu kỳ ở hai cấu hình là trùng hợp. Bản rv32im ít lệnh hơn nhưng dừng chờ DIV 33 chu kỳ (`docs/evaluation/benchmarks.md`).
- WFI (test `wfi`, nominal): với W1 core ngủ 801 trên 1003 chu kỳ và chỉ chạy 177 lệnh. Với W0 cùng test chạy 625 lệnh trong 954 chu kỳ (`docs/verification/regression.md`).

So sánh sơ bộ với PicoRV32 cùng script Yosys (`docs/yosys_compare.md`):

| Core | Cấu hình | Cell (Yosys) | Flip-flop | DMIPS/MHz |
| --- | --- | ---: | ---: | ---: |
| rv32_core | ENABLE_M=0 | 11 017 | 1 469 | 0,839 |
| rv32_core | ENABLE_M=1 | 19 595 | 1 673 | 0,839 |
| PicoRV32 | IM | 19 156 | 2 238 | 0,516 (README PicoRV32, không đo lại) |

Bảng này chưa công bằng: hai core khác tính năng CSR và giao diện bộ nhớ (`docs/yosys_compare.md`).

### Trên `soc_top` (SRAM macro, bus, APB)

Cùng mã nguồn và cờ dịch, chạy trên `tb/soc/tb_soc.v` bằng `make bench-soc`. Bản rv32i chạy trên ENABLE_M=0, bản rv32im trên ENABLE_M=1, cả hai có ENABLE_WFI_SLEEP=1. Module theo dõi `scripts/bench_soc_mon.v` đếm chu kỳ dừng bus, số lệnh SB/SH, số lần lấy lệnh bị chặn và số truy cập APB trong vùng đo (`docs/evaluation/benchmarks.md`).

| Benchmark | Cấu hình | Chu kỳ `tb_core` | Chu kỳ `soc_top` | Lệnh | CPI `tb_core` | CPI `soc_top` |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Dhrystone, 500 lần | rv32i | 339 028 | 355 528 | 291 528 | 1,163 | 1,220 |
| Dhrystone, 500 lần | rv32im | 339 028 | 355 528 | 276 528 | 1,226 | 1,286 |
| CoreMark, 3 vòng | rv32i | 2 693 735 | 2 697 382 | 2 239 763 | 1,203 | 1,204 |
| CoreMark, 3 vòng | rv32im | 1 085 261 | 1 088 908 | 939 989 | 1,155 | 1,158 |

| Benchmark | Cấu hình | `tb_core` | `soc_top` | Chênh |
| --- | --- | ---: | ---: | ---: |
| Dhrystone | rv32i và rv32im | 0,839 DMIPS/MHz | 0,800 DMIPS/MHz | −4,6% |
| CoreMark | rv32i | 1,114 CoreMark/MHz | 1,112 CoreMark/MHz | −0,1% |
| CoreMark | rv32im | 2,764 CoreMark/MHz | 2,755 CoreMark/MHz | −0,3% |

Hai bản tự kiểm kết quả đúng (CRC của CoreMark, giá trị cuối của Dhrystone).

**Phân tích chênh lệch.** Số lệnh trên `soc_top` bằng đúng `tb_core`, nên chuỗi lệnh giống hệt. Toàn bộ phần chênh là chu kỳ dừng bus, và module theo dõi đếm được đúng bằng phần chênh:

| Benchmark | Chu kỳ thêm | SB/SH trong vùng đo | Chu kỳ dừng bus dữ liệu | Lấy lệnh bị chặn | APB |
| --- | ---: | ---: | ---: | ---: | ---: |
| Dhrystone (cả 2 bản) | 16 500 (+4,9%) | 16 500 | 16 500 | 0 | 0 |
| CoreMark (cả 2 bản) | 3 647 (+0,1% và +0,3%) | 3 647 | 3 647 | 0 | 0 |

- **SB/SH thêm đúng 1 chu kỳ.** Macro SRAM của GPDK45 không có chân ghi theo byte, nên `sram_wrap` làm đọc–sửa–ghi cho SB và SH (luật bus 6). Đây là wait state duy nhất của bộ nhớ trên `soc_top`. Đọc và ghi word không thêm chu kỳ nào.
- **Dhrystone chịu nhiều nhất** vì có 33 lệnh ghi byte mỗi lần chạy: 31 ở `strcpy` (chép chuỗi 30 ký tự và byte 0 cuối, từng byte), 1 ở `Proc_4`, 1 ở `Proc_5`. 33 × 500 = 16 500 chu kỳ, chậm 4,9%. CoreMark gần như chỉ ghi word nên chỉ chậm 0,1 đến 0,3%.
- **Lấy lệnh không bị chặn** vì `.rodata` nằm ở DMEM (`fw/common/link.ld`), không có lệnh đọc dữ liệu nào vào IMEM tranh cổng với lấy lệnh.
- Đây là chi phí thật của phần cứng, không phải lỗi đo. Muốn bỏ thì dùng `strcpy` theo word khi địa chỉ thẳng hàng, phần cứng không cần đổi.

### Speedup accelerator

Bài toán `fw/bench/accel_bench.c`: C = A × B với A, B là ma trận 16 × 16 int8 có dấu, C int32. Bản `sw` là 3 vòng `for` bằng C. Bản `poll` và `irq` chia thành khối 4 × 4, mỗi khối C cộng dồn 4 phép nhân khối trên accelerator, tổng 64 phép nhân khối. Bản `irq` chờ bằng WFI, ngắt đi qua IRQC. Hai bản accelerator cho kết quả giống hệt bản phần mềm (so cả 256 phần tử), bản `irq` nhận đúng 64 ngắt (`docs/evaluation/benchmarks.md`).

| Cấu hình | sw (chu kỳ) | poll | irq | Speedup poll | Speedup irq |
| --- | ---: | ---: | ---: | ---: | ---: |
| rv32i, ENABLE_M=0 | 577 522 | 23 046 | 25 471 | 25,06× | 22,67× |
| rv32im, ENABLE_M=1 | 39 039 | 23 100 | 25 458 | 1,69× | 1,53× |

![Chu kỳ của accelerator](../figures/accel_breakdown.svg)

*Hình X.3. (a) Chu kỳ của một phép nhân khối 4 × 4 (poll, đo bằng `mcycle`). (b), (c) Tổng chu kỳ cho phép nhân 16 × 16. Hình sinh từ `docs/figures/accel_breakdown.py`.*

| Bước của một phép nhân khối | Chu kỳ | Ghi chú |
| --- | ---: | --- |
| Nạp A và B | 41 | 8 lệnh đọc DMEM và 8 lệnh ghi APB |
| START tới DONE | 24 | Accelerator tính 12 chu kỳ, còn lại là ghi START và đọc STATUS qua APB |
| Đọc C và cộng dồn | 164 | 16 lệnh đọc APB, khoảng 10 chu kỳ mỗi word |
| Xoá DONE | 6 | 1 lệnh ghi APB |
| Tổng | 235 | |

**Phân tích overhead APB.**

- Accelerator chỉ tính 12 trên 235 chu kỳ mỗi khối. Khoảng 95% thời gian là chuyển dữ liệu qua APB. Riêng đọc 16 word C chiếm 70%.
- Bước đọc C tốn khoảng 10 chu kỳ mỗi word, gồm lệnh đọc APB và phần cộng dồn. Đọc word từ DMEM thì không thêm chu kỳ nào.
- Số truy cập APB khớp tính tay. Poll: 64 × (8 + 1 + 16 + 1) + 192 lần đọc STATUS = 1 856. Irq: 64 × (8 + 1 + 16) + 3 truy cập của handler mỗi lần = 1 792.
- Bản accelerator còn 1 024 lệnh SB (xoá mảng cộng dồn bằng `memset` từng byte), tốn 1 024 chu kỳ wait state, khoảng 4% thời gian.

**Vì sao rv32i nhanh 25 lần mà rv32im chỉ 1,7 lần.** Phép nhân 16 × 16 có 4 096 phép nhân–cộng.

- Bản rv32i nhân bằng hàm mềm của libgcc, khoảng 140 chu kỳ mỗi phép nhân–cộng (577 522 / 4 096). Accelerator thắng xa dù tốn phí APB.
- Bản rv32im dùng lệnh MUL 2 chu kỳ, phần mềm chỉ còn khoảng 9,5 chu kỳ mỗi phép nhân–cộng (39 039 / 4 096). Bản accelerator tốn khoảng 5,6 chu kỳ mỗi phép nhân–cộng (23 100 / 4 096), gần hết là phí APB. Vì vậy chỉ nhanh hơn 1,69 lần.
- Nếu bỏ hết phí APB (chỉ còn 64 × 12 = 768 chu kỳ tính) thì giới hạn trên khoảng 51 lần so với rv32im.
- Hướng tăng speedup: đọc nhiều phần tử C mỗi lần đọc (gói 2 kết quả 16 bit vào 1 word nếu đủ), hoặc DMA chép C về DMEM. Cả hai cần đổi RTL accelerator hoặc thêm DMA.

**Poll so với irq.** Bản irq chậm hơn khoảng 37 chu kỳ mỗi khối: vào trap, handler xoá DONE và đọc `PENDING` qua APB, `mret`, thức dậy sau WFI. Đổi lại lõi ngủ trong lúc chờ và có thể làm việc khác. Vòng chờ không race chỉ chạy được nhờ D-038 (mục X.4).

Giới hạn đo: mô phỏng RTL bằng Icarus, chưa tính trễ thật của macro và dây. CoreMark chỉ chạy 3 vòng nên chưa phải điểm CoreMark chính thức (luật cần ít nhất 10 giây).

## X.8 Khám phá dự đoán nhánh (D-041)

Dự đoán nhánh là một điểm cộng nhóm chọn trong `docs/spec/requirements.md`. Core gốc đoán luôn không nhảy, mỗi lệnh nhảy mất 1 chu kỳ, và đây là phần lớn số bubble ở Dhrystone và CoreMark. Hai phương án được thử qua tham số `ENABLE_BTB` của `rv32_core` (số liệu ở `docs/design/branch_prediction.md`):

| `ENABLE_BTB` | Phương án | Cách làm |
| --- | --- | --- |
| 0 (mặc định) | Không đoán | RTL gốc. Yosys chứng minh tương đương với bản trước khi thêm tham số |
| 1 | BTB 8 hoặc 16 entry | `rtl/core/rv32_btb.v`. Ánh xạ trực tiếp, tag đầy đủ, đích 30 bit, bộ đếm 2 bit bão hoà. Tra ở IF bằng `if_pc_q`, cập nhật khi nhánh hoặc JAL rời EX. FENCE.I xoá hết entry |
| 2 | Tĩnh: nhánh lùi và JAL coi là nhảy | Đích `ex_pc_q + imm` đi tổ hợp từ EX ra `if_addr_o` |

Cả ba phương án vẫn quyết định nhánh ở EX. Đoán sai thì chuyển hướng, phạt 1 chu kỳ như cũ. Đoán đúng thì lệnh ở đích đã vào IF, không mất chu kỳ nào. Chỉ đoán nhánh và JAL, vì đích của chúng cố định theo PC, nên EX chỉ so hướng, không so 30 bit đích. JALR không đoán.

**Phần mềm bắt buộc chạy FENCE.I sau khi ghi vào IMEM.** BTB chỉ bị xoá khi FENCE.I tới WB. Tag là PC đầy đủ, nên khi trúng thì EX chỉ so hướng, không so đích (`rtl/core/rv32_btb.v:11-13`). Nếu ghi đè một lệnh nhảy đã nằm trong BTB mà không chạy FENCE.I thì kết quả không xác định. Ví dụ, đổi một JAL thành JAL tới đích khác thì lõi vẫn có thể nhảy theo đích cũ. Bootloader đã chạy `fence.i` trước khi nhảy vào chương trình vừa nạp (`fw/boot/boot.S:197`, `fw/boot/boot_sec.S:296`). Test `imem_patch` kiểm cách làm đúng (mục X.11).

Lưu ý về phương án tĩnh: lệnh chỉ biết được khi đã ở EX, đúng chu kỳ EX quyết định nhánh. Nếu đích đi qua flop như mọi chuyển hướng khác thì kết quả giống hệt core gốc. Vì vậy đoán tĩnh ở pipeline này chỉ có lợi khi có đường tổ hợp từ ngõ ra IMEM về địa chỉ IMEM.

### Hiệu năng

![CPI và mức tăng hiệu năng các cấu hình](../figures/bench_configs.svg)

*Hình X.4. CPI và mức tăng DMIPS/MHz, CoreMark/MHz so với base, trên `soc_top`. Hình sinh từ `docs/figures/bench_configs.py`.*

| Benchmark trên `soc_top` | Đo | Base | BTB 8 | BTB 16 | Tĩnh |
| --- | --- | ---: | ---: | ---: | ---: |
| Dhrystone rv32i | DMIPS/MHz | 0,800 | 0,856 | 0,858 | 0,884 |
| Dhrystone rv32im | DMIPS/MHz | 0,800 | 0,857 | 0,865 | 0,884 |
| CoreMark rv32i | CoreMark/MHz | 1,112 | 1,223 | 1,232 | 1,235 |
| CoreMark rv32im | CoreMark/MHz | 2,755 | 2,967 | 2,992 | 2,969 |
| CoreMark rv32im | CPI | 1,158 | 1,076 | 1,067 | 1,075 |
| CoreMark rv32im | Đoán đúng | 39,8% | 79,8% | 84,1% | 80,1% |

"Đoán đúng" là tỉ lệ lệnh nhánh, JAL, JALR rời EX mà không phải chuyển hướng. Tỉ lệ này bằng nhau trên `tb_core` và `soc_top`, vì dự đoán không phụ thuộc wait state.

- Hai phương án tăng hiệu năng 7 đến 11%. Phần đoán sai còn lại chủ yếu là JALR (lệnh `ret`). Ví dụ Dhrystone rv32i với BTB 8: 24 503 lần chuyển hướng, trong đó 8 001 là JALR.
- Tĩnh thắng ở Dhrystone vì Dhrystone gọi nhiều hàm. Mọi JAL đều đoán đúng, còn BTB 8 entry bị các lệnh gọi đẩy nhau ra.
- BTB thắng ở CoreMark rv32im. Nhánh tiến hay nhảy (ví dụ `if` trong vòng lặp) BTB học được, còn đoán tĩnh luôn sai.
- Từ 8 lên 16 entry chỉ thêm khoảng 1%.

### Diện tích và timing (flow nhà, chỉ xem xu hướng)

`make sta-core-nangate`, Yosys và OpenSTA với Nangate45. Diện tích ở mục tiêu abc `-D 2000`. Base ở bảng này là nhánh `feat/nhan-btb` với `ENABLE_BTB=0`. Nó tương đương logic với main nhưng khác cấu trúc mã nguồn, nên abc cho số hơi khác bảng ở mục X.9 (ENABLE_M=1 3,235 ns so với 3,113 ns, cỡ mức nhiễu của abc). So các phương án với nhau thì dùng base cùng nhánh. Chu kỳ flop tới flop lấy khoảng min đến max khi quét `-D` = 1500 đến 3000 ps, vì abc dao động khoảng ±0,3 ns.

| Cấu hình | Diện tích (µm²) | Thêm | Flop tới flop (ns) | `if_rdata_i` → `if_addr_o` (ns) |
| --- | ---: | ---: | --- | ---: |
| ENABLE_M=0, base | 16 981 | | 2,46 đến 2,94 | không có |
| ENABLE_M=0, BTB 8 | 21 557 | +4 576 (+27%) | 2,66 đến 3,32 | không có |
| ENABLE_M=0, tĩnh | 17 530 | +549 (+3%) | 3,07 đến 3,67 | 1,89 |
| ENABLE_M=1, base | 28 339 | | 3,24 đến 3,68 | không có |
| ENABLE_M=1, BTB 8 | 32 652 | +4 313 (+15%) | 3,28 đến 3,67 | không có |
| ENABLE_M=1, BTB 16 | 37 189 | +8 850 (+31%) | 3,13 đến 3,49 | không có |
| ENABLE_M=1, tĩnh | 27 985 | khoảng 0 | 3,27 đến 3,73 | 1,89 |

- BTB 8 entry có khoảng 480 flop (8 × (1 + 27 + 30 + 2)). Phần lớn diện tích thêm là flop của tag và đích.
- BTB không làm chậm rõ đường flop tới flop: ENABLE_M=1 cùng khoảng dao động, ENABLE_M=0 chậm 0 đến 0,4 ns, cỡ vùng nhiễu của abc. `if_addr_o` vẫn ra từ flop (0,14 ns so với 0,12 ns của base).
- Phương án tĩnh tạo đường mới từ IMEM về IMEM: SRAM clock → Q, cộng 1,9 ns trong core, cộng mux của `imem_port`, rồi tới setup địa chỉ SRAM. Ở 20 ns vẫn đủ, nhưng nó gắn timing của macro SRAM với logic core, nên floorplan và SDC phải tính đường này.

### Trade-off và quyết định

| Tiêu chí | BTB 8 | BTB 16 | Tĩnh |
| --- | --- | --- | --- |
| Tăng CoreMark/MHz rv32im (`soc_top`) | +7,7% | +8,6% | +7,8% |
| Tăng DMIPS/MHz rv32i (`soc_top`) | +7,0% | +7,3% | +10,5% |
| Diện tích thêm, ENABLE_M=1 | +15% | +31% | khoảng 0 |
| `if_addr_o` ra từ flop | Có | Có | Không |
| Phải chạy lại flow trường | Có | Có | Có, thêm ràng buộc đường IMEM → IMEM |

**Chốt: bật BTB 8 entry (`ENABLE_BTB=1`) cho bản nộp, chốt ngày 07/11, trước khi chạy Genus (STA-03 từ 9/11).** Lý do:

- Dự đoán nhánh là điểm cộng nhóm đã chọn. BTB 8 entry tăng CoreMark/MHz và DMIPS/MHz 7 đến 10% trên `soc_top`.
- Lần chạy Genus `soc_top` đầu tiên ở trường (29/10) đã dùng BTB 8 entry và đạt 20 ns. Chốt trước STA-03 nên giữ được cấu hình này, không tốn thêm vòng flow nào.
- Chi phí khoảng 4 400 µm² (+15% core có RV32M) ở flow nhà, nhỏ so với cả SoC. `if_addr_o` vẫn ra từ flop, timing ở 50 MHz còn dư nhiều.
- BTB đã kiểm chứng đủ: `tb_rv32_btb` so với mô hình, cấy 3 lỗi đều bị bắt, lint, unit, isa, arch, fw-core, fw-soc, fw-bus, sim-boot đều PASS với `BTB=0`, 1 và 2. `ENABLE_BTB=0` vẫn chứng minh tương đương hình thức với RTL cũ (4 512 điểm với ENABLE_M=0, 5 247 điểm với ENABLE_M=1), nên nếu sau này phải tắt thì chỉ cần đổi lại một define.
- BTB 16 entry tốn gấp đôi diện tích BTB 8 để lời thêm khoảng 1%. Không đáng.
- Phương án tĩnh rẻ diện tích và nhanh nhất ở Dhrystone, nhưng phá quy tắc "`if_addr_o` ra thẳng từ flop" (mục 4.3) và làm khó floorplan, SDC. Không dùng.
- Bước rẻ tiếp theo là ngăn xếp địa chỉ trả về (RAS) 2 đến 4 entry cho `ret`, vì JALR chiếm khoảng 1/3 số lần đoán sai còn lại ở Dhrystone.

Main đã dùng mặc định `ENABLE_BTB=1` (một commit riêng, dễ đổi lại). BTB đã chốt bật ngày 07/11, nên các bảng hiệu năng ở mục X.7 đổi sang cột BTB 8 và bảng số chính thức ở mục X.9 lấy theo cấu hình có BTB.

## X.9 Timing, diện tích, công suất

### Xu hướng ở nhà (Yosys, Nangate45, OpenSTA)

**Các số ở mục này chỉ để xem xu hướng, không phải số chính thức.** Thư viện là Nangate45 (thư viện mở 45 nm, góc typical 1,1 V, 25 °C), không phải GPDK45. Không có đặt cell và đi dây, trễ dây theo wire load mặc định, clock lý tưởng. Số chính thức lấy từ Genus và Innovus ở trường (`docs/timing_core.md`).

Môi trường đo: WSL, Yosys 0.33, OpenSTA 2.3.1, `make sta-core-nangate`, mục tiêu abc `-D 2000`. RTL trên main sau D-038, đo lại ngày 27/10 (`docs/timing_core.md`):

| Cấu hình | Flop tới flop | F_max xu hướng | Diện tích |
| --- | ---: | ---: | ---: |
| ENABLE_M=0 | 2,856 ns | khoảng 350 MHz | 16 929 µm² |
| ENABLE_M=1 | 3,113 ns | khoảng 321 MHz | 27 876 µm² |

- Đề bài cần 50 MHz (20 ns). Core dư khoảng 6 lần ở flow nhà, kể cả khi GPDK45 và đi dây làm chậm đi vài lần thì vẫn đủ.
- abc dao động khoảng ±3% khi sửa RTL nhỏ và ±0,3 ns khi đổi `-D`, nên chỉ so được các thay đổi lớn hơn mức này.
- Đường găng ENABLE_M=0: giữ lệnh → forward → so sánh nhánh → `ex_exc` → `ex_trap` → `d_req_valid_o` → `pipe_stall` → `ex_go` → enable mọi thanh ghi pipeline. Đường găng ENABLE_M=1 nằm ở bộ nhân (`ex_hold_q` → `u_muldiv`) và đường regfile → ALU → `wb_result_q` (`docs/timing_core.md`, D-038).
- Đã thử rút ngắn đường ENABLE_M=0, được khoảng 5%, chỉ hơn mức nhiễu một chút nên không giữ thay đổi RTL (D-036). Patch còn lưu, áp lại nếu Genus báo vi phạm trên đường này.
- So chéo một lần bằng OpenROAD (đặt cell thô, `repair_design`): đường flop tới flop 2,4 đến 2,6 ns, gần số của flow wire load. Flow đơn giản đủ để xem xu hướng.
- Clock gating: 99,8% flop có enable theo Yosys. D-037 cho nửa cao của bộ đếm enable riêng, khoảng 58 flop ít nhận clock hơn mỗi chu kỳ (ước lượng tay, `docs/timing_core.md` việc 3).

Lịch sử số liệu (cùng flow, khác phiên bản, không so trực tiếp với bảng trên):

| Thời điểm | ENABLE_M=0 | ENABLE_M=1 | Ghi chú |
| --- | --- | --- | --- |
| Gốc, `abc -fast`, `-D 2000` | 2,529 ns, 17 112 µm² | 3,054 ns, 28 039 µm² | `docs/timing_core.md` việc 1 |
| Sau D-037, `abc -fast` | 2,575 ns, 17 032 µm² | 3,067 ns, 28 559 µm² | Trong mức nhiễu |
| Sau D-037, đổi sang `abc` | 2,855 ns, 16 995 µm² | 3,007 ns, 28 463 µm² | Yosys trong Docker không nhận `abc -fast` |
| Sau D-038, `abc` (bảng trên) | 2,856 ns, 16 929 µm² | 3,113 ns, 27 876 µm² | D-038, đo lại 27/10 ra cùng số |

Đổi `abc -fast` thành `abc` làm ENABLE_M=0 chậm 10,9% dù RTL không đổi. Đây là ví dụ rõ nhất cho việc số của flow nhà chỉ dùng để xem xu hướng.

### Số chính thức (Genus, Innovus, GPDK45)

Số của lõi riêng lấy từ `appendix/core_signoff/` (Genus 28/10, LEC và GLS 30/10, `ENABLE_M=1`, BTB 8 entry, clock gating bật). Lõi chỉ được tổng hợp riêng với `ENABLE_M=1`, cấu hình của bản nộp. Số sau layout của cả chip ở chương Y.

Đã có từ lần Genus `soc_top` của Phát ngày 29/10: đường găng dài 17,57 ns, từ CLK của macro IMEM qua ALU tới `if_pc_q[31]`, slack +2,18 ns ở chu kỳ 20 ns, F_max khoảng 57 MHz (`docs/implementation/timing_results.md`). Đây là đường so sánh nhánh rồi chuyển hướng PC. Đây là số khi Genus chỉ cần đạt 20 ns. Lần quét chu kỳ 30–31/10 (`docs/implementation/timing_results.md` mục 4) cho F_max sau tổng hợp khoảng 200 MHz: 5 ns đạt, 4 ns thiếu 0,69 ns. Đường găng vẫn từ macro qua so sánh nhánh tới `if_pc_q`, riêng ở 8 ns là bộ nhân `u_muldiv`. Đều là số sau tổng hợp, chưa có delay dây. Số này là của cả SoC sau tổng hợp, chưa phải số của lõi đứng riêng hay sau route, nên chưa điền vào bảng.

| Chỉ số | ENABLE_M=0 | ENABLE_M=1 |
| --- | --- | --- |
| Diện tích sau tổng hợp (µm²) | Không chạy | 30 226 (9 974 cell, 2 221 cell tuần tự) |
| Diện tích quy đổi GE (kGE) | Không chạy | 29,46 (chia 1,026 µm² của NAND2X1) |
| Slack setup sau tổng hợp ở 20 ns | Không chạy | +0,321 ns, TNS 0 |
| Slack setup, hold sau route | Không chạy | Không đo riêng (lõi chỉ đi qua layout trong `soc_top`, chương Y) |
| F_max ước lượng | Không chạy | Không đo riêng (lõi chỉ đi qua layout trong `soc_top`, chương Y) |
| Mật độ sau đặt cell | Không chạy | Không đo riêng (lõi chỉ đi qua layout trong `soc_top`, chương Y) |
| Số ICG, tỉ lệ flop được gate | Không chạy | 58 ICG, 2 146/2 163 flop (99,2%) |
| Công suất (mW) ở 50 MHz, CoreMark | Không chạy | 0,219 mW theo Genus với activity mặc định, không phải CoreMark. Công suất CoreMark của cả chip ở chương Y |
| EPI (pJ/lệnh) | Không chạy | Không đo riêng cho lõi. EPI của cả chip ở chương Y |
| Công suất chờ ngắt: polling so với WFI | Không chạy | Đo trên cả chip với accelerator: WFI thấp hơn polling khoảng 4% công suất (`docs/evaluation/accelerator_energy.md`) |
| LEC RTL ↔ netlist | Không chạy | 2199 Equivalent, 0 Non-equivalent, 68 Abort (nhân, chia) |
| GLS netlist kèm SDF, 20 ns | Không chạy | 49/49 PASS (rv32ui, rv32um) |

Cách tính các chỉ số dẫn xuất:

- **GE (gate equivalent):** diện tích cell của core chia cho diện tích cell NAND2 cỡ nhỏ nhất của GPDK45. Dùng để so với core khác ở công nghệ khác (PicoRV32, Ibex, SERV).
- **F_max ước lượng:** 1 / (20 ns − WNS setup) từ report timing sau route.
- **EPI (năng lượng mỗi lệnh):** EPI = P / (f / CPI) = P × CPI / f. P là công suất trung bình khi chạy CoreMark (Genus hoặc Innovus đọc VCD/SAIF), f = 50 MHz, CPI lấy từ mục X.7 trên `soc_top` (1,158 với rv32im, 1,204 với rv32i). Ví dụ minh hoạ đơn vị: P = 1 mW, CPI = 1,158 cho EPI = 1 mW × 1,158 / 50 MHz = 23,2 pJ/lệnh. Số đo thật trên layout bản nộp ở chương Y: 15,85 pJ/lệnh với CoreMark ở 10 ns.
- **Công suất chờ ngắt:** cùng testcase chờ ngắt Timer, một bản polling (W0) và một bản WFI (W1). Theo mục X.4, bản W1 ngủ 801 trên 1003 chu kỳ. Số công suất ở `docs/evaluation/accelerator_energy.md`.

BTB đã chốt bật (mục X.8), nên bảng này lấy số của cấu hình `ENABLE_BTB=1`, chạy ngay từ lần Genus đầu tiên.

## X.10 Giới hạn đã biết

- **Không hỗ trợ truy cập lệch bằng phần cứng.** Load, store lệch gây trap (mục 4.1). Vì vậy `rv32ui-p-ma_data` bị loại (`docs/verification/regression.md`).
- **Chỉ M-mode.** Không có S/U-mode, PMP, debug trigger. Loại `rv32mi-p-breakpoint`, `rv32mi-p-pmpaddr` và 41 test `pmp32` (`docs/verification/riscof.md`).
- **CSR ngoài bảng mục 4.7 là illegal** (mstatush, mcounteren, mcountinhibit...) (D-022).
- **Ngắt lặp quá nhanh làm phép chia không bao giờ xong.** Ngắt được nhận giữa phép chia và phép chạy lại sau MRET. Nếu ngắt tới nhanh hơn khoảng 34 chu kỳ cộng thời gian trình xử lý thì phép chia không kết thúc. Ngắt của Timer, UART, GPIO chậm hơn nhiều nên chấp nhận (D-032).
- **Nhảy tới đúng PC+4 vẫn mất 1 chu kỳ**, vì không so sánh đích để giữ đường găng ngắn (D-014).
- **Khi WB chờ mà EX trống, IF vẫn dừng**, mất tối đa 1 chu kỳ (D-014).
- **SB/SH tốn thêm 1 chu kỳ trên `soc_top`** vì macro SRAM không có chân ghi byte (mục 5.1 luật 6). Dhrystone chậm 4,9%, CoreMark 0,1 đến 0,3% (mục X.7). Đọc dữ liệu vào IMEM còn chiếm cổng lấy lệnh, benchmark hiện tại không gặp vì `.rodata` ở DMEM.
- **CoreMark bản rv32i chỉ dư khoảng 1,4 KB IMEM** ở cấu hình 16 KB của tb_core (`docs/evaluation/benchmarks.md`).
- **mcause giữ nguyên giá trị đã ghi.** Lệnh CSR ghi mcause thì phần cứng giữ bit 31 và 5 bit thấp đúng như đã ghi, kể cả mã không hỗ trợ như 31. Bit 30 đến 5 luôn đọc 0 (`rtl/core/rv32_csr.v:256-257`, đọc ở dòng 139). Trường này là WLRL, đặc tả cấm phần mềm ghi mã không hợp lệ và cho phần cứng đọc ra giá trị bất kỳ, nên cách làm này đúng chuẩn. Comment ở `rv32_csr.v:68` ghi "keeps only legal codes (0..11)" là sai, nhưng không sửa vì RTL đã freeze. Test `csr_edge` kiểm hành vi này (mục X.11).
- **Tràn nửa thấp của `minstret`** chỉ được kiểm bằng chứng minh hình thức, không có test mô phỏng (cần 2^32 lệnh). Tràn của `mcycle` có test (`trap.S` test 83, 84) (`docs/timing_core.md`).
- **`wb_instr_q` (32 bit) nạp mỗi lệnh** dù chỉ cần cho lệnh CSR và mtval của illegal. Chưa chặn vì `tb_core` dùng nó để in vết (`docs/timing_core.md`, D-037).
- **Accelerator bị APB giới hạn.** 95% thời gian mỗi khối là chuyển dữ liệu, nên với rv32im chỉ nhanh 1,69 lần (mục X.7).
- **Dự đoán nhánh chỉ đoán nhánh và JAL.** BTB 8 entry đã chốt bật (mục X.8) và lấy lại 7 đến 10%. JALR (lệnh `ret`) vẫn không được đoán, nên vẫn mất 1 chu kỳ.
- **Bootloader không xác thực chương trình** và không còn timeout sau NAK (mục X.5).
- **Số timing ở nhà chỉ là xu hướng.** Số chính thức của lõi ở mục X.9 (`appendix/core_signoff/`) và của cả chip ở chương Y.

## X.11 Bản V2: RV32IM, hai lõi và các tuỳ chọn

Các mục trên tả lõi của V1. Mục này tả phần lõi và phần hai lõi của V2. Số tổng hợp, layout và sign-off của `soc_top` nằm ở chương Y, W và Z.

Quy ước dẫn nguồn thêm cho mục này:

- "map mục x" là `docs/spec/v2_map.md`, "periph mục x" là `docs/spec/periph.md`, "core5 mục x" là `docs/spec/core5.md`.
- "dual mục x" là `docs/verification/dual_core_tests.md`, "flags mục x" là `docs/evaluation/benchmark_flags.md`, "bench" là `docs/evaluation/benchmarks.md`.
- "Chạy lại" là lần chạy tại `fbf81ab`, GCC 13.2.0, Icarus Verilog 12.0, Verilator 5.020, ngày 08/12.

Lõi 1 là lõi chính (hart 0), lõi 2 là lõi thêm vào (hart 1).

### Cấu hình lõi

Lõi nộp là lõi 3 tầng `rv32_core`, RV32IM + Zicsr, BTB 8 entry (D-041, `docs/implementation/timing_results.md` mục 8.4). Lõi 5 tầng `rv32_core5` là phần mở rộng, chỉ build khi `CORE5=1` (`docs/implementation/timing_results.md` mục 8.4).

| Tham số | Bản nộp | Giá trị khác | Nguồn |
| --- | --- | --- | --- |
| `CORE5` | 0, lõi 3 tầng | 1, lõi 5 tầng `rv32_core5` | `Makefile`, `rtl/bus/soc_top.v` |
| `ENABLE_M` | 1, có RV32M | 0, chỉ RV32I | `rtl/bus/soc_top.v`, D-031 |
| `ENABLE_WFI_SLEEP` | 1 | 0, WFI là NOP | `rtl/bus/soc_top.v`, D-025 |
| `ENABLE_BTB`, `BTB_ENTRIES` | 1 và 8 | Mục X.8 | D-041, V2-21 (`docs/design/branch_prediction.md` mục 4) |
| `RESET_PC` của lõi 1 | `0x0001_0000`, boot ROM | | Mục X.1 |
| `CORE1` | Mặc định 0 | 1, thêm lõi 2 (V2-26) | map mục 7.1 |
| `EXTRA` | 0 | 1, bật cả 3 khối mở rộng | map mục 9 |

- Layout cuối dùng 1 lõi (chốt 12/12). RTL hai lõi giữ làm phần mở rộng. Layout hai lõi D9 (19/12) chưa sign-off.
- Lõi 5 tầng mặc định có BTB 16 entry, RAS 4 entry, `LOAD_FWD=1`, `MEM_OVERLAP=0`, `ENABLE_HPM=0` (core5 mục 4 và 8).
- Lý do giữ lõi 3 tầng: với CoreMark rv32im, lõi 5 tầng chạy 1 100 950 chu kỳ so với 934 641, gấp 1,178 lần (`docs/v2_cpi_estimate.md` mục 8). Tần số tăng thêm không bù được phần này (`docs/implementation/timing_results.md` mục 8.4).
- Lõi 5 tầng mất thêm chu kỳ ở ba chỗ: chuyển hướng tốn 3 chu kỳ thay vì 1, load-use, và truy cập bộ nhớ liền nhau khi `MEM_OVERLAP=0` (V2-05, `docs/design/performance_counters.md` mục 3 và 4).

### Hai lõi (`CORE1=1`, V2-26, V2-28)

Lõi 2 cùng loại với lõi 1. Với `CORE1=0`, khe APB 11 trả lỗi bus và IRQC bit 6 luôn bằng 0 (map mục 8).

| Phần | Cách làm | Nguồn |
| --- | --- | --- |
| Bộ nhớ lệnh của lõi 2 | IMEM1 4 KB ở `0x0000_8000`, 1 macro, tổng 9 macro | map mục 5 và 6 |
| Reset của lõi 2 | `RESET_PC` = `0x0000_8000`. Lõi 2 bị giữ reset tới khi `CORE1_CTRL.RUN = 1` | map mục 7.1, periph mục 12 |
| Bus | `sys_bus` 4 cổng master: lõi 1, DMA, lõi 2, một cổng bỏ trống | map mục 7.1 |
| Spinlock | 8 khoá `LOCK0` đến `LOCK7` trong `smp_apb`, `0x2000_9000`, khe 11 | periph mục 13 |
| Mailbox | `MBOX0` (lõi 1 gửi lõi 2), `MBOX1` (lõi 2 gửi lõi 1), mỗi hộp 1 word | periph mục 13 |
| Timer | `timer_apb` với `N_HART = 2`, chung `mtime`, mỗi lõi có `mtimecmp` và `msip` riêng | periph mục 1 |

**Boot lõi 2.** Boot ROM chỉ khởi động lõi 1 và không nhận IMEM1 làm đích nạp (dual mục 2.3). Chương trình trên lõi 1 chép code của lõi 2 vào IMEM1 qua bus dữ liệu, rồi ghi `CORE1_CTRL.RUN = 1`. `BOOT_LOCK` chặn ghi cả IMEM và IMEM1 (map mục 3), nên phải nạp xong mới khoá.

**Spinlock.** Đọc `LOCKn` là thử lấy khoá: trả 0 và chiếm khoá nếu đang rảnh, trả 1 nếu đã có người giữ. Ghi 0 thì nhả. Phép đọc này nguyên tử vì `sys_bus` chỉ có 1 yêu cầu chờ phản hồi, nên lõi không cần phần mở rộng A (periph mục 13).

**Ngắt của từng lõi** (`rtl/bus/soc_top.v`, map mục 8):

| Ngắt | Lõi 1 | Lõi 2 |
| --- | --- | --- |
| MTI | `mtime >= mtimecmp` | `mtime >= mtimecmp1` |
| MSI | `MSIP` (offset `0x10`) | `MSIP1` (offset `0x1C`) |
| MEI | IRQC, gom mọi ngoại vi và mailbox 1 (bit 6) | Mailbox 0, nối thẳng |

- MTI và MSI đi thẳng từ `timer_apb` vào lõi, không qua IRQC.
- IRQC có `SOC_IRQ_N = 7` nguồn. Khi `EXTRA=1` là 9 nguồn (`rtl/bus/soc_map.vh`).
- `mhartid` của cả hai lõi đọc ra 0. Phần mềm phân biệt hai lõi bằng `RESET_PC` (V2-27 chưa làm, map mục 8).

### Kiểm chứng V2

| Lệnh | Kết quả | Nguồn |
| --- | --- | --- |
| `make isa-core` | 944 pass, 0 fail, 3 bài riscv-tests skip (a) | Chạy lại |
| `make fw-core` | 192 pass, 0 fail, 0 skip | Chạy lại |
| `make fw-bus` | 124 pass, 0 fail, 3 bài riscv-tests skip (a) | Chạy lại |
| `make fw-soc` | 156 pass, 0 fail, 18 lượt skip (b), 3 bài riscv-tests skip (a) | Chạy lại tại `133ae0b`, 10/12 (e) |
| `make fw-soc CORE1=1` | 172 pass, 0 fail, 2 lượt skip (b), 3 bài riscv-tests skip (a) | Chạy lại tại `133ae0b`, 10/12 (e) |
| `make sim-boot` | 7 pass, 0 fail, 3 skip (c) | Chạy lại |
| `make sim-boot CORE1=1` | 8 pass, 0 fail, 2 skip (c) | Chạy lại |
| `make regress` | 17 target pass, 0 fail, 0 skip | Chạy lại tại `133ae0b`, 10/12 (e) |
| `make regress CORE5=1` | 17 target pass, 0 fail, 0 skip | Chạy lại tại `31de447`, 09/12 (d) |
| `make regress EXTRA=1` | 17 target pass, 0 fail, 0 skip | Chạy lại tại `82371ba`, 09/12 (d) |
| `make trace-core` (lõi 3 tầng so với lõi 5 tầng) | 1 140 PASS, 0 FAIL | V2-11, `docs/verification/trace_comparison.md` mục 3 |

Các bài skip không được chọn khi build, không phải chạy rồi bỏ qua (`Makefile`):

- (a) `rv32ui-p-ma_data`, `rv32mi-p-breakpoint`, `rv32mi-p-pmpaddr`, lý do ở `docs/verification/regression.md`.
- (b) 8 bài `dual_*` ở 2 cấu hình (16 lượt) cần `CORE1=1`. `dma` và `dma_edge` không chạy ở M0W0 (2 lượt) vì cấu hình này không có DMA.
- (c) `dual_boot` cần `CORE1=1`. `secboot_ok` và `secboot_bad` cần khối SHA-256 (`EXTRA=1`).
- (d) Cùng GCC 13.2.0, Icarus Verilog 12.0, Verilator 5.020. `82371ba` chỉ khác `31de447` ở `docs/`, `appendix/` và `README.md`, không đổi RTL, test hay firmware. Lần chạy là ở `3121d21`, commit này đổi hash thành `82371ba` khi rebase lên `origin/main`. Với `EXTRA=1`, `sim-boot` có chạy `secboot_ok` và `secboot_bad`.
- (e) Cùng GCC 13.2.0, Icarus Verilog 12.0, Verilator 5.020. Chạy trên `133ae0b` cộng 7 test biên mới (commit kế tiếp). RTL giống hệt `fbf81ab`. Trước đó `fw-soc` là 146 pass và `fw-soc CORE1=1` là 158 pass (chạy lại tại `fbf81ab`, 08/12).

Với `EXTRA=0`, bài `dual_ipc_fifo` không kiểm gì và luôn PASS, chiếm 2 trong 172 lượt. `ipc_fifo`, `sha256` và `pmu` chỉ kiểm rằng truy cập vào khối đang tắt bị báo lỗi.

Từ `b3f4b25`, `make regress` có 17 target. Hai target mới là `fw-soc-core1` (`make fw-soc CORE1=1`) và `sim-boot-core1` (`make sim-boot CORE1=1`) (`scripts/regress.sh`). Từ 19/12, `make regress` có 20 target.

Các bài chính của hai lõi (V2-29, dual mục 2):

| Bài | Kiểm gì |
| --- | --- |
| `dual_core` | Lõi 1 nạp IMEM1 và thả lõi 2, ngắt MSIP1 và mtimecmp1, spinlock, mailbox |
| `dual_bus` | Hai lõi và DMA tranh bus, 40 lần lấy khoá mỗi lõi, bộ đếm chung phải là 80 |
| `dual_wdt` | Watchdog reset khi lõi 2 đang ghi DMEM, dừng và chạy lại lõi 2 bằng `RUN` |
| `dual_mbox_irq` | Mailbox 1 đánh thức lõi 1 khỏi WFI qua IRQC bit 6 |
| `dual_boot` | Nạp qua UART bằng bootloader thật, gói trỏ vào IMEM1 bị NAK |

Cấy 4 lỗi vào RTL hai lõi, lỗi nào cũng bị ít nhất một bài bắt (dual mục 4).

Test biên thêm ngày 10/12 (`fw/tests/soc/`, chạy trong `make fw-soc`, 5 bài ở cả M0W0 và M1W1, 2 bài `dual_*` chỉ khi `CORE1=1`):

| Bài | Kiểm gì |
| --- | --- |
| `irq_storm` | Ngắt timer rơi vào từng chu kỳ của một khối có SB, APB, DIVU, MUL, REMU (bỏ khi `misa` không có M), nhánh BTB, đọc và ghi IMEM, JAL, JALR. 200 vòng, mỗi vòng vào ngắt đúng 1 lần, mcause = MTI, kết quả khối đúng. Ít nhất 40 vòng phải bị ngắt bên trong khối (đo được 68 ở M0W0, 148 ở M1W1) |
| `csr_edge` | Ghi `mcycleh`, `minstreth` rồi để nửa thấp nhớ sang, nửa cao tăng đúng 1. mcause giữ mã 31 như đã ghi, bit 30 đến 5 đọc 0 (mục X.10) |
| `imem_patch` | Sửa một JAL đã nằm trong BTB thành JAL khác đích, thành lệnh không nhảy, rồi trả lại, mỗi lần có FENCE.I. Lõi chạy đúng lệnh mới (mục X.8) |
| `irq_clear` | Handler xoá `DONE` của accelerator và DMA rồi đọc lại `STATUS` trước MRET. Mỗi lần chỉ vào ngắt 1 lần. Phần DMA bỏ qua khi build không có DMA |
| `periph_edge` | Vùng trống trong A_BUF, B_BUF, C_BUF của accelerator đọc ra 0, ghi bị bỏ, không trap. Ghi INFO bị bỏ. SPI ghi `DATA` khi `BUSY` bị bỏ qua |
| `dual_run_toggle` | Bật tắt `RUN` của lõi 2 24 lần ở các điểm khác nhau trong vòng lặp dùng bus của nó. Bus không treo, lõi 2 khởi động lại từ đầu mỗi lần |
| `dual_spin400` | Mỗi lõi cộng 200 lần vào biến chung dưới `LOCK0`, tổng phải là 400 |

### Hiệu năng V2

Đo trên `soc_top`, một lõi 3 tầng, rv32im, CoreMark 3 vòng, Dhrystone 500 lần. Cờ dịch: `-march=rv32im_zicsr -mabi=ilp32 -O2 -ffreestanding -fno-builtin -fno-tree-loop-distribute-patterns` (`Makefile`, `BENCH_CFLAGS`), `strcpy` gốc. Hai cột GCC chạy cùng cấu hình lõi (BTB 8). RTL không đổi số chu kỳ: GCC 13.2 chạy lại ở `15d538c` (bản đo của flags) và ở `fbf81ab` cho cùng kết quả.

| Benchmark | Đo | GCC 16.1 (Docker) | GCC 13.2 (WSL) |
| --- | --- | ---: | ---: |
| CoreMark | Chu kỳ | 934 641 | 1 011 045 |
| CoreMark | Lệnh | 854 541 | 939 989 |
| CoreMark | CPI | 1,094 | 1,076 |
| CoreMark | CoreMark/MHz | 3,210 | 2,967 |
| Dhrystone | Chu kỳ | 322 521 | 332 028 |
| Dhrystone | Lệnh | 267 521 | 276 528 |
| Dhrystone | CPI | 1,206 | 1,201 |
| Dhrystone | DMIPS/MHz | 0,882 | 0,857 |

Nguồn: cột GCC 16.1 ở bench (RTL `6f02f2b`, 12/11, commit `fcd6057`), flags mục 3 và 4 đo ở `15d538c` ra cùng số. Cột GCC 13.2 là `make bench-soc` chạy lại tại `fbf81ab`, GCC 13.2.0, 08/12.

- **Chênh lệch là do phiên bản GCC, không phải RTL.** Bản GCC 13.2 chạy thêm 85 448 lệnh CoreMark (+10,0%).
- CPI của bản GCC 13.2 thấp hơn nhưng tổng chu kỳ lớn hơn, vì số lệnh nhiều hơn. Vì vậy phải so bằng chu kỳ hoặc CoreMark/MHz, không so bằng CPI.
- `.text` của CoreMark là 14 232 B với GCC 16.1 và 12 944 B với GCC 13.2 (bench, và chạy lại).
- Không dùng `-O3`: CoreMark rv32im tràn IMEM 3 804 B, Dhrystone rv32i chỉ tăng 0,5% (flags mục 3 đến 5).
- `strcpy` theo word đưa Dhrystone rv32im từ 0,882 lên 1,024 DMIPS/MHz. Số này báo riêng, không thay số chính thức (flags mục 3 và 5).
- CoreMark chỉ chạy 3 vòng nên chưa phải điểm chính thức (bench, mục "Giới hạn đo").

### Khối mở rộng tuỳ chọn (`EXTRA=1`)

Ba khối này **mặc định tắt**. Bật cả ba bằng `EXTRA=1`, hoặc bật từng khối bằng define riêng (map mục 9).

| Khối | Địa chỉ | Khe APB | Bit IRQC | Define bật | Việc | Chi tiết |
| --- | --- | ---: | ---: | --- | --- | --- |
| `ipc_fifo_apb` | `0x2000_A000` | 12 | 7 | `SOC_HAS_IPC_FIFO` | Hàng đợi 4 word giữa hai lõi, có ngắt ngưỡng | periph mục 14 |
| `sha256_apb` | `0x2000_B000` | 13 | 8 | `SOC_HAS_SHA256` | Băm SHA-256, dùng cho secure boot | periph mục 15, `docs/design/boot_rom_and_loader.md` mục 9 |
| `pmu_apb` | `0x2000_C000` | 14 | Không có | `SOC_HAS_PMU` | Tắt hai khối trên bằng enable, đếm chu kỳ ngủ WFI của lõi 1 | periph mục 16 |

- Mặc định `SOC_APB_N = 12`, `SOC_IRQ_N = 7`. Khi `EXTRA=1` là 15 và 9 (`rtl/bus/soc_map.vh`).
- Bật `SOC_HAS_SHA256` thì boot ROM đổi từ `boot.S` sang `boot_sec.S` (`Makefile`, `rtl/mem/boot_rom.v`). Mặc định boot ROM không đổi.
