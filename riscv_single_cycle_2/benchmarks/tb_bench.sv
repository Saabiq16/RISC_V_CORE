`timescale 1ns/1ps
// Runs ONE benchmark image on riscv_single_cycle and prints a BENCH line with dynamic counts.
// Plusargs: +HEX=<hex> (instruction memory, via instruction_memory.sv)  +DHEX=<hex> (data memory)  +MAXCYC=<n>
// A run ends at the store to HALT_ADDR (123456789 = pass). Counts INCLUDE that final store
// (clock edges from reset release through the halt store), so the 4-5 instruction pass sequence is
// a constant overhead in every run.
module tb_bench;
    parameter IB = 14;                    // log2(words) of both memories (14 = 64 KB)
    localparam logic [31:0] HALT_ADDR = 32'h2000_0000;
    localparam logic [31:0] PASS_VAL  = 32'd123456789;

    logic clk = 0, rst = 1;
    always #5 clk = ~clk;
    riscv_single_cycle #(.IMEM_ADDR_BITS(IB), .DMEM_ADDR_BITS(IB)) dut (.clk(clk), .reset(rst));

    string dhex; int maxcyc; bit ended = 0;
    longint instr = 0, loads = 0, stores = 0, br = 0, br_taken = 0, jumps = 0, load_use = 0;

    // previous-instruction tracking for load-use pairs
    logic       prev_load = 0;
    logic [4:0] prev_rd   = 0;
    logic [6:0] op; logic [4:0] rs1_f, rs2_f; logic uses1, uses2;

    initial begin
        if (!$value$plusargs("MAXCYC=%d", maxcyc)) maxcyc = 5000000;
        for (int i = 0; i < 32; i++)        dut.core.reg_file.registers[i] = 32'h0;
        for (int i = 0; i < (1 << IB); i++) dut.data_mem.memory[i]    = 32'h0;
        if ($value$plusargs("DHEX=%s", dhex)) $readmemh(dhex, dut.data_mem.memory);
        repeat (2) @(negedge clk);
        rst = 0;
    end

    always @(posedge clk) begin
        if (!rst && !ended) begin
            instr++;
            if (dut.core.mem_read_enable)  loads++;
            if (dut.core.mem_write_enable) stores++;
            if (dut.core.branch) begin br++; if (dut.core.branch_taken) br_taken++; end
            if (dut.core.jump) jumps++;
            // load-use pair: previous instruction was a load whose rd is read by this one
            op = dut.core.instruction[6:0]; rs1_f = dut.core.instruction[19:15]; rs2_f = dut.core.instruction[24:20];
            uses1 = (op == 7'b0110011) || (op == 7'b0010011) || (op == 7'b0000011) ||
                    (op == 7'b0100011) || (op == 7'b1100011) || (op == 7'b1100111);
            uses2 = (op == 7'b0110011) || (op == 7'b0100011) || (op == 7'b1100011);
            if (prev_load && prev_rd != 0 && ((uses1 && rs1_f == prev_rd) || (uses2 && rs2_f == prev_rd))) load_use++;
            prev_load = dut.core.mem_read_enable;
            prev_rd   = dut.core.instruction[11:7];

            if (dut.core.mem_write_enable && dut.core.alu_result === HALT_ADDR) begin
                ended = 1;
                $display("BENCH %s instr=%0d cycles=%0d loads=%0d stores=%0d branches=%0d taken=%0d jumps=%0d load_use=%0d",
                         (dut.core.rs2_data === PASS_VAL) ? "PASS" : "FAIL",
                         instr, instr, loads, stores, br, br_taken, jumps, load_use);
                $finish;
            end else if (instr >= maxcyc) begin
                ended = 1; $display("BENCH TIMEOUT instr=%0d pc=%h", instr, dut.core.pc_current); $finish;
            end
        end
    end
endmodule
