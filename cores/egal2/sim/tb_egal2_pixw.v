// tb_egal2_pixw.v - compositor + frame writer against a DDR2 port model
// iverilog -g2012 -o tbp ../rtl/trx/egal2_pixw.v tb_egal2_pixw.v
// vvp tbp +rom=<boot.rom> +seg=<seg.txt> +idx=<snapshot> +out=<fb.bin>
// The model accepts commands on a pseudo-random e_rdy and returns read words in order after
// 12..19 ui_clk. Artwork is packed as the app will: pixel i = {mask[i], bg[i]}, little endian,
// 8 pixels per 128-bit word. Two frames are drawn (buffers 0 and 1); buffer 0 is written to +out
// as little-endian RGB565 for comparison with render_frame.py --rgb565, and buffer 1 must equal it.
`timescale 1ns/1ps
module tb;
  reg sys_clk = 0; always #15.5 sys_clk = ~sys_clk;     // ~32 MHz
  reg ui_clk  = 0; always #6.67 ui_clk  = ~ui_clk;      // ~75 MHz
  reg ui_rst = 1;
  reg [149:0] seg = 0;
  reg frame_req_tgl = 0, art_on = 0;

  wire [7:0] latest, seq; wire [15:0] overruns, late, frames; wire frame_tgl;
  wire [26:0] e_addr; wire [2:0] e_cmd; wire e_en, e_wdf_wren; wire [127:0] e_wdf_data; wire [15:0] e_wdf_mask;
  reg  e_rdy = 0, e_rd_valid = 0; reg [127:0] c_rd_data = 0;

  egal2_pixw dut (.sys_clk(sys_clk), .seg(seg), .ui_clk(ui_clk), .ui_rst(ui_rst),
    .frame_req_tgl(frame_req_tgl), .art_on(art_on),
    .art_base(32'h01100000), .fb_base(32'h01D00000), .fb_stride(32'h00100000),
    .art_w(16'd640), .art_h(16'd480),
    .latest(latest), .seq(seq), .overruns(overruns), .late(late), .frames(frames), .frame_tgl(frame_tgl),
    .e_addr(e_addr), .e_cmd(e_cmd), .e_en(e_en), .e_rdy(e_rdy), .e_wdf_data(e_wdf_data), .e_wdf_mask(e_wdf_mask),
    .e_wdf_wren(e_wdf_wren), .e_rd_valid(e_rd_valid), .c_rd_data(c_rd_data));

  // ---------------- DDR2 model
  localparam [26:0] ART = 27'h0880000, FB = 27'h0E80000;
  reg [127:0] art [0:38399];
  reg [127:0] fb  [0:262143];
  reg [26:0]  q_addr [0:255]; reg [31:0] q_due [0:255];
  reg [7:0]   qh = 0, qt = 0;
  reg [31:0]  now = 0;
  reg [15:0]  lfsr = 16'hACE1;
  integer     bad_cmd = 0, fb_writes = 0;
  always @(posedge ui_clk) begin
    now  <= now + 1;
    lfsr <= {lfsr[14:0], lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10]};
    e_rdy <= lfsr[0] | lfsr[3];
    if (e_en && e_rdy) begin
      if (e_cmd == 3'b001) begin
        q_addr[qt] <= e_addr; q_due[qt] <= now + 12 + lfsr[2:0]; qt <= qt + 1;
      end else if (e_cmd == 3'b000 && e_wdf_wren && e_wdf_mask == 16'h0) begin
        if (e_addr >= FB && e_addr < FB + 27'h200000 && e_addr[2:0] == 0) begin
          fb[(e_addr - FB) >> 3] <= e_wdf_data; fb_writes = fb_writes + 1;
        end else bad_cmd = bad_cmd + 1;
      end else bad_cmd = bad_cmd + 1;
    end
    e_rd_valid <= 0;
    if (qh != qt && now >= q_due[qh]) begin
      if (q_addr[qh] >= ART && q_addr[qh] < ART + 27'd307200 && q_addr[qh][2:0] == 0)
        c_rd_data <= art[(q_addr[qh] - ART) >> 3];
      else begin c_rd_data <= {8{16'hDEAD}}; bad_cmd = bad_cmd + 1; end
      e_rd_valid <= 1; qh <= qh + 1;
    end
  end

  // ---------------- test
  string romf, segf, outf;
  integer fd, i, k, idx, n, b0, errs;
  reg [7:0] bgb [0:307199]; reg [7:0] mkb [0:307199];
  reg [149:0] sv; integer si;
  task frame(input integer expect_buf);
    reg t; begin
      t = frame_tgl;
      @(negedge sys_clk) frame_req_tgl = ~frame_req_tgl;
      wait (frame_tgl != t);
      $display("frame done: latest=%h seq=%0d late=%0d overruns=%0d fb_writes=%0d bad=%0d t=%0t",
               latest, seq, late, overruns, fb_writes, bad_cmd, $time);
      if (latest != (8'h80 | expect_buf)) begin $display("FAIL latest=%h expected buffer %0d", latest, expect_buf); errs = errs + 1; end
    end
  endtask

  initial begin
    errs = 0;
    if (!$value$plusargs("rom=%s", romf) || !$value$plusargs("seg=%s", segf)) begin $display("FAIL need +rom= +seg="); $finish; end
    if (!$value$plusargs("idx=%d", idx)) idx = 20;
    if (!$value$plusargs("out=%s", outf)) outf = "fb0.bin";
    fd = $fopen(romf, "rb");
    for (i = 0; i < 307200; i = i + 1) bgb[i] = $fgetc(fd);
    for (i = 0; i < 307200; i = i + 1) mkb[i] = $fgetc(fd);
    $fclose(fd);
    for (i = 0; i < 38400; i = i + 1)
      for (k = 0; k < 8; k = k + 1) art[i][16*k +: 16] = {mkb[8*i+k], bgb[8*i+k]};
    fd = $fopen(segf, "r");
    while ($fscanf(fd, "%d %h\n", si, sv) == 2) if (si == idx) seg = sv;
    $fclose(fd);
    $display("segments lit: %0d", $countones(seg));

    repeat (20) @(posedge ui_clk); ui_rst = 0;
    // no artwork yet: a request must not draw
    @(negedge sys_clk) frame_req_tgl = ~frame_req_tgl;
    repeat (2000) @(posedge ui_clk);
    if (fb_writes != 0 || latest[7]) begin $display("FAIL drew without ARTCTL"); errs = errs + 1; end
    art_on = 1; repeat (10) @(posedge ui_clk);
    frame(0);
    frame(1);
    // a request while drawing counts as an overrun
    @(negedge sys_clk) frame_req_tgl = ~frame_req_tgl;
    repeat (500) @(posedge ui_clk);
    @(negedge sys_clk) frame_req_tgl = ~frame_req_tgl;
    wait (seq == 3); repeat (50) @(posedge ui_clk);
    if (overruns != 1) begin $display("FAIL overruns=%0d expected 1", overruns); errs = errs + 1; end

    n = 0; for (i = 0; i < 38400; i = i + 1) if (fb[i] !== fb[65536 + i]) n = n + 1;
    if (n != 0) begin $display("FAIL buffers 0 and 1 differ in %0d words", n); errs = errs + 1; end
    if (bad_cmd != 0 || late != 0) begin $display("FAIL bad commands %0d, late %0d", bad_cmd, late); errs = errs + 1; end
    fd = $fopen(outf, "wb");
    for (i = 0; i < 38400; i = i + 1)
      for (k = 0; k < 16; k = k + 1) $fwrite(fd, "%c", fb[i][8*k +: 8]);
    $fclose(fd);
    if (errs == 0) $display("PASS frames drawn, buffers rotate, overrun counted; compare %s with render_frame.py --rgb565", outf);
    else $display("FAIL %0d errors", errs);
    $finish;
  end
  initial begin #400000000; $display("FAIL timeout"); $finish; end
endmodule
