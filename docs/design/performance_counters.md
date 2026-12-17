# Bộ đếm hiệu năng của lõi 5 tầng (V2-05)

Kiểm `ENABLE_HPM` của `rv32_core5` (đặc tả ở `docs/spec/core5.md` mục 7), rồi dùng bộ đếm để xem lõi 5 tầng mất chu kỳ ở đâu trong Dhrystone và CoreMark. Ngày chạy: 03/12/2026, repo ở commit `d420d62`.

## 1. Phần mềm đã đổi

- `fw/bench/common/bench.c`, `bench.h`: thêm nhánh `BENCH_HPM`.
  - `bench_start` và `bench_stop` đọc thêm `mhpmcounter3` đến `mhpmcounter6`.
  - `bench_report` in thêm dòng `BENCH <tên> hpm: mem ..., redirect ..., md_hazard ..., wfi ...`.
  - Lệnh đọc HPM nằm ngoài cặp đọc `mcycle`, `minstret`, nên số chu kỳ và số lệnh của vùng đo không đổi. Cửa sổ HPM rộng hơn vài lệnh.
  - Không có `-DBENCH_HPM` thì code giống hệt bản cũ.
- Chỉ build `BENCH_HPM` cho lõi 5 tầng có `ENABLE_HPM=1`. Lõi 3 tầng và lõi 5 tầng mặc định sẽ trap khi đọc HPM.
- RTL không đổi.

## 2. Kiểm chức năng

Trong container (`scripts/eda.sh run "..."`), mỗi lệnh chạy riêng:

```sh
make fw-core T=c5_hpm CORE5=1 CORE5_DEFS=RV5_ENABLE_HPM_DEFAULT=1
make fw-core T=c5_hpm CORE5=1
make fw-core isa-core CORE5=1 CORE5_DEFS=RV5_ENABLE_HPM_DEFAULT=1
make lint-core CORE5=1 CORE5_DEFS=RV5_ENABLE_HPM_DEFAULT=1
```

| Kiểm | Kết quả |
| --- | --- |
| `c5_hpm`, HPM bật (4 cấu hình M/W × 4 chế độ stall) | 16/16 PASS, chạy nhánh HPM đầy đủ (instret khoảng 360) |
| `c5_hpm`, HPM tắt (mặc định) | 16/16 PASS, chạy nhánh illegal (instret 99) |
| `fw-core` toàn bộ, HPM bật | 192/192 PASS |
| `isa-core` toàn bộ, HPM bật | 944/944 PASS |
| `lint-core`, HPM bật | PASS |

- `mhpmcounter4` (redirect) bằng đúng số redirect do `bench_soc_mon` đếm ở cả 4 bài. Ví dụ CoreMark rv32im: 31 619 và 31 619.
- `mhpmcounter6` (WFI) bằng 0 trong vùng đo, đúng vì bench không ngủ.

## 3. Lõi 5 tầng mất chu kỳ ở đâu

Cách chạy:

```sh
rm -rf tb/core/out/bench_soc
make bench-soc T='dhrystone coremark' CORE5=1 CORE5_DEFS=RV5_ENABLE_HPM_DEFAULT=1 \
     BENCH_OPT='-O2 -DBENCH_HPM'
```

Cấu hình lõi 5 tầng mặc định: BTB 16, RAS 4, `LOAD_FWD=1`, `MEM_OVERLAP=0`. Cờ `-O2`, `strcpy` gốc, CoreMark 3 vòng, Dhrystone 500 lần, đo trên `soc_top`. Cả 4 bài PASS.

| Bench | Chu kỳ | instret | HPM3 bộ nhớ | HPM5 MUL/DIV, hazard | HPM4 redirect | 3 × redirect |
| --- | --- | --- | --- | --- | --- | --- |
| Dhrystone rv32i | 400 043 | 282 521 | 44 502 | 13 006 | 20 008 | 60 024 |
| Dhrystone rv32im | 392 549 | 267 521 | 44 002 | 30 006 | 17 010 | 51 030 |
| CoreMark rv32i | 2 778 923 | 2 154 016 | 59 219 | 65 241 | 166 819 | 500 457 |
| CoreMark rv32im | 1 100 951 | 854 542 | 58 133 | 93 429 | 31 619 | 94 857 |

