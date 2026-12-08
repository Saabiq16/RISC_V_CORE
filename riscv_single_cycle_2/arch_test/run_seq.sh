#!/bin/bash
# One test at a time, prints each result immediately, safe for a small VM.
# usage: [IB=16] [TMO=60] [MAXTESTS=n] ./run_seq.sh <riscv-arch-test dir> [config-name]
# Re-running skips tests that already have a result (resume).
ACT=${1:?usage: run_seq.sh <riscv-arch-test dir> [config-name]}
NAME=${2:-saabi-rv32i}
HERE="$(cd "$(dirname "$0")" && pwd)"
RTL=${RTL:-$HERE/../rtl/core}
INC=${INC:-$HERE/../rtl/includes}
ELFS="$ACT/work/$NAME/elfs"
OUT="$HERE/results_seq/$NAME"
IB=${IB:-16}
LIMIT=$(( 1 << (IB + 2) ))
TMO=${TMO:-60}
mkdir -p "$OUT/hex" "$OUT/logs"
ulimit -v 3000000   # cap this script's processes at ~3 GB so a runaway cannot freeze the VM

echo "Compiling testbench (IB=$IB)..."
iverilog -g2012 -P tb_act.IB=$IB -I "$INC" -o "$OUT/act.vvp" "$HERE/tb_act.sv" "$RTL"/*.sv 2>/dev/null || { echo "compile failed"; exit 1; }

LIST=$(find "$ELFS" -name '*.elf' | sort)
TOTAL=$(echo "$LIST" | wc -l); i=0; : > "$OUT/summary.txt"
for elf in $LIST; do
  i=$((i+1)); [ -n "${MAXTESTS:-}" ] && [ $i -gt "$MAXTESTS" ] && break
  n=$(echo "${elf#$ELFS/}" | sed 's|/|__|g; s|\.elf$||')
  if grep -q ACT_RESULT "$OUT/logs/$n.log" 2>/dev/null; then
    r=$(grep ACT_RESULT "$OUT/logs/$n.log" | head -1); echo "[$i/$TOTAL] $n  $r  (cached)"; echo "$n $r" >> "$OUT/summary.txt"; continue; fi
  end=$(riscv64-unknown-elf-nm "$elf" | awk '$3=="_end"{print $1}')
  if [ -n "$end" ] && [ $((16#$end)) -gt $LIMIT ]; then r="TOOBIG _end=0x$end"; echo "[$i/$TOTAL] $n  $r"; echo "$n $r" >> "$OUT/summary.txt"; continue; fi
  riscv64-unknown-elf-objcopy -O verilog --verilog-data-width=4 "$elf" "$OUT/hex/$n.hex" || { echo "[$i/$TOTAL] $n BUILDFAIL"; continue; }
  s=$(date +%s)
  r=$(nice -n 19 timeout "$TMO" vvp "$OUT/act.vvp" +HEX="$OUT/hex/$n.hex" +DHEX="$OUT/hex/$n.hex" 2>&1 | tee "$OUT/logs/$n.log" | grep ACT_RESULT | head -1)
  e=$(date +%s)
  [ -z "$r" ] && r="NO_RESULT (timed out after ${TMO}s or crashed)"
  echo "[$i/$TOTAL] $n  $r  ($((e-s))s)"; echo "$n $r" >> "$OUT/summary.txt"
done
echo "-----"
echo "PASS:    $(grep -c 'ACT_RESULT PASS' "$OUT/summary.txt")"
echo "FAIL:    $(grep -c 'ACT_RESULT FAIL' "$OUT/summary.txt")"
echo "TIMEOUT: $(grep -c 'ACT_RESULT TIMEOUT' "$OUT/summary.txt")"
echo "TOOBIG:  $(grep -c TOOBIG "$OUT/summary.txt")"
echo "OTHER:   $(grep -c NO_RESULT "$OUT/summary.txt")"
