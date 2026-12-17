# LEC của `soc_top`: Conformal, RTL ↔ netlist Genus

Tài liệu này mô tả flow kiểm tra tương đương logic (LEC) cho `soc_top` bằng Cadence Conformal 24.1, cách chạy, cách đọc kết quả, kết quả của lần chạy thử đầu tiên (LEC-01) và của LEC-02 (RTL ↔ netlist chính thức 14/11), LEC-03 (netlist tổng hợp ↔ netlist sau layout) và LEC-05 (netlist tổng hợp ↔ netlist layout cuối). Flow chạy trên server trường (asiclab), nơi có Conformal. Môi trường Docker ở nhà không có Cadence.

| File | Vai trò |
| --- | --- |
| `lec/soc_rtl2gate.do.in` | Mẫu dofile. Sửa ở đây, không sửa file sinh ra |
| `lec/run_lec_soc.sh` | Kiểm tra đầu vào, sinh `lec/soc_rtl2gate.do`, chạy `lec`, in dòng kết quả |
| `lec/soc_rtl2gate.do` | Dofile đã sinh, Conformal đọc file này |
| `lec/apb_bridge_rtl2gate.do.in`, `lec/run_lec_apb_bridge.sh` | LEC riêng khối `apb_bridge` (mục 5) |
| `lec/precheck_lec02.sh` | Kiểm tra trước khi chạy LEC-02: netlist, trạng thái git, RTL đổi sau commit chốt |
| `lec/soc_gate2gate.do.in`, `lec/run_lec_g2g.sh` | LEC-03: netlist tổng hợp ↔ netlist sau layout. `DRY_RUN=1` và `CHECK=1` để kiểm tra đầu vào (mục 4) |
| `appendix/lec_soc/` | Report văn bản của các lần chạy: `run3/` (LEC-02), `run4_seqfb/` (LEC-02 với `SEQ_FEEDBACK=1`), `g2g/` (LEC-03), `g2g_lec05/` (LEC-05) |

## 1. Flow hoạt động thế nào

`run_lec_soc.sh` làm lần lượt:

1. Kiểm tra có mẫu dofile, có netlist `syn/out_soc/soc_top_netlist.v`, có lệnh `lec`. In commit hiện tại, kích thước và giờ ghi của netlist, và cảnh báo nếu có file RTL mới hơn netlist (nghĩa là RTL đã đổi sau lần tổng hợp).
2. Chép netlist sang `LEC_DIR` (mặc định `syn/out_soc_lec`), để lần tổng hợp mới của người khác không đổi netlist khi LEC đang chạy.
3. Lập danh sách file RTL golden bằng `ls`. Danh sách giống `syn/scripts/synth_soc.tcl`: `rtl/core/rv32_*.v`, `rtl/bus`, `rtl/mem`, `rtl/periph`, và bốn file `rtl/accel` (`pe.v`, `accelerator_top.v`, `accel_wrapper.v`, `accel_apb.v`).
4. Điền mẫu `lec/soc_rtl2gate.do.in` thành `lec/soc_rtl2gate.do`.
5. Chạy `lec -nogui -dofile lec/soc_rtl2gate.do < /dev/null`, ghi log vào `LEC_DIR/lec.txt`, các report vào `LEC_DIR/reports/`.

Hai phía dùng cùng top `soc_top` với tham số mặc định, vì Genus tổng hợp `soc_top` trực tiếp, không có wrapper như `rv32_core`.

### Dofile

Phần lớn lệnh lấy từ `lec/core_rtl2gate.do` (đã chạy trên server, D-042) và `lec/accel_rtl2gate.do`:

- `set dofile abort off`: lệnh lỗi (ví dụ thiếu license) không làm dừng dofile. Vì vậy sau khi chạy phải đọc log tìm `// Error`.
- `read library -both ~/PDK_GPDK45/lib/slow_vdd1v0_basiccells.v`: thư viện cell chuẩn.
- `add search path rtl/core|bus|mem -design -golden`: Conformal 24.1 không nhận `-incdir` trong `read design`, dùng `add search path` cho `include` (`rv32_defs.vh`, `boot_rom_init.vh`).
- `set flatten model -seq_constant`, `-seq_constant_x_to 0`, `-nodff_to_dlat_zero`, `-nodff_to_dlat_feedback`, `-hier_seq_merge`, và `-gated_clock` (netlist có cell clock gating dạng latch và AND, Conformal mô hình chúng thành enable của flop).
- `set compare effort high`, `add compared points -all`, `compare`.
- Sau `compare`: `report compare data -class nonequivalent -verbose`, `report compare data -class abort`, `report verification`, `report unmapped points`.

