.section .text
.globl _start
_start:
    addi x1, x0, 5
    addi x2, x0, 5
    beq  x1, x2, beq_taken
    addi x10, x0, 99
beq_taken:
    addi x10, x0, 1
    addi x3, x0, 5
    addi x4, x0, 6
    beq  x3, x4, beq_bad
    addi x11, x0, 1
    jal  x0, beq_done
beq_bad:
    addi x11, x0, 99
beq_done:
    addi x1, x0, 5
    addi x2, x0, 6
    bne  x1, x2, bne_taken
    addi x12, x0, 99
bne_taken:
    addi x12, x0, 1
    addi x3, x0, 5
    addi x4, x0, 5
    bne  x3, x4, bne_bad
    addi x13, x0, 1
    jal  x0, bne_done
bne_bad:
    addi x13, x0, 99
bne_done:
    addi x1, x0, -5
    addi x2, x0, 3
    blt  x1, x2, blt_taken
    addi x14, x0, 99
blt_taken:
    addi x14, x0, 1
    addi x3, x0, 5
    addi x4, x0, 3
    blt  x3, x4, blt_bad
    addi x15, x0, 1
    jal  x0, blt_done
blt_bad:
    addi x15, x0, 99
blt_done:
    lui  x5, 0x80000
    addi x6, x0, 1
    blt  x5, x6, blt_ovf_taken
    addi x16, x0, 99
blt_ovf_taken:
    addi x16, x0, 1
    addi x1, x0, 3
    addi x2, x0, -5
    bge  x1, x2, bge_taken
    addi x17, x0, 99
bge_taken:
    addi x17, x0, 1
    addi x3, x0, -5
    addi x4, x0, 3
    bge  x3, x4, bge_bad
    addi x18, x0, 1
    jal  x0, bge_done
bge_bad:
    addi x18, x0, 99
bge_done:
    addi x7, x0, 1
    lui  x8, 0x80000
    bge  x7, x8, bge_ovf_taken
    addi x23, x0, 99
bge_ovf_taken:
    addi x23, x0, 1
    addi x1, x0, 1
    addi x2, x0, 2
    bltu x1, x2, bltu_taken
    addi x19, x0, 99
bltu_taken:
    addi x19, x0, 1
    addi x3, x0, -1
    addi x4, x0, 1
    bltu x3, x4, bltu_bad
    addi x20, x0, 1
    jal  x0, bltu_done
bltu_bad:
    addi x20, x0, 99
bltu_done:
    addi x1, x0, -1
    addi x2, x0, 1
    bgeu x1, x2, bgeu_taken
    addi x21, x0, 99
bgeu_taken:
    addi x21, x0, 1
    addi x3, x0, 1
    addi x4, x0, -1
    bgeu x3, x4, bgeu_bad
    addi x22, x0, 1
    jal  x0, bgeu_done
bgeu_bad:
    addi x22, x0, 99
bgeu_done:
loop: jal x0, loop
