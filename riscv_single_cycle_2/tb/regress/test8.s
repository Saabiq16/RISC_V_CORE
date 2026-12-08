.section .text
.globl _start
_start:
    addi x1, x0, 12
    addi x2, x0, 8
    add  x3, x1, x2
    sub  x4, x1, x2
    slli x5, x3, 2
    andi x6, x5, 0xFF
    addi x7, x0, 0x40
    sw   x3, 0(x7)
    sw   x4, 4(x7)
    sw   x5, 8(x7)
    sb   x6, 12(x7)
    lw   x8,  0(x7)
    lw   x9,  4(x7)
    lw   x10, 8(x7)
    lbu  x11, 12(x7)
    add  x12, x8, x9
    sub  x13, x10, x12
    addi x14, x0, 56
    beq  x13, x14, combined_match
    addi x20, x0, 99
    jal  x0, combined_after_branch
combined_match:
    addi x20, x0, 1
combined_after_branch:
    addi x15, x0, 5
    addi x21, x0, 0
combined_loop:
    addi x21, x21, 1
    addi x15, x15, -1
    bne  x15, x0, combined_loop
    jal  x16, combined_subroutine
combined_after_jal:
    addi x23, x0, 1
    jal  x0, combined_end
combined_subroutine:
    addi x22, x0, 1
    jalr x0, x16, 0
combined_end:
loop: jal x0, loop
