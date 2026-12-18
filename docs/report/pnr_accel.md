# Chương W. Accelerator nhân ma trận và thiết kế vật lý `soc_top`

**Bản nháp phần V1 (V2-18), Phúc soạn thay Nguyên.** Chương này tả accelerator nhân ma trận (lõi systolic của Lab 2 bọc thành ngoại vi APB) và thiết kế vật lý của `soc_top` từ floorplan tới layout cuối. Mọi con số có ghi file nguồn trong repo. Số chính thức là số chạy ở trường (GPDK45, Genus 21.10, Innovus 21.19, Tempus 23.14).

Quy ước dẫn nguồn:

- "accel mục x" là `docs/spec/accel.md`, "bench" là `docs/evaluation/benchmarks.md`, "flow" là `docs/implementation/flow_guide.md`.
- "pnr mục x" là `docs/implementation/place_and_route.md`, "pd02 mục x" là `docs/design/floorplan.md`, "macro mục x" là `docs/design/sram_macro_flow.md`.
- "sta mục x" là `docs/implementation/timing_results.md`.

V1 là RTL của tag `v1-signoff`, layout cuối `route_trim` (PD-08), sign-off 100 MHz (STA-06). Phần V2 (accelerator tự cộng dồn `ACC_KEEP`, floorplan 9 macro của V2-30) không nằm trong chương này. Layout 150 MHz của V2-09 ở mục W.5.

## W.1 Tổng quan

| Phần | Nội dung | Kết quả chính |
| --- | --- | --- |
| Accelerator | Lõi Lab 2 (16 PE, nhân 8 × 8 có dấu, tích luỹ 20 bit) bọc thành ngoại vi APB ở `0x3000_0000` | 40 phép nhân ngẫu nhiên khớp mô hình vàng, nhân 16 × 16 nhanh hơn phần mềm 25,06 lần (rv32i) và 1,69 lần (rv32im) |
| Floorplan | 8 macro `sram_2k_macro` thành hai hàng, logic ở giữa, 109 chân ở hai cạnh dọc | Lõi 420 × 420,7 µm, mật độ ngoài macro 63,7% |
| PnR | `make pnr-soc` chạy `pnr/scripts/run_all.tcl` với `TOP=soc_top`, gọi `soc_floorplan.tcl` | Layout `_p9` (netlist 9 ns), sau ECO và PD-08: DRC 0, antenna 0, connectivity sạch |
| Sign-off timing | Tempus 4 view trên layout cuối, 10 ns | Setup +0,977 ns, hold +0,020 ns, chốt 100 MHz |

Người làm: Nguyên (accelerator wrapper, PnR), Phát (ECO `_p9`, netlist và STA). LEC, IR drop và Pegasus trên layout cuối ở chương Z.

## W.2 Accelerator nhân ma trận (RTL-05)

### Cấu trúc (accel mục 1, 4)

![Kiến trúc accelerator](../figures/accel_arch.svg)

*Hình W.1. Kiến trúc accelerator: vỏ APB3, wrapper và mảng systolic 4 × 4. Hình sinh từ `docs/figures/accel_arch.py`.*

| File | Vai trò |
| --- | --- |
| `rtl/accel/pe.v`, `rtl/accel/accelerator_top.v` | Lõi Lab 2: mảng 4 × 4 PE, mỗi PE nhân 8 × 8 có dấu, tích luỹ 20 bit |
| `rtl/accel/accel_wrapper.v` | Thanh ghi, bộ đệm A và B, FSM IDLE → CLR → RUN, bộ sinh lệch pha, ngắt |
| `rtl/accel/accel_apb.v` | Vỏ APB3: chỉ truy cập word, `PSLVERR` cho địa chỉ không định nghĩa và khi ghi C_BUF |

FSM có ba trạng thái:

- **IDLE:** chờ START.
- **CLR (1 chu kỳ):** phát `start` và `clear` cho lõi Lab 2, xoá tích luỹ và thanh ghi truyền.
- **RUN (LAT = 3N − 2 = 10 chu kỳ):** ở chu kỳ `t`, hàng `i` nhận `A[i][t-i]`, cột `j` nhận `B[t-j][j]`, ngoài phạm vi thì đưa 0. Hết RUN thì bật DONE.

