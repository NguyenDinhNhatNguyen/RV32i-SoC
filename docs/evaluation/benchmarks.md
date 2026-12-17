# Benchmark trên soc_top (EVA-01)

Đo CPI, DMIPS/MHz, CoreMark/MHz của core khi chạy trong `soc_top` (bus, SRAM macro, APB), so với `tb_core` ở `docs/evaluation/benchmarks.md`. Đo thêm speedup của accelerator nhân ma trận so với phần mềm.
Tất cả chạy bằng Icarus trên `tb/soc/tb_soc.v`, không sửa RTL hay testbench của SoC.

## Cách chạy

```sh
git submodule update --init --recursive   # lần đầu, lấy riscv-tests và coremark
make bench-soc                            # 6 lần chạy song song, khoảng 15 phút
make bench-soc T=accel_bench              # chỉ phần accelerator, khoảng 2 phút
make bench-soc T=dhrystone                # chỉ Dhrystone
```

Log ở `tb/core/out/bench_soc/<tên>.<cấu hình>.log`. Dòng `BENCH` là kết quả đo. `tb_soc` chạy khoảng 5 000 chu kỳ mỗi giây khi chạy một mình (đo 27/10/2026: Dhrystone rv32i trên `soc_top`, 414 120 chu kỳ trong 79 s, Icarus 12.0 trong WSL). Chạy song song thì chậm hơn, nên CoreMark rv32i (khoảng 2,7 triệu chu kỳ) mất khoảng 9 đến 12 phút.

## Kết quả trên RTL chốt (12/11/2026, VER-06)

Đo lại trên `main` ở commit `6f02f2b`, trước RTL freeze 15/11. So với lần đo 26/10 ở các mục dưới, có hai thay đổi:

- RTL: BTB 8 entry bật mặc định (`ENABLE_BTB=1`, D-041), nhận ngắt ngay sau khi ghi MIE (D-038), `soc_top` có thêm SPI, PWM, I2C và DMA.
- Công cụ: Docker của nhóm, GCC 16.1 và Icarus 14. Lần trước dùng GCC 13.2 nên chương trình sinh ra khác, số lệnh khác.

Lệnh chạy:

```sh
scripts/eda.sh run "make bench-core"
scripts/eda.sh run "make bench-soc"
```

Cả 10 lần chạy đều PASS. CoreMark tự kiểm CRC đúng, Dhrystone kiểm giá trị cuối đúng, accelerator khớp phần mềm (checksum `52119321`). Output đầy đủ ở `appendix/ver06_bench/`.

Chu kỳ và số lệnh trong vùng đo (`mcycle`, `minstret`):

| Benchmark | Cấu hình | Lệnh | Chu kỳ `tb_core` | CPI `tb_core` | Chu kỳ `soc_top` | CPI `soc_top` | Hiệu năng `soc_top` |
| --- | --- | ---: | ---: | ---: | ---: | ---: | --- |
| Dhrystone, 500 lần | rv32i, M0W1 | 282 521 | 306 522 | 1,085 | 323 022 | 1,143 | 0,881 DMIPS/MHz |
| Dhrystone, 500 lần | rv32im, M1W1 | 267 521 | 306 021 | 1,144 | 322 521 | 1,206 | 0,882 DMIPS/MHz |
| CoreMark, 3 vòng | rv32i, M0W1 | 2 154 015 | 2 376 501 | 1,103 | 2 380 148 | 1,105 | 1,260 CoreMark/MHz |
| CoreMark, 3 vòng | rv32im, M1W1 | 854 541 | 930 994 | 1,089 | 934 641 | 1,094 | 3,210 CoreMark/MHz |

Trên `tb_core` (bộ nhớ không wait state): Dhrystone 0,928 và 0,930 DMIPS/MHz, CoreMark 1,262 và 3,222 CoreMark/MHz.

Kiểm tra chéo:

- Số lệnh trên `soc_top` bằng đúng `tb_core` ở cả 4 lần chạy, nên chuỗi lệnh giống hệt.
- Phần chu kỳ chênh bằng đúng số chu kỳ dừng do SB/SH mà `bench_soc_mon` đếm: 16 500 với Dhrystone, 3 647 với CoreMark. Lấy lệnh không bị chặn lần nào, không có truy cập APB trong vùng đo. Giống kết luận ngày 26/10.
- BTB đoán đúng 63,6 đến 72,8% lệnh nhảy (dòng `branch` trong log). Đây là lý do CPI giảm so với 26/10.

