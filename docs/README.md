# Tài liệu

Mục lục tài liệu của đồ án, xếp theo chủ đề. Kế hoạch, phân công và tiến độ nằm trên Google Doc và Sheet (link ở `README.md` gốc).

## Đặc tả

| File | Nội dung |
| --- | --- |
| `spec/requirements.md` | Yêu cầu đề bài và nơi đáp ứng |
| `spec/soc_spec.md` | Clock, reset, bus, bản đồ địa chỉ, bộ nhớ, ngắt, các quyết định đã chốt |
| `spec/periph.md` | Thanh ghi Timer, UART, GPIO, IRQC, DMA, SPI, PWM, I2C, CRC32, SYSCTRL, boot ROM, chân ngoài của `soc_top` |
| `spec/accel.md` | Accelerator nhân ma trận: thanh ghi, firmware, ghép lõi Lab 2 |
| `spec/v2_map.md` | Địa chỉ, slot APB, ngắt và bộ nhớ mới của V2 (chốt V2-25 ngày 01/12), kế hoạch bus hai lõi V2-26 (mục 7) |
| `spec/core.md` | Lõi RV32I: pipeline, CSR, ngắt, giao diện bus |
| `spec/core5.md` | Lõi 5 tầng `rv32_core5` của V2: pipeline, hợp đồng thời gian, núm cấu hình |

## Hướng dẫn

| File | Nội dung |
| --- | --- |
| `setup_home.md` | Cài môi trường ở nhà (WSL, Docker, VS Code) |
| `flow_notes.md` | Chạy flow Cadence ở trường, tiêu chí nghiệm thu, lỗi thường gặp |
| `server_0212.md` | Bộ lệnh server ngày 02/12: 8 report checklist, quét chu kỳ lõi cũ, PnR 150 MHz (V2-08, V2-09, V2-14) |

## Ghi chú thiết kế

| File | Nội dung |
| --- | --- |
| `core_decisions.md` | Nhật ký quyết định thiết kế lõi |
| `bus_mem.md` | Bus hệ thống, wrapper SRAM, boot ROM |
| `soc_top.md` | Nối dây `soc_top`, bộ đồng bộ reset, DMA, SDC |
| `boot.md` | Bootloader UART trong boot ROM: chân strap, giao thức, cách nạp và test |
| `timing_bus.md` | Timing diagram bus |
| `sta_results.md` | Bảng kết quả các lần chạy STA của `soc_top` (ở trường và ở nhà) |
| `macro_notes.md` | SRAM macro qua từng bước flow |
| `genus_core.md` | Genus, Conformal, GLS cho `rv32_core` ở trường, quét chu kỳ tìm F_max |
| `pd02_floorplan.md` | Ước lượng die, đặt macro, pin plan, power plan |
| `pnr_soc_status.md` | Theo dõi các việc PnR của `soc_top`, so cỡ lõi (PD-07, mục 7), kiểm cuối và GDS (PD-08, mục 8) |
| `ir_drop.md` | IR drop của `soc_top` bằng Voltus: cách chạy, kết quả 20/11, số chính xác 25/11, ngưỡng 45 mV, sign-off trên layout cuối 26/11, giới hạn (LEC-04, LEC-06), layout V2-09 và thử EM (mục 9), IR động không vector (mục 10, V2-10) |
| `lec_soc.md` | LEC Conformal của `soc_top` và `apb_bridge`: flow, cách chạy, kết quả LEC-01, LEC-02, LEC-03, LEC-05 |
| `pv_signoff.md` | Sign-off vật lý bằng Pegasus: DRC, antenna, LVS với macro hộp đen, xử lý macro không có GDS, kết quả layout V1 cuối và layout V2-09 (V2-31, V2-32) |

## Kiểm chứng và đánh giá

