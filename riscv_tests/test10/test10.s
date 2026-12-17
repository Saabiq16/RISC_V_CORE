# test10: load-use hazards, every way a load result can be consumed.
# Expected values come from the differential testbench (single-cycle core),
# the comments below are only for reading the waveform.
.section .text
.globl _start
_start:
    addi x1, x0, 0x80          # data base
    addi x2, x0, 21
    addi x3, x0, 4
    sw   x2, 0(x1)             # mem[0x80] = 21
    sw   x3, 4(x1)             # mem[0x84] = 4
    la   x4, jtarget
    sw   x4, 8(x1)             # mem[0x88] = address of jtarget
    sw   x1, 12(x1)            # mem[0x8c] = 0x80

# 1. load, then ALU op using it as rs1
    lw   x5, 0(x1)
    addi x6, x5, 1             # x6 = 22
# 2. load, then ALU op using it as rs2
    lw   x7, 4(x1)
    add  x8, x2, x7            # x8 = 25
# 3. load, then store of that value (store data)
    lw   x9, 0(x1)
    sw   x9, 16(x1)            # mem[0x90] = 21
# 4. load, then branch compare (taken)
    lw   x10, 0(x1)
    beq  x10, x2, br_ok
    addi x11, x0, 99           # skipped
br_ok:
    addi x11, x0, 1
# 5. load, then load that uses it as address
    lw   x12, 12(x1)           # x12 = 0x80
    lw   x13, 0(x12)           # x13 = 21
# 6. load, then jalr using it as base
    lw   x14, 8(x1)
    jalr x15, x14, 0
    addi x16, x0, 77           # skipped
jtarget:
    addi x16, x0, 2
# 7. load into x0 then read x0: must NOT stall and must read 0
    lw   x0, 0(x1)
    addi x17, x0, 5            # x17 = 5
# 8. one independent instruction between load and use: forwarding only
    lw   x18, 0(x1)
    addi x19, x0, 3
    add  x20, x18, x19         # x20 = 24
# 9. two loads back to back, then use both
    lw   x21, 0(x1)
    lw   x22, 4(x1)
    add  x23, x21, x22         # x23 = 25
# 10. load followed by a dependent chain
    lw   x24, 0(x1)
    addi x25, x24, 1           # x25 = 22
    addi x26, x25, 1           # x26 = 23
loop:
    jal  x0, loop
