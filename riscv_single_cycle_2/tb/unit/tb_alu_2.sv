
`timescale 1ns/1ps

`include "../includes/riscv_defines.svh"

module tb_alu;

    // DUT inputs
    logic [31:0] a;
    logic [31:0] b;
    logic [3:0]  alu_op;

    // DUT output
    logic [31:0] result;

    // Expected result
    logic [31:0] expected;

    integer total_tests  = 0;
    integer passed_tests = 0;
    integer failed_tests = 0;

    integer i;
    integer seed = 12345;
    integer random_op;

    // --------------------------------------------------
    // DUT INSTANTIATION
    // --------------------------------------------------

    alu uut (
        .a      (a),
        .b      (b),
        .alu_op (alu_op),
        .result (result)
    );

    // --------------------------------------------------
    // REFERENCE MODEL
    // --------------------------------------------------

    function automatic logic [31:0] reference_result(
        input logic [31:0] op_a,
        input logic [31:0] op_b,
        input logic [3:0]  operation
    );

        begin
            case (operation)

                `ALU_ADD:
                    reference_result = op_a + op_b;

                `ALU_SUB:
                    reference_result = op_a - op_b;

                `ALU_SLL:
                    reference_result = op_a << op_b[4:0];

                `ALU_SLT:
                    reference_result =
                        ($signed(op_a) < $signed(op_b)) ? 32'd1 : 32'd0;

                `ALU_SLTU:
                    reference_result =
                        (op_a < op_b) ? 32'd1 : 32'd0;

                `ALU_XOR:
                    reference_result = op_a ^ op_b;

                `ALU_SRL:
                    reference_result = op_a >> op_b[4:0];

                `ALU_SRA:
                    reference_result = $signed(op_a) >>> op_b[4:0];

                `ALU_OR:
                    reference_result = op_a | op_b;

                `ALU_AND:
                    reference_result = op_a & op_b;

                `ALU_LUI:
                    reference_result = op_b;

                default:
                    reference_result = 32'd0;

            endcase
        end

    endfunction

    // --------------------------------------------------
    // FUNCTIONAL COVERAGE
    // --------------------------------------------------

    covergroup alu_coverage;

        cp_alu_operation: coverpoint alu_op {

            bins ADD  = {`ALU_ADD};
            bins SUB  = {`ALU_SUB};
            bins SLL  = {`ALU_SLL};
            bins SLT  = {`ALU_SLT};
            bins SLTU = {`ALU_SLTU};
            bins XOR  = {`ALU_XOR};
            bins SRL  = {`ALU_SRL};
            bins SRA  = {`ALU_SRA};
            bins OR   = {`ALU_OR};
            bins AND  = {`ALU_AND};
            bins LUI  = {`ALU_LUI};

            ignore_bins unsupported = {
                4'b1011, 4'b1100, 4'b1101, 4'b1110, 4'b1111
            };
        }

        cp_result: coverpoint result {

            bins zero     = {32'h00000000};
            bins one      = {32'h00000001};
            bins all_ones = {32'hFFFFFFFF};

            bins positive = {[32'h00000002:32'h7FFFFFFF]};
            bins negative = {[32'h80000000:32'hFFFFFFFE]};
        }

        cp_operand_relation: coverpoint (a == b) {

            bins equal     = {1'b1};
            bins different = {1'b0};
        }

        operation_result_cross:
            cross cp_alu_operation, cp_result {

            // SLT and SLTU can only produce 0 or 1.
            ignore_bins slt_impossible =
                binsof(cp_alu_operation) intersect {`ALU_SLT}
                &&
                (
                    binsof(cp_result.all_ones) ||
                    binsof(cp_result.positive) ||
                    binsof(cp_result.negative)
                );

            ignore_bins sltu_impossible =
                binsof(cp_alu_operation) intersect {`ALU_SLTU}
                &&
                (
                    binsof(cp_result.all_ones) ||
                    binsof(cp_result.positive) ||
                    binsof(cp_result.negative)
                );
        }

    endgroup

    alu_coverage alu_cov = new();

    // --------------------------------------------------
    // TEST TASK
    // --------------------------------------------------

    task automatic check_case(
        input logic [31:0] test_a,
        input logic [31:0] test_b,
        input logic [3:0]  test_op
    );

        begin

            a      = test_a;
            b      = test_b;
            alu_op = test_op;

            expected = reference_result(test_a, test_b, test_op);

            // Wait for combinational logic to settle
            #1;

            total_tests++;

            if (result !== expected) begin

                failed_tests++;

                $display(
                    "FAIL | OP=%b | A=%h | B=%h | EXPECTED=%h | ACTUAL=%h",
                    test_op, test_a, test_b, expected, result
                );

            end
            else begin

                passed_tests++;

            end

            alu_cov.sample();

        end

    endtask

    // --------------------------------------------------
    // MAIN TEST SEQUENCE
    // --------------------------------------------------

    initial begin

        $display("----------------------------------------");
        $display("          ALU TESTBENCH STARTED");
        $display("----------------------------------------");

        a = 32'd0;
        b = 32'd0;
        alu_op = 4'd0;

        // ==============================================
        // ADD
        // ==============================================

        $display("\nTesting ADD");

        check_case(32'd0, 32'd0, `ALU_ADD);
        check_case(32'd1, 32'd0, `ALU_ADD);
        check_case(32'hFFFFFFFF, 32'd0, `ALU_ADD);
        check_case(32'd2, 32'd0, `ALU_ADD);
        check_case(32'h80000000, 32'd0, `ALU_ADD);

        // ==============================================
        // SUB
        // ==============================================

        $display("\nTesting SUB");

        check_case(32'd0, 32'd0, `ALU_SUB);
        check_case(32'd1, 32'd0, `ALU_SUB);
        check_case(32'd0, 32'd1, `ALU_SUB);
        check_case(32'd2, 32'd0, `ALU_SUB);
        check_case(32'd0, 32'h80000000, `ALU_SUB);

        // ==============================================
        // SLL
        // ==============================================

        $display("\nTesting SLL");

        check_case(32'd0, 32'd1, `ALU_SLL);
        check_case(32'd1, 32'd0, `ALU_SLL);
        check_case(32'hFFFFFFFF, 32'd0, `ALU_SLL);
        check_case(32'd1, 32'd1, `ALU_SLL);
        check_case(32'h80000000, 32'd0, `ALU_SLL);

        // ==============================================
        // SLT
        // ==============================================

        $display("\nTesting SLT");

        check_case(32'd2, 32'd1, `ALU_SLT);
        check_case(32'd1, 32'd2, `ALU_SLT);
        check_case(32'hFFFFFFFF, 32'd1, `ALU_SLT);
        check_case(32'h80000000, 32'h7FFFFFFF, `ALU_SLT);

        // ==============================================
        // SLTU
        // ==============================================

        $display("\nTesting SLTU");

        check_case(32'd2, 32'd1, `ALU_SLTU);
        check_case(32'd1, 32'd2, `ALU_SLTU);
        check_case(32'hFFFFFFFF, 32'd1, `ALU_SLTU);
        check_case(32'h80000000, 32'h7FFFFFFF, `ALU_SLTU);

        // ==============================================
        // XOR
        // ==============================================

        $display("\nTesting XOR");

        check_case(32'd0, 32'd0, `ALU_XOR);
        check_case(32'd1, 32'd0, `ALU_XOR);
        check_case(32'hFFFFFFFF, 32'd0, `ALU_XOR);
        check_case(32'd2, 32'd0, `ALU_XOR);
        check_case(32'h80000000, 32'd0, `ALU_XOR);

        // ==============================================
        // SRL
        // ==============================================

        $display("\nTesting SRL");

        check_case(32'd0, 32'd1, `ALU_SRL);
        check_case(32'd2, 32'd1, `ALU_SRL);
        check_case(32'hFFFFFFFF, 32'd0, `ALU_SRL);
        check_case(32'd2, 32'd0, `ALU_SRL);
        check_case(32'h80000000, 32'd0, `ALU_SRL);

        // ==============================================
        // SRA
        // ==============================================

        $display("\nTesting SRA");

        check_case(32'd0, 32'd1, `ALU_SRA);
        check_case(32'd2, 32'd1, `ALU_SRA);
        check_case(32'hFFFFFFFF, 32'd0, `ALU_SRA);
        check_case(32'd2, 32'd0, `ALU_SRA);
        check_case(32'h80000000, 32'd0, `ALU_SRA);

        // ==============================================
        // OR
        // ==============================================

        $display("\nTesting OR");

        check_case(32'd0, 32'd0, `ALU_OR);
        check_case(32'd1, 32'd0, `ALU_OR);
        check_case(32'hFFFFFFFF, 32'd0, `ALU_OR);
        check_case(32'd2, 32'd0, `ALU_OR);
        check_case(32'h80000000, 32'd0, `ALU_OR);

        // ==============================================
        // AND
        // ==============================================

        $display("\nTesting AND");

        check_case(32'd0, 32'hFFFFFFFF, `ALU_AND);
        check_case(32'd1, 32'd1, `ALU_AND);
        check_case(32'hFFFFFFFF, 32'hFFFFFFFF, `ALU_AND);
        check_case(32'd2, 32'd2, `ALU_AND);
        check_case(32'h80000000, 32'h80000000, `ALU_AND);

        // ==============================================
        // LUI
        // ==============================================

        $display("\nTesting LUI");

        check_case(32'd0, 32'd0, `ALU_LUI);
        check_case(32'd0, 32'd1, `ALU_LUI);
        check_case(32'd0, 32'hFFFFFFFF, `ALU_LUI);
        check_case(32'd0, 32'd2, `ALU_LUI);
        check_case(32'd0, 32'h80000000, `ALU_LUI);

        // ==============================================
        // RANDOM TESTING
        // ==============================================

        $display("\nStarting 10000 random tests");

        for (i = 0; i < 10000; i = i + 1) begin

            random_op = $urandom_range(0, 10);

            check_case(
                $random(seed),
                $random(seed),
                random_op[3:0]
            );

        end

        // ==============================================
        // FINAL SUMMARY
        // ==============================================

        $display("\n----------------------------------------");
        $display("               TEST SUMMARY");
        $display("----------------------------------------");

        $display("Total Tests  : %0d", total_tests);
        $display("Passed Tests : %0d", passed_tests);
        $display("Failed Tests : %0d", failed_tests);

        $display(
            "Functional Coverage: %0.2f%%",
            alu_cov.get_coverage()
        );

        if (failed_tests == 0)
            $display("\nALL ALU TESTS PASSED");
        else
            $display("\nALU TESTING FAILED");

        $display("----------------------------------------");

        $finish;

    end

endmodule
