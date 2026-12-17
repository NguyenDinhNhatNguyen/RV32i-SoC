# Công suất soc_top trước và sau layout (PWR-01, PWR-02)

Chủ: Hiếu, cùng Phúc. Xuất SAIF (hoặc VCD) cho từng testcase từ GLS của netlist `soc_top` (VER-07), rồi tính công suất trước layout bằng Genus cho từng testcase và cho toggle rate mặc định. SAIF của task này dùng lại cho PWR-02 (công suất sau layout, Nguyên).

**Trạng thái (26/11):** xong. Cả 8 testcase PASS ở mức cổng và có SAIF. Genus gán được activity cho 100% flop và net. Bảng công suất ở mục 5. PWR-02 (sau layout) xong 26/11, mục 9. Công suất layout V2 (số chính thức với SAIF có SDF) và phép thử chu kỳ đo ở mục 10.

## 1. Cách làm

1. `make gls-soc-saif`: GLS bằng Xcelium trên netlist Genus STA-04, zero delay, clock 10 ns. Mỗi testcase ghi ra một file SAIF của `tb_soc.dut`.
2. `make power-soc`: mỗi trường hợp chạy Genus một lần (`syn/scripts/power_soc.tcl`). Script đọc netlist, thư viện slow và macro SRAM, `soc.sdc` với chu kỳ 10 ns, file activity, rồi chạy `report_power`.
3. Trường hợp `default` không đọc activity. Genus dùng toggle rate và xác suất mặc định của tool (giá trị ghi trong `default/activity.txt`). Đây là cách đã dùng cho số công suất của STA-04.

Cửa sổ đo của SAIF bắt đầu khi reset nhả (`running = 1`) và kết thúc ở lệnh ghi `tohost`. Đây cũng là cửa sổ đếm chu kỳ. Năng lượng của một testcase = công suất tổng × số chu kỳ × 10 ns.

Chỉ có góc slow (0,9 V, 125 °C, thư viện `slow_vdd1v0`), vì PDK không có thư viện typical. Report Genus ghi `PVT_0P9V_125C`, report Innovus ghi rail VDD 0,9 V. Kết quả cùng góc với report power của Genus trong STA-04.

## 2. Testcase

Tất cả chạy trên cấu hình M1W1 của netlist (`PWR_TESTS` trong Makefile). Số lệnh (instret) lấy từ mô phỏng RTL, để EVA-03 tính EPI.

| Testcase | Nội dung | Chu kỳ (RTL) | Instret (RTL) |
|----------|----------|-------------:|--------------:|
| `soc` | UART, GPIO, timer, ngắt | 2459 | 1604 |
| `dma` | DMA chép bộ nhớ qua APB | 12540 | 8963 |
| `i2c` | I2C với slave mô phỏng | 1504 | 1066 |
| `spi_pwm` | SPI loopback, PWM | 2607 | 1934 |
| `soc_fw_rv32im` | Firmware C (VER-04), có accelerator | 247981 | 217079 |
| `coremark_rv32im` | CoreMark | 1040708 | 922375 |
| `dhrystone_rv32im` | Dhrystone | 378276 | 305018 |
| `accel_bench_rv32im` | Nhân ma trận bằng accelerator và bằng phần mềm | 162596 | 117726 |

## 3. Ở nhà: chuẩn bị file hex

```bash
scripts/eda.sh run "make fw-soc fw-soc-c bench-soc"
scripts/eda.sh run "make gls-soc-pack"
scp tb/soc/out/gls_images.tgz s23521043@192.168.26.26:~/RV32i-SoC-main/
```

`gls-soc-pack` đã gói thêm ảnh hex của 3 benchmark rv32im (222 file).

## 4. Trên server

```bash
cd ~/RV32i-SoC-main && git pull && tar xzf gls_images.tgz
NET=~/RV32i-SoC/syn/out_soc/soc_top_netlist.v
NETLIST=$NET make gls-soc-saif
NETLIST=$NET make power-soc
cat syn/out_soc/power/summary.md
```

- `gls-soc-saif` phải in `gls-soc: 8 passed, 0 failed`. SAIF ở `syn/out_soc/gls_pwr/saif/`.
- `power-soc` in công suất tổng của từng trường hợp. Bảng ở `syn/out_soc/power/summary.md`. Report đầy đủ ở `syn/out_soc/power/<testcase>/` (`power.rpt`, `power_hier.rpt` theo module, `activity.txt`, `genus.log`).
- Kiểm tra trong `genus.log` tỉ lệ net được gán activity từ SAIF. Tỉ lệ thấp nghĩa là tên trong SAIF không khớp netlist (xem mục 7).
- Chạy một testcase: `NETLIST=$NET make gls-soc-saif PWR_TESTS=soc`, rồi `NETLIST=$NET T="default soc" make power-soc`.

