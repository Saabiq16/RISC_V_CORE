#include "bench_common.h"
#include "data_bubble.inc"
.section .text.init
.globl _start
_start:
    la   s0, arr
    li   s1, 15                 # passes remaining
pass_loop:
    mv   s3, s1                 # comparisons in this pass
    mv   s4, s0                 # pointer
cmp_loop:
    lw   s5, 0(s4)
    lw   s6, 4(s4)
    ble  s5, s6, noswap         # load-use: s6 used right after its load
    sw   s6, 0(s4)
    sw   s5, 4(s4)
noswap:
    addi s4, s4, 4
    addi s3, s3, -1
    bnez s3, cmp_loop
    addi s1, s1, -1
    bnez s1, pass_loop
    la   t3, arr
    la   t4, exp
    li   t5, 16
chk:
    lw   t6, 0(t3)
    lw   s10, 0(t4)
    bne  t6, s10, fail
    addi t3, t3, 4
    addi t4, t4, 4
    addi t5, t5, -1
    bnez t5, chk
    HALT_PASS
fail:
    HALT_FAIL
