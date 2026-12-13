# RV32I 5-stage pipeline core: RTL-to-GDSII with OpenLane 1.0.2 (SKY130A)

Physical-design record for the Version 2 pipelined RISC-V core, run `pipe_v2_r3`.

**Scope.** This is an educational implementation and verification record. It is not a foundry sign-off. The checks used are the open-source ones listed below. Two items are unresolved (antenna violations, max slew and max fanout warnings). They are listed under "Open issues".

## 1. Design under test

| Item | Value |
|---|---|
| Repository | https://github.com/Saabiq16/RISC_V_CORE |
| Branch, tag | `pipeline-v2`, tag `pipeline-v2-verified` |
| Commit | `4a674cf91d45dcf519902e5e60d3110cf897c92a` |
| RTL path | `riscv_pipeline_2/rtl/` (23 SystemVerilog files in `core/`, includes in `includes/`) |
| Top module | `riscv_pipeline_core` |
| ISA implemented | RV32I only. No multiplier or divider. RV32IM integration is a later step (branch `MBOX`). |
| RTL changes for physical design | None. The verified RTL was used unmodified. |

## 2. Tools and versions

| Tool | Version |
|---|---|
| Flow manager | OpenLane 1.0.2, commit `ff5509f65b17bfa4068d5336495ab1718987ff69`, image `ghcr.io/the-openroad-project/openlane:ff5509f65b17bfa4068d5336495ab1718987ff69`, interactive mode |
| Yosys | 0.30+48 |
| OpenROAD | build `41a51eaf` (as printed by the container) |
| PDK | sky130A, PDK commit `0fe599b2afb6708d281543108caf8310912f54af`, managed with Ciel/Volare, `PDK_ROOT=/home/phenom/.ciel` |
| Standard cells | `sky130_fd_sc_hd` |
| Magic technology | `sky130A version 1.0.493-0-g0fe599b` (from the Magic log) |
| Netgen, KLayout | Run from the container. Version strings were not recorded. |
| Host | Ubuntu 22.04 in VirtualBox |

## 3. Configuration (`designs/riscv_pipeline_v2/config.json`)

```json
{
  "DESIGN_NAME": "riscv_pipeline_core",
  "VERILOG_FILES": ["dir::src/core/*.sv  (23 files listed individually)"],
  "VERILOG_INCLUDE_DIRS": "dir::src/includes",
  "CLOCK_PORT": "clk",
  "CLOCK_PERIOD": 25.0,
  "IO_PCT": 0.2,
  "FP_SIZING": "relative",
  "FP_CORE_UTIL": 30,
  "PL_TARGET_DENSITY": 0.4,
  "FP_PIN_ORDER_CFG": "dir::pin_order.cfg"
}
```

Everything else is the OpenLane and PDK default. Values seen in this run: `MAX_FANOUT_CONSTRAINT` 10, `MAX_TRANSITION_CONSTRAINT` 0.75 ns, `GRT_REPAIR_ANTENNAS` 1, `SYNTH_STRATEGY` AREA 0.

`pin_order.cfg` places the 146 I/O pins evenly: N and S sides on met2, E and W sides on met3.

**The 25 ns clock period is provisional.** No target frequency was given. It is not an achieved or optimised value.

## 4. Timing constraints actually used (`results/final/sdc/riscv_pipeline_core.sdc`)

- `create_clock` period 25.0 ns on `clk`, propagated clock after CTS.
- Clock transition 0.15 ns, clock uncertainty 0.25 ns.
- Input delay 5.0 ns on `reset`, `imem_rdata[*]`, `dmem_rdata[*]` (IO_PCT 0.2 of the period).
- Output delay 5.0 ns on `imem_addr[*]`, `dmem_addr[*]`, `dmem_wdata[*]`, `dmem_be[*]`, `dmem_en`, `dmem_we`, `illegal_access`, `misaligned`.
- Output load 0.0334 pF per output. Input driving cell `sky130_fd_sc_hd__inv_2` on `clk`, `reset` and the read-data inputs.
- Timing derate: early 0.95, late 1.05.
- Design rules: max transition 0.75 ns, max fanout 10.

All timing numbers below include these derates and the clock uncertainty.

## 5. Results (run `pipe_v2_r3`)

### 5.1 Stage summary

