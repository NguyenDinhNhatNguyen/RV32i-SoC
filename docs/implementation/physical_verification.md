# Sign-off vật lý bằng Pegasus: DRC, antenna và LVS (V2-31)

Checklist buổi 10 của thầy ghi Geometry DRC và Antenna phải kiểm bằng Pegasus/PVS, 0 vi phạm. Trước đó nhóm chỉ có `verify_drc` và `verifyProcessAntenna` của Innovus (0 lỗi, PD-08). LVS cũng chưa từng chạy. Trang này ghi cách chạy Pegasus trên GDS của `soc_top`, cách xử lý macro SRAM không có GDS và CDL, và kết quả trên layout V1 cuối (`route_trim`, 26/11). Phúc làm DRC và antenna ngày 01/12, LVS ngày 02/12.

## 1. Công cụ và deck

| Mục | Giá trị trên server |
| --- | --- |
| Pegasus | 24.10-p017, `/home/eda/cadence/PEGASUS241/bin/pegasus` |
| Deck DRC | `/home/eda/library/cadence/gpdk045_v_6_0/pvs/pvlDRC.rul` (PVL, 562 luật với switch mặc định) |
| Deck antenna | `/home/eda/library/cadence/gpdk045_v_6_0/pvs/pvlAnt.rul` (37 luật khi bật mọi switch `CHECK_*`) |
| Deck LVS | `/home/eda/library/cadence/gpdk045_v_6_0/pvs/pvlLVS.rul` (dùng nguyên, mục 4.3) |
| CDL cell chuẩn | `/home/eda/library/cadence/gsclib045_all_v4.7/gsclib045/cdl/gsclib045.cdl` |

Deck là nội dung của PDK, không chép vào repo. Script chỉ trỏ tới deck trên server.

Deck ghi cứng `layout_path "CELLNAME.gds"`, `layout_primary "CELLNAME"`, `results_db "CELLNAME.db"`. Script ghi đè bằng tùy chọn dòng lệnh `-gds`, `-top_cell`, `-ascrdb` (log Pegasus ghi `Cmd-line override`). Deck antenna tắt gần hết luật bằng `#ifdef`, chỉ bật `CHECK_CONT_ANT_3`. Script đọc mọi switch `#ifdef CHECK_*` trong deck rồi `#define` hết trong file bọc `rules.pvl` trước dòng `include` deck.

## 2. Script

| File | Việc |
| --- | --- |
| `pnr/run_pv_stream.sh`, `pnr/scripts/pv_stream.tcl` | Mở database route chỉ đọc, `streamOut` cùng thiết lập PD-08 (`-merge gsclib045.gds`, `-units 2000`, `-mode ALL`) thêm `-outputMacros`, dùng bản sao map của PDK đã bỏ dòng `LEFOBS` (mục 3) và thêm Metal10, Metal11, Via9, Via10 (mục 6) |
| `pnr/run_pegasus.sh` | Tạo `rules.pvl`, kiểm cú pháp bằng `pegasus -p`, chạy DRC (`PV_FLOW=drc`) hoặc antenna (`PV_FLOW=ant`), in tóm tắt |
| `pnr/pv_drc_report.py` | Đọc file kết quả ASCII, đếm lỗi theo luật, tách lỗi ở mép macro (đọc tọa độ macro từ dòng `placeInstance` của log Innovus) với lỗi trong vùng cell chuẩn |
| `pnr/run_pv_nets.sh`, `pnr/scripts/pv_nets.tcl` | Tra net tại mỗi hộp lỗi bằng `dbQuery` trên database (chỉ đọc), in luật antenna và via của tech LEF |
| `pnr/run_pv_lvs.sh`, `pnr/scripts/pv_lvs_netlist.tcl` | Ghi Verilog nguồn từ database (chỉ đọc), sinh module rỗng cho macro từ LEF, tạo `rules.pvl` có hộp đen, chạy LVS (mục 4.3) |

Thư mục chạy là `pnr/run_pv_*`, đã nằm trong `.gitignore`. Lệnh cho layout V1:

