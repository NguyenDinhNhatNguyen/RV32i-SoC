# SRAM macro qua từng bước flow

Thầy nhắc xem kỹ cách làm với macro. Tài liệu này gom những gì đã biết về `sram_2k_macro`, việc phải làm với macro ở từng tool, và những điểm còn phải kiểm tra hoặc hỏi thầy. Chủ: Nguyên (PD), Phát (RTL-08 wrapper SRAM, STA).

## 1. Đã biết (HT-01, 21/10)

| Thông số | Giá trị |
| --- | --- |
| Tên | `sram_2k_macro` |
| Tổ chức | 1024 word × 32 bit = 4 KB, 1 cổng đọc/ghi |
| Kích thước | 80 × 100 µm |
| Chân | `CLK`, `CEN` (tích cực thấp), `WEN` (tích cực thấp), `A[9:0]`, `D[31:0]`, `Q[31:0]` |
| Ghi theo byte | Không có |
| File trên server | `~/PDK_GPDK45/lef/sram_2k_macro.lef`, `lib/sram_2k_macro.lib`, `lib/sram_2k_macro.v` |
| Không có | GDS, file CDL/SPICE. Thầy xác nhận ngày 22/10 là không cần (mục 3.7) |
| Corner của `.lib` | Chỉ có 1 file, corner typical (1,0 V, 25 °C), không có bản fast hay slow (đọc trên server 29/10) |

## 2. Kiểm tra trên server (đã hoàn thành 30/10)

Đã chạy `scripts/macro_info.sh` trên server ngày 29/10 và 30/10, output ở `appendix/macro_check/`. Hướng macro do `pnr/scripts/soc_floorplan.tcl` tự đọc từ LEF (31/10), log Innovus in lớp chân VDD/VSS.

## 3. Macro ở từng bước

### 3.1 RTL và mô phỏng (RTL-08)

- Wrapper SRAM chuyển giao diện bus (`docs/spec/core.md` mục 5.1) sang chân macro: đảo `CEN`, `WEN` (tích cực thấp), cắt địa chỉ word `A[9:0]`.
- Không có ghi theo byte: `SB`, `SH` phải đọc, sửa, ghi (spec SoC mục 7.3).
- Nhiều macro cho một vùng (ví dụ 16 KB = 4 macro): bit địa chỉ cao chọn macro, chỉ macro được chọn có `CEN=0`. Mux chọn `Q` phải dùng bit chọn **đã chốt ở chu kỳ trước**, vì `Q` ra ở chu kỳ sau.
- `tb/models/sram_2k_macro.v` là model ở nhà có **đúng tên và chân** của macro thật, dùng cho `tb_core_bus`, `tb_soc`, `tb_boot` và unit test bộ nhớ. Trên server thay bằng model thật. `tb/models/sram_1rw_model.v` (sâu 4096, `ce`/`we` tích cực cao, có byte enable) chỉ dùng cho `tb_core`.

### 3.2 Genus

- Đọc `.lib` của macro cùng thư viện cell: `read_libs {slow_vdd1v0_basiccells.lib sram_2k_macro.lib}`. Macro là hộp đen có timing, Genus không tổng hợp bên trong.
- `check_design -unresolved` phải 0. Nếu báo unresolved `sram_2k_macro` là quên đọc `.lib` của macro.
- Đường găng dự kiến đi từ `CLK→Q` của SRAM (`docs/spec/core.md` mục 4.5). Kiểm tra `report_timing` có path bắt đầu từ chân `Q` của macro.

### 3.3 LEC

- Macro là hộp đen ở cả golden và revised. Đọc `.lib` của macro (hoặc khai báo `add black box`) để Conformal không cố so bên trong.
- Kiểm tra chân của hộp đen được nối giống nhau ở hai phía.

### 3.4 GLS

- Chỉ chạy trên server: dịch netlist cùng `sram_2k_macro.v` thật và thư viện cell `.v`.

### 3.5 Innovus

- Thứ tự LEF: tech LEF, LEF cell, rồi LEF macro (biến `SRAM_LEF` trong `pnr/scripts/config.tcl`).
- Đặt macro **trước** placement và cố định: `placeInstance <inst> x y <hướng> -fixed`.
  - Sát biên core hoặc góc, chân quay vào giữa, nơi có logic.
  - Giữa hai macro chừa khe đủ rộng để đi dây, hoặc ghép sát hẳn. Khe hẹp gây nghẽn dây.
- Halo quanh macro để cell không đặt sát chân: `addHaloToBlock 5 5 5 5 <inst>` (`estimate_die.py` đã tính 5 µm).
- Hàng cell chuẩn bị cắt dưới macro (kiểm tra bằng `checkPlace` và xem floorplan).
- Nguồn: nối chân VDD/VSS của macro bằng `sroute -connect {blockPin}`. Nếu chân nguồn của macro ở lớp thấp hoặc là ring riêng, thêm ring quanh macro: `addRing -type block_rings`.
- Đi dây: dây tín hiệu chỉ qua macro ở các lớp không bị OBS.

