# riscv-arch-test through RISCOF

The official architecture test suite (submodule `fw/riscv-arch-test`, tag 3.10.0, the last release that uses RISCOF) runs on `tb_core`.
RISCOF compiles each test for the core and for Spike, runs both, and compares the signatures.

## What is in the repo

| File | Role |
| --- | --- |
| `tb/riscof/config_M0W1.ini`, `config_M1W1.ini` | RISCOF configuration for ENABLE_M=0 and 1 |
| `tb/riscof/rv32_core/` | DUT plugin, ISA yaml, platform yaml, env (`model_test.h`, `link.ld`) |
| `tb/riscof/spike_ref/` | Spike plugin used as the reference, uses the `spike_simple` env in the submodule |
| `scripts/arch_run.sh` | Compiles and runs one test on tb_core, writes `DUT-rv32_core.signature` |
| `tb/core/tb_core.v` | Adds the plusargs `+signature= +sig_begin= +sig_end=` to write the signature on PASS |

For arch-test, tb_core is compiled with a 2 MB IMEM (`-DCORE_TB_IMEM_SIZE`), because `jal-01` is about 1.7 MB and the branch tests are about 300 KB.
All sections are placed in IMEM as in `fw/common/link_isa.ld`.

For arch-test, the tb_core IMEM is placed at 0x8000_0000 (`-DCORE_TB_IMEM_BASE`, the core `RESET_PC` follows this value), which is the same as the Spike load address.
`link.ld`, `scripts/arch_run.sh` (`ARCH_IMEM_BASE`) and `elf2hex.py --imem-base` use the same address. The other tb_core tests stay at 0x0.
Reason: the signature of `misalign-jal-01` is `a0 - label address`, which depends on the load address. At 0x0 the core differs from Spike by exactly 0x80000000 even though the behaviour is identical.
Moving tb_core was chosen instead of running Spike at 0x0, because Spike puts the debug module at 0x0–0xFFF, the boot ROM at 0x1000 and the CLINT at 0x2000000.
Running Spike at 0x0 would require changing the Spike memory map and boot, while moving tb_core changes only one macro at compile time and does not touch the RTL.

The test set selected by the ISA yaml (RV32I/IM, Zicsr, Zifencei, no C, no misaligned access support):

- ENABLE_M=0: `I` (39 tests), `Zifencei/Fencei`, 15 `privilege` tests (`ecall`, `ebreak` and 13 `misalign-*` tests). Total 55.
- ENABLE_M=1: adds 8 `M` tests. Total 63.

RISCOF 3.10.0 also selects 41 `pmp32` tests. They need S/U-mode and PMP registers (the first instruction, a read of `medeleg`, already traps), but the core has only M-mode.
They cannot be excluded through the ISA yaml: all 41 tests have only the conditions `check ISA:=regex(.*32.*)` and `check ISA:=regex(.*I.*Zicsr.*)`,
and RISCOF (`eval_cond` in `riscof/framework/test.py`) evaluates only these `check` conditions. Excluding them would require dropping Zicsr from the ISA,
which would also lose `ecall`, `ebreak` and the `misalign-*` tests. So `make arch-core` runs `riscof testlist`, filters out `pmp32`, and only then runs `riscof run --testfile`.

## Run

```sh
git submodule update --init --recursive
make arch-core-dut          # core side only, no RISCOF/Spike needed
make arch-core              # RISCOF + Spike, report at tb/riscof/out/<configuration>/report.html
```

`make arch-core-dut` only checks that the tests compile, that the core reaches RVMODEL_HALT without an unexpected trap, and that the signature is written.
It does **not** check that the signature is correct. Only `make arch-core` shows that the core is standard compliant.
`make arch-core` counts Passed/Failed in `report.html` and returns an error if any test Failed (`riscof run` itself always returns 0).

## Result (23 Oct 2026)

Tools: RISCOF 1.25.3, riscv-isac 0.18.0, riscv-config 3.18.3, Spike 1.1.1-dev (riscv-isa-sim commit `6a13e0c5`, 21 Oct 2026),
riscv64-unknown-elf-gcc 13.2.0, Icarus Verilog 12.0, riscv-arch-test 3.10.0.

| Configuration | Tests | Passed | Failed |
| --- | --- | --- | --- |
| M0W1 (ENABLE_M=0) | 55 | 55 | 0 |
| M1W1 (ENABLE_M=1) | 63 | 63 | 0 |

`make arch-core` takes about 3 minutes. `make arch-core-dut`: 118/118 PASS (55 + 63).

Rerun on 11 Nov with the new container toolchain (GCC 16.1, binutils 2.47): `make arch-core-dut` 118/118 PASS after `scripts/arch_run.sh` was changed to compile with `-mno-relax`. Without this flag, binutils 2.47 inserts compressed `c.nop` instructions at the `.align` directives of `arch_test.h` and 88 tests hit an illegal instruction.

Rerun of `make arch-core` on 21 Nov on RTL main (already containing commit 513611d): M0W1 55/55, M1W1 63/63. The first run of the same day failed 1 test in each configuration (`privilege/misalign-jal-01`). Cause: after 51a7d85 only the core side was compiled with `-mno-relax`, the Spike side (`tb/riscof/spike_ref/riscof_spike_ref.py`) was not. The `.align` padding in the test was therefore in different places in my.elf and ref.elf. After the trap, Spike ran into `.short 0x0000` and wrote extra illegal-instruction records. `-mno-relax` was added to the Spike side. Spike runs with `--isa=rv32i_zicsr_zifencei`, without C.

The first run (same day) had 2 mismatching tests in both configurations, now fixed:

- `privilege/ebreak`: the core wrote mtval = 0, Spike wrote the PC of the EBREAK instruction. The core was changed to write the PC (D-035 in `docs/design/core_decisions.md`).
- `privilege/misalign-jal-01`: core 0xfffffda2, Spike 0x7ffffda2, caused only by the different load address. The tb_core IMEM for arch-test was moved to 0x8000_0000 (section above).

## Installing RISCOF and Spike (Ubuntu/WSL)

sudo is needed for the system packages:

```sh
sudo apt install -y python3-pip python3-venv device-tree-compiler build-essential git

# RISCOF 1.25.3 from pip, in its own venv (pulls in riscv-isac 0.18.0)
python3 -m venv ~/riscof-venv
~/riscof-venv/bin/pip install riscof==1.25.3
echo 'export PATH=$HOME/riscof-venv/bin:$PATH' >> ~/.bashrc

# Spike, installed into ~/.local. The submodules must be fetched before configure
git clone https://github.com/riscv-software-src/riscv-isa-sim.git ~/src/riscv-isa-sim
cd ~/src/riscv-isa-sim && git submodule update --init --recursive
mkdir -p build && cd build
../configure --prefix=$HOME/.local
make -j$(nproc) && make install
echo 'export PATH=$HOME/.local/bin:$PATH' >> ~/.bashrc
```

Open a new terminal and check: `riscof --version` (1.25.3) and `spike --help | head -1` (1.1.1-dev).
These commands run in a WSL shell, no container is needed.
The plugins use `riscv64-unknown-elf-gcc` for both the core and Spike. For another toolchain, change the `prefix` key in `config_*.ini`.

## When a test FAILs

- Core signature: `tb/riscof/out/<configuration>/<test path>/dut/DUT-rv32_core.signature`, with the log `tb.log` in the same directory.
- Spike signature: the `ref/` directory next to it.
- Rerun one test with an instruction trace: `scripts/arch_run.sh M1W1 <.S file> <directory> TEST_CASE_1=True`, then add `+trace` to the vvp command in `tb.log` if needed.
