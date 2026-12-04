# Khảo sát PPA của V2 (V2-15)

Chủ: Phát. Gom mọi điểm đã chạy của `soc_top` vào một bảng để chọn điểm làm G2 (11/12). Số lấy từ report trong `appendix/`, không chạy lại tool. Ngày 04/12.

## 1. Điều kiện đo

- Tổng hợp: Genus 21.10, góc slow (0,9 V, 125 °C), clock gating bật, `soc.sdc` với chu kỳ của từng dòng.
- Cell chuẩn = diện tích Genus trừ 64 000 µm² của 8 macro SRAM. kGE = cell chuẩn / 1,026 µm² (NAND2X1, `docs/eva03_ppa.md` mục 2).
- Công suất tổng hợp là Genus vectorless (toggle mặc định), chỉ để so tương đối giữa các dòng. Công suất theo testcase của V1 ở `docs/power_soc.md`.
- Hiệu năng = f × CoreMark/MHz trên `soc_top` (rv32im): lõi 3 tầng 3,210, lõi 5 tầng 2,725 (`docs/bench_soc.md`, `docs/v2_cpi_estimate.md`). Đây là CoreMark/s nếu chip chạy đúng tần số của dòng đó.
- Hai bản RTL: **V1** là tag `v1-signoff` (4068 flop). **main** là RTL ngày 03/12 có thêm CRC32, ngắt GPIO và SPI (4193 flop với lõi 3 tầng, 5674 với lõi 5 tầng). Chưa có SYSCTRL và lõi 2.

## 2. Bảng khảo sát

WNS âm là trượt timing ở chu kỳ đó.

| # | Bước | RTL | Lõi | Thư viện | Chu kỳ (ns) | f (MHz) | WNS | Cell chuẩn (µm²) | kGE | Công suất tool (mW) | µW/MHz | CoreMark/s | Report |
| --- | --- | --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| 1 | Tổng hợp | V1 | 3 tầng | Chuẩn, CG=0 | 9,0 | 111 | +1,6 ps | 66 337 | 64,7 | 2,062 | 18,6 | 357 | `synth_soc_cg0_p9/` |
| 2 | Tổng hợp | V1 | 3 tầng | Chuẩn | 9,0 | 111 | +0,7 ps | 60 187 | 58,7 | 0,817 | 7,4 | 357 | `synth_soc_e60437a/` (netlist chính thức V1) |
| 3 | Tổng hợp | V1 | 3 tầng | Chuẩn | 6,667 | 150 | +0,2 ps | 61 363 | 59,8 | 1,066 | 7,1 | 482 | `synth_soc_v2_sweep/p6.667/` |
| 4 | Tổng hợp | V1 | 3 tầng | Chuẩn | 5,5 | 182 | +0,2 ps | 62 807 | 61,2 | 1,207 | 6,6 | 584 | `synth_soc_v2_sweep/p5.5/` |
| 5 | Tổng hợp | V1 | 3 tầng | Chuẩn | 5,0 | 200 | 0,0 | 65 698 | 64,0 | 1,353 | 6,8 | 642 | `synth_soc_v2_sweep/p5/` |
| 6 | Tổng hợp | main | 3 tầng | Chuẩn | 5,8 | 172 | 0,0 | 64 427 | 62,8 | 1,212 | 7,0 | 553 | `synth_soc_v2_c3_p5p8/` |
| 7 | Tổng hợp | main | 3 tầng | Chuẩn | 4,5 | 222 | **-295 ps** | 72 272 | 70,4 | 1,875 | 8,4 | (trượt) | `synth_soc_v2_core_compare/core3_p4.5/` |
| 8 | Tổng hợp | main | 3 tầng | LVT | 4,5 | 222 | 0,0 | 63 659 | 62,0 | 1,610 | 7,2 | 713 | `synth_soc_v2_lvt/c3_p4p5/` |
| 9 | Tổng hợp | main | 3 tầng | LVT | 4,0 | 250 | 0,0 | 64 847 | 63,2 | 1,785 | 7,1 | 803 | `synth_soc_v2_lvt/c3_p4p0/` |
| 10 | Tổng hợp | main | 3 tầng | LVT | 3,6 | 278 | -5 ps | 67 533 | 65,8 | 1,989 | 7,2 | (khoảng 889 ở 3,61 ns) | `synth_soc_v2_lvt/c3_p3p6/` |
| 11 | Tổng hợp | main | 5 tầng | Chuẩn | 4,5 | 222 | 0,0 | 82 690 | 80,6 | 2,770 | 12,5 | 606 | `synth_soc_v2_core_compare/core5_p4.5/` |
| 12 | Tổng hợp | main | 5 tầng | Chuẩn | 4,0 | 250 | **-549 ps** | 84 243 | 82,1 | 2,981 | 11,9 | (trượt) | `synth_soc_v2_core_compare/core5_p4/` |
| 13 | Tổng hợp | main | 5 tầng | LVT | 4,0 | 250 | 0,0 | 75 978 | 74,1 | 2,614 | 10,5 | 681 | `synth_soc_v2_lvt/c5_p4p0/` |
| 14 | **Sau layout** | V1 | 3 tầng | Chuẩn | 10 (sign-off) | 100 | +0,977 ns | 71 800 | 70,0 | 3,235 | 29,1 | 321 | `pnr_soc_p9/`, `sta_soc_p9_trim/` |
| 15 | **Sau layout** | V1 | 3 tầng | Chuẩn | 6,667 | 150 | -0,038 ns, **+0,062 ns** khi uncertainty chỉ jitter | 78 210 | 76,2 | 4,808 | 32,1 | 482 | `pnr_soc_v2_p6p667/`, `sta_soc_v2_unc/` |

