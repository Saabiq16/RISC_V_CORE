`timescale 1ns/1ps

module tb_mem_wrap_sim;

    logic        clk = 0;
    logic        en, we;
    logic [3:0]  be;
    logic [8:0]  addr;
    logic [31:0] wdata, rdata;

    int pass_count = 0;
    int fail_count = 0;

    always #5 clk = ~clk;

    mem_wrap_sim dut (
        .clk   (clk),
        .en    (en),
        .we    (we),
        .be    (be),
        .addr  (addr),
        .wdata (wdata),
        .rdata (rdata)
    );

    task automatic check(input string name, input logic [31:0] got, input logic [31:0] exp);
        if (got === exp) begin
            pass_count++;
            $display("[PASS] %s", name);
        end
        else begin
            fail_count++;
            $display("[FAIL] %s got=%h exp=%h", name, got, exp);
        end
    endtask

    // drive at negedge, sample just after the following posedge
    task automatic access(input logic t_en, input logic t_we, input logic [3:0] t_be,
                          input logic [8:0] t_addr, input logic [31:0] t_wdata);
        @(negedge clk);
        en = t_en; we = t_we; be = t_be; addr = t_addr; wdata = t_wdata;
        @(posedge clk);
        #1;
    endtask

    initial begin
        en = 0; we = 0; be = 0; addr = 0; wdata = 0;

        access(1, 1, 4'hF, 9'd5, 32'hDEADBEEF);
        access(1, 1, 4'hF, 9'd6, 32'h11223344);

        access(1, 0, 4'h0, 9'd5, 32'h0);
        check("read word", rdata, 32'hDEADBEEF);

        // new address must NOT show up before the clock edge
        @(negedge clk);
        addr = 9'd6;
        #1;
        check("data not early", rdata, 32'hDEADBEEF);
        @(posedge clk);
        #1;
        check("data after edge", rdata, 32'h11223344);

        access(1, 1, 4'b0010, 9'd5, 32'h0000AA00);
        access(1, 0, 4'h0,    9'd5, 32'h0);
        check("byte write", rdata, 32'hDEADAAEF);

        access(0, 1, 4'hF, 9'd5, 32'h0);
        check("disabled: rdata held", rdata, 32'hDEADAAEF);
        access(1, 0, 4'h0, 9'd5, 32'h0);
        check("disabled: no write", rdata, 32'hDEADAAEF);

        $display("pass=%0d fail=%0d", pass_count, fail_count);
        $finish;
    end

endmodule