Không có `analyze datapath` vì cần license Conformal_Ultra mà trường không có.

### Macro SRAM

`sram_2k_macro` (8 instance, 1024x32) được coi là hộp đen ở cả hai phía. Phải khai báo **trước** `read design`:

- `add black box` đặt sau `read design` không dùng được: lỗi `referenced but not defined` đã xảy ra trước đó, và `Golden does not exist`.
- `read library` của macro (không có `-append`) báo `Library for golden design already exists`.
- Cách đang dùng (`MACRO_MODE=undef`): `set undefined cell black_box -noascend -both`. Cả hai lệnh `read design` thành công.

Cách này coi **mọi** module thiếu là hộp đen, nên dofile có `report black box -both` ngay sau khi đọc design. Danh sách phải chỉ có `sram_2k_macro`. Lần chạy 14/11 cho thấy đúng như vậy (chi tiết ở mục 4).

## 2. Cách chạy

Yêu cầu: chạy trên server trường, tại thư mục repo, có `syn/out_soc/soc_top_netlist.v`, lệnh `lec` có trong `PATH`. Gọi `lec` trực tiếp, không bọc qua `scripts/eda.sh` (chạy trong Docker ở nhà).

Kiểm tra RTL không đổi so với lần tổng hợp. Ví dụ netlist 12/11 được tổng hợp từ commit `eced27a`:

```bash
git diff --stat eced27a HEAD -- rtl
```

Không in gì nghĩa là RTL không đổi. Script cũng cảnh báo nếu có file RTL mới hơn netlist.

Từ 28/11 RTL trên `main` đã có thay đổi của V2 (`45b776c`, accelerator), nên khác RTL của netlist V1 (`e60437a`). LEC cho V1 phải chạy trên tag `v1-signoff` (RTL giống `e60437a`) trong một bản clone riêng, ví dụ:

```bash
git clone -b v1-signoff https://github.com/NguyenDinhNhatNguyen/RV32i-SoC.git ~/rv32i-v1
```

Không checkout tag trong `~/RV32i-SoC`, vì thư mục này đang có việc riêng của Phúc. LEC của V2 thì chạy trên `main` với netlist V2.

**Bước 1. Sinh dofile, chưa gọi Conformal:**

```bash
DRY_RUN=1 bash lec/run_lec_soc.sh
```

Không được có dòng `ERROR` hay `STOP`. Dòng `Dofile written` ghi số file RTL golden và `MACRO_MODE` đang dùng. Mỗi file RTL một dòng, nối bằng `\`, và dòng `set undefined cell` nằm trước `read design -golden`.

**Bước 2. Kiểm tra ngắn, chỉ đọc design (vài giây).** Cắt dofile trước `set system mode lec`:

```bash
sed '/^set system mode lec/,$d' lec/soc_rtl2gate.do > ~/lec_soc_check.do
echo "exit -force" >> ~/lec_soc_check.do
lec -nogui -dofile ~/lec_soc_check.do < /dev/null > ~/lec_soc_check.log 2>&1
grep -n '// Error' ~/lec_soc_check.log | head -20
grep -n -A12 'report black box' ~/lec_soc_check.log
```

Đạt khi không có `// Error`, cả golden và revised đọc thành công, và `report black box -both` chỉ liệt kê `sram_2k_macro`.

**Bước 3. Chạy đầy đủ, ở nền:**

```bash
nohup bash lec/run_lec_soc.sh > ~/lec_soc_run.txt 2>&1 &
tail -n 20 ~/lec_soc_run.txt
tail -n 20 syn/out_soc_lec/lec.txt
```

Với `nohup`, đóng terminal không làm dừng lệnh. Server dùng chung nên không `kill` tiến trình của người khác. Thời gian tham khảo: LEC của lõi khoảng 53 phút (`docs/implementation/core_synthesis.md`), accelerator khoảng 9 phút, `soc_top` 106 phút (lần chạy 13/11).

### Biến môi trường (đều tùy chọn)

