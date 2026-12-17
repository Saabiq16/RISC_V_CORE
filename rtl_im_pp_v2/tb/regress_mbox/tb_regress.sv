`timescale 1ns/1ps
module tb_regress;
    parameter IB = 10;
    parameter DB = 8;

    logic clk = 0, rst = 1;
    always #5 clk = ~clk;

    riscv_pipeline #(.IMEM_ADDR_BITS(IB), .DMEM_ADDR_BITS(DB)) dut (.clk(clk), .reset(rst));

    string exp_file; int maxcyc; int fd, r, reg_n; logic [31:0] exp_v;
    int cycles = 0, pass_count = 0, fail_count = 0, wbc_cnt = 0; bit done = 0;

    wire halt_jump_e = dut.core.pc_src_sel_e && dut.core.jump_e && (dut.core.rd_e == 5'd0) &&
                       ((dut.core.branch_target_e == dut.core.pc_current_e) ||
                        (dut.core.branch_target_e == (dut.core.pc_current_e - 32'd4)));

    always @(posedge clk) begin
        if (!rst && dut.core.wb_conflict === 1'b1) wbc_cnt++;
    end

    initial begin
        if (!$value$plusargs("EXP=%s", exp_file)) exp_file = "";
        if (!$value$plusargs("MAXCYC=%d", maxcyc)) maxcyc = 200000;
        for (int i = 0; i < 32; i++)        dut.core.reg_file.registers[i] = 32'h0;
        for (int i = 0; i < (1 << DB); i++) dut.data_mem.memory[i]        = 32'h0;
        repeat (2) @(negedge clk);
        rst = 0;
        while (!done && cycles < maxcyc) begin
            @(negedge clk); #1;
            if (halt_jump_e) done = 1;
            else cycles++;
        end
        if (!done) begin
            $display("[FAIL] TIMEOUT after %0d cycles", cycles);
            fail_count++;
        end else begin
            repeat (6) @(negedge clk); #1;
        end
        if (wbc_cnt > 0) begin
            $display("[FAIL] wb_conflict occurred %0d times", wbc_cnt);
            fail_count++;
        end
        if (exp_file != "") begin
            fd = $fopen(exp_file, "r");
            while (!$feof(fd)) begin
                r = $fscanf(fd, "%d %h\n", reg_n, exp_v);
                if (r == 2) begin
                    if (dut.core.reg_file.registers[reg_n] === exp_v) pass_count++;
                    else begin
                        fail_count++;
                        $display("[FAIL] x%0d exp=%h got=%h", reg_n, exp_v, dut.core.reg_file.registers[reg_n]);
                    end
                end
            end
            $fclose(fd);
        end
        $display("RESULT %s cycles=%0d checks_pass=%0d checks_fail=%0d",
                 exp_file, cycles, pass_count, fail_count);
        if (fail_count == 0) $display("STATUS OK"); else $display("STATUS FAILED");
        $finish;
    end
endmodule
