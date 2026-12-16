# RV32I 5-stage pipeline: branch `pipeline-sram`

Status of the work that puts the instruction and data memories into SRAM macros (SKY130) so the core can go through RTL-to-GDSII with real memories.

Last updated: 2026-12-16. Latest commit on this branch: `d9e1cd7`.

**Scope.** Educational implementation and verification record. Nothing here is a foundry sign-off.

## 1. Why this branch exists

The verified core on `pipeline-v2` (tag `pipeline-v2-verified`, commit `4a674cf`) has combinational memories exposed as top-level ports. A real chip uses SRAM macros, which are clocked: the address is sampled at a rising edge and the data comes back one cycle later. This branch changes the core and its top levels to work with that timing, and wraps the SKY130 OpenRAM macro `sky130_sram_2kbyte_1rw1r_32x512_8` (512 words x 32 bit, 4 byte-write masks, 2 ports).

## 2. What changed, in commit order

| Commit | Step | Change |
|---|---|---|
| `a275622` | A1 + A2 | `mem_wrap_sim.sv`: clocked simulation memory. Fetch now sends the **next PC** to the instruction memory (reset: 0, load-use stall: current PC), so PC and instruction stay paired. |
| `5a9a259` | A3 | Data memory clocked. Loads and stores **request from the EX stage** (address, byte enables, store data), so load data is valid while the load is in MEM. No extra pipeline cycle. |
| `fe8c2cb` | C1 | `mem_wrap_sky130.sv`: wrapper with the same ports as `mem_wrap_sim`, built on the macro (active-low `csb0`, `web0` inverted inside). `tb_mem_wrap_sky130.sv`: random test with a reference model, hand-counted coverage, 8 directed checks. |
| `77fb679` | C1 | Wrapper moved to `rtl/soc/`. Macro simulation model added with a notice file (source and Apache-2.0 license). |
| `d9e1cd7` | C2a | `riscv_soc_sram.sv`: the core on two 2 KB macros. `tb_soc_vs_single.sv`: differential test against the single-cycle core, program written into the macro array by a testbench backdoor. |

Unchanged on purpose: decode, register file, forwarding unit, hazard unit, load side in WB. The register file write-through mux in ID (WB value to ID, same cycle) is part of the verified base design.

## 3. Verification status

| Step | Test | Result |
|---|---|---|
| A2 | 13 handwritten tests (XSim) | pass |
| A2 | 39 arch tests (Linux, real run, not cached) | 39 PASS, 0 FAIL |
| A2 | 4 benchmarks | PASS, 11,157 cycles, 8,262 instructions, CPI 1.350 |
| A3 | 13 tests + directed test `a3dir` (XSim) | pass |
| A3 | 39 arch tests, 4 benchmarks | pass, benchmark cycles unchanged |
| C1 | `tb_mem_wrap_sky130` (XSim and Icarus) | `pass=3009 fail=0`, coverage 35 of 35 points |
| C2a | 13 tests + `a3dir` on `riscv_soc_sram` (XSim) | pass |

Not verified: anything on the real chip timing. The macro simulation model uses arbitrary delays (its own comment says so). Real numbers come from the macro `.lib`, which has not been read yet.

## 4. Memory sizes

2 KB instruction macro and 2 KB data macro (512 words each).

- Largest benchmark: code 276 B, data 256 B.
- Largest handwritten program I measured: 77 words (308 B).
- The 39 arch tests need far more (up to about 128 KB of code), so **arch tests keep running on the simulation top** (`riscv_pipeline` with `mem_wrap_sim`), not on the SRAM top.

## 5. Folder map (new or changed files)

| Path | Purpose |
|---|---|
| `riscv_pipeline_2/rtl/core/mem_wrap_sim.sv` | clocked simulation memory (used by `riscv_pipeline`) |
| `riscv_pipeline_2/rtl/core/riscv_pipeline_core.sv`, `riscv_pipeline.sv` | core and simulation top, changed in A2 and A3 |
| `riscv_pipeline_2/rtl/soc/mem_wrap_sky130.sv` | macro wrapper |
| `riscv_pipeline_2/rtl/soc/riscv_soc_sram.sv` | core + two macros |
| `riscv_pipeline_2/rtl/soc/sky130_sram_2kbyte_1rw1r_32x512_8.v` | macro simulation model, PDK file, see `NOTICE_sky130_sram.txt` |
| `riscv_pipeline_2/tb/pipeline_reg_test/tb_mem_wrap_sim.sv`, `tb_mem_wrap_sky130.sv` | memory unit tests |
| `riscv_pipeline_2/tb/pipeline_vs_single/tb_soc_vs_single.sv` | differential test on the SRAM top |

