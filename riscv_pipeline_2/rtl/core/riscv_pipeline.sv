`timescale 1ns/1ps
`include "../includes/riscv_defines.svh"

// Simulation top: the pipeline core plus its two memories.
// Hierarchy used by the testbenches: dut.core.*, dut.data_mem.memory, dut.instruction_memory_inst.memory
module riscv_pipeline #(
    parameter IMEM_ADDR_BITS = 10,   // instruction memory: 2^N words (10 = 4 KB)
    parameter DMEM_ADDR_BITS = 8     // data memory: 2^N words (8 = 1 KB)
)(
    input logic clk,
    input logic reset
);

    logic [31:0] imem_addr, imem_rdata;
    logic        dmem_en, dmem_we;
    logic [DMEM_ADDR_BITS-1:0] dmem_addr;
    logic [3:0]  dmem_be;
    logic [31:0] dmem_wdata, dmem_rdata;
    logic        misaligned, illegal_access;

    riscv_pipeline_core #(.DMEM_ADDR_BITS(DMEM_ADDR_BITS)) core (
        .clk(clk), .reset(reset),
        .imem_addr(imem_addr), .imem_rdata(imem_rdata),
        .dmem_en(dmem_en), .dmem_we(dmem_we), .dmem_addr(dmem_addr),
        .dmem_be(dmem_be), .dmem_wdata(dmem_wdata), .dmem_rdata(dmem_rdata),
        .misaligned(misaligned), .illegal_access(illegal_access)
    );

    mem_wrap_sim #(.AW(IMEM_ADDR_BITS), .LOAD_HEX(1)) instruction_memory_inst (
        .clk   (clk),
        .en    (1'b1),
        .we    (1'b0),
        .be    (4'b0000),
        .addr  (imem_addr[IMEM_ADDR_BITS+1:2]),
        .wdata (32'b0),
        .rdata (imem_rdata)
    );

    data_memory #(
        .ADDR_WIDTH(DMEM_ADDR_BITS),
        .DATA_WIDTH(32),
        .NUM_WORDS(1 << DMEM_ADDR_BITS)
    ) data_mem (
        .clk               (clk),
        .address           (dmem_addr),
        .write_data        (dmem_wdata),
        .byte_write_enable (dmem_be),
        .dm_write_enable   (dmem_en && dmem_we),
        .dm_read_enable    (dmem_en && !dmem_we),
        .read_data         (dmem_rdata)
    );

endmodule