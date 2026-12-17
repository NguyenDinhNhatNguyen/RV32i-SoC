# -O3 flag and word-wise strcpy

Measures the effect of the `-O3` compiler flag and a word-wise `strcpy` on Dhrystone and CoreMark. Run on `soc_top` (`make bench-soc`) with both the 3-stage and the 5-stage core. Run date: 02 Dec 2026, repository at commit `15d538c`.

## 1. Software changes

- `fw/bench/common/bench.c`: added a `BENCH_STR_WORD` branch in `strcpy`.
  - Copies word by word when both `src` and `dst` are 4-byte aligned and the word contains no zero byte.
  - Tests for a zero byte with `(w - 0x01010101) & ~w & 0x80808080`.
  - A word that contains a zero byte is copied byte by byte as before, so nothing is written past the end of the string.
  - Without `-DBENCH_STR_WORD`, `strcpy` is identical to the old version.
- `memset`, `strcmp` and `memcpy` are unchanged.
- The Dhrystone and CoreMark sources are unchanged.

## 2. How to run

Inside the container (`scripts/eda.sh run "..."`):

```sh
rm -rf tb/core/out/bench_soc
make bench-soc T='dhrystone coremark' CORE5=0 BENCH_OPT='-O2 -DBENCH_STR_WORD'
```

- `CORE5=1` runs with the 5-stage core.
- `BENCH_OPT` on the command line replaces the default `-O2` flag. CoreMark prints this flag again in its log.
- **Delete `tb/core/out/bench_soc` every time the flags change.** The ELF file does not depend on the flags, so without deleting it make reuses the old one.
- With `-O3`, CoreMark does not link (section 4) and make stops. Use `make -k` so that Dhrystone still builds, then run it separately with `scripts/bench_soc_run.sh`.

## 3. Dhrystone results (500 iterations)

The "Stall SB/SH" column is the number of wait cycles of byte and halfword stores to DMEM, counted by `bench_soc_mon`.

| ISA | Core | Flag | strcpy | .text (B) | instret | Cycles | CPI | Stall SB/SH | DMIPS/MHz |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| rv32i | 3-stage | -O2 | byte | 6,904 | 282,521 | 323,022 | 1.143 | 16,500 | **0.881** |
| rv32i | 3-stage | -O2 | word | 7,020 | 250,521 | 278,521 | 1.112 | 2,500 | 1.022 |
| rv32i | 3-stage | -O3 | byte | 9,196 | 282,021 | 321,525 | 1.140 | 16,500 | 0.885 |
| rv32i | 3-stage | -O3 | word | 9,312 | 250,021 | 277,024 | 1.108 | 2,500 | 1.027 |
| rv32im | 3-stage | -O2 | byte | 6,568 | 267,521 | 322,521 | 1.206 | 16,500 | **0.882** |
| rv32im | 3-stage | -O2 | word | 6,684 | 235,521 | 278,020 | 1.180 | 2,500 | 1.024 |
| rv32im | 3-stage | -O3 | byte | 8,948 | 267,021 | 320,523 | 1.200 | 16,500 | 0.888 |
| rv32im | 3-stage | -O3 | word | 9,064 | 235,021 | 276,521 | 1.177 | 2,500 | 1.029 |
| rv32i | 5-stage | -O2 | byte | 6,904 | 282,521 | 400,046 | 1.416 | 16,500 | **0.711** |
| rv32i | 5-stage | -O2 | word | 7,020 | 250,521 | 362,043 | 1.445 | 2,500 | 0.786 |
| rv32i | 5-stage | -O3 | byte | 9,196 | 282,021 | 400,046 | 1.418 | 16,500 | 0.711 |
| rv32i | 5-stage | -O3 | word | 9,312 | 250,021 | 362,043 | 1.448 | 2,500 | 0.786 |
| rv32im | 5-stage | -O2 | byte | 6,568 | 267,521 | 389,558 | 1.456 | 16,500 | **0.731** |
| rv32im | 5-stage | -O2 | word | 6,684 | 235,521 | 354,546 | 1.505 | 2,500 | 0.803 |
| rv32im | 5-stage | -O3 | byte | 8,948 | 267,021 | 391,043 | 1.464 | 16,500 | 0.728 |
| rv32im | 5-stage | -O3 | word | 9,064 | 235,021 | 354,534 | 1.509 | 2,500 | 0.803 |

Bold numbers are the reference configuration (`-O2`, original `strcpy`). The 3-stage `-O2` byte rows match `docs/evaluation/benchmarks.md`. All 16 runs print "final values OK".

## 4. CoreMark results (3 iterations)

| ISA | Core | Flag | strcpy | .text (B) | Cycles | CPI | CoreMark/MHz |
| --- | --- | --- | --- | --- | --- | --- | --- |
| rv32i | 3-stage | -O2 | byte and word | 15,272 / 15,392 | 2,380,148 | 1.105 | 1.260 |
| rv32im | 3-stage | -O2 | byte and word | 14,232 / 14,352 | 934,641 | 1.094 | 3.210 |
| rv32i | 5-stage | -O2 | byte and word | 15,272 / 15,392 | 2,778,922 | 1.290 | 1.080 |
| rv32im | 5-stage | -O2 | byte and word | 14,232 / 14,352 | 1,100,950 | 1.288 | 2.725 |
| rv32i | both | -O3 | both | IMEM overflow 4,868 B | | | |
| rv32im | both | -O3 | both | IMEM overflow 3,804 B | | | |

- CoreMark does not call `strcpy` in the measured region, so both `strcpy` versions give identical numbers.
- With `-O3`, the CoreMark code needs about 21.3 KB (rv32i) and 20.2 KB (rv32im). IMEM0 of V1 and V2 is only 16 KB (`docs/spec/v2_map.md`), so it cannot run on `soc_top`.

## 5. Observations

- **Word-wise strcpy is a large gain for Dhrystone.**
  - 3-stage core: 0.881 to 1.022 DMIPS/MHz (16 % higher).
  - 5-stage core: 0.711 to 0.786 (11 % higher).
  - Each run saves 64 instructions and 28 byte stores (33 down to 5).
  - The hardware is unchanged, and CoreMark is not affected.
- **-O3 gives almost no benefit.**
  - Dhrystone on the 3-stage core gains only 0.5 %. The 5-stage core gains nothing, and rv32im even drops slightly (0.731 to 0.728).
  - The Dhrystone code grows by about 33 %, and CoreMark does not fit in the 16 KB IMEM.
- **Recommendation:** keep `-O2` and do not use `-O3`. Use the word-wise `strcpy` if it is accepted.
- **Reporting:**
  - The official figure remains `-O2` with the original `strcpy` (0.881 and 0.882 DMIPS/MHz), so it stays comparable with earlier and published numbers.
  - Numbers with the word-wise `strcpy` must be reported separately with the note "word-optimised strcpy". Dhrystone results depend heavily on the string library.

## 6. Notes on the 5-stage core

- Outside the scope of this flag study, but the table shows that the 5-stage core is currently clearly slower than the earlier CPI estimate.
  - Dhrystone has a CPI of 1.416 on `soc_top`, against 1.143 on the 3-stage core.
  - The earlier estimate for rv32i Dhrystone on `tb_core` was in the range 1.13–1.27.
- With this CPI, the 5-stage core needs a clock above about 124 MHz (Dhrystone) and 118 MHz (CoreMark rv32im) to beat V1 at 100 MHz (computed from the cycle ratio).
- The places where Dhrystone loses cycles in the 5-stage core should be examined.
