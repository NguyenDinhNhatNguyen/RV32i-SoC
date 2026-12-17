# Tempus trước layout của netlist V2 (09/12, Phát, V2-12)

Tempus 4 view (`VIEWS=cross`), clock lý tưởng, SDC là `soc_run.sdc` của từng lần Genus (6,667 ns). Phân tích ở `docs/implementation/timing_results.md` mục 10.2.

| Thư mục | Netlist | Setup | Hold | Recovery | Removal |
| --- | --- | --- | --- | --- | --- |
| `c3` | V2-12 một lõi (`appendix/synth_soc_v2_12/`, `31de447`) | -0,036 | -0,144 | +5,188 | -0,041 |
| `core1` | Hai lõi `CORE1=1` của Phúc (9 macro, `b3f4b25`) | -0,065 | -0,151 | +5,060 | -0,042 |

Hold và removal âm là bình thường trước CTS.
