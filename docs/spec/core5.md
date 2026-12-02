# Lõi 5 tầng `rv32_core5` (V2)

RTL: `rtl/core5/` (`rv32_core5.v`, `rv32_btb5.v`, `rv32_ras5.v`, `rv32_hpm5.v`). Khối dùng chung lấy từ `rtl/core/`
(decoder, ALU, register file, CSR, MUL/DIV, LSU). Hợp đồng: Nhom36_V2_RTL_Nhan_R04 (R04 thắng R03).
Bật bằng `CORE5=1` cho mọi mô phỏng và lint. Lõi 3 tầng `rv32_core` giữ nguyên.

## 1. Pipeline

| Tầng | Việc chính |
| --- | --- |
| IF | `if_pc_q` (flop) là địa chỉ IMEM. `if_req_o = ~sleep_q`. Tra BTB và bảng return theo `if_pc_q`, chọn PC kế. Grant chỉ được dùng khi ID nhận được gói (`id_go`). Grant bị bỏ thì đọc lại cùng PC (R04 H1). |
| ID | Chốt gói `{pc, instr, err, dự đoán}` của đúng grant, hoặc lấy từ hold slot 1 entry. Decode, đọc register file có bypass WB → ID, tính `pc + imm`. |
| EX | Forward từ MEM và WB (chỉ producer trẻ nhất), ALU, bộ so nhánh riêng, kiểm dự đoán, redirect, địa chỉ và lane load/store, MUL/DIV. |
| MEM | Phát request dữ liệu từ flop. Gắn ngắt (R04 H4). |
| WB | Chờ response, căn dữ liệu load, ghi register file, CSR, trap, MRET, FENCE.I, WFI. |

## 2. Hazard và forward (R04 H2)

- Mỗi nguồn chỉ xét producer trẻ nhất: MEM nếu MEM ghi `rd`, không thì WB.
- Producer ở MEM là load hoặc CSR thì chưa có dữ liệu, EX dừng.
- Producer ở WB là load: có dữ liệu khi response về không lỗi. `LOAD_FWD = 1` dùng ngay trong chu kỳ đó. `LOAD_FWD = 0`
  chốt vào thanh ghi toán hạng và dùng chu kỳ sau.
- EX dừng thì chỉ làm mới toán hạng giữ khi producer trẻ nhất có dữ liệu.
- Ngoại lệ phụ thuộc giá trị toán hạng (đích nhảy lệch, load/store lệch) chỉ báo khi hết hazard (H2.8).

## 3. Redirect từ EX tốn 3 chu kỳ

Lệnh nhảy resolve ở EX ở chu kỳ t:

1. t: `ex_redirect`. Cạnh cuối t ghi đích vào `if_pc_q`.
2. t + 1: IMEM nhận địa chỉ từ flop. Không có đường tổ hợp từ redirect vào chân IMEM (H1), để đường găng IMEM ngắn.
3. t + 2: SRAM đọc đồng bộ trả lệnh, ID chốt lệnh.
4. t + 3: ID decode và chuyển lệnh sang EX.
5. t + 4: lệnh đích ở EX.

EX trống ở t + 1, t + 2, t + 3. Dự đoán đúng ở IF (BTB, RAS) bỏ được cả 3 chu kỳ. Redirect từ WB (trap, MRET, FENCE.I,
WFI) huỷ cả MEM và EX, nhưng hiếm.

## 4. Dự đoán nhánh: BTB 16 và RAS 4 entry

- BTB `rv32_btb5`: direct-mapped, mặc định 16 entry cho core5 (lõi 3 tầng vẫn 8). Tag đủ PC, nên hit là đúng lệnh đó.
  Chỉ lưu branch và JAL. Mỗi entry có counter 2 bit và bit `call` (JAL có `rd` = x1 hoặc x5).
- Bảng return (RT) 4 entry fully-associative trong `rv32_ras5`: PC của lệnh return (JALR pop, imm = 0) và bit push
  (pop rồi push). Ghi khi return resolve ở EX mà lúc fetch chưa có trong bảng, thay vòng. Return để riêng vì trong BTB 16
  direct-mapped nó đẩy branch ra và làm Dhrystone chậm hơn.
- RAS hai bản. Bản suy đoán đổi ở IF khi grant được dùng. Bản kiến trúc đổi khi lệnh resolve ở EX. `ex_redirect` chép bản
  kiến trúc (đã áp lệnh ở EX) sang bản suy đoán. `wb_redirect` xoá cả hai. FENCE.I xoá BTB, RAS và RT.
- Call/return theo bảng gợi ý của RISC-V (link = x1 hoặc x5).
- IF: dự đoán return khi PC trúng RT và RAS khác rỗng, đích là đỉnh RAS. RT so song song với so tag BTB, RAS đọc từ flop.
  PC kế chỉ thêm một mux 2:1.
