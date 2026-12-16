#!/bin/sh
# Glue benches (iverilog): nco, regs, win, audio, input. Run from the repository root. Exits nonzero on any FAIL.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); rc=0
for b in nco regs win audio input; do
    if ! iverilog -g2012 -o "$T/$b" "$D/sim/tb_egal2_$b.v" "$D/rtl/trx/egal2_$b.v"; then echo "FAIL egal2_$b (compile)"; rc=1; continue; fi
    (cd "$T" && vvp -n "$b") > "$T/$b.log" 2>&1
    cat "$T/$b.log"
    grep -q "^PASS" "$T/$b.log" && ! grep -q "FAIL" "$T/$b.log" || rc=1
done
rm -rf "$T"
[ $rc -eq 0 ] && echo "ALL GLUE PASS" || echo "GLUE FAILURES"
exit $rc