| Biến | Mặc định | Ý nghĩa |
| --- | --- | --- |
| `SRC_DIR` | `syn/out_soc` | Thư mục chứa netlist `soc_top_netlist.v` |
| `LEC_DIR` | `syn/out_soc_lec` | Bản chép netlist và kết quả. Đặt khác (ví dụ `syn/out_soc_lec2`) để không ghi đè lần chạy trước |
| `MACRO_MODE` | `undef` | `undef`: `set undefined cell black_box`. `lib` và `verilog`: `read library -both -append -liberty` hoặc `-verilog` cho macro, chưa thử |
| `THREADS` | tắt | Thêm `set parallel option -threads N` trước `compare`. Cú pháp lấy từ `help`, chưa biết có cần license và có nhanh hơn không |
| `ONE_LINE` | `0` | `1`: viết `read design -golden` trên một dòng dài như `core_rtl2gate.do` |
| `SEQ_FEEDBACK` | `0` | `1`: thêm `set flatten model -seq_constant_feedback` sau các tùy chọn flatten khác, cho các flop hằng có mux giữ giá trị (11 điểm Non-equivalent ở mục 4). Đã chạy trên server 20/11 (LEC-02, mục 4): không đổi kết quả |
| `SEQ_EFFORT` | rỗng | `high` (hoặc `medium`): thêm `set flatten model -seq_constant_effort high`, cho Conformal tìm sâu hơn các flop luôn hằng ở mọi trạng thái đạt tới. Thêm 21/11 để thử điểm Non-equivalent còn lại của LEC-02 (`clk_cnt_reg[15]`). Đã chạy 25/11 (LEC-02 lần 5, mục 4): không đổi kết quả |
| `DRY_RUN` | `0` | `1`: chỉ sinh dofile, không chạy `lec` |

Ví dụ: `LEC_DIR=syn/out_soc_lec2 THREADS=4 nohup bash lec/run_lec_soc.sh > ~/lec_soc_run2.txt 2>&1 &`

### File kết quả (trong `LEC_DIR/reports/` và `LEC_DIR/`)

| File | Nội dung |
| --- | --- |
| `lec.txt` | Log đầy đủ của Conformal |
| `lec_verification.rpt` | Tổng hợp: kết quả so sánh và các mục cảnh báo |
| `lec_noneq.rpt` | Từng điểm Non-equivalent, kèm điểm gây lệch (`-verbose`) |
| `lec_abort.rpt` | Từng điểm Abort |
| `lec_unmapped.rpt` | Điểm không ghép cặp được và lý do |

Chỉ chép report văn bản vào `appendix/lec_soc/`. Không đưa netlist, SDF, SPEF, GDS, `.lib`, `.lef` lên repo (`.gitignore` chặn các loại này, và không dùng `git add -f`). Thư mục `syn/out_soc_lec*/` chứa bản chép netlist nên không add. Không chạy `make synth-soc` để làm LEC, vì lệnh này ghi đè `syn/out_soc`. `make synth-soc-sweep` chỉ ghi vào `syn/out_soc_sweep/`, netlist ở đó dùng được với `SRC_DIR`.

## 3. Cách đọc kết quả

- **Equivalent**: hai phía tương đương.
- **Non-equivalent**: hàm đầu vào D của điểm so sánh khác nhau giữa RTL và netlist. Report `-verbose` ghi điểm ở hai phía và điểm gây lệch (`Due to these Non-equivalent points`).
- **Abort**: Conformal dừng vì hết effort, chưa kết luận tương đương hay không.
- **Unmapped**: điểm chỉ có ở một phía hoặc không ghép được. Mỗi điểm có lý do, ví dụ `unreachable: all paths to outputs are blocked` (không có đường nào ra output) hoặc `Gated-clock deglitching latch` (latch của cell clock gating).
- `report verification` có mục `Black box due to undefined cells: yes` khi có hộp đen. Với `soc_top` điều này là đúng vì có `sram_2k_macro`.

Tiêu chí của nhóm (`docs/implementation/flow_guide.md`) là 0 Non-equivalent. Số liệu của lõi để tham chiếu (D-042): 2199 Equivalent, 0 Non-equivalent, 68 Abort ở bộ nhân và chia do thiếu license Conformal_Ultra, GLS của lõi 49/49 PASS.

## 4. Kết quả đã có