- EX kiểm: return đúng khi `rs1[31:2]` bằng đích đã đoán. Branch và JAL kiểm hướng. Sai thì redirect như cũ.

## 5. MEM, WB (R04 H3) và `MEM_OVERLAP`

- `MEM_OVERLAP = 0` (mặc định, đúng R04 H3.1): MEM chỉ phát request khi WB không giữ giao dịch dữ liệu nào ở đầu chu kỳ.
- `MEM_OVERLAP = 1`: MEM được phát thêm trong chu kỳ WB nhận response của nó. Response lỗi làm `wb_redirect = 1` cùng chu
  kỳ, nên lệnh trẻ hơn không chạm bus sau lỗi bus của lệnh cũ. Vẫn tối đa 1 giao dịch chờ. `sys_bus` đã nhận request mới
  trong chu kỳ response (luật 3). Muốn bật mặc định thì cần sửa H3.1 và có STA trên server.
- `wb_commit` dùng cho ghi register file, CSR và `minstret`. Lệnh trap không commit.

## 6. Ngắt (R04 H4)

Ngắt gắn vào lệnh ở MEM khi lệnh đó không có ngoại lệ và chưa hiện request. Lệnh mang ngắt không phát request, trap ở WB
với `mepc` là PC của nó.

## 7. Bộ đếm hiệu năng (R04 H11, `ENABLE_HPM`)

- `ENABLE_HPM = 0` (mặc định): `rv32_csr` giữ logic như V1, mọi CSR HPM là illegal.
  Đã kiểm bằng Yosys (02/12): `equiv_make` + `equiv_induct` giữa `rv32_csr` của `0f28ae8~1` (trước HPM) và bản hiện tại
  với `ENABLE_HPM = 0`, cả `ENABLE_M = 0` và 1: 422/422 cell `$equiv` chứng minh được. Đối chứng `ENABLE_HPM = 1` cho
  73 cell không chứng minh được, đúng như mong đợi. Conformal ngày 03/12 (mục 8 `server_0212.md`) so lại trên netlist.
- `ENABLE_HPM = 1`: `rv32_csr` thêm `mcountinhibit` (0x320, bit 0 CY, bit 2 IR, bit 3 đến 6). Bộ đếm 64 bit nằm trong
  `rv32_hpm5`, khối này nghe cùng cổng ghi CSR, nên cổng của `rv32_csr` không đổi và lõi 3 tầng không phải nối gì.

| Bộ đếm | Sự kiện |
| --- | --- |
| `mhpmcounter3` | Chu kỳ dừng vì bộ nhớ (WB chờ response, MEM chờ `ready` hoặc bị H3.1 chặn) |
| `mhpmcounter4` | Mỗi `ex_redirect`, một lần mỗi lệnh |
| `mhpmcounter5` | Chu kỳ dừng vì MUL/DIV hoặc chờ toán hạng ở EX |
| `mhpmcounter6` | Chu kỳ ngủ WFI |

- HPM3, 5, 6 loại trừ nhau theo ưu tiên WFI, bộ nhớ, MUL/DIV. Không đếm trong chu kỳ `wb_redirect`.
- `mhpmevent3–6` đọc 3 đến 6, ghi bị bỏ. `hpmcounter3–6` (0xC03…) chỉ đọc.
- Ghi CSR thắng tăng cùng chu kỳ (ghi nửa nào thì cả bộ đếm không tăng chu kỳ đó, như `mcycle`).

## 8. Tham số

| Tham số | Mặc định core5 | Ý nghĩa |
| --- | --- | --- |
| `ENABLE_M` | 0 | RV32M |
| `ENABLE_WFI_SLEEP` | 1 | WFI ngủ tới khi có ngắt chờ |
| `ENABLE_BTB` | 1 (`RV5_ENABLE_BTB_DEFAULT`, không đặt thì lấy `RV_ENABLE_BTB_DEFAULT`) | 1 có BTB. 0 hoặc 2 là không dự đoán |
| `BTB_ENTRIES` | 16 | `BTB_N` khác 8 của Makefile áp cho core5. Muốn 8: `-DRV5_BTB_ENTRIES_DEFAULT=8` |
| `ENABLE_RAS` | 1 | RAS và bảng return. Cần BTB. Tắt: `-DRV5_ENABLE_RAS_DEFAULT=0` |
| `LOAD_FWD` | 1 | Forward dữ liệu load WB → EX trong chu kỳ response |
| `MEM_OVERLAP` | 0 | Mục 5. Bật: `-DRV5_MEM_OVERLAP_DEFAULT=1` |
| `ENABLE_HPM` | 0 | Mục 7. Bật: `-DRV5_ENABLE_HPM_DEFAULT=1` |
| `RESET_PC` | `0x0001_0000` | Boot ROM. `tb_core` đè về đầu IMEM |

