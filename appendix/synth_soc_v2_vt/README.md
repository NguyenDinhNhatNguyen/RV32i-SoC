# Genus `soc_top` với HVT và LVT ở 6,667 ns (09/12, Phát, V2-20)

Cùng RTL (`31de447`) và chu kỳ với `appendix/synth_soc_v2_12/` (thư viện chuẩn). Phân tích ở `docs/implementation/timing_results.md` mục 10.5.

| Thư mục | Thư viện thêm | `SYN_LEAKAGE` | Cell đổi loại | WNS (ps) | Gồm macro (µm²) | Leakage (mW) | Tổng Genus (mW) |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `hvt_p6p667` | `gsclib045_hvt` slow | 1 | 19 305 HVT | 0,0 | 133 068 | 0,0106 | 0,888 |
| `lvt_p6p667` | `gsclib045_lvt` slow | 0 | 20 715 LVT | +0,4 | 126 288 | 0,0164 | 1,139 |

Mốc thư viện chuẩn: 128 419 µm², leakage 0,0110 mW, tổng 1,092 mW. Công suất là Genus vectorless, chỉ để so tương đối.
