.section .text
.globl _start
_start:
    jal x1, jal_target
    addi x10, x0, 99
jal_target:
    addi x10, x0, 1
    jal x0, jal_x0_target
    addi x11, x0, 99
jal_x0_target:
    addi x11, x0, 1
    addi x12, x0, 1
    addi x13, x0, 5
    add  x14, x13, x0
jal2:
    jal x2, jal2_target
    addi x15, x0, 99
jal2_target:
    addi x15, x0, 1
loop: jal x0, loop
