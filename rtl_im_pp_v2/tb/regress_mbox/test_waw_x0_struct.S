.section .text
.globl _start
_start:
    li   x1, 10
    li   x2, 3

    # WAW distance 1: ALU overwrites MUL's rd immediately
    mul  x5, x1, x2       # 30 (must NOT overwrite newer 99)
    addi x5, x0, 99       # x5 = 99

    # WAW distance 2
    mul  x6, x1, x2       # 30
    addi x20, x0, 11      # x20 = 11
    addi x6, x0, 77       # x6 = 77

    # WAW distance 3
    mul  x7, x1, x2       # 30
    addi x21, x0, 22      # x21 = 22
    addi x22, x0, 33      # x22 = 33
    addi x7, x0, 55       # x7 = 55

    # MBOX -> MBOX WAW
    mul  x8, x1, x2       # 30
    mul  x8, x1, x1       # x8 = 100

    # Structural write-port collision stress: MUL followed by 4 ALU writes
    mul  x9,  x1, x2      # x9 = 30
    addi x10, x0, 1
    addi x11, x0, 2
    addi x12, x0, 3
    addi x13, x0, 4

    # rd = x0 edge cases (must never stall, write, or corrupt x0)
    mul  x0, x1, x2
    add  x14, x0, x1      # x14 = 10
    mul  x15, x1, x2      # x15 = 30
    addi x0, x0, 123
    add  x16, x15, x0     # x16 = 30

done:
    j done