```sh
PV_DB=$HOME/RV32i-SoC/pnr/run_soc_p9/DBS/route_trim.enc.dat PV_TAG=v1pins bash pnr/run_pv_stream.sh
PV_GDS=pnr/run_pv_stream_v1pins/soc_top_pv.gds PV_TAG=v1pins bash pnr/run_pegasus.sh
PV_GDS=pnr/run_pv_stream_v1pins/soc_top_pv.gds PV_TAG=v1pins PV_FLOW=ant bash pnr/run_pegasus.sh
PV_DB=$HOME/RV32i-SoC/pnr/run_soc_p9/DBS/route_trim.enc.dat PV_TAG=v1pins bash pnr/run_pv_nets.sh
PV_DB=$HOME/RV32i-SoC/pnr/run_soc_p9/DBS/route_trim.enc.dat \
  PV_GDS=pnr/run_pv_stream_v1pins/soc_top_pv.gds PV_TAG=v1pins bash pnr/run_pv_lvs.sh
```

Mỗi bước chạy dưới 2 phút (DRC 49 giây, antenna 31 giây, LVS 1 phút 52 giây). Trên server, `LD_LIBRARY_PATH` của bộ Cadence có thư viện Xcelium làm `python3` lỗi `_Py_LegacyLocaleDetected`, nên script gọi `env -u LD_LIBRARY_PATH python3`.

## 3. Macro SRAM không có GDS

Thầy xác nhận ngày 22/10 macro `sram_2k_macro` không có GDS và CDL. Với DRC và antenna:

1. GDS của PD-08 (`soc_top_final.gds`) chỉ gọi tới cell `sram_2k_macro` mà không có nội dung, Pegasus dừng ngay: `missing_reference exception for cell "sram_2k_macro"`. Pegasus 24.1 không có tùy chọn bỏ qua cell thiếu.
2. Xuất lại bằng `streamOut -outputMacros` thì macro có hình từ LEF (chân và vùng chặn OBS). Map file của PDK đặt `LEFPIN` và `LEFOBS` của mỗi lớp vào cùng lớp GDS, nên OBS Metal1–3 thành một tấm kim loại 80 × 100 µm chồng lên mọi chân tín hiệu Metal3 của macro. Pegasus đọc đó là kim loại thật: DRC báo lỗi độ rộng và khoảng cách kim loại rộng ở mép macro, antenna coi mọi chân của macro nối chung vào tấm đó.
3. Bản dùng để báo cáo: map file bỏ 9 dòng `LEFOBS`, macro chỉ còn chân. Chân là kim loại thật mà dây nối vào, OBS chỉ là chỉ dẫn cho router. Phần bên trong macro không kiểm được vì không có GDS.

## 4. Kết quả trên layout V1 cuối (`route_trim`, 26/11)

| Kiểm tra | Innovus (PD-08) | Pegasus, macro có OBS | Pegasus, macro chỉ có chân |
| --- | ---: | ---: | ---: |
| DRC | 0 | 60 (29 ở mép macro) | **32** |
| Antenna | 0 | 737 (630 ở mép macro) | **23** |
| LVS | chưa có | | **MATCH** (macro là hộp đen) |

### 4.1 DRC: 32 lỗi via chồng

| Luật | Lỗi | Mô tả trong deck |
| --- | ---: | --- |
| `VIAk.X.3_VIAk.X.4` | 24 | Chồng via từ Metal1 tới Metal6 phải có từ 2 via trở lên ở mọi tầng |
| `VIAk.X.3_VIAk.X.4_2` | 8 | Cùng luật, trường hợp thứ hai |