Accelerator 16 × 16 trên `soc_top`:

| Cấu hình | sw | poll | irq | Speedup poll | Speedup irq |
| --- | ---: | ---: | ---: | ---: | ---: |
| rv32i, M0W1 | 505 265 | 21 855 | 24 526 | 23,12× | 20,60× |
| rv32im, M1W1 | 35 218 | 21 896 | 24 502 | 1,61× | 1,44× |

Mỗi phép nhân khối tốn 230 chu kỳ (nạp A, B 35, START tới DONE 23, đọc C 166, xoá DONE 6). Speedup thấp hơn 26/10 một chút vì BTB làm bản phần mềm nhanh hơn nhiều hơn bản accelerator.

Kích thước, so với IMEM và DMEM 16 KB:

| Chương trình | `.text` (IMEM) | DMEM đã dùng, chưa tính stack |
| --- | ---: | ---: |
| Dhrystone rv32i | 6 904 B | 12 396 B |
| Dhrystone rv32im | 6 568 B | 12 396 B |
| CoreMark rv32i | 15 272 B | 4 492 B |
| CoreMark rv32im | 14 232 B | 4 492 B |
| accel_bench rv32i | 5 808 B | 4 440 B |

SRAM đủ cho cả hai benchmark. CoreMark rv32i chỉ còn khoảng 1,1 KB IMEM. Dhrystone còn khoảng 4 KB DMEM cho stack.

Số liệu ở các mục dưới là lần đo 26/10 (GCC 13.2, chưa có BTB). Giữ lại để so sánh, phần giải thích vẫn đúng.

## Cách đo

- Cùng mã nguồn và cờ dịch với `bench-core` (GCC 13.2 ngày 26/10, GCC 16.1 từ 12/11, `-O2`). Bản `rv32i` chạy trên `ENABLE_M=0`, bản `rv32im` chạy trên `ENABLE_M=1`, cả hai có `ENABLE_WFI_SLEEP=1`.
- Thêm `-DBENCH_SOC`: `crt0.S` đặt UART `BAUDDIV = 1` (16 chu kỳ mỗi bit) cho mô phỏng nhanh, và chờ UART gửi hết rồi mới ghi `tohost`. `bench_putchar` chờ khi TX FIFO đầy. Phần in nằm ngoài vùng đo.
- Chu kỳ và số lệnh lấy từ `mcycle`/`minstret` trong vùng đo, giống `bench-core`.
- `scripts/bench_soc_mon.v` là module theo dõi biên dịch cùng `tb_soc` (gốc mô phỏng thứ hai, không sửa `tb_soc`). Nó đếm trong vùng đo số chu kỳ bus dữ liệu dừng, số lệnh SB/SH, số chu kỳ lấy lệnh bị chặn và số truy cập APB. Kết quả ở dòng `BENCH soc region`.
- `soc_top` không có tham số bật tắt wait state. Wait state duy nhất của bộ nhớ là đọc–sửa–ghi của SB/SH ở `sram_wrap` (1 chu kỳ, vì macro GPDK45 không có chân ghi theo byte). Vì vậy cấu hình "không wait state" là `tb_core` (bộ nhớ lý tưởng, chạy cùng chuỗi lệnh), cấu hình "có wait state" là `soc_top`.

## Kết quả CPI (26/10/2026)

`make bench-soc` và `make bench-core` in nhãn `<chương trình> on <cấu hình>` trên mỗi dòng kết quả, ví dụ `[dhrystone_rv32im on M1W1]`.

| Benchmark | Cấu hình | Chu kỳ, `tb_core` (không wait state) | Chu kỳ, `soc_top` | Lệnh | CPI `tb_core` | CPI `soc_top` |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Dhrystone, 500 lần | rv32i, ENABLE_M=0 | 339 028 | 355 528 | 291 528 | 1,163 | 1,220 |
| Dhrystone, 500 lần | rv32im, ENABLE_M=1 | 339 028 | 355 528 | 276 528 | 1,226 | 1,286 |
| CoreMark, 3 vòng | rv32i, ENABLE_M=0 | 2 693 735 | 2 697 382 | 2 239 763 | 1,203 | 1,204 |
| CoreMark, 3 vòng | rv32im, ENABLE_M=1 | 1 085 261 | 1 088 908 | 939 989 | 1,155 | 1,158 |

