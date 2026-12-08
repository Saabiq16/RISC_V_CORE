#include "bench_common.h"
#include "data_crc.inc"
.section .text.init
.globl _start
_start:
    la   s0, msg
    li   s1, 16                 # bytes
    li   s2, -1                 # crc = 0xFFFFFFFF
    li   s3, 0xEDB88320
byte_loop:
    lbu  s4, 0(s0)
    xor  s2, s2, s4
    li   s5, 8
bit_loop:
    andi s6, s2, 1
    srli s2, s2, 1
    beqz s6, no_xor
    xor  s2, s2, s3
no_xor:
    addi s5, s5, -1
    bnez s5, bit_loop
    addi s0, s0, 1
    addi s1, s1, -1
    bnez s1, byte_loop
    not  s2, s2
    la   t3, exp_crc
    lw   t4, 0(t3)
    bne  s2, t4, fail
    HALT_PASS
fail:
    HALT_FAIL