- Cả 32 hộp lỗi đều nằm trên net tín hiệu, không có via nào của VDD hay VSS. Khoảng một nửa thuộc logic boot ROM (`u_imem_u_rom/...`), còn lại ở core, accelerator, bus.
- Ví dụ net `u_imem_u_rom/n_172`: các tầng trên dùng via 2 lỗ (`M3_M2_2x1_VH_E` tới `M7_M6_2x1_VH_E`), tầng dưới cùng là via đơn `M2_M1_HV`.
- Innovus báo 0 vì tech LEF (`gsclib045_tech.lef`) chỉ có luật `MINIMUMCUT` theo độ rộng dây, không có luật cho chồng via. NanoRoute không biết luật này.
- Hướng sửa (chưa thử): cho NanoRoute ưu tiên via nhiều lỗ và đổi via đơn sang via đôi sau route, rồi chạy lại Pegasus.

### 4.2 Antenna: 23 lỗi

| Luật | Lỗi | Ngưỡng |
| --- | ---: | --- |
| `ANT.4.M5` | 10 | Diện tích Metal5 / diện tích cổng ≤ 475 |
| `ANT.4.M7` | 9 | Metal7, cùng ngưỡng |
| `ANT.4.M6` | 4 | Metal6, cùng ngưỡng |

Net có dây trên đúng lớp vi phạm trong mỗi hộp lỗi (`nets_filtered.txt`). Một hộp có thể chứa dây của 2–3 net chạy song song, nên bảng đếm theo hộp lỗi:

| Nhóm | Lỗi | Net |
| --- | ---: | --- |
| Dây ra của bộ đồng bộ GPIO | 12 | `FE_OFN*_u_gpio_in_s2_*` (bit 0, 2, 4, 5, 7, 8, 9, 11, 12, 14, 18), dây Metal5 và Metal7 dài 200–300 µm. Hai hộp có thêm dây song song của `n_2398`, `n_9211` và `s_wdata_2` |
| Nối vào macro SRAM | 3 | `u_dmem_u_arr_n_35`, `u_dmem_u_arr_n_67`, `u_imem_u_sram_u_arr_n_35` |
| Net tín hiệu khác | 8 | `n_4960` và `n_7586` (chung một hộp), buffer `rst_n_sync_BAR`, `i2c_sda_oe`, `n_7509`, 4 net Metal6 (`n_2161`, `n_2865`, `n_1550`, `n_2977`) |

- Ngưỡng trong tech LEF (`ANTENNAAREARATIO 475`) bằng ngưỡng của deck. Chênh lệch giữa Innovus và Pegasus nằm ở cách tính diện tích cổng và diode: Innovus lấy từ LEF của cell (có `ANTENNACUMDIFFAREARATIO` theo diffusion), Pegasus đo trên hình trong GDS. Đây là giả thuyết, chưa kiểm chứng.
- 3 lỗi nối vào macro chưa kết luận được: GDS chỉ có chân macro, không có diffusion bên trong, nên Pegasus không thấy phần bảo vệ bên trong macro.
- Hướng sửa (chưa thử): bật sửa antenna của NanoRoute (nhảy lớp, diode `ANTENNA`), rồi chạy lại Pegasus.

### 4.3 LVS: MATCH

Cách dựng hai phía so sánh:

| Phía | Nội dung |
| --- | --- |
| Layout | GDS macro chỉ có chân của mục 3 (`soc_top_pv.gds`), Pegasus trích transistor và net |
| Nguồn | `saveNetlist -includePowerGround -includePhysicalInst -excludeLeafCell -excludeCellInst {FILL1 … FILL64}` trên cùng database, cộng module Verilog rỗng `sram_2k_macro` sinh từ chân trong LEF, cộng `gsclib045.cdl` |
| Luật | `rules.pvl` bọc: `layout_path`, `layout_primary`, `lvs_black_box sram_2k_macro -source_layout`, rồi `include` deck `pvlLVS.rul` nguyên bản |

Pegasus 24.1 đọc thẳng Verilog bằng `-source_verilog`, nên không cần `v2lvs` (server không có). Hộp đen nghĩa là Pegasus không so bên trong macro, chỉ so chân của macro và net nối vào từng chân.

Kết quả (`soc_top.lvsrpt.cls`):

