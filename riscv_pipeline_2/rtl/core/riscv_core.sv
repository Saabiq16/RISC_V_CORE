
`timescale 1ns/1ps
`include "../includes/riscv_defines.svh"

module riscv_core #(
    parameter DMEM_ADDR_BITS = 8      // data-memory word-address width
)(
    input  logic        clk,
    input  logic        reset,

    // Instruction memory port (asynchronous read, word addressed by imem_addr[IMEM+1:2])
    output logic [31:0] imem_addr,
    input  logic [31:0] imem_rdata,

    // Data memory port (asynchronous read, synchronous write with byte enables)
    output logic                       dmem_en,
    output logic                       dmem_we,
    output logic [DMEM_ADDR_BITS-1:0]  dmem_addr,
    output logic [3:0]                 dmem_be,
    output logic [31:0]                dmem_wdata,
    input  logic [31:0]                dmem_rdata,

    // Access-error flags from the LSU (detected only, no trap is taken)
    output logic misaligned,
    output logic illegal_access
);

    // =====================================================
    // 1. PROGRAM COUNTER SIGNALS
    // =====================================================

    logic [31:0] pc_current;
    logic [31:0] pc_next;
    logic [31:0] pc_plus_4;

    // =====================================================
    // 2. INSTRUCTION DECODER SIGNALS
    // =====================================================

    logic [31:0] instruction;

    logic [6:0] opcode;
    logic [4:0] rd;
    logic [2:0] funct3;
    logic [4:0] rs1;
    logic [4:0] rs2;
    logic [6:0] funct7;

    // =====================================================
    // 3. REGISTER FILE SIGNALS
    // =====================================================

    logic [31:0] rs1_data;
    logic [31:0] rs2_data;

    logic reg_write_enable;
    logic [31:0] write_back_data;

    // =====================================================
    // 4. CONTROL UNIT SIGNALS
    // =====================================================

    logic alu_src_a;
    logic alu_src_b;

    logic mem_write_enable;
    logic mem_read_enable;

    logic [2:0] alu_op;
    logic [1:0] result_src;

    logic branch;
    logic jump;
    logic base_select;

    // =====================================================
    // 5. IMMEDIATE AND ALU SIGNALS
    // =====================================================

    logic [31:0] imm_ext;

    logic [3:0] alu_control_signal;

    logic [31:0] mux_alu_a_out;
    logic [31:0] mux_alu_b_out;

    logic [31:0] alu_result;

    // =====================================================
    // 6. BRANCH / JUMP SIGNALS
    // =====================================================

    logic branch_taken;

    logic [31:0] base_out;
    logic [31:0] branch_target;

    logic pc_src_sel;

    // =====================================================
    // 7. LSU / DATA MEMORY SIGNALS
    // =====================================================




    logic [31:0] load_data;


    // =====================================================
    // 8. PROGRAM COUNTER
    // =====================================================

    program_counter pc_inst (
        .clk        (clk),
        .reset      (reset),
        .pc_next    (pc_next),
        .pc_current (pc_current)
    );

    pc_adder4 pc_adder_inst (
        .pc_current (pc_current),
        .pc_plus_4  (pc_plus_4)
    );

    // =====================================================
    // 9. INSTRUCTION MEMORY PORT
    // =====================================================

    assign imem_addr   = pc_current;
    assign instruction = imem_rdata;

    // =====================================================
    // 10. INSTRUCTION DECODER
    // =====================================================

    instruction_decoder decoder (
        .instruction (instruction),
        .opcode      (opcode),
        .rd          (rd),
        .funct3      (funct3),
        .rs1         (rs1),
        .rs2         (rs2),
        .funct7      (funct7)
    );

    // =====================================================
    // 11. REGISTER FILE
    // =====================================================

    register_file reg_file (
        .clk              (clk),
        .reg_write_enable (reg_write_enable),
        .read_addr1       (rs1),
        .read_addr2       (rs2),
        .write_addr       (rd),
        .write_data       (write_back_data),
        .read_data1       (rs1_data),
        .read_data2       (rs2_data)
    );

    // =====================================================
    // 12. CONTROL UNIT
    // =====================================================

    control_unit ctrl_unit (
        .opcode           (opcode),
        .reg_write_enable (reg_write_enable),
        .alu_src_a        (alu_src_a),
        .alu_src_b        (alu_src_b),
        .mem_write_enable (mem_write_enable),
        .mem_read_enable  (mem_read_enable),
        .alu_op           (alu_op),
        .result_src       (result_src),
        .branch           (branch),
        .jump             (jump),
        .base_select      (base_select)
    );

    // =====================================================
    // 13. IMMEDIATE GENERATOR
    // =====================================================

    immgen imm_gen (
        .instruction (instruction),
        .imm_ext     (imm_ext)
    );

    // =====================================================
    // 14. ALU CONTROL
    // =====================================================

    alu_control alu_ctrl (
        .alu_op             (alu_op),
        .funct3             (funct3),
        .funct7             (funct7),
        .alu_control_signal (alu_control_signal)
    );

    // =====================================================
    // 15. ALU INPUT MULTIPLEXERS
    // =====================================================

    mux_alu_src_a mux_a (
        .alu_src_sel_a (alu_src_a),
        .rs1_data      (rs1_data),
        .pc_current    (pc_current),
        .mux_alu_a_out (mux_alu_a_out)
    );

    mux_alu_src_b mux_b (
        .rs2_data      (rs2_data),
        .imm_data      (imm_ext),
        .alu_src_sel_b (alu_src_b),
        .mux_alu_b_out (mux_alu_b_out)
    );

    // =====================================================
    // 16. ALU
    // =====================================================

    alu u_alu (
        .a      (mux_alu_a_out),
        .b      (mux_alu_b_out),
        .alu_op (alu_control_signal),
        .result (alu_result)
    );

    // =====================================================
    // 17. BRANCH COMPARATOR
    // =====================================================

    branch_comparator branch_comp (
        .rs1_data    (rs1_data),
        .rs2_data    (rs2_data),
        .funct3      (funct3),
        .branch_taken(branch_taken)
    );

    // =====================================================
    // 18. BRANCH / JUMP TARGET GENERATION
    // =====================================================

    mux_base_select_pc_branch base_mux (
        .pc_current (pc_current),
        .rs1        (rs1_data),
        .base_sel   (base_select),
        .base_out   (base_out)
    );

    pc_branch_adder branch_adder (
        .base          (base_out),
        .immediate     (imm_ext),
        .branch_target (branch_target)
    );

    assign pc_src_sel = jump | (branch & branch_taken);

    mux_pc_src pc_mux (
        .pc_plus_4  (pc_plus_4),
        .pc_branch  (branch_target),
        .pc_src_sel (pc_src_sel),
        .pc_next    (pc_next)
    );

    // =====================================================
    // 19. LOAD STORE UNIT
    // =====================================================

    lsu #(
        .WORD_ADDR_WIDTH(DMEM_ADDR_BITS)
    ) lsu_inst (

        // CPU inputs
        .mem_read_i       (mem_read_enable),
        .mem_write_i      (mem_write_enable),
        .funct3_i         (funct3),
        .effective_addr_i (alu_result),
        .store_data_i     (rs2_data),

        // Data memory interface
        .dmem_en_o        (dmem_en),
        .dmem_we_o        (dmem_we),
        .dmem_addr_o      (dmem_addr),
        .dmem_be_o        (dmem_be),
        .dmem_wdata_o     (dmem_wdata),

        // Error indications
        .misaligned_o     (misaligned),
        .illegal_access_o (illegal_access),

        // Load response
        .load_word_i      (dmem_rdata),
        .load_funct3_i    (funct3),
        .load_offset_i    (alu_result[1:0]),

        // Formatted load result
        .load_data_o      (load_data)
    );

    // =====================================================
    // 20. (data memory is outside the core)
    // =====================================================


    // =====================================================
    // 21. WRITE-BACK MULTIPLEXER
    // =====================================================

    mux_write_data_src write_back_mux (
        .alu_result       (alu_result),
        .memory_read_data (load_data),
        .pc_plus_4        (pc_plus_4),
        .result_src       (result_src),
        .write_back_data  (write_back_data)
    );

endmodule