| Benchmark | Cấu hình | `tb_core` | `soc_top` |
| --- | --- | --- | --- |
| Dhrystone | rv32i và rv32im | 0,839 DMIPS/MHz (1474 Dhrystone/s/MHz) | 0,800 DMIPS/MHz (1406 Dhrystone/s/MHz) |
| CoreMark | rv32i | 1,114 CoreMark/MHz | 1,112 CoreMark/MHz |
| CoreMark | rv32im | 2,764 CoreMark/MHz | 2,755 CoreMark/MHz |

CoreMark tự kiểm CRC đúng ở cả 2 bản (seedcrc 0xe9f5, list 0xe714, matrix 0x1fd7, state 0x8e3a). Dhrystone kiểm giá trị cuối đúng.

## Giải thích chênh lệch

Số lệnh trên `soc_top` bằng đúng `tb_core`, nên chuỗi lệnh giống hệt. Toàn bộ phần chênh là chu kỳ dừng của bus, và module theo dõi đếm được đúng bằng phần chênh:

| Benchmark | Chu kỳ thêm | SB/SH trong vùng đo | Chu kỳ dừng bus dữ liệu | Lấy lệnh bị chặn | APB |
| --- | ---: | ---: | ---: | ---: | ---: |
| Dhrystone (cả 2 bản) | 16 500 (+4,9%) | 16 500 | 16 500 | 0 | 0 |
| CoreMark (cả 2 bản) | 3 647 (+0,1% và +0,3%) | 3 647 | 3 647 | 0 | 0 |

- **Wait state SB/SH:** mỗi lệnh SB hoặc SH vào DMEM tốn thêm đúng 1 chu kỳ. Dhrystone có 33 lệnh ghi byte mỗi lần chạy: 31 ở `strcpy` (chép chuỗi 30 ký tự và byte 0 cuối, từng byte), 1 ở `Proc_4`, 1 ở `Proc_5` (đếm từ vết lệnh của `tb_core`). Vì vậy chậm 4,9% và DMIPS/MHz giảm từ 0,839 xuống 0,800. Đây là chi phí thật của phần cứng (macro không có chân ghi byte), không phải lỗi đo. CoreMark gần như chỉ ghi word nên chỉ chậm 0,1 đến 0,3%.
- **Dhrystone M=0 và M=1 cùng số chu kỳ:** trùng hợp, giải thích ở `docs/evaluation/benchmarks.md`. Trên `soc_top` cả hai cùng thêm 16 500 chu kỳ SB/SH nên vẫn trùng nhau (355 528).
- **Bus:** `sys_bus` không thêm chu kỳ cho đọc và ghi word vào SRAM, giống bộ nhớ lý tưởng của `tb_core`.
- **Lấy lệnh:** 0 chu kỳ bị chặn, vì `.rodata` nằm ở DMEM (`fw/common/link.ld`). Không có lệnh đọc dữ liệu nào vào IMEM để tranh cổng với lấy lệnh.
- **APB:** benchmark không truy cập ngoại vi trong vùng đo. APB chỉ ảnh hưởng tới phần accelerator bên dưới.

Muốn bỏ chênh lệch của Dhrystone thì dùng `strcpy` theo word khi địa chỉ thẳng hàng. Phần cứng không cần đổi, vì macro không có chân ghi byte.

## Speedup accelerator

Bài toán `fw/bench/accel_bench.c`: C = A × B với A, B là ma trận 16 × 16 int8 có dấu (đúng kiểu dữ liệu của lõi Lab 2), C là int32. Ba bản:

