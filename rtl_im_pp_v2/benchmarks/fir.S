#include "bench_common.h"
#include "data_fir.inc"
.section .text.init
.globl _start
_start:
    la   s0, coef
    la   s1, xin
    la   s2, yout
    li   s3, 0                  # n
n_loop:
    li   s6, 0                  # acc
    li   s5, 0                  # k
k_loop:
    add  t3, s3, s5
    slli t3, t3, 2
    add  t3, t3, s1
    lw   s7, 0(t3)              # x[n+k]
    slli t4, s5, 2
    add  t4, t4, s0
    lw   s8, 0(t4)              # h[k]
    MULT s9, s7, s8
    add  s6, s6, s9
    addi s5, s5, 1
    li   t5, 8
    bne  s5, t5, k_loop
    slli t3, s3, 2
    add  t3, t3, s2
    sw   s6, 0(t3)              # y[n]
    addi s3, s3, 1
    li   t5, 16
    bne  s3, t5, n_loop
    la   t3, yout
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
SOFTMUL_ROUTINE