| Mục | Layout | Nguồn | Lệch |
| --- | ---: | ---: | ---: |
| Transistor sau rút gọn (MP, MN, song song, nối tiếp) | 196,713 | 196,713 | 0 |
| Macro `sram_2k_macro` (hộp đen, 79 chân) | 8 | 8 | 0 |
| Chân của `soc_top` | 109 | 109 | 0 |
| Net | 65,775 | 65,775 | 0 |

Extraction sạch, ERC rỗng. Ba lỗi đã gặp trên đường tới kết quả, ghi lại để V2 khỏi gặp lại:

1. **Thiếu nhãn layout.** Deck để trống `layout_path` và `layout_primary`, `pegasus -p` báo `No input layout specified`. Script ghi hai dòng này vào `rules.pvl`.
2. **Filler.** Lần đầu lệch 0 : 21,058, đúng bằng tổng số filler FILL1–FILL64 trong Verilog nguồn. Filler không có transistor nên phía layout không trích ra gì, còn phía nguồn vẫn giữ mỗi filler một instance. Script bỏ filler khỏi Verilog nguồn. Decap, tap và diode `ANTENNA` có linh kiện nên vẫn giữ, và các linh kiện đó đều khớp.
3. **Bus của macro.** Bản đầu khai stub macro là subckt CDL với chân từng bit (`A[0]`…`A[9]`). Innovus nối macro theo cả bus (`.A({...})`), Pegasus không ghép được và thả nổi bus A, D, Q của cả 8 macro (24 cảnh báo `NVN-13267 ... Connection replaced by floating net`). Kết quả vẫn báo MATCH nhưng kết nối vào macro không thực sự được so. Script giờ sinh module Verilog rỗng có bus (`input [9:0] A`, `input [31:0] D`, `output [31:0] Q`), và in số cảnh báo `NVN-13267` (phải bằng 0) sau mỗi lần chạy.

Report còn dòng `[INFO] Unconnected Corresponding Top Cell Pin(s) Exists`. Chân duy nhất không nối vào cell nào là `i2c_scl_i`: I2C master không hỗ trợ clock stretching nên không đọc mức SCL (`rtl/periph/i2c_apb.v`, `rtl/bus/soc_top.v` có `unused_i2c`). Chân vẫn có ở cả hai phía và khớp nhau, đây là thông tin, không phải lỗi.

Giới hạn: bên trong macro không kiểm được vì không có GDS và CDL. LVS chỉ chứng minh mọi chân macro nối đúng net như netlist.

## 5. Phụ lục

`appendix/pv_signoff_v1/`:

| Thư mục | Nội dung |
| --- | --- |
| `drc/` | Lần chính (macro chỉ có chân): `summary.txt`, `result.sum`, `pegasus.log`, `rules.pvl`, `soc_top.drc.ascii` |
| `ant/` | Antenna: cùng bộ file, `soc_top.ant.ascii` |
| `drc_obs/` | Lần đầu (macro có OBS), để so sánh: `summary.txt`, `result.sum` |
| `nets/` | `nets_filtered.txt` (net có dây trên lớp vi phạm tại mỗi hộp lỗi), `tech_lef_rules.txt` |
| `lvs/` | `rules.pvl`, `pegasus.log`, `result.sum` (ERC), `soc_top.lvsrpt` (trích xuất), `soc_top.lvsrpt.cls` (so sánh), `soc_top.lvsrpt.cps` |

Không đưa vào repo: GDS, Verilog nguồn của LVS (netlist), CDL và deck của PDK.

## 6. Layout V2-09 (150 MHz, `route_drcfix`, 02/12)

Database `~/rv32i-v1b/pnr/run_soc_v2_p6p667/DBS/route_drcfix.enc.dat` của Nguyên (lõi cũ, chu kỳ 6,667 ns), chỉ đọc, tag `v2p6667`. Cùng các script trên.

