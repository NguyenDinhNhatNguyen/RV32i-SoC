# Cờ -O3 và strcpy theo word (V2-16)

Đo ảnh hưởng của cờ biên dịch `-O3` và hàm `strcpy` chép theo word lên Dhrystone và CoreMark. Chạy trên `soc_top` (`make bench-soc`) với cả lõi 3 tầng và lõi 5 tầng. Ngày chạy: 02/12/2026, repo ở commit `15d538c`.

## 1. Phần mềm đã đổi

- `fw/bench/common/bench.c`: thêm nhánh `BENCH_STR_WORD` trong `strcpy`.
  - Chép từng word khi cả `src` và `dst` thẳng hàng 4 byte và word không chứa byte 0.
  - Kiểm byte 0 bằng `(w - 0x01010101) & ~w & 0x80808080`.
  - Word chứa byte 0 thì chép phần cuối từng byte như cũ, nên không ghi quá cuối chuỗi.
  - Không có `-DBENCH_STR_WORD` thì `strcpy` giống hệt bản cũ.
- `memset`, `strcmp`, `memcpy` không đổi.
- Mã nguồn Dhrystone và CoreMark không đổi.

## 2. Cách chạy

Trong container (`scripts/eda.sh run "..."`):

```sh
rm -rf tb/core/out/bench_soc
make bench-soc T='dhrystone coremark' CORE5=0 BENCH_OPT='-O2 -DBENCH_STR_WORD'
```

- `CORE5=1` chạy với lõi 5 tầng.
- `BENCH_OPT` đặt trên dòng lệnh thay được cờ `-O2` mặc định. CoreMark in lại cờ này trong log.
- **Phải xoá `tb/core/out/bench_soc` mỗi lần đổi cờ.** File ELF không phụ thuộc vào cờ, nên không xoá thì make dùng lại bản cũ.
- Với `-O3`, CoreMark không link được (mục 4) và make dừng. Dùng `make -k` để Dhrystone vẫn build, rồi chạy riêng bằng `scripts/bench_soc_run.sh`.

## 3. Kết quả Dhrystone (500 lần)

Cột "Stall SB/SH" là số chu kỳ chờ của lệnh ghi byte và nửa word vào DMEM, do `bench_soc_mon` đếm.

| ISA | Lõi | Cờ | strcpy | .text (B) | instret | Chu kỳ | CPI | Stall SB/SH | DMIPS/MHz |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| rv32i | 3 tầng | -O2 | byte | 6 904 | 282 521 | 323 022 | 1,143 | 16 500 | **0,881** |
| rv32i | 3 tầng | -O2 | word | 7 020 | 250 521 | 278 521 | 1,112 | 2 500 | 1,022 |
| rv32i | 3 tầng | -O3 | byte | 9 196 | 282 021 | 321 525 | 1,140 | 16 500 | 0,885 |
| rv32i | 3 tầng | -O3 | word | 9 312 | 250 021 | 277 024 | 1,108 | 2 500 | 1,027 |
| rv32im | 3 tầng | -O2 | byte | 6 568 | 267 521 | 322 521 | 1,206 | 16 500 | **0,882** |
| rv32im | 3 tầng | -O2 | word | 6 684 | 235 521 | 278 020 | 1,180 | 2 500 | 1,024 |
| rv32im | 3 tầng | -O3 | byte | 8 948 | 267 021 | 320 523 | 1,200 | 16 500 | 0,888 |
| rv32im | 3 tầng | -O3 | word | 9 064 | 235 021 | 276 521 | 1,177 | 2 500 | 1,029 |
| rv32i | 5 tầng | -O2 | byte | 6 904 | 282 521 | 400 046 | 1,416 | 16 500 | **0,711** |
| rv32i | 5 tầng | -O2 | word | 7 020 | 250 521 | 362 043 | 1,445 | 2 500 | 0,786 |
| rv32i | 5 tầng | -O3 | byte | 9 196 | 282 021 | 400 046 | 1,418 | 16 500 | 0,711 |
| rv32i | 5 tầng | -O3 | word | 9 312 | 250 021 | 362 043 | 1,448 | 2 500 | 0,786 |
| rv32im | 5 tầng | -O2 | byte | 6 568 | 267 521 | 389 558 | 1,456 | 16 500 | **0,731** |
| rv32im | 5 tầng | -O2 | word | 6 684 | 235 521 | 354 546 | 1,505 | 2 500 | 0,803 |
| rv32im | 5 tầng | -O3 | byte | 8 948 | 267 021 | 391 043 | 1,464 | 16 500 | 0,728 |
| rv32im | 5 tầng | -O3 | word | 9 064 | 235 021 | 354 534 | 1,509 | 2 500 | 0,803 |