- Ở cả 4 bài: **chu kỳ = instret + HPM3 + HPM5 + 3 × HPM4**, lệch đúng 10 chu kỳ (do cửa sổ HPM rộng hơn vùng đo). Ba bộ đếm giải thích hết số chu kỳ dư.
- Mỗi redirect tốn đúng 3 chu kỳ. Lõi 3 tầng chỉ tốn 1.
- HPM5 của CoreMark rv32im trừ đi rv32i ra 28 188, đúng bằng số lệnh MUL (`v2_cpi_estimate.md` mục 4). Vậy MUL tốn 1 chu kỳ như lõi 3 tầng, phần còn lại 65 241 là chờ toán hạng (chủ yếu load-use, ước lượng ở V2-01 là 65 235).

Tỉ lệ phần chu kỳ dư (ngoài 1 chu kỳ mỗi lệnh):

| Bench | Chu kỳ dư | Redirect | MUL/DIV, hazard | Bộ nhớ |
| --- | --- | --- | --- | --- |
| Dhrystone rv32i | 117 522 | 51 % | 11 % | 38 % |
| CoreMark rv32im | 246 409 | 38 % | 38 % | 24 % |

### 3.1 So với lõi 3 tầng

Lõi 3 tầng (BTB 8) trên `soc_top` cũng tách được như vậy: chu kỳ = instret + redirect + MUL + stall SB/SH, không có load-use.

| CoreMark rv32im | Lõi 3 tầng | Lõi 5 tầng | Thêm |
| --- | --- | --- | --- |
| Redirect | 48 268 × 1 = 48 268 | 31 619 × 3 = 94 857 | +46 589 |
| Chờ toán hạng (load-use) | 0 | 65 241 | +65 241 |
| MUL | 28 188 | 28 188 | 0 |
| Bộ nhớ | 3 647 (SB/SH) | 58 133 | +54 486 |
| Tổng chu kỳ | 934 641 | 1 100 951 | +166 310 |

Với Dhrystone rv32i, lõi 5 tầng thêm 77 021 chu kỳ: redirect +36 020, load-use +13 006, bộ nhớ +28 002.

## 4. Thử `MEM_OVERLAP=1`

HPM3 lớn hơn nhiều so với stall SB/SH của `soc_top`. Với `MEM_OVERLAP=0` (R04 H3.1), MEM không gửi request khi WB còn giữ một giao dịch, nên hai lệnh load/store liền nhau tốn thêm 1 chu kỳ. Chạy lại với `CORE5_DEFS='RV5_ENABLE_HPM_DEFAULT=1 RV5_MEM_OVERLAP_DEFAULT=1'`, cả 4 bài PASS:

| Bench | HPM3, overlap 0 | HPM3, overlap 1 | Chu kỳ, overlap 0 | Chu kỳ, overlap 1 | Hiệu năng |
| --- | --- | --- | --- | --- | --- |
| Dhrystone rv32i | 44 502 | 16 500 | 400 043 | 372 043 | 0,711 lên 0,765 DMIPS/MHz (+7,6 %) |
| Dhrystone rv32im | 44 002 | 16 500 | 392 549 | 365 049 | 0,725 lên 0,780 DMIPS/MHz (+7,6 %) |
| CoreMark rv32i | 59 219 | 3 647 | 2 778 923 | 2 723 353 | 1,080 lên 1,102 CoreMark/MHz (+2,0 %) |
| CoreMark rv32im | 58 133 | 3 647 | 1 100 951 | 1 046 467 | 2,725 lên 2,867 CoreMark/MHz (+5,2 %) |

