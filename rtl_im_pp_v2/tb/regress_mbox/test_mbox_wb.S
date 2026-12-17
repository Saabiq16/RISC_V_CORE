.section .text
.globl _start

_start:
    li x1, 10
    li x2, 3

    # MBOX multiplication
    mul x5, x1, x2       # Expected: 30

    # Normal ALU instructions
    add x6, x1, x2       # Expected: 13
    sub x7, x1, x2       # Expected: 7

    # Another MBOX multiplication
    mul x8, x1, x1       # Expected: 100

    # Interleaved operations
    add x9, x5, x6       # Expected: 43
    mul x10, x9, x2      # Expected: 129
    sub x11, x10, x7     # Expected: 122

finish:
    j finish
