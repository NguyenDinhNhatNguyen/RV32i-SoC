# Genus V2-12, 3-stage core, 6.667 ns (09 Dec, Phát)

`make synth-soc PERIOD=6.667` in a separate clone at commit `31de447` (RTL freeze, default configuration). 8 macros, 4276 flops, 142 ICGs, 0 scan flops, 0 latches, WNS +0.1 ps, 128,419 µm² including macros. `soc_run.sdc` is the SDC of the run. The netlist is handed to PnR V2-13 and is not added to git. The analysis is in `docs/implementation/timing_results.md` section 10.1.
