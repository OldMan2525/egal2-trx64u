#!/bin/sh
# Glue benches (iverilog): nco, regs, win, audio, input, then layer2_egal2 (port check + smoke bench; TRX_CONTRACT = path of layer2_ports.txt). Run from the repository root. Exits nonzero on any FAIL.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); rc=0
for b in nco regs win audio input; do
    if ! iverilog -g2012 -o "$T/$b" "$D/sim/tb_egal2_$b.v" "$D/rtl/trx/egal2_$b.v"; then echo "FAIL egal2_$b (compile)"; rc=1; continue; fi
    (cd "$T" && vvp -n "$b") > "$T/$b.log" 2>&1
    cat "$T/$b.log"
    grep -q "^PASS" "$T/$b.log" && ! grep -q "FAIL" "$T/$b.log" || rc=1
done
# whole layer-2 module: contract/driver check, then the smoke bench (about 20 s)
if python3 "$D/tools/check_layer2_ports.py" "${TRX_CONTRACT:-/home/claude/trx-0.3.3/contract/layer2_ports.txt}" "$D/layer2_egal2.v" > "$T/l2chk.log" 2>&1; then :; else rc=1; fi
cat "$T/l2chk.log"
if iverilog -g2012 -o "$T/l2" -s tb "$D/sim/tb_layer2_egal2.v" "$D/layer2_egal2.v" "$D"/rtl/trx/*.v "$D/rtl/src/ucom43.v"; then
    (cd "$T" && vvp -n l2) > "$T/l2.log" 2>&1
    cat "$T/l2.log"
    grep -q "^PASS" "$T/l2.log" && ! grep -q "FAIL" "$T/l2.log" || rc=1
else echo "FAIL layer2_egal2 (compile)"; rc=1; fi
rm -rf "$T"
[ $rc -eq 0 ] && echo "ALL GLUE PASS" || echo "GLUE FAILURES"
exit $rc