| Stage | Result |
|---|---|
| Synthesis (Yosys) | 7,599 cells, 1,559 flip-flops, 89,813.6384 um2 |
| Floorplan | Core 546.94 x 546.72 um (299,023.04 um2), 30% utilisation, 201 rows, 146 pins |
| Power grid, taps | PDN stripes connected, 4,263 tap cells, 402 endcaps |
| Placement | 96,564 um2 after placement repair |
| CTS (TritonCTS) | 1,559 sinks, 240 clock buffers, hold repair added 1,270 buffers, area 115,237 um2 |
| Routing | Global route with 51 antenna diodes, 20,579 filler and decap cells, detailed route converged to 0 router DRC violations |
| Routed totals | Wire length 422,870 um, 68,412 vias |
| Cell totals (OpenLane metrics) | 34,560 total: 15,536 decap (includes the 402 endcaps), 5,445 fill, 4,263 tap, 51 diode, 9,265 logic and buffers |

### 5.2 Timing progression (setup slack ns / hold slack ns)

Rows 1 to 5 use wire estimates, not extracted parasitics. Do not compare them directly with row 6.

| Point | Setup | Hold |
|---|---|---|
| Post-synthesis | 16.69 | 0.08 |
| Post-placement | 17.10 | 0.08 |
| Post-CTS and hold repair (typical corner) | 16.08 | +0.30 |
| After routing-stage resizer | 16.48 | 0.10 |
| After global route (diodes added) | 16.92 | +0.09 |
| Post-route, extracted SPEF, 3 libraries | 8.27 to 8.69 | +0.08 to +0.09 |

### 5.3 Post-route STA (OpenRCX SPEF, OpenSTA)

Each STA run reads three libraries: `ss_100C_1v60`, `tt_025C_1v80`, `ff_n40C_1v95`.

| RC corner (SPEF) | WNS / TNS | Worst setup | Worst hold | Max slew violations | Max fanout violations | Max cap |
|---|---|---|---|---|---|---|
| min | 0 / 0 | +8.69 | +0.08 | 71 | 40 | not recorded |
| nom | 0 / 0 | +8.49 | +0.08 | 122 | 40 | not recorded |
| max | 0 / 0 | +8.27 | +0.09 | 167 | 40 | 0 |

Clock skew in the max-RC log: 0.57 ns (latency 2.48 and 1.82 ns). The 0.27 ns skew reported at CTS time was typical corner with estimated wires, so the two are not the same measurement.

### 5.4 Layout checks

| Check | Tool | Result |
|---|---|---|
| GDS stream-out | Magic | `riscv_pipeline_core.gds`, 24,983,380 bytes. All 158 cell types in the DEF have a definition in the GDS. |
| Second GDS, XOR | KLayout | `riscv_pipeline_core.klayout.gds` 12,103,796 bytes. XOR against the Magic GDS: 0 differences. |
| DRC | Magic DRC on the GDS | 0 violations |
| LVS | Magic extraction plus Netgen | Circuits match uniquely, total errors 0. **Scope: see 6.** |
| Antenna | OpenROAD antenna checker | **37 net violations, 39 pin violations. Not clean.** |

## 6. Limits of the checks

- **Not foundry sign-off.** Magic DRC, Netgen LVS and the OpenROAD antenna checker are open-source checks. A foundry flow uses its own signed-off decks.
- **LVS is connectivity-level.** OpenLane's default (`MAGIC_EXT_USE_GDS` 0) extracts from the DEF and cell LEF views. Standard cells are black boxes with pins, so transistors inside cells were not extracted, and the GDS itself was not the LVS input. A GDS-based LVS was not run.
- **Router DRC is not final DRC.** The 0 router violations at detailed routing are separate from the Magic DRC result.
- **Timing uses the default RC and OCV settings** listed in section 4. No power sign-off was done. The power fields in `metrics.csv` use default switching activity, and their `uW` labels are wrong (the values are in watts).

## 7. Open issues

1. **Antenna: 37 net violations, 39 pin violations** (37 lines on met1, 2 on met3). Worst: partial ratio 1213.58 against a required 400 (3.03 times over). 8 lines are over 1.5 times and 5 are over 2 times. Global-route antenna repair ended at 0, so the violations appeared after detailed routing. The cause is not proven. Option not taken: a new run (`pipe_v2_r4`) with a more conservative antenna repair setting, for example `GRT_ANT_MARGIN`, replaying from synthesis.
2. **Max slew: 167 pin violations** at the max RC corner, only in the slow library, only on data nets, worst 1.00 ns against 0.75 ns. Setup and hold are met.
3. **Max fanout: 40 violations.** At least the 12 worst are clock tree buffers (14 to 17 loads). 2 are data nets at 11 and 12.
4. **Hold margin is thin**: +0.08 to +0.09 ns at all RC corners.
5. **One unconstrained endpoint**, `imem_addr[0]`, and one tie cell with an open `HI` pin. Both are likely a constant output. Not traced to the net.
6. **Not run**: IR drop analysis, CVC electrical check, KLayout DRC deck, GDS-based LVS.

