# RV32I 5-stage pipeline: branch `pipeline-sram`

Status of the work that puts the instruction and data memories into SRAM macros (SKY130) so the core can go through RTL-to-GDSII with real memories.

Last updated: 2026-12-22. Latest step: C4, OpenLane run `soc_sram_r1` complete from RTL to GDS with both SRAM macros at 20 ns. Antenna violations remain, see section 9.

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
| (see `git log`) | C2b | `imem_wrap_sky130.sv`: instruction macro with port 0 as loader (write) and port 1 as fetch (read). `riscv_soc.sv`: new top, 44 pins (`clk`, `reset`, `load_en`, `load_addr[8:0]`, `load_data[31:0]`). Core is held in reset while `load_en` is high and one cycle after. `tb_soc_load.sv`: loads the program through the pins. |
| (see `git log`) | C2c | `riscv_soc.sv` gets pin `load_sel` (0 = instruction macro, 1 = data macro) and a 47-signal mux on data macro port 0; the top now has 45 pins. `tb_soc_load.sv` updated for the new pin. `tb_soc_bench.sv`: loads a benchmark image (code, then all 512 data words) through the pins, runs to the halt store, checks both macro contents, the core hold and the cycle count. |
| `d57b523` | C3 | Read-back port: port 1 of the data macro can be read from the pins. `riscv_soc.sv` gets `rb_en` (input) and `rb_data[31:0]` (output), address shared with `load_addr`. The top now has 78 pins. Without an output pin, synthesis removed the whole design. |
| (see `git log`) | C3, C4 | `openlane/soc_sram_r1/`: OpenLane config, pin order, macro placement, SRAM black box, reports and results of the run. |
| (see `git log`) | tests | `riscv_tests/`: sources of the handwritten tests (unpadded only). |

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
| C2b | 13 tests + `a3dir` through the load pins on `riscv_soc` (XSim) | pass. Each run: macro contents 512 of 512, core held (words + 1) cycles, `PASS: 799, FAIL: 0` |
| C2b | negative controls (Icarus): load address shifted, last word dropped, extra reset cycle removed | all fail as intended |
| C2c | loader regression (`tb_soc_load`) after the `load_sel` change | pass (run by the author in XSim) |
| C2c | 4 benchmarks through the pins on `riscv_soc` (`tb_soc_bench`) | `RESULT PASS` for all four. Cycles bubble 1552, matmul 3112, fir 5264, crc 1229, equal to the plain pipeline run. Both macros hold the image word for word, core held (words sent + 1) cycles. Run in XSim. The Icarus pack `bench_pack_soc` (`run_bench_soc.sh`) gives the same numbers |
| C2c | negative controls (Icarus): load address shifted, data phase aimed at the wrong macro, data phase cut short, loader byte enable changed | all detected (benchmark fails or macro contents check fails) |
| C3 | 14 programs after the read-back change | `PASS: 799` in each, plus 512 of 512 data words read back through the pins |
| C3 | 4 benchmarks after the read-back change | pass, cycles unchanged (1552, 3112, 5264, 1229) |

The macro simulation model uses arbitrary delays (its own comment says so), so simulation does not show real timing. Timing comes from static timing analysis with the macro `.lib`, which exists only for the typical corner. SRAM timing at the slow and fast corners is therefore not proven.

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
| `riscv_pipeline_2/rtl/soc/riscv_soc_sram.sv` | core + two macros, program written by the testbench (C2a) |
| `riscv_pipeline_2/rtl/soc/riscv_soc.sv` | core + two macros, code and data loaded through pins (C2b, C2c), data read-back (C3), 78 pins |
| `riscv_pipeline_2/rtl/soc/imem_wrap_sky130.sv` | instruction macro: port 0 loader, port 1 fetch |
| `riscv_pipeline_2/rtl/soc/sky130_sram_2kbyte_1rw1r_32x512_8.v` | macro simulation model, PDK file, see `NOTICE_sky130_sram.txt` |
| `riscv_pipeline_2/tb/pipeline_reg_test/tb_mem_wrap_sim.sv`, `tb_mem_wrap_sky130.sv` | memory unit tests |
| `riscv_pipeline_2/tb/pipeline_vs_single/tb_soc_vs_single.sv` | differential test on the SRAM top (backdoor load) |
| `riscv_pipeline_2/tb/pipeline_vs_single/tb_soc_load.sv` | differential test with loading through the pins and loader checks |
| `riscv_pipeline_2/tb/pipeline_vs_single/tb_soc_bench.sv` | benchmark run through the pins (code and data), prints `BENCH PASS cycles=N` and `RESULT PASS` |
| `riscv_pipeline_2/openlane/soc_sram_r1/` | OpenLane inputs, reports and `README.md` of the first run with SRAM macros |
| `riscv_tests/` | handwritten test sources, `build.sh` |

