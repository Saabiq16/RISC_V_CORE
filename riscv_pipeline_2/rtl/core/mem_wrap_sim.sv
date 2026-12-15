`timescale 1ns/1ps

// Synchronous memory, SIMULATION model.
// Inputs are sampled at posedge clk; read data is valid in the following cycle.
// Same ports as the SRAM wrapper that will be used for physical design.
module mem_wrap_sim #(
    parameter AW       = 9,                   // word address bits (9 = 2 KB)
    parameter LOAD_HEX = 0,                   // 1 for instruction memory
    parameter HEX_FILE = "instructions.hex"   // overridden by +HEX=<file>
)(
    input  logic          clk,
    input  logic          en,      // 1 = access this cycle
    input  logic          we,      // 1 = write, 0 = read
    input  logic [3:0]    be,      // byte write enables
    input  logic [AW-1:0] addr,    // word address
    input  logic [31:0]   wdata,
    output logic [31:0]   rdata
);

    logic [31:0] memory [0:(1<<AW)-1];
    string hex_path;

    initial begin
        if (LOAD_HEX) begin
            if (!$value$plusargs("HEX=%s", hex_path)) hex_path = HEX_FILE;
            $readmemh(hex_path, memory);
        end
    end

    // plain "always": testbenches also load this array directly
    always @(posedge clk) begin
        if (en) begin
            if (we) begin
                for (int i = 0; i < 4; i++)
                    if (be[i]) memory[addr][8*i +: 8] <= wdata[8*i +: 8];
            end
            else begin
                rdata <= memory[addr];
            end
        end
    end

endmodule
