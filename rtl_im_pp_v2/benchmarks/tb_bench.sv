`timescale 1ns/1ps
module tb_bench;
    parameter IB = 14;
    localparam logic [31:0] HALT_ADDR = 32'h2000_0000;
    localparam logic [31:0] PASS_VAL  = 32'd123456789;

    logic clk = 0, rst = 1;
    always #5 clk = ~clk;

    riscv_pipeline #(.IMEM_ADDR_BITS(IB), .DMEM_ADDR_BITS(IB)) dut (.clk(clk), .reset(rst));

    string dhex; int maxcyc; bit ended = 0;
    longint cycles = 0, instr = 0, loads = 0, stores = 0, br = 0, br_taken = 0, jumps = 0;
    longint lu_stalls = 0, mb_stalls = 0, mbox_ops = 0, wbc_cnt = 0;

    initial begin
        if (!$value$plusargs("MAXCYC=%d", maxcyc)) maxcyc = 5000000;
        for (int i = 0; i < 32; i++)        dut.core.reg_file.registers[i] = 32'h0;
        for (int i = 0; i < (1 << IB); i++) dut.data_mem.memory[i]        = 32'h0;
        if ($value$plusargs("DHEX=%s", dhex)) $readmemh(dhex, dut.data_mem.memory);
        repeat (2) @(negedge clk);
        rst = 0;
    end

    always @(posedge clk) begin
        if (!rst && !ended) begin
            cycles++;
            if (dut.core.hz_stall_f) lu_stalls++;
            if (dut.core.mb_stall)   mb_stalls++;
            if (dut.core.wb_conflict === 1'b1) wbc_cnt++;

            if (dut.core.perf_valid_e) begin
                instr++;
                if (dut.core.mem_read_enable_e)  loads++;
                if (dut.core.mem_write_enable_e) stores++;
                if (dut.core.branch_e) begin
                    br++;
                    if (dut.core.branch_taken_e) br_taken++;
                end
                if (dut.core.jump_e)   jumps++;
                if (dut.core.is_mul_e) mbox_ops++;
            end

            if (dut.core.mem_write_m && dut.core.alu_result_m === HALT_ADDR) begin
                ended = 1;
                $display("BENCH %s instr=%0d cycles=%0d loads=%0d stores=%0d branches=%0d taken=%0d jumps=%0d lu_stalls=%0d mb_stalls=%0d mbox_ops=%0d wb_conflict=%0d",
                         (dut.core.write_data_m === PASS_VAL && wbc_cnt == 0) ? "PASS" : "FAIL",
                         instr, cycles, loads, stores, br, br_taken, jumps, lu_stalls, mb_stalls, mbox_ops, wbc_cnt);
                $finish;
            end else if (cycles >= maxcyc) begin
                ended = 1;
                $display("BENCH TIMEOUT cycles=%0d instr=%0d pc=%h", cycles, instr, dut.core.pc_current_f);
                $finish;
            end
        end
    end
endmodule
