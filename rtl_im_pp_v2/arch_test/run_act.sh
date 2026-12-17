#!/bin/bash
# Parallel ACT4 runner (same as sc_v2/arch_test/run_act.sh, adapted for riscv_pipeline + mbox).
# usage: [JOBS=2] [IB=16] ./run_act.sh <riscv-arch-test dir> [config-name]
set -u
ACT=${1:?usage: run_act.sh <riscv-arch-test dir> [config-name]}
NAME=${2:-saabi-rv32i-zmmul}
HERE="$(cd "$(dirname "$0")" && pwd)"
RTL=${RTL:-$HERE/../rtl/core}
MBOX=${MBOX:-$HERE/../rtl/mbox}
INC=${INC:-$HERE/../rtl/includes}
ELFS="$ACT/work/$NAME/elfs"
OUT="$HERE/results/$NAME"
JOBS=${JOBS:-2}
IB=${IB:-16}
LIMIT=$(( 1 << (IB + 2) ))
[ -z "${RESUME:-}" ] && rm -rf "$OUT"
mkdir -p "$OUT/hex" "$OUT/logs"

iverilog -g2012 -P tb_act.IB=$IB -I "$INC" -I "$RTL" -o "$OUT/act.vvp" \
  "$HERE/tb_act.sv" "$RTL"/*.sv "$MBOX"/*.sv || exit 1

run_one() {
  elf=$1; n=$(echo "${elf#$ELFS/}" | sed 's|/|__|g; s|\.elf$||')
  if [ -n "${RESUME:-}" ] && grep -q ACT_RESULT "$OUT/logs/$n.log" 2>/dev/null; then
    echo "$n $(grep ACT_RESULT "$OUT/logs/$n.log" | head -1)"; return; fi
  end=$(riscv32-unknown-elf-nm "$elf" | awk '$3=="_end"{print $1}')
  if [ -n "$end" ] && [ $((16#$end)) -gt $LIMIT ]; then echo "$n TOOBIG _end=0x$end"; return; fi
  riscv32-unknown-elf-objcopy -O verilog --verilog-data-width=4 "$elf" "$OUT/hex/$n.hex" 2>"$OUT/logs/$n.objcopy" || { echo "$n BUILDFAIL"; return; }
  res=$(timeout ${TMO:-900} vvp "$OUT/act.vvp" +HEX="$OUT/hex/$n.hex" +DHEX="$OUT/hex/$n.hex" 2>&1 | tee "$OUT/logs/$n.log" | grep ACT_RESULT | head -1)
  echo "$n ${res:-NORESULT}"
}
export -f run_one; export OUT LIMIT ELFS RESUME TMO

TOTAL=$(find "$ELFS" -name '*.elf' | wc -l)
echo "Running $TOTAL tests, $JOBS at a time (IB=$IB)..."
find "$ELFS" -name '*.elf' | sort | xargs -P "$JOBS" -I{} bash -c 'run_one {}' | tee "$OUT/summary.raw"
sort "$OUT/summary.raw" > "$OUT/summary.txt"
echo "PASS:      $(grep -c 'ACT_RESULT PASS' "$OUT/summary.txt")"
echo "FAIL:      $(grep -c 'ACT_RESULT FAIL' "$OUT/summary.txt")"
echo "TIMEOUT:   $(grep -c 'ACT_RESULT TIMEOUT' "$OUT/summary.txt")"
echo "TOOBIG:    $(grep -c TOOBIG "$OUT/summary.txt")   (image larger than memory; raise IB)"
echo "OTHER:     $(grep -v -e ACT_RESULT -e TOOBIG "$OUT/summary.txt" | wc -l)"
echo "Full list: $OUT/summary.txt   Logs: $OUT/logs/"
