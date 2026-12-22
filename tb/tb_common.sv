// -----------------------------------------------------------------------------
// tb_common.sv : self-checking testbench for the common blocks
//   1. pe_mac        (signed corner cases, hold/clear, ZERO_GATE equivalence)
//   2. tile_buf      (write/read, flat-vector mapping)
//   3. result_buf    (parallel capture, single write, priority)
//   4. accel_shell + whatever accel_engine is compiled in
//        random + corner matrices vs golden model, latency check,
//        writes/start ignored while busy, back-to-back runs, reset mid-run
//
// Run (iverilog):
//   iverilog -g2012 -o sim rtl/common/*.sv rtl/ref/accel_engine.sv tb/tb_common.sv
//   vvp sim
// Swap rtl/ref/accel_engine.sv for rtl/os/accel_engine.sv later; set EXP_LAT.
// -----------------------------------------------------------------------------
`timescale 1ns/1ps

module tb_common;

  localparam int N     = 4;
  localparam int DW    = 8;
  localparam int ACC_W = 32;
  localparam int DEPTH = N*N;
  localparam int AW    = $clog2(DEPTH);

  // expected start->done latency of the engine under test (edges after the
  // start edge until the sticky done is visible). Reference engine: 12.
  localparam int EXP_LAT = 12;

  logic clk = 0, rst_n = 0;
  always #5 clk = ~clk;

  int errors = 0;
  int checks = 0;

  task automatic check(input string name, input longint got, input longint exp);
    begin
      checks++;
      if (got !== exp) begin
        errors++;
        $display("FAIL [%0t] %s : got %0d, expected %0d", $time, name, got, exp);
      end
    end
  endtask

  // ===========================================================================
  // 1. pe_mac
  // ===========================================================================
  logic                      pe_clear, pe_en;
  logic signed [DW-1:0]      pe_a, pe_b;
  logic signed [ACC_W-1:0]   acc0, acc1;

  pe_mac #(.DATA_W(DW), .ACC_W(ACC_W), .ZERO_GATE(1'b0)) u_pe0
    (.clk(clk), .rst_n(rst_n), .clear(pe_clear), .en(pe_en), .a(pe_a), .b(pe_b), .acc(acc0));
  pe_mac #(.DATA_W(DW), .ACC_W(ACC_W), .ZERO_GATE(1'b1)) u_pe1
    (.clk(clk), .rst_n(rst_n), .clear(pe_clear), .en(pe_en), .a(pe_a), .b(pe_b), .acc(acc1));

  longint pe_model;

  task automatic pe_step(input logic clr, input logic en, input int a, input int b);
    begin
      @(negedge clk);
      pe_clear = clr; pe_en = en; pe_a = a[DW-1:0]; pe_b = b[DW-1:0];
      if (clr)      pe_model = 0;
      else if (en)  pe_model = pe_model + longint'(a) * longint'(b);
      @(posedge clk); #1;
      check("pe_mac acc (no gate)", acc0, pe_model);
      check("pe_mac acc (zero gate)", acc1, pe_model);
    end
  endtask

  task automatic test_pe;
    begin
      pe_clear = 0; pe_en = 0; pe_a = 0; pe_b = 0; pe_model = 0;
      pe_step(1, 0, 0, 0);
      // worst case: 4 x (-128 * -128) = 65536 (needs 18 signed bits)
      repeat (4) pe_step(0, 1, -128, -128);
      check("pe worst case 65536", acc0, 65536);
      // en = 0 must hold
      pe_step(0, 0, 77, 99);
      pe_step(0, 0, -5, 3);
      check("pe hold", acc0, 65536);
      // clear wins over en
      pe_step(1, 1, 100, 100);
      check("pe clear priority", acc0, 0);
      // mixed signs
      pe_step(0, 1, -128, 127);  check("pe -128*127", acc0, -16256);
      pe_step(0, 1, 127, 127);   check("pe +127*127", acc0, -16256 + 16129);
      pe_step(0, 1, -1, -1);
      pe_step(0, 1, 0, 55);
      pe_step(0, 1, 55, 0);
      // random, with plenty of zeros to exercise ZERO_GATE
      for (int t = 0; t < 3000; t++) begin
        int a, b;
        a = ($urandom_range(3,0) == 0) ? 0 : int'($urandom_range(255,0)) - 128;
        b = ($urandom_range(3,0) == 0) ? 0 : int'($urandom_range(255,0)) - 128;
        pe_step(($urandom_range(19,0) == 0), ($urandom_range(5,0) != 0), a, b);
      end
      $display("[tb] pe_mac tests done");
    end
  endtask

  // ===========================================================================
  // 2. tile_buf
  // ===========================================================================
  logic              tb_wr_en;
  logic [AW-1:0]     tb_wr_addr, tb_rd_addr;
  logic [DW-1:0]     tb_wr_data, tb_rd_data;
  logic [DEPTH*DW-1:0] tb_flat;

  tile_buf #(.N(N), .DATA_W(DW)) u_tb
    (.clk(clk), .rst_n(rst_n), .wr_en(tb_wr_en), .wr_addr(tb_wr_addr), .wr_data(tb_wr_data),
     .rd_addr(tb_rd_addr), .rd_data(tb_rd_data), .tile_flat(tb_flat));

  task automatic test_tile_buf;
    begin
      tb_wr_en = 0; tb_wr_addr = 0; tb_wr_data = 0; tb_rd_addr = 0;
      for (int k = 0; k < DEPTH; k++) begin
        @(negedge clk); tb_wr_en = 1; tb_wr_addr = k[AW-1:0]; tb_wr_data = DW'(k*13 + 5);
      end
      @(negedge clk); tb_wr_en = 0;
      @(negedge clk);
      for (int k = 0; k < DEPTH; k++) begin
        tb_rd_addr = k[AW-1:0]; #1;
        check("tile_buf rd_data", tb_rd_data, (k*13 + 5) & 8'hFF);
        check("tile_buf flat",    tb_flat[k*DW +: DW], (k*13 + 5) & 8'hFF);
      end
      // wr_en = 0 must not write
      @(negedge clk); tb_wr_addr = 3; tb_wr_data = 8'hEE;
      @(negedge clk); tb_rd_addr = 3; #1;
      check("tile_buf no write when wr_en=0", tb_rd_data, (3*13 + 5) & 8'hFF);
      $display("[tb] tile_buf tests done");
    end
  endtask

  // ===========================================================================
  // 3. result_buf
  // ===========================================================================
  logic                   rb_cap_en, rb_wr_en;
  logic [DEPTH*ACC_W-1:0] rb_cap_flat;
  logic [AW-1:0]          rb_wr_addr, rb_rd_addr;
  logic [ACC_W-1:0]       rb_wr_data, rb_rd_data;

  result_buf #(.N(N), .ACC_W(ACC_W)) u_rb
    (.clk(clk), .rst_n(rst_n), .cap_en(rb_cap_en), .cap_flat(rb_cap_flat),
     .wr_en(rb_wr_en), .wr_addr(rb_wr_addr), .wr_data(rb_wr_data),
     .rd_addr(rb_rd_addr), .rd_data(rb_rd_data));

  task automatic test_result_buf;
    begin
      rb_cap_en = 0; rb_wr_en = 0; rb_wr_addr = 0; rb_wr_data = 0; rb_rd_addr = 0; rb_cap_flat = '0;
      for (int k = 0; k < DEPTH; k++) rb_cap_flat[k*ACC_W +: ACC_W] = ACC_W'(k*1000 - 5000);
      @(negedge clk); rb_cap_en = 1;
      @(negedge clk); rb_cap_en = 0;
      for (int k = 0; k < DEPTH; k++) begin
        rb_rd_addr = k[AW-1:0]; #1;
        check("result_buf capture (signed)", $signed(rb_rd_data), k*1000 - 5000);
      end
      // single write
      @(negedge clk); rb_wr_en = 1; rb_wr_addr = 6; rb_wr_data = 32'hFFFF_FFFE;   // -2
      @(negedge clk); rb_wr_en = 0; rb_rd_addr = 6; #1;
      check("result_buf single write", $signed(rb_rd_data), -2);
      rb_rd_addr = 7; #1;
      check("result_buf neighbour untouched", $signed(rb_rd_data), 7*1000 - 5000);
      // cap has priority over wr
      @(negedge clk); rb_cap_en = 1; rb_wr_en = 1; rb_wr_addr = 2; rb_wr_data = 32'd99;
      @(negedge clk); rb_cap_en = 0; rb_wr_en = 0; rb_rd_addr = 2; #1;
      check("result_buf cap priority", $signed(rb_rd_data), 2*1000 - 5000);
      $display("[tb] result_buf tests done");
    end
  endtask

  // ===========================================================================
  // 4. accel_shell + engine
  // ===========================================================================
  logic               s_wr_en, s_wr_sel, s_start, s_busy, s_done;
  logic [AW-1:0]      s_wr_addr, s_rd_addr;
  logic [DW-1:0]      s_wr_data;
  logic [ACC_W-1:0]   s_rd_data;

  accel_shell #(.N(N), .DATA_W(DW), .ACC_W(ACC_W)) dut
    (.clk(clk), .rst_n(rst_n), .wr_en(s_wr_en), .wr_sel(s_wr_sel), .wr_addr(s_wr_addr),
     .wr_data(s_wr_data), .start(s_start), .busy(s_busy), .done(s_done),
     .rd_addr(s_rd_addr), .rd_data(s_rd_data));

  int A_m [0:DEPTH-1];     // matrices as signed ints (golden model inputs)
  int B_m [0:DEPTH-1];

  function automatic int golden(input int i, input int j);
    int s;
    begin
      s = 0;
      for (int k = 0; k < N; k++) s += A_m[i*N+k] * B_m[k*N+j];
      return s;
    end
  endfunction

  task automatic do_wr(input logic sel, input int addr, input int val);
    begin
      @(negedge clk);
      s_wr_en = 1; s_wr_sel = sel; s_wr_addr = addr[AW-1:0]; s_wr_data = val[DW-1:0];
      @(negedge clk);
      s_wr_en = 0;
    end
  endtask

  task automatic load_tiles;
    begin
      for (int k = 0; k < DEPTH; k++) do_wr(1'b0, k, A_m[k]);
      for (int k = 0; k < DEPTH; k++) do_wr(1'b1, k, B_m[k]);
    end
  endtask

  // start, wait for done, return cycles (edges after the start edge)
  int last_cycles;
  task automatic run_tile(input bit disturb);
    int cyc;
    begin
      @(negedge clk); s_start = 1;
      @(posedge clk); #1; s_start = 0;           // start sampled on this edge
      cyc = 0;
      while (!s_done && cyc < 200) begin
        if (disturb && cyc == 3) begin           // garbage write + second start while busy
          s_wr_en = 1; s_wr_sel = 0; s_wr_addr = 0; s_wr_data = 8'h55; s_start = 1;
        end else begin
          s_wr_en = 0; s_start = 0;
        end
        @(posedge clk); #1; cyc++;
      end
      s_wr_en = 0; s_start = 0;
      last_cycles = cyc;
    end
  endtask

  task automatic check_results(input string tag);
    begin
      for (int i = 0; i < N; i++)
        for (int j = 0; j < N; j++) begin
          s_rd_addr = (i*N+j); #1;
          check({tag, " C[i][j]"}, $signed(s_rd_data), golden(i, j));
        end
    end
  endtask

  task automatic full_test(input string tag, input bit disturb);
    begin
      load_tiles();
      run_tile(disturb);
      check({tag, " latency"}, last_cycles, EXP_LAT);
      check({tag, " busy low after done"}, s_busy, 0);
      check_results(tag);
    end
  endtask

  task automatic fill_const(input int a, input int b);
    begin
      for (int k = 0; k < DEPTH; k++) begin A_m[k] = a; B_m[k] = b; end
    end
  endtask

  task automatic fill_random;
    begin
      for (int k = 0; k < DEPTH; k++) begin
        A_m[k] = int'($urandom_range(255,0)) - 128;
        B_m[k] = int'($urandom_range(255,0)) - 128;
      end
    end
  endtask

  task automatic test_shell;
    begin
      s_wr_en = 0; s_wr_sel = 0; s_wr_addr = 0; s_wr_data = 0; s_start = 0; s_rd_addr = 0;

      // corner cases
      fill_const(-128, -128);  full_test("all -128", 0);          // every C = 65536
      fill_const(127, 127);    full_test("all 127", 0);
      fill_const(-128, 127);   full_test("-128 x 127", 0);
      fill_const(0, 0);        full_test("zeros", 0);
      fill_random();           for (int k = 0; k < DEPTH; k++) B_m[k] = ((k/N) == (k%N)) ? 1 : 0;
                               full_test("identity B", 0);
      fill_random();           for (int k = N; k < DEPTH; k++) A_m[k] = 0;
                               full_test("only row 0 of A", 0);

      // busy protection: writes and start ignored while busy
      fill_random();           full_test("disturbed while busy", 1);

      // random, back-to-back
      for (int t = 0; t < 200; t++) begin
        fill_random();
        full_test("random", 0);
      end

      // reset in the middle of a run
      fill_random(); load_tiles();
      @(negedge clk); s_start = 1; @(negedge clk); s_start = 0;
      repeat (4) @(posedge clk);
      #1 rst_n = 0;
      repeat (3) @(posedge clk);
      #1 rst_n = 1;
      @(posedge clk); #1;
      check("reset: busy cleared", s_busy, 0);
      check("reset: done cleared", s_done, 0);
      fill_random(); full_test("after reset", 0);

      $display("[tb] accel_shell tests done (start->done = %0d cycles)", last_cycles);
    end
  endtask

  // ===========================================================================
  initial begin
    $display("[tb] N=%0d DATA_W=%0d ACC_W=%0d", N, DW, ACC_W);
    repeat (3) @(posedge clk);
    #1 rst_n = 1;
    test_pe();
    test_tile_buf();
    test_result_buf();
    test_shell();
    if (errors == 0) $display("ALL TESTS PASSED (%0d checks)", checks);
    else             $display("TESTS FAILED: %0d errors / %0d checks", errors, checks);
    $finish;
  end

  initial begin
    #50_000_000;
    $display("TIMEOUT");
    $finish;
  end

endmodule