| File | Nội dung |
| --- | --- |
| `riscv-tests-status.md` | Kết quả riscv-tests và test assembly của lõi |
| `riscof.md` | riscv-arch-test qua RISCOF |
| `lint_status.md` | Quy trình lint sau mỗi lần merge, danh sách waiver, bảng kết quả (VER-03) |
| `regression.md` | `make regress` (15 target), coverage `soc_top` bằng Verilator, xác nhận RTL freeze (VER-05) |
| `gls_soc.md` | GLS netlist `soc_top` bằng `tb_soc -DGLS`, các bước ở nhà và trên server (VER-07), GLS có SDF sau layout (VER-08, mục 8), GLS hai góc max và min (VER-09, mục 9) |
| `power_soc.md` | Công suất `soc_top` trước layout theo testcase (SAIF từ GLS) và theo toggle rate mặc định (PWR-01), sau layout theo testcase (PWR-02, mục 9) |
| `fw_soc_c.md` | Firmware C trên `soc_top`: UART, GPIO, timer, ngắt, accelerator, rv32um (VER-04) |
| `bench_core.md` | Dhrystone, CoreMark trên `tb_core` |
| `bench_soc.md` | Dhrystone, CoreMark trên `soc_top`, speedup accelerator (EVA-01) |
| `timing_core.md` | Timing ước lượng của lõi (Nangate45, flow nhà) |
| `btb_eval.md` | Thử nghiệm dự đoán nhánh (tĩnh, BTB): CPI, diện tích, timing, đề xuất |
| `eva02_compare.md` | So `rv32_core` với PicoRV32 (cùng flow Genus), Ibex và SERV (số công bố) theo kGE, CoreMark/MHz, DMIPS/MHz (EVA-02) |
| `eva03_ppa.md` | Bảng PPA chính thức của `soc_top` và `rv32_core`: diện tích, GE, F_max, công suất, EPI, CPI, số cập nhật ở EVA-04 (EVA-03) |
| `eva05_eval.md` | Đánh giá kết quả: đối chiếu yêu cầu đề bài, điểm cộng, hiệu quả các tối ưu, so sánh, giới hạn đo, hướng phát triển (EVA-05) |
| `v2_cpi_estimate.md` | Ước lượng CPI của lõi 5 tầng V2 từ trace lõi 3 tầng, tần số tối thiểu để hơn V1 (V2-01, cổng C0) |
| `v2_ppa_survey.md` | Khảo sát PPA của V2: 15 điểm tổng hợp và layout, lõi 3 và 5 tầng, thư viện chuẩn và LVT, đường Pareto, điểm đề xuất cho G2 (V2-15) |
| `v2_bench_flags.md` | Cờ `-O3` và `strcpy` theo word trên `soc_top`, lõi 3 tầng và 5 tầng (V2-16) |
| `v2_btb_eval.md` | BTB 16 entry so với 8 trên lõi 3 tầng và 5 tầng: hiệu năng `soc_top`, diện tích (V2-21) |
| `v2_hpm.md` | Bộ đếm hiệu năng lõi 5 tầng: kiểm chức năng, chu kỳ mất ở Dhrystone và CoreMark, `MEM_OVERLAP=1`, diện tích (V2-05) |
| `v2_dual_test.md` | Test hai lõi và boot của bậc S3: tranh bus, spinlock, watchdog reset khi lõi 2 chạy, boot qua UART, cấy lỗi, GLS 9 macro (V2-29) |
| `v2_trace_cmp.md` | So trace lệnh hoàn thành giữa lõi 3 tầng và 5 tầng trên mọi test, cách so, độ phủ, cấy lỗi forwarding (`make trace-core`, V2-11) |
| `v2_accel_power.md` | Năng lượng nhân ma trận 16 × 16 theo từng chế độ accelerator (sw, poll, irq, acc), GLS và Genus (V2-04, V2-19) |
| `v2_plan.md` | Kế hoạch V2 theo bậc (N36-X): bậc, hạn, đường lui, phân công, quy tắc repo, cách dùng `CORE5=1` |
| `yosys_compare.md` | Tổng hợp thử bằng Yosys, so với PicoRV32 |

## Report

`report/` chứa bản nháp các chương report, `figures/` chứa hình và script vẽ hình.