Ghi chú:
- Dòng 14 và 15: công suất là Innovus với toggle mặc định trên layout, µW/MHz tính theo chu kỳ PnR (9 ns và 6,667 ns). Công suất theo testcase của V1 sau layout là 0,580 đến 0,965 mW (`docs/power_soc.md` mục 9). Mật độ ngoài macro: 63,7% (dòng 14) và 69,4% (dòng 15). Dòng 15 đạt khoảng 149 MHz với uncertainty của SDC, sạch 150 MHz với uncertainty chỉ jitter (`docs/sta_results.md` mục 9.1).
- Dòng 10: 3,6 ns trượt 5 ps, nên trần của lõi 3 tầng có LVT là khoảng 3,61 ns.
- Dòng 11: lõi 5 tầng ở 4,5 ns có trần khoảng 4,52 ns (`docs/sta_results.md` mục 8.2).
- LVT tăng leakage khoảng 46% (0,0114 lên 0,0166 mW ở 4,5 ns), dưới 1% tổng công suất tool.

## 3. Nhận xét

1. **Clock gating** (dòng 1 và 2): cùng chu kỳ, cell chuẩn giảm 9,3% và công suất tool giảm 60%. Mọi dòng khác đều bật CG.
2. **Lõi 3 tầng, thư viện chuẩn** (dòng 2 đến 7): diện tích tăng chậm tới 5 ns (+9% so với 9 ns), rồi tăng nhanh và trượt ở 4,5 ns. µW/MHz gần như không đổi trong khoảng 111 đến 200 MHz.
3. **LVT** (dòng 8 đến 10): ở 4,5 ns, diện tích nhỏ hơn bản chuẩn 12% (dòng 7) và công suất thấp hơn 14%, vì không phải phóng to cell. Trần tổng hợp lên khoảng 277 MHz.
4. **Lõi 5 tầng** (dòng 11 đến 13): cùng tần số thì hiệu năng thấp hơn lõi 3 tầng khoảng 15% (CoreMark/MHz 2,725 so với 3,210), cell chuẩn lớn hơn khoảng 14 đến 19% ở cùng thư viện và chu kỳ (dòng 11 so với 7, dòng 13 so với 9, `docs/sta_results.md` mục 8.1), µW/MHz cao hơn khoảng 50%. Không có dòng nào lõi 5 tầng nằm trên đường Pareto.
5. **Từ tổng hợp tới layout** (dòng 3 và 15): cùng RTL và chu kỳ, cell chuẩn tăng 27% (cây clock, buffer sửa hold và DRV), chu kỳ đạt được mất khoảng 40 ps. Ở 182 MHz PnR không hội tụ (`docs/pnr_soc_status.md` mục 9).

## 4. Đường Pareto và điểm đề xuất cho G2

Các điểm không bị điểm khác vượt cả hiệu năng lẫn diện tích (tổng hợp, lõi 3 tầng): dòng 2, 3, 4, 8, 9, 10. Bản chuẩn dừng ở dòng 5 (200 MHz). Bản LVT đi tiếp tới khoảng 277 MHz với diện tích gần như không tăng.

| Phương án | Điểm | Hiệu năng so với V1 sign-off | Điều kiện |
| --- | --- | --- | --- |
| An toàn | Dòng 15, lõi 3 tầng, thư viện chuẩn, 150 MHz | **1,5 lần** (482 so với 321 CoreMark/s) | Layout đã có. Cần nhóm đồng ý uncertainty chỉ jitter, hoặc tổng hợp chặt hơn khoảng 6,5 ns rồi PnR lại |
| Tham vọng | Lõi 3 tầng, LVT, tổng hợp 4,0 đến 4,5 ns, PnR ở khoảng 5,0 đến 6,0 ns | Khoảng 1,7 đến 2,0 lần nếu layout đạt 167 đến 200 MHz | Phải sửa flow cho LVT (mmmc, LEF, GDS map, CDL) và PnR thành công. Hỏi thầy có cho dùng LVT không |

Cả hai phương án dùng lõi 3 tầng, đúng với quyết định của nhóm ngày 03/12. Lõi 5 tầng giữ làm phần phân tích trong report.

## 5. Còn thiếu

- Điểm sau layout của bản LVT và của RTL main (có SYSCTRL, CRC32, lõi 2): chờ V2-12, V2-13 (10 đến 11/12).
- Công suất theo testcase cho các điểm V2: chờ GLS và SAIF của V2-11.
- Bản hai lõi (`CORE1=1`, 9 macro): chưa tổng hợp.
