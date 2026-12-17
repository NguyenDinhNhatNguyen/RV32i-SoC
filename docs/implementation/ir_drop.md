# IR drop tĩnh của `soc_top` (Voltus/Innovus, Lab 06 mục 3.2)

Tài liệu này mô tả cách chạy phân tích IR drop tĩnh trên layout của `soc_top`, kết quả ngày 20/11 (số chính xác đọc ngày 25/11) và các giới hạn. Đây là phần dựng flow (LEC-04) và số liệu đầu tiên. Sign-off trên layout cuối (LEC-06) ở mục 7.

## 1. Đối tượng và điều kiện

| Mục | Giá trị |
| --- | --- |
| Database | `pnr/run_soc_p9/DBS/route_eco.enc.dat` (layout chính thức, bản `_p9`) |
| Công cụ | Innovus 21.19 (batch), Voltus rail analysis (`voltus_rail` 21.19) |
| Phương pháp | `era_static`, accuracy `xd`, view `av_setup` |
| VDD của view | 0,9 V (báo cáo công suất ghi `Rail VDD Voltage 0.9`, thư viện `slow_vdd1v0`) |
| Die | 450 x 450,68 um, 8 macro |
| Nguồn cấp | 12 pad giả định trên vòng ring VDD (xem mục 4) |
| Hoạt độ | A = 0,1, B = 0,5 (`set_default_switching_activity -input_activity`, chu kỳ 10 ns) |

## 2. Cách chạy

Script nằm ở `power/`: `ir_static.tcl` (Tcl cho Innovus) và `run_ir.sh` (chạy và tóm tắt). Chỉ đọc database, ghi kết quả vào `power/run_ir_act<hoạt độ>/` (đã bị `.gitignore`).

```bash
cd ~/RV32i-SoC
IR_DB=pnr/run_soc_p9/DBS/route_eco.enc.dat \
IR_TECH=/home/eda/library/cadence/gpdk045_v_6_0/qrc/typical/qrcTechFile \
nohup bash power/run_ir.sh > ~/ir_a.txt 2>&1 &            # kịch bản A (hoạt độ 0,1)

IR_ACT=0.5 IR_DB=... IR_TECH=... nohup bash power/run_ir.sh > ~/ir_b.txt 2>&1 &   # kịch bản B
```

Mỗi lần chạy mất vài phút. Biến môi trường: `IR_DB`, `IR_TECH`, `IR_ACT` (mặc định 0,1), `IR_VIEW` (mặc định `av_setup`), `IR_VOLT` (mặc định 0,9), `IR_PERIOD` (mặc định 10 ns), `IR_PADS` (file pad có sẵn), `IR_PADMODE` (`xy` mặc định, hoặc `auto`), `IR_OUT`. Mỗi bước in `IR: OK` hoặc `IR: FAIL` ra `reports/steps.txt`.

## 3. Các bước trong `ir_static.tcl`

1. `restoreDesign` database route.
2. `set_power_analysis_mode -method static ... -write_static_currents true`, rồi `set_default_switching_activity` và `report_power -rail_analysis_format VS`: ghi dòng điện từng cell vào `static_VDD.ptiavg` và `static_VSS.ptiavg`.
3. `set_rail_analysis_mode -method era_static -accuracy xd -analysis_view av_setup -extraction_tech_file <QRC>`.
4. Từ vòng ring VDD (`dbGet`), ghi file pad (mục 4).
5. `set_pg_nets` cho VDD (0,9 V, ngưỡng 5%) và VSS, `set_rail_analysis_domain`, `set_power_data -format current`.
6. `set_power_pads -net VDD -format xy -file <pad>`.
7. `analyze_rail -type net -results_directory <dir> VDD`. Bước chỉ tính "OK" khi có file kết quả, vì `analyze_rail` có thể in `**ERROR` mà vẫn trả về bình thường.

## 4. Những điều đã rút ra khi dựng flow (20/11)

Mỗi mục là một lỗi đã gặp, để người sau khỏi lặp lại.

