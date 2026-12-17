# Place and route

Script Innovus, chỉ chạy trên server trường.

| File | Nội dung |
| --- | --- |
| `scripts/config.tcl` | Đường dẫn PDK, thư viện, tên net nguồn |
| `scripts/mmmc.view` | Corner slow và fast cho MMMC |
| `scripts/run_all.tcl` | Flow trọn: floorplan, power, place, CTS, route, kiểm tra. Chọn khối bằng biến `TOP` (`accel_wrapper` hoặc `soc_top`) |
| `scripts/soc_floorplan.tcl` | Floorplan SoC: lõi mặc định 405 × 405 µm (đổi bằng `CORE_W`, `CORE_H`), 8 SRAM macro, pin plan, power plan (PD-02). Từ V2-30 macro thứ 9 `u_core1_imem` (nếu có) xếp cuối hàng IMEM, script dừng với `ERROR` khi lõi hẹp hơn hàng macro |
| `scripts/estimate_die.py` | Ước lượng kích thước die |
| `run_signoff_reports.sh`, `scripts/signoff_reports.tcl` | Xuất 8 report sign-off theo checklist (thiết kế, cây clock, QoR, vi phạm ràng buộc, công suất, DRC, connectivity, antenna) từ database layout cuối, chỉ đọc (V2-14). Chạy trên server: `bash pnr/run_signoff_reports.sh` |
| `scripts/pd08_vss_fix.tcl` | Ghi lại các lệnh sửa lưới `VSS` của PD-08 (26/11) trên `_p9`. Chạy lại thì lưu sang database mới, không ghi đè `route_trim.enc` |
| `run_pv_stream.sh`, `scripts/pv_stream.tcl` | Xuất GDS cho Pegasus từ database đã route, chỉ đọc: `streamOut -outputMacros`, map bỏ `LEFOBS` của macro, thêm Metal10, Metal11, Via9, Via10 (V2-31) |
| `run_pegasus.sh` | Pegasus DRC (`PV_FLOW=drc`) hoặc antenna (`PV_FLOW=ant`) bằng deck PVL của PDK, in tóm tắt theo luật (V2-31) |
| `run_pv_lvs.sh`, `scripts/pv_lvs_netlist.tcl` | Pegasus LVS, macro SRAM là hộp đen, netlist nguồn ghi từ database (V2-31) |
| `run_pv_nets.sh`, `scripts/pv_nets.tcl` | Tra net tại mỗi hộp lỗi DRC và antenna của Pegasus, in luật antenna và via của tech LEF (V2-31) |
| `pv_drc_report.py` | Đọc file kết quả ASCII của Pegasus, đếm lỗi theo luật, tách lỗi ở mép macro (V2-31). Trên server chạy `env -u LD_LIBRARY_PATH python3 -I` |
| `scripts/via_opt_eco.tcl` | Thử đổi via đơn thành via nhiều lỗ trên database đã route cho luật Pegasus `VIAk.X.3_VIAk.X.4` (V2-31, 03/12). Đọc `VIA_DB`, ghi sang `VIA_OUT`, không đụng database gốc (`docs/implementation/place_and_route.md` mục 9) |

Chạy: `make pnr-accel` hoặc `make pnr-soc`. Thư mục `run*/`, `out*/` bị ignore. Netlist, SPEF, SDF, GDS trong `out*/` dựng từ thư viện của trường, không bao giờ commit. Chỉ copy report văn bản vào `appendix/`. Hướng dẫn: `docs/implementation/flow_guide.md`, floorplan SoC: `docs/design/floorplan.md`, Pegasus: `docs/implementation/physical_verification.md`.

Layout chính thức (18/11): `make pnr-soc TAG=_p9 CORE_W=420.0 CORE_H=420.7` trên netlist STA-04, kết quả và các bước ECO ở `docs/implementation/place_and_route.md` mục 6. Layout cuối (26/11) là `pnr/run_soc_p9/DBS/route_trim.enc` sau PD-08, GDS `pnr/out_soc_p9/soc_top_final.gds` (`docs/implementation/place_and_route.md` mục 8).

Chạy ở cỡ lõi khác (PD-07): ví dụ `make pnr-soc TAG=_p9_412 CORE_W=412.0 CORE_H=413.8` (lần chạy 26/11 trên netlist chính thức, so sánh ở `docs/implementation/place_and_route.md` mục 7). Kết quả ra `pnr/out_soc_p9_412` và `pnr/run_soc_p9_412`, lần chạy mặc định không bị đụng. Chép report: `make save-pnr-soc TAG=_p9_412`. Cỡ lõi theo mức utilization tính bằng `pnr/scripts/estimate_die.py`.

Biến môi trường cho V2 (28/11): `SKEW` (mục tiêu skew của CTS, mặc định 0,080 ns), `FIX_FANOUT` (mặc định 1: `setOptMode -fixFanoutLoad true` và `set_ccopt_property max_fanout`, để Innovus sửa max fanout như Genus, `0` giữ cách chạy cũ của `_p9`), `MAX_FANOUT` (mặc định 32, bằng `soc.sdc`). Layout `_p9` có 134 vi phạm max fanout, đều do buffer Innovus chèn (`FE_OFC*`, cây reset, ngõ ra ICG, buffer CTS), còn netlist Genus không có vi phạm nào.

`UNC_SETUP`, `UNC_HOLD` (02/12, mặc định trống): thay clock uncertainty của `soc.sdc` sau CTS bằng giá trị chỉ gồm jitter, vì clock propagated đã có skew thật. Trống thì giữ 0,15 / 0,08 ns như V1. Cùng ý nghĩa ở `sta/scripts/sta_soc.tcl`. Thử trên layout 150 MHz ngày 03/12 (0,05 / 0,03 ns): setup từ -0,038 lên +0,062 ns (`docs/implementation/timing_results.md` mục 9.1).

`TOP_LAYER` (03/12, Nguyên, mặc định 9): lớp kim loại cao nhất mà router được dùng (`setNanoRouteMode -routeTopRoutingLayer`, `setRouteMode -earlyGlobalMaxRouteLayer`). Map stream-out của PDK chỉ tới Metal9, nên dây ở Metal10 và Metal11 bị mất trong GDS và LVS báo đứt (V2-31). `TOP_LAYER=11` giữ cách chạy cũ. Kiểm trong log: dòng `NR-eGR ... layer range [2, 9]`.

Tie cell (03/12, Nguyên, luôn bật): `setTieHiLoMode` và `addTieHiLo` sau `timeDesign -preCTS`. Chân nối hằng (ví dụ chân `SE` của cell clock gating) đi qua `TIEHI`, `TIELO` thay vì nối thẳng vào lưới nguồn, vì deck antenna của Pegasus đếm các chân nối thẳng vào `VSS` là lỗi (`docs/implementation/place_and_route.md` mục 9).