Đặt macro `RV5_*` bằng biến `CORE5_DEFS` (mục 11). Makefile ghi `CORE5_DEFS` vào `tb/core/out/btb.cfg`, nên đổi giá trị
là các file `.vvp` tự build lại.

## 9. Số chu kỳ

`make bench-core`, `tb_core` với IMEM và DMEM 1 chu kỳ, cửa sổ đo nội bộ của benchmark (dòng `BENCH ...: cycles`).
Chu kỳ (CPI), rv32im:

| Cấu hình | CoreMark | Dhrystone |
| --- | --- | --- |
| Lõi 3 tầng, BTB 8 | 1007398 (1,072) | 315528 (1,141) |
| core5, BTB 16, không RAS | 1176189 (1,251) | 388559 (1,405) |
| core5 mặc định (BTB 16 + RAS) | 1160547 (1,235) | 384059 (1,389) |
| core5 mặc định + `MEM_OVERLAP = 1` | 1106108 (1,177) | 359059 (1,298) |

Lõi 5 tầng nhằm tần số cao hơn. So hiệu năng thật phải nhân với F_max của từng lõi (R04 H13).

## 10. Test và lệnh chạy

| Lệnh | Nội dung |
| --- | --- |
| `make lint-core CORE5=1` | Verilator `-Wall` cho core5 và từng khối, 0 warning |
| `make isa-core CORE5=1` | riscv-tests, 4 cấu hình M/W, nominal và 3 chế độ stall |
| `make fw-core CORE5=1` | Test asm trong `fw/tests/asm` |
| `make fw-core CORE5=1 BTB=0` | Không dự đoán nhánh |
| `make fw-soc CORE5=1`, `make fw-bus CORE5=1`, `make sim-boot CORE5=1` | SoC, bus, boot ROM |
| `make bench-core CORE5=1` | CoreMark, Dhrystone rv32i và rv32im |

Test asm viết cho core5, chạy được trên cả hai lõi:

- `c5_ctrl`: điều khiển, ngoại lệ, fetch lỗi, FENCE.I, ECALL.
- `c5_fwd`: forward, hazard, trường không phải nguồn (H2.6).
- `c5_ras`: call/return lồng, RAS đầy và rỗng, sai đích, trap/IRQ/FENCE.I/WFI giữa call và return, x5, nhánh sai, alias.
- `c5_prec`: H2.8 hai chiều, bypass WB → ID, grant khi ID dừng rồi redirect, `minstret` chỉ đếm commit, thời điểm ngắt.
- `c5_hpm`: CSR HPM illegal khi tắt. Khi bật: đếm đúng, inhibit, tràn sang nửa cao, CSR chỉ đọc, so HPM6 với bộ đếm ngủ
  của `tb_core`.

## 11. Tham số cấu hình khi tổng hợp

Sau khi chốt RTL, mọi điều chỉnh theo kết quả Genus chỉ đổi macro, không sửa RTL. Mặc định giữ đúng logic của `15d538c`.
Một biến `CORE5_DEFS` (danh sách `TÊN=GIÁ_TRỊ` cách nhau bằng dấu cách) dùng chung cho Makefile (mô phỏng, lint) và
`syn/scripts/synth_soc.tcl` (Genus). `CORE5_OVERLAP=1` cũ của `synth_soc.tcl` vẫn dùng được.

| Macro | Mặc định | Giá trị hợp lệ | Ảnh hưởng PPA (Dhrystone rv32im, mặc định 384059 chu kỳ) |
| --- | --- | --- | --- |
| `RV5_LOAD_FWD_DEFAULT` | 1 | 0, 1 | 0: bỏ đường SRAM Q → căn byte → mux forward → ALU, thêm 1 chu kỳ sau load dùng ngay. 398059 (+3,6%) |
| `RV5_ENABLE_BTB_DEFAULT` | Lấy `RV_ENABLE_BTB_DEFAULT` (1, đổi bằng `BTB=` của Makefile) | 0, 1 (2 coi như 0) | 0: bỏ BTB, RAS và RT (khoảng 1340 flop). 468035 (+21,9%) |
| `RV5_BTB_ENTRIES_DEFAULT` | 16 | Lũy thừa của 2, từ 2 (đã chạy 8 và 16). Chỉ có tác dụng khi `BTB_N` = 8 (mặc định) | 8: bớt 472 flop BTB. 393035 (+2,3%) |
| `RV5_ENABLE_RAS_DEFAULT` | 1 | 0, 1 (cần BTB) | 0: bớt RAS và RT (khoảng 380 flop) và một mux 2:1 ở PC kế. 388559 (+1,2%) |
| `RV5_MEM_OVERLAP_DEFAULT` | 0 | 0, 1 | 1: request phụ thuộc `d_rsp_valid_i` cùng chu kỳ, đường dài hơn tới bus. 359059 (−6,5%) |
| `RV5_ENABLE_HPM_DEFAULT` | 0 | 0, 1 | 1: thêm 4 bộ đếm 64 bit (256 flop) và `mcountinhibit` (bit 0, 2 trong `rv32_csr`, bit 3 đến 6 trong `rv32_hpm5`). Số chu kỳ không đổi. 384059 |

