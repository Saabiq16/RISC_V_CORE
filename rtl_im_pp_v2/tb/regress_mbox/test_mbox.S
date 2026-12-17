.section .text
.globl _start

_start:

    # ------------------------------------------------
    # Initialize operands
    # ------------------------------------------------
    li x1, 10
    li x2, 3

    # ------------------------------------------------
    # TEST 1: Back-to-back independent multiplications
    # ------------------------------------------------
    mul x5, x1, x2       # Expected: x5 = 30
    mul x6, x1, x1       # Expected: x6 = 100
    mul x7, x2, x2       # Expected: x7 = 9

    # ------------------------------------------------
    # TEST 2: Immediate RAW dependency
    # ------------------------------------------------
    mul x12, x1, x2      # Expected: x12 = 30
    add x13, x12, x2     # Expected: x13 = 33
                         # ADD immediately uses MUL result

    # ------------------------------------------------
    # TEST 3: Dependent multiplications
    # ------------------------------------------------
    mul x14, x1, x2      # Expected: x14 = 30
    mul x15, x14, x2     # Expected: x15 = 90
                         # Second MUL uses first MUL result

    # ------------------------------------------------
    # TEST 4: Normal ALU operation after multiplications
    # ------------------------------------------------
    add x16, x5, x6      # Expected: x16 = 130
    sub x19, x6, x7      # Expected: x19 = 91

    # ------------------------------------------------
    # TEST 5: Store and load a multiplication result
    # ------------------------------------------------
    sw x15, 0(x0)
    lw x17, 0(x0)        # Expected: x17 = 90

    # ------------------------------------------------
    # TEST 6: Branch after multiplication and load
    # ------------------------------------------------
    beq x17, x15, pass

    li x18, 1            # Failure marker
    j finish

pass:
    li x18, 0            # Success marker

finish:
    j finish             # Stop execution in an infinite loop