Lưu kết quả cho repo (chỉ file text do nhóm tạo):

```bash
mkdir -p appendix/power_soc_pre
cp syn/out_soc/power/summary.md appendix/power_soc_pre/
for d in syn/out_soc/power/*/; do t=$(basename $d); mkdir -p appendix/power_soc_pre/$t; cp $d/power.rpt $d/power_hier.rpt $d/activity.txt appendix/power_soc_pre/$t/ 2>/dev/null; done
cp syn/out_soc/gls_pwr/summary.txt appendix/power_soc_pre/gls_summary.txt
```

File SAIF lớn, không đưa lên repo. Giữ trên server ở `syn/out_soc/gls_pwr/saif/` cho PWR-02.

## 5. Kết quả (26/11)

Netlist Genus STA-04, góc slow, clock 10 ns. Công suất tính bằng mW. Năng lượng = công suất tổng × chu kỳ × 10 ns. EPI (năng lượng mỗi lệnh) = năng lượng / instret của RTL (mục 2).

| Testcase | Chu kỳ (GLS) | Leakage | Internal | Switching | Tổng (mW) | Năng lượng (µJ) | EPI (pJ/lệnh) |
|----------|-------------:|--------:|---------:|----------:|----------:|----------------:|--------------:|
| `default` (toggle mặc định) | - | 0,0109 | 0,5463 | 0,1787 | 0,7359 | - | - |
| `soc` | 2458 | 0,0173 | 0,2230 | 0,0656 | 0,3060 | 0,0075 | 4,69 |
| `dma` | 12539 | 0,0189 | 0,2685 | 0,0952 | 0,3826 | 0,0480 | 5,35 |
| `i2c` | 1503 | 0,0180 | 0,2337 | 0,0696 | 0,3214 | 0,0048 | 4,53 |
| `spi_pwm` | 2606 | 0,0181 | 0,2600 | 0,0803 | 0,3584 | 0,0093 | 4,83 |
| `soc_fw_rv32im` | 247980 | 0,0183 | 0,3287 | 0,1306 | 0,4776 | 1,1844 | 5,46 |
| `coremark_rv32im` | 1040707 | 0,0197 | 0,3126 | 0,1235 | 0,4557 | 4,7425 | 5,14 |
| `dhrystone_rv32im` | 378275 | 0,0205 | 0,2824 | 0,1060 | 0,4090 | 1,5471 | 5,07 |
| `accel_bench_rv32im` | 162595 | 0,0192 | 0,2965 | 0,1088 | 0,4245 | 0,6902 | 5,86 |

Chu kỳ GLS ít hơn RTL 1 chu kỳ, vì ở zero delay tb bắt lệnh ghi `tohost` ở cạnh xuống (`docs/implementation/gate_level_simulation.md` mục 8.1).

Nhận xét:

- Với activity thật, công suất là 0,31 đến 0,48 mW. Con số này thấp hơn trường hợp `default` (0,74 mW) 35 đến 58%. Toggle mặc định của Genus vì vậy cho số bi quan. Dùng số SAIF cho bảng PPA (EVA-03).
- Internal chiếm khoảng 69 đến 73% tổng. Switching chiếm 21 đến 27%, leakage dưới 6%.
- Các test ngoại vi ngắn (`soc`, `i2c`) có công suất thấp nhất, vì lõi chờ ngoại vi nhiều. Các chương trình tính toán (`soc_fw`, CoreMark) có công suất cao nhất, khoảng 0,46 đến 0,48 mW.
- EPI khoảng 4,5 đến 5,9 pJ/lệnh. CoreMark là 5,14 pJ/lệnh. `accel_bench` cao nhất vì có thêm accelerator hoạt động.
- Số `default` 0,736 mW ở 10 ns khớp với 0,817 mW của STA-04 ở 9 ns (tỉ lệ 9/10).
- Genus 21.1 đọc SAIF bằng `read_saif -instance tb_soc/dut`. Activity được gán cho 100% đối tượng: 4122 flop, 136 cell clock gating, 22825 net.

