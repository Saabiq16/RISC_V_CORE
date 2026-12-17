`timescale 1ns / 1ps

// This core has MBOX. Define NO_MBOX to build against a core without it.
`ifndef NO_MBOX
  `ifndef HAS_MBOX
    `define HAS_MBOX
  `endif
`endif

module tb_riscv_perf;

    localparam integer MAX_CYCLES    = 30000;
    localparam real    CLK_PERIOD_NS = 10.0;
    localparam [4:0]   MARK_REG      = 5'd31;
    localparam [31:0]  MARK_VAL      = 32'd123;
    localparam integer PIPE_FILL     = 3;

    localparam [6:0] OP_R     = 7'b0110011,
                     OP_I     = 7'b0010011,
                     OP_LD    = 7'b0000011,
                     OP_ST    = 7'b0100011,
                     OP_BR    = 7'b1100011,
                     OP_JAL   = 7'b1101111,
                     OP_JALR  = 7'b1100111,
                     OP_LUI   = 7'b0110111,
                     OP_AUIPC = 7'b0010111;

    logic clk;
    logic reset;

    riscv_pipeline dut (
        .clk   (clk),
        .reset (reset)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

`ifdef HAS_MBOX
    `define LU_STALL dut.core.hz_stall_f
    `define MB_STALL dut.core.mb_stall
    `define IS_MUL_E dut.core.is_mul_e
`else
    `define LU_STALL dut.core.pc_stall
    `define MB_STALL 1'b0
    `define IS_MUL_E 1'b0
`endif

    function automatic logic uses_rs1(input logic [6:0] op);
        uses_rs1 = (op == OP_R) || (op == OP_I) ||
                   (op == OP_LD) || (op == OP_ST) ||
                   (op == OP_BR) || (op == OP_JALR);
    endfunction

    function automatic logic uses_rs2(input logic [6:0] op);
        uses_rs2 = (op == OP_R) || (op == OP_ST) || (op == OP_BR);
    endfunction

    logic started;

    always @(posedge clk)
        started <= reset ? 1'b0 : 1'b1;

    integer cycle_count;
    integer execution_cycles;
    logic elapsed_done;

    integer cyc;
    logic finished;
    logic ev_done;
    logic marker_retired;
    integer drain_cycles;

    integer normal_retired;
    integer mbox_retired;
    integer retired;

    integer stall_total;
    integer stall_lu_only;
    integer stall_mb_only;
    integer stall_both;

    integer lu_stall_cycles;
    integer lu_true_cycles;
    integer lu_spurious_cycles;

    integer mb_stall_cycles;
    integer mb_raw;
    integer mb_waw;
    integer mb_struct;

    integer redirect_events;
    integer taken_branches;
    integer jumps;
    integer if_id_flush_cycles;
    integer id_ex_flush_cycles;
    integer branches_exec;

    integer fa_mem;
    integer fa_wb;
    integer fb_mem;
    integer fb_wb;
    integer fwd_instrs;
    integer fwd_operands;

    integer mix_alu;
    integer mix_load;
    integer mix_store;
    integer mix_branch;
    integer mix_jump;
    integer mix_mul;
    integer mix_other;
    integer mix_total;

    integer mb_issued;
    integer mb_completed;
    integer mb_busy_cycles;
    integer mb_conflicts;

    integer issue_ts [0:15];
    integer fifo_wr;
    integer fifo_rd;

    integer lat_sum;
    integer lat_min;
    integer lat_max;
    integer lat_n;

    integer last_issue_ts;
    integer ii_sum;
    integer ii_min;
    integer ii_n;

    logic [6:0] op_e;

    logic marker_e;
    logic ev_active;
    logic ev_pre;
    logic valid_e;
    logic any_fwd;
    logic lu_true;

    logic ls;
    logic ms;
    logic u1;
    logic u2;
    logic busy_now;

    integer lat;

    integer pass_count;
    integer fail_count;

    task automatic clear_counters;
        begin
            cyc                  = 0;
            finished             = 0;
            ev_done              = 0;
            marker_retired       = 0;
            drain_cycles         = 0;

            normal_retired       = 0;
            mbox_retired         = 0;
            retired              = 0;

            stall_total          = 0;
            stall_lu_only        = 0;
            stall_mb_only        = 0;
            stall_both           = 0;

            lu_stall_cycles      = 0;
            lu_true_cycles       = 0;
            lu_spurious_cycles   = 0;

            mb_stall_cycles      = 0;
            mb_raw               = 0;
            mb_waw               = 0;
            mb_struct            = 0;

            redirect_events      = 0;
            taken_branches       = 0;
            jumps                = 0;
            if_id_flush_cycles   = 0;
            id_ex_flush_cycles   = 0;
            branches_exec        = 0;

            fa_mem               = 0;
            fa_wb                = 0;
            fb_mem               = 0;
            fb_wb                = 0;
            fwd_instrs           = 0;
            fwd_operands         = 0;

            mix_alu              = 0;
            mix_load             = 0;
            mix_store            = 0;
            mix_branch           = 0;
            mix_jump             = 0;
            mix_mul              = 0;
            mix_other            = 0;
            mix_total            = 0;

            mb_issued            = 0;
            mb_completed         = 0;
            mb_busy_cycles       = 0;
            mb_conflicts         = 0;

            fifo_wr              = 0;
            fifo_rd              = 0;

            lat_sum              = 0;
            lat_min              = 32'h7fffffff;
            lat_max              = 0;
            lat_n                = 0;

            last_issue_ts        = -1;
            ii_sum               = 0;
            ii_min               = 32'h7fffffff;
            ii_n                 = 0;

            op_e                 = 7'd0;
        end
    endtask

    initial begin
        clear_counters();

        cycle_count      = 0;
        execution_cycles = 0;
        elapsed_done     = 0;

        pass_count       = 0;
        fail_count       = 0;
    end

    always @(posedge clk) begin
        if (reset)
            cycle_count <= 0;
        else
            cycle_count <= cycle_count + 1;
    end

    always @(negedge clk) begin
        if (!reset && !elapsed_done &&
            dut.core.reg_file.registers[31] === MARK_VAL) begin

            execution_cycles = cycle_count;
            elapsed_done = 1'b1;
        end
    end

    always @(negedge clk) begin
        if (reset) begin
            clear_counters();
        end
        else if (started && !finished) begin

            cyc = cyc + 1;

            if (marker_retired)
                drain_cycles = drain_cycles + 1;

            valid_e = dut.core.perf_valid_e;

            marker_e =
                valid_e &&
                dut.core.reg_write_enable_e &&
                (dut.core.rd_e == MARK_REG) &&
                (dut.core.alu_result_e == MARK_VAL) &&
                !`IS_MUL_E;

            ev_active = !ev_done;
            ev_pre    = ev_active && !marker_e;

            // --------------------------------------------------------
            // Retirement
            // --------------------------------------------------------
            if (!marker_retired && dut.core.perf_valid_w) begin
                normal_retired = normal_retired + 1;

                if (dut.core.reg_write_w &&
                    dut.core.rd_w == MARK_REG &&
                    dut.core.write_back_data_w == MARK_VAL)
                    marker_retired = 1'b1;
            end

`ifdef HAS_MBOX
            // --------------------------------------------------------
            // MBOX completion and latency
            // --------------------------------------------------------
            if (dut.core.mb_wb_valid && mb_completed < mb_issued) begin
                mb_completed = mb_completed + 1;
                mbox_retired = mbox_retired + 1;

                lat = cyc - issue_ts[fifo_rd % 16];
                fifo_rd = fifo_rd + 1;

                lat_sum = lat_sum + lat;
                lat_n   = lat_n + 1;

                if (lat < lat_min)
                    lat_min = lat;

                if (lat > lat_max)
                    lat_max = lat;
            end

            if (dut.core.wb_conflict)
                mb_conflicts = mb_conflicts + 1;

            busy_now =
                dut.core.is_mul_e ||
                (|dut.core.u_mbox.pend_valid) ||
                dut.core.mb_wb_valid;

            if (busy_now)
                mb_busy_cycles = mb_busy_cycles + 1;

            // MBOX issue
            if (ev_active && dut.core.is_mul_e && valid_e) begin
                issue_ts[fifo_wr % 16] = cyc;
                fifo_wr = fifo_wr + 1;
                mb_issued = mb_issued + 1;

                if (last_issue_ts >= 0) begin
                    ii_sum = ii_sum + (cyc - last_issue_ts);
                    ii_n = ii_n + 1;

                    if ((cyc - last_issue_ts) < ii_min)
                        ii_min = cyc - last_issue_ts;
                end

                last_issue_ts = cyc;
            end
`endif

            // --------------------------------------------------------
            // Stalls and flushes
            // --------------------------------------------------------
            if (ev_pre) begin
                ls = `LU_STALL;
                ms = `MB_STALL;

                u1 = uses_rs1(dut.core.opcode_d);
                u2 = uses_rs2(dut.core.opcode_d);

                if (ls || ms)
                    stall_total = stall_total + 1;

                if (ls && !ms)
                    stall_lu_only = stall_lu_only + 1;

                if (!ls && ms)
                    stall_mb_only = stall_mb_only + 1;

                if (ls && ms)
                    stall_both = stall_both + 1;

                if (ls) begin
                    lu_stall_cycles = lu_stall_cycles + 1;

                    lu_true =
                        dut.core.mem_read_enable_e &&
                        (dut.core.rd_e != 5'd0) &&
                        ((u1 && dut.core.rd_e == dut.core.rs1_d) ||
                         (u2 && dut.core.rd_e == dut.core.rs2_d));

                    if (lu_true)
                        lu_true_cycles = lu_true_cycles + 1;
                    else
                        lu_spurious_cycles = lu_spurious_cycles + 1;
                end

`ifdef HAS_MBOX
                if (ms) begin
                    mb_stall_cycles = mb_stall_cycles + 1;

                    if (dut.core.mb_hz_unit.raw)
                        mb_raw = mb_raw + 1;

                    if (dut.core.mb_hz_unit.waw)
                        mb_waw = mb_waw + 1;

                    if (dut.core.mb_hz_unit.structural)
                        mb_struct = mb_struct + 1;
                end
`endif

                if (dut.core.if_id_flush)
                    if_id_flush_cycles = if_id_flush_cycles + 1;

                if (dut.core.id_ex_flush)
                    id_ex_flush_cycles = id_ex_flush_cycles + 1;
            end

            // --------------------------------------------------------
            // Instruction events in EX
            // --------------------------------------------------------
            if (ev_active && valid_e) begin
                mix_total = mix_total + 1;

`ifdef HAS_MBOX
                if (`IS_MUL_E)
                    mix_mul = mix_mul + 1;
                else
`endif
                if (op_e == OP_R || op_e == OP_I ||
                    op_e == OP_LUI || op_e == OP_AUIPC)
                    mix_alu = mix_alu + 1;
                else if (op_e == OP_LD)
                    mix_load = mix_load + 1;
                else if (op_e == OP_ST)
                    mix_store = mix_store + 1;
                else if (op_e == OP_BR)
                    mix_branch = mix_branch + 1;
                else if (op_e == OP_JAL || op_e == OP_JALR)
                    mix_jump = mix_jump + 1;
                else
                    mix_other = mix_other + 1;

                if (dut.core.branch_e)
                    branches_exec = branches_exec + 1;

                if (dut.core.branch_e && dut.core.branch_taken_e)
                    taken_branches = taken_branches + 1;

                if (dut.core.jump_e)
                    jumps = jumps + 1;

                if (dut.core.pc_src_sel_e)
                    redirect_events = redirect_events + 1;

                // Forwarding: count only operands actually read.
                u1 = uses_rs1(op_e);
                u2 = uses_rs2(op_e);
                any_fwd = 1'b0;

                if (u1 && dut.core.forward_a_e == 2'b10) begin
                    fa_mem = fa_mem + 1;
                    any_fwd = 1'b1;
                end

                if (u1 && dut.core.forward_a_e == 2'b01) begin
                    fa_wb = fa_wb + 1;
                    any_fwd = 1'b1;
                end

                if (u2 && dut.core.forward_b_e == 2'b10) begin
                    fb_mem = fb_mem + 1;
                    any_fwd = 1'b1;
                end

                if (u2 && dut.core.forward_b_e == 2'b01) begin
                    fb_wb = fb_wb + 1;
                    any_fwd = 1'b1;
                end

                if (any_fwd)
                    fwd_instrs = fwd_instrs + 1;
            end

            if (marker_e)
                ev_done = 1'b1;

            op_e = dut.core.id_ex_flush ? 7'd0 : dut.core.opcode_d;

            if (marker_retired && (mb_completed >= mb_issued))
                finished = 1'b1;
        end
    end

    // ------------------------------------------------------------
    // Register PASS/FAIL checker
    // ------------------------------------------------------------
    task automatic check_register(
        input integer n,
        input logic [31:0] exp_v
    );
        logic [31:0] obs;
        begin
            obs = dut.core.reg_file.registers[n];

            if (obs === exp_v) begin
                $display("PASS: x%0d = 0x%08h (%0d)",
                         n, obs, $signed(obs));
                pass_count = pass_count + 1;
            end
            else begin
                $display("FAIL: x%0d = 0x%08h; expected 0x%08h",
                         n, obs, exp_v);
                fail_count = fail_count + 1;
            end
        end
    endtask

    real cpi;
    real ipc;
    real t_us;
    real mips;
    real pct;

    integer expected_cycles;
    integer vfail;

    function automatic real pc(input integer a, input integer b);
        pc = (b == 0) ? 0.0 : (100.0 * a) / b;
    endfunction

    task automatic print_report;
        begin
            retired = normal_retired + mbox_retired;

            cpi = (retired == 0) ? 0.0 : (1.0 * cyc) / retired;
            ipc = (cyc == 0) ? 0.0 : (1.0 * retired) / cyc;
            t_us = cyc * CLK_PERIOD_NS / 1000.0;
            mips = (t_us == 0.0) ? 0.0 : retired / t_us;

            $display("");
            $display("==============================================================");
            $display(" PIPELINE PERFORMANCE REPORT");
            $display(" Core      : RV32IM (MBOX)");
            $display(" Benchmark : FULL RV32IM instruction benchmark");
            $display(" Clock     : %0.1f ns (simulation clock, not a timing result)",
                     CLK_PERIOD_NS);
            $display("==============================================================");

            $display("");
            $display("[1] Execution cycles");
            $display("  Monitor cycles (marker retired)   : %0d", cyc);
            $display("  Elapsed cycles (posedge counter)  : %0d", execution_cycles);
            $display("  Execution time                    : %0.3f us", t_us);

            $display("");
            $display("[2] Retired instructions");
            $display("  Normal path                       : %0d", normal_retired);
            $display("  MBOX completions                  : %0d", mbox_retired);
            $display("  Total                             : %0d", retired);

            $display("");
            $display("[3] CPI / IPC / throughput");
            $display("  CPI                               : %0.4f", cpi);
            $display("  IPC                               : %0.4f", ipc);
            $display("  Throughput                        : %0.2f MIPS @ configured clock",
                     mips);

            $display("");
            $display("[4] Stall cycles");
            $display("  Total stall cycles (PC held)      : %0d (%0.2f%%)",
                     stall_total, pc(stall_total, cyc));
            $display("    load-use only                   : %0d", stall_lu_only);
            $display("    MBOX only                       : %0d", stall_mb_only);
            $display("    both asserted together          : %0d", stall_both);

            $display("  Load-use stall cycles             : %0d (genuine %0d, spurious %0d)",
                     lu_stall_cycles, lu_true_cycles, lu_spurious_cycles);

`ifdef HAS_MBOX
            $display("  MBOX stall cycles                 : %0d", mb_stall_cycles);
            $display("    cycles with RAW active          : %0d", mb_raw);
            $display("    cycles with WAW active          : %0d", mb_waw);
            $display("    cycles with structural active   : %0d", mb_struct);
`endif

            $display("");
            $display("[5] Flushes / control flow");
            $display("  Branches executed                 : %0d (%0.2f%%)",
                     branches_exec, pc(branches_exec, retired));
            $display("  Taken branches                    : %0d (%0.2f%%)",
                     taken_branches, pc(taken_branches, branches_exec));
            $display("  Jumps (jal/jalr)                  : %0d", jumps);
            $display("  Redirect events                   : %0d", redirect_events);
            $display("  IF/ID flush cycles                : %0d", if_id_flush_cycles);
            $display("  ID/EX bubble cycles               : %0d", id_ex_flush_cycles);
            $display("  Branch penalty estimate           : %0d cycles (%0.2f%%)",
                     2*redirect_events, pc(2*redirect_events, cyc));

            $display("");
            $display("[6] Forwarding");
            $display("  Operand A from MEM / WB           : %0d / %0d",
                     fa_mem, fa_wb);
            $display("  Operand B from MEM / WB           : %0d / %0d",
                     fb_mem, fb_wb);

            fwd_operands = fa_mem + fa_wb + fb_mem + fb_wb;

            $display("  Forwarded operands total          : %0d", fwd_operands);
            $display("  Instructions receiving forwarding : %0d (%0.2f%%)",
                     fwd_instrs, pc(fwd_instrs, retired));

`ifdef HAS_MBOX
            $display("");
            $display("[7] MBOX");
            $display("  Operations issued / completed     : %0d / %0d",
                     mb_issued, mb_completed);

            if (lat_n > 0)
                $display("  Latency issue -> result valid     : min %0d, max %0d, avg %0.3f cycles",
                         lat_min, lat_max, (1.0 * lat_sum) / lat_n);

            if (ii_n > 0)
                $display("  Initiation interval               : min %0d, avg %0.3f cycles",
                         ii_min, (1.0 * ii_sum) / ii_n);

            $display("  Busy cycles                       : %0d", mb_busy_cycles);
            $display("  Utilization                       : %0.2f%%",
                     pc(mb_busy_cycles, cyc));
            $display("  Wait cycles                       : %0d (%0.2f%%)",
                     mb_stall_cycles, pc(mb_stall_cycles, cyc));
            $display("  Write-port conflicts              : %0d", mb_conflicts);
`endif

            $display("");
            $display("[8] Instruction mix (%0d total)", mix_total);
            $display("  ALU / immediate / upper-imm       : %0d (%0.2f%%)",
                     mix_alu, pc(mix_alu, mix_total));
            $display("  Loads                             : %0d (%0.2f%%)",
                     mix_load, pc(mix_load, mix_total));
            $display("  Stores                            : %0d (%0.2f%%)",
                     mix_store, pc(mix_store, mix_total));
            $display("  Conditional branches              : %0d (%0.2f%%)",
                     mix_branch, pc(mix_branch, mix_total));
            $display("  Jumps                             : %0d (%0.2f%%)",
                     mix_jump, pc(mix_jump, mix_total));
            $display("  MUL-class RV32M                   : %0d (%0.2f%%)",
                     mix_mul, pc(mix_mul, mix_total));
            $display("  Other                             : %0d", mix_other);

            // --------------------------------------------------------
            // Counter self-validation
            // --------------------------------------------------------
            vfail = 0;

            expected_cycles =
                retired + PIPE_FILL + 2*redirect_events +
                stall_total + drain_cycles;

            $display("");
            $display("[V] Counter self-validation");

            if (expected_cycles == cyc)
                $display("  PASS cycle accounting: expected %0d, measured %0d",
                         expected_cycles, cyc);
            else begin
                $display("  FAIL cycle accounting: expected %0d, measured %0d",
                         expected_cycles, cyc);
                vfail = vfail + 1;
            end

            if (mix_total == retired)
                $display("  PASS instruction mix equals retired count (%0d)",
                         retired);
            else begin
                $display("  FAIL instruction mix %0d != retired %0d",
                         mix_total, retired);
                vfail = vfail + 1;
            end

            if (stall_total == stall_lu_only + stall_mb_only + stall_both)
                $display("  PASS stall categories add up");
            else begin
                $display("  FAIL stall categories do not add up");
                vfail = vfail + 1;
            end

`ifdef HAS_MBOX
            if (mb_issued == mb_completed && mix_mul == mb_issued)
                $display("  PASS every issued MUL completed exactly once (%0d)",
                         mb_issued);
            else begin
                $display("  FAIL MUL issued %0d, completed %0d, mix %0d",
                         mb_issued, mb_completed, mix_mul);
                vfail = vfail + 1;
            end

            if (mb_conflicts == 0)
                $display("  PASS no write-port conflict");
            else begin
                $display("  FAIL write-port conflicts: %0d", mb_conflicts);
                vfail = vfail + 1;
            end
`endif

            $display("==============================================================");

            $display("PERF_CSV,cycles=%0d,elapsed=%0d,instr=%0d,cpi=%0.4f,ipc=%0.4f,stall=%0d,lu_stall=%0d,mb_stall=%0d,redirect=%0d,fwd_ops=%0d,mbox_ops=%0d,mbox_busy=%0d",
                     cyc, execution_cycles, retired, cpi, ipc,
                     stall_total, lu_stall_cycles, mb_stall_cycles,
                     redirect_events, fwd_operands, mb_completed,
                     mb_busy_cycles);
        end
    endtask

    // ------------------------------------------------------------
    // Test sequence
    // ------------------------------------------------------------
    initial begin
        reset = 1'b1;
        repeat (3) @(negedge clk);
        reset = 1'b0;

        fork
            begin : wait_done
                wait (finished === 1'b1);
                wait (elapsed_done === 1'b1);
                #1;

                print_report();

                $display("");
                $display("Checking FULL RV32IM benchmark results:");

                check_register(5,  32'hFFFFFFEB); // MUL = -21
                check_register(6,  32'hFFFFFFFF); // MULH
                check_register(7,  32'hFFFFFFFF); // MULHSU
                check_register(8,  32'h00000006); // MULHU

                check_register(9,  32'h000000FF); // LBU: zero-extended byte 0xFF
                check_register(10, 32'hFFFFFFFE); // SH source value remains -2
                check_register(11, 32'hFFFFFFFE); // LH: sign-extended halfword 0xFFFE
                check_register(12, 32'h0000FFFE); // LHU: zero-extended halfword 0xFFFE

                check_register(13, 32'h00000000); // loop counter
                check_register(14, 32'h000042C0); // accumulator = 17088 after two updates per iteration
                check_register(15, 32'h00000041); // final x15 = 65

                check_register(31, 32'h0000007B); // completion marker

                $display("");
                $display("Passed checks : %0d", pass_count);
                $display("Failed checks : %0d", fail_count);
                $display("Counter validation failures : %0d", vfail);

                if (fail_count == 0 && vfail == 0)
                    $display("RESULT: ALL CHECKS PASSED");
                else
                    $display("RESULT: CHECK FAILURES - see above");

                $finish;
            end

            begin : watchdog
                repeat (MAX_CYCLES) @(posedge clk);
                #1;

                $display("ERROR: benchmark timed out (marker not retired). PC = 0x%08h, cycles = %0d",
                         dut.core.pc_current_f, cycle_count);

                $finish;
            end
        join_any

        disable fork;
    end

endmodule
