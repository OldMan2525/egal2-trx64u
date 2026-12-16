`timescale 1ns / 1ps
module tb;
    reg clk = 0; always #15 clk = ~clk;
    reg [4:0] j1 = 0, j2 = 0; reg [63:0] keys = 0; reg swap = 0; reg [15:0] p1 = 0, p2 = 0;
    wire l, r, f, s, st;
    egal2_input dut (.clk(clk), .joy1(j1), .joy2(j2), .keys(keys), .cfg_swap(swap), .pad1(p1), .pad2(p2), .left(l), .right(r), .fire(f), .select(s), .start(st));
    integer fails = 0;
    task idle; begin j1 = 0; j2 = 0; keys = 0; swap = 0; p1 = 0; p2 = 0; repeat (6) @(negedge clk); end endtask
    task chk(input [255:0] name, input [4:0] e);   // {left,right,fire,select,start}
        begin repeat (6) @(negedge clk);
            if ({l, r, f, s, st} !== e) begin fails = fails + 1; $display("FAIL %0s: got %b want %b", name, {l, r, f, s, st}, e); end
        end
    endtask
    initial begin
        idle; chk("idle", 5'b00000);
        j2 = 5'b00100; chk("joy2 left (port 2 default)", 5'b10000);
        j2 = 5'b01000; chk("joy2 right", 5'b01000);
        j2 = 5'b10000; chk("joy2 fire", 5'b00100);
        j2 = 5'b00011; chk("joy2 up/down ignored", 5'b00000);
        j1 = 5'b01100; j2 = 0; chk("joy1 ignored without swap", 5'b00000);
        swap = 1; chk("joy1 with swap: left+right", 5'b11000);
        j2 = 5'b10000; chk("joy2 ignored with swap", 5'b11000);
        idle; keys[10] = 1; chk("key A", 5'b10000);
        idle; keys[18] = 1; chk("key D", 5'b01000);
        idle; keys[2] = 1; chk("cursor right", 5'b01000);
        keys[15] = 1; chk("cursor + lshift = left", 5'b10000);
        keys[15] = 0; keys[52] = 1; chk("cursor + rshift = left", 5'b10000);
        idle; keys[60] = 1; chk("space fire", 5'b00100);
        idle; keys[4] = 1; chk("F1 start", 5'b00001);
        idle; keys[5] = 1; chk("F3 select", 5'b00010);
        idle; keys[9] = 1; keys[56] = 1; chk("other keys ignored", 5'b00000);
        idle; p1 = 16'h0001; chk("pad1 left", 5'b10000);
        p1 = 16'h0002; chk("pad1 right", 5'b01000);
        p1 = 16'h0004; chk("pad1 fire", 5'b00100);
        p1 = 16'h0008; chk("pad1 select", 5'b00010);
        p1 = 16'h0010; chk("pad1 start", 5'b00001);
        p1 = 16'hFFE0; chk("pad1 other bits ignored", 5'b00000);
        p1 = 0; p2 = 16'h0014; chk("pad2 fire+start", 5'b00101);
        idle; p1 = 16'h0001; j2 = 5'b01000; keys[5] = 1; chk("OR of all", 5'b11010);
        // pad glitch: a single-sample change does not get through (two samples must agree)
        idle; @(negedge clk); p1 = 16'h0004; @(posedge clk); #1 p1 = 0; repeat (6) @(negedge clk);
        if (f) begin fails = fails + 1; $display("FAIL pad glitch passed"); end
        if (fails == 0) $display("PASS egal2_input"); else $display("FAIL egal2_input (%0d)", fails);
        $finish;
    end
endmodule
