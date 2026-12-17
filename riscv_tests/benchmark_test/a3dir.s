.text
.globl _start
_start:
    li   x10, 0x100
    li   x1, 0x11223344
    sw   x0, 28(x10)
    sw   x0, 32(x10)
    sw   x0, 36(x10)
    sw   x0, 40(x10)
    sw   x1, 0(x10)
    lw   x2, 0(x10)
    sw   x2, 4(x10)
    lw   x3, 4(x10)
    add  x4, x3, x3
    sb   x4, 8(x10)
    sb   x1, 9(x10)
    sh   x2, 10(x10)
    lw   x5, 8(x10)
    lb   x6, 8(x10)
    lbu  x7, 9(x10)
    lh   x8, 10(x10)
    lhu  x9, 10(x10)
    addi x11, x10, 16
    sw   x5, 0(x11)
    addi x12, x10, 20
    nop
    sw   x6, 0(x12)
    lw   x13, 0(x11)
    lw   x14, 0(x12)
    sw   x10, 24(x10)
    lw   x15, 24(x10)
    lw   x16, 0(x15)
    li   x17, 1
    beq  x17, x17, skip
    sw   x17, 28(x10)
    sw   x17, 32(x10)
skip:
    lw   x18, 28(x10)
    lw   x19, 32(x10)
    sw   x17, 36(x10)
    jal  x20, tgt
    sw   x17, 40(x10)
tgt:
    lw   x21, 36(x10)
    lw   x22, 40(x10)
    sw   x1, 44(x10)
    sw   x2, 48(x10)
    sw   x3, 52(x10)
    lw   x23, 52(x10)
    lw   x24, 48(x10)
    lw   x25, 44(x10)
    li   x26, 0
    li   x27, 5
loop:
    sw   x26, 56(x10)
    lw   x28, 56(x10)
    add  x26, x28, x17
    bne  x26, x27, loop
done:
    j    done
