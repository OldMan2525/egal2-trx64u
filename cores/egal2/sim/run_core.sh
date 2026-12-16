#!/bin/sh
# Run the Galaxy II program on the MCU and render snapshots to PNG.
# usage: cores/egal2/sim/run_core.sh <path to boot.rom> [seconds, default 5]   (from the repo root)
# boot.rom is the user's own file (never in the repository). Output: /tmp/egal2-sim/
set -e
command -v iverilog >/dev/null || { echo 'need iverilog: sudo apt install -y iverilog'; exit 1; }
python3 -c 'import numpy, PIL' 2>/dev/null || { echo 'need numpy and Pillow: sudo apt install -y python3-numpy python3-pil'; exit 1; }
ROM=$(realpath "$1"); SECS=${2:-5}; D=$(dirname "$(realpath "$0")"); O=/tmp/egal2-sim
mkdir -p $O
iverilog -g2012 -o $O/tb $D/../rtl/src/ucom43.v $D/../rtl/trx/egal2_core.v $D/tb_egal2_core.v
(cd $O && vvp -n tb +rom=$ROM +secs=$SECS +out=$O/seg.txt | tail -4)
for i in $(awk '{print $1}' $O/seg.txt | tail -3); do python3 $D/render_frame.py $ROM $O/seg.txt $i $O/frame_$i.png; done