- **File QRC.** `PDK_GPDK45/qrc/gpdk045.tch` không đọc được (`VOLTUS-5360`). Dùng `/home/eda/library/cadence/gpdk045_v_6_0/qrc/typical/qrcTechFile`.
- **File dòng điện `.ptiavg`.** Thiếu `-write_static_currents true` trong `set_power_analysis_mode` thì `report_power` chỉ ghi file text, và `analyze_rail` dừng với `VOLTUS_RAIL-1152`. Cùng tùy chọn có trong `Project_2_Hardware_Accelerator/scripts/run_lab06_signoff.tcl` (dòng 129).
- **Định dạng file pad.** Voltus 21.19 bỏ qua mọi dòng `x y Metal8` ("Skip invalid voltage source", `VOLTUS_RAIL-1261`). Định dạng đúng, lấy từ file `VDD.auto_ploc_vsrc.pp` do chính Voltus sinh, có 4 cột và dòng tiêu đề:

  ```
  *vsrc_name           x          y          layer_name
  VDDPad1 118.250 12.510 metal8_conn
  ```

  Tên layer dạng `metalN_conn` (chữ thường).
- **Chế độ pad tự động.** `set_power_pads -auto_voltage_source_creation true -layer Metal8 -number_of_voltage_source 12` tạo 1089 nguồn khắp lưới (không dừng ở 12), nên sụt áp bị đánh giá thấp. Không dùng cho kết quả báo cáo (`IR_PADMODE=auto` chỉ để thử).
- **Tọa độ pad Lab.** Các file `VDD.pp` của Lab 1 và Project 2 là cho die nhỏ hơn, không dùng lại. Script đặt pad từ hình học vòng ring thật.

## 5. Kết quả (20/11)

Vòng ring VDD gồm 4 wire: 2 wire ngang trên Metal8 (y = 11,51 và y = 437,17) và 2 wire dọc trên Metal7 (x = 11,5 và x = 436,5), phạm vi 11,5 đến 438,5 um. Mỗi wire có 3 pad (ở 1/4, 1/2, 3/4 chiều dài, trên đường giữa), tổng 12 pad. Voltus xác nhận `Voltage Source Added/Total: 12/12`.

| | A (hoạt độ 0,1) | B (hoạt độ 0,5) |
| --- | --- | --- |
| Điện áp VDD nhỏ nhất / trung bình / lớn nhất | 0,899 / 0,900 / 0,900 V | 0,898 / 0,900 / 0,900 V |
| Sụt áp tối đa (làm tròn 3 chữ số) | khoảng 1 mV | khoảng 2 mV |
| Dòng pad nhỏ nhất / trung bình / lớn nhất | 70 uA / 0,109 mA / 0,160 mA | 0,142 / 0,238 / 0,353 mA |
| Điện áp lớn nhất trên một điện trở | 44 uV | 0,103 mV |

Tổng công suất ở hoạt độ 0,1 (báo cáo `power_act0.1.rpt`): 1,975 mW, gồm nội bộ 0,962 mW, chuyển mạch 1,001 mW, rò 0,011 mW. Số này của lần chạy 25/11 trên `route_eco`, không khớp dòng tải. Số dùng chính thức là 1,182 mW trên layout cuối (mục 7).

Log của Voltus chỉ làm tròn đến 1 mV. Số chính xác của kịch bản A lấy từ file điện áp từng instance `power/run_ir_act0.1/reports/rail/VDD_25C_avg_4/Reports/VDD/VDD.iv` (46674 instance, đọc 25/11):

| Kịch bản A | Giá trị |
| --- | --- |
| Điện áp thấp nhất | 0,89931 V, tức sụt 0,69 mV (0,077% của 0,9 V) |
| Điện áp trung bình | 0,89992 V, tức sụt khoảng 0,08 mV |
| Instance thấp nhất | nhiều instance cùng 0,89931 V (file chỉ ghi 5 chữ số), ví dụ `FE_OFC16_FE_DBTN16_rst_n_sync_BAR` (CLKBUFX8) |
| Theo lớp (`VDD.layerbased_ir.rpt`) | Metal1 0,693 mV; Metal2 đến Metal8 khoảng 0,09 mV |
| Số vi phạm (`VDD.main.rpt`) | 0, ngưỡng 0,855 V |

