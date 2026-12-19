/* link_dual.ld - memory layout of the dual-core SoC tests (V2-29, fw/tests/soc/dual_*.S).
 * Same as link.ld for the first core, plus the section .core1 in IMEM1 from 0x0000_8000 (4 KB,
 * reset PC of the second core, docs/spec/v2_map.md section 6). scripts/elf2hex.py --imem1
 * writes it to a third image that tb_soc loads with +imem1=<hex>, so the second core can run
 * without a copy by the first core. A test that copies its code itself (dual_core.S) leaves
 * .core1 empty. Code of the second core must keep its data in the upper half of DMEM.
 */
OUTPUT_ARCH("riscv")
ENTRY(_start)

MEMORY
{
    IMEM (rx)  : ORIGIN = 0x00000000, LENGTH = 16K
    IMEM1 (rx) : ORIGIN = 0x00008000, LENGTH = 4K
    DMEM (rw)  : ORIGIN = 0x10000000, LENGTH = 16K
}

SECTIONS
{
    .text : {
        *(.text.init)               /* _start must come first */
        *(.text .text.*)
    } > IMEM

    .core1 : {
        __core1_start = .;
        *(.core1)
        __core1_end = .;
    } > IMEM1

    .rodata : ALIGN(4) {
        *(.rodata .rodata.* .srodata .srodata.*)
    } > DMEM

    .data : ALIGN(4) {
        *(.data .data.*)
        __global_pointer$ = . + 0x800;
        *(.sdata .sdata.*)
    } > DMEM

    .tohost : ALIGN(64) {
        *(.tohost)
    } > DMEM

    .bss (NOLOAD) : ALIGN(4) {
        __bss_start = .;
        *(.sbss .sbss.* .bss .bss.* COMMON)
        . = ALIGN(4);
        __bss_end = .;
    } > DMEM

    __stack_top = ORIGIN(DMEM) + LENGTH(DMEM);

    /* Some riscv gcc builds (Vitis on the school server) add .note.gnu.build-id. With no
     * output section for it the linker puts it at address 0, before _start.
     */
    /DISCARD/ : {
        *(.note.gnu.build-id)
        *(.note.*)
    }
}
