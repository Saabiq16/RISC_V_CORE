`timescale 1ns/1ps
`include "../includes/riscv_defines.svh"

module lsu #(
    parameter WORD_ADDR_WIDTH = 8  // 1 KB = 256 words
)(
    // CPU inputs
    input  logic        mem_read_i,
    input  logic        mem_write_i,
    input  logic [2:0]  funct3_i,
    input  logic [31:0] effective_addr_i,
    input  logic [31:0] store_data_i,

    // Data memory interface
    output logic                         dmem_en_o,
    output logic                         dmem_we_o,
    output logic [WORD_ADDR_WIDTH-1:0]   dmem_addr_o,
    output logic [3:0]                   dmem_be_o,
    output logic [31:0]                  dmem_wdata_o,

    // Error indications
    output logic        misaligned_o,
    output logic        illegal_access_o,

    // Load response inputs
    input  logic [31:0] load_word_i,
    input  logic [2:0]  load_funct3_i,
    input  logic [1:0]  load_offset_i,

    // Formatted load result
    output logic [31:0] load_data_o
);

    logic [31:0] shifted_word;
    logic        valid_funct3;

    // =====================================================
    // 1. STORE / LOAD REQUEST GENERATION
    // =====================================================

    always_comb begin

        // Default values
        dmem_en_o        = 1'b0;
        dmem_we_o        = 1'b0;
        dmem_addr_o      = effective_addr_i[WORD_ADDR_WIDTH+1:2];
        dmem_be_o        = 4'b0000;
        dmem_wdata_o     = 32'b0;

        misaligned_o     = 1'b0;
        illegal_access_o = 1'b0;

        valid_funct3     = 1'b0;

        // ---------------------------------------------
        // Validate LOAD instruction
        // ---------------------------------------------

        if (mem_read_i && !mem_write_i) begin

            case (funct3_i)

                `FUNCT3_LB,
                `FUNCT3_LH,
                `FUNCT3_LW,
                `FUNCT3_LBU,
                `FUNCT3_LHU:
                    valid_funct3 = 1'b1;

                default:
                    valid_funct3 = 1'b0;

            endcase

        end

        // ---------------------------------------------
        // Validate STORE instruction
        // ---------------------------------------------

        else if (mem_write_i && !mem_read_i) begin

            case (funct3_i)

                `FUNCT3_SB,
                `FUNCT3_SH,
                `FUNCT3_SW:
                    valid_funct3 = 1'b1;

                default:
                    valid_funct3 = 1'b0;

            endcase

        end

        // ---------------------------------------------
        // Simultaneous read and write is illegal
        // ---------------------------------------------

        else if (mem_read_i && mem_write_i) begin

            illegal_access_o = 1'b1;

        end

        // ---------------------------------------------
        // Invalid load/store encoding
        // ---------------------------------------------

        if ((mem_read_i || mem_write_i) &&
            !valid_funct3 &&
            !illegal_access_o) begin

            illegal_access_o = 1'b1;

        end

        // ---------------------------------------------
        // Alignment checking
        // ---------------------------------------------

        if (valid_funct3 && !illegal_access_o) begin

            case (funct3_i[1:0])

                2'b01: begin
                    // Halfword: address must be even
                    misaligned_o = effective_addr_i[0];
                end

                2'b10: begin
                    // Word: address must be divisible by 4
                    misaligned_o = |effective_addr_i[1:0];
                end

                default: begin
                    misaligned_o = 1'b0;
                end

            endcase

        end

        // ---------------------------------------------
        // Generate memory request if valid and aligned
        // ---------------------------------------------

        if ((mem_read_i || mem_write_i) &&
            valid_funct3 &&
            !misaligned_o &&
            !illegal_access_o) begin

            dmem_en_o = 1'b1;
            dmem_we_o = mem_write_i;

            // -----------------------------------------
            // STORE DATA FORMATTING
            // -----------------------------------------

            if (mem_write_i) begin

                case (funct3_i)

                    // SB: Store Byte
                    `FUNCT3_SB: begin

                        dmem_be_o =
                            4'b0001 << effective_addr_i[1:0];

                        dmem_wdata_o =
                            {24'b0, store_data_i[7:0]} <<
                            (8 * effective_addr_i[1:0]);

                    end

                    // SH: Store Halfword
                    `FUNCT3_SH: begin

                        if (effective_addr_i[1] == 1'b0)
                            dmem_be_o = 4'b0011;
                        else
                            dmem_be_o = 4'b1100;

                        dmem_wdata_o =
                            {16'b0, store_data_i[15:0]} <<
                            (8 * effective_addr_i[1:0]);

                    end

                    // SW: Store Word
                    `FUNCT3_SW: begin

                        dmem_be_o    = 4'b1111;
                        dmem_wdata_o = store_data_i;

                    end

                    default: begin

                        dmem_be_o    = 4'b0000;
                        dmem_wdata_o = 32'b0;

                    end

                endcase

            end

        end

    end


    // =====================================================
    // 2. LOAD DATA EXTRACTION AND EXTENSION
    // =====================================================

    always_comb begin

        // Move selected byte/halfword to LSB position
        shifted_word = load_word_i >>
                       (8 * load_offset_i);

        load_data_o = 32'b0;

        case (load_funct3_i)

            // LB: Sign-extended byte
            `FUNCT3_LB: begin

                load_data_o = {
                    {24{shifted_word[7]}},
                    shifted_word[7:0]
                };

            end

            // LH: Sign-extended halfword
            `FUNCT3_LH: begin

                load_data_o = {
                    {16{shifted_word[15]}},
                    shifted_word[15:0]
                };

            end

            // LW: Full word
            `FUNCT3_LW: begin

                load_data_o = load_word_i;

            end

            // LBU: Zero-extended byte
            `FUNCT3_LBU: begin

                load_data_o = {
                    24'b0,
                    shifted_word[7:0]
                };

            end

            // LHU: Zero-extended halfword
            `FUNCT3_LHU: begin

                load_data_o = {
                    16'b0,
                    shifted_word[15:0]
                };

            end

            default: begin

                load_data_o = 32'b0;

            end

        endcase

    end

endmodule  