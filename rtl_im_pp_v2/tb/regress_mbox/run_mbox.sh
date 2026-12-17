#!/bin/bash
set -e
IB=${1:-10}; DB=${2:-8}
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
mkdir -p "$HERE/build"

iverilog -g2012 -P tb_regress.IB=$IB -P tb_regress.DB=$DB \
  -I "$ROOT/rtl/includes" -I "$ROOT/rtl/core" \
  -o "$HERE/build/regress.vvp" \
  "$HERE/tb_regress.sv" "$ROOT/rtl/core/"*.sv "$ROOT/rtl/mbox/"*.sv \
  2> >(grep -v 'sorry:' >&2)

TESTS=(
  test1 test_mbox test_mbox_wb test_mbox_variants test_mbox_raw test_mbox_branch_mem
  test_mbox_alu test_waw_x0_struct test_raw_all_dist
  test_load_store_hazards test_branch_flush_mbox test_zmmul_boundaries
)

for t in "${TESTS[@]}"; do
  "$HERE/sw/build.sh" "$HERE/$t.S" "$HERE/build/$t.hex"
  printf "%-25s " "$t:"
  vvp "$HERE/build/regress.vvp" +HEX="$HERE/build/$t.hex" +EXP="$HERE/exp/$t.exp" \
    | grep -E "FAIL|RESULT|STATUS" | tr '\n' ' '; echo
done