| Kiểm tra | V1 (`route_trim`) | V2-09 |
| --- | ---: | ---: |
| DRC | 32 | 50, cùng loại via chồng (`VIAk.X.3_VIAk.X.4` 33, `_2` 10, `_3` 6, `_4` 1), 0 ở mép macro |
| Antenna | 23 | 396, khoảng 274 hộp trên lưới VSS (mục 6.2) |
| LVS | MATCH | MATCH (sau khi bổ sung lớp vào map, mục 6.1) |

### 6.1 Map của PDK dừng ở Metal9

`gpdk045_v_6_0/soce/streamOut.map` không có dòng nào cho Metal10, Metal11, Via9, Via10, nên `streamOut` bỏ mọi hình trên các lớp đó mà không báo. V1 không route lên Metal10, nên không lộ ra. Router V2-09 dùng Metal10 và Metal11 cho một số net (`n_8383` có đoạn Metal11 dài 40 µm, `n_4536`, `n_9599`). Lần LVS đầu báo `Connectivity Mismatches`: transistor và macro khớp hết, net lệch 67,843 : 67,840, đúng 3 `OPEN` trên 3 net này. Innovus `verifyConnectivity -net` báo 0 lỗi cho cả 3, vì database vẫn đủ dây.

Deck Pegasus có đủ các lớp (`pvlLVS.rul`: `layer_def Metal10 1029`, `Metal11 1030`, `Via9 1060`, `Via10 1061`; layer map của lần chạy: GDS 152, 162, 151, 161). `pnr/run_pv_stream.sh` giờ thêm 4 lớp này vào bản sao map, chép các dòng của Metal9 và Via8 rồi đổi tên và số GDS. Với map này LVS ra MATCH, DRC và antenna không đổi.

GDS chính thức `out_soc_v2_p6p667/soc_top.gds` được ghi bằng map của PDK, nên cũng thiếu các đoạn dây này.

### 6.2 Antenna trên lưới VSS

V1 không có lỗi antenna nào trên VSS. Ở V2, khoảng 274 hộp lỗi có dây VSS trên đúng lớp vi phạm (ANT.4.M5 đến M9, ANT.5.V4 đến V8), ví dụ vành VSS ngoài ở x = 8,5 và các dải Metal8 ở x = 27,5. Lưới nguồn của hai bản dựng bằng cùng lệnh (`addRing`, `addStripe`, `sroute`).

Cả hai bản không có cell TIEHI/TIELO: 137 chân hằng (phần lớn là chân `SE` của cell clock gating `TLATNTSCA`) được Innovus nối thẳng vào VSS bằng dây thường. Ở V1 các dây này chỉ lên tới Metal3. Ở V2 có một dây đi lên Metal5: chân `RC_CG_HIER_INST118/RC_CGIC_INST/SE` (`TLATNTSCAX3`, chân ở (375,54; 104,91)) nối bằng dây Metal3 tới (373,3; 105,165), rồi stack via `M4_M3` + `M5_M4` vào vành VSS quanh macro trên Metal5 (hộp lỗi `ANT.5.V4` (372,5; 8,51) – (373,5; 123,51)). Từ Metal5 tới khi các dải Metal8 nối xuống followpin, phần lưới VSS này chạm cổng transistor mà chưa nối diffusion, nên Pegasus tính diện tích kim loại của cả mảng lưới so với diện tích cổng của một chân.

Hướng sửa (chưa thử): chèn cell TIEHI/TIELO (`setTieHiLoMode`, `addTieHiLo` sau place) để chân hằng không route thẳng vào lưới nguồn.

### 6.3 Các lần thử sửa via chồng và layout V2-09 mới (04/12)

Cùng các script, chỉ đọc database của Nguyên (`~/via_opt_run2`, `~/rv32i-v2b/pnr/run_soc_<tag>`). Vị trí macro đọc từ log Innovus của từng lần chạy. Ba PnR đầy đủ (`_ctrl`, `_via_high`, `_via_res`) dùng cùng netlist 6,667 ns ngày 02/12 với `route_drcfix`, lõi 420 × 420,7 µm, `SKEW` 0,050, theo `3978e11` (route dưới Metal10, cell TIE), chỉ khác option via (`docs/implementation/place_and_route.md` mục 9). Pegasus của `_ctrl` do Nguyên chạy bằng các script này (`~/rv32i-v2b/pnr/run_pv_{drc,ant,lvs}_ctrl`), Phúc đọc lại summary ngày 05/12.

