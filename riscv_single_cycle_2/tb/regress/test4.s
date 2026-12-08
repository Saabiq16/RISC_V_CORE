.section .text
.globl _start
_start:
    addi x1, x0, 0x20
    addi x2, x0, -1
    sw   x2, 0(x1)
    lw   x3, 0(x1)
    lb   x4, 0(x1)
    lbu  x5, 0(x1)
    lh   x6, 0(x1)
    lhu  x7, 0(x1)
    addi x8, x0, 0x7F
    sb   x8, 4(x1)
    lb   x9, 4(x1)
    lbu  x10, 4(x1)
    addi x11, x0, 0x11
    addi x12, x0, 0x22
    addi x13, x0, 0x33
    addi x14, x0, 0x44
    sb   x11, 8(x1)
    sb   x12, 9(x1)
    sb   x13, 10(x1)
    sb   x14, 11(x1)
    lw   x15, 8(x1)
    addi x16, x0, -1
    sw   x16, 12(x1)
    addi x17, x0, 0x0000
    sh   x17, 12(x1)
    lw   x18, 12(x1)
loop: jal x0, loop