Netlist `syn/out_soc/soc_top_netlist.v` ngày 12/11 (3 323 276 byte), tổng hợp từ commit `eced27a`. Từ đó chỉ có một thay đổi trong `rtl/`: `rtl/accel/accel_apb.v`, chỉ là comment (commit `2cebbc6`). Lần chạy 13/11 mất 106 phút. Lần chạy 14/11 dùng dofile mới có các report liệt kê từng điểm và cho cùng số liệu.

| | Số điểm |
| --- | --- |
| Equivalent | 3966 (71 PO, 3887 DFF, 8 BBOX) |
| Non-equivalent | 11 (đều là DFF) |
| Abort | 112 (đều là DFF) |
| Unmapped | 206 phía revised, 69 phía golden |
| Kết quả `report verification` | `FAIL:NONEQ` |

`report black box -both` chỉ liệt kê `sram_2k_macro`. Log ghi `51 undriven pins in Revised` (cảnh báo `RTL2.13`), chưa rõ nguồn gốc.

### 11 điểm Non-equivalent

Ở cả 11 điểm, phía netlist có chân D nối vào hằng số (`ZERO` hoặc `ONE`), còn RTL có MUX.

| Điểm | D trong netlist | Quan sát ở RTL |
| --- | --- | --- |
| `u_uart/tx_sh_reg[8]` | `ONE` (netlist: `.D (1'b1)`) | `uart_apb.v`: cả hai nhánh nạp (`tx_start`, `tx_bound`) đều đưa `1'b1` vào bit 8 |
| `g_spi.u_spi/gen_spi.ctrl_div_reg[15:8]` (8 điểm) | `ZERO` (netlist: `.D (1'b0)` ở bit 15) | `spi_apb.v`: nạp `ctrl_div <= {8'd0, PWDATA[15:8]}`, reset về 0 |
| `g_i2c.u_i2c/gen_i2c.state_reg[3]` | `ZERO` (netlist: `.D (1'b0)`) | `i2c_apb.v`: các trạng thái chỉ có giá trị 0 đến 6, bit 3 không bao giờ là 1 |
| `u_core/wb_cause_q_reg[4]` | `ZERO` | `rv32_core.v`: `wb_cause_q` nhận mã exception (0 đến 7 và 11, `rv32_defs.vh`) hoặc mã interrupt (3, 7, 11, `RV_INT_*`), tất cả nhỏ hơn 16 nên bit 4 luôn bằng 0 |

Với 3 trường hợp đầu, điểm chung là flop có mạch giữ giá trị nhưng giá trị nạp vào luôn là hằng số. Genus thay chân D bằng hằng số, còn RTL giữ nguyên MUX nên hai hàm D khác nhau. Bản sửa đã merge ngày 14/11 (commit `e60437a`): thu hẹp bốn thanh ghi, bỏ các bit hằng số (`tx_sh` 8 bit, `ctrl_div` 8 bit, `state` 3 bit, `wb_cause_q` 4 bit). Netlist chính thức đã tổng hợp lại trên RTL này cùng ngày (`docs/implementation/timing_results.md` mục 1 và 5). LEC trên netlist mới (LEC-02) ở cuối mục 4.

### 112 điểm Abort

- 68 điểm trong `u_core/g_md.u_muldiv`: `p_hi_q_reg[47:15]` (33 bit) và `p_lo_q_reg[48:14]` (35 bit). Đây là hai tích riêng của bộ nhân có dấu 33x17 (`p_lo`, `p_hi` trong `rv32_muldiv.v`). Các bit thấp đã được chứng minh, chỉ các bit cao Abort. Trùng với 68 Abort của lõi ở D-042 (dofile cũng đã ở `compare effort high`). Cách giải quyết duy nhất là `analyze datapath`, cần license Conformal_Ultra mà trường không có. Chức năng khối nhân chia được kiểm bằng GLS (49/49 PASS rv32ui và rv32um, D-042).
- 44 điểm trong `u_apb`: `st_reg[0]`, `psel_reg[8:0]`, `rsp_err_reg`, `rsp_rdata_reg[31:0]`, `rsp_valid_reg`.

Với `u_apb`, LEC riêng khối `apb_bridge` (mục 5) cho 0 Abort và 94/94 DFF Equivalent. Vì vậy Abort ở `soc_top` không do logic của khối mà do cone quá lớn khi so cả SoC. Chưa thử tùy chọn nào khác để giảm Abort.

### 206 điểm Unmapped

