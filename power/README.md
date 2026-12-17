# Phân tích công suất và IR drop (Voltus)

| File | Nội dung |
| --- | --- |
| `ir_static.tcl` | IR drop tĩnh của `soc_top` trong Innovus/Voltus, theo Lab 06 mục 3.2 (LEC-04) |
| `run_ir.sh` | Chạy `ir_static.tcl` bằng `innovus -batch` và tóm tắt kết quả. `IR_EM=1` bật thêm EM dòng trung bình (V2-10, không có giới hạn EM trong PDK, `docs/implementation/ir_drop.md` mục 9) |
| `ir_dyn.tcl` | IR drop động không vector (`dynamic_vectorless`, `era_dynamic`) của `soc_top` (V2-10) |
| `run_ir_dyn.sh` | Chạy `ir_dyn.tcl` bằng `innovus -batch`, dùng lại file nguồn của `run_ir.sh` |
| `voltus_collect.sh` | Chỉ đọc: thu thập đường dẫn database, thư viện và QRC trên server |
| `run_power_post.sh`, `power_post.tcl` | PWR-02: công suất sau layout theo testcase (SPEF của `_p9`, SAIF của PWR-01). Chạy `bash power/run_power_post.sh`, bảng ở `power/run_post/summary.md` |

Cách chạy, kết quả 20/11, sign-off trên layout cuối 26/11, IR động (mục 10) và giới hạn: `docs/implementation/ir_drop.md`. Công suất theo testcase (PWR-01, PWR-02) dùng SAIF từ GLS, xem `docs/implementation/power_results.md`. Thư mục `run*/` bị ignore.
