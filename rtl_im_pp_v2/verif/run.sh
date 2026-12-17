#!/bin/bash
# usage: run.sh SEED N [flags]   -> runs ISS, sc_v2 (if --nomul), pp_v2 and compares
cd "$(dirname "$0")"
SEED=$1; N=$2; shift 2
python3 gen.py $SEED $N "$@" >/tmp/gen.log || { cat /tmp/gen.log; exit 2; }
ok=1
if [[ "$*" == *--nomul* ]]; then
  vvp -n sc.vvp +HEX=prog.hex +CYC=4000 >/dev/null 2>&1; cp dump.txt dump_sc.txt
  diff -q expect.txt dump_sc.txt >/dev/null || { echo "SC  MISMATCH seed $SEED"; diff expect.txt dump_sc.txt | head -6; ok=0; }
fi
vvp -n pp.vvp +HEX=prog.hex +CYC=4000 >/dev/null 2>&1; cp dump.txt dump_pp.txt
diff -q expect.txt dump_pp.txt >/dev/null || { echo "PP  MISMATCH seed $SEED"; diff expect.txt dump_pp.txt | head -6; ok=0; }
[ $ok = 1 ] && echo "seed $SEED OK ($(head -c 0 /dev/null)$(cat /tmp/gen.log | sed 's/seed [0-9]* //'))"
exit $((1-ok))
