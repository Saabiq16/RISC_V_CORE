`include "../includes/riscv_defines.svh"

// RV32I conditional branch comparator.
//
// Compares the two source-register operands directly. This module is
// independent of the ALU and does not use ALU status flags.
module branch_comparator (
    input  logic [31:0] rs1_data,
    input  logic [31:0] rs2_data,
    input  logic [2:0]  funct3,
    output logic        branch_taken
);

    always_comb begin
        // Default for unsupported funct3 encodings.
        branch_taken = 1'b0;

        unique case (funct3)
            `BR_BEQ:  branch_taken = (rs1_data == rs2_data);
            `BR_BNE:  branch_taken = (rs1_data != rs2_data);

            // Signed comparisons: interpret both operands as 2's-complement.
            `BR_BLT:  branch_taken =
                      ($signed(rs1_data) < $signed(rs2_data));
            `BR_BGE:  branch_taken =
                      ($signed(rs1_data) >= $signed(rs2_data));

            // Unsigned comparisons: interpret operands as unsigned values.
            `BR_BLTU: branch_taken = (rs1_data < rs2_data);
            `BR_BGEU: branch_taken = (rs1_data >= rs2_data);

            default: branch_taken = 1'b0;
        endcase
    end

endmodule
