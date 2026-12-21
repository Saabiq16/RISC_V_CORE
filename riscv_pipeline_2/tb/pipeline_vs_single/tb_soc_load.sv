`timescale 1ns/1ps
`include "../includes/riscv_defines.svh"

// C2b: the same differential test as tb_soc_vs_single, but the program gets
// into the instruction macro through the load pins of riscv_soc (no backdoor
// write into the macro array). Extra checks on the loader:
//   1. macro contents equal the program after loading, words after it untouched
//   2. while load_en or load_en_q is high, the core sits at PC 0 and does no
//      data access, and that lasts exactly (words loaded + 1) cycles
//   3. the external reset is released together with the start of the load, so
//      only the loader logic holds the core: it must start by itself, after
//      the last word, with the right first instruction
//   4. final registers and data memory match the single-cycle core
// Plusarg +BADLOAD=1 shifts every load address by one word, +BADLOAD=2 drops
// the last word. Both are negative controls and must FAIL.
// Differential test: the frozen single-cycle core is the golden model.
// Both cores run the SAME instructions.hex, then final x1..x31 and all of
// data memory are compared. No hand-computed expected values.
//
// Padded programs (pad_nops.py) while hazard handling is incomplete.
// Once forwarding / stall / flush all exist, run the UNPADDED program.

