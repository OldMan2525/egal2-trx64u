// egal2_core.v - Epoch Galaxy II machine for TRX64U-MultiCore
//
// uCOM-43 MCU (upstream rtl/src/ucom43.v with the clock-enable patch) plus the
// VFD segment latch of upstream rtl/vfd.v (grid decode and bit order kept
// exactly). Everything runs on one clock (sys_clk); ce_mcu is the 400 kHz MCU
// clock enable (upstream: 100 MHz * 67108 / 2^24 = 399,998 Hz).
//
// seg[g*15 + r] = segment r of grid g, as indexed by the artwork mask
// (mask byte = {grid[3:0], row[3:0]}). Grid >= 10 or row 15 means "no segment".
//
// Inputs are active high, as upstream joystick_0 bits.

module egal2_core (
  input             clk,
  input             reset,
  input             ce_mcu,

  input             in_left,
  input             in_right,
  input             in_fire,
  input             in_select,      // skill level
  input             in_start,

  // MCU ROM load port (2 KB)
  input             rom_we,
  input      [10:0] rom_addr,
  input      [7:0]  rom_data,

  output reg [149:0] seg,
  output            spk,            // 1-bit speaker (port E bit 3)
  output     [3:0]  grid_dbg        // currently driven grid, 15 = none
);

  wire [3:0] prtAI = { 1'b1, in_right, in_left, in_fire };
  wire [3:0] prtBI = { 2'b11, in_start, in_select };
  wire [3:0] prtC, prtD, prtE, prtF, prtG, prtH;
  wire [2:0] prtI;

  ucom43 mcu (
    .clk          (clk),
    .ce           (ce_mcu),
    .reset        (reset),
    ._INT         (1'b0),
    .prtAI        (prtAI),
    .prtBI        (prtBI),
    .prtCI        (4'd0),
    .prtDI        (4'd0),
    .prtC         (prtC),
    .prtD         (prtD),
    .prtE         (prtE),
    .prtF         (prtF),
    .prtG         (prtG),
    .prtH         (prtH),
    .prtI         (prtI),
    .clk_sys      (clk),
    .rom_init     (rom_we),
    .rom_init_data(rom_data),
    .rom_init_addr({1'b0, rom_addr})
  );

  assign spk = prtE[3];

  // grid decode (upstream vfd.v)
  reg [3:0] grid;
  always @*
    case ({ prtC[0], prtC[1], prtC[2], prtC[3], prtD[0], prtD[1], prtD[2], prtD[3], prtE[0], prtE[1] })
      10'b0000000001: grid = 4'd0;
      10'b0000000010: grid = 4'd1;
      10'b0000000100: grid = 4'd2;
      10'b0000001000: grid = 4'd3;
      10'b0000010000: grid = 4'd4;
      10'b0000100000: grid = 4'd5;
      10'b0001000000: grid = 4'd6;
      10'b0010000000: grid = 4'd7;
      10'b0100000000: grid = 4'd8;
      10'b1000000000: grid = 4'd9;
      default:        grid = 4'hf;
    endcase
  assign grid_dbg = grid;

  wire [14:0] segs = { prtF[3], prtF[2], prtG[2], prtF[1], prtG[1], prtG[0], prtF[0],
                       prtH[3], prtH[2], prtG[3], prtI[0], prtI[2], prtI[1], prtH[0], prtH[1] };

  integer g;
  always @(posedge clk)
    if (reset)
      seg <= 150'd0;
    else
      for (g = 0; g < 10; g = g + 1)
        if (grid == g[3:0]) seg[g*15 +: 15] <= segs;

endmodule