- Với overlap, HPM3 chỉ còn đúng stall SB/SH của `soc_top` (16 500 và 3 647). Phần chờ thêm biến mất.
- Tỉ lệ chu kỳ so với lõi 3 tầng giảm: CoreMark rv32im từ 1,178 xuống 1,120, Dhrystone rv32i từ 1,239 xuống 1,152.
- Theo `docs/implementation/timing_results.md` mục 8, lõi 3 tầng tổng hợp tới khoảng 4,80 ns. Lõi 5 tầng cần 4,29 ns (CoreMark) hoặc 4,17 ns (Dhrystone) trở xuống mới thắng (tính). Lõi 5 tầng hiện dừng ở khoảng 4,5 ns vì bộ nhân, nên vẫn chậm hơn khoảng 5 % (CoreMark) và 8 % (Dhrystone), so với 9 % và 14 % khi không có overlap.
- `MEM_OVERLAP=1` mới tổng hợp tới 5,5 ns (WNS +0,1 ps). Đường găng ở 4,5 ns là bộ nhân, nhưng chưa có số để chắc overlap không làm dài đường từ `d_rsp_valid` tới `d_req_valid`.

## 5. Diện tích

Yosys + Nangate45, `rv32_core5`, `ENABLE_M=1`, BTB 16:

| | `ENABLE_HPM=0` | `ENABLE_HPM=1` | Thêm |
| --- | --- | --- | --- |
| Diện tích | 45 496 µm² | 48 699 µm² | +3 203 µm² (+7,0 %) |
| Flop | 3 606 | 3 872 | +266 |

- 4 bộ đếm 64 bit là 256 flop, phần còn lại là `mcountinhibit`.
- Số Nangate45 chỉ để xem xu hướng. Số GPDK45 phải lấy từ Genus ở trường.

## 6. Kết luận và đề xuất

- `ENABLE_HPM=1` chạy đúng: test riêng, regression đầy đủ và lint đều PASS. HPM4 khớp với monitor của testbench.
- Ba bộ đếm giải thích hết chu kỳ dư của lõi 5 tầng. So với lõi 3 tầng, lõi 5 tầng mất thêm ở ba chỗ gần bằng nhau: redirect (3 chu kỳ thay vì 1), load-use và bộ nhớ.
- **Giữ `ENABLE_HPM=0` khi sign-off.** HPM thêm khoảng 7 % diện tích lõi. Dùng HPM khi mô phỏng để đo. Nếu muốn giữ trên chip thì có thể thu bộ đếm còn 32 bit (chưa làm).
- **Gửi người làm lõi (V2-17):**
  - `MEM_OVERLAP=1` lấy lại 2 đến 7,6 % hiệu năng mà không thêm diện tích. Cần tổng hợp ở 4,5 ns để xem timing.
  - Load-use (65 241 chu kỳ ở CoreMark) và phạt redirect 3 chu kỳ là hai phần còn lại. Hai phần này phụ thuộc cấu trúc pipeline, khó gỡ.
- Mục 5 của `v2_cpi_estimate.md` ước lượng sai chủ yếu vì không tính stall bộ nhớ của `MEM_OVERLAP=0` và giả định mỗi redirect tốn 2 chu kỳ thay vì 3.

## 7. Giới hạn

- Build `BENCH_HPM` làm `.text` dài thêm 152 B (Dhrystone) và 168 B (CoreMark). Dhrystone rv32im vì vậy có 17 010 redirect thay vì 16 013 (địa chỉ nhánh đổi, BTB đụng index khác), nên 0,725 DMIPS/MHz ở đây thấp hơn 0,731 ở `docs/design/branch_prediction.md`. Ba bài còn lại lệch không quá 3 chu kỳ. So `MEM_OVERLAP` chỉ trong cùng build `BENCH_HPM`.
- Chưa đo timing của HPM và của `MEM_OVERLAP=1` ở 4,5 ns.
- Conformal so `rv32_csr` khi `ENABLE_HPM=0` (`core5.md` mục 7) chưa chạy. Yosys đã chứng minh tương đương.
