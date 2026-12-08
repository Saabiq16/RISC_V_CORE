.section .text
.globl _start
_start:
addi x0, x0, 5
add  x1, x0, x0
addi x2, x0, 1
addi x3, x0, 0
addi x4, x0, -1
lui  x5, 0x80000
lui  x6, 0x80000
addi x6, x6, -1
add  x7, x5, x5
add  x8, x6, x2
addi x9,  x0, 0
addi x10, x0, 1000
sw   x4, 0(x9)
sw   x5, 0(x10)
lw   x11, 0(x9)
lw   x12, 0(x10)
blt  x5, x6, edge_blt_taken
addi x20, x0, 99
jal  x0, edge_blt_done
edge_blt_taken:
addi x20, x0, 1
edge_blt_done:
beq  x0, x3, edge_beq_taken
addi x21, x0, 99
jal  x0, edge_beq_done
edge_beq_taken:
addi x21, x0, 1
edge_beq_done:
jal  x0, edge_jump_target
addi x22, x0, 99
edge_jump_target:
addi x22, x0, 1
addi x13, x0, 7
addi x14, x13, 1
add  x15, x14, x14
loop: jal x0, loop