- **sw:** 3 vòng `for` bằng C. Bản rv32i nhân bằng hàm mềm của libgcc, bản rv32im dùng lệnh MUL.
- **poll:** chia thành khối 4 × 4, mỗi khối C cộng dồn 4 phép nhân khối trên accelerator (64 phép nhân khối). Mỗi phép: ghi 4 word A và 4 word B qua APB, ghi START, chờ `STATUS.DONE`, đọc 16 word C và cộng dồn, ghi 1 để xoá DONE.
- **irq:** như poll nhưng ghi CTRL = START | IRQ_EN và chờ bằng WFI. Ngắt đi qua IRQC bit 1. Handler kiểm `mcause = 0x8000000B` và `PENDING` bit 1, xoá DONE ở accelerator rồi `mret`.

Hai bản accelerator ra kết quả giống hệt bản phần mềm (so cả 256 phần tử, checksum `52119321`). Bản irq nhận đúng 64 ngắt.

| Cấu hình | sw | poll | irq | Speedup poll | Speedup irq |
| --- | ---: | ---: | ---: | ---: | ---: |
| rv32i, ENABLE_M=0 | 577 522 | 23 046 | 25 471 | 25,06× | 22,67× |
| rv32im, ENABLE_M=1 | 39 039 | 23 100 | 25 458 | 1,69× | 1,53× |

Đơn vị là chu kỳ cho cả phép nhân 16 × 16.

Chu kỳ của một phép nhân khối (poll, đo bằng `mcycle`, mỗi số gồm 1 lệnh `csrr`):

| Bước | Chu kỳ | Ghi chú |
| --- | ---: | --- |
| Nạp A và B | 41 | 8 lệnh đọc DMEM và 8 lệnh ghi APB |
| START tới DONE | 24 | Accelerator tính 12 chu kỳ, phần còn lại là ghi START và đọc STATUS qua APB |
| Đọc C và cộng dồn | 164 | 16 lệnh đọc APB, khoảng 10 chu kỳ mỗi word |
| Xoá DONE | 6 | 1 lệnh ghi APB |
| Tổng | 235 | |

Nhận xét:

- Accelerator chỉ tính 12 chu kỳ trên 235 chu kỳ của mỗi khối. Khoảng 95% thời gian là chuyển dữ liệu qua APB. Riêng đọc 16 word C đã chiếm 70%.
- Với rv32i, phần mềm phải gọi hàm nhân mềm (khoảng 140 chu kỳ mỗi phép nhân–cộng) nên accelerator nhanh hơn 25 lần dù tốn phí APB.
- Với rv32im, lệnh MUL làm phần mềm chỉ còn khoảng 9,5 chu kỳ mỗi phép nhân–cộng, nên accelerator chỉ nhanh hơn 1,69 lần. Nếu bỏ hết phí APB (64 × 12 = 768 chu kỳ) thì giới hạn trên khoảng 51 lần.
- Bản irq chậm hơn poll khoảng 37 chu kỳ mỗi khối: vào trap, handler (xoá DONE và đọc `PENDING` qua APB), `mret`, thức dậy sau WFI. Đổi lại, lõi ngủ trong lúc chờ và có thể làm việc khác. Vòng chờ là `csrc MIE`, kiểm cờ, `wfi`, `csrs MIE`, không race, nhờ core nhận ngắt ngay ở lệnh sau `csrs mstatus` (D-038).
- Số truy cập APB khớp với tính tay. Poll: 64 × (8 + 1 + 16 + 1) cộng 192 lần đọc STATUS = 1856. Irq: 64 × (8 + 1 + 16) cộng 3 truy cập của handler mỗi lần = 1792.
- Bản accelerator còn 1024 lệnh SB (xoá mảng cộng dồn bằng `memset` từng byte của `bench.c`), tốn 1024 chu kỳ wait state, khoảng 4% thời gian.

Hướng tăng speedup: bộ đệm C đọc được nhiều phần tử mỗi lần đọc (gói 2 kết quả 16 bit vào 1 word nếu đủ), hoặc DMA chép C về DMEM. Cả hai cần đổi RTL accelerator hoặc thêm DMA.

## Giới hạn đo

