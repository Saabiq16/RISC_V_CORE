#include "bench_common.h"
#include "data_mix_dsp_mac.inc"
.section .text.init
.globl _start
_start:
    la   s0, vecA
    la   s1, vecB
    la   s2, bytesC
    la   s4, halvesD
    la   s8, out_words
    la   s9, out_bytes
    la   s10, out_halves
    li   s11, 16
    li   s3, 0                  # i = 0

i_loop:
    slli t0, s3, 2
    add  t0, s0, t0
    lw   a0, 0(t0)              # vecA[i]

    slli t1, s3, 1
    add  t1, t1, s3             # i * 3
    addi t1, t1, 5
    andi t1, t1, 15             # (i * 3 + 5) & 15
    slli t1, t1, 2
    add  t1, s1, t1
    lw   a1, 0(t1)              # vecB[(i*3 + 5) & 15]

    jal  ra, mac_64_step
    mv   s7, a0                 # m

    li   s6, 0                  # acc = 0
    li   s5, 0                  # k = 0
k_loop:
    add  t0, s3, s5
    andi t0, t0, 15
    add  t1, s2, t0
    lbu  t2, 0(t1)              # unsigned byte load
    slli t0, t0, 1
    add  t1, s4, t0
    lh   t3, 0(t1)              # signed halfword load
    mul  t4, t3, t2             # load-use -> MBOX
    srai t4, t4, 4              # MBOX RAW -> arithmetic shift
    add  s6, s6, t4
    addi s5, s5, 1
    li   t5, 4
    blt  s5, t5, k_loop

    xor  t0, s7, s6             # m ^ acc
    slli t1, s3, 2
    add  t2, s8, t1
    sw   t0, 0(t2)              # out_words[i]
    add  t2, s9, s3
    sb   t0, 0(t2)              # out_bytes[i]
    slli t1, s3, 1
    add  t2, s10, t1
    sh   t0, 0(t2)              # out_halves[i]

    addi s3, s3, 1
    bne  s3, s11, i_loop

    # Verify all 16 words, 16 bytes, 16 halfwords
    la   t0, out_words
    la   t1, exp_words
    li   t2, 16
chk_w:
    lw   t3, 0(t0)
    lw   t4, 0(t1)
    bne  t3, t4, fail
    addi t0, t0, 4
    addi t1, t1, 4
    addi t2, t2, -1
    bnez t2, chk_w

    la   t0, out_bytes
    la   t1, exp_bytes
    li   t2, 16
chk_b:
    lbu  t3, 0(t0)
    lbu  t4, 0(t1)
    bne  t3, t4, fail
    addi t0, t0, 1
    addi t1, t1, 1
    addi t2, t2, -1
    bnez t2, chk_b

    la   t0, out_halves
    la   t1, exp_halves
    li   t2, 16
chk_h:
    lhu  t3, 0(t0)
    lhu  t4, 0(t1)
    bne  t3, t4, fail
    addi t0, t0, 2
    addi t1, t1, 2
    addi t2, t2, -1
    bnez t2, chk_h

    HALT_PASS
fail:
    HALT_FAIL

# Sub-routine mixing all 4 Zmmul variants with immediate RAW chains
mac_64_step:
    mul    t0, a0, a1
    mulh   t1, a0, a1
    mulhsu t2, a0, a1
    mulhu  t3, a0, a1
    xor    t0, t0, t1
    sub    t2, t2, t3
    add    a0, t0, t2
    ret