Thư mục `VDD_25C_avg_3` là lần thử chế độ `auto` (1089 nguồn), không dùng. Thư mục `VDD_25C_avg_4` là lần chạy 12 pad, đúng với bảng trên. Kịch bản B (hoạt độ 0,5) chưa được đọc chi tiết từ file, chỉ có số làm tròn của log.

## 6. So với ngưỡng

Lab 06 dùng ngưỡng sụt áp tĩnh nhỏ hơn 5% VDD. VDD của Lab là 1,0 V (50 mV), còn view `av_setup` của `soc_top` là 0,9 V (45 mV). Nhóm chốt ngưỡng 45 mV (5% của 0,9 V, đúng điện áp corner slow mà timing và IR đang dùng; Phát đề xuất 22/11, nhóm xác nhận 25/11). Kết quả ở cả hai kịch bản (khoảng 1 đến 2 mV) thấp hơn cả hai ngưỡng.

## 7. LEC-06: sign-off trên layout cuối (26/11)

Database `pnr/run_soc_p9/DBS/route_trim.enc.dat` (layout cuối sau PD-08). Cùng script `power/run_ir.sh`, 12 nguồn trên vòng ring VDD (12/12), ngưỡng 45 mV (0,855 V). Report ở `appendix/ir_drop_trim/act0.1/` và `act0.5/` (`run_log.txt`, `VDD.layerbased_ir.rpt`, `VDD.main.rpt`).

| | A (hoạt độ 0,1) | B (hoạt độ 0,5) |
| --- | --- | --- |
| Sụt áp lớn nhất | 0,693 mV ở Metal1 | 1,69 mV ở Metal1 |
| Sụt áp Metal2 đến Metal8 | khoảng 0,09 mV | khoảng 0,20 mV |
| VDD nhỏ nhất | 0,899 V | 0,898 V |
| Dòng nguồn nhỏ nhất đến lớn nhất | 70,4 µA đến 0,160 mA | 0,142 đến 0,353 mA |
| Số vi phạm | 0 | 0 |

Tổng công suất trên `route_trim` (`appendix/ir_drop_trim/act*/power_total.txt`):

| | A (hoạt độ 0,1) | B (hoạt độ 0,5) |
| --- | --- | --- |
| Nội bộ | 0,628 mW | 1,192 mW |
| Chuyển mạch | 0,542 mW | 1,364 mW |
| Rò | 0,0114 mW | 0,0114 mW |
| **Tổng** | **1,182 mW** | **2,567 mW** |

Đối chiếu với dòng tải. Ở A, 1,182 mW / 0,9 V ≈ 1,31 mA, khớp `Total Static Current Loaded` 1,313 mA trong `VDD.main.rpt`. Ở B, 2,567 mW / 0,9 V ≈ 2,85 mA, khớp dòng nguồn trung bình 0,238 mA × 12 ≈ 2,86 mA (tính). Hình phân bố sụt áp ở `appendix/ir_drop_trim/act*/ir_linear.gif` (thang tuyến tính) và `ir_limit.gif` (thang theo ngưỡng).

Kết quả gần như trùng lần chạy trên `route_eco` (mục 5), vì PD-08 chỉ sửa VSS. Kết quả cũ trên server đã đổi tên thành `power/run_ir_act0.1_eco` và `power/run_ir_act0.5_eco`.

Phạm vi: chỉ phân tích VDD tĩnh. Đề bài yêu cầu sign-off "lỗi điện", không ghi EM, nên nhóm không làm EM. Với VSS, connectivity sạch sau PD-08 (`docs/implementation/place_and_route.md` mục 8).

Kết luận: LEC-06 đạt.

## 8. Giới hạn và việc còn lại

