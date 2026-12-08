#!/bin/bash
# usage: run_regress.sh [IMEM_BITS] [DMEM_BITS]
IB=${1:-10}; DB=${2:-8}
cd "$(dirname "$0")"
sed "s/riscv_single_cycle dut/riscv_single_cycle #(.IMEM_ADDR_BITS($IB), .DMEM_ADDR_BITS($DB)) dut/" tb_regress.sv > build/tb_regress_p.sv
iverilog -g2012 -I ../../rtl/includes -o build/regress.vvp build/tb_regress_p.sv ../../rtl/core/*.sv 2>&1 | grep -v sorry
for t in test1 test2 test3 test4 test5 test6 test7 test8 test9 fibonacci array_sum; do
  vvp build/regress.vvp +HEX=build/$t.hex +EXP=exp/$t.exp | grep -E "FAIL|RESULT|STATUS" | tr '\n' ' '; echo
done
