`timescale 1ns/1ps

// Pipeline core plus two 2 KB SRAM macros (through mem_wrap_sky130).
// Same hierarchy names as riscv_pipeline, so testbenches find dut.core.*,
// dut.data_mem and dut.instruction_memory_inst. The macro array is
// dut.<memory>.u_sram.mem.
// The macros start empty. For now a testbench writes the program into the
// array directly (backdoor). A hardware loader is added in a later step.
module riscv_soc_sram (
    input logic clk,
    input logic reset
);
    localparam int AW = 9;                    // 512 words = 2 KB per macro

    logic [31:0]   imem_addr, imem_rdata;
    logic          dmem_en, dmem_we;
    logic [AW-1:0] dmem_addr;
    logic [3:0]    dmem_be;
    logic [31:0]   dmem_wdata, dmem_rdata;
    logic          misaligned, illegal_access;

    riscv_pipeline_core #(.DMEM_ADDR_BITS(AW)) core (
        .clk(clk), .reset(reset),
        .imem_addr(imem_addr), .imem_rdata(imem_rdata),
        .dmem_en(dmem_en), .dmem_we(dmem_we), .dmem_addr(dmem_addr),
        .dmem_be(dmem_be), .dmem_wdata(dmem_wdata), .dmem_rdata(dmem_rdata),
        .misaligned(misaligned), .illegal_access(illegal_access)
    );

    mem_wrap_sky130 #(.AW(AW)) instruction_memory_inst (
        .clk   (clk),
        .en    (1'b1),
        .we    (1'b0),
        .be    (4'b0000),
        .addr  (imem_addr[AW+1:2]),
        .wdata (32'b0),
        .rdata (imem_rdata),
        .rb_en   (1'b0),
        .rb_addr ({AW{1'b0}}),
        .rb_data ()
    );

    mem_wrap_sky130 #(.AW(AW)) data_mem (
        .clk   (clk),
        .en    (dmem_en),
        .we    (dmem_we),
        .be    (dmem_be),
        .addr  (dmem_addr),
        .wdata (dmem_wdata),
        .rdata (dmem_rdata),
        .rb_en   (1'b0),
        .rb_addr ({AW{1'b0}}),
        .rb_data ()
    );
endmodule