Một phép nhân khối 4 × 4 mất 12 chu kỳ từ START tới DONE. Lõi trả một hàng kết quả mỗi lần qua `row_sel`. Wrapper lấy hàng từ `widx[3:2]` và cột từ `widx[1:0]` của địa chỉ C_BUF.

### Bản đồ thanh ghi (accel mục 2)

| Offset | Tên | Truy cập | Ý nghĩa |
| --- | --- | --- | --- |
| 0x000 | CTRL | W | bit0 START (chỉ nhận khi rảnh), bit1 IRQ_EN |
| 0x004 | STATUS | R / W1C | bit0 BUSY, bit1 DONE (ghi 1 vào bit1 để xoá) |
| 0x008 | INFO | R | `{N, DW, AW, LAT}` = `0x0408_140A` |
| 0x100–0x10C | A_BUF | RW | 16 byte ma trận A |
| 0x200–0x20C | B_BUF | RW | 16 byte ma trận B |
| 0x300–0x33C | C_BUF | R | 16 kết quả 20 bit, mở rộng dấu lên 32 bit |

- Ghi A, B hoặc CTRL khi BUSY bị bỏ qua.
- Offset không định nghĩa và mọi lệnh ghi vào C_BUF trả `PSLVERR`, nên lõi gặp access fault thay vì đọc ra 0.
- Ngắt `irq = DONE & IRQ_EN`, dạng mức, vào IRQC bit 1.

### Ghép lõi Lab 2 (accel mục 5, 25/10)

| Câu hỏi | Lõi Lab 2 | Wrapper xử lý |
| --- | --- | --- |
| Có dấu hay không dấu | Có dấu, 8 bit, tích luỹ 20 bit | `SIGNED = 1` |
| Lõi có tự lệch pha dữ liệu không | Không, dữ liệu vào thẳng biên mảng | Giữ bộ sinh lệch pha của wrapper |
| Có start, busy, done không | Có, `busy` kéo dài 10 chu kỳ sau `start` | Phát `start` cùng `clear` ở CLR, `busy` trùng 10 chu kỳ RUN |
| Kết quả ra thế nào | Một hàng qua `row_sel`, đủ sau 10 chu kỳ | `LAT = 10`, `row_sel` lấy từ địa chỉ C_BUF |

Ba chỗ đã sửa trong lõi Lab 2:

