// crt1.S - startup of the second core for C benchmarks (link_dual.ld, docs/dual_core.md).
// Must be the first object with a .core1 section, because core 1 starts at 0x0000_8000.
// Uses the gp of core 0 (same .data) and its own stack c1_stack, then calls c1_main, which
// does not return.
    .section .core1, "ax"
    .globl c1_start
c1_start:
    .option push
    .option norelax
    la   gp, __global_pointer$
    .option pop
    la   sp, c1_stack_top
    call c1_main
1:  wfi
    j    1b

    .bss
    .align 4
    .space 512
    .globl c1_stack_top
c1_stack_top:
