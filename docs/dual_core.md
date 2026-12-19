# Kiểm thử D9 và so sánh với S8

D9 có hai lõi và 9 macro SRAM. Bản nộp chính vẫn là s63eco3 một lõi.
Trên bài `dual_work` ở cùng tần số, mô phỏng RTL của D9 dùng 184.225 chu kỳ so với 335.680 chu kỳ của S8. Tỷ số 1,82× chỉ áp dụng cho bài này.

## 1. Cấu hình

| Cấu hình | Tham số | Số macro SRAM |
| --- | --- | --- |
| S8 | `CORE1=0` | 8 |
| D9 | `CORE1=1` | 9, gồm IMEM1 riêng 4 KB |

Bằng chứng dưới đây lấy từ gói `D9_1ef79b1_89a067c6` ngày 17/12/2026, dựa trên commit `1ef79b1`. Gói này bổ sung kiểm thử và benchmark, giữ nguyên RTL của commit gốc. Các log ghi lại lần chạy của gói đó.

## 2. Kết quả RTL

- [Tổng hợp D9](../appendix/d9/summary.txt) ghi nhận 20/20 nhóm kiểm thử đạt. Bước `arch-core-dut` chỉ chạy trên DUT, chưa đối chiếu Spike.
- [Danh sách fw-soc](../appendix/d9/fw-soc.tests.txt) có 180 lượt đạt. Bốn bài mới chạy với cả M0W0 và M1W1, bổ sung 8 lượt vào bộ 172 lượt trước đó.
- Bộ kiểm tra bus phát hiện cả 3 lỗi cấy. Các bài tương ứng đạt khi gỡ lỗi cấy.

## 3. Chạy lại

Dùng các thư mục làm việc sạch riêng cho S8 và D9 để tránh dùng lại tệp biên dịch từ cấu hình khác. Cần các công cụ mô phỏng và bộ biên dịch RISC-V của dự án.

```bash
# S8
make bench-dual CORE1=0

# D9
make fw-soc CORE1=1
make neg-dual CORE1=1
make bench-dual CORE1=1
# Chạy toàn bộ bộ kiểm thử khi cần
make regress CORE1=1
```

## 4. Kiểm tra giao dịch bus

Với lõi ba tầng và `CORE1=1`, Makefile nạp thêm [dual_check.v](../tb/soc/dual_check.v) cùng testbench `tb_soc`. Bộ kiểm tra theo dõi quyền truy cập bus, giao dịch đang chờ, tín hiệu reset lõi thứ hai và thứ tự phản hồi.

| Bài | Nội dung |
| --- | --- |
| `dual_mem` | Biên vùng nhớ, địa chỉ ngoài vùng và BOOT_LOCK |
| `dual_pingpong` | Thứ tự trao đổi mailbox hai chiều |
| `dual_quiesce` | Tắt và bật lại lõi thứ hai trong quá trình ghi |
| `dual_wfi` | Đánh thức lõi bằng ngắt |

Lệnh `make neg-dual CORE1=1` kiểm tra ba trường hợp giữ lõi ở reset, kẹt bit mailbox và mất thông tin chủ giao dịch bus.

## 5. Kết quả trước ECO

Lượt `d9_1ef79b1_89a067c6_g6.3_s7.142857_1218_205408` có mục tiêu STA 140 MHz. Setup +0,447 ns, hold −0,201 ns. Pegasus báo 69 lỗi DRC, 37 lỗi antenna và LVS MATCH. Mật độ cell chuẩn ngoài macro là 80,3%. D9 chưa sign-off.

GLS tại 100 MHz ghi nhận 96/96 bài đúng chức năng ở mỗi góc MAX và MIN. Quy trình vẫn đánh dấu bước GLS là FAIL vì STA chưa đạt ở tần số mục tiêu.

## 6. So sánh cùng khối lượng công việc

[dual_work.c](../fw/bench/dual_work.c) thực hiện ba lượt nhân ma trận 20 × 20 và tính giá trị băm trên 1.024 phần tử. Giá trị kiểm tra kỳ vọng là `0x0deb6556`.

| Lượt chạy | Chu kỳ từ lúc nhả reset tới lúc ghi tohost |
| --- | ---: |
| [S8, một lõi](../appendix/d9/dual_work_one.log) | 335.680 |
| [D9, hai lõi](../appendix/d9/dual_work_two.log) | 184.225 |

Thời gian D9 bao gồm khởi động và phối hợp hai lõi. Tỷ số chu kỳ ở mức RTL chưa xác nhận mức tăng tốc sau layout.