- **Pad là giả định.** Thiết kế chưa có pad hay bump thật. Số liệu chỉ đúng khi nguồn được cấp từ 12 điểm trên vòng ring. Cần nhóm hoặc thầy xác nhận cách cấp nguồn (26/11: nhóm giữ giả định 12 nguồn trên ring cho LEC-06, mục 7).
- **Dòng pad chưa khớp công suất.** Ở kịch bản A, 12 pad x 0,109 mA cho khoảng 1,3 mA, trong khi 1,975 mW (số cũ của `route_eco`, mục 5) chia 0,9 V cho khoảng 2,2 mA. Chưa rõ nguyên nhân (có thể do scale của `.ptiavg` hoặc phần dòng không đi qua pad VDD). Mức sụt áp rất thấp nên kết luận không đổi, nhưng cần ghi chú. Đã giải quyết ở mục 7: số trên layout cuối khớp dòng tải.
- **Chỉ phân tích VDD.** Chưa phân tích VSS (ground bounce) và không có EM, vì Lab 06 không yêu cầu. Cần hỏi nhóm hoặc thầy có cần hay không (26/11: nhóm không làm EM, mục 7).
- **Không tính EM.** Voltus có mục `CURRENT DENSITY ANALYSIS` nhưng không tính J/Jmax (dòng để trống, không có `rj.gif`), dù tech LEF có 22 luật `DCCURRENTDENSITY`. Nhóm không làm EM vì đề bài chỉ yêu cầu sign-off lỗi điện, IR drop đã đạt.
- **Layout cuối.** Mục 5 chạy trên `route_eco` của `run_soc_p9`. LEC-06 (sign-off) đã chạy lại trên layout cuối `route_trim` (mục 7).
- **Database là bản cuối của `_p9`.** `route_eco.enc.dat` được lưu lúc 15:10 ngày 18/11 (`~/eco_p9.tcl`), rồi `~/eco_out_p9.tcl` khôi phục đúng database này để ghi `soc_top_pnr.v`, SPEF, SDF và GDS lúc 15:31. Giữa hai bước không có lệnh nào sửa layout (Phát làm ECO, xác nhận 21/11, `docs/implementation/place_and_route.md` mục 6). Vì vậy IR drop ở đây và Tempus của STA-05 chạy trên cùng một layout.
- **Vành nguồn VSS.** Sheet (PD-06) ghi "2 chỗ hở VSS ở góc vành nguồn". Kết quả ở đây chỉ phân tích VDD nên không phản ánh ảnh hưởng của chỗ hở này lên VSS (đã hoàn thành 26/11, PD-08 sửa chỗ hở, `docs/implementation/place_and_route.md` mục 8).
- **Hoạt độ là giả định.** 0,1 và 0,5 theo Lab 06, không phải hoạt độ từ mô phỏng thực tế của SoC.

## 9. V2-32 và V2-10: layout V2-09 ở 150 MHz, thử EM (02/12)

Database `~/rv32i-v1b/pnr/run_soc_v2_p6p667/DBS/route_drcfix.enc.dat` (lõi cũ, 6,667 ns, Nguyên), chỉ đọc. Cùng script, `IR_PERIOD=6.667`, `IR_TECH` là `qrc/typical/qrcTechFile`, 12 nguồn trên vành VDD như mục 7. Phúc chạy.

| | A (hoạt độ 0,1) | B (hoạt độ 0,5) | V1 `route_trim` (A / B) |
| --- | --- | --- | --- |
| Sụt áp lớn nhất (Metal1, `VDD.layerbased_ir.rpt`) | 0,966 mV | 2,42 mV | 0,693 / 1,69 mV |
| Metal2 đến Metal8 | 0,135 mV | 0,31 mV | 0,09 / 0,20 mV |
| Dòng nguồn trung bình | 0,163 mA | 0,359 mA | 0,109 / 0,238 mA |
| Số vi phạm (ngưỡng 0,855 V) | 0 | 0 | 0 / 0 |

Sụt áp tăng khoảng 1,4 lần so với V1, theo tần số 150/100 MHz. Kịch bản B dùng 9% của ngưỡng 3% VDD (27 mV) trong checklist V2.

