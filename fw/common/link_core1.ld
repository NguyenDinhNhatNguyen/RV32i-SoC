/* link_core1.ld - memory layout for programs of the second core (V2-26, docs/spec/v2_map.md
 * section 7.1).
 * .text in IMEM1 from 0x0000_8000 (4 KB, reset PC of core 1). .rodata, .data, .bss and the
 * stack in the upper half of DMEM from 0x1000_2000 (8 KB).
 * The first core keeps link.ld. A dual-core program must keep the data of the first core
 * in the lower half of DMEM (0x1000_0000 to 0x1000_1FFF), otherwise the two images overlap.
 * Load address = run address, as in link.ld. The first core (or the testbench) copies the
 * image into IMEM1 over the bus before it sets CORE1_CTRL.RUN.
 */
OUTPUT_ARCH("riscv")
ENTRY(_start)

MEMORY
{
    IMEM1 (rx) : ORIGIN = 0x00008000, LENGTH = 4K
    DMEM1 (rw) : ORIGIN = 0x10002000, LENGTH = 8K
}

SECTIONS
{
    .text : {
        *(.text.init)               /* _start must come first */
        *(.text .text.*)
    } > IMEM1

    .rodata : ALIGN(4) {
        *(.rodata .rodata.* .srodata .srodata.*)
    } > DMEM1

    .data : ALIGN(4) {
        *(.data .data.*)
        __global_pointer$ = . + 0x800;
        *(.sdata .sdata.*)
    } > DMEM1

    /* Only the first core reports results, kept so that shared test macros still link */
    .tohost : ALIGN(64) {
        *(.tohost)
    } > DMEM1

    .bss (NOLOAD) : ALIGN(4) {
        __bss_start = .;
        *(.sbss .sbss.* .bss .bss.* COMMON)
        . = ALIGN(4);
        __bss_end = .;
    } > DMEM1

    __stack_top = ORIGIN(DMEM1) + LENGTH(DMEM1);

    /* Same as link.ld: keep .note sections out of address 0 */
    /DISCARD/ : {
        *(.note.gnu.build-id)
        *(.note.*)
    }
}
