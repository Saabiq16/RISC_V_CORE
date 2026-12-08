.section .text
.globl _start
_start:
    la   x1, target1
    jalr x2, x1, 0
    addi x10, x0, 99
    jal  x0, skip1
target1:
    addi x10, x0, 1
skip1:
    la   x3, before_target2
    jalr x4, x3, 4
    addi x11, x0, 99
    jal  x0, skip2
before_target2:
    addi x0, x0, 0
target2:
    addi x11, x0, 1
skip2:
    la   x5, target3
    jalr x6, x5, 1
    addi x12, x0, 99
    jal  x0, skip3
target3:
    addi x12, x0, 1
skip3:
jalr4:
    la   x7, target4
    jalr x8, x7, 0
    addi x13, x0, 99
    jal  x0, skip4
target4:
    addi x13, x0, 1
skip4:
loop: jal x0, loop
