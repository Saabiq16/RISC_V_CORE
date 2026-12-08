.section .text
.globl _start
_start:
addi x1, x0, 15
addi x2, x0, -5
addi x3, x1, -20
slti x4, x2, 0
slti x5, x1, 0
sltiu x6, x1, 20
sltiu x7, x2, 1
xori x8, x1, -1
ori  x9, x1, 0x20
andi x10, x1, 0x0F
addi x11, x0, 1
slli x12, x11, 4
addi  x13, x0, -1
srli  x14, x13, 4
addi  x15, x0, -1
srai  x16, x15, 4
loop: jal x0, loop