SAIF ở `syn/out_soc/gls_pwr/saif/` trên server, cho PWR-02 (Nguyên). Report của từng trường hợp ở `appendix/power_soc_pre/`.

## 6. Kiểm tra ở nhà (19/11)

- `tb_soc -DGLS` với `+vcd=`: ghi VCD của `dut` đúng cửa sổ đo (Icarus, netlist Yosys, test `soc`, 16 MB cho 2458 chu kỳ). Vì VCD rất lớn, các testcase dài dùng SAIF của Xcelium.
- SAIF dùng lệnh Tcl `dumpsaif` của xmsim. Với define `GLS_SAIF`, tb dừng bằng `$stop` khi reset nhả và khi ghi `tohost`, script Tcl bật và tắt `dumpsaif` ở hai điểm đó. Các task `$toggle_*` không dùng được vì xmsim báo `*E,MSSYSTF` (thử trên server 19/11).
- `power_soc.sh` đã thử phần đọc report với file `power.rpt` của STA-04: tách đúng leakage, internal, switching, tổng, và tính đúng năng lượng.
- Chế độ RTL của `tb_soc` không đổi: fw-soc 131/131, fw-soc-c 2/2. GLS ở nhà: `soc` và `dma` PASS.
- 3 benchmark ở mức cổng: trên server (26/11) Xcelium chạy CoreMark trong 26 phút, cả 3 PASS.

## 7. Nếu gặp lỗi trên server

- **Không có file SAIF** (`ERROR: no SAIF written`): xem log của test ở `syn/out_soc/gls_pwr/<test>.log`. Có thể dùng VCD thay thế cho các test ngắn: `VCD=1 OUT=syn/out_soc/gls_pwr T="soc dma i2c spi_pwm" NETLIST=$NET bash scripts/gls_soc.sh`. `power-soc` tự lấy VCD khi không có SAIF.
- **Genus không đọc được activity:** `power_soc.tcl` thử lần lượt `read_activity_file -scope`, `read_activity_file -instance`, rồi `read_saif` (hoặc `read_vcd`). Lệnh nào chạy được thì ghi vào `activity.txt`. Nếu cả ba đều lỗi, gửi phần lỗi trong `genus.log`.
- **Tỉ lệ gán activity thấp:** đổi scope bằng `PWR_SCOPE=tb_soc.dut` hoặc `PWR_SCOPE=dut` (biến môi trường của `power_soc.tcl`).

## 8. File

| File | Nội dung |
|------|----------|
| `tb/soc/tb_soc.v` | Ở chế độ GLS: `+vcd=<file>` và define `GLS_SAIF`, cửa sổ từ reset nhả đến ghi `tohost` |
| `scripts/gls_soc.sh` | `SAIF=1`, `VCD=1`, `BENCH=1` và các benchmark rv32im |
| `syn/scripts/power_soc.tcl` | Genus: netlist, SDC 10 ns, activity, `report_power` |
| `scripts/power_soc.sh` | Chạy Genus cho từng trường hợp, viết bảng `summary.md` (`make power-soc`) |
| `power/run_power_post_meas.sh`, `power/power_post_meas.tcl` | Như `run_power_post.sh`, thêm `MEAS_PERIOD` (mục 10) |

## 9. PWR-02: công suất sau layout (26/11)

Chủ: Nguyên. Layout `_p9` (`DBS/route_eco.enc`), SPEF sau ECO, SAIF của PWR-01 (mô phỏng ở 10 ns), Innovus 21.19, góc slow. Database giữ SDC 9 ns của PnR, nên report ghi `Clock Period: 0.009000 usec` (mục 9.1, nhận xét cuối). Cách chạy trên server:

```bash
ACT_DIR=$HOME/RV32i-SoC-main/syn/out_soc/gls_pwr bash power/run_power_post.sh
```

Report ở `appendix/power_soc_post/`. Công suất tính bằng mW. Năng lượng và EPI tính như mục 5.

