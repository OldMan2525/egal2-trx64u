// tb_layer2_egal2.v - smoke bench of the whole layer2_egal2 (iverilog -g2012, with all rtl/trx modules and rtl/src/ucom43.v).
// Clocks: sys 31.53 MHz, cpu 50 MHz, ui 75 MHz, mclk 12.288 MHz (audio_sample_en once per 256). DDR2 model accepts every command and returns 0x0000 art words.
// Checks: ID "EGL2" through the cw_* bus, machine out of reset, ARTCTL=1, FB_LATEST b7 set within two idle-raster frames (50.12 Hz), frames > 0,
// every DDR2 write is a full unmasked write, JTAG word 0 = "EGL2".
`timescale 1ns/1ps
module tb;
  reg sys_clk = 0; always #15.86 sys_clk = ~sys_clk;
  reg cpu_clk = 0; always #10 cpu_clk = ~cpu_clk;
  reg ui_clk  = 0; always #6.67 ui_clk = ~ui_clk;
  reg mclk    = 0; always #40.69 mclk = ~mclk;
  reg sys_rst = 1, ui_rst = 1;

  reg [7:0] mc = 0; reg audio_sample_en = 0;
  always @(posedge mclk) begin mc <= mc + 1; audio_sample_en <= (mc == 8'd255); end

  reg cw_we = 0, cw_re = 0; reg [16:0] cw_addr = 0; reg [7:0] cw_wdata = 0;
  wire [7:0] cw_rdata; wire cw_ack, cw_irq;
  reg  [23:0] dbg_addr = 0; reg dbg_re = 0, dbg_trx_sel = 0;
  wire [31:0] trx_j_rdata; wire trx_j_rvalid;

  wire [26:0] e_addr; wire [2:0] e_cmd; wire e_en, e_wdf_wren; wire [127:0] e_wdf_data; wire [15:0] e_wdf_mask;
  reg  e_rdy = 1, e_rd_valid = 0; reg [127:0] c_rd_data = 128'd0;
  wire [3:0] pix_color; wire [9:0] pix_x; wire [8:0] pix_y;
  wire signed [23:0] audio_l, audio_r; wire av_v60;

  layer2_egal2 dut (
    .sys_clk(sys_clk), .sys_rst(sys_rst), .cpu_clk(cpu_clk), .mclk(mclk), .ui_clk(ui_clk), .ui_rst(ui_rst), .vmode_sys(2'd0),
    .audio_sample_en(audio_sample_en), .audio_l(audio_l), .audio_r(audio_r),
    .cw_we(cw_we), .cw_re(cw_re), .cw_addr(cw_addr), .cw_wdata(cw_wdata), .cw_rdata(cw_rdata), .cw_ack(cw_ack), .cw_irq(cw_irq),
    .dbg_addr(dbg_addr), .dbg_re(dbg_re), .dbg_trx_sel(dbg_trx_sel), .trx_j_rdata(trx_j_rdata), .trx_j_rvalid(trx_j_rvalid),
    .e_addr(e_addr), .e_cmd(e_cmd), .e_en(e_en), .e_rdy(e_rdy), .e_wdf_data(e_wdf_data), .e_wdf_mask(e_wdf_mask), .e_wdf_wren(e_wdf_wren),
    .e_rd_valid(e_rd_valid), .c_rd_data(c_rd_data),
    .pix_color(pix_color), .pix_x(pix_x), .pix_y(pix_y), .av_v60(av_v60),
    .usr_access(32'h12345678), .core_reset_req(1'b0), .c64_halt_req(1'b0), .machine_ctl(5'd0), .app_stop(1'b0), .mc_halt_s(2'd0),
    .c64_joy1(5'd0), .c64_joy2(5'd0), .c64_keys(64'd0), .dma_req_tgl(1'b0), .dma_addr(16'd0), .dma_we(1'b0), .dma_wdata(8'd0),
    .px_rdata(8'd0), .px_ev_vsync(1'b0), .px_ev_flip(1'b0), .ddr_cal(64'd0)
    // every other input is left unconnected (floating z); this core does not read them
  );

  // ---------------- DDR2 model: accept every command; reads return 0 after 6 ui_clk, in order
  integer wr_n = 0, rd_n = 0, bad_w = 0;
  reg [7:0] pipe = 0;
  always @(posedge ui_clk) begin
    pipe <= {pipe[6:0], (e_en && e_rdy && e_cmd == 3'b001)};
    e_rd_valid <= pipe[5]; c_rd_data <= 128'd0;
    if (e_en && e_rdy) begin
      if (e_cmd == 3'b001) rd_n = rd_n + 1;
      else if (e_cmd == 3'b000 && e_wdf_wren && e_wdf_mask == 16'h0) wr_n = wr_n + 1;
      else bad_w = bad_w + 1;
    end
  end

  // ---------------- cw_* bus (cpu_clk): ack comes one clock after re/we, read data valid with ack
  task cw_write(input [16:0] a, input [7:0] d);
    begin @(posedge cpu_clk); cw_addr <= a; cw_wdata <= d; cw_we <= 1; @(posedge cpu_clk); cw_we <= 0; @(posedge cpu_clk); end
  endtask
  task cw_read(input [16:0] a, output [7:0] d);
    begin @(posedge cpu_clk); cw_addr <= a; cw_re <= 1; @(posedge cpu_clk); cw_re <= 0; @(posedge cpu_clk); #1 d = cw_rdata; end
  endtask

  integer fails = 0;
  task check(input ok, input [255:0] what);
    begin if (!ok) begin fails = fails + 1; $display("FAIL %0s", what); end end
  endtask

  reg [7:0] r0, r1, r2, r3, st, lat;
  integer t, waited;
  initial begin
    #200 ui_rst = 0; #1000 sys_rst = 0;
    #20000;
    cw_read(17'h000, r0); cw_read(17'h001, r1); cw_read(17'h002, r2); cw_read(17'h003, r3);
    check({r0, r1, r2, r3} == "EGL2", "ID reads EGL2");
    cw_read(17'h008, r0); check(r0 == 8'h78, "BUILD low byte = usr_access");
    #100000;
    cw_read(17'h0A4, st); check(st[0] == 1'b0, "machine out of reset (STATUS b0)");
    cw_read(17'h0C0, lat); check(lat[7] == 1'b0, "FB_LATEST not valid before ARTCTL");
    cw_write(17'h0A5, 8'h01);
    cw_read(17'h0A5, r0); check(r0 == 8'h01, "ARTCTL readback");
    // within 2 idle-raster frames (2 x 312 x 2016 sys_clk = 2 x 19.98 ms) plus one frame's drawing time
    waited = 0; lat = 0;
    while (!lat[7] && waited < 45) begin #1000000; waited = waited + 1; cw_read(17'h0C0, lat); end
    $display("FB_LATEST=%02x after ~%0d ms, ddr reads %0d writes %0d", lat, waited, rd_n, wr_n);
    check(lat[7], "frame written (FB_LATEST b7) within 2 idle-raster frames");
    check(wr_n >= 480 * 80, "a full 640x480 RGB565 frame of DDR2 writes (38400 x 128 bit)");
    check(bad_w == 0, "all DDR2 commands are plain reads or full writes");
    cw_read(17'h0A8, r0); check(r0 != 0, "FRAMES counter advanced");
    dbg_trx_sel = 1; dbg_addr = 24'h101000; #100; check(trx_j_rdata == 32'h324C4745 && trx_j_rvalid, "JTAG word 0 = EGL2");
    check(av_v60 === 1'b1, "av_v60 = 1 (VMODE reset NTSC)");
    check(pix_y < 9'd263, "60 Hz idle raster (< 263 lines)");
    if (fails == 0) $display("PASS layer2_egal2 smoke"); else $display("FAIL layer2_egal2 smoke (%0d)", fails);
    $finish;
  end
endmodule
