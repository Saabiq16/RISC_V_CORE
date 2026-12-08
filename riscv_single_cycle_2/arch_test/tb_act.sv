`timescale 1ns/1ps
// Runs ONE self-checking ACT test ELF image on riscv_single_cycle.
// Plusargs: +HEX=<imem hex>  +DHEX=<dmem hex>  +MAXCYC=<n>
// End of test: a store to HALT_ADDR. value == PASS_VAL -> PASS, anything else -> FAIL.
module tb_act;
    parameter IB = 17;   // log2(words): 2^17 words = 512 KB, matches link.ld RAM_LENGTH
    localparam logic [31:0] HALT_ADDR = 32'h2000_0000;
    localparam logic [31:0] PASS_VAL  = 32'd123456789;

    logic clk = 0, rst = 1;
    always #5 clk = ~clk;

    riscv_single_cycle #(.IMEM_ADDR_BITS(IB), .DMEM_ADDR_BITS(IB)) dut (.clk(clk), .reset(rst));

    string dhex; int maxcyc; int cycles = 0; bit ended = 0;

    initial begin
        if (!$value$plusargs("MAXCYC=%d", maxcyc)) maxcyc = 3000000;
        // Defined power-on state (the core has no reset for these arrays)
        for (int i = 0; i < 32; i++)        dut.core.reg_file.registers[i] = 32'h0;
        for (int i = 0; i < (1 << IB); i++) dut.data_mem.memory[i]    = 32'h0;
        if ($value$plusargs("DHEX=%s", dhex)) $readmemh(dhex, dut.data_mem.memory);
        repeat (2) @(negedge clk);
        rst = 0;
    end

    // Detect the halt store just before the clock edge that would perform it
    always @(posedge clk) begin
        if (!rst && !ended) begin
            cycles <= cycles + 1;
            if (dut.core.mem_write_enable && dut.core.alu_result === HALT_ADDR) begin
                ended = 1;
                if (dut.core.rs2_data === PASS_VAL) $display("ACT_RESULT PASS cycles=%0d", cycles);
                else                           $display("ACT_RESULT FAIL cycles=%0d halt_value=%h pc=%h", cycles, dut.core.rs2_data, dut.core.pc_current);
                $finish;
            end else if (cycles >= maxcyc) begin
                ended = 1;
                $display("ACT_RESULT TIMEOUT cycles=%0d pc=%h", cycles, dut.core.pc_current);
                $finish;
            end
        end
    end
endmodule
