#include "bench_common.h"
#include "data_matmul.inc"
.section .text.init
.globl _start
_start:
    la   s0, matA
    la   s1, matB
    la   s2, matC
    li   s3, 0                  # i
i_loop:
    li   s4, 0                  # j
j_loop:
    li   s6, 0                  # acc
    li   s5, 0                  # k
k_loop:
    slli t3, s3, 4
    slli t4, s5, 2
    add  t3, t3, t4
    add  t3, t3, s0
    lw   s7, 0(t3)              # A[i][k]
    slli t3, s5, 4
    slli t4, s4, 2
    add  t3, t3, t4
    add  t3, t3, s1
    lw   s8, 0(t3)              # B[k][j]
    MULT s9, s7, s8
    add  s6, s6, s9
    addi s5, s5, 1
    li   t5, 4
    bne  s5, t5, k_loop
    slli t3, s3, 4
    slli t4, s4, 2
    add  t3, t3, t4
    add  t3, t3, s2
    sw   s6, 0(t3)              # C[i][j]
    addi s4, s4, 1
    li   t5, 4
    bne  s4, t5, j_loop
    addi s3, s3, 1
    li   t5, 4
    bne  s3, t5, i_loop
    la   t3, matC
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
