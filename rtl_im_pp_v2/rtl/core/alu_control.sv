
`include "../includes/riscv_defines.svh"

module alu_control (
    input  logic [2:0] funct3,
    input  logic [6:0] funct7,
    input  logic [2:0] alu_op,

    output logic [3:0] alu_control_signal
);

always_comb begin

    alu_control_signal = `ALU_ADD;

    unique case (alu_op)

        // Force ADD
        `ALUOP_ADD:
            alu_control_signal = `ALU_ADD;

        // Force SUB
        `ALUOP_SUB:
            alu_control_signal = `ALU_SUB;

        // Force LUI
        `ALUOP_LUI:
            alu_control_signal = `ALU_LUI;

        // R-type instructions
        `ALUOP_RTYPE: begin

            case (funct3)

                `FUNCT3_ADD: begin
                    case (funct7)
                        `FUNCT7_ADD: alu_control_signal = `ALU_ADD;
                        `FUNCT7_SUB: alu_control_signal = `ALU_SUB;
                        default:     alu_control_signal = `ALU_ADD;
                    endcase
                end

                `FUNCT3_SR: begin
                    case (funct7)
                        `FUNCT7_ADD: alu_control_signal = `ALU_SRL;
                        7'b0100000:  alu_control_signal = `ALU_SRA;
                        default:     alu_control_signal = `ALU_ADD;
                    endcase
                end

                `FUNCT3_SLL:  alu_control_signal = `ALU_SLL;
                `FUNCT3_SLT:  alu_control_signal = `ALU_SLT;
                `FUNCT3_SLTU: alu_control_signal = `ALU_SLTU;
                `FUNCT3_XOR:  alu_control_signal = `ALU_XOR;
                `FUNCT3_OR:   alu_control_signal = `ALU_OR;
                `FUNCT3_AND:  alu_control_signal = `ALU_AND;

                default: alu_control_signal = `ALU_ADD;

            endcase
        end

        // I-type instructions
        `ALUOP_ITYPE: begin

            case (funct3)

                `FUNCT3_ADD:  alu_control_signal = `ALU_ADD;
                `FUNCT3_SLL:  alu_control_signal = `ALU_SLL;
                `FUNCT3_SLT:  alu_control_signal = `ALU_SLT;
                `FUNCT3_SLTU: alu_control_signal = `ALU_SLTU;
                `FUNCT3_XOR:  alu_control_signal = `ALU_XOR;

                `FUNCT3_SR: begin
                    case (funct7)
                        `FUNCT7_ADD: alu_control_signal = `ALU_SRL;
                        7'b0100000:  alu_control_signal = `ALU_SRA;
                        default:     alu_control_signal = `ALU_ADD;
                    endcase
                end

                `FUNCT3_OR:  alu_control_signal = `ALU_OR;
                `FUNCT3_AND: alu_control_signal = `ALU_AND;

                default: alu_control_signal = `ALU_ADD;

            endcase
        end

        default:
            alu_control_signal = `ALU_ADD;

    endcase
end

endmodule
