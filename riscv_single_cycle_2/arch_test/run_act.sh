#!/bin/bash
# usage: run_act.sh <riscv-arch-test dir> [config-name]   (run from anywhere)
# Needs: iverilog/vvp, riscv64-unknown-elf-objcopy on PATH, RTL at $RTL (default: <repo>/rtl/core)
set -u
ACT=${1:?usage: run_act.sh <riscv-arch-test dir> [config-name]}
NAME=${2:-saabi-rv32i}
HERE="$(cd "$(dirname "$0")" && pwd)"
RTL=${RTL:-$HERE/../rtl/core}
INC=${INC:-$HERE/../rtl/includes}
ELFS="$ACT/work/$NAME/elfs"
OUT="$HERE/results/$NAME"
JOBS=${JOBS:-2}   # parallel simulations; each one is heavy at IB=16, raise only if RAM allows
IB=${IB:-14}   # log2(words) of BOTH memories: 14 = 64 KB. Bigger is much slower in Icarus (16 = 22 s per test).
LIMIT=$(( 1 << (IB + 2) ))
[ -z "${RESUME:-}" ] && rm -rf "$OUT"   # RESUME=1 keeps finished results and skips them
mkdir -p "$OUT/hex" "$OUT/logs"

iverilog -g2012 -P tb_act.IB=$IB -I "$INC" -o "$OUT/act.vvp" "$HERE/tb_act.sv" "$RTL"/*.sv || exit 1

run_one() {
  elf=$1; n=$(echo "${elf#$ELFS/}" | sed 's|/|__|g; s|\.elf$||')
  if [ -n "${RESUME:-}" ] && grep -q ACT_RESULT "$OUT/logs/$n.log" 2>/dev/null; then
    echo "$n $(grep ACT_RESULT "$OUT/logs/$n.log" | head -1)"; return; fi
  end=$(riscv64-unknown-elf-nm "$elf" | awk '$3=="_end"{print $1}')
  if [ -n "$end" ] && [ $((16#$end)) -gt $LIMIT ]; then echo "$n TOOBIG _end=0x$end"; return; fi
  riscv64-unknown-elf-objcopy -O verilog --verilog-data-width=4 "$elf" "$OUT/hex/$n.hex" 2>"$OUT/logs/$n.objcopy" || { echo "$n BUILDFAIL"; return; }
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
