`timescale 1ns/1ps

// Pipeline core plus two 2 KB SKY130 SRAM macros, with an instruction loader.
// Pins: clk, reset, load_en, load_addr[8:0], load_data[31:0] (44 pins).
//
// Loading: while load_en = 1, each clock cycle writes load_data into word
// load_addr of the instruction macro. The core is held in reset while load_en
// = 1 and for one more cycle after it falls (the macro writes in the middle
// of the cycle after the one that presents the word). Then the core starts
// at PC 0.
// load_en must not be raised while the program is running.
// The data macro is not loaded yet (a later step adds a data loader).
//
// Hierarchy names match riscv_soc_sram: dut.core.*, dut.data_mem and
// dut.instruction_memory_inst (macro array: dut.<memory>.u_sram.mem).
module riscv_soc (
    input  logic        clk,
    input  logic        reset,
    input  logic        load_en,
    input  logic [8:0]  load_addr,
    input  logic [31:0] load_data
);
    localparam int AW = 9;                    // 512 words = 2 KB per macro

    // one extra cycle of reset after the last loaded word
    logic load_en_q;
    always_ff @(posedge clk) load_en_q <= load_en;

    logic core_reset;
    assign core_reset = reset | load_en | load_en_q;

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
        .load_en    (load_en),
        .load_addr  (load_addr),
        .load_data  (load_data),
        .fetch_addr (imem_addr[AW+1:2]),
        .fetch_data (imem_rdata)
    );

    mem_wrap_sky130 #(.AW(AW)) data_mem (
        .clk   (clk),
        .en    (dmem_en),
        .we    (dmem_we),
        .be    (dmem_be),
        .addr  (dmem_addr),
        .wdata (dmem_wdata),
        .rdata (dmem_rdata)
    );
endmodule
