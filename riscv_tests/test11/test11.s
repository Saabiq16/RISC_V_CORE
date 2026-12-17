# test11: branch / jump flush. Every taken branch or jump is followed by
# wrong-path instructions that would change a register or memory if the
# flush failed. Run this UNPADDED. Expected values come from the
# differential testbench; the comments are for reading the waveform.
.section .text
.globl _start
_start:
    addi x1, x0, 1
    addi x2, x0, 2
    addi x3, x0, 0x80          # data base

# A: taken beq, wrong path has a register write and a store
    beq  x1, x1, A1
    addi x10, x0, 111          # wrong path, was in ID  -> x10 must stay 0
    sw   x1, 0(x3)             # wrong path, was in IF  -> mem[0x80] must stay 0
    addi x11, x0, 222          # never fetched
A1:
    addi x12, x0, 1

# B: not-taken branch, the instructions behind it must execute
    bne  x1, x1, B1
    addi x13, x0, 5
    addi x14, x0, 6
B1:
    addi x15, x0, 7

# C: backward loop, taken 4 times
    addi x16, x0, 0
    addi x17, x0, 5
C1:
    addi x16, x16, 1
    blt  x16, x17, C1
    addi x18, x0, 9

# D: jal, wrong path writes registers
    jal  x19, D1
    addi x20, x0, 111
    addi x21, x0, 222
D1:
    addi x22, x0, 3

# E: jalr
    la   x23, E1
    jalr x24, x23, 0
    addi x25, x0, 111
    addi x26, x0, 222
E1:
    addi x27, x0, 4

# F: two taken branches back to back
    beq  x0, x0, F1
    addi x28, x0, 111
    addi x29, x0, 222
F1:
    beq  x0, x0, F2
    addi x28, x0, 111
    addi x29, x0, 222
F2:
    addi x30, x0, 8

# G: load, then a branch that uses it (load-use stall, then flush)
    sw   x2, 4(x3)             # mem[0x84] = 2
    lw   x5, 4(x3)
    beq  x5, x2, G1
    addi x6, x0, 111
    addi x7, x0, 222
G1:
    addi x8, x0, 10

# H: branch over a single instruction
    beq  x0, x0, H1
    addi x9, x0, 111
H1:
    addi x9, x0, 12

# I: wrong path is a load, x31 must stay 0
    beq  x0, x0, I1
    lw   x31, 0(x3)
    lw   x31, 4(x3)
I1:
    addi x4, x0, 15

# J: branch, wrong path is a taken jump (must not redirect)
    beq  x0, x0, J1
    jal  x0, J_BAD
    addi x20, x0, 123
J1:
    addi x21, x0, 16
    jal  x0, J_END
J_BAD:
    addi x21, x0, 99
J_END:
loop:
    jal  x0, loop
