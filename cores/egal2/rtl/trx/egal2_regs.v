// Epoch Galaxy II core: the register block the app sees at its core window (cw_*, cpu_clk). Implements cores/egal2/REGISTERS.md; derived from
// vectrex_regs.v (same protocol: ack one clock after re/we, read data registered, pixel layer page 6 forwarded, 'two samples agree' on values from other
// clock domains). PAD1/PAD2 are 16 bit: the low byte write is latched, the high byte write commits {hi, lo} (so the machine never sees a half update).
`timescale 1ns / 1ps
module egal2_regs (
    input  wire        clk,
    input  wire        we, re,
    input  wire [16:0] addr,
    input  wire [7:0]  wdata,
    output wire [7:0]  rdata,
    output wire        ack,
    output wire        irq,
    input  wire [31:0] build,
    input  wire [63:0] ddr_cal,
    output wire        px_we, px_re,
    input  wire [7:0]  px_rdata,
    input  wire        ev_vsync, ev_flip, ev_frame,
    output wire [7:0]  ctrl,
    output wire [7:0]  cfg,
    output wire [7:0]  wbhi,
    output wire [7:0]  wbadd,
    output wire [7:0]  artctl,
    output wire [7:0]  vmode,          // 0A6 b0: 60 Hz idle raster and A/V scan-out (the app's Video system); reset NTSC
    output wire [15:0] pad1, pad2,
    output wire [31:0] fb_base, fb_stride, art_base,
    output wire [15:0] art_w, art_h,
    input  wire [7:0]  status,
    input  wire [15:0] frames,
    input  wire [7:0]  fb_latest, fb_seq,
    input  wire [15:0] fb_over,
    input  wire [15:0] dbg0, dbg1, dbg2, dbg3, dbg4    // 0B0-0B9 diagnostic words (read only)
);
    reg [7:0]  ctrl_r = 8'h00, cfg_r = 8'h00, wbhi_r = 8'h00, wbadd_r = 8'h00, artctl_r = 8'h00, vmode_r = 8'h01, irq_en = 8'h00, cause = 8'h00, q = 8'h00;
    reg [15:0] pad1_r = 16'h0000, pad2_r = 16'h0000;
    reg [7:0]  pad1_lo = 8'h00, pad2_lo = 8'h00;
    reg [31:0] base_r = 32'h01D00000, stride_r = 32'h00100000, abase_r = 32'h01100000;
    reg [15:0] aw_r = 16'd640, ah_r = 16'd480;
    reg        q_p6 = 1'b0, ack_r = 1'b0;
    reg [15:0] f_a = 0, f_b = 0, f_q = 0, o_a = 0, o_b = 0, o_q = 0;
    reg [15:0] d0_a = 0, d0_b = 0, d0_q = 0, d1_a = 0, d1_b = 0, d1_q = 0, d2_a = 0, d2_b = 0, d2_q = 0, d3_a = 0, d3_b = 0, d3_q = 0, d4_a = 0, d4_b = 0, d4_q = 0;
    reg [7:0]  s_a = 0, s_b = 0, s_q = 0, l_a = 0, l_b = 0, l_q = 0, n_a = 0, n_b = 0, n_q = 0;
    wire win = addr[16];
    wire [3:0] page = addr[15:12];
    wire [11:0] off = addr[11:0];
    wire [7:0] ev = {ev_flip, ev_vsync, ev_frame, 5'b00000};
    wire p0 = !win && page == 4'h0;

    assign px_we = (page == 4'h6 && !win) ? we : 1'b0;
    assign px_re = (page == 4'h6 && !win) ? re : 1'b0;
    assign pad1 = pad1_r; assign pad2 = pad2_r; assign artctl = artctl_r; assign vmode = vmode_r;
    assign ctrl = ctrl_r; assign cfg = cfg_r; assign wbhi = wbhi_r; assign wbadd = wbadd_r;
    assign fb_base = base_r; assign fb_stride = stride_r; assign art_base = abase_r; assign art_w = aw_r; assign art_h = ah_r;
    assign ack = ack_r;
    assign irq = |(irq_en & cause);
    assign rdata = q_p6 ? px_rdata : q;

    always @(posedge clk) begin
        f_a <= frames;   f_b <= f_a;   if (f_a == f_b) f_q <= f_b;
        d0_a <= dbg0; d0_b <= d0_a; if (d0_a == d0_b) d0_q <= d0_b;
        d1_a <= dbg1; d1_b <= d1_a; if (d1_a == d1_b) d1_q <= d1_b;
        d2_a <= dbg2; d2_b <= d2_a; if (d2_a == d2_b) d2_q <= d2_b;
        d3_a <= dbg3; d3_b <= d3_a; if (d3_a == d3_b) d3_q <= d3_b;
        d4_a <= dbg4; d4_b <= d4_a; if (d4_a == d4_b) d4_q <= d4_b;
        s_a <= status;   s_b <= s_a;   if (s_a == s_b) s_q <= s_b;
        l_a <= fb_latest; l_b <= l_a;  if (l_a == l_b) l_q <= l_b;
        n_a <= fb_seq;   n_b <= n_a;   if (n_a == n_b) n_q <= n_b;
        o_a <= fb_over;  o_b <= o_a;   if (o_a == o_b) o_q <= o_b;
        cause <= cause | ev;
        ack_r <= re | we;
        q_p6  <= re && !win && page == 4'h6;
        if (we && p0) begin
            case (off)
                12'h010: irq_en <= wdata;
                12'h014: cause <= (cause & ~wdata) | ev;
                12'h0A0: ctrl_r <= wdata;
                12'h0A1: cfg_r  <= wdata;
                12'h0A2: wbadd_r <= wdata;
                12'h0A3: wbhi_r <= wdata;
                12'h0A5: artctl_r <= wdata;
                12'h0A6: vmode_r <= wdata;
                12'h0F4: pad1_lo <= wdata;
                12'h0F5: pad1_r <= {wdata, pad1_lo};     // the high byte commits
                12'h0F6: pad2_lo <= wdata;
                12'h0F7: pad2_r <= {wdata, pad2_lo};
                12'h0C4: base_r[7:0]    <= wdata;
                12'h0C5: base_r[15:8]   <= wdata;
                12'h0C6: base_r[23:16]  <= wdata;
                12'h0C7: base_r[31:24]  <= wdata;
                12'h0C8: stride_r[7:0]  <= wdata;
                12'h0C9: stride_r[15:8] <= wdata;
                12'h0CA: stride_r[23:16]<= wdata;
                12'h0CB: stride_r[31:24]<= wdata;
                12'h0CC: abase_r[7:0]   <= wdata;
                12'h0CD: abase_r[15:8]  <= wdata;
                12'h0CE: abase_r[23:16] <= wdata;
                12'h0CF: abase_r[31:24] <= wdata;
                12'h0D0: aw_r[7:0] <= wdata;
                12'h0D1: aw_r[15:8] <= wdata;
                12'h0D2: ah_r[7:0] <= wdata;
                12'h0D3: ah_r[15:8] <= wdata;
                default: ;
            endcase
        end
        q <= 8'h00;
        if (p0) begin
            case (off)
                12'h000: q <= "E";   12'h001: q <= "G";  12'h002: q <= "L";  12'h003: q <= "2";
                12'h004: q <= 8'hC0; 12'h005: q <= 8'h02;
                12'h008: q <= build[7:0];   12'h009: q <= build[15:8];
                12'h00A: q <= build[23:16]; 12'h00B: q <= build[31:24];
                12'h010: q <= irq_en; 12'h014: q <= cause;
                12'h020: q <= ddr_cal[7:0];   12'h021: q <= ddr_cal[15:8];  12'h022: q <= ddr_cal[23:16]; 12'h023: q <= ddr_cal[31:24];
                12'h024: q <= ddr_cal[39:32]; 12'h025: q <= ddr_cal[47:40]; 12'h026: q <= ddr_cal[55:48]; 12'h027: q <= ddr_cal[63:56];
                12'h0A0: q <= ctrl_r; 12'h0A1: q <= cfg_r; 12'h0A2: q <= wbadd_r; 12'h0A3: q <= wbhi_r; 12'h0A4: q <= s_q; 12'h0A5: q <= artctl_r; 12'h0A6: q <= vmode_r;
                12'h0F4: q <= pad1_r[7:0]; 12'h0F5: q <= pad1_r[15:8]; 12'h0F6: q <= pad2_r[7:0]; 12'h0F7: q <= pad2_r[15:8];
                12'h0A8: q <= f_q[7:0]; 12'h0A9: q <= f_q[15:8];
                12'h0B0: q <= d0_q[7:0]; 12'h0B1: q <= d0_q[15:8]; 12'h0B2: q <= d1_q[7:0]; 12'h0B3: q <= d1_q[15:8];
                12'h0B4: q <= d2_q[7:0]; 12'h0B5: q <= d2_q[15:8]; 12'h0B6: q <= d3_q[7:0]; 12'h0B7: q <= d3_q[15:8];
                12'h0B8: q <= d4_q[7:0]; 12'h0B9: q <= d4_q[15:8];
                12'h0C0: q <= l_q; 12'h0C1: q <= n_q; 12'h0C2: q <= o_q[7:0]; 12'h0C3: q <= o_q[15:8];
                12'h0C4: q <= base_r[7:0];  12'h0C5: q <= base_r[15:8];  12'h0C6: q <= base_r[23:16]; 12'h0C7: q <= base_r[31:24];
                12'h0C8: q <= stride_r[7:0]; 12'h0C9: q <= stride_r[15:8]; 12'h0CA: q <= stride_r[23:16]; 12'h0CB: q <= stride_r[31:24];
                12'h0CC: q <= abase_r[7:0]; 12'h0CD: q <= abase_r[15:8]; 12'h0CE: q <= abase_r[23:16]; 12'h0CF: q <= abase_r[31:24];
                12'h0D0: q <= aw_r[7:0]; 12'h0D1: q <= aw_r[15:8]; 12'h0D2: q <= ah_r[7:0]; 12'h0D3: q <= ah_r[15:8];
                default: ;
            endcase
        end
    end
endmodule
