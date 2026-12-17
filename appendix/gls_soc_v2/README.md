# GLS zero delay trên netlist V2 (09/12, Phát)

`bash scripts/gls_soc.sh` trên server (Xcelium), ảnh bộ nhớ build ở nhà trên commit `31de447`. Mỗi thư mục có `summary.txt` (dòng PASS của từng bài) và `gls_paths.log` (đường dẫn macro). Phân tích ở `docs/implementation/timing_results.md` mục 10.6.

| Thư mục | Netlist | Kết quả |
| --- | --- | --- |
| `c3` | V2-12 một lõi (`appendix/synth_soc_v2_12/`) | 79/79 PASS |
| `core1` | Hai lõi `CORE1=1` của Phúc (9 macro), chạy với `CORE1=1` | 85/85 PASS, gồm 6 bài `dual_*` |
