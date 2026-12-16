`timescale 1ns / 1ps
module tb;
    reg clk = 0; always #5 clk = ~clk;
    reg we = 0, re = 0; reg [16:0] addr = 0; reg [7:0] wdata = 0; wire [7:0] rdata; wire ack, irq;
    wire px_we, px_re;
    wire [7:0] ctrl, cfg, wbhi, wbadd, artctl; wire [15:0] pad1, pad2, art_w, art_h; wire [31:0] fb_base, fb_stride, art_base;
    reg evf = 0, evv = 0, evl = 0;
    egal2_regs dut (.clk(clk), .we(we), .re(re), .addr(addr), .wdata(wdata), .rdata(rdata), .ack(ack), .irq(irq),
        .build(32'hA1B2C3D4), .ddr_cal(64'h1122334455667788), .px_we(px_we), .px_re(px_re), .px_rdata(8'h5A),
        .ev_vsync(evv), .ev_flip(evl), .ev_frame(evf),
        .ctrl(ctrl), .cfg(cfg), .wbhi(wbhi), .wbadd(wbadd), .artctl(artctl), .pad1(pad1), .pad2(pad2),
        .fb_base(fb_base), .fb_stride(fb_stride), .art_base(art_base), .art_w(art_w), .art_h(art_h),
        .status(8'h05), .frames(16'h1234), .fb_latest(8'h81), .fb_seq(8'h07), .fb_over(16'h0102),
        .dbg0(16'h1000), .dbg1(16'h2001), .dbg2(16'h3002), .dbg3(16'h4003), .dbg4(16'h5004));
    integer fails = 0;
    task wr(input [11:0] a, input [7:0] d);
        begin @(negedge clk); addr = {5'd0, a}; wdata = d; we = 1; @(negedge clk); we = 0; end
    endtask
    task rd(input [11:0] a, output [7:0] d);
        begin @(negedge clk); addr = {5'd0, a}; re = 1; @(negedge clk); re = 0; @(negedge clk); d = rdata; end
    endtask
    task expect8(input [11:0] a, input [7:0] e);
        reg [7:0] d;
        begin rd(a, d); if (d !== e) begin fails = fails + 1; $display("FAIL reg %03h read %02h want %02h", a, d, e); end end
    endtask
    integer i;
    reg [7:0] d;
    initial begin
        repeat (8) @(negedge clk);
        expect8(12'h000, "E"); expect8(12'h001, "G"); expect8(12'h002, "L"); expect8(12'h003, "2");
        expect8(12'h004, 8'hC0); expect8(12'h005, 8'h02);
        expect8(12'h008, 8'hD4); expect8(12'h00B, 8'hA1); expect8(12'h020, 8'h88); expect8(12'h027, 8'h11);
        // reset values
        expect8(12'h010, 0); expect8(12'h014, 0); expect8(12'h0A0, 0); expect8(12'h0A1, 0); expect8(12'h0A2, 0); expect8(12'h0A3, 0); expect8(12'h0A5, 0);
        expect8(12'h0F4, 0); expect8(12'h0F5, 0); expect8(12'h0F6, 0); expect8(12'h0F7, 0);
        expect8(12'h0C4, 8'h00); expect8(12'h0C5, 8'h00); expect8(12'h0C6, 8'hD0); expect8(12'h0C7, 8'h01);
        expect8(12'h0C8, 8'h00); expect8(12'h0C9, 8'h00); expect8(12'h0CA, 8'h10); expect8(12'h0CB, 8'h00);
        expect8(12'h0CC, 8'h00); expect8(12'h0CD, 8'h00); expect8(12'h0CE, 8'h10); expect8(12'h0CF, 8'h01);
        expect8(12'h0D0, 8'h80); expect8(12'h0D1, 8'h02); expect8(12'h0D2, 8'hE0); expect8(12'h0D3, 8'h01);
        if (art_w !== 16'd640 || art_h !== 16'd480 || art_base !== 32'h01100000 || fb_base !== 32'h01D00000 || fb_stride !== 32'h00100000) begin fails = fails + 1; $display("FAIL reset outputs"); end
        // read-only values
        expect8(12'h0A4, 8'h05); expect8(12'h0A8, 8'h34); expect8(12'h0A9, 8'h12); expect8(12'h0C0, 8'h81); expect8(12'h0C1, 8'h07);
        expect8(12'h0C2, 8'h02); expect8(12'h0C3, 8'h01);
        expect8(12'h0B0, 8'h00); expect8(12'h0B1, 8'h10); expect8(12'h0B2, 8'h01); expect8(12'h0B3, 8'h20); expect8(12'h0B4, 8'h02); expect8(12'h0B5, 8'h30);
        expect8(12'h0B6, 8'h03); expect8(12'h0B7, 8'h40); expect8(12'h0B8, 8'h04); expect8(12'h0B9, 8'h50);
        // write ID, must not change
        wr(12'h000, 8'h00); expect8(12'h000, "E");
        // RW registers: write a pattern, read back
        wr(12'h010, 8'hE0); expect8(12'h010, 8'hE0);
        wr(12'h0A0, 8'h07); expect8(12'h0A0, 8'h07);
        wr(12'h0A1, 8'h05); expect8(12'h0A1, 8'h05);
        wr(12'h0A2, 8'h12); expect8(12'h0A2, 8'h12);
        wr(12'h0A3, 8'h01); expect8(12'h0A3, 8'h01);
        wr(12'h0A5, 8'h01); expect8(12'h0A5, 8'h01);
        if (ctrl !== 8'h07 || cfg !== 8'h05 || wbadd !== 8'h12 || wbhi !== 8'h01 || artctl !== 8'h01) begin fails = fails + 1; $display("FAIL outputs"); end
        for (i = 0; i < 4; i = i + 1) begin
            wr(12'h0C4 + i, 8'h10 + i); expect8(12'h0C4 + i, 8'h10 + i);
            wr(12'h0C8 + i, 8'h20 + i); expect8(12'h0C8 + i, 8'h20 + i);
            wr(12'h0CC + i, 8'h30 + i); expect8(12'h0CC + i, 8'h30 + i);
        end
        if (fb_base !== 32'h13121110 || fb_stride !== 32'h23222120 || art_base !== 32'h33323130) begin fails = fails + 1; $display("FAIL 32-bit outputs %h %h %h", fb_base, fb_stride, art_base); end
        for (i = 0; i < 2; i = i + 1) begin
            wr(12'h0D0 + i, 8'h40 + i); expect8(12'h0D0 + i, 8'h40 + i);
            wr(12'h0D2 + i, 8'h50 + i); expect8(12'h0D2 + i, 8'h50 + i);
        end
        if (art_w !== 16'h4140 || art_h !== 16'h5150) begin fails = fails + 1; $display("FAIL art_w/h"); end
        // pad commit order: low byte alone does not change the output; high byte commits both
        wr(12'h0F4, 8'hAA);
        if (pad1 !== 16'h0000) begin fails = fails + 1; $display("FAIL pad1 changed before commit %h", pad1); end
        wr(12'h0F5, 8'h55);
        if (pad1 !== 16'h55AA) begin fails = fails + 1; $display("FAIL pad1 %h", pad1); end
        expect8(12'h0F4, 8'hAA); expect8(12'h0F5, 8'h55);
        wr(12'h0F6, 8'h12); wr(12'h0F7, 8'h34);
        if (pad2 !== 16'h3412 || pad1 !== 16'h55AA) begin fails = fails + 1; $display("FAIL pad2 %h", pad2); end
        // high byte written alone commits with the old latched low byte
        wr(12'h0F5, 8'h01);
        if (pad1 !== 16'h01AA) begin fails = fails + 1; $display("FAIL pad1 hi-only %h", pad1); end
        // IRQ: event, enable, W1C
        @(negedge clk); evf = 1; @(negedge clk); evf = 0; @(negedge clk);
        expect8(12'h014, 8'h20);
        if (!irq) begin fails = fails + 1; $display("FAIL irq not raised"); end
        wr(12'h014, 8'h20); expect8(12'h014, 8'h00);
        if (irq) begin fails = fails + 1; $display("FAIL irq not cleared"); end
        // page 6 forwarded
        @(negedge clk); addr = 17'h06010; re = 1; #1; if (!px_re) begin fails = fails + 1; $display("FAIL px_re"); end
        @(negedge clk); if (rdata !== 8'h5A) begin fails = fails + 1; $display("FAIL px_rdata %h", rdata); end
        re = 0;
        if (fails == 0) $display("PASS egal2_regs"); else $display("FAIL egal2_regs (%0d)", fails);
        $finish;
    end
endmodule
