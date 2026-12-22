`timescale 1ns/1ps

// Pipeline core plus two 2 KB SKY130 SRAM macros, with a loader for both.
// Pins: clk, reset, load_en, load_sel, load_addr[8:0], load_data[31:0],
// rb_en, rb_data[31:0] (78 pins).
//
// Read-back: while load_en = 0 and rb_en = 1, data word load_addr is read
// through port 1 of the data macro. The macro gives the word in the second half
// of the cycle, a register catches it at the next rising edge, and rb_data
// holds it for one full cycle. So: address sampled at rising edge N, rb_data
// valid after rising edge N+1. While no read is running, ignore rb_data.
//
// Loading: while load_en = 1, each clock cycle writes load_data into word
// load_addr of one macro. load_sel picks the macro:
//   load_sel = 0 : instruction macro (port 0 of its two-port wrapper)
//   load_sel = 1 : data macro (port 0, through a mux that takes the port away
//                  from the core while loading)
// The core is held in reset while load_en = 1 and for one more cycle after it
// falls (the macro writes in the middle of the cycle after the one that
// presents the word). Then the core starts at PC 0.
// load_en and load_sel may change in the middle of a load (code first, then
// data) as long as load_en stays 1. load_en must not be raised while the
// program is running.
//
// Hierarchy names match riscv_soc_sram: dut.core.*, dut.data_mem and
// dut.instruction_memory_inst (macro array: dut.<memory>.u_sram.mem).
module riscv_soc (
    input  logic        clk,
    input  logic        reset,
    input  logic        load_en,
    input  logic        load_sel,
    input  logic [8:0]  load_addr,
    input  logic [31:0] load_data,
    input  logic        rb_en,
    output logic [31:0] rb_data
);
    localparam int AW = 9;                    // 512 words = 2 KB per macro

    // one extra cycle of reset after the last loaded word
    logic load_en_q;
    always_ff @(posedge clk) load_en_q <= load_en;

    logic core_reset;
    assign core_reset = reset | load_en | load_en_q;

    // who is loading which macro
    logic load_imem, load_dmem;
    assign load_imem = load_en & ~load_sel;
    assign load_dmem = load_en &  load_sel;

    logic [31:0]   imem_addr, imem_rdata;
    logic          dmem_en, dmem_we;
    logic [AW-1:0] dmem_addr;
    logic [3:0]    dmem_be;
    logic [31:0]   dmem_wdata, dmem_rdata;
    logic          misaligned, illegal_access;

    riscv_pipeline_core #(.DMEM_ADDR_BITS(AW)) core (
        .clk(clk), .reset(core_reset),
        .imem_addr(imem_addr), .imem_rdata(imem_rdata),
        .dmem_en(dmem_en), .dmem_we(dmem_we), .dmem_addr(dmem_addr),
        .dmem_be(dmem_be), .dmem_wdata(dmem_wdata), .dmem_rdata(dmem_rdata),
        .misaligned(misaligned), .illegal_access(illegal_access)
    );

    imem_wrap_sky130 #(.AW(AW)) instruction_memory_inst (
        .clk        (clk),
        .load_en    (load_imem),
        .load_addr  (load_addr),
        .load_data  (load_data),
        .fetch_addr (imem_addr[AW+1:2]),
        .fetch_data (imem_rdata)
    );

    // Data macro port 0: 47 signals, owned by the loader while load_dmem = 1,
    // by the core otherwise. The read data goes to the core only.
    logic          dm_en, dm_we;
    logic [3:0]    dm_be;
    logic [AW-1:0] dm_addr;
    logic [31:0]   dm_wdata;
    logic [31:0]   rb_data_raw;               // read-back word straight from the macro

    assign dm_en    = load_dmem ? 1'b1      : dmem_en;
    assign dm_we    = load_dmem ? 1'b1      : dmem_we;
    assign dm_be    = load_dmem ? 4'b1111   : dmem_be;
    assign dm_addr  = load_dmem ? load_addr : dmem_addr;
    assign dm_wdata = load_dmem ? load_data : dmem_wdata;

    mem_wrap_sky130 #(.AW(AW)) data_mem (
        .clk     (clk),
        .en      (dm_en),
        .we      (dm_we),
        .be      (dm_be),
        .addr    (dm_addr),
        .wdata   (dm_wdata),
        .rdata   (dmem_rdata),
        .rb_en   (rb_en),
        .rb_addr (load_addr),
        .rb_data (rb_data_raw)
    );

    // Read-back output register. Without it the word has only half a clock
    // cycle to get from the macro to the pins, which limits the clock period.
    always_ff @(posedge clk) rb_data <= rb_data_raw;
endmodule