`timescale 1ns/1ps
// Generic regression harness. Plusargs: +EXP=<file of "reg hex" lines>  +MAXCYC=<n>
// Done = first cycle where pc_next == pc_current (self-jump). That instruction is not counted.
module tb_regress;
    logic clk = 0, rst = 1;
    always #5 clk = ~clk;
    riscv_single_cycle dut (.clk(clk), .reset(rst));

    string exp_file; int maxcyc; int fd, r, reg_n; logic [31:0] exp_v;
    int cycles = 0, pass_count = 0, fail_count = 0; bit done = 0;

    initial begin
        if (!$value$plusargs("EXP=%s", exp_file)) exp_file = "";
        if (!$value$plusargs("MAXCYC=%d", maxcyc)) maxcyc = 2000000;
        repeat (2) @(negedge clk);
        rst = 0;
        while (!done && cycles < maxcyc) begin
            @(negedge clk); #1;
            if (dut.core.pc_next === dut.core.pc_current) done = 1; else cycles++;
        end
        if (!done) begin $display("[FAIL] TIMEOUT after %0d cycles", cycles); fail_count++; end
        if (exp_file != "") begin
            fd = $fopen(exp_file, "r");
            while (!$feof(fd)) begin
                r = $fscanf(fd, "%d %h\n", reg_n, exp_v);
                if (r == 2) begin
                    if (dut.core.reg_file.registers[reg_n] === exp_v) pass_count++;
                    else begin fail_count++; $display("[FAIL] x%0d exp=%h got=%h", reg_n, exp_v, dut.core.reg_file.registers[reg_n]); end
                end
            end
            $fclose(fd);
        end
        $display("RESULT %s cycles=%0d instr=%0d CPI=%0.3f checks_pass=%0d checks_fail=%0d",
                 exp_file, cycles, cycles, 1.0, pass_count, fail_count);
        if (fail_count == 0) $display("STATUS OK"); else $display("STATUS FAILED");
        $finish;
    end
endmodule
