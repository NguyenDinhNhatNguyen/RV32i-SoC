# Tổng hợp so sánh lõi 3 tầng và lõi 5 tầng (V2)

Chạy `scripts/server_v2_batch.sh` trên server (script nội bộ, đã gỡ khỏi repo công khai), commit RTL 52adfcc, Genus ở `soc_top`.
Mỗi file `summary_all_batch*.md` là `summary_all.md` của một đợt chạy.

| File | Chu kỳ (ns) | Biến thể |
| --- | --- | --- |
| summary_all_batch1.md | 6,667 và 5,5 | core3, core5, core5_lfwd0, core5_ovl1 |
| summary_all_batch2.md | 5, 4,5 và 4,2 | core3, core5, core5_lfwd0 |
| summary_all_batch3.md | 4 và 3,8 | core5, core5_lfwd0 |

Report đầy đủ của bốn điểm chạy, mỗi thư mục có `area.rpt`, `power.rpt`, `timing_paths.rpt`:

| Thư mục | Đợt | Chu kỳ (ns) |
| --- | --- | --- |
| core3_p4.5 | 2 | 4,5 |
| core5_p4.5 | 2 | 4,5 |
| core5_p4 | 3 | 4 |
| core5_lfwd0_p4 | 3 | 4 |

Chu kỳ nhỏ nhất = chu kỳ + độ trượt (WNS âm). Phân tích ở `docs/implementation/timing_results.md` mục 8.

`power.rpt` của Genus không nạp SAIF, chỉ dùng để so tương đối giữa các bản.

Lưu ý: mục "Defines" của batch 1 và 2 in nguyên dòng `puts` do lỗi grep của script bản cũ.
Số WNS và diện tích không bị ảnh hưởng. Batch 3 đúng.
