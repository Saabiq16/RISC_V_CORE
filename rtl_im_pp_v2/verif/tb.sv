`timescale 1ns/1ps
module tb;
    logic clk = 0, reset = 1;
`ifdef SC
    riscv_single_cycle dut (.clk(clk), .reset(reset));
`else
    riscv_pipeline     dut (.clk(clk), .reset(reset));
`endif
    always #5 clk = ~clk;

    integer mis_cnt = 0, ill_cnt = 0, wbc_cnt = 0, cyc = 0, ncyc, i, fd;
    always @(posedge clk) if (!reset) begin
        if (dut.misaligned)     mis_cnt = mis_cnt + 1;
        if (dut.illegal_access) ill_cnt = ill_cnt + 1;
`ifndef SC
        if (dut.core.wb_conflict === 1'b1) wbc_cnt = wbc_cnt + 1;
`endif
    end

    initial begin
        if (!$value$plusargs("CYC=%d", ncyc)) ncyc = 5000;
        repeat (3) @(posedge clk);
        #1 reset = 0;
        repeat (ncyc) @(posedge clk);
        #1;
        fd = $fopen("dump.txt", "w");
        for (i = 1; i < 32; i = i + 1) $fdisplay(fd, "R %0d %08x", i, dut.core.reg_file.registers[i]);
        for (i = 0; i < 64; i = i + 1) $fdisplay(fd, "M %0d %08x", i, dut.data_mem.memory[i]);
        $fdisplay(fd, "F %0d %0d %0d", mis_cnt, ill_cnt, wbc_cnt);
        $fclose(fd);
        $finish;
    end
endmodule
