# Kế hoạch V2: N36-X theo bậc

Chốt ngày 30/11, cả nhóm đồng ý, thay phương án một lõi ngày 28/11. N36-X gồm hai lõi 5 tầng, crossbar, bộ nhớ mới, thêm ngoại vi và SYSCTRL. Bản V1 đã sign-off ở tag `v1-signoff`. Tiến độ từng việc ở Sheet, tab "Công việc" (V2-01 đến V2-30).

Cập nhật 12/12: từ 04/12 nhóm chốt lõi 3 tầng là lõi chính, lõi 5 tầng là phần phân tích. Bus hai lõi dùng `sys_bus` 4 master, crossbar để sau. RTL đóng băng ở `31de447`. Bản nộp V2 là một lõi 3 tầng (layout V2-13). Layout hai lõi (V2-30) và `HART_ID` đã huỷ, RTL hai lõi giữ làm phần mở rộng.

## 1. Bậc và đường lui

Bậc nào dừng cũng nộp được bậc thấp hơn.

| Bậc | Nội dung | Hạn | Không đạt thì nộp |
| --- | --- | --- | --- |
| S0 | V1 đã sign-off | Xong | |
| S1 | Một lõi 5 tầng, accelerator tự cộng dồn | C1 02/12, C2 04/12 | S0, lõi 3 tầng ở tần số sạch cao nhất |
| S2 | SYSCTRL (watchdog, `RESET_CAUSE`, `BOOT_LOCK`, `SOC_ID`), CRC32, ngắt GPIO và SPI, `mhpmcounter3-6` | 05/12 (CRC32 và ngắt: 06/12) | S1, khối nào pass thì giữ, còn lại tắt bằng tham số |
| S3 | Hai lõi: `HART_ID`, `CORE1_CTRL`, IMEM1, bus 3 master (`sys_bus` 4 cổng trước, crossbar nếu kịp, `spec/v2_map.md` mục 7), DMEM 2 bank chia đôi theo `addr[13]`, spinlock, mailbox, CLINT và IRQC theo lõi, boot thả lõi 2 | 05/12 kiểm giữa, 07/12 | S2 |
| Tuỳ chọn | Accelerator 24 bit và ReLU/shift/clamp, DIV kết thúc sớm, PWM 4 kênh, DMA nạp thẳng accelerator, SHA-256 phần mềm | Chỉ khi S3 pass sớm | Bỏ |

- Trễ C1 (02/12) thì giữ lõi 3 tầng.
- Mỗi khối mới có tham số `ENABLE_*` mặc định 0. Bật khi pass. Trễ hạn thì để 0, không dời hạn.
- S3 không ghép vào `soc_top` khi S1 chưa qua C2.
- Kiểm giữa S3 ngày 05/12: bus 3 master (`sys_bus` 4 cổng, hoặc crossbar nếu đã có) chạy test đơn vị và hai lõi chạy được một chương trình. Không đạt thì dừng S3.

## 2. Bộ nhớ

DMEM giữ 16 KB, tổng 9 macro: IMEM0 16 KB (4), IMEM1 4 KB (1), DMEM 16 KB (4). Bản đề xuất 7 macro với DMEM 8 KB không dùng được, vì Dhrystone đang dùng 12 396 B DMEM chưa tính stack (`bench_soc.md`).

## 3. Phân công

| Người | Việc |
| --- | --- |
| Nhân | Lõi 5 tầng (V2-02, 03), SPI 8 bit (07), IMEM và `LOAD_FWD` (17), lõi thứ hai (27), spinlock, mailbox, CLINT và IRQC theo lõi (28). Tuỳ chọn: DIV (24) |
| Nguyên | Accelerator (04), PnR và report (09, 13, 14), CRC32 và ngắt GPIO, SPI (22), floorplan 9 macro (30). Tuỳ chọn: accelerator 24 bit (23) |
| Phát | Tổng hợp và STA (08, 12, 20), bảng PPA (15), spec SYSCTRL và bản đồ nhớ (25), crossbar, bộ nhớ, linker (26) |
| Phúc | SYSCTRL (06), LEC, IR, EM (10) |
| Hiếu | Bộ đếm hiệu năng (05), BTB 16 (21), so trace, GLS, công suất (11), đo phần mềm (16, 19), test hai lõi và boot (29) |