- Mô phỏng RTL bằng Icarus, chưa tính trễ thật của macro và dây. Tần số chính thức lấy từ Genus và Innovus.
- CoreMark chỉ chạy 3 vòng (luật chính thức cần ít nhất 10 giây), nên đây chưa phải điểm CoreMark chính thức. Dòng `ERROR! Must execute for at least 10 secs` là bình thường. `scripts/bench_soc_run.sh` bỏ qua dòng này giống `bench-core`.
- `soc_top` không có tham số tắt wait state, nên so sánh "không wait state" dùng `tb_core`. Hai bên chạy đúng cùng số lệnh, nên so sánh vẫn công bằng.
- Vùng đo của module theo dõi tính từ lệnh `csrr minstret` này tới lệnh kia, nên nhiều hơn số `mcycle` của firmware 3 chu kỳ.
- `BAUDDIV = 1` chỉ dùng cho mô phỏng. Phần in nằm ngoài vùng đo nên không ảnh hưởng kết quả.
- Phép nhân 16 × 16 được chọn để vừa IMEM và DMEM 16 KB và chạy nhanh trong mô phỏng. Ma trận lớn hơn cho speedup gần như không đổi, vì chi phí mỗi khối cố định.

## Accelerator tự cộng dồn (V2, 28/11)

Mô phỏng RTL trên Icarus, rv32im, `make bench-soc T=accel_bench`. RTL V2 chưa tổng hợp.

| Bản | Chu kỳ | Speedup so với phần mềm |
| --- | ---: | ---: |
| sw | 35 219 | 1 |
| poll | 21 825 | 1,61× |
| acc (cộng dồn 4 khối, đọc C một lần) | 7 779 | 4,53× |

rv32i: sw 513 282, acc 7 779, speedup 65,98×. Kết quả giống bản phần mềm, checksum `52119321`.


## Core-only benchmarks

Dhrystone 2.2 (bản trong `fw/riscv-tests/benchmarks/dhrystone`) và CoreMark 1.0 (submodule `fw/coremark`) chạy trên `tb_core` bằng Icarus.
Mục đích là đo CPI và hiệu năng trên mỗi MHz của core, chưa phải kết quả CoreMark chính thức.

### Cách chạy

```sh
git submodule update --init --recursive   # lần đầu, lấy riscv-tests và coremark
make bench-core                           # 4 lần chạy, khoảng 8 phút
make bench-core T=dhrystone               # chỉ Dhrystone, khoảng 1 phút
make bench-core T=coremark CM_ITER=10     # đổi số vòng CoreMark (mặc định 3)
```

Log ở `tb/core/out/bench/<tên>.<cấu hình>.bench.log`. Dòng `BENCH` là kết quả đo.

### Cách đo

- Bản `rv32i` dịch với `-march=rv32i_zicsr`, phép nhân chia gọi hàm mềm của libgcc, chạy trên `ENABLE_M=0`.
- Bản `rv32im` dịch với `-march=rv32im_zicsr`, chạy trên `ENABLE_M=1`.
- GCC 13.2, `-O2`, không dùng newlib. In ra UART của tb bằng `fw/bench/common/bench.c`.
- Bus không chèn stall, bật `+strict_timing` để tb kiểm đúng số bubble.
- Số chu kỳ và số lệnh lấy từ `mcycle`/`minstret`, chỉ trong vùng đo của benchmark (bỏ khởi động và phần in).
- Dhrystone/s/MHz = số lần chạy × 10^6 / số chu kỳ. DMIPS/MHz = Dhrystone/s/MHz / 1757.
- CoreMark/MHz = số vòng × 10^6 / số chu kỳ.

### Kết quả mới nhất (12/11/2026, VER-06)

Đo lại trên RTL chốt (BTB 8 entry bật mặc định), GCC 16.1 trong Docker. Bảng đầy đủ, so sánh với `soc_top` và kích thước bộ nhớ ở `docs/evaluation/benchmarks.md`, mục "Kết quả trên RTL chốt".

| Benchmark | Cấu hình | Chu kỳ đo | Lệnh | CPI | Hiệu năng |
| --- | --- | ---: | ---: | ---: | --- |
| Dhrystone, 500 lần | rv32i, ENABLE_M=0 | 306 522 | 282 521 | 1,085 | 0,928 DMIPS/MHz |
| Dhrystone, 500 lần | rv32im, ENABLE_M=1 | 306 021 | 267 521 | 1,144 | 0,930 DMIPS/MHz |
| CoreMark, 3 vòng | rv32i, ENABLE_M=0 | 2 376 501 | 2 154 015 | 1,103 | 1,262 CoreMark/MHz |
| CoreMark, 3 vòng | rv32im, ENABLE_M=1 | 930 994 | 854 541 | 1,089 | 3,222 CoreMark/MHz |

