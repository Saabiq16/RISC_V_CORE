.section .text
.globl _start
_start:
    addi x1, x0, 0
    addi x2, x0, 1
    addi x3, x0, 10
fib_loop:
    add  x4, x1, x2
    addi x1, x2, 0
    addi x2, x4, 0
    addi x3, x3, -1
    bne  x3, x0, fib_loop
done:
    jal x0, done