1. `pe.v` thêm chân `en`, thanh ghi truyền và tích luỹ chỉ cập nhật khi `en = 1` (`accelerator_top` nối `en = busy`). Nhờ vậy Genus gate clock được: Yosys đếm 863 trên 864 flop có enable.
2. `clr_acc` xoá cả thanh ghi truyền, vì khi `en = 0` chúng giữ giá trị của lần chạy trước.
3. Thêm `` `timescale `` cho khớp các file khác (Verilator báo TIMESCALEMOD).

### Kiểm chứng (accel mục 6)

| Lệnh | Kết quả |
| --- | --- |
| `make lint-accel` | 0 warning |
| `make sim-accel` | 40 phép nhân 4 × 4 ngẫu nhiên và ca biên khớp mô hình vàng |
| `make sim-accel-apb` | 10 phép nhân qua APB và 4 kiểm tra `PSLVERR` đúng |
| `make fw-soc` | Bài `soc` (nhân ma trận qua APB trong toàn SoC) PASS, `fw-soc` 126/126 ngày 25/10 |

### Kiểm chứng bằng UVM (16/12)

Ngoài các testbench trên, khối `accel_apb` được kiểm bằng một môi trường UVM 1.1d, chạy trên QuestaSim 10.2c với RTL đã đóng băng. Môi trường gồm driver và monitor APB3, scoreboard viết theo đặc tả `docs/spec/accel.md`, ba covergroup và hai assertion về giao thức APB. Mã nguồn ở `tb/uvm_accel/`, chạy lại bằng `bash tb/uvm_accel/run.sh`.

| Test | Nội dung | Số kết quả đối chiếu | Kết quả |
| --- | --- | ---: | --- |
| `accel_random_test` | 2 000 phép nhân 4 × 4, ma trận ngẫu nhiên | 32 000 | PASS |
| `accel_corner_test` | Tổ hợp -128, -1, 0, 1, 127 và ma trận đơn vị, 26 phép nhân | 416 | PASS |
| `accel_acc_irq_test` | Cộng dồn tới 7 lần với `ACC_KEEP`, ngắt, ghi khi đang BUSY, 795 lần START | 12 720 | PASS |
| `accel_error_test` | Đọc mọi word trong cửa sổ 4 KB, ghi vào vùng kết quả, kiểm `PSLVERR` theo đặc tả | | FAIL: 168 địa chỉ |

Coverage gộp của bốn test: functional coverage 98,8%, cả hai assertion được kích hoạt và không vi phạm, code coverage của `rtl/accel/` 89,2%. Riêng `pe.v` đạt 100% statement và branch, `accel_wrapper.v` đạt 98,2% statement và đủ 3 trạng thái FSM.

`accel_error_test` phát hiện một điểm lệch giữa đặc tả và RTL. Đặc tả yêu cầu mọi offset không định nghĩa trả `PSLVERR`, nhưng `accel_apb` chỉ chặn `0x00C-0x0FC` và các offset từ `0x400`. Ba khoảng `0x110-0x1FC`, `0x210-0x2FC` và `0x340-0x3FC` (168 word) không báo lỗi. Điểm lệch không ảnh hưởng tới kết quả tính và firmware của nhóm không truy cập các offset này. Do RTL đã đóng băng và layout đã thực hiện trên RTL này, nhóm ghi nhận là giới hạn đã biết và sẽ sửa ở phiên bản sau.

Ngày 18/12 nhóm chạy thêm 5 test biên trên cùng RTL (`appendix/experiments/accel_pslverr/uvm_edge/`): 4 test PASS, riêng test truy cập địa chỉ không định nghĩa FAIL ở đúng 168 lệnh đọc trên và 120 lệnh ghi (`0x110-0x1FC` và `0x210-0x2FC`, vì `0x340-0x3FC` đã báo lỗi khi ghi).

### Flow Cadence riêng cho accelerator (flow mục 2 đến 5)

`make synth-accel`, `lec-accel`, `gls-accel`, `pnr-accel` chạy đủ flow trên `accel_wrapper` để thử flow trước khi làm `soc_top`. Lần 21/10 dùng lõi accelerator cũ, lần 29/10 chạy lại với lõi Lab 2.

| Bước | 21/10 (lõi cũ) | 29/10 (lõi Lab 2) |
| --- | --- | --- |
| Genus, 20 ns, có clock gating | 14 665,4 µm², 4 720 cell, slack +9,203 ns | 15 304,2 µm², 4 896 cell, slack +9,184 ns |
| Genus, không clock gating | 15 512,2 µm², 5 176 cell | Không chạy |
| Công suất Genus (activity mặc định) | 0,110 mW (có CG), 0,237 mW (không CG) | 0,093 mW (có CG) |
| LEC (`lec/accel_rtl2gate.do`) | PASS, 812 điểm Equivalent (34 PO, 778 DFF) | Không còn file kết quả |
| GLS không SDF | `tb_accel_wrapper` PASS | Không còn file kết quả |
| Innovus setup, hold sau route | +7,68 ns, +0,005 ns | +8,067 ns, +0,002 ns, 0 đường vi phạm |
| Skew sau CTS (góc slow) | 113 ps | 101 ps, 99,5% điểm cuối trong cửa sổ, mục tiêu 80 ps |
| DRC, antenna, connectivity | 0 lỗi | 0 lỗi |
| Công suất Innovus | | 0,205 mW |

Nguồn: lần 21/10 ở `appendix/synth_accel/` và `appendix/pnr_accel/` (flow mục 5). Lần 29/10 đọc trên server ngày 08/12 từ `syn/out_accel/reports/` và `pnr/out_accel/reports/` của clone chung, chưa chép vào `appendix/`.

- Clock gating giảm công suất Genus của khối 54% ở lần 21/10 (0,237 xuống 0,110 mW).
- Skew vượt mục tiêu ở cả hai lần. Lần 21/10 là do 4 flop điều khiển không qua clock gating, còn các flop của PE đi qua ICG nên cây clock lệch. README ghi "skew ≤ 80 ps" cho lần 29/10, nhưng report CTS ghi 0,101 ns.
- Trong `soc_top`, khối `accel_apb` tổng hợp riêng ngày 29/10 là 15 283,3 µm², 792 flop, 14 ICG, slack +9,209 ns ở 20 ns (sta mục 3). 792 flop khớp 792 điểm cuối của cây clock ở lần PnR 29/10.

### Speedup trên `soc_top` (bench, EVA-01)

Bài toán `fw/bench/accel_bench.c`: C = A × B với A, B là ma trận 16 × 16 int8 có dấu, C là int32. Bản accelerator chia thành khối 4 × 4, mỗi khối C cộng dồn 4 phép nhân khối (64 phép nhân khối). Kết quả hai bản accelerator giống hệt bản phần mềm (checksum `52119321`), bản irq nhận đúng 64 ngắt.

| Cấu hình | sw | poll | irq | Speedup poll | Speedup irq |
| --- | ---: | ---: | ---: | ---: | ---: |
| rv32i | 577 522 | 23 046 | 25 471 | 25,06× | 22,67× |
| rv32im | 39 039 | 23 100 | 25 458 | 1,69× | 1,53× |

Chu kỳ của một phép nhân khối (poll):

| Bước | Chu kỳ |
| --- | ---: |
| Nạp A và B (8 lệnh đọc DMEM, 8 lệnh ghi APB) | 41 |
| START tới DONE (tính 12, còn lại là ghi START và đọc STATUS) | 24 |
| Đọc 16 word C qua APB và cộng dồn | 164 |
| Xoá DONE | 6 |
| Tổng | 235 |

Nhận xét:

- Accelerator chỉ tính 12 trên 235 chu kỳ mỗi khối. Khoảng 95% là chuyển dữ liệu qua APB, riêng đọc C chiếm 70%.
- Với rv32i, phần mềm gọi hàm nhân mềm (khoảng 140 chu kỳ mỗi phép nhân và cộng), nên accelerator nhanh hơn 25 lần dù tốn phí APB.
- Với rv32im, lệnh MUL đưa phần mềm xuống khoảng 9,5 chu kỳ mỗi phép nhân và cộng, nên accelerator chỉ nhanh hơn 1,69 lần. Bỏ hết phí APB thì giới hạn trên khoảng 51 lần.
- Bản irq chậm hơn poll khoảng 37 chu kỳ mỗi khối (vào trap, handler, `mret`, thức dậy sau WFI), đổi lại lõi ngủ trong lúc chờ.

Phí APB này là lý do V2 thêm chế độ tự cộng dồn `ACC_KEEP` (accel mục 3, `docs/evaluation/accelerator_energy.md`), không thuộc chương này.

## W.3 Floorplan (PD-02)

### Kích thước lõi (pd02 mục 1, 2)

Diện tích cell chuẩn ước lượng bằng `pnr/scripts/estimate_die.py` (mật độ 70%, macro 80 × 100 µm, halo 5 µm, chừa 15 µm cho power ring). Lõi được nới dần khi thêm khối:

| Ngày | Cell chuẩn ước lượng | Lõi | Lý do |
| --- | --- | --- | --- |
| 31/10 | 53 408 µm² (Genus, giữ flop cho LEC) | 394 × 395 µm | |
| 07/11 | 55 700 µm² | 397 × 400 µm | Thêm SPI, PWM |
| 07/11 | 58 000 µm² | 402 × 404 µm | Bật DMA |
| 10/11 | 59 400 µm² | 405 × 405 µm | Thêm I2C, trọng tài 2 master |
| 18/11 | 71 800 µm² (sau PnR) | **420 × 420,7 µm** | Chọn theo PD-07 (mục W.5) |

Lần PnR thử ngày 29/10 dùng lõi 524 × 523 µm vì nhập tổng có cả macro vào `--std-area`, nên macro bị tính hai lần và lõi to gấp 1,76 lần cần thiết.

### Đặt macro (pd02 mục 3, macro mục 3.5)

![Floorplan soc_top](../figures/floorplan.svg)

*Hình W.2. Floorplan `soc_top` vẽ đúng tỉ lệ: IMEM ở hàng trên (hướng MX), DMEM ở hàng dưới (hướng R0), cell chuẩn ở giữa, chân ở hai cạnh dọc. Toạ độ theo `appendix/pnr_soc_v2_12/pd_checks.rpt`. Hình sinh từ `docs/figures/floorplan.py`.*

- 8 macro `sram_2k_macro` (1024 × 32 bit, 80 × 100 µm): IMEM 16 KB ở hàng trên, DMEM 16 KB ở hàng dưới, cố định trước placement.
- Chân tín hiệu của macro quay vào dải logic. `soc_floorplan.tcl` đọc LEF để biết chân nằm ở cạnh nào, rồi tự chọn `R0` hoặc `MX` cho từng hàng.
- Halo 5 µm (`addHaloToBlock`), khe giữa hai macro 10 µm, hàng cell chuẩn dưới macro bị cắt (`cutRow`).

### Pin và nguồn (pd02 mục 4, 5)

| Cạnh | Chân | Số chân |
| --- | --- | --- |
| Trái | `clk`, `rst_n`, UART, SPI, PWM, I2C, `gpio_i[31:0]` | 45 |
| Phải | `gpio_o[31:0]`, `gpio_oe[31:0]` | 64 |

Cạnh trên và dưới không đặt chân vì đã có macro. Lưới nguồn gồm ring lõi Metal7/Metal8, stripe Metal7 ngang và Metal8 dọc cách nhau 30 µm, ring quanh từng macro và `sroute -connect {blockPin}` nối chân nguồn của macro.

### Macro không có GDS và chỉ có một corner (macro mục 1, 3.7, 6)

- Macro chỉ có LEF, `.lib` và `.v`. Thầy xác nhận ngày 22/10 là không cần GDS và CDL, nên GDS cuối để trống vùng macro.
- `.lib` của macro chỉ có corner typical, bảng timing là hằng số. Cả view setup và hold dùng chung file này, nên đường qua macro hơi lạc quan ở corner slow.
- `CLK` tới `Q` là 1,20 ns. Setup `CEN`, `WEN` 0,40 ns, hold 0,20 ns ở mọi chân vào. Hold 0,20 ns là nguồn của hơn một nghìn đường hold vi phạm trước CTS (mục W.4).

## W.4 Flow PnR (`run_all.tcl`)

`make pnr-soc TAG=<tag> CORE_W=<w> CORE_H=<h>` chạy Innovus trong `pnr/run_soc<tag>/`, kết quả ở `pnr/out_soc<tag>/`. Các bước chính: `init_design`, floorplan và power plan (`soc_floorplan.tcl`), `place_opt_design`, CTS (`ccopt_design`, mục tiêu skew 80 ps), sửa hold sau CTS, route, sửa hold và DRC sau route, kiểm DRC, connectivity, antenna, xuất netlist, SPEF, SDF, GDS.

Các vấn đề đã gặp khi dựng flow (pnr mục 1):

| Vấn đề | Cách sửa |
| --- | --- |
| GDS, SPEF, netlist sau PnR bị đưa lên repo công khai (29/10) | Xoá khỏi lịch sử bằng `git filter-repo`, `.gitignore` chặn mọi file dựng từ PDK (pnr mục 2) |
| `run_all.tcl` chưa gọi `soc_floorplan.tcl`, Innovus tự đặt macro | `make pnr-soc` đặt `TOP=soc_top` và gọi floorplan. `make pnr-accel` vẫn dùng `TOP=accel_wrapper` |
| 1 220 cell `CLKBUFX2` làm buffer dữ liệu | Cấm `CLKBUFX2` ngay sau `init_design` và trong `DONT_USE_CELLS` của Genus. `BUFX2` là cell cao gấp đôi, cấm từ đầu |
| Hold trước CTS: 1 081 đường vi phạm, xấu nhất −0,147 ns ở chân `CEN` của macro IMEM | Sửa hold sau CTS và sau route với `holdTargetSlack 0.020` |
| `slack_summary.txt` ghi `n/a` cho hold và removal (TCLCMD-1045) | Chuyển `setAnalysisMode -checkType hold` khi đo hold và removal |

## W.5 Kết quả PnR

### Lần đầu trên netlist đầy đủ (PD-04, 12/11, pnr mục 4)

Netlist `eced27a` (DMA, SPI, PWM, I2C), 20 ns, lõi 405 × 405,3 µm.

| Mục | Kết quả |
| --- | --- |
| Cell chuẩn | 68 227 µm², mật độ 68,1% ngoài macro (tăng 16% so với sau tổng hợp do CTS và sửa hold) |
| Setup, hold | Innovus −0,024 ns (1 đường), Tempus +0,007 ns. Hold +0,019 ns sau route |
| CTS | Skew 0,115 ns (mục tiêu 0,080 ns) |
| DRC, antenna | Sạch |
| Connectivity | 12 đoạn dây VDD Metal7 dài 0 ở mép vành macro (IMPVFC-94) |

### Chọn cỡ lõi (PD-07, pnr mục 5, 7)

Thử ba cỡ lõi trên netlist chính thức (9 ns), số từ flow tự chạy, trước ECO:

| Mục | `_p9_412` | `_p9` | `_p9_430` |
| --- | --- | --- | --- |
| Lõi (µm) | 412 × 413,8 | 420 × 420,7 | 430 × 429,2 |
| Mật độ ngoài macro | 67,1% | 63,7% | 59,5% |
| Setup sau route (ns) | −0,062 | −0,043 | −0,039 |
| Hold (ns) | +0,020 | +0,020 | +0,019 |
| DRC trước và sau tự sửa | 2, còn 0 | 5, còn 1 | 7, còn 0 |

Setup chỉ tốt lên 23 ps từ 412 tới 430 µm. Cỡ 420 µm được chọn từ bản thử 13/11 trên netlist cũ, nơi setup nhảy mạnh nhất (từ +0,016 lên +0,165 ns ở 20 ns). Nhóm giữ `_p9` vì bản này đã có ECO, sign-off Tempus, LEC, GLS và công suất.

### Layout chính thức `_p9` và ECO (18/11, pnr mục 6)

Netlist STA-04 (RTL `e60437a`, Genus 9 ns), `make pnr-soc TAG=_p9 CORE_W=420.0 CORE_H=420.7`. Nguyên chạy PnR, Phát làm ECO.

| Mục | Trước ECO | Sau ECO |
| --- | --- | --- |
| Cell chuẩn | 71 800 µm², 0 `BUFX2`, 0 `CLKBUFX2` | |
| Setup Innovus (9 ns) | −0,043 ns | −0,047 ns |
| Hold | +0,020 ns | +0,020 ns |
| DRC | 1 lỗi Metal1 `ParallelRunLength` | 0 |
| `max_tran` | 1 net, −0,025 ns | 0 |
| Skew sau CTS | 0,112 ns | |
| Công suất Innovus (activity mặc định) | 3,235 mW | |

Các bước ECO (script ở `appendix/pnr_soc_p9/eco/scripts/`):

1. Khôi phục `route_drcfix.enc`, gỡ filler, `optDesign -postRoute -drv` cho `max_tran`.
2. `editDelete -net n_9957` rồi `ecoRoute` để sửa lỗi DRC còn lại.
3. Chèn lại filler, kiểm DRC, connectivity, antenna, timing.
4. Xuất lại netlist, SPEF, SDF, GDS. Bản trước ECO giữ ở `pre_eco/`.

Setup Innovus âm ở 9 ns, nhưng chu kỳ sign-off là 10 ns: Tempus 4 view trên layout cuối cho setup +0,977 ns, hold +0,020 ns, recovery +7,434 ns, removal +0,023 ns (sta mục 6).

### Kiểm cuối và GDS (PD-08, 26/11, pnr mục 8)

| Mục | Kết quả |
| --- | --- |
| Chỗ hở `VSS` | 1 đoạn stripe Metal7 nổi, xoá bằng `editDelete` |
| Dây thừa `VSS` | 15 đoạn Metal7 và 1 đoạn Metal8 dài 0, cắt bằng `editTrim` |
| Kiểm cuối trên `route_trim.enc` | Connectivity sạch, DRC 0, antenna 0 |
| Skew | Góc slow 0,131 ns (không đạt mục tiêu 0,080 ns), góc fast 0,050 ns |
| GDS | `soc_top_final.gds`, Metal1 đến Metal9, đã ghép `gsclib045.gds`, chỉ thiếu macro |

- Các lệnh sửa chỉ chạy trên net `VSS` (`pnr/scripts/pd08_vss_fix.tcl`). Netlist sau PD-08 giống bản sau ECO, SPEF chỉ đổi tổng điện dung ở 2 trên 27 329 net.
- GDS xuất trước 26/11 thiếu Metal7 trở lên vì dùng `streamOut.map` của thư mục Lab. `config.tcl` đã trỏ sang map của PDK GPDK045 v6.0.
- Skew vượt mục tiêu 51 ps, nhưng setup và hold vẫn đạt ở 10 ns, nên nhóm giữ nguyên cây clock.

### Layout 150 MHz của V2-09 (02 đến 05/12, pnr mục 9)

Netlist lõi 3 tầng ở 6,667 ns (150 MHz), lõi 420 × 420,7 µm, `SKEW=0,050`, theo commit `3978e11` (TOP_LAYER 9, cell TIE).

- Lần đầu 02/12: `max_fanout` 0 (V1 134), `max_cap` 0, DRC Innovus 0, hold dương, skew 115 ps. Setup Tempus 4 view -0,038 ns. Còn 4 net vượt `max_tran`. Ở 5,5 ns lõi 420 và 450 µm không hội tụ.
- Pegasus báo lỗi luật `VIAk.X.3_VIAk.X.4` (chồng via Metal1 đến Metal6 phải có từ 2 lỗ ở mọi tầng). Innovus không báo vì tech LEF không có luật này. Các lỗi nằm ở vùng cell chuẩn, tầng dưới cùng là via đơn M2_M1.

| Layout | Cấu hình | DRC `VIAk` | Antenna | LVS |
| --- | --- | ---: | ---: | --- |
| V1 `route_trim` | 100 MHz | 32 | 23 | MATCH |
| V2-09 02/12 `route_drcfix` | trước `3978e11` | 50 | 396 | MATCH |
| `route_viaopt` | `-viaOpt` sau route | 55 | 396 | MATCH |
| `_ctrl` | không option via | **40** | 49 | MATCH |
| `_via_high` | `VIA_EFFORT=high` | 108 | 49 | MATCH |
| `_via_res` | `VIA_EFFORT` và `VIA_RESERVE` | 130 | 49 | MATCH |

- Cả ba lần PnR đầy đủ chạy cùng netlist 02/12 và cùng thông số, chỉ khác option via. Mỗi cấu hình chạy một lần.
- Option via làm lỗi tăng, nên layout chọn là `_ctrl`. Antenna giảm từ 396 xuống 49 nhờ cell TIE.
- Tempus 4 view trên `_ctrl`: theo `soc.sdc` setup -0,053 ns (khoảng 149 MHz), hold +0,013 ns. Chỉ có jitter thì setup +0,047 ns. Sign-off chính theo `soc.sdc` (sta mục 10.3).
- Phúc: LEC g2g PASS (4078 Equivalent, 0 Non-eq), IR tĩnh 1,30 và 3,41 mV, IR động 11,0 và 14,8 mV, 0 vi phạm.
- Netlist của `_ctrl` là bản 02/12, chưa phải netlist RTL freeze (`31de447`).
- Layout V2 cuối `_v2_12` (V2-13, 10/12, netlist V2-12 đóng băng `31de447`, cùng cấu hình `_ctrl`): cell chuẩn 82 852 µm², Tempus theo `soc.sdc` setup -0,112 ns ở 6,667 ns (ước tính 147,5 MHz), chỉ jitter -0,012 ns, sign-off ở 6,8 ns (147 MHz) với setup +0,021 và hold +0,011 ns, Pegasus DRC 57 lỗi VIAk và antenna 27, LVS MATCH, LEC g2g PASS, IR tĩnh 1,47 và 3,01 mV, IR động 17,9 và 20,4 mV, skew 100 ps, `max_tran` 5 net (pnr mục 10).
- ECO 14/12 (`v212eco`) sửa 5 net `max_tran` bằng cách nâng driver từ X1 lên X2, đưa `max_tran` về 0. DRC `VIAk` 57 và antenna 27 của Pegasus không đổi (`docs/evaluation/ppa_results.md` mục 10).
- Layout nộp cuối `s63eco3` (17/12): tổng hợp lại ở 6,3 ns rồi PnR và ECO. Sign-off 150 MHz (6,667 ns), setup +0,022 và hold +0,019 ns, cell chuẩn 87 000,7 µm², Pegasus DRC 0 và antenna 0, LVS MATCH, GLS 150 MHz 82/82 ở cả hai góc max và min. Số chi tiết ở mục Y.14.6 của chương SoC.

## W.6 Các quyết định chính

| # | Quyết định | Lý do | Phương án đã loại |
| --- | --- | --- | --- |
| 1 | Giữ bộ sinh lệch pha trong wrapper, không sửa lõi Lab 2 | Lõi Lab 2 nhận dữ liệu thẳng biên mảng, sửa ít nhất trong lõi | Tài liệu không ghi phương án khác |
| 2 | Thêm chân `en` cho PE | Cho Genus gate clock theo `busy`, công suất giảm 54% ở mức khối | PE không có enable (`CG=0`, lần 21/10) |
| 3 | Hai hàng macro ở cạnh trên và dưới, logic ở giữa | Chân macro quay vào logic, hai cạnh dọc đủ chỗ cho 109 chân | Để Innovus tự đặt macro (lần PnR 29/10) |
| 4 | Lõi 420 × 420,7 µm | Setup sau route tốt nhất trong bản thử 13/11, mật độ 63,7% | 405, 412, 430 µm (PD-07) |
| 5 | Cấm `CLKBUFX2`, `BUFX2` ở cả Genus và Innovus | `BUFX2` cao gấp đôi, `CLKBUFX2` bị dùng làm buffer dữ liệu | |
| 6 | Giữ cây clock skew 0,131 ns | Setup và hold vẫn đạt ở 10 ns | Chạy lại CTS chặt hơn |


## W.7 Giới hạn đã biết

- `accel_apb` không trả `PSLVERR` khi đọc `0x110-0x1FC`, `0x210-0x2FC`, `0x340-0x3FC` (168 word) và khi ghi `0x110-0x1FC`, `0x210-0x2FC` (120 word), lệch với đặc tả. Phát hiện bằng UVM (mục W.2).
- Report flow accelerator lần 29/10 (lõi Lab 2) chưa chép vào `appendix/`, LEC và GLS của lần này không còn file kết quả. Skew cây clock của khối 0,101 ns, vượt mục tiêu 0,080 ns.
- Accelerator tốn 95% thời gian cho chuyển dữ liệu qua APB, nên speedup với rv32im chỉ 1,69 lần.
- Skew cây clock ở layout cuối 0,131 ns, vượt mục tiêu 0,080 ns.
- `.lib` của macro chỉ có corner typical, timing qua macro hơi lạc quan ở corner slow.
- 134 net vượt `set_max_fanout 32` ở `_p9` (giữ ràng buộc để Genus buffer mạng reset). V2-09 đã đưa số này về 0.
- Còn 40 lỗi Pegasus luật `VIAk.X.3_VIAk.X.4` ở layout V2-09 `_ctrl` (V1 có 32). Hai option via đã thử đều làm xấu thêm.
- GDS không có hình học bên trong macro, theo xác nhận của thầy ngày 22/10.
- Công suất Innovus 3,235 mW dùng activity mặc định. Công suất theo testcase ở `docs/implementation/power_results.md`.