- 69 DFF ở mỗi phía, cùng một tập: các flop rìa mảng PE của accelerator. Cả hai phía đều ghi `unreachable: all paths to outputs are blocked`. Số lượng khớp với `accelerator_top.v`:

  | Flop | Vì sao không có tải | Số lượng |
  | --- | --- | --- |
  | `a_out_reg` của PE cột 3 | Đi ra `a_wire[i][4]`, không PE nào nhận | 4 hàng x 8 bit = 32 |
  | `b_out_reg` của PE hàng 3 | Đi ra `b_wire[4][j]`, không PE nào nhận | 4 cột x 8 bit = 32 |
  | `valid_out_reg` của PE cột 3 | Đi ra `v_wire[i][4]`, không ai nhận | 4 |
  | `done` của `accelerator_top` | `accel_wrapper` không dùng `core_done`, tự đếm LAT | 1 |

  RTL và netlist đều còn các flop này vì flow giữ mọi flop, kể cả flop không có tải (D-042). Đây là hệ quả của flow, không phải lỗi RTL.
- 137 DLAT chỉ có ở netlist: latch của cell clock gating (`RC_CG_HIER_INST*`, `RC_CG_DECLONE_HIER_INST*`), lý do `Gated-clock deglitching latch`. Số 137 khớp 137 ICG trong `docs/implementation/timing_results.md` (12/11). Lần LEC lõi ở D-042 cũng có 58 latch ICG unreachable. Chức năng enable đã được `-gated_clock` mô hình thành enable của flop.
- `report verification` ghi `Incomplete verification: 0`.

### LEC-02 trên netlist chính thức 14/11 (chạy 20/11)

Netlist `syn/out_soc/soc_top_netlist.v` ngày 14/11 (top `soc_top`, chu kỳ 9 ns), tổng hợp sau commit `e60437a` (sửa RTL cho các bit hằng số). Chạy `lec/run_lec_soc.sh` hai lần: `syn/out_soc_lec3` (mặc định) và `syn/out_soc_lec4` (`SEQ_FEEDBACK=1`, thêm `set flatten model -seq_constant_feedback`, đã xác nhận trong `lec.txt`). Lần 4:

| | Số điểm |
| --- | --- |
| Equivalent | 3965 (71 PO, 3886 DFF, 8 BBOX) |
| Non-equivalent | 1 (DFF) |
| Abort | 112 (đều là DFF, cùng nguyên nhân như trên) |
| Kết quả `report verification` | `FAIL:NONEQ`, `Non-standard modeling options used: 0`, `Incomplete verification: 0` |

Cả 11 điểm Non-equivalent của 12/11 đã hết. Còn 1 điểm mới là `g_spi.u_spi/gen_spi.clk_cnt_reg[15]`. Netlist nối `.D (1'b0)` (dòng 22348), RTL còn MUX. Đây là tác dụng phụ của bản sửa: `ctrl_div` giờ chỉ 8 bit nhưng `clk_cnt` vẫn 16 bit.

Kết luận: đây không phải lỗi chức năng. `clk_cnt` chỉ được gán ở 4 chỗ trong `spi_apb.v`: reset về 0 (dòng 68), nạp `{8'd0, ctrl_div}` (dòng 82, 88), và giảm 1 (dòng 115) chỉ khi `clk_cnt != 0` (nhánh `else` của dòng 87). Nên `clk_cnt <= 255` ở mọi trạng thái, bit [15:8] luôn bằng 0 và `D=1'b0` của Genus là đúng. Conformal không chứng minh được bất biến quy nạp này nên vẫn báo Non-equivalent, kể cả khi bật `-seq_constant_feedback`. Nhóm (Phát, 21/11) quyết định không sửa RTL, vì sửa phải làm lại tổng hợp, PnR, ECO, STA, LEC và GLS.

### LEC-02 lần 5: `SEQ_EFFORT=high` (25/11)

Phát thêm `SEQ_EFFORT` vào `lec/run_lec_soc.sh` (commit `53bb87e`, `set flatten model -seq_constant_effort high`). Chạy `SEQ_FEEDBACK=1 SEQ_EFFORT=high LEC_DIR=syn/out_soc_lec5`, cùng netlist 14/11 và RTL `e60437a`. Tùy chọn được Conformal nhận (kiểm tra trước bằng dofile cắt ngắn, không có `// Error`). Kết quả: 3965 Equivalent (71 PO, 3886 DFF, 8 BBOX), 1 Non-equivalent, 112 Abort, giống hệt lần 4. Điểm `clk_cnt_reg[15]` vẫn còn, chấp nhận kèm chứng minh ở trên. `report verification` ghi `FAIL:NONEQ` chỉ vì điểm này. Report ở `appendix/lec_soc/run5_seqeff/`.

