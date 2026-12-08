// rvmodel_macros.h for the single-cycle RV32I core (no CSRs, no traps, no console)
#ifndef _RVMODEL_MACROS_H
#define _RVMODEL_MACROS_H

#define RVMODEL_DATA_SECTION

// STANDARD_SM_SUPPORTED is deliberately NOT defined: the core has no CSRs.

// Termination: the testbench watches for a store to 0x20000000.
//   value 123456789 (0x075BCD15) = pass, any other value = fail.
// The core has no ebreak/halt, so the macros end in a self-jump.
#define RVMODEL_HALT_PASS   \
  li x1, 123456789         ;\
  li t0, 0x20000000        ;\
  sw x1, 0(t0)             ;\
  self_loop_pass:          ;\
    j self_loop_pass       ;\

#define RVMODEL_HALT_FAIL   \
  li x1, 1                 ;\
  li t0, 0x20000000        ;\
  sw x1, 0(t0)             ;\
  self_loop_fail:          ;\
    j self_loop_fail       ;\

// No console: print macros are empty.
#define RVMODEL_IO_WRITE_STR(_R1, _R2, _R3, _STR_PTR)

// Required by tests/env/check_defines.h even when unused.
#define RVMODEL_INTERRUPT_LATENCY 10
#define RVMODEL_TIMER_INT_SOON_DELAY 10000

#endif // _RVMODEL_MACROS_H
