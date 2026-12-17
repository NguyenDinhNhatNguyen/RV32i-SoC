# Genus `soc_top` với thư viện LVT (03/12, Phát, V2-20)

`synth_soc.tcl` với `SYN_EXTRA_LIBS` là `gsclib045_lvt/timing/slow_vdd1v0_basicCells_lvt.lib` (cùng góc 0,9 V, 125 °C với thư viện chuẩn). Chạy trong clone riêng ở commit `1f52040`, mỗi lần một thư mục. Phân tích ở `docs/implementation/timing_results.md` mục 9.2.

| Thư mục | Lõi | Chu kỳ (ns) | WNS (ps) | Gồm macro (µm²) | Tổng công suất Genus (mW) |
| --- | --- | --- | --- | --- | --- |
| `c3_p4p5` | 3 tầng | 4,5 | 0,0 | 127 659 | 1,610 |
| `c3_p4p0` | 3 tầng | 4,0 | 0,0 | 128 847 | 1,785 |
| `c3_p3p6` | 3 tầng | 3,6 | -5,0 | 131 533 | 1,989 |
| `c5_p4p0` | 5 tầng (`CORE5=1`) | 4,0 | 0,0 | 139 978 | 2,614 |

Mốc không LVT trên cùng RTL ở `appendix/synth_soc_v2_core_compare/` và `docs/implementation/timing_results.md` mục 8. Công suất là Genus vectorless, chỉ để so tương đối.
