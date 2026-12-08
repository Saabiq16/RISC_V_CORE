// Common macros for the benchmark kernels (rv32i, linked at 0, data at 0x4000)
// End of a run: a store to 0x20000000; 123456789 = pass, anything else = fail.
#define HALT_PASS   \
  li x1, 123456789 ;\
  li t0, 0x20000000 ;\
  sw x1, 0(t0)     ;\
  self_loop_pass:  ;\
    j self_loop_pass ;
#define HALT_FAIL   \
  li x1, 1         ;\
  li t0, 0x20000000 ;\
  sw x1, 0(t0)     ;\
  self_loop_fail:  ;\
    j self_loop_fail ;

// MULT rd, rs1, rs2 : software shift-add multiply by default, the mul instruction with -DHWMUL.
// Kernels must not use a0-a2, t0 or ra (the software routine clobbers them).
#ifdef HWMUL
.macro MULT rd, rs1, rs2
    mul \rd, \rs1, \rs2
.endm
#define SOFTMUL_ROUTINE
#else
.macro MULT rd, rs1, rs2
    mv  a0, \rs1
    mv  a1, \rs2
    jal ra, softmul
    mv  \rd, a0
.endm
#define SOFTMUL_ROUTINE \
softmul:                ;\
    li   a2, 0          ;\
1:  andi t0, a1, 1      ;\
    beqz t0, 2f         ;\
    add  a2, a2, a0     ;\
2:  slli a0, a0, 1      ;\
    srli a1, a1, 1      ;\
    bnez a1, 1b         ;\
    mv   a0, a2         ;\
    ret                 ;
#endif
