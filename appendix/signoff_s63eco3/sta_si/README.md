# s63eco3: Tempus with SI off and on

Same netlist, SPEF, SDC and script at 6.667 ns, only the SI setting differs (21 Dec).

| Run | Setup (ns) | Hold (ns) | Recovery (ns) | Removal (ns) |
| --- | --- | --- | --- | --- |
| `si_false`, as in the submitted report | +0.022 | +0.019 | +4.776 | +0.032 |
| `si_true` | -0.033 | +0.005 | +4.702 | +0.030 |

`s63g` fixes the setup violations with a 4-cell ECO ([reports](../../signoff_s63g/README.md)).
