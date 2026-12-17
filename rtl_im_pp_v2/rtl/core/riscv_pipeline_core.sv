`timescale 1ns/1ps
`include "../includes/riscv_defines.svh"

// 5-stage RV32I pipeline with RV32M multiply (MUL/MULH/MULHSU/MULHU) through MBOX.
// V2 datapath = the sc_v2 single-cycle datapath, cut into stages:
//   * ALU has no status flags; branches are decided by branch_comparator (EX stage,
//     on the FORWARDED rs1/rs2, not on ALU output)
//   * loads/stores go through the lsu, split in two halves (as in pipeline-v2):
//       request side (MEM): byte enables, store alignment, address, misaligned / illegal_access
//       load side    (WB) : byte/half select + sign/zero extend of the raw word held in mem_wb_reg
//   * memories sit OUTSIDE the core (imem_* / dmem_* ports), same as sc_v2 riscv_core
// Forwarding, load-use stall, branch/jump flush and the MBOX hazard logic are unchanged.
// Suffixes: _f fetch, _d decode, _e execute, _m memory, _w write-back.
module riscv_pipeline_core #(
    parameter DMEM_ADDR_BITS = 8      // data-memory word-address width (same as sc_v2)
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

    // Access-error flags from the LSU (detected in MEM, no trap is taken)
    output logic misaligned,
    output logic illegal_access
);

    // ------------------------------------------------------------
    // Hazard control, all four driven by hazard_unit.          // <<< CHANGED 2
    //   pc_stall, if_id_stall : load-use stall
    //   if_id_flush           : taken branch / jump in EX (kills the IF instruction)
    //   id_ex_flush           : load-use bubble or taken branch / jump (kills the ID instruction)
    // ------------------------------------------------------------
    logic pc_stall, if_id_stall, if_id_flush, id_ex_flush;
    // hazard_unit (load-use / redirect) outputs, before the MBOX stall is merged in
    logic hz_stall_f, hz_stall_d, hz_flush_d, hz_flush_e;
    // mbox_hazard_unit: RAW / WAW / write-port conflict against a MUL in flight
    logic mb_stall;

    // ------------------------------------------------------------
    // IF
    // ------------------------------------------------------------
    logic [31:0] pc_current_f, pc_next, pc_plus_4_f, instruction_f;

    // ------------------------------------------------------------
    // ID
    // ------------------------------------------------------------
    logic [31:0] pc_current_d, pc_plus_4_d, instruction_d;
    logic [6:0]  opcode_d, funct7_d;
    logic [4:0]  rd_d, rs1_d, rs2_d;
    logic [2:0]  funct3_d;
    logic [31:0] rf_rs1_data_d, rf_rs2_data_d;   // raw regfile outputs
    logic [31:0] rs1_data_d, rs2_data_d;         // after write-through bypass
    logic [31:0] imm_ext_d;
    logic        reg_write_enable_d, alu_src_a_d, alu_src_b_d;
    logic        mem_write_enable_d, mem_read_enable_d;
    logic        branch_d, jump_d, base_select_d;
    logic        is_mul_d, uses_rs1_d, uses_rs2_d;
    logic [2:0]  alu_op_d;
    logic [1:0]  result_src_d;

    // ------------------------------------------------------------
    // EX
    // ------------------------------------------------------------
    logic        reg_write_enable_e, alu_src_a_e, alu_src_b_e;
    logic        mem_write_enable_e, mem_read_enable_e;
    logic        branch_e, jump_e, base_select_e;
    logic        is_mul_e;
    logic [2:0]  alu_op_e, funct3_e;
    logic [1:0]  result_src_e;
    logic [6:0]  funct7_e;                       // V2: full funct7 for alu_control
    logic [31:0] pc_current_e, pc_plus_4_e, rs1_data_e, rs2_data_e, imm_ext_e;
    logic [4:0]  rs1_e, rs2_e, rd_e;
    logic [3:0]  alu_control_signal_e;
    logic [31:0] alu_a_e, alu_b_e, alu_result_e;
    logic [31:0] base_out_e, branch_target_e;
    logic        branch_taken_e, pc_src_sel_e;

    // forwarding
    logic [1:0]  forward_a_e, forward_b_e;
    logic [31:0] rs1_fwd_e, rs2_fwd_e;
    logic [31:0] fwd_data_m;

    // ------------------------------------------------------------
    // MEM
    // ------------------------------------------------------------
    logic        reg_write_m, mem_write_m, mem_read_m;
    logic [1:0]  result_src_m;
    logic [2:0]  funct3_m;
    logic [31:0] alu_result_m, write_data_m, pc_plus_4_m, read_data_m;
    logic [4:0]  rd_m;

    // ------------------------------------------------------------
    // WB
    // ------------------------------------------------------------
    // normal write-back path (mem_wb_reg + mux_write_data_src), suffix _wn
    logic        reg_write_wn;
    logic [4:0]  rd_wn;
    logic [31:0] write_back_data_wn;
    logic [1:0]  result_src_w;
    logic [2:0]  funct3_w;                       // V2: load type, carried through MEM/WB
    logic [31:0] alu_result_w, read_data_w, pc_plus_4_w;
    logic [31:0] load_data_w;                    // V2: lsu load-side output (formatted load value)
    // merged write port (normal path or MBOX result), from wb_arbiter.
    // These keep their original names: the register file, the WB->ID bypass,
    // forwarding_unit and the WB->EX forward all use them.
    logic        reg_write_w;
    logic [4:0]  rd_w;
    logic [31:0] write_back_data_w;

    // ------------------------------------------------------------
    // MBOX (RV32M multiply)
    // ------------------------------------------------------------
    logic        mb_wb_valid;
    logic [4:0]  mb_wb_rd;
    logic [31:0] mb_wb_result;
    logic        mb_s2_valid, mb_s3_valid;
    logic [4:0]  mb_s2_rd, mb_s3_rd;
    logic        wb_conflict;      // must stay 0, checked by the testbench

    // ============================================================
    // IF stage
    // pc_next comes from EX (branch/jump resolve there); the two wrong-path
    // instructions behind a taken branch are flushed by hazard_unit
    // ============================================================
    program_counter_en pc_inst (                                // <<< CHANGED 4 (unchanged since the stall step)
        .clk         (clk),
        .reset       (reset),
        .enable      (~pc_stall),
        .pc_next     (pc_next),
        .pc_current  (pc_current_f)
    );

    pc_adder4 pc_adder_inst (
        .pc_current (pc_current_f),
        .pc_plus_4  (pc_plus_4_f)
    );

    // V2: instruction memory is outside the core
    assign imem_addr     = pc_current_f;
    assign instruction_f = imem_rdata;

    if_id_reg u_if_id_reg (
        .clk           (clk),
        .reset         (reset),
        .stall         (if_id_stall),
        .flush         (if_id_flush),
        .pc_current_f  (pc_current_f),
        .instruction_f (instruction_f),
        .pc_plus_4_f   (pc_plus_4_f),
        .pc_current_d  (pc_current_d),
        .instruction_d (instruction_d),
        .pc_plus_4_d   (pc_plus_4_d)
    );

    // ============================================================
    // ID stage
    // ============================================================
    instruction_decoder decoder (
        .instruction (instruction_d),
        .opcode      (opcode_d),
        .rd          (rd_d),
        .funct3      (funct3_d),
        .rs1         (rs1_d),
        .rs2         (rs2_d),
        .funct7      (funct7_d)
    );

    control_unit ctrl_unit (
        .opcode           (opcode_d),
        .funct3           (funct3_d),
        .funct7           (funct7_d),
        .reg_write_enable (reg_write_enable_d),
        .alu_src_a        (alu_src_a_d),
        .alu_src_b        (alu_src_b_d),
        .mem_write_enable (mem_write_enable_d),
        .mem_read_enable  (mem_read_enable_d),
        .alu_op           (alu_op_d),
        .result_src       (result_src_d),
        .branch           (branch_d),
        .jump             (jump_d),
        .base_select      (base_select_d),
        .is_mul           (is_mul_d),
        .uses_rs1         (uses_rs1_d),
        .uses_rs2         (uses_rs2_d)
    );

    immgen imm_gen (
        .instruction (instruction_d),
        .imm_ext     (imm_ext_d)
    );

    // regfile: written from WB, read in ID
    register_file reg_file (
        .clk              (clk),
        .reg_write_enable (reg_write_w),
        .read_addr1       (rs1_d),
        .read_addr2       (rs2_d),
        .write_addr       (rd_w),
        .write_data       (write_back_data_w),
        .read_data1       (rf_rs1_data_d),
        .read_data2       (rf_rs2_data_d)
    );

    // write-through: an instruction in WB writing rd is visible to the
    // instruction reading it in ID in the same cycle. Never for x0.
    assign rs1_data_d = (reg_write_w & (rd_w != 5'd0) & (rd_w == rs1_d))
                        ? write_back_data_w : rf_rs1_data_d;
    assign rs2_data_d = (reg_write_w & (rd_w != 5'd0) & (rd_w == rs2_d))
                        ? write_back_data_w : rf_rs2_data_d;

    // ------------------------------------------------------------
    // Hazard unit.
    //   load-use: a load in EX whose rd is read by the instruction in ID.
    //             Hold PC and IF/ID one cycle, bubble ID/EX.
    //   redirect: taken branch or jump in EX (pc_src_sel_e). Bubble IF/ID and
    //             ID/EX, the PC already takes the target through pc_next.
    // ------------------------------------------------------------
    hazard_unit hz_unit (                                       // <<< CHANGED 3
        .rs1_d        (rs1_d),
        .rs2_d        (rs2_d),
        .rd_e         (rd_e),
        .mem_read_e   (mem_read_enable_e),
        .pc_src_sel_e (pc_src_sel_e),
        .stall_f      (hz_stall_f),
        .stall_d      (hz_stall_d),
        .flush_d      (hz_flush_d),
        .flush_e      (hz_flush_e)
    );

    // MBOX hazards (RAW / WAW / write-port conflict). The MUL in EX and the two
    // MULs inside MBOX stages 2 and 3 are the "pending" writes.
    mbox_hazard_unit mb_hz_unit (
        .rs1_d        (rs1_d),
        .rs2_d        (rs2_d),
        .rd_d         (rd_d),
        .uses_rs1_d   (uses_rs1_d),
        .uses_rs2_d   (uses_rs2_d),
        .reg_write_d  (reg_write_enable_d),
        .is_mul_d     (is_mul_d),
        .pc_src_sel_e (pc_src_sel_e),
        .mul_e        (is_mul_e),
        .rd_e         (rd_e),
        .s2_valid     (mb_s2_valid),
        .s2_rd        (mb_s2_rd),
        .s3_valid     (mb_s3_valid),
        .s3_rd        (mb_s3_rd),
        .stall        (mb_stall)
    );

    // merge: either source of stall holds PC + IF/ID and bubbles ID/EX
    assign pc_stall     = hz_stall_f | mb_stall;
    assign if_id_stall  = hz_stall_d | mb_stall;
    assign if_id_flush  = hz_flush_d;
    assign id_ex_flush  = hz_flush_e | mb_stall;

    // ------------------------------------------------------------------
    // Performance-monitor taps (simulation only, no ports, no datapath effect).
    // Shadow "is this a real instruction?" bit that follows the pipeline regs:
    //   perf_valid_d : IF/ID holds a real instruction (not reset/flush bubble)
    //   perf_valid_e : ID/EX holds a real instruction (not a stall/flush bubble)
    //   perf_valid_w : a real NON-MUL instruction is in WB (a MUL retires through
    //                  MBOX instead, counted at mb_wb_valid by the testbench)
    // ------------------------------------------------------------------
`ifndef SYNTHESIS
    logic perf_valid_d, perf_valid_e, perf_valid_m, perf_valid_w;
    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            perf_valid_d <= 1'b0;
            perf_valid_e <= 1'b0;
            perf_valid_m <= 1'b0;
            perf_valid_w <= 1'b0;
        end else begin
            if (if_id_flush)       perf_valid_d <= 1'b0;
            else if (!if_id_stall) perf_valid_d <= 1'b1;
            perf_valid_e <= id_ex_flush ? 1'b0 : perf_valid_d;
            perf_valid_m <= perf_valid_e & ~is_mul_e;
            perf_valid_w <= perf_valid_m;
        end
    end
`endif

    id_ex_reg u_id_ex_reg (
        .clk                (clk),
        .reset              (reset),
        .flush              (id_ex_flush),

        .reg_write_enable_d (reg_write_enable_d),
        .alu_src_a_d        (alu_src_a_d),
        .alu_src_b_d        (alu_src_b_d),
        .mem_write_enable_d (mem_write_enable_d),
        .mem_read_enable_d  (mem_read_enable_d),
        .alu_op_d           (alu_op_d),
        .result_src_d       (result_src_d),
        .branch_d           (branch_d),
        .jump_d             (jump_d),
        .base_select_d      (base_select_d),
        .is_mul_d           (is_mul_d),

        .pc_current_d       (pc_current_d),
        .pc_plus_4_d        (pc_plus_4_d),
        .rs1_data_d         (rs1_data_d),
        .rs2_data_d         (rs2_data_d),
        .imm_ext_d          (imm_ext_d),
        .rs1_d              (rs1_d),
        .rs2_d              (rs2_d),
        .rd_d               (rd_d),
        .funct3_d           (funct3_d),
        .funct7_d           (funct7_d),

        .reg_write_enable_e (reg_write_enable_e),
        .alu_src_a_e        (alu_src_a_e),
        .alu_src_b_e        (alu_src_b_e),
        .mem_write_enable_e (mem_write_enable_e),
        .mem_read_enable_e  (mem_read_enable_e),
        .alu_op_e           (alu_op_e),
        .result_src_e       (result_src_e),
        .branch_e           (branch_e),
        .jump_e             (jump_e),
        .base_select_e      (base_select_e),
        .is_mul_e           (is_mul_e),

        .pc_current_e       (pc_current_e),
        .pc_plus_4_e        (pc_plus_4_e),
        .rs1_data_e         (rs1_data_e),
        .rs2_data_e         (rs2_data_e),
        .imm_ext_e          (imm_ext_e),
        .rs1_e              (rs1_e),
        .rs2_e              (rs2_e),
        .rd_e               (rd_e),
        .funct3_e           (funct3_e),
        .funct7_e           (funct7_e)
    );

    // ============================================================
    // EX stage
    // ============================================================
    alu_control alu_ctrl (
        .alu_op             (alu_op_e),
        .funct3             (funct3_e),
        .funct7             (funct7_e),
        .alu_control_signal (alu_control_signal_e)
    );

    // ------------------------------------------------------------
    // Forwarding (EX stage)
    // ------------------------------------------------------------
    forwarding_unit fwd_unit (
        .rs1_e       (rs1_e),
        .rs2_e       (rs2_e),
        .rd_m        (rd_m),
        .rd_w        (rd_w),
        .reg_write_m (reg_write_m),
        .reg_write_w (reg_write_w),
        .forward_a_e (forward_a_e),
        .forward_b_e (forward_b_e)
    );

    // jal/jalr in MEM must forward the link value, not the ALU result.
    // A load in MEM is never forwarded from here: the load-use stall makes
    // the dependent instruction wait until the load is in WB.
    localparam logic [1:0] RESULT_SRC_PC4 = 2'b10;   // CHECK against mux_write_data_src
    assign fwd_data_m = (result_src_m == RESULT_SRC_PC4) ? pc_plus_4_m : alu_result_m;

    assign rs1_fwd_e = (forward_a_e == 2'b10) ? fwd_data_m :
                       (forward_a_e == 2'b01) ? write_back_data_w : rs1_data_e;
    assign rs2_fwd_e = (forward_b_e == 2'b10) ? fwd_data_m :
                       (forward_b_e == 2'b01) ? write_back_data_w : rs2_data_e;

    mux_alu_src_a mux_a (
        .alu_src_sel_a (alu_src_a_e),
        .rs1_data      (rs1_fwd_e),
        .pc_current    (pc_current_e),
        .mux_alu_a_out (alu_a_e)
    );

    mux_alu_src_b mux_b (
        .rs2_data      (rs2_fwd_e),
        .imm_data      (imm_ext_e),
        .alu_src_sel_b (alu_src_b_e),
        .mux_alu_b_out (alu_b_e)
    );

    alu u_alu (
        .a      (alu_a_e),
        .b      (alu_b_e),
        .alu_op (alu_control_signal_e),
        .result (alu_result_e)
    );

    mux_base_select_pc_branch base_mux (
        .pc_current (pc_current_e),
        .rs1        (rs1_fwd_e),
        .base_sel   (base_select_e),
        .base_out   (base_out_e)
    );

    pc_branch_adder branch_adder (
        .base          (base_out_e),
        .immediate     (imm_ext_e),
        .branch_target (branch_target_e)
    );

    // V2: compares the forwarded register operands directly (not the ALU flags)
    branch_comparator branch_comp (
        .rs1_data     (rs1_fwd_e),
        .rs2_data     (rs2_fwd_e),
        .funct3       (funct3_e),
        .branch_taken (branch_taken_e)
    );

    assign pc_src_sel_e = jump_e | (branch_e & branch_taken_e);

    mux_pc_src u_pc_src_mux (
        .pc_plus_4  (pc_plus_4_f),
        .pc_branch  (branch_target_e),
        .pc_src_sel (pc_src_sel_e),
        .pc_next    (pc_next)
    );

    // ------------------------------------------------------------
    // MBOX issue. A MUL uses the FORWARDED operands. Its normal-path register
    // write is masked below: the value is written later by MBOX through wb_arbiter.
    // ------------------------------------------------------------
    mbox_unit u_mbox (
        .clk       (clk),
        .reset     (reset),
        .rs1       (rs1_fwd_e),
        .rs2       (rs2_fwd_e),
        .funct3    (funct3_e[1:0]),
        .valid_in  (is_mul_e),
        .rd_in     (rd_e),
        .wb_valid  (mb_wb_valid),
        .wb_rd     (mb_wb_rd),
        .wb_result (mb_wb_result),
        .s2_valid  (mb_s2_valid),
        .s2_rd     (mb_s2_rd),
        .s3_valid  (mb_s3_valid),
        .s3_rd     (mb_s3_rd)
    );

    ex_mem_reg u_ex_mem_reg (
        .clk          (clk),
        .reset        (reset),
        .reg_write_e  (reg_write_enable_e & ~is_mul_e),
        .result_src_e (result_src_e),
        .mem_write_e  (mem_write_enable_e),
        .mem_read_e   (mem_read_enable_e),
        .funct3_e     (funct3_e),
        .alu_result_e (alu_result_e),
        .write_data_e (rs2_fwd_e),
        .pc_plus4_e   (pc_plus_4_e),
        .rd_e         (rd_e),
        .reg_write_m  (reg_write_m),
        .result_src_m (result_src_m),
        .mem_write_m  (mem_write_m),
        .mem_read_m   (mem_read_m),
        .funct3_m     (funct3_m),
        .alu_result_m (alu_result_m),
        .write_data_m (write_data_m),
        .pc_plus4_m   (pc_plus_4_m),
        .rd_m         (rd_m)
    );

    // ============================================================
    // MEM stage
    // ============================================================
    // V2: one lsu instance, two independent halves.
    //   request side (MEM): store alignment + byte enables, address, enables, error flags
    //   load side    (WB) : byte/half select + sign/zero extend of the raw word.
    // The raw dmem_rdata is registered in mem_wb_reg (read_data_m is NOT formatted any
    // more), so the load side takes its inputs from the _w signals. This is where the
    // extend has to live once data_memory becomes a synchronous SRAM.
    lsu #(
        .WORD_ADDR_WIDTH(DMEM_ADDR_BITS)
    ) lsu_inst (
        // request side, MEM stage
        .mem_read_i       (mem_read_m),
        .mem_write_i      (mem_write_m),
        .funct3_i         (funct3_m),
        .effective_addr_i (alu_result_m),
        .store_data_i     (write_data_m),

        .dmem_en_o        (dmem_en),
        .dmem_we_o        (dmem_we),
        .dmem_addr_o      (dmem_addr),
        .dmem_be_o        (dmem_be),
        .dmem_wdata_o     (dmem_wdata),

        .misaligned_o     (misaligned),
        .illegal_access_o (illegal_access),

        // load side, WB stage
        .load_word_i      (read_data_w),
        .load_funct3_i    (funct3_w),
        .load_offset_i    (alu_result_w[1:0]),

        .load_data_o      (load_data_w)
    );

    // raw word straight from the external data memory
    assign read_data_m = dmem_rdata;

    mem_wb_reg u_mem_wb_reg (
        .clk          (clk),
        .reset        (reset),
        .reg_write_m  (reg_write_m),
        .result_src_m (result_src_m),
        .funct3_m     (funct3_m),
        .alu_result_m (alu_result_m),
        .read_data_m  (read_data_m),
        .pc_plus4_m   (pc_plus_4_m),
        .rd_m         (rd_m),
        .reg_write_w  (reg_write_wn),
        .result_src_w (result_src_w),
        .funct3_w     (funct3_w),
        .alu_result_w (alu_result_w),
        .read_data_w  (read_data_w),
        .pc_plus4_w   (pc_plus_4_w),
        .rd_w         (rd_wn)
    );

    // ============================================================
    // WB stage
    // ============================================================
    mux_write_data_src write_back_mux (
        .alu_result       (alu_result_w),
        .memory_read_data (load_data_w),                         // V2: was read_data_w (raw)
        .pc_plus_4        (pc_plus_4_w),
        .result_src       (result_src_w),
        .write_back_data  (write_back_data_wn)
    );

    // single register-file write port: MBOX result has priority over the normal path
    wb_arbiter u_wb_arbiter (
        .reg_write_n (reg_write_wn),
        .rd_n        (rd_wn),
        .data_n      (write_back_data_wn),
        .mb_valid    (mb_wb_valid),
        .mb_rd       (mb_wb_rd),
        .mb_data     (mb_wb_result),
        .reg_write   (reg_write_w),
        .rd          (rd_w),
        .data        (write_back_data_w),
        .conflict    (wb_conflict)
    );

endmodule