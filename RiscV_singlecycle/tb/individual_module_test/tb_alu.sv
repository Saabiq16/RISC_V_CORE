`timescale 1ns/1ps
`include "riscv_defines.svh"

module tb_alu;

    // Inputs
    logic [31:0] a;
    logic [31:0] b;
    logic [3:0]  alu_op;

    // Outputs
    logic [31:0] result;
    logic        zero, negative, carry, overflow;

    // DUT instantiation
    alu uut (
        .a        (a),
        .b        (b),
        .alu_op   (alu_op),
        .result   (result),
        .zero     (zero),
        .carry    (carry),
        .negative (negative),
        .overflow (overflow)
    );

    int fail;

    // Test task
    task check;
        input [31:0] exp_result;
        input        exp_zero;
        input        exp_negative;
        input        exp_overflow;
        input        exp_carry;
        input int    test_num;
        input string operation;

        logic test_failed;

        begin
            test_failed = 0;

            $display("");
            $display("============================================================");
            $display("TEST %0d | OPERATION: %s", test_num, operation);
            $display("------------------------------------------------------------");

            $display("INPUTS");
            $display("  A       = 0x%08h (%0d)", a, a);
            $display("  B       = 0x%08h (%0d)", b, b);
            $display("  ALU_OP  = %b", alu_op);

            $display("------------------------------------------------------------");
            $display("OUTPUT COMPARISON");
            $display("  RESULT   | Expected: 0x%08h | Got: 0x%08h",
                     exp_result, result);
            $display("  ZERO     | Expected: %b          | Got: %b",
                     exp_zero, zero);
            $display("  NEGATIVE | Expected: %b          | Got: %b",
                     exp_negative, negative);
            $display("  OVERFLOW | Expected: %b          | Got: %b",
                     exp_overflow, overflow);
            $display("  CARRY    | Expected: %b          | Got: %b",
                     exp_carry, carry);

            // Compare expected and actual values
            if (result   !== exp_result  ||
                zero     !== exp_zero    ||
                negative !== exp_negative ||
                overflow !== exp_overflow ||
                carry    !== exp_carry) begin

                test_failed = 1;
            end

            $display("------------------------------------------------------------");

            if (test_failed) begin
                $display("STATUS: FAILED");
                fail = fail + 1;
            end
            else begin
                $display("STATUS: PASSED");
            end

            $display("============================================================");
        end
    endtask


    initial begin
        fail = 0;

        // -----------------------------------------------------
        // ADDITION
        // Flags are expected to remain zero for ADD.
        // -----------------------------------------------------
        a = 32'd15;
        b = 32'd10;
        alu_op = `ALU_ADD;
        #10;
        check(32'd25, 0, 0, 0, 0, 1, "ADDITION");

        a = 32'd0;
        b = 32'd0;
        alu_op = `ALU_ADD;
        #10;
        check(32'd0, 0, 0, 0, 0, 2, "ADDITION - ZERO INPUTS");

        a = 32'hFFFFFFFF;
        b = 32'd1;
        alu_op = `ALU_ADD;
        #10;
        check(32'd0, 0, 0, 0, 0, 3, "ADDITION - UINT32 WRAPAROUND");


        // -----------------------------------------------------
        // SUBTRACTION
        // -----------------------------------------------------
        a = 32'd15;
        b = 32'd11;
        alu_op = `ALU_SUB;
        #10;
        check(32'd4, 0, 0, 0, 1, 4, "SUBTRACTION - POSITIVE RESULT");

        a = 32'd10;
        b = 32'd15;
        alu_op = `ALU_SUB;
        #10;
        check(32'hFFFFFFFB, 0, 1, 0, 0, 5,
              "SUBTRACTION - NEGATIVE RESULT");


        // -----------------------------------------------------
        // LOGICAL OPERATIONS
        // -----------------------------------------------------
        a = 32'hF0F0F0F0;
        b = 32'h0F0F0F0F;
        alu_op = `ALU_AND;
        #10;
        check(32'h00000000, 0, 0, 0, 0, 6, "BITWISE AND");

        a = 32'hF0F0F0F0;
        b = 32'h0F0F0F0F;
        alu_op = `ALU_OR;
        #10;
        check(32'hFFFFFFFF, 0, 0, 0, 0, 7, "BITWISE OR");

        a = 32'hF0F0F0F0;
        b = 32'h0F0F0F0F;
        alu_op = `ALU_XOR;
        #10;
        check(32'hFFFFFFFF, 0, 0, 0, 0, 8, "BITWISE XOR");


        // -----------------------------------------------------
        // SHIFT OPERATIONS
        // -----------------------------------------------------
        a = 32'h00000001;
        b = 32'd1;
        alu_op = `ALU_SLL;
        #10;
        check(32'h00000002, 0, 0, 0, 0, 9, "SHIFT LEFT LOGICAL");

        a = 32'h80000000;
        b = 32'd1;
        alu_op = `ALU_SRL;
        #10;
        check(32'h40000000, 0, 0, 0, 0, 10, "SHIFT RIGHT LOGICAL");

        a = 32'h80000000;
        b = 32'd1;
        alu_op = `ALU_SRA;
        #10;
        check(32'hC0000000, 0, 0, 0, 0, 11,
              "SHIFT RIGHT ARITHMETIC");


        // -----------------------------------------------------
        // COMPARISON OPERATIONS
        // -----------------------------------------------------
        a = 32'hFFFFFFFF;
        b = 32'h00000001;
        alu_op = `ALU_SLT;
        #10;
        check(32'd1, 0, 0, 0, 0, 12, "SIGNED LESS THAN");

        a = 32'hFFFFFFFF;
        b = 32'h00000001;
        alu_op = `ALU_SLTU;
        #10;
        check(32'd0, 0, 0, 0, 0, 13, "UNSIGNED LESS THAN");


        // -----------------------------------------------------
        // LOAD UPPER IMMEDIATE
        // -----------------------------------------------------
        a = 32'h00000000;
        b = 32'h12345678;
        alu_op = `ALU_LUI;
        #10;
        check(32'h12345678, 0, 0, 0, 0, 14,
              "LOAD UPPER IMMEDIATE");


        // -----------------------------------------------------
        // BOUNDARY / OVERFLOW TESTS
        // -----------------------------------------------------
        a = 32'h7FFFFFFF;
        b = 32'h00000001;
        alu_op = `ALU_ADD;
        #10;
        check(32'h80000000, 0, 0, 0, 0, 15,
              "SIGNED ADD BOUNDARY");

        a = 32'h80000000;
        b = 32'h00000001;
        alu_op = `ALU_SUB;
        #10;
        check(32'h7FFFFFFF, 0, 0, 1, 1, 16,
              "SIGNED SUBTRACTION OVERFLOW");


        // -----------------------------------------------------
        // FINAL TEST SUMMARY
        // -----------------------------------------------------
        $display("");
        $display("============================================================");
        $display("              ALU VERIFICATION SUMMARY");
        $display("============================================================");
        $display("Total Tests : 16");
        $display("Passed      : %0d", 16 - fail);
        $display("Failed      : %0d", fail);

        if (fail == 0)
            $display("FINAL STATUS: ALL 16 TESTS PASSED");
        else
            $display("FINAL STATUS: %0d TEST(S) FAILED", fail);

        $display("============================================================");

        $finish;
    end

endmodule