`rtl/soc/` is kept apart from `rtl/core/` on purpose: the Linux arch-test and benchmark scripts compile every `.sv` in `rtl/core/`, and the SRAM files need the macro model.

## 6. How to run

**Vivado (Windows).**
- Existing flow (13 tests): unchanged. Top `tb_pipeline_vs_single`.
- Macro unit test: simulation sources `rtl/soc/mem_wrap_sky130.sv`, `rtl/soc/sky130_sram_2kbyte_1rw1r_32x512_8.v`, `tb_mem_wrap_sky130.sv`. Top `tb_mem_wrap_sky130`. Expect `pass=3009 fail=0`.
- SRAM top: add `rtl/soc/riscv_soc_sram.sv`, `mem_wrap_sky130.sv` and the macro `.v` as simulation sources. Top `tb_soc_vs_single`. Keep `instructions.hex` as a simulation source.
- Add the macro `.v` as a **simulation** source, not a design source. Do not synthesize it in Vivado.

**Linux (arch tests, benchmarks).** Copy only the core files that changed. Do not copy `rtl/soc/` into the Linux script folders.

## 7. Pending

Order is the planned order.

| # | Item | Notes |
|---|---|---|
| 1 | **C2b: instruction loader** | Load pins `load_en`, `load_addr[8:0]`, `load_data[31:0]`. Instruction macro uses port 0 for loading and port 1 for fetch. Core held in reset while loading. Replaces the testbench backdoor. |
| 2 | **C2c: data loader** | Mux on data macro port 0. Needed for benchmarks (their `.data` section). |
| 3 | Benchmarks on the SRAM top | after C2c. Relink data so it starts at word 0 of the macro. |
| 4 | `a3dir.s` and `a3dir.hex` into the repo | passes, not committed yet |
| 5 | **C3: OpenLane config for macros** | LEF, LIB, GDS, blackbox `.v`, power hooks (`vccd1`, `vssd1`), macro placement. Magic DRC inside OpenRAM macros can give false violations, workaround to be checked. |
| 6 | **C4: OpenLane run, one stage at a time, new tag** | |
| 7 | Timing toward 13 ns, then 10 ns, at the slow corner | the EX stage got longer (address to macro pin), and the data mux will add to it |
| 8 | Antenna fix | last run |
| 9 | A4: remove unused `ex_mem_reg` outputs | `mem_read_m`, `mem_write_m`, `write_data_m` no longer used after A3. Harmless, cleanup only. |
| 10 | Optional: merge `tb_soc_vs_single` into the old differential test with a compile switch | avoids keeping two copies |
| 11 | RV32IM (MBOX) and the 4x4 int8 systolic array | postponed on purpose |
| 12 | GDS-based LVS, IR drop, CVC | not done in earlier runs either |

## 8. Baseline physical-design results (before the SRAM work)

Run `pipe_v2_r3`, tag `pipeline-v2-verified`, OpenLane 1.0.2, SKY130A `sky130_fd_sc_hd`. Full record in `physical_design/README.md`.

| Item | Value |
|---|---|
| Clock period | 25 ns (provisional) |
| Die area | 0.317565 mm2 |
| Cells | 7,599 |
| Typical power | 8.88 mW |
| Setup, worst (slow corner) | +8.27 ns |
| Hold, worst | +0.08 ns (thin margin) |
| Estimated minimum period, slow corner | about 16.7 ns (about 60 MHz) |
| Magic DRC, XOR | 0, 0 |
| LVS | clean (connectivity level) |
| Antenna | FAIL, 37 nets |

Timing target for the SRAM version: 10 ns, with 10 to 13 ns acceptable, measured at the slow corner `ss_100C_1v60`. 13 ns is possible but not shown yet. 10 ns probably needs RTL changes.