EM: thêm `IR_EM=1` vào `power/run_ir.sh` (bật `-avg_em_analysis true` trong `set_rail_analysis_mode`, kết quả ở `power/run_ir_act<ACT>_em/`). Cả ba cách nạp giới hạn đều không cho số J/Jmax:

| Cách | Kết quả trong `VDD.main.rpt` / log |
| --- | --- |
| Chỉ `-avg_em_analysis true` | `J/Jmax:` trống, `Number of Violations: 0` |
| `-ict_em_models gpdk045_v_6_0/ict/GPDK045_typical.ict` | `Error in parsing EM rules`: file ICT của PDK không có mục EM |
| `-process_techgen_em_rules true` (mặc định của `IR_EM=1`) | `J/Jmax:` trống |

ERA dựng dữ liệu công nghệ từ QRC tech file, không đọc 22 bảng `DCCURRENTDENSITY` của tech LEF. "0 vi phạm" ở đây là không có giới hạn để so, không phải EM đạt. Tính tay theo LEF không thay được: giới hạn của via là 0,1 mA/µm² diện tích lỗ, khoảng 0,5 µA cho một lỗ 0,07 × 0,07 µm, cùng cỡ với dòng trung bình qua mỗi điểm nối followpin và dải nguồn (khoảng 1,3 µA, chưa biết số lỗ), nên ước lượng không kết luận được.

Kết luận: IR tĩnh V2-09 đạt. EM chưa kiểm được với dữ liệu của PDK GPDK045 trên server.

## 10. V2-10: IR động không vector trên layout V2-09 (04/12)

Database `~/via_opt_run2/route_viaopt.enc.dat` (Nguyên, `routeDesign -viaOpt` trên `route_drcfix`, lõi cũ, 6,667 ns), chỉ đọc. Phúc chạy.

### Cách chạy

`power/ir_dyn.tcl` có cùng khung với `ir_static.tcl`, chỉ đổi hai chế độ:

| Bước | IR tĩnh (mục 7, 9) | IR động |
| --- | --- | --- |
| Công suất | `-method static`, ghi `static_VDD.ptiavg` | `-method dynamic_vectorless`, ghi `dynamic_VDD.ptiavg`, bước thời gian 50 ps trong một chu kỳ clock |
| Rail | `-method era_static` | `-method era_dynamic` |

Hai chế độ này có trong `help set_power_analysis_mode` và `help set_rail_analysis_mode` của Innovus 21.1 trên server. Nguồn cấp dùng lại file 12 nguồn trên vòng VDD mà `run_ir.sh` đã ghi.

```bash
IR_DB=$HOME/via_opt_run2/route_viaopt.enc.dat IR_PERIOD=6.667 bash power/run_ir_dyn.sh             # A, hoạt độ 0,1
IR_DB=$HOME/via_opt_run2/route_viaopt.enc.dat IR_PERIOD=6.667 IR_ACT=0.5 bash power/run_ir_dyn.sh  # B, hoạt độ 0,5
```

Chạy `power/run_ir.sh` trên cùng database trước, để có file nguồn `power/run_ir_act0.1/reports/VDD.pp`. Mỗi lần mất khoảng 5 phút. Kết quả ở `power/run_ir_dyn_act<hoạt độ>/`.

### Thư viện lưới nguồn

PDK không có thư viện lưới nguồn (PGV) của cell, chỉ có `gsclib045/celtic/*.cdb` (thư viện nhiễu cho CeltIC). Không có PGV thì ERA mô hình mọi cell, kể cả macro SRAM, bằng view `Tech` (`VDD.pgv_table.rpt`): nguồn dòng đặt ở chân nguồn, dựng từ dữ liệu công nghệ của file QRC. View này không có tụ nội của cell, nên sụt áp động thiên về bi quan. Muốn chính xác hơn phải tự tạo PGV bằng `generate_pg_library` từ SPICE của cell (`gsclib045/spectre`, model trong `gpdk045_v_6_0/models`), chưa làm.

