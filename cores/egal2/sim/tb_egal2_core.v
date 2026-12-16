// tb_egal2_core.v - run the Galaxy II program from the user's boot.rom
// iverilog -g2012 -o tb ucom43.v egal2_core.v tb_egal2_core.v
// vvp tb +rom=<boot.rom> [+secs=N] [+out=seg.txt]
// ce_mcu is held high: one clock = one 400 kHz MCU clock, so 400000 clocks = 1 s.
// Input script (seconds): Start pressed 1.0-1.2, Fire pulses from 2.0, Left
// held 2.5-3.0, Right held 3.5-4.0. A segment snapshot is written every 0.25 s.
`timescale 1ns/1ps
module tb;
  reg clk = 0;  always #1 clk = ~clk;
  reg reset = 1;
  reg rom_we = 0; reg [10:0] rom_addr = 0; reg [7:0] rom_data = 0;
  reg l = 0, r = 0, f = 0, sel = 0, st = 0;
  wire [149:0] seg; wire spk; wire [3:0] grid;

  egal2_core dut (.clk(clk), .reset(reset), .ce_mcu(1'b1),
    .in_left(l), .in_right(r), .in_fire(f), .in_select(sel), .in_start(st),
    .rom_we(rom_we), .rom_addr(rom_addr), .rom_data(rom_data),
    .seg(seg), .spk(spk), .grid_dbg(grid));

  localparam integer SEC = 400000;
  integer fd, out, i, c, secs, t;
  integer grid_changes = 0, spk_toggles = 0, grids_seen = 0;
  reg [3:0] last_grid = 4'hf; reg last_spk = 0;
  reg [9:0] seen = 0;
  string romf, outf;

  initial begin
    if (!$value$plusargs("rom=%s", romf)) begin $display("FAIL need +rom="); $finish; end
    if (!$value$plusargs("secs=%d", secs)) secs = 5;
    if (!$value$plusargs("out=%s", outf)) outf = "seg.txt";
    fd = $fopen(romf, "rb");
    if (fd == 0) begin $display("FAIL cannot open %s", romf); $finish; end
    c = $fseek(fd, 614400, 0);
    for (i = 0; i < 2048; i = i + 1) begin
      @(negedge clk); rom_we = 1; rom_addr = i; rom_data = $fgetc(fd);
    end
    @(negedge clk); rom_we = 0; $fclose(fd);
    repeat (40) @(negedge clk); reset = 0;
    out = $fopen(outf, "w");
    for (t = 0; t < secs * SEC; t = t + 1) begin
      @(negedge clk);
      st  = (t >= SEC     && t < SEC*12/10);
      f   = (t >= 2*SEC) && ((t / (SEC/5)) % 2 == 0);
      l   = (t >= SEC*25/10 && t < 3*SEC);
      r   = (t >= SEC*35/10 && t < 4*SEC);
      if (grid != last_grid) begin
        grid_changes = grid_changes + 1;
        if (grid < 10) seen[grid] = 1;
        last_grid = grid;
      end
      if (spk !== last_spk) begin spk_toggles = spk_toggles + 1; last_spk = spk; end
      if (t % (SEC/4) == SEC/4 - 1) begin
        $fdisplay(out, "%0d %h", (t+1)/(SEC/4), seg);
        $display("t=%0d.%02d s grid_changes=%0d grids_seen=%b spk_toggles=%0d",
          (t+1)/SEC, ((t+1)%SEC)*100/SEC, grid_changes, seen, spk_toggles);
      end
    end
    $fclose(out);
    if (seen == 10'h3ff && spk_toggles > 0) $display("PASS all 10 grids scanned, speaker active");
    else $display("FAIL grids_seen=%b spk_toggles=%0d", seen, spk_toggles);
    $finish;
  end
endmodule