Số in đậm là cấu hình chuẩn (`-O2`, `strcpy` gốc). Dòng lõi 3 tầng `-O2` byte khớp với `docs/evaluation/benchmarks.md`. Cả 16 lần chạy in "final values OK".

## 4. Kết quả CoreMark (3 vòng)

| ISA | Lõi | Cờ | strcpy | .text (B) | Chu kỳ | CPI | CoreMark/MHz |
| --- | --- | --- | --- | --- | --- | --- | --- |
| rv32i | 3 tầng | -O2 | byte và word | 15 272 / 15 392 | 2 380 148 | 1,105 | 1,260 |
| rv32im | 3 tầng | -O2 | byte và word | 14 232 / 14 352 | 934 641 | 1,094 | 3,210 |
| rv32i | 5 tầng | -O2 | byte và word | 15 272 / 15 392 | 2 778 922 | 1,290 | 1,080 |
| rv32im | 5 tầng | -O2 | byte và word | 14 232 / 14 352 | 1 100 950 | 1,288 | 2,725 |
| rv32i | cả hai | -O3 | cả hai | tràn IMEM 4 868 B | | | |
| rv32im | cả hai | -O3 | cả hai | tràn IMEM 3 804 B | | | |

- CoreMark không gọi `strcpy` trong vùng đo, nên hai bản `strcpy` cho số giống hệt nhau.
- Với `-O3`, code CoreMark cần khoảng 21,3 KB (rv32i) và 20,2 KB (rv32im). IMEM0 của V1 và V2 chỉ có 16 KB (`docs/spec/v2_map.md`), nên không chạy được trên `soc_top`.

## 5. Nhận xét

- **strcpy theo word có lợi lớn cho Dhrystone.**
  - Lõi 3 tầng: 0,881 lên 1,022 DMIPS/MHz (tăng 16 %).
  - Lõi 5 tầng: 0,711 lên 0,786 (tăng 11 %).
  - Mỗi lần chạy bớt 64 lệnh và bớt 28 lệnh ghi byte (33 còn 5).
  - Phần cứng không đổi, CoreMark không bị ảnh hưởng.
- **-O3 gần như không có lợi.**
  - Dhrystone lõi 3 tầng chỉ tăng 0,5 %. Lõi 5 tầng không tăng, bản rv32im còn giảm nhẹ (0,731 xuống 0,728).
  - Code Dhrystone to thêm khoảng 33 %, và CoreMark không vừa IMEM 16 KB.
- **Đề xuất:** giữ `-O2`, không dùng `-O3`. Dùng `strcpy` theo word nếu nhóm đồng ý.
- **Cách báo số:**
  - Số chính thức vẫn là `-O2`, `strcpy` gốc (0,881 và 0,882 DMIPS/MHz), để so được với số cũ và số công bố.
  - Số dùng `strcpy` theo word phải báo riêng kèm ghi chú "strcpy tối ưu theo word". Kết quả Dhrystone phụ thuộc nhiều vào thư viện chuỗi.

## 6. Ghi chú cho lõi 5 tầng

- Ngoài phạm vi V2-16, nhưng bảng cho thấy lõi 5 tầng hiện chậm hơn rõ so với ước lượng ở `v2_cpi_estimate.md`.
  - Dhrystone có CPI 1,416 trên `soc_top`, so với 1,143 của lõi 3 tầng.
  - Ước lượng ở `v2_cpi_estimate.md` cho Dhrystone rv32i trên `tb_core` nằm trong khoảng 1,13–1,27.
- Với CPI này, lõi 5 tầng cần trên khoảng 124 MHz (Dhrystone) và 118 MHz (CoreMark rv32im) mới hơn V1 ở 100 MHz (tính từ tỉ lệ chu kỳ).
- Nên báo cho người làm lõi (V2-17) xem chỗ mất chu kỳ trong Dhrystone.