### Kết quả

| | A (hoạt độ 0,1) | B (hoạt độ 0,5) | IR tĩnh, mục 9 (A / B) |
| --- | ---: | ---: | ---: |
| Sụt áp lớn nhất (Metal1) | 9,6 mV | 12,8 mV | 0,97 / 2,42 mV |
| Metal2 đến Metal8 | 1,16 đến 1,19 mV | 1,47 đến 1,51 mV | 0,14 / 0,31 mV |
| VDD thấp nhất | 0,890 V | 0,887 V | 0,899 / 0,898 V |
| Công suất (`report_power` động) | 1,747 mW | 3,83 mW | |
| Số vi phạm (ngưỡng 0,855 V) | 0 | 0 | 0 / 0 |

- Sụt động lớn hơn sụt tĩnh khoảng 5 đến 10 lần, vì phân tích động lấy dòng tức thời khi nhiều flop cùng đổi trạng thái ở sườn clock, còn phân tích tĩnh lấy dòng trung bình cả chu kỳ.
- Kịch bản B dùng 1,4% VDD, dưới ngưỡng 5% (45 mV) của nhóm và dưới mức 10% VDD thường dùng cho IR động.
- Dòng đã được nạp: `VDD.main.rpt` ghi 45 044 điểm nạp dòng (`Current Taps`). Hai dòng `Peak Dynamic Current Specified` và `Loaded` bằng 0 là ô dòng đỉnh do người dùng tự khai cho ERA, không đặt ở đây.
- Khoảng thời gian xấu nhất là bước 134 (6,700 ns), ngay sau sườn clock tiếp theo.
- Công suất A (1,747 mW ở 150 MHz) gấp khoảng 1,5 lần công suất IR tĩnh trên layout V1 cuối (1,182 mW ở 100 MHz, mục 7), đúng tỉ lệ tần số.

Kết luận: IR động không vector của layout V2-09 đạt, với giới hạn là mọi cell dùng view `Tech`. Chạy lại trên layout V2 cuối (V2-13) bằng cùng lệnh.

### Các layout PnR đầy đủ theo `3978e11` (04/12, 05/12)

Database của Nguyên trong `~/rv32i-v2b/pnr/run_soc_<tag>/DBS/route.enc.dat` (route dưới Metal10, có cell TIE, cùng netlist 6,667 ns ngày 02/12 với `route_drcfix`), chỉ đọc. Phúc chạy. `_ctrl` không đặt option via và là layout V2-09 Nguyên chọn. `_via_high` đặt `VIA_EFFORT=high`. Pegasus của các layout này ở `docs/implementation/physical_verification.md` mục 6.3.

| | `route_viaopt` (mục 9, trên) | `_via_high` | **`_ctrl`** |
| --- | ---: | ---: | ---: |
| LEC g2g (golden `syn/out_soc_lec_g2g_v2p6667/golden_netlist.v`) | PASS, 4078 Eq | PASS, 4078 Eq | PASS, 4078 Eq, 0 Non-eq |
| IR tĩnh A / B (Metal1) | 0,967 / 2,42 mV | 0,879 / 2,51 mV | 1,30 / 3,41 mV |
| IR động A / B (Metal1) | 9,6 / 12,8 mV | 10,8 / 14,1 mV | 11,0 / 14,8 mV |
| VDD thấp nhất, IR động A / B | 0,890 / 0,887 V | 0,889 / 0,886 V | 0,889 / 0,885 V |
| Công suất động A / B | 1,747 / 3,83 mW | 1,369 / 3,295 mW | 1,733 / 3,865 mW |
| Số vi phạm (ngưỡng 0,855 V) | 0 | 0 | 0 |