## 8. Reproduce

Host terminal:

```
git clone https://github.com/Saabiq16/RISC_V_CORE
cd RISC_V_CORE && git checkout pipeline-v2-verified   # commit 4a674cf
# copy riscv_pipeline_2/rtl/core and includes to ~/vlsi/OpenLane/designs/riscv_pipeline_v2/src/
# add config.json and pin_order.cfg to ~/vlsi/OpenLane/designs/riscv_pipeline_v2/
cd ~/vlsi/OpenLane
PDK_ROOT=/home/phenom/.ciel make mount
```

Container, in `./flow.tcl -interactive`, then `package require openlane`:

```
prep -design riscv_pipeline_v2 -tag pipe_v2_r3
run_verilator
run_synthesis
run_floorplan
run_placement
run_cts
run_resizer_timing
run_routing                  ;# see note below
run_parasitics_sta
run_magic
run_klayout
run_klayout_gds_xor
run_magic_drc
run_magic_spice_export
run_lvs
run_antenna_check
save_final_views
calc_total_runtime -status "interactive flow without irdrop and cvc"
generate_final_summary_report
```

**Note on routing.** In the recorded run the routing stage was issued as separate commands (`run_resizer_design_routing`, `run_resizer_timing_routing`, then global routing, fill insertion and detailed routing). `run_routing` runs the same steps in one call, but that single-command form was not re-run for this record. `prep` refuses an existing tag, so use a new tag for each replay. Replays of this design were deterministic for synthesis, floorplan, placement and CTS (runs `pipe_v2_r1` and `pipe_v2_r2` matched `pipe_v2_r3` on the checked numbers).

## 9. Deliverables (`runs/pipe_v2_r3/results/final/`)

| File | Path in `final/` | MD5 |
|---|---|---|
| GDSII (Magic) | `gds/riscv_pipeline_core.gds` | `1d886907ab2338957342210715204270` |
| Routed DEF | `def/riscv_pipeline_core.def` | `cf73a938ceaf4b5a1e7afc568b68aacf` |
| SPEF nom (also `spef/riscv_pipeline_core.spef`) | `spef/multicorner/riscv_pipeline_core.nom.spef` | `297b746a8ea1489be57cee711c89ff94` |
| SPEF max | `spef/multicorner/riscv_pipeline_core.max.spef` | `30a810a8fad02d804b659bbf49e616f1` |
| SPEF min | `spef/multicorner/riscv_pipeline_core.min.spef` | `4b0a7a22eb0e0987aab1243426c5165d` |
| SDF nom | `sdf/riscv_pipeline_core.sdf` | `7be462148df5beaf886d92da452aa21b` |
| Liberty (nom) | `lib/riscv_pipeline_core.lib` | `b5139a5f71c2087e373bdc3669f0f170` |
| Constraints | `sdc/riscv_pipeline_core.sdc` | not recorded |
| Gate-level netlist | `verilog/gl/riscv_pipeline_core.nl.v` | not recorded |
| Powered netlist (VPWR/VGND) | `verilog/gl/riscv_pipeline_core.v` | not recorded |
| LEF, Magic views, SPICE | `lef/`, `mag/`, `maglef/`, `spi/lvs/` | not recorded |
| Multicorner SDF | `sdf/multicorner/{min,nom,max}/` | 9 files, identical to `results/routing/mca/sdf/` |

Not in `final/`: the routed ODB at `results/routing/riscv_pipeline_core.odb`, the KLayout GDS at `results/signoff/riscv_pipeline_core.klayout.gds`, and the reports in `reports/signoff/` (`drc.rpt`, `*lvs.rpt`, `39-antenna_violators.rpt`), `reports/manufacturability.rpt` and `reports/metrics.csv`.

Files in `results/signoff/` named `riscv_pipeline_core.lib` and `.sdf` come from an earlier STA step of this run, before extraction. Use the files in `results/final/`.

**Metrics fields not to quote:** `total_runtime` (wall clock since `prep`), `suggested_clock_period` and `suggested_clock_frequency` (they echo the 25 ns constraint because WNS is 0), `Final_Util`, `routed_runtime` and `pl_*` (`-1`, not captured), `OpenDP_Util`, `CellPer_mm^2`, `(Cell/mm^2)/Core_Util`.
