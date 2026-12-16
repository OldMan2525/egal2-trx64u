// egal2_pixw.v - Epoch Galaxy II compositor + frame writer (written for TRX64U-MultiCore)
//
// Replaces upstream vfd.v's SDRAM walk + vram.v + video.v. Once per frame request it
//   1. snapshots the VFD segment latch (seg[149:0], sys_clk) by a toggle handshake,
//   2. for each picture row reads the packed artwork row from DDR2 (ART_BASE, one
//      16-bit word per pixel = {mask, bg RGB332}, 8 pixels per 128-bit word),
//   3. composes 8 RGB565 pixels per word with upstream's rule and writes the row to
//      the next of 4 frame buffers (FB_BASE + n * FB_STRIDE, row pitch = art_w * 2 bytes),
//   4. publishes the buffer (latest = {1, 5'b0, n}, seq + 1).
// Upstream rule: mask {grid, row}; lit = seg[grid*15 + row] (grid < 10, row < 15);
// lit -> bg, else bg & 8'b001_001_10; RGB332 -> RGB565 as video.v: r3->{r3,00}, g3->{g3,000}, b2->{b2,000}.
// Geometry comes from registers, so a rotated artwork (480 x 640) needs no change here.
//
// DDR2 port (host ddr2_port.v client): e_addr in 16-bit units (byte address >> 1); e_cmd 000 write
// (data with the command, e_wdf_wren = e_en), 001 read; e_en held until e_rdy; read words return in
// order on c_rd_data with e_rd_valid. A row read that does not complete within 4096 ui_clk is given
// up (counted in 'late'); the frame continues, so a missing read never stops the picture.
//
// Clocks: seg in sys_clk; everything else ui_clk. Register inputs (cpu_clk) pass 'two samples agree'.
// seg_hold crosses as a stable bus under the toggle handshake (constrain with set_max_delay
// -datapath_only or a false path; it is written only while the ui side waits for ack).
`timescale 1ns / 1ps
module egal2_pixw #(
    parameter integer MAXW = 640            // longest row (pixels); line buffer = MAXW/8 words
) (
    input  wire         sys_clk,
    input  wire [149:0] seg,

    input  wire         ui_clk,
    input  wire         ui_rst,
    input  wire         frame_req_tgl,     // any domain: each toggle asks for one frame
    input  wire         art_on,            // ARTCTL b0
    input  wire [31:0]  art_base,
    input  wire [31:0]  fb_base,
    input  wire [31:0]  fb_stride,
    input  wire [15:0]  art_w,             // multiple of 8, <= MAXW
    input  wire [15:0]  art_h,

    output reg  [7:0]   latest = 8'd0,     // ui_clk: b7 valid, b1:0 buffer
    output reg  [7:0]   seq = 8'd0,
    output reg  [15:0]  overruns = 16'd0,  // requests that came while a frame was being drawn
    output reg  [15:0]  late = 16'd0,      // row reads given up
    output reg  [15:0]  frames = 16'd0,
    output reg          frame_tgl = 1'b0,

    output reg  [26:0]  e_addr = 27'd0,
    output wire [2:0]   e_cmd,
    output wire         e_en,
    input  wire         e_rdy,
    output reg  [127:0] e_wdf_data = 128'd0,
    output wire [15:0]  e_wdf_mask,
    output wire         e_wdf_wren,
    input  wire         e_rd_valid,
    input  wire [127:0] c_rd_data
);
    localparam integer WORDS_MAX = MAXW / 8;

    // ---------------------------------------------------------------- segment snapshot (sys_clk side)
    (* ASYNC_REG = "TRUE" *) reg [1:0] sreq_s = 2'b00;
    reg         sack = 1'b0;
    reg [149:0] seg_hold = 150'd0;
    reg         snap_req = 1'b0;                  // ui_clk
    always @(posedge sys_clk) begin
        sreq_s <= {sreq_s[0], snap_req};
        if (sreq_s[1] != sack) begin
            seg_hold <= seg;
            sack     <= sreq_s[1];
        end
    end

    // ---------------------------------------------------------------- ui_clk side
    (* ASYNC_REG = "TRUE" *) reg [2:0] fr_s = 3'b000;
    (* ASYNC_REG = "TRUE" *) reg [1:0] sack_s = 2'b00;
    (* ASYNC_REG = "TRUE" *) reg [1:0] on_s = 2'b00;
    reg [31:0] ab_a = 0, ab_b = 0, ab_q = 32'h01100000;
    reg [31:0] fb_a = 0, fb_b = 0, fb_q = 32'h01D00000;
    reg [31:0] st_a = 0, st_b = 0, st_q = 32'h00100000;
    reg [15:0] w_a = 0,  w_b = 0,  w_q = 16'd640;
    reg [15:0] h_a = 0,  h_b = 0,  h_q = 16'd480;
    always @(posedge ui_clk) begin
        fr_s   <= {fr_s[1:0], frame_req_tgl};
        sack_s <= {sack_s[0], sack};
        on_s   <= {on_s[0], art_on};
        ab_a <= art_base;  ab_b <= ab_a; if (ab_a == ab_b) ab_q <= ab_b;
        fb_a <= fb_base;   fb_b <= fb_a; if (fb_a == fb_b) fb_q <= fb_b;
        st_a <= fb_stride; st_b <= st_a; if (st_a == st_b) st_q <= st_b;
        w_a  <= art_w;     w_b  <= w_a;  if (w_a == w_b)   w_q  <= w_b;
        h_a  <= art_h;     h_b  <= h_a;  if (h_a == h_b)   h_q  <= h_b;
    end
    wire frame_req = fr_s[2] != fr_s[1];

    // line buffer: one artwork row, read data in, compose from it
    reg [127:0] lb [0:WORDS_MAX-1];
    reg [127:0] lb_q = 128'd0;
    reg [7:0]   lb_wa = 8'd0, lb_ra = 8'd0;
    always @(posedge ui_clk) begin
        if (e_rd_valid) lb[lb_wa] <= c_rd_data;
        lb_q <= lb[lb_ra];
    end

    // compose 8 pixels
    reg  [149:0] sq = 150'd0;
    function [15:0] px565(input [15:0] a, input [149:0] s);
        reg [3:0] g, r;
        reg [7:0] bg, c;
        reg       lit;
        begin
            g = a[15:12]; r = a[11:8]; bg = a[7:0];
            lit = (g < 4'd10 && r != 4'd15) ? s[g * 15 + r] : 1'b0;
            c = lit ? bg : (bg & 8'b0010_0110);
            px565 = {c[7:5], 2'b00, c[4:2], 3'b000, c[1:0], 3'b000};
        end
    endfunction
    wire [127:0] comp;
    genvar k;
    generate for (k = 0; k < 8; k = k + 1) begin : g_px
        assign comp[16*k +: 16] = px565(lb_q[16*k +: 16], sq);
    end endgenerate

    // state machine
    localparam S_IDLE = 0, S_SNAP = 1, S_ROW = 2, S_RD = 3, S_RDW = 4, S_WA = 5, S_WB = 6, S_WR = 7, S_NEXT = 8, S_DONE = 9;
    reg [3:0]  st = S_IDLE;
    reg [1:0]  wb = 2'd0;
    reg [26:0] fbuf = 27'd0, frow = 27'd0, arow = 27'd0;
    reg [15:0] y = 16'd0;
    reg [7:0]  words = 8'd0, iss = 8'd0, wi = 8'd0;
    reg [11:0] to = 12'd0;
    reg        rd_ok = 1'b0;
    reg        e_en_i = 1'b0;
    reg [2:0]  e_cmd_i = 3'b000;
    wire [26:0] pitch = {11'd0, w_q};                 // row pitch in 16-bit units = width

    assign e_en       = e_en_i;
    assign e_cmd      = e_cmd_i;
    assign e_wdf_wren = (e_cmd_i == 3'b000) ? e_en_i : 1'b0;
    assign e_wdf_mask = 16'h0000;

    always @(posedge ui_clk) begin
        if (frame_req && st != S_IDLE) overruns <= overruns + 16'd1;
        if (e_rd_valid) lb_wa <= lb_wa + 8'd1;
        if (ui_rst) begin
            st <= S_IDLE; e_en_i <= 1'b0;
        end else case (st)
            S_IDLE: if (frame_req && on_s[1]) begin
                snap_req <= ~snap_req;
                st <= S_SNAP;
            end
            S_SNAP: if (sack_s[1] == snap_req) begin
                sq    <= seg_hold;
                words <= w_q[10:3];
                case (wb)
                    2'd0: fbuf <= fb_q[27:1];
                    2'd1: fbuf <= fb_q[27:1] + st_q[27:1];
                    2'd2: fbuf <= fb_q[27:1] + (st_q[27:1] << 1);
                    default: fbuf <= fb_q[27:1] + (st_q[27:1] << 1) + st_q[27:1];
                endcase
                arow <= ab_q[27:1];
                y <= 16'd0;
                st <= S_ROW;
            end
            S_ROW: begin
                frow <= fbuf;                          // fbuf advances by pitch each row (below)
                iss <= 8'd0; lb_wa <= 8'd0; to <= 12'd0; rd_ok <= 1'b1;
                st <= S_RD;
            end
            // issue the row's reads back to back
            S_RD: begin
                to <= to + 12'd1;
                if (!e_en_i) begin
                    e_addr  <= arow + ({19'd0, iss} << 3);
                    e_cmd_i <= 3'b001;
                    e_en_i  <= 1'b1;
                end else if (e_rdy) begin
                    e_en_i <= 1'b0;
                    iss <= iss + 8'd1;
                    if (iss == words - 8'd1) st <= S_RDW;
                end
                if (to == 12'hFFF) begin e_en_i <= 1'b0; rd_ok <= 1'b0; late <= late + 16'd1; st <= S_RDW; end
            end
            // wait for all read data (or give up and write the row from whatever is in the buffer)
            S_RDW: begin
                to <= to + 12'd1;
                if (lb_wa == words || !rd_ok) begin wi <= 8'd0; st <= S_WA; end
                else if (to == 12'hFFF) begin late <= late + 16'd1; wi <= 8'd0; st <= S_WA; end
            end
            S_WA: begin lb_ra <= wi; st <= S_WB; end      // address the line buffer
            S_WB: st <= S_WR;                             // lb_q valid next clock
            S_WR: begin
                if (!e_en_i) begin
                    e_wdf_data <= comp;
                    e_addr  <= frow + ({19'd0, wi} << 3);
                    e_cmd_i <= 3'b000;
                    e_en_i  <= 1'b1;
                end else if (e_rdy) begin
                    e_en_i <= 1'b0;
                    if (wi == words - 8'd1) st <= S_NEXT;
                    else begin wi <= wi + 8'd1; st <= S_WA; end
                end
            end
            S_NEXT: begin
                arow <= arow + pitch;
                fbuf <= fbuf + pitch;
                y <= y + 16'd1;
                st <= (y == h_q - 16'd1) ? S_DONE : S_ROW;
            end
            S_DONE: begin
                latest <= {6'b100000, wb};
                seq <= seq + 8'd1;
                frames <= frames + 16'd1;
                frame_tgl <= ~frame_tgl;
                wb <= wb + 2'd1;
                st <= S_IDLE;
            end
            default: st <= S_IDLE;
        endcase
    end
endmodule