| Testcase | Leakage | Internal | Switching | Tổng (mW) | So với PWR-01 (lần) | Năng lượng (µJ) | EPI (pJ/lệnh) |
|----------|--------:|---------:|----------:|----------:|--------------------:|----------------:|--------------:|
| `soc` | 0,0179 | 0,3078 | 0,2543 | 0,5800 | 1,90 | 0,0143 | 8,89 |
| `dma` | 0,0195 | 0,3759 | 0,3587 | 0,7541 | 1,97 | 0,0946 | 10,55 |
| `i2c` | 0,0185 | 0,3233 | 0,2742 | 0,6161 | 1,92 | 0,0093 | 8,69 |
| `spi_pwm` | 0,0186 | 0,3581 | 0,3152 | 0,6919 | 1,93 | 0,0180 | 9,32 |
| `soc_fw_rv32im` | 0,0189 | 0,4602 | 0,4857 | 0,9647 | 2,02 | 2,3923 | 11,02 |
| `coremark_rv32im` | 0,0202 | 0,4360 | 0,4507 | 0,9069 | 1,99 | 9,4384 | 10,23 |
| `dhrystone_rv32im` | 0,0211 | 0,3944 | 0,3916 | 0,8071 | 1,97 | 3,0530 | 10,01 |
| `accel_bench_rv32im` | 0,0198 | 0,4119 | 0,4071 | 0,8389 | 1,98 | 1,3640 | 11,59 |

Nhận xét và giới hạn:

- Công suất sau layout bằng 1,90 đến 2,02 lần trước layout. Phần tăng chủ yếu ở logic tổ hợp, sau đó tới cây clock (bảng tách nhóm ở dưới). Hai bước dùng hai công cụ khác nhau (Genus và Innovus).
- Gán activity từ SAIF: ngõ vào, flop và ngõ ra macro 100%, tổng số net 80,7%. Phần còn lại do Innovus tự lan truyền.
- Chỉ có góc slow, RC typical.
- PD-08 sau đó chỉ sửa lưới `VSS` (`route_trim.enc`), netlist và dây tín hiệu không đổi, nên nhóm không chạy lại.

### 9.1 Công suất theo nhóm cell

Innovus tách công suất theo nhóm trong bảng `Group` của `appendix/power_soc_post/<testcase>/power.rpt`. Cột Clock là tổng hai dòng `Clock (Combinational)` và `Clock (Sequential)`, khớp dòng `clk` trong bảng `Clock` của report (CoreMark 0,17 mW). Đơn vị mW.

| Testcase | Sequential | Combinational | Clock | Clock / tổng | Macro | Leakage macro | Tổng | Phần tăng do logic tổ hợp | Phần tăng do clock |
|----------|-----------:|--------------:|------:|-------------:|------:|--------------:|-----:|--------------------------:|-------------------:|
| `soc` | 0,1518 | 0,2304 | 0,1650 | 28,4% | 0,0329 | 0,0161 | 0,5800 | 56% | 41% |
| `dma` | 0,1658 | 0,3844 | 0,1663 | 22,0% | 0,0377 | 0,0176 | 0,7541 | 67% | 30% |
| `i2c` | 0,1578 | 0,2569 | 0,1656 | 26,9% | 0,0359 | 0,0167 | 0,6161 | 59% | 38% |
| `spi_pwm` | 0,1655 | 0,3256 | 0,1664 | 24,1% | 0,0343 | 0,0168 | 0,6919 | 64% | 34% |
| `soc_fw_rv32im` | 0,1961 | 0,5654 | 0,1694 | 17,6% | 0,0339 | 0,0170 | 0,9647 | 75% | 24% |
| `coremark_rv32im` | 0,1838 | 0,5153 | 0,1700 | 18,7% | 0,0379 | 0,0184 | 0,9069 | 73% | 26% |
| `dhrystone_rv32im` | 0,1710 | 0,4279 | 0,1681 | 20,8% | 0,0402 | 0,0193 | 0,8071 | 69% | 29% |
| `accel_bench_rv32im` | 0,1794 | 0,4551 | 0,1671 | 19,9% | 0,0373 | 0,0180 | 0,8389 | 70% | 28% |

Hai cột cuối so với PWR-01. Report Genus chia nhóm `register`, `logic`, `clock`, `bbox` (macro). Phần tăng do logic tổ hợp là Combinational sau layout trừ `logic` trước layout. Phần tăng do clock là Clock sau layout trừ `clock` trước layout. Hai cách chia nhóm của hai tool không trùng hẳn, nên đây là ước lượng.

Nhận xét:

