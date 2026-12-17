.section .text
.globl _start
_start:
    lui  x1, 0x80000      # INT32_MIN = 0x80000000 (tests LUI -> MUL)
    addi x2, x0, -1       # -1        = 0xFFFFFFFF
    lui  x3, 0x80000
    addi x3, x3, -1       # INT32_MAX = 0x7FFFFFFF

    # INT32_MAX * -1
    mul    x5, x3, x2     # 0x80000001
    mulh   x6, x3, x2     # 0xFFFFFFFF
    mulhsu x7, x3, x2     # 0x7FFFFFFE
    mulhu  x8, x3, x2     # 0x7FFFFFFE

    # INT32_MIN * INT32_MIN
    mul    x9,  x1, x1    # 0x00000000
    mulh   x10, x1, x1    # 0x40000000
    mulhsu x11, x1, x1    # 0xC0000000
    mulhu  x12, x1, x1    # 0x40000000

    # -1 * -1
    mul    x13, x2, x2    # 0x00000001
    mulh   x14, x2, x2    # 0x00000000
    mulhsu x15, x2, x2    # 0xFFFFFFFF
    mulhu  x16, x2, x2    # 0xFFFFFFFE

    # INT32_MIN * 0
    mul    x17, x1, x0    # 0
    mulh   x18, x1, x0    # 0
    mulhsu x19, x1, x0    # 0
    mulhu  x20, x1, x0    # 0

    # Chained ALU & signed/unsigned compare on MBOX outputs
    add    x21, x6, x7    # 0x7FFFFFFD
    xor    x22, x10, x11  # 0x80000000
    slt    x23, x22, x13  # 1
    sltu   x24, x22, x13  # 0

done:
    j done
