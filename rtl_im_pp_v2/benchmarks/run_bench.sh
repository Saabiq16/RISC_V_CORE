#!/bin/bash
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"; cd "$HERE"
RTL=${RTL:-$HERE/../rtl/core}
MBOX=${MBOX:-$HERE/../rtl/mbox}
INC=${INC:-$HERE/../rtl/includes}
IB=${IB:-14}
T=riscv32-unknown-elf
mkdir -p build results

python3 gen_data.py build >/dev/null
python3 gen_extra_data.py build >/dev/null

iverilog -g2012 -P tb_bench.IB=$IB -I "$INC" -I "$RTL" \
  -o build/bench.vvp tb_bench.sv "$RTL"/*.sv "$MBOX"/*.sv 2> >(grep -v 'sorry:' >&2)

build() { # src, march, extra, outprefix
  $T-gcc -march=$2 -mabi=ilp32 -nostdlib -nostartfiles -mno-relax $3 -x assembler-with-cpp -I. -Ibuild \
         -Wl,--no-relax,-Ttext=0x0,-Tdata=0x4000,-melf32lriscv "$1.S" -o "build/$4.elf"
  $T-objcopy -O verilog --verilog-data-width=4 "build/$4.elf" "build/$4.hex"
}

run_one() { # label, src, march, extra, outprefix
  build "$2" "$3" "$4" "$5"
  line=$(vvp build/bench.vvp +HEX="build/$5.hex" +DHEX="build/$5.hex" | grep ^BENCH)
  st=$(echo "$line" | awk '{print $2}')
  g() { echo "$line" | sed -n "s/.* $1=\([0-9]*\).*/\1/p"; }
  I=$(g instr); C=$(g cycles)
  cpi=$(python3 -c "print(f'{$C/$I:.3f}' if $I else 'n/a')")
  printf "%-22s %-5s %8s %8s %6s %6s %6s %8s %6s %6s %9s %9s %8s\n" \
    "$1" "$st" "$I" "$C" "$cpi" "$(g loads)" "$(g stores)" "$(g branches)" "$(g taken)" "$(g jumps)" "$(g lu_stalls)" "$(g mb_stalls)" "$(g mbox_ops)"
  echo "$1,$st,$I,$C,$cpi,$(g loads),$(g stores),$(g branches),$(g taken),$(g jumps),$(g lu_stalls),$(g mb_stalls),$(g mbox_ops),$(g wb_conflict)" >> "$CSV"
}

CSV=results/bench_results.csv
echo "benchmark,status,instructions,cycles,CPI,loads,stores,branches,taken,jumps,lu_stalls,mb_stalls,mbox_ops,wb_conflict" > "$CSV"
printf "%-22s %-5s %8s %8s %6s %6s %6s %8s %6s %6s %9s %9s %8s\n" \
  benchmark status instr cycles CPI loads stores branches taken jumps lu_stalls mb_stalls mbox_ops

for k in bubble matmul fir crc; do
  run_one "$k" "$k" rv32i "" "$k"
done
for k in matmul fir; do
  run_one "${k}_hw" "$k" rv32i_zmmul "-DHWMUL" "${k}_hw"
done
run_one mix_dsp_mac          mix_dsp_mac          rv32i_zmmul "" mix_dsp_mac
run_one mix_feistel_crc_prng mix_feistel_crc_prng rv32i_zmmul "" mix_feistel_crc_prng

echo "Results: $HERE/$CSV"
