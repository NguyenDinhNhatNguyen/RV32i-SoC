# Power soc_top after layout (PWR-02)

Layout /home/<user>/dual_runs/d9_irpw/d9.enc.dat, Innovus, slow corner, activity window clock 7.142857 ns. Power in mW, energy in uJ.

| Case | Cycles | Leakage | Internal | Switching | Total | Energy |
|------|-------:|--------:|---------:|----------:|------:|-------:|
| `dual_work_one` | 335680 | 0.03054327 | 1.48777324 | 1.57576978 | 3.09408629 | 7.4187 |
| `dual_work_wfi` | 336245 | 0.02348140 | 1.47581337 | 1.59739429 | 3.09668906 | 7.4375 |
| `dual_work_two` | 184225 | 0.03123786 | 2.20627190 | 2.41253034 | 4.65004010 | 6.1190 |
| `dual_work_dma` | 177620 | 0.03132878 | 2.20537669 | 2.34214072 | 4.57884618 | 5.8092 |
| `dhrystone_rv32im` | 382281 | 0.03144903 | 1.11381126 | 1.12906417 | 2.27432446 | 6.2102 |
| `coremark_rv32im` | 1114217 | 0.03075256 | 1.17802538 | 1.20822530 | 2.41700324 | 19.2362 |
