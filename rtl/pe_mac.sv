`timescale 1ns / 1ps

module pe_mac #(
    parameter int DATA_W = 8,
    parameter int ACC_W  = 32,
    parameter bit ZERO_GATE = 1'b0
) (
    input  logic                    clk,
    input  logic                    rst_n,
    input  logic                    clear,
    input  logic                    en,
    input  logic signed [DATA_W-1:0] a,
    input  logic signed [DATA_W-1:0] b,
    output logic signed [ACC_W-1:0] acc
);

    logic signed [2*DATA_W-1:0] prod;

    assign prod = a * b;

    always_ff @(posedge clk) begin
        if (!rst_n || clear)
            acc <= '0;

        else if (en && (!ZERO_GATE || (a != '0 && b != '0)))
            acc <= acc + ACC_W'(prod);
    end

endmodule