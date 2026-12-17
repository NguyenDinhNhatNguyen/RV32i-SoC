# So trace lệnh hoàn thành giữa lõi 3 tầng và lõi 5 tầng (V2-11, phần 1)

Kiểm lõi 5 tầng (`rtl/core5`) chạy đúng như lõi 3 tầng (`rtl/core`) theo bước S1 của `v2_plan.md`: cùng chương trình thì hai lõi phải hoàn thành cùng lệnh, cùng thứ tự, cùng kết quả. Ngày chạy: 04/12/2026, repo ở commit `82f34de` cộng các thay đổi dưới đây.

Phần 2 và 3 của V2-11 (GLS và công suất của V2) xem mục 5.

## 1. Cách chạy

```sh
make trace-core                     # mọi chương trình, khoảng 10 phút
make trace-core T=smoke             # một chương trình
make trace-core TRACE_BENCH=0       # bỏ Dhrystone và CoreMark (phần chậm)
make trace-core CORE5_DEFS=RV5_LOAD_FWD_DEFAULT=0   # núm của lõi 5 tầng, như CORE5=1
make trace-core TRACE_KEEP=1        # giữ log của lần chạy PASS (trace CoreMark khoảng 100 MB)
```

- Hai lõi luôn được dựng lại trong `tb/core/out/trace/`, không phụ thuộc biến `CORE5`.
- Mỗi chương trình của `fw-core`, `isa-core` và `bench-core` chạy lõi 3 tầng một lần (chế độ `nominal`), lõi 5 tầng ở 4 chế độ bus của `fw-core` (`nominal`, `stall1`, `stall2`, `stall3`). Trace không được phụ thuộc vào stall của bus.
- Benchmark chạy mỗi lõi một lần.
- Kết quả ở `tb/core/out/trace/trace-core.summary`, mỗi lần so một dòng `PASS` hoặc `[FAIL]`.

| File | Vai trò |
| --- | --- |
| `scripts/trace_run.sh` | Chạy `tb_core +trace` trên hai lõi cho một chương trình, gọi `trace_cmp.py` cho từng chế độ |
| `scripts/trace_cmp.py` | So hai log trace, in một dòng `PASS` hoặc `FAIL` |
| `Makefile` | Target `trace-core`, dựng `tb_core3_<cfg>.vvp` và `tb_core5_<cfg>.vvp` |

## 2. Cách so

`tb_core +trace` in mỗi lệnh hoàn thành (`pc`, mã lệnh, `rd`, giá trị ghi) và mỗi trap (nguyên nhân, `mepc`, `mtval`).

`trace_cmp.py` dựng lại trạng thái kiến trúc của từng lần chạy: 32 thanh ghi lấy từ trace, các byte bộ nhớ đã ghi lấy từ lệnh store. Hai lõi chạy cùng lệnh mà ra kết quả khác chỉ được phép khi đầu vào khác:

- Thanh ghi nguồn khác nhau.
- Byte đọc từ bộ nhớ khác nhau.
- CSR phụ thuộc thời gian: `mcycle`, `cycle`, `time`, bộ đếm HPM, `mip`.
- `TB_IRQ` và `TB_SLEEP` của khối điều khiển testbench (`0x2FFF_0000`, `0x2FFF_0004`).
- CSR đã bị ghi trong đoạn hai lần chạy tách nhau.

Ngoài các trường hợp này, kết quả khác là lỗi (`result differs ... same inputs`).

Hai lần chạy được phép tách nhau ở chỗ chương trình phụ thuộc thời gian: lệnh nhánh hoặc `JALR` trên thanh ghi khác nhau, hoặc ngắt đến ở lệnh khác. Khi đó script tìm điểm đầu tiên mà hai lần chạy lại thực hiện 32 lệnh giống hệt nhau (resync) rồi so tiếp. Lệnh giữa chỗ tách và chỗ resync không được so. Tách ở chỗ khác là lỗi (`runs part`).

## 3. Kết quả

`make trace-core`: **1140 PASS (1074 trace so đủ), 0 FAIL**.