- Netlist sau layout: `_via_high` xuất bằng `saveNetlist` từ database (`~/v2vh_net/soc_top_pnr.v`), `_ctrl` dùng netlist Nguyên xuất (`~/rv32i-v2b/pnr/out_soc_ctrl/soc_top_pnr.v`, 04/12 15:05). Cả hai có 8 macro.
- Sụt áp của ba layout cùng cỡ vì lưới nguồn dựng bằng cùng lệnh. Lớn nhất là IR động B của `_ctrl`, 14,8 mV (1,6% VDD), dưới ngưỡng 45 mV.
- Công suất động của `_via_high` thấp hơn hai layout còn lại khoảng 20%. Chưa tìm nguyên nhân, có thể do khác cây clock và số buffer giữa các lần PnR.

## 11. V2-10 và V2-13: IR tĩnh và IR động trên layout V2 cuối `_v2_12` (10/12)

Database `pnr/run_soc_v2_12/DBS/route.enc.dat` (layout V2-13 trên netlist V2-12 đóng băng `31de447`, 6,667 ns, 1 lõi, 8 macro, lõi 420 × 420,7 µm, `SKEW=0.050`, không đặt `VIA_EFFORT` và `VIA_RESERVE`, `TOP_LAYER=9`), chỉ đọc. Phúc chạy cùng hai script `power/run_ir.sh` và `power/run_ir_dyn.sh` (`IR_PERIOD=6.667`, 12 nguồn trên vành VDD, view `av_setup`, VDD 0,9 V, ngưỡng 45 mV hay 0,855 V).

Lưu ý thư mục rail khi chạy lại trong cùng clone: `power/run_ir*.sh` không xoá thư mục `reports/rail/` cũ, nên Voltus tạo thư mục hậu tố `_2` (`VDD_25C_avg_2` và `VDD_25C_dynamic_2`, ngày 10/12) nằm cạnh thư mục `_1` của lần chạy `_ctrl` (ngày 05/12). Số liệu bảng dưới đọc đúng từ thư mục `_2` ngày 10/12.

| Hạng mục (6,667 ns, 0,9 V, ngưỡng 45 mV) | A (hoạt độ 0,1) | B (hoạt độ 0,5) | V2-09 `_ctrl` (A / B) |
| --- | ---: | ---: | ---: |
| IR tĩnh lớn nhất (Metal1) | **1,47 mV** | **3,01 mV** | 1,30 / 3,41 mV |
| IR tĩnh Metal8 | 0,133 mV | 0,323 mV | 0,138 / 0,325 mV |
| Công suất tĩnh (`29 680` cell) | 1,847 mW | 4,209 mW | |
| Dòng tải tĩnh (`Total Static Current Loaded`) | 2,052 mA | 4,677 mA | 1,950 / 4,359 mA |
| IR động lớn nhất (Metal1, bước 50 ps) | **17,9 mV** | **20,4 mV** | 11,0 / 14,8 mV |
| IR động Metal8 | 1,13 mV | 1,47 mV | 1,06 / 1,38 mV |
| VDD thấp nhất (IR động) | 0,882 V | 0,880 V | 0,889 / 0,885 V |
| Công suất động (`report_power`) | 1,825 mW | 4,15 mW | 1,733 / 3,865 mW |
| Số vi phạm (tĩnh và động) | **0** | **0** | 0 / 0 |

- Đối chiếu công suất và dòng tải tĩnh: ở A, 1,847 mW / 0,9 V = 2,052 mA, khớp tuyệt đối `Total Static Current Loaded` 2,052 mA. Ở B, 4,209 mW / 0,9 V = 4,677 mA, khớp tuyệt đối 4,677 mA.
- Khoảng thời gian xấu nhất ở cả hai kịch bản IR động đều là bước 133 (6,650 ns), ngay trước sườn clock kế tiếp. Mức sụt động lớn nhất ở B là 20,4 mV (2,27% VDD), vẫn cách xa ngưỡng 45 mV (5% VDD) và dùng 45% ngưỡng với mô hình view `Tech` thiên về bi quan.
- Report và hình phân bố sụt áp lưu tại `appendix/ir_drop_v2_12/` (`act0.1/`, `act0.5/`, `dyn_act0.1/`, `dyn_act0.5/`).

Kết luận: IR tĩnh và IR động không vector trên layout V2 cuối `_v2_12` đều đạt với 0 vi phạm.