module tb_soc_load;

    localparam int NUM_CYCLES  = 1000;   // programs end in a self-loop, extra cycles are harmless
    localparam bit VERBOSE_FWD = 0;      // 1 = print every forwarding event, 0 = counters only

    logic clk;
    logic rst;

    int pass_count = 0;
    int fail_count = 0;

    riscv_single_cycle dut_sc (
        .clk   (clk),
        .reset (rst)
    );

    // loader pins
    logic        load_en;
    logic        load_sel;
    logic [8:0]  load_addr;
    logic [31:0] load_data;

    riscv_soc dut_pl (
        .clk       (clk),
        .reset     (rst),
        .load_en   (load_en),
        .load_sel  (load_sel),
        .load_addr (load_addr),
        .load_data (load_data),
        .rb_en     (1'b0),
        .rb_data   ()
    );

    // ------------------------------------------------------------
    // Program image and loader. The macros start empty (X).
    // prog[] holds the hex file. The loader drives the pins one word per
    // clock cycle. n_words = index of the last known word + 1.
    // ------------------------------------------------------------
    string       hex_path;
    int          bad_mode;
    logic [31:0] prog [0:511];
    int          n_words;        // words in the program image
    int          n_sent;         // words actually driven onto the pins
    int          hold_cycles;    // cycles with load_en or load_en_q high
    int          hold_fail;
    int          load_pass, load_fail;

    defparam dut_pl.instruction_memory_inst.u_sram.VERBOSE = 0;   // no per-access prints
    defparam dut_pl.data_mem.u_sram.VERBOSE = 0;

    initial begin
        if (!$value$plusargs("HEX=%s", hex_path)) hex_path = "instructions.hex";
        if (!$value$plusargs("BADLOAD=%d", bad_mode)) bad_mode = 0;
        $readmemh(hex_path, prog);
        n_words = 0;
        for (int i = 511; i >= 0; i--)
            if (n_words == 0 && !$isunknown(prog[i])) n_words = i + 1;
    end

    // One word per cycle: pins change at a falling edge, the macro samples
    // them at the next rising edge.
    task automatic load_program();
        n_sent = 0;
        // bad_mode 2 (negative control) leaves out the last word
        for (int i = 0; i < ((bad_mode == 2) ? n_words - 1 : n_words); i++) begin
            load_en   = 1'b1;
            load_addr = (bad_mode == 1) ? 9'(i + 1) : 9'(i);   // negative control
            load_data = prog[i];
            n_sent++;
            @(negedge clk);
        end
        load_en   = 1'b0;
        load_addr = 9'd0;
        load_data = 32'd0;
    endtask

    // Check 1: the macro array holds the program, and nothing else.
    task automatic check_loaded();
        for (int i = 0; i < 512; i++) begin
            if (dut_pl.instruction_memory_inst.u_sram.mem[i] === ((i < n_words) ? prog[i] : 32'hxxxxxxxx)) begin
                load_pass++;
            end else begin
                load_fail++;
                if (load_fail <= 8)
                    $display("[FAIL] imem[%0d]  expected=%08h  macro=%08h", i,
                             (i < n_words) ? prog[i] : 32'hxxxxxxxx,
                             dut_pl.instruction_memory_inst.u_sram.mem[i]);
            end
        end
    endtask

    // Check 2: while loading, the core is held at PC 0 and does no data access.
    // Sampled at posedge: flops still show the cycle that just ended.
    always @(posedge clk) begin
        if (dut_pl.load_en === 1'b1 || dut_pl.load_en_q === 1'b1) begin
            hold_cycles++;
            if (dut_pl.core.pc_current_f !== 32'd0 || dut_pl.dmem_en !== 1'b0) begin
                hold_fail++;
                if (hold_fail <= 8)
                    $display("[FAIL] core not held: time=%0t pc=%08h dmem_en=%b",
                             $time, dut_pl.core.pc_current_f, dut_pl.dmem_en);
            end
        end
    end

    // ------------------------------------------------------------
    // Forwarding usage counters and debug monitor.
    // A pass only proves the answers were right. These show which
    // forwarding paths the program actually exercised. A count of 0 in
    // every program means that path is untested.
    // Sampled at posedge clk, where the pipeline registers still hold the
    // values of the cycle that just ended. EX_PC is the PC carried by
    // id_ex_reg (pc_current_e).
    // ------------------------------------------------------------
    int c_a_mem, c_a_wb, c_b_mem, c_b_wb;
    int c_link, c_store, c_jalr_base, c_branch_cmp;
    int c_stall, c_flush;       // load-use stalls and branch/jump flushes

    always @(posedge clk) begin
        if (!dut_pl.core_reset) begin

            // A: MEM -> EX
            if (dut_pl.core.forward_a_e == 2'b10) begin
                c_a_mem++;
                if (VERBOSE_FWD)
                    $display("[FWD A: MEM] time=%0t EX_PC=%08h rs1=x%0d rd_m=x%0d",
                             $time, dut_pl.core.pc_current_e, dut_pl.core.rs1_e, dut_pl.core.rd_m);
            end

            // A: WB -> EX
            if (dut_pl.core.forward_a_e == 2'b01) begin
                c_a_wb++;
                if (VERBOSE_FWD)
                    $display("[FWD A: WB ] time=%0t EX_PC=%08h rs1=x%0d rd_w=x%0d",
                             $time, dut_pl.core.pc_current_e, dut_pl.core.rs1_e, dut_pl.core.rd_w);
            end

            // B: MEM -> EX
            if (dut_pl.core.forward_b_e == 2'b10) begin
                c_b_mem++;
                if (VERBOSE_FWD)
                    $display("[FWD B: MEM] time=%0t EX_PC=%08h rs2=x%0d rd_m=x%0d",
                             $time, dut_pl.core.pc_current_e, dut_pl.core.rs2_e, dut_pl.core.rd_m);
            end

            // B: WB -> EX
            if (dut_pl.core.forward_b_e == 2'b01) begin
                c_b_wb++;
                if (VERBOSE_FWD)
                    $display("[FWD B: WB ] time=%0t EX_PC=%08h rs2=x%0d rd_w=x%0d",
                             $time, dut_pl.core.pc_current_e, dut_pl.core.rs2_e, dut_pl.core.rd_w);
            end

            // jal/jalr link value forwarded out of MEM
            if ((dut_pl.core.forward_a_e == 2'b10 || dut_pl.core.forward_b_e == 2'b10) &&
                dut_pl.core.result_src_m == dut_pl.core.RESULT_SRC_PC4 &&
                dut_pl.core.reg_write_m) begin
                c_link++;
                if (VERBOSE_FWD)
                    $display("[FWD LINK] time=%0t EX_PC=%08h MEM_rd=x%0d A_sel=%b B_sel=%b",
                             $time, dut_pl.core.pc_current_e, dut_pl.core.rd_m,
                             dut_pl.core.forward_a_e, dut_pl.core.forward_b_e);
            end

            // store data taken from a forwarded rs2
            if (dut_pl.core.mem_write_enable_e && dut_pl.core.forward_b_e != 2'b00) begin
                c_store++;
                if (VERBOSE_FWD)
                    $display("[FWD STORE DATA] time=%0t EX_PC=%08h rs2=x%0d rd_m=x%0d rd_w=x%0d B_sel=%b",
                             $time, dut_pl.core.pc_current_e, dut_pl.core.rs2_e,
                             dut_pl.core.rd_m, dut_pl.core.rd_w, dut_pl.core.forward_b_e);
            end

            // jalr target built from a forwarded rs1
            if (dut_pl.core.jump_e && dut_pl.core.base_select_e && dut_pl.core.forward_a_e != 2'b00) begin
                c_jalr_base++;
                if (VERBOSE_FWD)
                    $display("[FWD JALR BASE] time=%0t EX_PC=%08h rs1=x%0d rd_m=x%0d rd_w=x%0d A_sel=%b",
                             $time, dut_pl.core.pc_current_e, dut_pl.core.rs1_e,
                             dut_pl.core.rd_m, dut_pl.core.rd_w, dut_pl.core.forward_a_e);
            end

            // branch compare using at least one forwarded operand
            if (dut_pl.core.branch_e &&
                (dut_pl.core.forward_a_e != 2'b00 || dut_pl.core.forward_b_e != 2'b00)) begin
                c_branch_cmp++;
                if (VERBOSE_FWD)
                    $display("[FWD BRANCH CMP] time=%0t EX_PC=%08h rs1=x%0d rs2=x%0d rd_m=x%0d rd_w=x%0d A_sel=%b B_sel=%b",
                             $time, dut_pl.core.pc_current_e, dut_pl.core.rs1_e, dut_pl.core.rs2_e,
                             dut_pl.core.rd_m, dut_pl.core.rd_w, dut_pl.core.forward_a_e, dut_pl.core.forward_b_e);
            end


            // hazard unit activity
            if (dut_pl.core.pc_stall) begin
                c_stall++;
                if (VERBOSE_FWD)
                    $display("[STALL] time=%0t ID_PC=%08h load in EX rd=x%0d",
                             $time, dut_pl.core.pc_current_d, dut_pl.core.rd_e);
            end
            if (dut_pl.core.if_id_flush) begin
                c_flush++;
                if (VERBOSE_FWD)
                    $display("[FLUSH] time=%0t EX_PC=%08h redirect to %08h",
                             $time, dut_pl.core.pc_current_e, dut_pl.core.branch_target_e);
            end

        end
    end

    initial clk = 0;
    always #5 clk = ~clk;

    initial begin
        rst       = 1;
        load_en   = 0;
        load_sel  = 0;          // C2c pin: this test loads the instruction macro only
        load_addr = 0;
        load_data = 0;
        hold_cycles = 0;
        hold_fail   = 0;
        load_pass   = 0;
        load_fail   = 0;

        c_a_mem      = 0;
        c_a_wb       = 0;
        c_b_mem      = 0;
        c_b_wb       = 0;
        c_link       = 0;
        c_store      = 0;
        c_jalr_base  = 0;
        c_branch_cmp = 0;
        c_stall      = 0;
        c_flush      = 0;

        @(negedge clk);
        @(negedge clk);
        // The external reset is released together with the start of the load.
        // From here only load_en / load_en_q hold the core, and the core has to
        // start by itself after the last word.
        rst = 0;
        load_program();
        repeat (2) @(negedge clk);
        check_loaded();

        repeat (NUM_CYCLES) @(negedge clk);
        #1;

        // guard: if the hex never loaded, both cores are all-X and === would
        // report a match. The golden core must have produced real values.
        begin
            int known;
            known = 0;
            for (int r = 1; r < 32; r++)
                if (!$isunknown(dut_sc.core.reg_file.registers[r])) known++;
            if (known == 0) begin
                fail_count++;
                $display("[FAIL] single-cycle core has no known register values (hex not loaded?)");
            end
        end

        // ---- registers (x0 skipped: its storage cell is never written) ----
        for (int r = 1; r < 32; r++) begin
            if (dut_pl.core.reg_file.registers[r] === dut_sc.core.reg_file.registers[r]) begin
                pass_count++;
            end else begin
                fail_count++;
                $display("[FAIL] x%0d  single=0x%08h  pipeline=0x%08h",
                         r, dut_sc.core.reg_file.registers[r], dut_pl.core.reg_file.registers[r]);
            end
        end

        // ---- data memory (word array, size taken from the design) ----
        for (int a = 0; a < $size(dut_sc.data_mem.memory); a++) begin
            if (dut_pl.data_mem.u_sram.mem[a] === dut_sc.data_mem.memory[a]) begin
                pass_count++;
            end else begin
                fail_count++;
                $display("[FAIL] mem[%0d]  single=0x%08h  pipeline=0x%08h",
                         a, dut_sc.data_mem.memory[a], dut_pl.data_mem.u_sram.mem[a]);
            end
        end

        // quick look at the registers so a pass is not a blind pass
        $display("\nsingle   : x1=%08h x2=%08h x3=%08h x4=%08h x6=%08h x10=%08h x20=%08h",
                 dut_sc.core.reg_file.registers[1], dut_sc.core.reg_file.registers[2],
                 dut_sc.core.reg_file.registers[3], dut_sc.core.reg_file.registers[4],
                 dut_sc.core.reg_file.registers[6], dut_sc.core.reg_file.registers[10],
                 dut_sc.core.reg_file.registers[20]);
        $display("pipeline : x1=%08h x2=%08h x3=%08h x4=%08h x6=%08h x10=%08h x20=%08h",
                 dut_pl.core.reg_file.registers[1], dut_pl.core.reg_file.registers[2],
                 dut_pl.core.reg_file.registers[3], dut_pl.core.reg_file.registers[4],
                 dut_pl.core.reg_file.registers[6], dut_pl.core.reg_file.registers[10],
                 dut_pl.core.reg_file.registers[20]);

        // forwarding summary (add these over all programs; 0 in every run = untested path)
        $display("\n--- Forwarding summary (this run) ---");
        $display("A from MEM=%0d  A from WB=%0d  B from MEM=%0d  B from WB=%0d",
                 c_a_mem, c_a_wb, c_b_mem, c_b_wb);
        $display("Link=%0d  Store data=%0d  JALR base=%0d  Branch compare=%0d",
                 c_link, c_store, c_jalr_base, c_branch_cmp);
        $display("Load-use stalls=%0d  Branch/jump flushes=%0d", c_stall, c_flush);
        $display("(the four A/B counts can be slightly high: the unit also fires on rs1/rs2 fields that");
        $display(" an instruction does not use, e.g. immediate bits. Link/Store/JALR/Branch are exact.)");

        // ---- loader checks ----
        if (hold_cycles != n_sent + 1) begin
            hold_fail++;
            $display("[FAIL] core held %0d cycles, expected %0d (words sent + 1)",
                     hold_cycles, n_sent + 1);
        end
        $display("\n--- Loader ---");
        $display("words in image=%0d  words sent=%0d  core held %0d cycles", n_words, n_sent, hold_cycles);
        $display("macro contents: PASS %0d, FAIL %0d   core hold: FAIL %0d", load_pass, load_fail, hold_fail);
        pass_count += load_pass;
        fail_count += load_fail + hold_fail;

        $display("\n--- Pipeline vs single-cycle ---");
        $display("PASS: %0d, FAIL: %0d", pass_count, fail_count);
        if (fail_count == 0) $display("ALL MATCH");
        else                 $display("MISMATCH");

        $finish;
    end

endmodule