| Layout | Cách làm | DRC `VIAk` (`_X.4`, `_2`, `_3`, `_4`) | Antenna | LVS |
| --- | --- | ---: | ---: | --- |
| `route_drcfix` (mục 6) | Gốc | 50 (33, 10, 6, 1) | 396 | MATCH |
| `route_viaopt`, tag `v2via` | `routeDesign -viaOpt` sau route trên `route_drcfix` (`pnr/scripts/via_opt_eco.tcl`) | 55 (33, 11, 9, 2) | 396 | MATCH |
| **`_ctrl`** (layout V2-09 Nguyên chọn) | PnR đầy đủ, không option via, database `route.enc` | **40** (`_X.4` 27, `_2` 11, luật còn lại 2) | **49** | MATCH |
| `_via_high`, tag `v2vh` | PnR đầy đủ với `VIA_EFFORT=high`, database `route.enc` | **108** (61, 34, 12, 1) | **49** | MATCH |
| `_via_res`, tag `v2vr` | Như `_via_high`, thêm `VIA_RESERVE=1` (`-routeReserveSpaceForMultiCut`, `-routeConcurrentMinimizeViaCountEffort high`, `99c7111`), database cuối `route_drcfix.enc` | **130** (76, 46, 7, 1) | **49** | MATCH |

- `route_viaopt`: các chồng lỗi cũ còn nguyên (ví dụ (24,06; 200,315), (41,66; 212,335)), thêm 5 lỗi. LEC g2g, IR tĩnh và IR động của layout này ở `docs/implementation/ir_drop.md` mục 9 và 10.
- `_ctrl` (không option via) còn 40 lỗi, ít hơn 50 của `route_drcfix`. Thêm `VIA_EFFORT=high` thì lên 108, thêm cả `VIA_RESERVE=1` thì lên 130. Tăng nỗ lực via nhiều lỗ hay giữ chỗ cho via nhiều lỗ lúc route đều làm luật chồng via xấu đi, vì luật này chỉ bắt chồng đi từ Metal1 lên Metal6 có tầng `M2_M1` một lỗ, mà router không biết luật đó. Mọi lỗi ở vùng cell chuẩn, 0 ở macro. Mỗi cấu hình chỉ chạy một lần.
- `_ctrl`, `_via_high` và `_via_res`: antenna 49 ở cả ba (trước 396). Lỗi trên lưới VSS của mục 6.2 không còn, đúng như dự kiến khi có cell TIE. Ở `_via_high`: `ANT.4.M7` 31, `ANT.4.M5` 13, `ANT.4.M3` 3, `ANT.4.M4` 1, `ANT.4.M6` 1, 8 hộp ở gần macro và 41 hộp ở vùng cell chuẩn.
- Cả ba: LVS MATCH. LEC g2g, IR tĩnh và IR động của `_ctrl` và `_via_high` ở `docs/implementation/ir_drop.md` mục 10, phần các layout theo `3978e11`.

Kết luận của V2-31 (04/12): flow Pegasus DRC, antenna và LVS với macro hộp đen chạy được trên mọi layout của nhóm. LVS luôn MATCH. Lỗi DRC còn lại chỉ thuộc một luật chồng via mà tech LEF không mô tả, nên NanoRoute không tránh được, và option via của NanoRoute làm luật này xấu đi. Nguyên chọn `_ctrl` làm layout V2-09, PnR cuối không đặt `VIA_EFFORT`, `VIA_RESERVE`. Lỗi `VIAk` còn lại của V2-31 là **40** (V1 32), ghi nhận trong báo cáo.

### 6.4 Còn mở

