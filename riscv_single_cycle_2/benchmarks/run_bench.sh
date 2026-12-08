#!/bin/bash
# usage: ./run_bench.sh            builds every kernel (software multiply) and runs it on the RTL
# Needs on PATH: riscv64-unknown-elf-gcc/as/ld/objcopy, python3, iverilog+vvp (version 12).
# HW=1 ./run_bench.sh   also assembles the -DHWMUL (mul instruction) variants; they need a core with M.
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"; cd "$HERE"
RTL=${RTL:-$HERE/../rtl/core}; INC=${INC:-$HERE/../rtl/includes}; IB=${IB:-14}
T=riscv64-unknown-elf; mkdir -p build results
python3 gen_data.py build >/dev/null
iverilog -g2012 -P tb_bench.IB=$IB -I "$INC" -o build/bench.vvp tb_bench.sv "$RTL"/*.sv 2>/dev/null

build() {  # name, march, extra, outprefix
  $T-gcc -march=$2 -mabi=ilp32 -nostdlib -nostartfiles -mno-relax $3 -x assembler-with-cpp -I. -Ibuild \
         -Wl,--no-relax,-Ttext=0x0,-Tdata=0x4000,-melf32lriscv $1.S -o build/$4.elf
  $T-objcopy -O verilog --verilog-data-width=4 build/$4.elf build/$4.hex
  $T-objdump -d build/$4.elf > build/$4.dis
}
CSV=results/bench_results.csv
echo "benchmark,status,instructions,cycles,CPI,loads,stores,branches,taken_branches,jumps,load_use_pairs" > $CSV
printf "%-12s %-5s %8s %8s %6s %6s %6s %8s %6s %6s %9s\n" benchmark status instr cycles CPI loads stores branches taken jumps load_use
for k in bubble matmul fir crc; do
  build $k rv32i "" $k
  line=$(vvp build/bench.vvp +HEX=build/$k.hex +DHEX=build/$k.hex | grep ^BENCH)
  st=$(echo $line | awk '{print $2}')
  g() { echo "$line" | sed -n "s/.* $1=\([0-9]*\).*/\1/p"; }
  I=$(g instr); C=$(g cycles)
  cpi=$(python3 -c "print(f'{$C/$I:.3f}' if $I else 'n/a')" 2>/dev/null || echo n/a)
  printf "%-12s %-5s %8s %8s %6s %6s %6s %8s %6s %6s %9s\n" $k $st $I $C $cpi $(g loads) $(g stores) $(g branches) $(g taken) $(g jumps) $(g load_use)
  echo "$k,$st,$I,$C,$cpi,$(g loads),$(g stores),$(g branches),$(g taken),$(g jumps),$(g load_use)" >> $CSV
done
if [ -n "${HW:-}" ]; then
  for k in matmul fir; do build $k rv32im "-DHWMUL" ${k}_hw && echo "built build/${k}_hw.hex (needs a core with the M extension)"; done
fi
echo "Results: $HERE/$CSV"