### LEC-03: netlist tổng hợp ↔ netlist sau layout (20/11)

Golden là `syn/out_soc/soc_top_netlist.v` (14/11 15:55), revised là `pnr/out_soc_p9/soc_top_pnr.v` (18/11 15:31, không dùng bản `pre_eco`). Chạy `lec/run_lec_g2g.sh` (dofile mẫu `lec/soc_gate2gate.do.in`, kết quả ở `syn/out_soc_lec_g2g/`). Trước khi chạy, `DRY_RUN=1` và `CHECK=1` xác nhận: 8 macro ở mỗi phía, chỉ `sram_2k_macro` không có trong thư viện cell (bị coi là hộp đen), 0 instance FILL/DECAP/TAP, không có dòng `// Error`. Bước `compare` mất khoảng 10 giây CPU.

| | Số điểm |
| --- | --- |
| Equivalent | 4078 (71 PO, 3999 DFF, 8 BBOX) |
| Non-equivalent | 0 |
| Abort | 0 |
| Unmapped | 341: 205 phía golden (69 DFF, 136 DLAT), 136 phía revised (136 DLAT) |
| Kết quả `report verification` | `PASS`, `Incomplete verification: 0` |

Hai netlist tương đương chức năng, nên CTS, sửa hold và ECO không làm đổi logic. Điểm "Design ambiguity" là hộp đen `sram_2k_macro`, như các lần LEC khác.

- **272 điểm DLAT** là latch deglitching của ICG (`Gated-clock deglitching latch`), 136 ở mỗi phía, khớp `icg=136` của netlist 14/11.
- **69 điểm DFF chỉ ở golden** là các flop rìa PE và `done` đã nêu ở mục 4 (32 + 32 + 4 + 1), đều `unreachable: all paths to outputs are blocked`. Netlist sau layout không còn các flop này (phía revised không có điểm DFF Unmapped nào). Nguyên nhân chưa được xác nhận: có thể bước tối ưu của PnR xóa flop không có tải. Các flop này không có đường ra, nên việc mất chúng không làm đổi chức năng.

### LEC-05: netlist tổng hợp ↔ netlist layout cuối (26/11)

Golden là `syn/out_soc/soc_top_netlist.v` (14/11 15:55), revised là `pnr/out_soc_p9/trim/soc_top_pnr.v` (26/11 13:10, xuất từ `route_trim.enc` sau PD-08). Lệnh chạy:

```bash
REVISED=pnr/out_soc_p9/trim/soc_top_pnr.v LEC_DIR=syn/out_soc_lec05 bash lec/run_lec_g2g.sh
```

Trước đó chạy `DRY_RUN=1` không lỗi. `run_log.txt` xác nhận 8 macro ở mỗi phía, chỉ `sram_2k_macro` không có trong thư viện cell, 0 instance FILL/DECAP/TAP, không có dòng `// Error`.

| | Số điểm |
| --- | --- |
| Equivalent | 4078 (71 PO, 3999 DFF, 8 BBOX) |
| Non-equivalent | 0 |
| Abort | 0 |
| Unmapped | 341: 205 phía golden (69 DFF, 136 DLAT), 136 phía revised (136 DLAT) |
| Kết quả `report verification` | `PASS`, `Incomplete verification: 0` |

Số liệu giống hệt LEC-03. Netlist layout cuối tương đương netlist tổng hợp, nên PD-08 không làm đổi logic. Các điểm Unmapped cùng nguyên nhân như LEC-03. Report ở `appendix/lec_soc/g2g_lec05/`.

### V2-10 và V2-13: netlist V2-12 ↔ netlist layout `_v2_12` (10/12)

Golden là `syn/out_soc/soc_top_netlist.v` (bản chép từ `~/v2_syn/v2_12_c3_p6p667/soc_top_netlist.v`, tổng hợp ngày 09/12 trên commit đóng băng `31de447`, 6,667 ns, 1 lõi, 8 macro, 4276 flop, 142 ICG), revised là `pnr/out_soc_v2_12/soc_top_pnr.v` (xuất từ `pnr/run_soc_v2_12/DBS/route.enc.dat`, 10/12). Lệnh chạy:

