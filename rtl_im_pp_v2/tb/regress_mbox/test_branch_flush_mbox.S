.section .text
.globl _start
_start:
    li   x1, 10
    li   x2, 3
    li   x4, 0x100
    li   x20, 0x5555      # canary register
    li   x21, 0x6666      # canary register
    sw   x20, 0(x4)       # canary memory word

    # 1. Taken BEQ must flush wrong-path MUL and SW
    beq  x1, x1, ok1
    mul  x20, x1, x2      # MUST BE FLUSHED
    sw   x1, 0(x4)        # MUST BE FLUSHED
ok1:
    lw   x5, 0(x4)        # 0x5555

    # 2. MUL -> immediate branch (forwarded MBOX result to branch_comparator)
    mul  x6, x1, x2       # 30
    li   x7, 30
    beq  x6, x7, ok2
    li   x21, 999
    j    done
ok2:
    # 3. Signed vs unsigned branch after negative MUL
    li   x8, -5
    mul  x9, x8, x2       # -15 (0xFFFFFFF1)
    blt  x9, x2, ok3      # signed: taken
    li   x21, 888
    j    done
ok3:
    bltu x9, x2, fail_u   # unsigned: NOT taken
    bgeu x9, x2, ok4      # unsigned: taken
fail_u:
    li   x21, 777
    j    done
ok4:
    # 4. JAL link value forwarded MEM->EX (pc_plus_4_m), plus wrong-path MUL flush
    jal  x10, jal_tgt
    mul  x21, x1, x2      # MUST BE FLUSHED
    addi x21, x0, 123     # MUST BE FLUSHED
jal_tgt:
    addi x12, x10, 8      # uses JAL link immediately
    sub  x13, x12, x10    # 8

    # 5. MUL -> ALU -> JALR target dependency + wrong-path flush
    la   x14, jalr_tgt
    addi x14, x14, -30
    mul  x15, x1, x2      # 30
    add  x14, x14, x15
    jalr x16, x14, 0
    mul  x21, x1, x2      # MUST BE FLUSHED
    addi x21, x0, 444     # MUST BE FLUSHED
jalr_tgt:
    addi x17, x0, 42      # 0x2A

done:
    j done
