.section .text
.globl _start
_start:
    li   x1, 0x40         # word-aligned DMEM base
    li   x2, 3
    li   x3, 16

    # 1. MUL -> SW data -> LW -> ALU (load-use rs1 & rs2)
    mul  x5, x3, x2       # 48 (0x30)
    sw   x5, 0(x1)
    lw   x6, 0(x1)        # 48
    add  x7, x6, x2       # 51 (0x33)
    lw   x8, 0(x1)        # 48
    sub  x9, x2, x8       # -45 (0xFFFFFFD3)

    # 2. Load -> MUL immediate dependency
    lw   x10, 0(x1)       # 48
    mul  x11, x10, x2     # 144 (0x90)

    # 3. Load -> Store data forwarding
    lw   x12, 0(x1)       # 48
    sw   x12, 4(x1)
    lw   x13, 4(x1)       # 48

    # 4. MUL -> Store base-address forwarding
    mul  x14, x3, x2      # 48 (0x30, word-aligned)
    sw   x7, 0(x14)
    lw   x15, 0(x14)      # 51

    # 5. Sub-word SB/SH/LB/LBU/LH/LHU -> immediate ALU & MUL
    li   x16, -2
    sb   x16, 8(x1)
    lb   x17, 8(x1)       # 0xFFFFFFFE (-2)
    lbu  x18, 8(x1)       # 0x000000FE (254)
    mul  x19, x17, x2     # -6 (0xFFFFFFFA)
    mul  x20, x18, x2     # 762 (0x2FA)

    li   x21, 0x8001
    sh   x21, 10(x1)
    lh   x22, 10(x1)      # 0xFFFF8001
    lhu  x23, 10(x1)      # 0x00008001

    # 6. Load -> immediate Branch
    lw   x24, 0(x1)       # 48
    beq  x24, x5, ld_br_ok
    li   x25, 999
    j    done
ld_br_ok:
    li   x25, 1

done:
    j done
