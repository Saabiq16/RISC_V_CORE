
`timescale 1ns/1ps

module data_memory #(
    parameter ADDR_WIDTH = 8,       // 256 words
    parameter DATA_WIDTH = 32,
    parameter NUM_WORDS  = 256
)(
    input  logic                  clk,

    input  logic [ADDR_WIDTH-1:0] address,
    input  logic [DATA_WIDTH-1:0] write_data,
    input  logic [3:0]            byte_write_enable,

    input  logic                  dm_write_enable,
    input  logic                  dm_read_enable,

    output logic [DATA_WIDTH-1:0] read_data
);

    // =====================================================
    // 1 KB DATA MEMORY
    // 256 words x 32 bits = 1024 bytes
    // =====================================================

    logic [DATA_WIDTH-1:0] memory [0:NUM_WORDS-1];

    integer i;

    // =====================================================
    // SYNCHRONOUS WRITE
    // Each byte enable controls one byte lane.
    // =====================================================

    always_ff @(posedge clk) begin

        if (dm_write_enable && (address < NUM_WORDS)) begin

            for (i = 0; i < 4; i = i + 1) begin

                if (byte_write_enable[i]) begin

                    memory[address][i*8 +: 8]
                        <= write_data[i*8 +: 8];

                end

            end

        end

    end

    // =====================================================
    // ASYNCHRONOUS READ
    // Returns the complete 32-bit aligned word.
    // Little-endian byte ordering.
    // =====================================================

    assign read_data = (dm_read_enable && (address < NUM_WORDS)) ? memory[address] : 32'b0;

endmodule
