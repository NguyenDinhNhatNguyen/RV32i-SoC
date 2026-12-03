# BTB 16 entry so với 8 entry (V2-21)

So hiệu năng và diện tích của BTB 8 và 16 entry trên cả lõi 3 tầng (`rv32_core`) và lõi 5 tầng (`rv32_core5`). Ngày chạy: 03/12/2026, repo ở commit `4e454ee`. Kết quả cũ của lõi 3 tầng ở `btb_eval.md`.

## 1. Cách chạy

Trong container (`scripts/eda.sh run "..."`), mỗi cấu hình chạy riêng, không chạy song song trên cùng một bản checkout:

```sh
make bench-soc T='dhrystone coremark' CORE5=0 BTB_N=8
make bench-soc T='dhrystone coremark' CORE5=0 BTB_N=16
make bench-soc T='dhrystone coremark' CORE5=1
make bench-soc T='dhrystone coremark' CORE5=1 CORE5_DEFS=RV5_BTB_ENTRIES_DEFAULT=8
```

- Lõi 5 tầng mặc định BTB 16 entry, RAS 4 entry, `MEM_OVERLAP=0`.
- Cờ `-O2`, `strcpy` gốc, CoreMark 3 vòng, Dhrystone 500 lần. Đo trên `soc_top`.
- 16 lần chạy đều PASS. Dhrystone in "final values OK", CoreMark đúng CRC.

## 2. Hiệu năng trên `soc_top`

"Đoán đúng" là tỉ lệ lệnh nhánh, JAL, JALR không phải chuyển hướng, đếm trong vùng đo.

| Lõi | Bench | BTB 8 | BTB 16 | Lợi |
| --- | --- | --- | --- | --- |
| 3 tầng | Dhrystone rv32i (DMIPS/MHz) | 0,881 | 0,888 | +0,8 % |
| 3 tầng | Dhrystone rv32im (DMIPS/MHz) | 0,882 | 0,893 | +1,2 % |
| 3 tầng | CoreMark rv32i (CoreMark/MHz) | 1,260 | 1,272 | +1,0 % |
| 3 tầng | CoreMark rv32im (CoreMark/MHz) | 3,210 | 3,250 | +1,2 % |
| 5 tầng | Dhrystone rv32i (DMIPS/MHz) | 0,698 | 0,711 | +1,9 % |
| 5 tầng | Dhrystone rv32im (DMIPS/MHz) | 0,709 | 0,731 | +3,1 % |
| 5 tầng | CoreMark rv32i (CoreMark/MHz) | 1,054 | 1,080 | +2,5 % |
| 5 tầng | CoreMark rv32im (CoreMark/MHz) | 2,643 | 2,725 | +3,1 % |

Chi tiết số chu kỳ và redirect:

| Lõi | Bench | Chu kỳ BTB 8 | Chu kỳ BTB 16 | Redirect BTB 8 | Redirect BTB 16 | Đoán đúng BTB 8 | Đoán đúng BTB 16 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 3 tầng | Dhrystone rv32i | 323 022 | 320 527 | 24 004 | 21 509 | 63,6 % | 67,4 % |
| 3 tầng | Dhrystone rv32im | 322 521 | 318 531 | 21 503 | 17 513 | 64,2 % | 70,8 % |
| 3 tầng | CoreMark rv32i | 2 380 148 | 2 357 866 | 222 489 | 200 207 | 66,7 % | 70,0 % |
| 3 tầng | CoreMark rv32im | 934 641 | 923 206 | 48 268 | 36 833 | 72,8 % | 79,2 % |
| 5 tầng | Dhrystone rv32i | 407 531 | 400 046 | 22 504 | 20 009 | 65,9 % | 69,7 % |
| 5 tầng | Dhrystone rv32im | 401 528 | 389 558 | 20 003 | 16 013 | 66,7 % | 73,3 % |
| 5 tầng | CoreMark rv32i | 2 845 768 | 2 778 922 | 189 101 | 166 819 | 71,7 % | 75,0 % |
| 5 tầng | CoreMark rv32im | 1 135 255 | 1 100 950 | 43 054 | 31 619 | 75,7 % | 82,2 % |

- Số redirect giảm gần như nhau ở hai lõi.
- Lõi 3 tầng: mỗi redirect bớt được 1 chu kỳ.
- Lõi 5 tầng: mỗi redirect bớt được khoảng 3 chu kỳ (CoreMark rv32im: 11 435 redirect bớt 34 305 chu kỳ), vì nhánh giải quyết muộn hơn. Vì vậy BTB lớn có lợi gấp 2 đến 3 lần so với lõi 3 tầng.
- Số lõi 3 tầng khớp với `btb_eval.md` (lợi khoảng 1 %).

## 3. Diện tích

BTB ánh xạ trực tiếp. Mỗi entry có bit valid, tag `pc[31:IDX+2]`, đích `[31:2]`, bộ đếm 2 bit. BTB của lõi 5 tầng (`rv32_btb5`) thêm 1 bit call cho RAS.

| | BTB 8 | BTB 16 | Thêm |
| --- | --- | --- | --- |
| Flop BTB lõi 5 tầng (tính tay) | 8 × 61 = 488 | 16 × 60 = 960 | +472 |
| Lõi 5 tầng, Yosys + Nangate45 (`ENABLE_M=1`) | 41 553 µm², 3 134 flop | 45 496 µm², 3 606 flop | +3 943 µm² (+9,5 %) |
| Lõi 3 tầng, Yosys + Nangate45 (`btb_eval.md` mục 4) | 32 652 µm² | 37 189 µm² | +4 537 µm² (+13,9 %) |

- Số flop của Yosys khớp với tính tay (+472).
- Số Nangate45 chỉ để xem xu hướng. Số GPDK45 chính thức phải lấy từ Genus ở trường.
- Diện tích tính trên lõi. So với cả `soc_top` (cell chuẩn khoảng 60 000 µm² cộng 8 macro 64 000 µm² trên GPDK45), phần thêm nhỏ hơn nhiều.
- Chưa đo timing. Đường găng của lõi 5 tầng nằm ở bộ nhân (`sta_results.md`), của lõi 3 tầng từ macro IMEM tới `CEN`. Tra BTB là logic tổ hợp từ PC ở IF, cần xem lại nếu BTB 16 làm dài đường từ IMEM.

## 4. Kết luận

- **Lõi 3 tầng: giữ BTB 8.** BTB 16 chỉ lời khoảng 1 % nhưng thêm khoảng 14 % diện tích lõi. Kết luận giống `btb_eval.md`.
- **Lõi 5 tầng: BTB 16 có lý.** Lời 2 đến 3 % (CoreMark rv32im 2,643 lên 2,725) cho khoảng 9,5 % diện tích lõi. Lợi lớn hơn lõi 3 tầng vì mỗi lần đoán sai tốn nhiều chu kỳ hơn.
- BTB 16 không đổi được kết luận so sánh hai lõi ở `sta_results.md`. Lõi 5 tầng với BTB 16 vẫn có CoreMark/MHz 2,725, thấp hơn lõi 3 tầng BTB 8 (3,210) khoảng 15 %. Nếu nhóm giữ lõi 3 tầng thì V2-21 chỉ ảnh hưởng tới BTB của lõi đó (giữ 8 entry).