```bash
GOLDEN=syn/out_soc/soc_top_netlist.v REVISED=pnr/out_soc_v2_12/soc_top_pnr.v LEC_DIR=syn/out_soc_lec_g2g_v2_12 bash lec/run_lec_g2g.sh
```

Script xác nhận 8 macro `sram_2k_macro` ở cả hai phía, chỉ `sram_2k_macro` là hộp đen, 0 instance FILL/DECAP/TAP, không có dòng `// Error`.

| | Số điểm |
| --- | --- |
| Equivalent | 4285 (71 PO, 4206 DFF, 8 BBOX) |
| Non-equivalent | 0 |
| Abort | 0 |
| Unmapped | 354: 212 phía golden (70 DFF, 142 DLAT), 142 phía revised (142 DLAT) |
| Kết quả `report verification` | `PASS`, `Incomplete verification: 0` |

Số 142 DLAT mỗi phía khớp `icg=142` của netlist V2-12. 70 DFF chỉ còn ở golden là các flop `unreachable` không có đường ra tương tự LEC-03 và LEC-05. Report ở `appendix/lec_soc/g2g_v2_12/`.

## 5. LEC riêng khối `apb_bridge` (14/11)

Chạy để kiểm tra 44 Abort của `u_apb` ở mục 4. Dùng `lec/apb_bridge_rtl2gate.do.in` (mẫu) và `lec/run_lec_apb_bridge.sh`, cùng lệnh với `lec/core_rtl2gate.do`, netlist khối `syn/out_blocks/apb_bridge/apb_bridge_netlist.v` (tổng hợp 30/10). Kết quả nằm ở `syn/out_apb_bridge_lec/reports/`.

| | Số điểm |
| --- | --- |
| Equivalent | 183 (89 PO, 94 DFF) |
| Non-equivalent | 1 (PO `penable`) |
| Abort | 0 |
| Unmapped | 5: `penable_reg` phía golden, 4 DLAT của ICG phía revised |

- **Abort:** 94/94 DFF Equivalent, 0 Abort.
- **PO `penable`:** netlist khối có 94 flop và không có `penable_reg`. Theo RTL, `penable` lên 1 khi `st` sang `ST_ACCESS` và xuống 0 khi `st` rời `ST_ACCESS` (`ST_ACCESS = 2'd2`), nên `penable` bằng `st[1]` ở mọi trạng thái đạt tới. Genus đã gộp hai flop này. Conformal chỉ so tổ hợp, không biết hai flop bằng nhau, nên báo PO `penable` khác. Đây là kết quả của việc ghép cặp, không phải lỗi chức năng. Ở LEC `soc_top` không có điểm này vì netlist SoC giữ flop.
- Netlist khối là bản 30/10, cũ hơn `rtl/bus/soc_map.vh` (commit `b3c6518`, 11/11). Số bit `psel` trong netlist là 9, khớp `SOC_APB_N = 9`. Chưa tổng hợp lại khối để đối chiếu.

## 6. Giới hạn

- Không có `analyze datapath` (cần Conformal_Ultra), nên các khối nhân chia có thể Abort. GLS kiểm tra thêm về chức năng (`make gls-core` cho lõi).
- Macro SRAM là hộp đen: LEC không kiểm tra bên trong macro.
- `MACRO_MODE=undef` che mọi module thiếu. Luôn đối chiếu `report black box -both`.
- `spi clk_cnt_reg[15]` còn báo Non-equivalent ở LEC-02 dù bit này hằng 0 (mục 4). Conformal không chứng minh được bất biến quy nạp. Thu hẹp `clk_cnt` về 8 bit sẽ loại điểm này nhưng phải tổng hợp lại, nên nhóm chấp nhận điểm này kèm chứng minh ở mục 4.
- LEC-03 chỉ kiểm tương đương giữa hai netlist, không kiểm chức năng so với RTL. Chức năng sau layout cần GLS có SDF.
- Kết quả chỉ đúng với netlist và RTL của lần chạy. RTL hoặc netlist đổi thì phải chạy lại.
- File shell sửa trên Windows có thể bị đổi ký tự xuống dòng. Nếu `bash` báo `$'\r': command not found` thì chạy `sed -i 's/\r$//' <file>`.
