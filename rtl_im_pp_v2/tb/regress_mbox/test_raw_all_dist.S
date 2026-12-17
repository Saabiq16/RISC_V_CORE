.section .text
.globl _start
_start:
    li   x1, 10
    li   x2, 3

    # Distance 0: immediate RAW on rs1 and rs2
    mul  x5, x1, x2       # 30
    add  x6, x5, x2       # 33
    mul  x7, x1, x2       # 30
    sub  x8, x7, x1       # 20
    mul  x9, x1, x2       # 30
    sub  x10, x1, x9      # -20 (0xFFFFFFEC)

    # Distance 1 (1 independent op between MUL and consumer)
    mul  x11, x1, x2      # 30
    addi x25, x0, 1
    add  x12, x11, x2     # 33

    # Distance 2 (2 independent ops between MUL and consumer)
    mul  x13, x1, x2      # 30
    addi x26, x0, 2
    addi x27, x0, 3
    add  x14, x13, x2     # 33

    # Distance 3 (3 independent ops -> WB->EX forwarding)
    mul  x15, x1, x2      # 30
    addi x28, x0, 4
    addi x29, x0, 5
    addi x30, x0, 6
    sub  x16, x2, x15     # -27 (0xFFFFFFE5)

    # Distance 4 (4 independent ops -> WB->ID write-through)
    mul  x17, x1, x2      # 30
    nop
    nop
    nop
    nop
    add  x18, x17, x1     # 40

    # Fused MULH + MUL on identical operands
    li   x3, 0x80000000
    li   x4, -1
    mulh x19, x3, x4      # 0x00000000
    mul  x20, x3, x4      # 0x80000000
    add  x21, x19, x20    # 0x80000000

    # Self-multiply (rs1 == rs2 == rd)
    li   x22, 7
    mul  x22, x22, x22    # 49
    mul  x22, x22, x2     # 147 (0x93)

done:
    j done