- Cây clock tốn khoảng 0,17 mW ở mọi testcase, tức 18 đến 28% tổng. Trước layout Genus chỉ tính khoảng 0,053 mW vì chưa có cây clock của CTS.
- Phần tăng sau layout đến chủ yếu từ logic tổ hợp (56 đến 75%), cây clock chiếm 24 đến 41%. Sequential và macro gần như không đổi. Nguyên nhân dự kiến là tải dây thật thay cho wireload, buffer sửa hold và tối ưu sau route, và 19,3% net không có SAIF do Innovus tự lan truyền.
- Macro SRAM chỉ chiếm khoảng 4% tổng. Phần động của cả 8 macro chỉ 0,017 đến 0,021 mW, tức khoảng 0,2 pJ mỗi chu kỳ, dù IMEM được đọc gần như mỗi chu kỳ. Số này thấp so với SRAM thật ở 45 nm. Nó phụ thuộc vào số liệu công suất trong `sram_2k_macro.lib` của môn, nhóm không kiểm được. Công suất tổng vì vậy có thể thấp hơn thực tế ở phần SRAM.
- `power_post.tcl` không nạp SDC 10 ns, nên Innovus dùng chu kỳ 9 ns của PnR. Net có SAIF (80,7%) lấy đúng toggle của mô phỏng 10 ns, dòng `clk` có toggle 199,97 MHz. 19,3% net còn lại do Innovus tự lan truyền có thể tính theo 111 MHz, nên phần này có thể cao hơn thực tế một chút. Trên V2-13, sửa chu kỳ đo không làm đổi công suất (mục 10), nhưng SAIF ở đó gán 99,5% net. V1 chưa chạy lại nên chưa kết luận được cho V1.
- Leakage của macro chiếm khoảng 91% leakage tổng (CoreMark 0,0184 trên 0,0202 mW). Leakage của cell chuẩn chỉ khoảng 0,002 mW.

## 10. V2: đặt chu kỳ đo bằng MEAS_PERIOD (13/12)

**Kết luận (14/12):** giả thuyết "net không có trong SAIF bị tính phóng đại khoảng 1,5 lần" là **sai** với V2. SAIF phủ 99,5% net, nên cách đo cũ vẫn đúng. Chênh khoảng 28% giữa SAIF có SDF và zero delay chủ yếu do glitch. Số chính thức của V2 dùng SAIF có SDF.

### 10.1 Giả thuyết ban đầu và phép thử

`power_post.tcl` mở database bằng `restoreDesign`, nên Innovus nạp lại constraint mode của PnR, gồm cả chu kỳ clock lúc PnR. Net có trong SAIF lấy đúng toggle của mô phỏng 10 ns. Nhóm từng nghi net không được SAIF gán bị Innovus tính theo chu kỳ của SDC, tức ở tần số cao hơn lần mô phỏng (tỉ lệ net này là 19,3% ở PWR-02):

| Layout | Chu kỳ SDC trong database | Tần số theo SDC | So với SAIF 10 ns |
|--------|--------------------------:|--------------------:|------------------:|
| V1 `_p9` (PWR-02) | 9 ns | 111 MHz | 1,11 lần |
| V2-13 `_v2_12`, `_ctrl` | 6,667 ns | 150 MHz | 1,5 lần |
| V2-F `p48` | 4,8 ns | 208 MHz | 2,08 lần |

Nếu đúng thì mỗi layout bị tính thừa một mức khác nhau, và không so được EPI giữa các layout. Để thử, sau `set_power_analysis_mode`, tạo lại clock theo chu kỳ của lần mô phỏng, rồi đặt lại clock propagated vì `create_clock` trả clock về dạng lý tưởng:

```tcl
set_interactive_constraint_modes [all_constraint_modes -active]
create_clock -name clk -period $MEAS_PERIOD -waveform [list 0 [expr {$MEAS_PERIOD / 2.0}]] [get_ports clk]
set_propagated_clock [all_clocks]
set_interactive_constraint_modes {}
```

Bản có sửa là `power/power_post_meas.tcl`, chạy bằng `power/run_power_post_meas.sh`. Script gốc giữ nguyên để chạy lại được số cũ. Không đặt `MEAS_PERIOD` thì hai bản cho cùng kết quả. Cách chạy trên server:

```bash
DB=<route.enc.dat> PNR=<pnr/out_soc...> ACT_DIR=<thư mục GLS có saif/> OUT=power/run_post_meas \
  PERIOD=10 MEAS_PERIOD=10 T="coremark_rv32im dhrystone_rv32im accel_bench_rv32im" \
  bash power/run_power_post_meas.sh
```

Kiểm `clocks_meas.rpt` trong `OUT` phải ghi chu kỳ 10 ns, và `steps.txt` có dòng `clock period set to 10 ns (MEAS_PERIOD)`.

