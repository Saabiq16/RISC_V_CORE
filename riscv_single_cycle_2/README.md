# RISC_V_CORE

32-bit RISC-V processor core, built in phases: single-cycle, then 5-stage pipeline, then hardware multiplier, with ASIC implementation in OpenLane (Sky130).

Author: Saabiq UA (Saabi), final-year ECE, College of Engineering Guindy, Anna University.

## Status (7 Dec 2026)

| Phase | Description | Status |
|---|---|---|
| 1 | Single-cycle RV32I core | Done, verified |
| 2 | 5-stage pipeline (forwarding, load-use stall, branch flush) | Earlier version exists, being updated to the new interfaces |
| 3 | OpenLane/Sky130 comparison: single-cycle vs pipeline vs pipeline + multiplier | In progress |
| 4 | RV32M hardware multiplier | Not started |

The core implements **RV32I only**. The M extension is not implemented, so this is not an RV32IM core yet.

## Architecture (branch `single-cycle-v2`)

```
riscv_single_cycle (simulation wrapper)
 |-- riscv_core            <- synthesizable, no memories, goes to OpenLane
 |     instruction port: imem_addr, imem_rdata
 |     data port: dmem_en, dmem_we, dmem_addr, dmem_be[3:0], dmem_wdata, dmem_rdata
 |     flags: misaligned, illegal_access (detected only, no trap)
 |-- instruction_memory    (async read, loaded with $readmemh, +HEX plusarg)
 |-- data_memory           (word array, byte write enables, sync write, async read)
```

Changes from the first single-cycle version:

- Branch decision moved from ALU SUB flags to a separate `branch_comparator`. The ALU has no flags.
- Load/store handling moved to a separate `lsu_unit` (byte enables, store alignment, load shift and sign/zero extension, alignment and funct3 checks). `data_memory` is a plain word array.
- `alu_control` takes the full funct7.
- Core and memories are split, so the core can be synthesized alone.

Not decoded: M extension (funct7 = 0000001), FENCE, ECALL, CSR. Unsupported opcodes act as NOPs. Misaligned or illegal accesses are dropped and flagged, with no trap.

## Verification done

| Check | Result |
|---|---|
| Unit testbenches: branch_comparator (31 checks), LSU + data memory (32), alu_control (25) | Pass |
| 11 directed programs (tests 1 to 9, fibonacci, array_sum) | Pass. Fibonacci 52 cycles, array_sum 37 cycles |
| riscv-arch-test (ACT4), RV32I, custom config (no CSRs, linked at 0) | 39 of 39 pass |
| Mutation test (SRA changed to SRL) | 2 failures (sra, srai), as expected |
| Core/memory split | Identical results and cycle counts |

ACT4 tests are self-checking. Each test ends with a store to `0x20000000`, and the value 123456789 means pass.

### Benchmarks (single-cycle baseline)

Four self-checking kernels. Instruction counts match an independent Python RV32I emulator exactly. CPI is 1.000 by construction.

| Kernel | Instructions (= cycles) |
|---|---|
| Bubble sort, 16 words | 1010 |
| Matmul 4x4 (software multiply) | 2448 |
| FIR, 8 taps, 16 outputs (software multiply) | 4000 |
| CRC32, 16 bytes | 804 |

These are small custom kernels for comparing the cores in this repo. They are not Dhrystone or CoreMark.

## ASIC results (OpenLane 1.0.2, Sky130A, core only)

Config: 25 ns clock constraint, FP_CORE_UTIL 30, memories outside the core, IO_PCT 0.

| Metric | Run 1 | Run 2 (with pin order) |
|---|---|---|
| Cells / flip-flops | 7,295 / 1,055 | 7,295 / 1,055 |
| Core area | 253,693 um2 | same |
| DRC / LVS | 0 / 0 | 0 / 0 |
| Antenna violations | 15 net | 15 net |
| Longest reported path piece | 11.34 ns | 12.18 ns |

The reported path is one piece between ports with ideal memories. It is **not** the single-cycle clock period and should not be quoted as Fmax. The real period is A + B1 + C for loads or A + B2 for ALU and branch instructions. This analysis is still pending.

## Repository layout

```
rtl/core/        synthesizable core modules
rtl/includes/    riscv_defines.svh
rtl/sim/         riscv_single_cycle wrapper, instruction_memory, data_memory
tb/unit/         branch_comparator, lsu + data memory, alu_control testbenches
tb/regress/      tb_regress.sv, run_regress.sh, exp/ files, test1-9 sources
arch_test/       ACT4 config (config/saabi-rv32i), tb_act.sv, run_act.sh, run_seq.sh
benchmarks/      kernels, gen_data.py, emu_check.py, tb_bench.sv, run_bench.sh
openlane/        config.json, pin_order.cfg
```

## How to run

Tools: Icarus Verilog 12 (version 11 is far too slow on the big-memory tests), RISC-V GCC, Sail RISC-V, riscv-arch-test (ACT4).

Directed regression:

```
./run_regress.sh [IMEM_BITS] [DMEM_BITS]
```

Official ACT4 tests (one at a time, 60 s timeout per test):

```
cd arch_test
./run_seq.sh ~/riscv-arch-test
```

Benchmarks (add `HW=1` to build the hardware-multiply variants, which need a core with M):

```
./run_bench.sh
```

Build flags for bare-metal programs: `-nostdlib -mno-relax -Wl,--no-relax`. Without `-mno-relax`, linker relaxation produces wrong addresses because gp is never set.

## Notes

- Registers and data memory have no reset. Testbenches zero them at time 0.
- Data addresses outside the memory alias onto low words.
- `dut.core.reg_file.registers[0]` can read X in simulation because x0 is forced to zero at the read port. This is not a bug.

## Next steps

1. OpenSTA pieces analysis on run 2 to get the real single-cycle period.
2. Update the 5-stage pipeline to the branch comparator and LSU interfaces.
3. Rerun the 39 ACT tests and 4 kernels on the pipeline. Compare against the predicted CPI of 1.27 to 1.53.
4. Synthesize the pipeline with the same OpenLane settings and fill the comparison table: area, period, CPI, execution time.
5. Add the hardware multiplier: decode funct7 = 0000001, MUL/MULH/MULHSU/MULHU first, DIV/REM later, then RV32M tests.
