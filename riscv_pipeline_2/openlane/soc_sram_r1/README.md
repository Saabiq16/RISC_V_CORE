# OpenLane run: soc_sram_r1

RTL-to-GDS run of `riscv_soc`: the RV32I 5-stage pipeline with two SRAM macros (2 KB instruction memory, 2 KB data memory).

- Tool: OpenLane 1.0.2
- PDK: SKY130A, `sky130_fd_sc_hd`
- Macro: `sky130_sram_2kbyte_1rw1r_32x512_8` (two instances, taken from the PDK, not stored here)
- RTL: branch `pipeline-sram`, commit `d57b523`

## Files

| File | Purpose |
|---|---|
| `config.json` | OpenLane configuration |
| `pin_order.cfg` | placement order of the 78 signal pins |
| `macro.cfg` | position and orientation of the two SRAMs |
| `macro/*_bb.v` | port-only black box of the SRAM |
| `riscv_soc.sdc` | timing constraints written out by the run |
| `reports/` | summary, XOR, LVS and antenna reports |

## Results

| Item | Result |
|---|---|
| Die | 845.48 x 1262.08 um (1.067 mm2) |
| Clock | 20 ns (50 MHz) |
| Worst setup slack | +0.43 ns (slow corner, max wires) |
| Worst hold slack | +0.06 ns (fast corner) |
| Power | 17.3 mW (typical corner, default activity) |
| Cells after synthesis | 7,455 plus 2 SRAMs |
| Wire length, vias | 656,632 um, 73,374 |
| Router DRC | 0 |
| IR drop | VPWR 8.0 mV, VGND 7.9 mV (assumed supply points) |
| XOR, Magic vs KLayout GDS | 0 |
| LVS | 0 errors (cell level) |
| Magic DRC outside the SRAMs | 0 |
| Magic DRC inside the SRAMs | flagged, not resolved |
| Antenna | 48 nets, not fixed |
| ERC (CVC) | not run, the flow skips it for designs with macros |

## Known limits

- Antenna violations remain, so this layout is not ready for manufacturing.
- The SRAM has only a typical-corner timing model, so SRAM timing at the slow and fast corners is not proven.
- Slew violations remain at the slow corner (561 pins with max wires).

## Note for reproducing the timing

Set `STA_MULTICORNER_READ_LIBS` to 1 before `run_parasitics_sta`. With the default value 0, OpenLane 1.0.2 does not load the SRAM timing model after routing and every path through the SRAMs is left out of the report. It was set by hand in this run, so it is not in `config.json`.

The run was done step by step in interactive mode, with `ROUTING_CORES` set to 6 to save time.

`metrics.csv`: the power columns are labelled uW but hold watts, and `Magic_violations` counts only shapes inside the SRAMs.
