# Genus V2-12, lõi 3 tầng, 6,667 ns (09/12, Phát)

`make synth-soc PERIOD=6.667` trong clone riêng ở commit `31de447` (RTL freeze, cấu hình mặc định). 8 macro, 4276 flop, 142 ICG, 0 scan flop, 0 latch, WNS +0,1 ps, 128 419 µm² gồm macro. `soc_run.sdc` là SDC của lần chạy. Netlist giao cho PnR V2-13, không đưa vào git. Phân tích ở `docs/implementation/timing_results.md` mục 10.1.
