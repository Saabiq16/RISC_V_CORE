
`timescale 1ns/1ps

`include "../includes/riscv_defines.svh"

module tb_lsu;

    // =====================================================
    // CLOCK
    // =====================================================

    logic clk;

    initial clk = 0;
    always #5 clk = ~clk;


    // =====================================================
    // DUT INPUTS
    // =====================================================

    logic        mem_read_i;
    logic        mem_write_i;
    logic [2:0]  funct3_i;
    logic [31:0] effective_addr_i;
    logic [31:0] store_data_i;

    logic [31:0] load_word_i;
    logic [2:0]  load_funct3_i;
    logic [1:0]  load_offset_i;


    // =====================================================
    // DUT OUTPUTS
    // =====================================================

    logic        dmem_en_o;
    logic        dmem_we_o;
    logic [7:0]  dmem_addr_o;
    logic [3:0]  dmem_be_o;
    logic [31:0] dmem_wdata_o;

    logic        misaligned_o;
    logic        illegal_access_o;

    logic [31:0] load_data_o;


    // =====================================================
    // TEST COUNTERS
    // =====================================================

    int total_tests = 0;
    int passed_tests = 0;
    int failed_tests = 0;

    int random_tests = 0;


    // =====================================================
    // DUT INSTANTIATION
    // =====================================================

    lsu #(
        .WORD_ADDR_WIDTH(8)
    ) dut (

        .mem_read_i       (mem_read_i),
        .mem_write_i      (mem_write_i),
        .funct3_i         (funct3_i),
        .effective_addr_i (effective_addr_i),
        .store_data_i     (store_data_i),

        .dmem_en_o        (dmem_en_o),
        .dmem_we_o        (dmem_we_o),
        .dmem_addr_o      (dmem_addr_o),
        .dmem_be_o        (dmem_be_o),
        .dmem_wdata_o     (dmem_wdata_o),

        .misaligned_o     (misaligned_o),
        .illegal_access_o (illegal_access_o),

        .load_word_i      (load_word_i),
        .load_funct3_i    (load_funct3_i),
        .load_offset_i    (load_offset_i),

        .load_data_o      (load_data_o)
    );


    // =====================================================
    // FUNCTIONAL COVERAGE
    // =====================================================

    covergroup lsu_coverage;

        cp_operation: coverpoint {mem_read_i, mem_write_i} {
            bins idle  = {2'b00};
            bins load  = {2'b10};
            bins store = {2'b01};
            bins both  = {2'b11};
        }

        cp_funct3: coverpoint funct3_i {
            bins byte_op  = {3'b000};
            bins half_op  = {3'b001};
            bins word_op  = {3'b010};
            bins unsigned_byte = {3'b100};
            bins unsigned_half = {3'b101};
            bins invalid = {3'b011, 3'b110, 3'b111};
        }

        cp_offset: coverpoint effective_addr_i[1:0] {
            bins offset_0 = {2'b00};
            bins offset_1 = {2'b01};
            bins offset_2 = {2'b10};
            bins offset_3 = {2'b11};
        }

        cp_alignment: coverpoint misaligned_o {
            bins aligned    = {0};
            bins misaligned = {1};
        }

        cp_illegal: coverpoint illegal_access_o {
            bins legal   = {0};
            bins illegal = {1};
        }

        cp_memory_enable: coverpoint dmem_en_o {
            bins disabled = {0};
            bins enabled  = {1};
        }

        cp_byte_enable: coverpoint dmem_be_o {
            bins lane_0 = {4'b0001};
            bins lane_1 = {4'b0010};
            bins lane_2 = {4'b0100};
            bins lane_3 = {4'b1000};
            bins lower_half = {4'b0011};
            bins upper_half = {4'b1100};
            bins full_word = {4'b1111};
            bins no_lane = {4'b0000};
        }

        operation_x_offset:
            cross cp_operation, cp_offset;

        operation_x_funct3:
            cross cp_operation, cp_funct3;

        error_x_operation:
            cross cp_operation, cp_alignment, cp_illegal;

    endgroup

    lsu_coverage cov = new();


    // =====================================================
    // ASSERTIONS
    // =====================================================

    // A memory request must not be issued for an error.
    property p_no_request_on_error;
        @(posedge clk)
        (misaligned_o || illegal_access_o)
        |->
        (!dmem_en_o && !dmem_we_o && dmem_be_o == 4'b0000);
    endproperty

    assert property (p_no_request_on_error)
        else $error("ASSERTION FAILED: Memory request on invalid access");


    // Write enable must never be high without memory enable.
    property p_write_requires_enable;
        @(posedge clk)
        dmem_we_o |-> dmem_en_o;
    endproperty

    assert property (p_write_requires_enable)
        else $error("ASSERTION FAILED: Write enable without memory enable");


    // A load must not activate memory write enable.
    property p_load_is_read;
        @(posedge clk)
        (dmem_en_o && !dmem_we_o)
        |-> (dmem_be_o == 4'b0000);
    endproperty

    assert property (p_load_is_read)
        else $error("ASSERTION FAILED: Load has byte enables");


    // Byte stores must enable exactly one lane.
    property p_byte_store_one_lane;
        @(posedge clk)
        (dmem_en_o && dmem_we_o && funct3_i == `FUNCT3_SB)
        |->
        ($onehot(dmem_be_o));
    endproperty

    assert property (p_byte_store_one_lane)
        else $error("ASSERTION FAILED: SB did not enable exactly one lane");


    // Halfword stores must enable two adjacent lanes.
    property p_half_store_two_lanes;
        @(posedge clk)
        (dmem_en_o && dmem_we_o && funct3_i == `FUNCT3_SH)
        |->
        (dmem_be_o == 4'b0011 || dmem_be_o == 4'b1100);
    endproperty

    assert property (p_half_store_two_lanes)
        else $error("ASSERTION FAILED: SH byte enable incorrect");


    // Word stores must enable all four lanes.
    property p_word_store_all_lanes;
        @(posedge clk)
        (dmem_en_o && dmem_we_o && funct3_i == `FUNCT3_SW)
        |->
        (dmem_be_o == 4'b1111);
    endproperty

    assert property (p_word_store_all_lanes)
        else $error("ASSERTION FAILED: SW byte enable incorrect");


    // =====================================================
    // REFERENCE MODEL: LOAD FORMATTER
    // =====================================================

    function automatic logic [31:0] expected_load (
        input logic [31:0] word,
        input logic [2:0]  funct3,
        input logic [1:0]  offset
    );

        logic [31:0] shifted;

        begin

            shifted = word >> (8 * offset);

            case (funct3)

                `FUNCT3_LB:
                    expected_load = {
                        {24{shifted[7]}},
                        shifted[7:0]
                    };

                `FUNCT3_LH:
                    expected_load = {
                        {16{shifted[15]}},
                        shifted[15:0]
                    };

                `FUNCT3_LW:
                    expected_load = word;

                `FUNCT3_LBU:
                    expected_load = {
                        24'b0,
                        shifted[7:0]
                    };

                `FUNCT3_LHU:
                    expected_load = {
                        16'b0,
                        shifted[15:0]
                    };

                default:
                    expected_load = 32'b0;

            endcase

        end

    endfunction


    // =====================================================
    // CHECK STORE / LOAD REQUEST
    // =====================================================

    task automatic check_request (

        input string name,

        input logic read_en,
        input logic write_en,
        input logic [2:0] funct3,
        input logic [31:0] address,
        input logic [31:0] store_data,

        input logic expected_en,
        input logic expected_we,
        input logic [7:0] expected_addr,
        input logic [3:0] expected_be,
        input logic [31:0] expected_wdata,

        input logic expected_misaligned,
        input logic expected_illegal

    );

        begin

            @(negedge clk);

            mem_read_i       = read_en;
            mem_write_i      = write_en;
            funct3_i         = funct3;
            effective_addr_i = address;
            store_data_i     = store_data;

            #1;

            total_tests++;

            if (
                dmem_en_o        === expected_en        &&
                dmem_we_o        === expected_we        &&
                dmem_addr_o      === expected_addr      &&
                dmem_be_o        === expected_be        &&
                dmem_wdata_o     === expected_wdata     &&
                misaligned_o     === expected_misaligned &&
                illegal_access_o === expected_illegal
            ) begin

                passed_tests++;

                $display("[PASS] %s", name);

            end

            else begin

                failed_tests++;

                $error("[FAIL] %s", name);

                $display("EN       Expected=%b Actual=%b",
                    expected_en, dmem_en_o);

                $display("WE       Expected=%b Actual=%b",
                    expected_we, dmem_we_o);

                $display("ADDR     Expected=%h Actual=%h",
                    expected_addr, dmem_addr_o);

                $display("BE       Expected=%b Actual=%b",
                    expected_be, dmem_be_o);

                $display("WDATA    Expected=%h Actual=%h",
                    expected_wdata, dmem_wdata_o);

                $display("MISALIGN Expected=%b Actual=%b",
                    expected_misaligned, misaligned_o);

                $display("ILLEGAL  Expected=%b Actual=%b",
                    expected_illegal, illegal_access_o);

            end

            cov.sample();

        end

    endtask


    // =====================================================
    // CHECK LOAD FORMATTER
    // =====================================================

    task automatic check_load_data (

        input string name,
        input logic [31:0] word,
        input logic [2:0] funct3,
        input logic [1:0] offset

    );

        logic [31:0] expected;

        begin

            @(negedge clk);

            load_word_i   = word;
            load_funct3_i = funct3;
            load_offset_i = offset;

            expected = expected_load(word, funct3, offset);

            #1;

            total_tests++;

            if (load_data_o === expected) begin

                passed_tests++;

                $display("[PASS] %s : Result=%h",
                    name, load_data_o);

            end

            else begin

                failed_tests++;

                $error("[FAIL] %s : Expected=%h Actual=%h",
                    name, expected, load_data_o);

            end

        end

    endtask


    // =====================================================
    // DIRECTED TESTS
    // =====================================================

    initial begin

        // Initialize all inputs.
        mem_read_i       = 0;
        mem_write_i      = 0;
        funct3_i         = 0;
        effective_addr_i = 0;
        store_data_i     = 0;

        load_word_i      = 0;
        load_funct3_i    = 0;
        load_offset_i    = 0;

        $display("\n==================================");
        $display("       LSU VERIFICATION START");
        $display("==================================");


        // -------------------------------------------------
        // 1. IDLE TEST
        // -------------------------------------------------

        check_request(
            "IDLE",
            0, 0, 3'b000,
            32'h1000, 32'h123456AB,
            0, 0, 8'h00, 4'b0000, 32'h0,
            0, 0
        );


        // -------------------------------------------------
        // 2. SB TESTS - ALL FOUR BYTE LANES
        // -------------------------------------------------

        check_request(
            "SB offset 0",
            0, 1, `FUNCT3_SB,
            32'h1000, 32'h123456AB,
            1, 1, 8'h00, 4'b0001, 32'h000000AB,
            0, 0
        );

        check_request(
            "SB offset 1",
            0, 1, `FUNCT3_SB,
            32'h1001, 32'h123456AB,
            1, 1, 8'h00, 4'b0010, 32'h0000AB00,
            0, 0
        );

        check_request(
            "SB offset 2",
            0, 1, `FUNCT3_SB,
            32'h1002, 32'h123456AB,
            1, 1, 8'h00, 4'b0100, 32'h00AB0000,
            0, 0
        );

        check_request(
            "SB offset 3",
            0, 1, `FUNCT3_SB,
            32'h1003, 32'h123456AB,
            1, 1, 8'h00, 4'b1000, 32'hAB000000,
            0, 0
        );


        // -------------------------------------------------
        // 3. SH TESTS - BOTH ALIGNED POSITIONS
        // -------------------------------------------------

        check_request(
            "SH offset 0",
            0, 1, `FUNCT3_SH,
            32'h1000, 32'h123456AB,
            1, 1, 8'h00, 4'b0011, 32'h000056AB,
            0, 0
        );

        check_request(
            "SH offset 2",
            0, 1, `FUNCT3_SH,
            32'h1002, 32'h123456AB,
            1, 1, 8'h00, 4'b1100, 32'h56AB0000,
            0, 0
        );


        // -------------------------------------------------
        // 4. SW TEST
        // -------------------------------------------------

        check_request(
            "SW aligned",
            0, 1, `FUNCT3_SW,
            32'h1000, 32'h123456AB,
            1, 1, 8'h00, 4'b1111, 32'h123456AB,
            0, 0
        );


        // -------------------------------------------------
        // 5. MISALIGNED ACCESS TESTS
        // -------------------------------------------------

        check_request(
            "SH misaligned offset 1",
            0, 1, `FUNCT3_SH,
            32'h1001, 32'h123456AB,
            0, 0, 8'h00, 4'b0000, 32'h0,
            1, 0
        );

        check_request(
            "SH misaligned offset 3",
            0, 1, `FUNCT3_SH,
            32'h1003, 32'h123456AB,
            0, 0, 8'h00, 4'b0000, 32'h0,
            1, 0
        );

        check_request(
            "SW misaligned offset 1",
            0, 1, `FUNCT3_SW,
            32'h1001, 32'h123456AB,
            0, 0, 8'h00, 4'b0000, 32'h0,
            1, 0
        );

        check_request(
            "SW misaligned offset 2",
            0, 1, `FUNCT3_SW,
            32'h1002, 32'h123456AB,
            0, 0, 8'h00, 4'b0000, 32'h0,
            1, 0
        );

        check_request(
            "SW misaligned offset 3",
            0, 1, `FUNCT3_SW,
            32'h1003, 32'h123456AB,
            0, 0, 8'h00, 4'b0000, 32'h0,
            1, 0
        );


        // -------------------------------------------------
        // 6. LOAD REQUEST TESTS
        // -------------------------------------------------

        check_request(
            "LB request",
            1, 0, `FUNCT3_LB,
            32'h1001, 32'h0,
            1, 0, 8'h00, 4'b0000, 32'h0,
            0, 0
        );

        check_request(
            "LH request",
            1, 0, `FUNCT3_LH,
            32'h1002, 32'h0,
            1, 0, 8'h00, 4'b0000, 32'h0,
            0, 0
        );

        check_request(
            "LW request",
            1, 0, `FUNCT3_LW,
            32'h1000, 32'h0,
            1, 0, 8'h00, 4'b0000, 32'h0,
            0, 0
        );

        check_request(
            "LBU request",
            1, 0, `FUNCT3_LBU,
            32'h1003, 32'h0,
            1, 0, 8'h00, 4'b0000, 32'h0,
            0, 0
        );

        check_request(
            "LHU request",
            1, 0, `FUNCT3_LHU,
            32'h1002, 32'h0,
            1, 0, 8'h00, 4'b0000, 32'h0,
            0, 0
        );


        // -------------------------------------------------
        // 7. LOAD MISALIGNMENT TESTS
        // -------------------------------------------------

        check_request(
            "LH misaligned",
            1, 0, `FUNCT3_LH,
            32'h1001, 32'h0,
            0, 0, 8'h00, 4'b0000, 32'h0,
            1, 0
        );

        check_request(
            "LW misaligned",
            1, 0, `FUNCT3_LW,
            32'h1002, 32'h0,
            0, 0, 8'h00, 4'b0000, 32'h0,
            1, 0
        );


        // -------------------------------------------------
        // 8. INVALID FUNCT3 TESTS
        // -------------------------------------------------

        check_request(
            "Invalid load funct3",
            1, 0, 3'b011,
            32'h1000, 32'h0,
            0, 0, 8'h00, 4'b0000, 32'h0,
            0, 1
        );

        check_request(
            "Invalid store funct3",
            0, 1, 3'b111,
            32'h1000, 32'h123456AB,
            0, 0, 8'h00, 4'b0000, 32'h0,
            0, 1
        );


        // -------------------------------------------------
        // 9. SIMULTANEOUS READ AND WRITE
        // -------------------------------------------------

        check_request(
            "Simultaneous read and write",
            1, 1, `FUNCT3_LW,
            32'h1000, 32'h123456AB,
            0, 0, 8'h00, 4'b0000, 32'h0,
            0, 1
        );


        // -------------------------------------------------
        // 10. LOAD DATA FORMATTING TESTS
        // -------------------------------------------------

        // Memory word = 0x80AB5678

        check_load_data(
            "LB lane 0",
            32'h80AB5678, `FUNCT3_LB, 2'b00
        );

        check_load_data(
            "LB lane 1",
            32'h80AB5678, `FUNCT3_LB, 2'b01
        );

        check_load_data(
            "LB lane 2",
            32'h80AB5678, `FUNCT3_LB, 2'b10
        );

        check_load_data(
            "LB lane 3 sign extension",
            32'h80AB5678, `FUNCT3_LB, 2'b11
        );

        check_load_data(
            "LBU lane 3 zero extension",
            32'h80AB5678, `FUNCT3_LBU, 2'b11
        );

        check_load_data(
            "LH lower half",
            32'h80AB5678, `FUNCT3_LH, 2'b00
        );

        check_load_data(
            "LH upper half sign extension",
            32'h80AB5678, `FUNCT3_LH, 2'b10
        );

        check_load_data(
            "LHU upper half zero extension",
            32'h80AB5678, `FUNCT3_LHU, 2'b10
        );

        check_load_data(
            "LW full word",
            32'h80AB5678, `FUNCT3_LW, 2'b00
        );


        // -------------------------------------------------
        // 11. RANDOM STORE TESTS
        // -------------------------------------------------

        repeat (1000) begin : RANDOM_STORE

            logic [1:0] offset;
            logic [31:0] random_data;
            logic [31:0] random_addr;
            logic [2:0] operation;

            offset      = $urandom_range(0,3);
            random_data = $urandom;
            random_addr = 32'h00001000 + offset;

            operation = $urandom_range(0,2);

            case (operation)

                0: begin

                    check_request(
                        "Random SB",
                        0, 1, `FUNCT3_SB,
                        random_addr, random_data,
                        1, 1, 8'h00,
                        (4'b0001 << offset),
                        ({24'b0, random_data[7:0]} << (8*offset)),
                        0, 0
                    );

                end

                1: begin

                    random_addr = 32'h00001000 +
                                  (offset[1] ? 2 : 0);

                    check_request(
                        "Random SH",
                        0, 1, `FUNCT3_SH,
                        random_addr, random_data,
                        1, 1, 8'h00,
                        (offset[1] ? 4'b1100 : 4'b0011),
                        ({16'b0, random_data[15:0]} <<
                         (8*(offset[1] ? 2 : 0))),
                        0, 0
                    );

                end

                2: begin

                    check_request(
                        "Random SW",
                        0, 1, `FUNCT3_SW,
                        32'h00001000, random_data,
                        1, 1, 8'h00,
                        4'b1111, random_data,
                        0, 0
                    );

                end

            endcase

            random_tests++;

        end


        // -------------------------------------------------
        // FINAL REPORT
        // -------------------------------------------------

        $display("\n==================================");
        $display("         LSU TEST SUMMARY");
        $display("==================================");

        $display("Total tests  : %0d", total_tests);
        $display("Passed tests : %0d", passed_tests);
        $display("Failed tests : %0d", failed_tests);
        $display("Random tests : %0d", random_tests);

        $display("\nFunctional Coverage:");
        $display("Coverage = %0.2f%%", cov.get_coverage());

        if (failed_tests == 0) begin
            $display("\nALL FUNCTIONAL TESTS PASSED");
        end
        else begin
            $display("\nTESTBENCH FAILED");
        end

        $finish;

    end

endmodule
