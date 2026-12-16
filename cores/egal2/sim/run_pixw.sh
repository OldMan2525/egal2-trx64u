#!/bin/sh
# Compositor/frame-writer bench: draws a frame from a run_core.sh snapshot and compares it
# bit for bit with render_frame.py. Run run_core.sh first (it writes /tmp/egal2-sim/seg.txt).
# usage: cores/egal2/sim/run_pixw.sh <path to boot.rom> [snapshot index, default 20]
set -e
ROM=$(realpath "$1"); IDX=${2:-20}; D=$(dirname "$(realpath "$0")"); O=/tmp/egal2-sim
iverilog -g2012 -o $O/tbp $D/../rtl/trx/egal2_pixw.v $D/tb_egal2_pixw.v
(cd $O && vvp -n tbp +rom=$ROM +seg=$O/seg.txt +idx=$IDX +out=$O/fb0.bin | tail -4)
python3 $D/render_frame.py $ROM $O/seg.txt $IDX $O/ref.png --rgb565 $O/ref.bin
cmp $O/fb0.bin $O/ref.bin && echo "PASS frame writer output is bit-exact with the reference renderer"