`rtl/soc/` is kept apart from `rtl/core/` on purpose: the Linux arch-test and benchmark scripts compile every `.sv` in `rtl/core/`, and the SRAM files need the macro model.

## 6. How to run

**Vivado (Windows).**
- Existing flow (13 tests): unchanged. Top `tb_pipeline_vs_single`.
- Macro unit test: simulation sources `rtl/soc/mem_wrap_sky130.sv`, `rtl/soc/sky130_sram_2kbyte_1rw1r_32x512_8.v`, `tb_mem_wrap_sky130.sv`. Top `tb_mem_wrap_sky130`. Expect `pass=3009 fail=0`.
- SRAM top with backdoor load: add `rtl/soc/riscv_soc_sram.sv`, `mem_wrap_sky130.sv` and the macro `.v` as simulation sources. Top `tb_soc_vs_single`. Keep `instructions.hex` as a simulation source.
- SRAM top with loader pins: add `rtl/soc/riscv_soc.sv`, `imem_wrap_sky130.sv`, `mem_wrap_sky130.sv` and the macro `.v` as simulation sources. Top `tb_soc_load`. Expected end of each run: `macro contents: PASS 512, FAIL 0`, `PASS: 799, FAIL: 0`, `ALL MATCH`.
- Benchmarks on the SRAM top: same sources as the loader-pins line, plus top `tb_soc_bench`. The testbench reads `instructions.hex` (code at word 0, data at word `0x1000`, as written by the Linux benchmark build) or the path given with `-testplusarg HEX=<file>`. Expected last lines for bubble: `imem contents: PASS 512, FAIL 0`, `dmem contents: PASS 512, FAIL 0`, `core hold: FAIL 0`, `BENCH PASS cycles=1552`, `RESULT PASS`. Cycle counting is the same as the Linux benchmark script: from reset release until the halt store has finished WB.
- Add the macro `.v` as a **simulation** source, not a design source. Do not synthesize it in Vivado.

**Linux (arch tests, benchmarks).** Copy only the core files that changed. Do not copy `rtl/soc/` into the Linux script folders.

## 7. Pending

Order is the planned order.

| # | Item | Notes |
|---|---|---|
| 1 | `a3dir.hex` into the repo | `a3dir.s` is in `riscv_tests/benchmark_test/` |
| 2 | C3: OpenLane config for macros | done, `openlane/soc_sram_r1/` |
| 3 | C4: OpenLane run, one stage at a time | done, tag `soc_sram_r1` |
| 4 | Timing toward 13 ns, then 10 ns, at the slow corner | measured in `soc_sram_r1`: the limit is about 19.5 ns, on the path from a core flop to the data macro inputs. The read-back pins limit at about 19.1 ns |
| 5 | Antenna fix | next run, `soc_sram_r2`. 48 nets in `soc_sram_r1` |
| 6 | A4: remove unused `ex_mem_reg` outputs | `mem_read_m`, `mem_write_m`, `write_data_m` no longer used after A3. Harmless, cleanup only. The Linux benchmark testbench reads `mem_write_m`, `alu_result_m` and `write_data_m`, so it must be changed and the benchmarks rerun if these go. |
| 7 | Optional: merge `tb_soc_vs_single` into the old differential test with a compile switch | avoids keeping two copies |
| 8 | RV32IM (MBOX) and the 4x4 int8 systolic array | postponed on purpose |
| 9 | GDS-based LVS, CVC | not done. LVS is cell level, and OpenLane skips CVC for designs with macros. IR drop is done with assumed supply points |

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

Timing target for the SRAM version: 10 ns, with 10 to 13 ns acceptable, measured at the slow corner `ss_100C_1v60`. 13 ns is not shown yet and probably needs RTL changes, as does 10 ns.

## 9. Physical-design results with SRAM macros

Run `soc_sram_r1`, OpenLane 1.0.2, SKY130A `sky130_fd_sc_hd`, two SRAM macros. Inputs, reports and limits are in `openlane/soc_sram_r1/README.md`.

| Item | Value |
|---|---|
| Clock period | 20 ns (50 MHz) |
| Die area | 1.067 mm2 |
| Cells after synthesis | 7,455 plus 2 SRAMs |
| Typical power | 17.3 mW, default activity, SRAMs included |
| Setup, worst (slow corner, max wires) | +0.43 ns |
| Hold, worst (fast corner) | +0.06 ns (thin margin) |
| IR drop | VPWR 8.0 mV, VGND 7.9 mV, assumed supply points |
| XOR | 0 |
| LVS | clean (cell level) |
| Magic DRC | 0 outside the SRAMs. Violations flagged inside the SRAMs are not resolved |
| Antenna | FAIL, 48 nets |
| CVC | not run |

This layout is not ready for manufacturing.