| Nhóm | Lần so | So đủ | Lệnh được so |
| --- | --- | --- | --- |
| `isa-core` (riscv-tests) | 944 | 944 | 100 % |
| `fw-core` | 192 | 130 | 44,9 % |
| `bench-core` | 4 | 0 | 99,2 % |

Benchmark (lệnh được so trên tổng lệnh của lõi 3 tầng):

| Chương trình | Lệnh được so |
| --- | --- |
| `dhrystone_rv32i` | 295 077 / 303 237 |
| `dhrystone_rv32im` | 281 199 / 283 319 |
| `coremark_rv32i` | 2 174 629 / 2 187 219 |
| `coremark_rv32im` | 870 950 / 877 023 |

Các test `fw-core` không so đủ:

| Test | Lệnh được so | Lý do |
| --- | --- | --- |
| `c5_prec` | 46–96 % | Vòng chờ đọc bộ đếm chu kỳ |
| `c5_ras` | 24–46 % | Vòng chờ theo thời gian |
| `irq` | 16–51 % | Vòng chờ ngắt, ngắt đến ở lệnh khác |
| `muldiv` | 86–96 % (6 lần) | Đo chu kỳ của lệnh chia |
| `wfi` | 55–87 % | Vòng chờ ngắt và `WFI` |

Phần không so là vòng chờ có số lần lặp phụ thuộc tốc độ lõi. Hai lõi luôn gặp lại nhau sau vòng chờ, phần còn lại của test vẫn được so. Benchmark mất 0,8 % ở đoạn đọc `mcycle` để tính thời gian.

## 4. Script so có bắt được lỗi không

### 4.1 Sửa log bằng tay

Lấy log `irq` PASS, sửa từng chỗ rồi so lại:

| Sửa | Kết quả |
| --- | --- |
| Đổi giá trị ghi của một lệnh | `FAIL: result differs ... same inputs` |
| Xoá một dòng | `FAIL: runs part` |
| Đổi `rd` của một lệnh | `FAIL: rd differs` |

### 4.2 Cấy lỗi vào lõi 5 tầng

Bản sao `rv32_core5.v` (không sửa RTL thật) đảo thứ tự ưu tiên forwarding của `rs2`: lấy kết quả ở tầng WB trước tầng MEM. Khi hai lệnh liền trước cùng ghi một thanh ghi, lệnh sau nhận giá trị cũ. Chạy 62 chương trình (`fw-core` và riscv-tests RV32I, RV32M, Dhrystone):

| | Số chương trình |
| --- | --- |
| Test tự kiểm báo `FAIL` | 41 |
| `trace_cmp.py` báo `FAIL` | 40 (12 `result differs`, 26 `runs part`, 2 `one run ends`) |
| Cả hai không thấy | 21 (chương trình không có cặp lệnh này) |

- `trace_cmp.py` chỉ ra đúng lệnh sai đầu tiên. Ví dụ `c5_fwd` tách ở lệnh thứ 28, còn test tự kiểm chỉ báo test 5.
- Test duy nhất trace không thấy là `irq`: kết quả sai rơi vào một lệnh đọc CSR thời gian nên được coi là hợp lệ, sau đó hai lần chạy không gặp lại. `trace_run.sh` vẫn báo `[FAIL]` vì lõi 5 tầng không ra `PASS`.

## 5. Giới hạn

- Trace so ở mức lệnh hoàn thành trên `tb_core`, chưa so trên `soc_top`. Lõi 5 tầng trên SoC đã chạy `fw-soc` với `CORE5=1` (xem `docs/design/performance_counters.md`, `docs/verification/dual_core_tests.md`).
- Đoạn chờ theo thời gian không so được, xem mục 3.
- Script không biết giá trị của thiết bị ngoại vi, chỉ biết vùng điều khiển của `tb_core`.
- GLS của V2 (phần 2 của V2-11): netlist V2-12 một lõi 79/79 PASS ngày 09/12 (`docs/implementation/timing_results.md` mục 10.6). Công suất theo testcase (phần 3) chưa chạy.
