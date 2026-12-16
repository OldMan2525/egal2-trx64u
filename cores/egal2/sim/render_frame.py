#!/usr/bin/env python3
"""Reference renderer: one Galaxy II frame from a segment-latch snapshot.

Same rule as upstream vfd.v + video.v:
  mask byte m = {grid, row}; lit = seg[grid*15 + row] (grid < 10, row < 15)
  lit   -> background RGB332 as is
  unlit -> RGB332 & 0b00100110 (upstream: {2'b00,d7,2'b00,d4,1'b0,d1})
  RGB332 -> RGB888 as video.v: {r,5'b0},{g,5'b0},{b,6'b0}
Pixels whose mask names no segment (grid >= 10): --other lit|unlit (upstream
behaviour for these depends on how Quartus resolved cache[10..15]).

usage: render_frame.py boot.rom seg.txt <snapshot index> out.png [--other lit|unlit] [--rgb565 out.bin]
"""
import sys, argparse
import numpy as np
from PIL import Image

ap = argparse.ArgumentParser()
ap.add_argument("rom"); ap.add_argument("segs"); ap.add_argument("index", type=int)
ap.add_argument("out"); ap.add_argument("--other", default="unlit", choices=["lit", "unlit"])
ap.add_argument("--rgb565")
a = ap.parse_args()

d = np.fromfile(a.rom, dtype=np.uint8)
assert d.size == 616448, d.size
bg, mk = d[:307200], d[307200:614400]
seg = None
for line in open(a.segs):
    i, h = line.split()
    if int(i) == a.index:
        seg = int(h, 16)
if seg is None:
    sys.exit("no snapshot %d" % a.index)
bits = np.array([(seg >> k) & 1 for k in range(150)] + [0], dtype=np.uint8)

grid, row = mk >> 4, mk & 15
valid = (grid < 10) & (row < 15)
idx = np.where(valid, grid.astype(np.int32) * 15 + row, 150)
lit = bits[idx].astype(bool)
if a.other == "lit":
    lit |= ~valid
px = np.where(lit, bg, bg & 0b00100110).astype(np.uint8)

r = (px >> 5) << 5; g = ((px >> 2) & 7) << 5; b = (px & 3) << 6
img = np.stack([r, g, b], axis=1).reshape(480, 640, 3).astype(np.uint8)
Image.fromarray(img).save(a.out)
if a.rgb565:
    r5 = (r >> 3).astype(np.uint16); g6 = (g >> 2).astype(np.uint16); b5 = (b >> 3).astype(np.uint16)
    ((r5 << 11) | (g6 << 5) | b5).astype("<u2").tofile(a.rgb565)
print("wrote", a.out, "lit segments", int(bits[:150].sum()))
