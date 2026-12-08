
`timescale 1ns/1ps

module tb_data_memory;

    localparam ADDR_WIDTH = 8;
    localparam DATA_WIDTH = 32;
    localparam NUM_WORDS  = 256;

    logic clk;

    logic [ADDR_WIDTH-1:0] address;
    logic [DATA_WIDTH-1:0] write_data;
    logic [3:0] byte_write_enable;

    logic dm_write_enable;
    logic dm_read_enable;

    logic [DATA_WIDTH-1:0] read_data;

    integer passed = 0;
    integer failed = 0;

    // Reference memory model
    logic [31:0] ref_mem [0:NUM_WORDS-1];

    // DUT
    data_memory #(
        .ADDR_WIDTH(ADDR_WIDTH),
        .DATA_WIDTH(DATA_WIDTH),
        .NUM_WORDS(NUM_WORDS)
    ) dut (
        .clk               (clk),
        .address           (address),
        .write_data        (write_data),
        .byte_write_enable (byte_write_enable),
        .dm_write_enable   (dm_write_enable),
        .dm_read_enable    (dm_read_enable),
        .read_data         (read_data)
    );

    // Clock: 10 ns period
    initial clk = 0;
    always #5 clk = ~clk;


    // ------------------------------------------------
    // FUNCTIONAL COVERAGE
    // ------------------------------------------------

    covergroup data_memory_coverage;

        cp_operation: coverpoint {dm_write_enable, dm_read_enable} {
            bins idle  = {2'b00};
            bins write = {2'b10};
            bins read  = {2'b01};
            bins simultaneous = {2'b11};
        }

        cp_byte_enable: coverpoint byte_write_enable {
            bins no_bytes      = {4'b0000};
            bins byte0         = {4'b0001};
            bins byte1         = {4'b0010};
            bins byte2         = {4'b0100};
            bins byte3         = {4'b1000};
            bins halfword_low  = {4'b0011};
            bins halfword_high = {4'b1100};
            bins full_word     = {4'b1111};
            bins other_patterns = default;
        }

        cp_address: coverpoint address {
            bins first_word = {8'd0};
            bins last_word  = {8'd255};
            bins middle_words = {[8'd1:8'd254]};
        }

    endgroup

    data_memory_coverage dm_cov = new();


    // ------------------------------------------------
    // REFERENCE MODEL UPDATE
    // ------------------------------------------------

    task automatic update_reference(
        input logic [7:0] addr,
        input logic [31:0] data,
        input logic [3:0] be
    );
        for (int j = 0; j < 4; j++) begin
            if (be[j])
                ref_mem[addr][j*8 +: 8] = data[j*8 +: 8];
        end
    endtask


    // ------------------------------------------------
    // WRITE TASK
    // ------------------------------------------------

    task automatic do_write(
        input logic [7:0] addr,
        input logic [31:0] data,
        input logic [3:0] be,
        input logic write_en,
        input string test_name
    );

        @(negedge clk);

        address           = addr;
        write_data        = data;
        byte_write_enable = be;
        dm_write_enable   = write_en;
        dm_read_enable    = 1'b0;

        dm_cov.sample();

        @(posedge clk);
        #1;

        if (write_en)
            update_reference(addr, data, be);

        if (write_en)
            $display("WRITE: %s | ADDR=%0d | BE=%b | DATA=%h",
                     test_name, addr, be, data);
        else
            $display("WRITE DISABLED: %s", test_name);

        @(negedge clk);

        dm_write_enable   = 1'b0;
        byte_write_enable = 4'b0000;

    endtask


    // ------------------------------------------------
    // READ AND CHECK TASK
    // ------------------------------------------------

    task automatic do_read_check(
        input logic [7:0] addr,
        input string test_name,
        input logic read_en
    );

        @(negedge clk);

        address         = addr;
        dm_read_enable  = read_en;
        dm_write_enable = 1'b0;

        #1;

        dm_cov.sample();

        if (read_en) begin

            if (read_data === ref_mem[addr]) begin
                $display("PASS: %s | ADDR=%0d | DATA=%h",
                         test_name, addr, read_data);
                passed++;
            end
            else begin
                $display("FAIL: %s | ADDR=%0d | EXPECTED=%h | ACTUAL=%h",
                         test_name, addr, ref_mem[addr], read_data);
                failed++;
            end

        end
        else begin

            if (read_data === 32'd0) begin
                $display("PASS: %s | Read disabled", test_name);
                passed++;
            end
            else begin
                $display("FAIL: %s | Read disabled but output=%h",
                         test_name, read_data);
                failed++;
            end

        end

        @(negedge clk);
        dm_read_enable = 1'b0;

    endtask


    // ------------------------------------------------
    // MAIN TEST SEQUENCE
    // ------------------------------------------------

    integer i;
    integer rand_addr;
    logic [31:0] rand_data;
    logic [3:0] rand_be;

    initial begin

        address           = 0;
        write_data        = 0;
        byte_write_enable = 0;
        dm_write_enable   = 0;
        dm_read_enable    = 0;

        for (i = 0; i < NUM_WORDS; i++)
            ref_mem[i] = 32'd0;

        $display("\n====================================");
        $display("       DATA MEMORY TEST");
        $display("       256 x 32-bit");
        $display("====================================");


        // --------------------------------------------
        // 0. Initialize memory
        // --------------------------------------------

        $display("\nInitializing memory...");

        for (i = 0; i < NUM_WORDS; i++)
            do_write(i, 32'd0, 4'b1111, 1'b1,
                     "Memory initialization");

        $display("Memory initialization complete.");


        // --------------------------------------------
        // 1. Full word write/read
        // --------------------------------------------

        $display("\nTest 1: Full word write/read");

        do_write(8'd0, 32'h12345678, 4'b1111, 1'b1,
                 "Full word write");

        do_read_check(8'd0, "Full word read", 1'b1);


        // --------------------------------------------
        // 2. Individual byte lanes
        // --------------------------------------------

        $display("\nTest 2: Individual byte lanes");

        do_write(8'd1, 32'h000000AA, 4'b0001, 1'b1, "Byte 0");
        do_write(8'd1, 32'h0000BB00, 4'b0010, 1'b1, "Byte 1");
        do_write(8'd1, 32'h00CC0000, 4'b0100, 1'b1, "Byte 2");
        do_write(8'd1, 32'hDD000000, 4'b1000, 1'b1, "Byte 3");

        do_read_check(8'd1, "All byte lanes", 1'b1);


        // --------------------------------------------
        // 3. Halfword writes
        // --------------------------------------------

        $display("\nTest 3: Halfword writes");

        do_write(8'd2, 32'h0000ABCD, 4'b0011, 1'b1,
                 "Low halfword");

        do_read_check(8'd2, "Low halfword read", 1'b1);

        do_write(8'd2, 32'h12340000, 4'b1100, 1'b1,
                 "High halfword");

        do_read_check(8'd2, "High halfword read", 1'b1);


        // --------------------------------------------
        // 4. Partial byte enables
        // --------------------------------------------

        $display("\nTest 4: Partial byte enables");

        do_write(8'd3, 32'hAABBCCDD, 4'b0101, 1'b1,
                 "Non-contiguous byte enables");

        do_read_check(8'd3, "Partial write result", 1'b1);


        // --------------------------------------------
        // 5. Disabled write
        // --------------------------------------------

        $display("\nTest 5: Disabled write");

        do_write(8'd4, 32'hFFFFFFFF, 4'b1111, 1'b0,
                 "Disabled write");

        do_read_check(8'd4, "Disabled write ignored", 1'b1);


        // --------------------------------------------
        // 6. Zero byte enable
        // --------------------------------------------

        $display("\nTest 6: Zero byte enable");

        do_write(8'd5, 32'hFFFFFFFF, 4'b0000, 1'b1,
                 "Zero byte enable");

        do_read_check(8'd5, "No bytes modified", 1'b1);


        // --------------------------------------------
        // 7. First and last memory locations
        // --------------------------------------------

        $display("\nTest 7: Memory boundaries");

        do_write(8'd0, 32'hFACE1234, 4'b1111, 1'b1,
                 "First word");

        do_read_check(8'd0, "First word read", 1'b1);

        do_write(8'd255, 32'hDEADBEEF, 4'b1111, 1'b1,
                 "Last word");

        do_read_check(8'd255, "Last word read", 1'b1);


        // --------------------------------------------
        // 8. Disabled read
        // --------------------------------------------

        $display("\nTest 8: Disabled read");

        do_read_check(8'd0, "Read disabled", 1'b0);


        // --------------------------------------------
        // 9. Randomized write/read tests
        // --------------------------------------------

        $display("\nTest 9: Randomized transactions");

        for (i = 0; i < 1000; i++) begin

            rand_addr = $urandom_range(0, 255);
            rand_data = $urandom();
            rand_be   = $urandom_range(0, 15);

            do_write(rand_addr, rand_data, rand_be, 1'b1,
                     "Random write");

            do_read_check(rand_addr, "Random read", 1'b1);

        end


        // --------------------------------------------
        // 10. Final report
        // --------------------------------------------

        $display("\n====================================");
        $display("          TEST SUMMARY");
        $display("====================================");

        $display("Total Passed : %0d", passed);
        $display("Total Failed : %0d", failed);
        $display("Coverage     : %0.2f%%",
                 dm_cov.get_coverage());

        if (failed == 0)
            $display("\nALL DATA MEMORY TESTS PASSED");
        else
            $display("\nDATA MEMORY TEST FAILED");

        $display("====================================\n");

        $finish;

    end

endmodule
