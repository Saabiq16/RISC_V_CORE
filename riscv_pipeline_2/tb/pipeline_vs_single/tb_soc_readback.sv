`timescale 1ns/1ps

// Read-back test for riscv_soc with the registered rb_data output.
//   1. load 512 different words into the data macro through the pins (load_sel = 1)
//   2. read all 512 back, one new address every clock cycle
// Address sampled at rising edge N -> rb_data must hold the word from just
// after rising edge N+1 to just before rising edge N+2. Both ends are checked.
// The core is kept in reset the whole time, so only the pins touch the macro.
module tb_soc_readback;

    logic        clk = 0;
    logic        load_en, load_sel, rb_en;
    logic [8:0]  load_addr;
    logic [31:0] load_data, rb_data;
    int          pass_count = 0, fail_count = 0;

    always #5 clk = ~clk;

    riscv_soc dut (
        .clk       (clk),
        .reset     (1'b1),
        .load_en   (load_en),
        .load_sel  (load_sel),
        .load_addr (load_addr),
        .load_data (load_data),
        .rb_en     (rb_en),
        .rb_data   (rb_data)
    );
    defparam dut.instruction_memory_inst.u_sram.VERBOSE = 0;
    defparam dut.data_mem.u_sram.VERBOSE = 0;

    // different value for every address
    function automatic logic [31:0] pattern(input int a);
        pattern = {~9'(a), 14'h2A5C, 9'(a)};
    endfunction

    task automatic check(input int a, input string when_s);
        if (rb_data === pattern(a)) pass_count++;
        else begin
            fail_count++;
            if (fail_count <= 8)
                $display("[FAIL] word %0d, %s: expected=%08h rb_data=%08h",
                         a, when_s, pattern(a), rb_data);
        end
    endtask

    initial begin
        load_en = 0; load_sel = 0; rb_en = 0; load_addr = 0; load_data = 0;
        repeat (2) @(negedge clk);

        for (int a = 0; a < 512; a++) begin
            load_en = 1; load_sel = 1; load_addr = 9'(a); load_data = pattern(a);
            @(negedge clk);
        end
        load_en = 0; load_sel = 0;
        repeat (2) @(negedge clk);

        fork
            // new address every cycle
            for (int a = 0; a < 512; a++) begin
                rb_en = 1; load_addr = 9'(a);
                @(negedge clk);
            end
            // checker: one cycle of latency after the sampling edge
            begin
                @(posedge clk);                       // edge N for word 0
                for (int b = 0; b < 512; b++) begin
                    @(posedge clk); #1; check(b, "start of cycle");
                    #8;                 check(b, "end of cycle");
                end
            end
        join
        rb_en = 0;

        $display("PASS: %0d, FAIL: %0d", pass_count, fail_count);
        if (fail_count == 0 && pass_count == 1024) $display("STATUS OK");
        else                                       $display("STATUS FAILED");
        $finish;
    end
endmodule