## 4. Quy tắc repo

- Làm trên `main`. Lõi mới ở `rtl/core5/` cho tới khi qua C1, build bằng `CORE5=1`, ví dụ `make isa-core fw-core fw-soc CORE5=1`. Genus chỉ đọc `rtl/core5/` khi chạy với `CORE5=1`, LEC chưa đọc.
- Khối đang dở đặt ở `rtl/wip/<khối>/`. Pass test đơn vị và lint mới chuyển vào `rtl/core`, `rtl/bus`, `rtl/mem`, `rtl/periph`, `rtl/accel`, vì các flow quét hết những thư mục này.
- Không sửa `rtl/core/rv32_core.v`.
- Trước khi push: `scripts/eda.sh check` pass và lint 0 warning, rồi `git pull --rebase`. Không force push.
- Chạy lại V1 trên server từ tag `v1-signoff`.
- Qua đủ cổng thì chuyển lõi mới vào `rtl/core/`, đặt làm mặc định và bỏ `CORE5`.

## 5. Lịch

| Ngày | Việc | Cổng |
| --- | --- | --- |
| 30/11 đến 01/12 | Khung lõi 5 tầng. Spec SYSCTRL và bản đồ nhớ mới, duyệt trước khi viết RTL | |
| 02/12 | Server: kiểm macro, thư viện, trần tần số lõi cũ. Lõi mới pass `rv32ui`, `rv32um` | C1 |
| 03 đến 04/12 | Server: PnR lõi cũ. Lõi mới pass toàn bộ regression | C2, G1 |
| 05/12 | S2 pass, kiểm giữa S3 | S2, S3 giữa |
| 07/12 | Đóng băng RTL ở bậc cao nhất đã pass | Freeze |
| 10 đến 11/12 | Chạy toàn flow bậc đã chốt (ngày vào server chưa xác nhận) | G2 |
| 12 đến 18/12 | Report, hai buổi review, sửa sign-off | M4 18/12 |
| 19 đến 20/12 | Nộp | |

Tiêu chí từng cổng, chép từ Sheet tab "Mốc". Sheet và docs lệch nhau thì theo Sheet.

| Cổng | Ngày | Tiêu chí | Không đạt thì |
| --- | --- | --- | --- |
| C0 | 30/11 | CPI dự đoán đủ thấp để f / CPI hơn V1 | Quay về 4 tầng |
| C1 | 02/12 | Lõi 5 tầng pass `rv32ui`, `rv32um` | Giữ lõi 3 tầng |
| C2 | 04/12 | Lõi 5 tầng pass full regression | Bỏ lõi mới |
| G1 | 04/12 | Biết trần tần số lõi cũ, chốt đích V2 (từ 150 MHz, cố 200 MHz) | |
| S2 | 05/12 | SYSCTRL, CRC32, ngắt, bộ đếm pass | Tắt khối chưa pass bằng tham số |
| S3 giữa | 05/12 | Bus 4 master pass test đơn vị, hai lõi chạy được một chương trình | Dừng S3 |
| Freeze | 07/12 | Đóng băng RTL V2 | Tắt tính năng chưa pass |
| G2 | 11/12 | V2 sạch sign-off và f / CPI cao hơn V1 | Nộp V1 |

Đích hiệu năng: nhắm 200 MHz, chấp nhận từ 150 MHz. Điểm thứ hai ở 100 MHz mật độ cao chỉ làm khi điểm đầu đã sạch. Checklist sign-off ở Sheet, tab "PPA V2".

## 6. Kiểm chứng

1. Mỗi khối: testbench đơn vị tự kiểm, lint 0 warning.
2. Mỗi bậc: `check`, `lint-core`, `lint-soc`, `isa-core`, `fw-core`, `fw-soc`, `fw-bus`, `sim-boot` pass. Mốc 30/11 trên lõi cũ, sau V2-22: `isa-core` 944, `fw-core` 144, `fw-soc` 133, `fw-bus` 124.
3. S1: so trace lệnh hoàn thành với lõi cũ, đo tần số chia CPI.
4. S3: test hai lõi tranh bus và spinlock, boot đúng và ảnh sai bị từ chối.
5. Server: LEC, GLS zero delay và có SDF, STA 4 view, DRC, antenna, connectivity, IR, công suất.