Các mục dưới là lần đo 22/10 (GCC 13.2, chưa có BTB).

### Kết quả (22/10/2026, commit core 2193cd1)

| Benchmark | Cấu hình | Chu kỳ đo | Lệnh | CPI | Hiệu năng |
| --- | --- | ---: | ---: | ---: | --- |
| Dhrystone, 500 lần | rv32i, ENABLE_M=0 | 339 028 | 291 528 | 1,163 | 1474 Dhrystone/s/MHz, 0,839 DMIPS/MHz |
| Dhrystone, 500 lần | rv32im, ENABLE_M=1 | 339 028 | 276 528 | 1,226 | 1474 Dhrystone/s/MHz, 0,839 DMIPS/MHz |
| CoreMark, 3 vòng | rv32i, ENABLE_M=0 | 2 693 735 | 2 239 763 | 1,203 | 1,114 CoreMark/MHz |
| CoreMark, 3 vòng | rv32im, ENABLE_M=1 | 1 085 261 | 939 989 | 1,155 | 2,764 CoreMark/MHz |

Ghi chú:

- Dhrystone ra cùng số chu kỳ ở hai cấu hình là trùng hợp thật, không phải đọc nhầm log (kiểm lại 26/10). Mỗi cấu hình có log riêng, tổng chu kỳ cả chương trình khác nhau (364 705 và 360 178), và `make bench-core` in nhãn cấu hình trên từng dòng. Đếm từ vết lệnh (`PLUSARGS=+trace`) trong vùng đo, chu kỳ = số lệnh + số bubble:

| Cấu hình | Lệnh | Nhảy (1 bubble) | MUL (1) | DIV (33) | Tổng chu kỳ |
| --- | ---: | ---: | ---: | ---: | ---: |
| rv32i, ENABLE_M=0 | 291 528 | 47 500 | 0 | 0 | 339 028 |
| rv32im, ENABLE_M=1 | 276 528 | 45 500 | 500 | 500 × 33 = 16 500 | 339 028 |

  Mỗi lần chạy có 1 phép nhân và 1 phép chia. Bản rv32i gọi `__mulsi3`, `__divsi3` của libgcc: thêm 30 lệnh và 4 lần nhảy, tức 34 chu kỳ. Bản rv32im mất 1 + 33 = 34 chu kỳ dừng. Hai bên bằng nhau đúng 34 chu kỳ mỗi lần nên tổng trùng nhau. CPI khác nhau vì số lệnh khác nhau.
- CoreMark nhân nhiều trong phần ma trận nên RV32M nhanh gấp khoảng 2,5 lần.
- CoreMark tự kiểm CRC đúng (seedcrc 0xe9f5, list 0xe714, matrix 0x1fd7, state 0x8e3a). Dòng `ERROR! Must execute for at least 10 secs` và `Errors detected` là do mô phỏng quá ngắn so với luật chạy chính thức, `make bench-core` bỏ qua lỗi này.
- CPI chỉ phản ánh core với bộ nhớ không wait state. Số đo trên `soc_top` và phần giải thích chênh lệch ở `docs/evaluation/benchmarks.md`.

### Kích thước bộ nhớ

IMEM và DMEM của tb_core mỗi vùng 16 KB (`tb/core/core_tb_map.vh`). Cả hai benchmark đều vừa:

| Chương trình | .text (IMEM) | .rodata + .data + .bss (DMEM, chưa tính stack) |
| --- | ---: | ---: |
| Dhrystone rv32i | 8 420 B | 12 396 B |
| Dhrystone rv32im | 7 008 B | 12 396 B |
| CoreMark rv32i | 15 008 B | 3 980 B |
| CoreMark rv32im | 12 892 B | 3 980 B |

CoreMark bản rv32i chỉ còn dư khoảng 1,4 KB IMEM. Nếu đổi sang `-O3` hoặc thêm thư viện in, cần IMEM 32 KB.
Dhrystone dùng nhiều DMEM vì mảng `Arr_2_Glob` 10 KB, phần còn lại khoảng 4 KB cho stack.