Đường truyền:

- Makefile: `CORE5=1` thêm `-DCORE5` và `$(addprefix -D,$(CORE5_DEFS))` vào `IVERILOG` và `VERILATOR`.
- `synth_soc.tcl`: khi `CORE5=1`, `read_hdl -define` nhận `CORE5`, `RV5_MEM_OVERLAP_DEFAULT=1` nếu `CORE5_OVERLAP=1`, và
  từng mục của `CORE5_DEFS`. Log Genus in dòng `SYN: rv32_core5 defines ...` để kiểm.
- `soc_top` chỉ truyền `ENABLE_M` và `ENABLE_WFI_SLEEP` cho lõi, các tham số còn lại lấy mặc định từ macro.

Lệnh mẫu:

```sh
make isa-core fw-core fw-soc CORE5=1 CORE5_DEFS="RV5_LOAD_FWD_DEFAULT=0 RV5_BTB_ENTRIES_DEFAULT=8"
make bench-core CORE5=1 CORE5_DEFS="RV5_MEM_OVERLAP_DEFAULT=1"
CORE5=1 CORE5_DEFS="RV5_LOAD_FWD_DEFAULT=0" PERIODS="6.667 5.5" make synth-soc-sweep     # server
CORE5=1 CORE5_DEFS="RV5_ENABLE_RAS_DEFAULT=0" SYN_OUT=syn/out_soc_ras0 make synth-soc     # server
```

LEC RTL so với netlist phải đọc RTL với cùng các define như lúc tổng hợp.

## 12. Bộ nhớ dùng flip-flop

Macro duy nhất là `sram_2k_macro`: 1024 × 32 bit, 1 cổng, đọc trễ 1 chu kỳ (Q ra ở cạnh clock sau), ghi cả word (không
byte mask). Các bộ nhớ nhỏ dưới đây dùng flip-flop vì không hợp với macro này:

| Bộ nhớ | Kích thước | Số bit | Lý do không dùng `sram_2k_macro` |
| --- | --- | --- | --- |
| Register file `rv32_regfile` | 31 × 32 (x0 nối 0) | 992 | Cần 2 cổng đọc và 1 cổng ghi mỗi chu kỳ, đọc tổ hợp trong ID/EX |
| BTB `rv32_btb5` (core5) | 16 × 60 (valid, tag 26, target 30, counter 2, call) | 960 | Tra cứu tổ hợp từ `if_pc_q` cùng chu kỳ, cập nhật từ EX song song |
| BTB `rv32_btb` (lõi 3 tầng) | 8 × 60 (valid, tag 27, target 30, counter 2) | 480 | Như trên |
| RAS `rv32_ras5` | 2 bản × 4 × 30, con trỏ và đếm | 250 | Đọc đỉnh từ flop, chép cả bản kiến trúc sang bản suy đoán trong 1 chu kỳ |
| Bảng return (RT) `rv32_ras5` | 4 × 32 (valid, push, PC 30), con trỏ 2 | 130 | So song song cả 4 entry (fully-associative) |
| HPM `rv32_hpm5` (khi `ENABLE_HPM = 1`) | 4 × 64, bit 3 đến 6 của `mcountinhibit` | 260 (256 + 4) | Mỗi bộ đếm tăng độc lập mỗi chu kỳ |
| `uart_fifo` (TX và RX) | 2 × 8 × 8 | 128 | Quá nhỏ, đọc và ghi cùng chu kỳ. Ô nhớ không reset (đọc khi không rỗng) |

Mỗi khối trên nhỏ hơn 1 Kbit, còn một macro là 32 Kbit và rộng khoảng 80 µm, nên dùng macro sẽ phí hơn 95% dung lượng,
thêm 1 chu kỳ trễ vào đường dự đoán hoặc forward, và không còn chỗ trong hàng macro của floorplan.

Kiểm cấu trúc ngày 02/12 (Yosys `proc; flatten` trên `soc_top`, lõi 3 tầng và core5 mặc định): 0 latch, `check` 0 vấn đề
(không vòng tổ hợp, không driver kép). Flop không có reset chỉ là ô nhớ của hai `uart_fifo`. Trong `rtl/` không có
`initial`, `$display` hay `$readmem`.

