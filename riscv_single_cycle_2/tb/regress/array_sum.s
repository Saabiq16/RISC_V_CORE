.section .text
.globl _start
_start:
    addi x1, x0, 10
    addi x2, x0, 20
    addi x3, x0, 30
    addi x4, x0, 40
    addi x5, x0, 50
    sw x1, 0(x0)
    sw x2, 4(x0)
    sw x3, 8(x0)
    sw x4, 12(x0)
    sw x5, 16(x0)
    addi x6, x0, 0
    addi x7, x0, 0
    addi x8, x0, 5
sum_loop:
    lw   x9, 0(x7)
    add  x6, x6, x9
    addi x7, x7, 4
    addi x8, x8, -1
    bne  x8, x0, sum_loop
done:
    jal x0, done