### 3.6 STA

- Dùng `.lib` của macro cho cả setup và hold. File này chỉ có corner typical (mục 1), nên cả hai view dùng chung file đó và report ghi rõ đường qua macro hơi lạc quan (`docs/implementation/timing_results.md` mục 1).

### 3.7 Kiểm tra cuối và xuất file

- Thầy xác nhận ngày 22/10: đồ án không đi tới sản xuất, chỉ cần đủ flow PD như bình thường. Không cần GDS và CDL của macro.
- Kiểm tra cuối làm trong Innovus như PD-01: `verify_drc`, `verifyConnectivity`, `verifyProcessAntenna`, timing sau route. Macro được kiểm theo LEF (chân, OBS), không cần hình học bên trong.
- `streamOut` vẫn chạy được, GDS chỉ có phần do Innovus vẽ, vùng macro để trống. Ghi rõ điều này trong report.

## 4. Hỏi thầy

Đã trả lời (22/10): không cần GDS và CDL của macro, chỉ cần đủ flow PD.

Còn hỏi:

1. Macro chỉ có `.lib` corner typical (đã kiểm 29/10). Hold cho đường qua macro tính thế nào, có bản slow và fast không?
2. Tên "2k" là 2 KB hay 2K word? File `.v` cho thấy 1024 word × 32 bit = 4 KB.
3. Được dùng bao nhiêu macro trong một thiết kế (spec SoC mục 7.2 đề xuất 8 macro cho 32 KB)?

## 5. Thử trước trên một khối nhỏ

Genus cho `sram_wrap` với 1 macro đã chạy 29/10 (`make synth-block B=sram_wrap1`, `docs/implementation/timing_results.md` mục 3). Không chạy LEC, Innovus riêng cho 1 macro vì cả `soc_top` với 8 macro đã qua PnR từ 12/11 (`docs/implementation/place_and_route.md`).

## 6. Ràng buộc thời gian của macro với tần số (V2, 02/12)

Số lấy từ `sram_2k_macro.lib` trên server (`~/PDK_GPDK45/lib/`, chỉ corner typical, đọc ngày 02/12). Bảng trong file là hằng số, không phụ thuộc slew hay tải, nên mọi đường qua macro lạc quan hơn thực tế ở corner slow.

| Thông số | Giá trị |
| --- | --- |
| Thời gian truy cập `CLK` đến `Q` | 1,20 ns |
| Setup trước sườn clock | `CEN`, `WEN` 0,40 ns, `A` 0,35 ns, `D` 0,30 ns |
| Hold sau sườn clock | 0,20 ns, mọi chân vào |
| Độ rộng xung tối thiểu | 0,45 ns (file ghi chú "Fmax khoảng 1 GHz") |

Macro tự nó không giới hạn tần số, vì chu kỳ tối thiểu theo độ rộng xung chỉ 0,9 ns. Nó chiếm một phần cố định của chu kỳ: `Q` chiếm 1,20 ns, tức 18% ở 150 MHz, 24% ở 200 MHz và 30% ở 250 MHz.

### Vì sao lõi 3 tầng trượt ở 4,5 ns

Đường găng ở 4,5 ns là từ macro IMEM, qua ALU và so sánh nhánh, tới chân `CEN` của chính macro IMEM (`docs/implementation/timing_results.md` mục 4, WNS -0,208 ns). Tổng thời gian là 1,20 ns (`Q`) cộng logic ở giữa cộng 0,40 ns (setup `CEN`). Chu kỳ tối thiểu khoảng 4,7 ns, tức khoảng 212 MHz, logic ở giữa khoảng 3,1 ns. Số này tính thô, bỏ qua skew và độ dài dây. Địa chỉ IMEM của lõi 3 tầng phụ thuộc tổ hợp vào kết quả nhánh, nên macro đứng ở cả hai đầu của một đường dài.

### Cách lõi 5 tầng tránh đường này

`rv32_core5` không có đường tổ hợp từ redirect vào chân IMEM (hợp đồng H1, `spec/core5.md` mục 3). Lệnh từ `Q` của macro vào thẳng flop ID, địa chỉ phát từ flop `if_pc_q`. Đường qua macro còn `Q` cộng setup của flop, và flop cộng setup của macro, đều ngắn. Đường găng chuyển vào trong lõi (ALU, forward, bộ nhân), và tổng hợp mới cho biết tần số thật.

### Hạn chế của số liệu

- Macro chỉ có một corner typical, nên không có số slow và fast cho đường qua macro.
- Hold 0,20 ns ở mọi chân vào macro là nguồn của hơn một nghìn đường hold vi phạm trước CTS ở V1 (`docs/implementation/place_and_route.md` mục 1). Skew cây clock (131 ps ở layout cuối) trừ trực tiếp vào các biên 0,30 đến 0,40 ns này.
- Macro thứ chín của lõi thứ hai (`u_core1_imem`) dùng cùng macro, không thêm ràng buộc mới (`spec/v2_map.md` mục 6).
