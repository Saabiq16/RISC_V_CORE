.section .text
.globl _start

_start:

    # =================================================
    # TEST GROUP 1: -10 multiplied by 3
    # =================================================

    li x1, -10
    li x2, 3

    # MUL: lower 32 bits of the product
    mul   x5, x1, x2

    # MULH: signed x signed, upper 32 bits
    mulh  x6, x1, x2

    # MULHSU: signed x unsigned, upper 32 bits
    mulhsu x7, x1, x2

    # MULHU: unsigned x unsigned, upper 32 bits
    mulhu x8, x1, x2


    # =================================================
    # TEST GROUP 2: 0x80000000 x 0xFFFFFFFF
    # =================================================

    li x3, 0x80000000
    li x4, -1

    # MUL: lower 32 bits
    mul   x9,  x3, x4

    # MULH: signed x signed, upper 32 bits
    mulh  x10, x3, x4

    # MULHSU: signed x unsigned, upper 32 bits
    mulhsu x11, x3, x4

    # MULHU: unsigned x unsigned, upper 32 bits
    mulhu x12, x3, x4


    # =================================================
    # TEST GROUP 3: Normal instructions after MBOX
    # =================================================

    add x13, x5, x2
    # Expected: -30 + 3 = -27 = 0xFFFFFFE5

    add x14, x9, x2
    # Expected: 0x80000000 + 3 = 0x80000003


    # =================================================
    # TEST GROUP 4: End marker
    # =================================================

finish:
    j finish
