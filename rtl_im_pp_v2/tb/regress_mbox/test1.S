.section .text
.globl _start

_start:
    addi x1, x0, 10
    addi x2, x0, 3

    add  x3, x1, x2       # 13
    sub  x4, x1, x2       # 7
    mul  x5, x1, x2       # 30

    sw   x5, 0(x0)        # Store 30 at address 0
    lw   x8, 0(x0)        # Load it back

    beq  x5, x8, pass
    addi x9, x0, 1        # Failure marker
    jal  x0, finish

pass:
    addi x9, x0, 0        # Success marker

finish:
    jal  x0, finish       # Stop by looping here
