`timescale 1ns/1ps
// Test of mem_wrap_sky130 with the OpenRAM macro model.
// Phase 1: random requests every cycle, checked against a reference array.
// Phase 2: eight directed checks.
// Coverage is counted by hand (no covergroup), so it runs in XSim and Icarus.
module tb_mem_wrap_sky130;
    reg clk = 0;
    always #10 clk = ~clk;                    // period 20 ns, half 10 ns > macro DELAY 3
    reg en = 0, we = 0; reg [3:0] be = 0; reg [8:0] addr = 0; reg [31:0] wdata = 0;
    wire [31:0] rdata;
    integer pass = 0, fail = 0;

    mem_wrap_sky130 #(.AW(9)) dut (.clk(clk), .en(en), .we(we), .be(be),
                                   .addr(addr), .wdata(wdata), .rdata(rdata),
                                   .rb_en(1'b0), .rb_addr(9'd0), .rb_data());
    defparam dut.u_sram.VERBOSE = 0;          // silence the macro model's per-access prints

    task chk(input [639:0] name, input [31:0] got, input [31:0] exp);
        if (got === exp) pass = pass + 1;
        else begin fail = fail + 1; $display("[FAIL] %0s got %h exp %h", name, got, exp); end
    endtask

    // drive a request 2 ns after a clock edge (like core flops would)
    task req(input e, input w, input [3:0] b, input [8:0] a, input [31:0] d);
        begin @(posedge clk); #2; en = e; we = w; be = b; addr = a; wdata = d; end
    endtask
    // read: request, sampled at next edge, data captured at the edge after
    task rd(input [8:0] a, output [31:0] q);
        begin req(1, 0, 4'b0000, a, 0); @(posedge clk); @(posedge clk); q = rdata; end
    endtask

    // ---------------- phase 1: random test with reference model ----------------
    localparam NOPS = 3000;
    reg [31:0] ref_mem [0:511];
    reg [3:0]  ref_wr  [0:511];               // bit b = byte b has been written
    reg [8:0]  hot [0:7];
    integer seed;
    integer i, k, b;
    reg [31:0] ur, tmp;
    integer opsel;
    reg        v0, v1, isrd0, isrd1;          // request pipeline: sampled at edge m-1, captured at edge m
    reg [31:0] e0, e1;
    reg [3:0]  w0, w1;
    reg        last_wr;
    reg [8:0]  last_addr;
    // coverage counters
    integer c_wr, c_rd, c_idle, c_a0, c_a511, c_raw, c_waw, c_partial, c_unwr, c_xnon, c_idle_we;
    integer c_be [0:15];
    integer c_reg [0:7];
    integer met, total;

    task check_word(input [31:0] exp, input [3:0] known);
        integer bb; reg bad;
        begin
            bad = 0;
            for (bb = 0; bb < 4; bb = bb + 1) begin
                if (known[bb]) begin
                    if (rdata[bb*8 +: 8] !== exp[bb*8 +: 8]) bad = 1;
                end else begin
                    if (rdata[bb*8 +: 8] !== 8'hxx) bad = 1;     // never written: macro gives X
                end
            end
            if (bad) begin
                fail = fail + 1;
                if (fail < 20) $display("[FAIL] random read got %h exp %h known %b at %0t", rdata, exp, known, $time);
            end else pass = pass + 1;
        end
    endtask

    task goal(input [639:0] name, input integer got, input integer want);
        begin
            total = total + 1;
            if (got >= want) begin met = met + 1; $display("[COV] %0s = %0d (goal %0d) ok", name, got, want); end
            else $display("[COV HOLE] %0s = %0d (goal %0d)", name, got, want);
        end
    endtask

    reg [31:0] q;
    initial begin
        seed = 32'h1BADCAFE;
        hot[0]=0; hot[1]=1; hot[2]=2; hot[3]=3; hot[4]=255; hot[5]=256; hot[6]=510; hot[7]=511;
        v0=0; v1=0; isrd0=0; isrd1=0; e0=0; e1=0; w0=0; w1=0; last_wr=0; last_addr=0;
        c_wr=0; c_rd=0; c_idle=0; c_a0=0; c_a511=0; c_raw=0; c_waw=0; c_partial=0; c_unwr=0; c_xnon=0; c_idle_we=0;
        for (k = 0; k < 16; k = k + 1) c_be[k] = 0;
        for (k = 0; k < 8;  k = k + 1) c_reg[k] = 0;
        for (k = 0; k < 512; k = k + 1) begin ref_mem[k] = 0; ref_wr[k] = 0; end

        for (i = 0; i < NOPS + 3; i = i + 1) begin
            @(posedge clk);
            // 1. check the request that was sampled at the previous edge
            if (v1) begin
                if (isrd1) check_word(e1, w1);
                else begin
                    c_xnon = c_xnon + 1;
                    if (rdata === 32'hxxxxxxxx) pass = pass + 1;
                    else begin fail = fail + 1; if (fail < 20) $display("[FAIL] non-read cycle gave %h, expected X", rdata); end
                end
            end
            // 2. move the pipeline on
            v1 = v0; isrd1 = isrd0; e1 = e0; w1 = w0;
            #2;
            // 3. make a new request
            if (i >= NOPS) opsel = 99;                 // drain: idle
            else begin ur = $random(seed); opsel = ur % 100; end
            ur = $random(seed);
            if (ur[30] & ur[29]) addr = last_addr;     // reuse last address (read after write cases)
            else if (ur[31])     addr = hot[ur[2:0]];
            else                 addr = ur[20:12];
            wdata = $random(seed);
            ur = $random(seed);
            if (opsel < 40) begin                      // write
                en = 1; we = 1; be = ur[3:0];
                tmp = ref_mem[addr];
                for (b = 0; b < 4; b = b + 1)
                    if (be[b]) begin tmp[b*8 +: 8] = wdata[b*8 +: 8]; ref_wr[addr][b] = 1'b1; end
                ref_mem[addr] = tmp;
                v0 = 1; isrd0 = 0; e0 = 0; w0 = 0;
                c_wr = c_wr + 1; c_be[be] = c_be[be] + 1; c_reg[addr[8:6]] = c_reg[addr[8:6]] + 1;
                if (addr == 0) c_a0 = c_a0 + 1;
                if (addr == 511) c_a511 = c_a511 + 1;
                if (last_wr && addr == last_addr) c_waw = c_waw + 1;
                last_wr = 1; last_addr = addr;
            end else if (opsel < 85) begin             // read (be is random, the macro must ignore it)
                en = 1; we = 0; be = ur[3:0];
                e0 = ref_mem[addr]; w0 = ref_wr[addr]; v0 = 1; isrd0 = 1;
                c_rd = c_rd + 1; c_reg[addr[8:6]] = c_reg[addr[8:6]] + 1;
                if (addr == 0) c_a0 = c_a0 + 1;
                if (addr == 511) c_a511 = c_a511 + 1;
                if (last_wr && addr == last_addr) c_raw = c_raw + 1;
                if (ref_wr[addr] == 4'b0000) c_unwr = c_unwr + 1;
                else if (ref_wr[addr] != 4'b1111) c_partial = c_partial + 1;
                last_wr = 0; last_addr = addr;
            end else begin                             // idle: en = 0, other pins random, must change nothing
                en = 0; we = ur[4]; be = ur[3:0];
                v0 = 1; isrd0 = 0; e0 = 0; w0 = 0;
                c_idle = c_idle + 1;
                if (we) c_idle_we = c_idle_we + 1;
                last_wr = 0;
            end
        end

        // ---------------- phase 2: directed checks ----------------
        req(0, 0, 4'b0000, 0, 0);
        req(1, 1, 4'b1111, 5, 32'hDEADBEEF);
        rd(5, q);  chk("word write then read", q, 32'hDEADBEEF);
        req(1, 1, 4'b0010, 5, 32'h0000AA00);
        rd(5, q);  chk("byte 1 write", q, 32'hDEADAAEF);
        req(1, 1, 4'b1111, 6, 32'h12345678);
        rd(5, q);  chk("other word kept", q, 32'hDEADAAEF);
        rd(6, q);  chk("second word", q, 32'h12345678);
        req(1, 1, 4'b1111, 7, 32'hCAFEF00D);
        req(1, 0, 4'b0000, 7, 0);
        @(posedge clk); @(posedge clk);
        chk("write then read next cycle", rdata, 32'hCAFEF00D);
        req(1, 0, 4'b0000, 5, 0);
        @(posedge clk); #2;
        chk("read data X in first half", rdata, 32'hxxxxxxxx);
        #13;
        chk("read data valid after falling edge", rdata, 32'hDEADAAEF);
        req(0, 0, 4'b0000, 5, 0);
        @(posedge clk); #2;
        chk("disabled cycle gives X", rdata, 32'hxxxxxxxx);

        // ---------------- coverage report ----------------
        met = 0; total = 0;
        $display("---- coverage (counted by hand) ----");
        goal("writes", c_wr, 500);
        goal("reads", c_rd, 500);
        goal("idle cycles", c_idle, 100);
        goal("idle cycles with we=1", c_idle_we, 20);
        for (k = 0; k < 16; k = k + 1) begin
            total = total + 1;
            if (c_be[k] >= 10) met = met + 1; else $display("[COV HOLE] write mask %b = %0d (goal 10)", k[3:0], c_be[k]);
        end
        $display("[COV] write masks 0000 to 1111 are 16 points, each needs 10 hits");
        for (k = 0; k < 8; k = k + 1) begin
            total = total + 1;
            if (c_reg[k] >= 50) met = met + 1; else $display("[COV HOLE] address region %0d = %0d (goal 50)", k, c_reg[k]);
        end
        goal("address 0 used", c_a0, 5);
        goal("address 511 used", c_a511, 5);
        goal("read right after write, same address", c_raw, 20);
        goal("write right after write, same address", c_waw, 5);
        goal("read of a partly written word", c_partial, 20);
        goal("read of a never written word", c_unwr, 10);
        goal("non-read cycles checked for X", c_xnon, 500);
        $display("coverage points met: %0d of %0d", met, total);
        $display("pass=%0d fail=%0d", pass, fail);
        $finish;
    end
endmodule
