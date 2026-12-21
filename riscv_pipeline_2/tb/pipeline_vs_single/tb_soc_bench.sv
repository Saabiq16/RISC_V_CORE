`timescale 1ns/1ps

// C2c: runs ONE benchmark image on riscv_soc. Both macros are filled through
// the load pins, nothing is written into the macro arrays directly.
//
// The image is one hex file (+HEX=<file>): code at word 0, data at word 0x1000
// (the benchmarks are linked with code at byte 0 and data at byte 0x4000).
//   phase 1 (load_sel = 0): the code words go into the instruction macro
//   phase 2 (load_sel = 1): all 512 data macro words are written. Words that
//     the image has take its value, every other word is written as 0. The
//     single-cycle reference clears its data memory too, so a benchmark that
//     reads a cell before writing it sees the same thing on both.
// load_en stays 1 from the first code word to the last data word.
// The external reset is released together with the start of the load, so only
// the loader logic holds the core.
//
// A run ends at the store to 0x2000_0000 (123456789 = pass), seen in the EX
// stage. Cycle count = clock edges from the first edge with the core out of
// reset until the halt store has finished WB, the same definition as
// tb_bench_pipeline.sv in the benchmark pack (that one watches the store in
// MEM and adds the WB cycle; here the store is seen in EX, so MEM and WB are
// added: +2). A store never stalls after EX, so the two counts are equal.
//
// Checks:
//   1. instruction macro = code image, words after it untouched (X)
//   2. data macro = data image, zero everywhere else
//   3. the core sits at PC 0 and does no data access while loading, for
//      exactly (words sent + 1) cycles
//   4. the benchmark finishes with the pass value (+MAXCYC=<n> sets the limit)
//   5. optional: +EXPECT=<cycles> compares the cycle count
// Negative controls: +BADLOAD=1 data addresses shifted by one word,
//   +BADLOAD=2 data phase driven with load_sel = 0 (wrong macro),
//   +BADLOAD=3 no zero fill (only the image data words are written).
module tb_soc_bench;

    localparam logic [31:0] HALT_ADDR = 32'h2000_0000;
    localparam logic [31:0] PASS_VAL  = 32'd123456789;
    localparam int          DATA_BASE = 32'h1000;     // word index of byte address 0x4000
    localparam int          IMG_WORDS = 16384;        // size of the hex image array

    logic        clk = 0;
    always #5 clk = ~clk;

    logic        rst;
    logic        load_en, load_sel;
    logic [8:0]  load_addr;
    logic [31:0] load_data;

    riscv_soc dut (
        .clk       (clk),
        .reset     (rst),
        .load_en   (load_en),
        .load_sel  (load_sel),
        .load_addr (load_addr),
        .load_data (load_data),
        .rb_en     (1'b0),
        .rb_data   ()
    );

    defparam dut.instruction_memory_inst.u_sram.VERBOSE = 0;   // no per-access prints
    defparam dut.data_mem.u_sram.VERBOSE = 0;

    // ------------------------------------------------------------
    // Image and loader
    // ------------------------------------------------------------
    string       hex_path;
    int          bad_mode, maxcyc, expect_cyc;
    logic [31:0] img [0:IMG_WORDS-1];
    int          n_code, n_data;
    int          n_sent;
    int          hold_cycles, hold_fail;
    int          imem_pass, imem_fail, dmem_pass, dmem_fail;

    function automatic logic [31:0] data_word(input int i);
        // what macro word i of the data macro must hold after loading
        if (i < n_data && !$isunknown(img[DATA_BASE + i])) return img[DATA_BASE + i];
        return 32'h0000_0000;
    endfunction

    initial begin
        if (!$value$plusargs("HEX=%s", hex_path))       hex_path = "instructions.hex";
        if (!$value$plusargs("BADLOAD=%d", bad_mode))   bad_mode = 0;
        if (!$value$plusargs("MAXCYC=%d", maxcyc))      maxcyc = 200000;
        if (!$value$plusargs("EXPECT=%d", expect_cyc))  expect_cyc = -1;
        $readmemh(hex_path, img);
        n_code = 0;
        for (int i = DATA_BASE - 1; i >= 0; i--)
            if (n_code == 0 && !$isunknown(img[i])) n_code = i + 1;
        n_data = 0;
        for (int i = IMG_WORDS - 1; i >= DATA_BASE; i--)
            if (n_data == 0 && !$isunknown(img[i])) n_data = i - DATA_BASE + 1;
    end

    task automatic drive_word(input logic sel, input int addr, input logic [31:0] data);
        load_en   = 1'b1;
        load_sel  = sel;
        load_addr = 9'(addr);
        load_data = data;
        n_sent++;
        @(negedge clk);
    endtask

    task automatic load_all();
        n_sent = 0;
        // phase 1: code into the instruction macro
        for (int i = 0; i < n_code; i++)
            drive_word(1'b0, i, img[i]);
        // phase 2: data macro
        for (int i = 0; i < ((bad_mode == 3) ? n_data : 512); i++)
            drive_word((bad_mode == 2) ? 1'b0 : 1'b1,
                       (bad_mode == 1) ? (i + 1) : i,
                       data_word(i));
        load_en   = 1'b0;
        load_sel  = 1'b0;
        load_addr = 9'd0;
        load_data = 32'd0;
    endtask

    task automatic check_loaded();
        for (int i = 0; i < 512; i++) begin
            if (dut.instruction_memory_inst.u_sram.mem[i] === ((i < n_code) ? img[i] : 32'hxxxxxxxx)) begin
                imem_pass++;
            end else begin
                imem_fail++;
                if (imem_fail <= 6)
                    $display("[FAIL] imem[%0d]  expected=%08h  macro=%08h", i,
                             (i < n_code) ? img[i] : 32'hxxxxxxxx,
                             dut.instruction_memory_inst.u_sram.mem[i]);
            end
            if (dut.data_mem.u_sram.mem[i] === data_word(i)) begin
                dmem_pass++;
            end else begin
                dmem_fail++;
                if (dmem_fail <= 6)
                    $display("[FAIL] dmem[%0d]  expected=%08h  macro=%08h", i,
                             data_word(i), dut.data_mem.u_sram.mem[i]);
            end
        end
    endtask

    // Check 3: held at PC 0 with no data access while loading.
    // Sampled at posedge: flops still show the cycle that just ended.
    always @(posedge clk) begin
        if (dut.load_en === 1'b1 || dut.load_en_q === 1'b1) begin
            hold_cycles++;
            if (dut.core.pc_current_f !== 32'd0 || dut.dmem_en !== 1'b0) begin
                hold_fail++;
                if (hold_fail <= 6)
                    $display("[FAIL] core not held: time=%0t pc=%08h dmem_en=%b",
                             $time, dut.core.pc_current_f, dut.dmem_en);
            end
        end
    end

    // ------------------------------------------------------------
    // Run monitor: cycle count and halt store (seen in EX)
    // ------------------------------------------------------------
    int  cycles   = 0;
    bit  ended    = 0;
    bit  timed_out = 0;
    bit  bench_pass = 0;

    always @(posedge clk) begin
        if (dut.core_reset === 1'b0 && !ended) begin
            cycles++;
            if (dut.core.mem_write_enable_e && dut.core.alu_result_e === HALT_ADDR) begin
                ended      = 1;
                bench_pass = (dut.core.rs2_fwd_e === PASS_VAL);
            end else if (cycles >= maxcyc) begin
                ended      = 1;
                timed_out  = 1;
            end
        end
    end

    // ------------------------------------------------------------
    // Main sequence
    // ------------------------------------------------------------
    initial begin
        rst         = 1;
        load_en     = 0;
        load_sel    = 0;
        load_addr   = 0;
        load_data   = 0;
        hold_cycles = 0;
        hold_fail   = 0;
        imem_pass   = 0;  imem_fail = 0;
        dmem_pass   = 0;  dmem_fail = 0;

        @(negedge clk);
        @(negedge clk);

        if (n_code == 0 || n_code > 512 || n_data > 512) begin
            $display("[FAIL] image has %0d code words and %0d data words (hex file loaded? each macro holds 512)",
                     n_code, n_data);
            $display("RESULT FAIL");
            $finish;
        end
        if (n_data == 0)
            $display("[WARN] no data words found at word index 0x%0h (is the data linked at byte 0x4000?)", DATA_BASE);

        // external reset released together with the start of the load
        rst = 0;
        load_all();
        repeat (2) @(negedge clk);
        check_loaded();

        wait (ended);
        #20;

        if (hold_cycles != n_sent + 1) begin
            hold_fail++;
            $display("[FAIL] core held %0d cycles, expected %0d (words sent + 1)",
                     hold_cycles, n_sent + 1);
        end

        $display("\n--- Loader ---");
        $display("code words=%0d  data words=%0d (zero fill to 512)  words sent=%0d  core held %0d cycles",
                 n_code, n_data, n_sent, hold_cycles);
        $display("imem contents: PASS %0d, FAIL %0d   dmem contents: PASS %0d, FAIL %0d   core hold: FAIL %0d",
                 imem_pass, imem_fail, dmem_pass, dmem_fail, hold_fail);

        $display("\n--- Benchmark ---");
        if (timed_out) begin
            $display("BENCH TIMEOUT cycles=%0d pc=%08h", cycles, dut.core.pc_current_f);
        end else begin
            $display("BENCH %s cycles=%0d", bench_pass ? "PASS" : "FAIL", cycles + 2);
        end
        if (expect_cyc >= 0)
            $display("expected cycles=%0d  %s", expect_cyc, ((cycles + 2) == expect_cyc) ? "SAME" : "DIFFERENT");

        if (imem_fail == 0 && dmem_fail == 0 && hold_fail == 0 && bench_pass && !timed_out)
            $display("\nRESULT PASS");
        else
            $display("\nRESULT FAIL");
        $finish;
    end

endmodule