- LEC g2g (PASS, 4078 Equivalent), IR tĩnh (2,42 mV ở hoạt độ 0,5) và EM (chưa kiểm được vì PDK thiếu dữ liệu EM) của `route_drcfix`: `docs/implementation/ir_drop.md` mục 9.
- Phụ lục V2 cuối đã bổ sung cho `_v2_12` ở mục 7 và `appendix/pv_signoff_v2_12/`.

## 7. Layout V2 cuối `_v2_12` (V2-13, 10/12)

Database `pnr/run_soc_v2_12/DBS/route.enc.dat` (Phúc chạy PnR thay Nguyên trên netlist V2-12 đóng băng `31de447`, 6,667 ns, 1 lõi, 8 macro, cấu hình `_ctrl`: lõi 420,0 × 420,7 µm, `SKEW=0.050`, `TOP_LAYER=9`, có cell TIE, không đặt `VIA_EFFORT` và `VIA_RESERVE`). Chạy cùng chuỗi script `pnr/run_pv_stream.sh`, `pnr/run_pegasus.sh` (DRC và antenna), `pnr/pv_drc_report.py` và `pnr/run_pv_lvs.sh` với `PV_TAG=v2_12`.

| Kiểm tra | Innovus (`out_soc_v2_12`) | Pegasus `_ctrl` (V2-09) | Pegasus `_v2_12` (V2-13) |
| --- | ---: | ---: | ---: |
| DRC | 0 | 40 (`VIAk`) | **57** (`VIAk`: `_X.4` 37, `_2` 13, `_3` 6, `_4` 1) |
| Antenna | 0 | 49 | **27** (6 gần macro, 21 vùng std cell) |
| LVS | chưa có | MATCH | **MATCH** (`ERC Empty`, `Extraction Clean`) |

- **DRC (57 lỗi):** 0 lỗi ở mép macro, toàn bộ 57 lỗi nằm trong vùng cell chuẩn và đều thuộc đúng nhóm luật chồng via `VIAk.X.3_VIAk.X.4` như V1 và `_ctrl` (mục 4.1 và 6.3).
- **Antenna (27 lỗi):** giảm gần một nửa so với 49 của `_ctrl`, gồm `ANT.4.M7` (10), `ANT.4.M5` (8), `ANT.4.M6` (6), `ANT.4.M4` (2), `ANT.4.M3` (1). Không còn lỗi trên lưới VSS.
- **LVS (`MATCH`, 1 phút 39 giây, `soc_top.lvsrpt.cls`):** 0 filler trong Verilog nguồn, 0 cảnh báo `NVN-13267`, tổng 213 108 phần tử sau rút gọn khớp tuyệt đối hai phía:

| Mục | Layout | Nguồn | Lệch |
| --- | ---: | ---: | ---: |
| Transistor sau rút gọn (MP, MN, song song, nối tiếp) | 213 100 | 213 100 | 0 |
| Macro `sram_2k_macro` (hộp đen, 79 chân) | 8 | 8 | 0 |
| Chân của `soc_top` | 109 | 109 | 0 |
| Net | 72 264 | 72 264 | 0 |

- **Filler và well-tap (xác minh 10/12 cho bảng PPA V2):** báo cáo sau route ghi `Density: 85.724% (100.000% with Fillers)` trên `_v2_12` (và `81.022% / 100.000%` trên `_ctrl`), tức `FILL1` đến `FILL64` phủ kín 100% mọi hàng. Kiểm tra trực tiếp `gsclib045_macro.lef` cho thấy thư viện không có cell well-tap rời (chỉ có `ANTENNA`, `FILL1..64`, `TIEHI`, `TIELO`) và trong `gsclib045.cdl` từng cell chuẩn nối thẳng bulk PMOS/NMOS vào `VDD`/`VSS` (thư viện tích hợp tap trong từng cell, không cần `addWellTap`).
- **Phụ lục:** các report văn bản của `_v2_12` lưu ở `appendix/pv_signoff_v2_12/` (`drc/`, `ant/`, `lvs/`). Không đưa GDS, netlist nguồn hay file PDK vào repo.
