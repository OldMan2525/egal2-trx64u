#!/usr/bin/env python3
"""Clock-enable patch for upstream ucom43.v (EpochGalaxy2_MiSTer c82e68a).

Upstream clocks the MCU from a fabric-made 400 kHz clock (`clk`) and writes
the ROM on `clk_sys`. On TRX both run on one clock (sys_clk) and `ce` is the
400 kHz enable from egal2_nco.v. Edits (each checked):
  1. port list: add `input ce,` after `input clk,`              (exactly once)
  2. every `always @(posedge clk)` gets ` if (ce)`              (exactly 19)
  3. header comment naming the patch                            (exactly once)
  4. initial block before endmodule: power-up zeros (FPGA default)  (exactly once)
With ce tied to 1 and clk_sys == clk the module behaves as upstream.

usage: patch_ucom43.py <pristine ucom43.v> <patched out>
"""
import re, sys

src, dst = sys.argv[1], sys.argv[2]
t = open(src).read()

def sub(pat, rep, n, flags=0):
    global t
    t, k = re.subn(pat, rep, t, flags=flags)
    if k != n:
        sys.exit(f"patch_ucom43: '{pat}' matched {k} times, expected {n}")

sub(r"^(\s*)input clk,\n", r"\1input clk,\n\1input ce,      // egal2: clock enable (1 = upstream behaviour)\n", 1, re.M)
sub(r"always @\(posedge clk\)(?!\s*if \(ce\))", "always @(posedge clk) if (ce)", 19)
INIT = """
// egal2: power-up state as on the FPGA (all flip-flops and RAMs start at 0).
// Simulation only matters here; Vivado's default INIT is already 0.
integer egal2_i;
initial begin
  clk_cnt = 0; pcf = 0; pcc = 0; dph = 0; dpl = 0; rdat = 0; c = 0; cs = 0;
  acc = 0; state = 0; opc = 0; sp = 0; bcount = 0; pcount = 0; tm = 0;
  irq = 0; ien = 0; mdat = 0; din = 0; waddr = 0; we = 1'b1;
  for (egal2_i = 0; egal2_i < 9;  egal2_i = egal2_i + 1) o_ports[egal2_i] = 0;
  for (egal2_i = 0; egal2_i < 3;  egal2_i = egal2_i + 1) stack[egal2_i] = 0;
  for (egal2_i = 0; egal2_i < 7;  egal2_i = egal2_i + 1) wr[egal2_i] = 0;
  for (egal2_i = 0; egal2_i < 96; egal2_i = egal2_i + 1) ram[egal2_i] = 0;
end

endmodule"""
sub(r"\nendmodule\s*\Z", "\n" + INIT.replace("\\", "\\\\") + "\n", 1)
sub(r"\A", "// egal2 TRX64U patch: clock enable `ce` on every clk process (tools/patch_ucom43.py)\n", 1)
open(dst, "w").write(t)
print("patched", dst)
