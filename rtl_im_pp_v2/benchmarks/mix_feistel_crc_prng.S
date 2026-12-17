#include "bench_common.h"
#include "data_mix_feistel.inc"

.section .data
.balign 4
mix_table:
    .word mix_op0, mix_op1, mix_op2, mix_op3

.section .text.init
.globl _start
_start:
    la   s0, state
    la   s3, mix_table
    li   s4, 0x9E3779B9         # K0
    li   s5, 0x85EBCA6B         # K1
    li   s6, 0xC2B2AE35         # K2
    li   s7, 0x27D4EB2F         # K3
    la   s10, audit_bytes
    li   s11, 16
    li   s1, 0                  # round = 0

round_loop:
    li   s2, 0                  # idx = 0
idx_loop:
    slli t0, s2, 3
    add  t0, s0, t0
    lw   s8, 0(t0)              # L
    lw   s9, 4(t0)              # R

    andi t1, s1, 3
    slli t1, t1, 2
    add  t1, s3, t1
    lw   t2, 0(t1)              # load fn pointer
    mv   a0, s9
    mv   a1, s1
    jalr ra, t2, 0              # indirect call (load-use -> jalr!)

    xor  t1, s8, a0             # new_R = L ^ F
    slli t0, s2, 3
    add  t0, s0, t0
    sw   s9, 0(t0)              # state[2*idx]     = R
    sw   t1, 4(t0)              # state[2*idx + 1] = new_R

    addi s2, s2, 1
    blt  s2, s11, idx_loop

    # Byte audit store per round
    slli t0, s1, 2
    add  t0, s0, t0
    lbu  t1, 0(t0)
    add  t2, s10, s1
    sb   t1, 0(t2)

    addi s1, s1, 1
    blt  s1, s11, round_loop

    # Verify all 32 words and 16 audit bytes
    la   t0, state
    la   t1, exp_state
    li   t2, 32
chk_s:
    lw   t3, 0(t0)
    lw   t4, 0(t1)
    bne  t3, t4, fail
    addi t0, t0, 4
    addi t1, t1, 4
    addi t2, t2, -1
    bnez t2, chk_s

    la   t0, audit_bytes
    la   t1, exp_audit
    li   t2, 16
chk_a:
    lbu  t3, 0(t0)
    lbu  t4, 0(t1)
    bne  t3, t4, fail
    addi t0, t0, 1
    addi t1, t1, 1
    addi t2, t2, -1
    bnez t2, chk_a

    HALT_PASS
fail:
    HALT_FAIL

mix_op0:
    mul   t2, a0, s4
    mulhu t3, a0, s5
    xor   t2, t2, t3
    slli  t3, a0, 5
    add   a0, t2, t3
    ret

mix_op1:
    mulh  t2, a0, s6
    srai  t3, a0, 3
    add   t2, t2, t3
    srli  t3, a0, 7
    xor   a0, t2, t3
    ret

mix_op2:
    mulhsu t2, a0, s7
    sltu   t3, a0, s4
    sub    t2, t2, a0
    beq    t3, x0, 1f
    li     t4, 0xA5A5A5A5
    j      2f
1:  li     t4, 0x5A5A5A5A
2:  xor    a0, t2, t4
    ret

mix_op3:
    mul   t2, a0, a0
    slt   t3, a0, x0
    beq   t3, x0, 1f
    li    t4, -1
    j     2f
1:  li    t4, 0x13579BDF
2:  xor   t2, t2, t4
    add   a0, t2, a1
    ret