Ở cả hai lần chạy V2-13 (12/12), `steps.txt` có dòng `clock period set to 10 ns (MEAS_PERIOD)` và `clocks_meas.rpt` ghi chu kỳ 10,000 ns, clock propagated. Vậy phần sửa đã có hiệu lực.

### 10.2 Kết quả phép thử

Công suất tổng (mW), góc slow. Hai cột "chưa sửa" là số đo trước khi có `MEAS_PERIOD`:

| SAIF | Testcase | V2-13 chưa sửa | V2-13 `MEAS_PERIOD=10` | `_ctrl` chưa sửa | V2-13 đã sửa so với `_ctrl` |
|------|----------|---------------:|-----------------------:|-----------------:|----------------------------:|
| Zero delay | `coremark_rv32im` | 1,041 | 1,04101 | 1,040 | +0,1% |
| Zero delay | `dhrystone_rv32im` | 0,925 | 0,92492 | 0,906 | +2,1% |
| Có SDF | `coremark_rv32im` | - | 1,32905 | 1,344 | −1,1% |
| Có SDF | `dhrystone_rv32im` | - | 1,17931 | 1,160 | +1,7% |

- Bằng chứng trực tiếp là hai dòng zero delay: cùng layout V2-13, cùng SAIF, trước và sau khi sửa ra cùng một số. Nếu giả thuyết đúng thì số sau khi sửa phải giảm rõ.
- `_ctrl` là layout khác (netlist V1), nên hai cột cuối chỉ là kiểm chéo. Chênh trong khoảng 2% và không cùng chiều, nên cũng không có dấu hiệu phóng đại.
- Lý do: `power.rpt` của V2-13 ghi `Total Design annotation coverage: 31236/31390 = 99.509399%`. Năm bản V2-F có đo là 99,87 đến 99,99%. Chỉ còn dưới 0,5% net không có trong SAIF, nên chu kỳ SDC gần như không ảnh hưởng.
- SAIF của V2 ghi trên chính netlist layout. SAIF của PWR-02 ghi trên netlist Genus rồi dùng cho layout, nên chỉ gán được 80,7% net (mục 9). V1 chưa chạy lại với `MEAS_PERIOD`, nên giới hạn ở mục 9.1 vẫn còn.
- `MEAS_PERIOD` không gây hại. Nhóm giữ nó ở các lần đo V2 để mọi layout có cùng điều kiện.

### 10.3 SDF và zero delay: phần chênh là glitch

V2-13, `MEAS_PERIOD=10`, đơn vị mW:

| Testcase | SAIF | Leakage | Internal | Switching | Tổng | Năng lượng (µJ) | EPI (pJ/lệnh) |
|----------|------|--------:|---------:|----------:|-----:|----------------:|--------------:|
| `coremark_rv32im` | **Có SDF** | 0,0204 | 0,6295 | 0,6791 | **1,3291** | 13,8316 | **15,0** |
| `coremark_rv32im` | Zero delay | 0,0207 | 0,5073 | 0,5130 | 1,0410 | 10,8339 | 11,7 |
| | Chênh | −1% | +24% | +32% | **+27,7%** | | |
| `dhrystone_rv32im` | **Có SDF** | 0,0211 | 0,5625 | 0,5957 | **1,1793** | 4,4611 | **14,6** |
| `dhrystone_rv32im` | Zero delay | 0,0215 | 0,4576 | 0,4457 | 0,9249 | 3,4987 | 11,5 |
| | Chênh | −2% | +23% | +34% | **+27,5%** | | |

- Hai lần đo cùng layout, cùng chương trình, cùng số chu kỳ. Chỉ khác delay trong mô phỏng. Phần tăng nằm ở internal và switching, còn leakage gần như không đổi. Đó là dấu hiệu của glitch: các ngõ vào một cổng tới lệch nhau nên ngõ ra chuyển mức thêm, và chỉ mô phỏng có delay mới thấy.
- Số chính thức của V2 là số có SDF. Khi so hai layout phải dùng cùng loại SAIF.
- Năm bản V2-F (trừ `opt46`) cũng đo với SAIF có SDF. Bảng ở `docs/evaluation/ppa_results.md` mục 10.2.
- Report ở `appendix/power_soc_v2_12/` (`sdf/`, `zero_delay/`) và `appendix/v2f_survey/<bản>/power/`.
