
`timescale 1ns/1ps

`include "../../rtl/includes/riscv_defines.svh"

module tb_branch_comparator;

    // --------------------------------------------------
    // DUT Signals
    // --------------------------------------------------
    logic [31:0] rs1_data;
    logic [31:0] rs2_data;
    logic [2:0]  funct3;
    logic        branch_taken;

    logic expected;

    integer total_tests = 0;
    integer errors = 0;

    integer i;
    integer seed;
    integer random_branch;
    integer dummy_seed;

    logic [31:0] random_a;
    logic [31:0] random_b;
    logic [2:0] random_funct3;

    // --------------------------------------------------
    // DUT Instantiation
    // --------------------------------------------------
    branch_comparator dut (
        .rs1_data     (rs1_data),
        .rs2_data     (rs2_data),
        .funct3       (funct3),
        .branch_taken (branch_taken)
    );

    // --------------------------------------------------
    // Reference Model
    // --------------------------------------------------
    function automatic logic reference_result(
        input logic [31:0] a,
        input logic [31:0] b,
        input logic [2:0] f3
    );

        case (f3)
            `BR_BEQ:  reference_result = (a == b);
            `BR_BNE:  reference_result = (a != b);

            `BR_BLT:  reference_result =
                      ($signed(a) < $signed(b));

            `BR_BGE:  reference_result =
                      ($signed(a) >= $signed(b));

            `BR_BLTU: reference_result = (a < b);
            `BR_BGEU: reference_result = (a >= b);

            default:  reference_result = 1'b0;
        endcase

    endfunction

    // --------------------------------------------------
    // Functional Coverage
    // --------------------------------------------------
    covergroup branch_cg;

        // Coverage of all six branch instructions
        cp_funct3: coverpoint funct3 {
            bins BEQ  = {`BR_BEQ};
            bins BNE  = {`BR_BNE};
            bins BLT  = {`BR_BLT};
            bins BGE  = {`BR_BGE};
            bins BLTU = {`BR_BLTU};
            bins BGEU = {`BR_BGEU};
           ignore_bins unsupported = {3'b010, 3'b011};
        }

        // Coverage of branch decision
        cp_branch_taken: coverpoint branch_taken {
            bins NOT_TAKEN = {1'b0};
            bins TAKEN     = {1'b1};
        }

        // Every branch instruction must produce both outcomes
        branch_outcome_cross:
            cross cp_funct3, cp_branch_taken;

        // Operand relationship coverage
        cp_operand_relation: coverpoint
            (rs1_data == rs2_data) {
                bins EQUAL     = {1'b1};
                bins NOT_EQUAL = {1'b0};
            }

    endgroup

    branch_cg branch_cov = new();

    // --------------------------------------------------
    // Test Task
    // --------------------------------------------------
    task automatic check_case(
        input logic [31:0] a,
        input logic [31:0] b,
        input logic [2:0] f3,
        input string test_name
    );

        begin
            rs1_data = a;
            rs2_data = b;
            funct3   = f3;

            expected = reference_result(a, b, f3);
            #1;

            total_tests++;

            // Compare DUT output with expected output
            if (branch_taken !== expected) begin

                errors++;

                $display(
                    "[FAIL] %s | funct3=%03b rs1=%08h rs2=%08h expected=%b actual=%b",
                    test_name, f3, a, b, expected, branch_taken
                );

            end

            // Sample functional coverage
            branch_cov.sample();

        end

    endtask

    // --------------------------------------------------
    // Main Test Sequence
    // --------------------------------------------------
    initial begin

        $display("==============================================");
        $display("     BRANCH COMPARATOR VERIFICATION START");
        $display("==============================================");

        // ==============================================
        // 1. BEQ and BNE Directed Tests
        // ==============================================

        check_case(32'd0, 32'd0, `BR_BEQ, "BEQ equal");
        check_case(32'd10, 32'd20, `BR_BEQ, "BEQ unequal");

        check_case(32'd10, 32'd10, `BR_BNE, "BNE equal");
        check_case(32'd10, 32'd20, `BR_BNE, "BNE unequal");

        // ==============================================
        // 2. Signed Comparison Tests
        // ==============================================

        check_case(32'hFFFFFFFF, 32'd1,
                   `BR_BLT, "BLT -1 < +1");

        check_case(32'd1, 32'hFFFFFFFF,
                   `BR_BLT, "BLT +1 < -1 false");

        check_case(32'h80000000, 32'h7FFFFFFF,
                   `BR_BLT, "BLT MIN < MAX");

        check_case(32'h7FFFFFFF, 32'h80000000,
                   `BR_BLT, "BLT MAX < MIN false");

        check_case(32'd1, 32'hFFFFFFFF,
                   `BR_BGE, "BGE +1 >= -1");

        check_case(32'hFFFFFFFF, 32'd1,
                   `BR_BGE, "BGE -1 >= +1 false");

        // ==============================================
        // 3. Unsigned Comparison Tests
        // ==============================================

        check_case(32'd1, 32'hFFFFFFFF,
                   `BR_BLTU, "BLTU 1 < UINT_MAX");

        check_case(32'hFFFFFFFF, 32'd1,
                   `BR_BLTU, "BLTU UINT_MAX < 1 false");

        check_case(32'h80000000, 32'h7FFFFFFF,
                   `BR_BLTU, "BLTU high bit set");

        check_case(32'h7FFFFFFF, 32'h80000000,
                   `BR_BLTU, "BLTU high bit clear");

        check_case(32'hFFFFFFFF, 32'd1,
                   `BR_BGEU, "BGEU UINT_MAX >= 1");

        check_case(32'd1, 32'hFFFFFFFF,
                   `BR_BGEU, "BGEU 1 >= UINT_MAX false");

        // ==============================================
        // 4. Explicit Taken and Not-Taken Tests
        // ==============================================

        check_case(32'd5, 32'd5, `BR_BEQ, "BEQ taken");
        check_case(32'd5, 32'd6, `BR_BEQ, "BEQ not taken");

        check_case(32'd5, 32'd6, `BR_BNE, "BNE taken");
        check_case(32'd5, 32'd5, `BR_BNE, "BNE not taken");

        check_case(32'd5, 32'd6, `BR_BLT, "BLT taken");
        check_case(32'd6, 32'd5, `BR_BLT, "BLT not taken");

        check_case(32'd6, 32'd5, `BR_BGE, "BGE taken");
        check_case(32'd5, 32'd6, `BR_BGE, "BGE not taken");

        check_case(32'd5, 32'd6, `BR_BLTU, "BLTU taken");
        check_case(32'd6, 32'd5, `BR_BLTU, "BLTU not taken");

        check_case(32'd6, 32'd5, `BR_BGEU, "BGEU taken");
        check_case(32'd5, 32'd6, `BR_BGEU, "BGEU not taken");

        // ==============================================
        // 5. Unsupported funct3 Tests
        // ==============================================

        check_case(32'd10, 32'd20, 3'b010,
                   "Unsupported funct3 010");

        check_case(32'd10, 32'd20, 3'b011,
                   "Unsupported funct3 011");

        // ==============================================
        // 6. Random Testing - 10,000 Cases
        // ==============================================

        seed = 32'h5A17C0DE;
        dummy_seed = $urandom(seed);

        for (i = 0; i < 10000; i++) begin

            random_branch = $urandom_range(0, 5);

            case (random_branch)
                0: random_funct3 = `BR_BEQ;
                1: random_funct3 = `BR_BNE;
                2: random_funct3 = `BR_BLT;
                3: random_funct3 = `BR_BGE;
                4: random_funct3 = `BR_BLTU;
                5: random_funct3 = `BR_BGEU;
                default: random_funct3 = `BR_BEQ;
            endcase

            random_a = $urandom;
            random_b = $urandom;

            // Force equal operands every tenth iteration
            if ((i % 10) == 0)
                random_b = random_a;

            check_case(
                random_a,
                random_b,
                random_funct3,
                "Random test"
            );

        end

        // ==============================================
        // 7. Verification Summary
        // ==============================================

        $display("");
        $display("==============================================");
        $display("             COVERAGE REPORT");
        $display("==============================================");

        $display("Functional Coverage = %0.2f%%",
                 branch_cov.get_coverage());

        $display("");
        $display("Total Tests : %0d", total_tests);
        $display("Errors      : %0d", errors);

        $display("==============================================");

        if (errors == 0)
            $display("[PASS] All tests passed.");
        else
            $display("[FAIL] Verification failed.");

        $display("==============================================");

        $finish;

    end

endmodule
