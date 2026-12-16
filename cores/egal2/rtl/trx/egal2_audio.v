// Epoch Galaxy II core: the 1-bit speaker to the host's audio_l / audio_r (mclk domain, audio_sample_en = once per I2S frame, 48 kHz, 256 mclk).
// The speaker bit (sys_clk) is synchronised into mclk and its ones are counted over each audio_sample_en period (as vectrex_core.v takes its sample
// in mclk, host top.v:993). Count c = ones in 256 clocks: out = (c - 128) * 16384 = +-0x200000 (-12 dBFS), then a first-order high-pass
// (a slow low-pass tracks the DC, y = x - dc) with a time constant of 2^11 samples (cutoff about 3.7 Hz).
`timescale 1ns / 1ps
module egal2_audio (
    input  wire               mclk,
    input  wire               sample_en,
    input  wire               spk,
    output wire signed [23:0] audio_l,
    output wire signed [23:0] audio_r
);
    (* ASYNC_REG = "TRUE" *) reg [1:0] sp = 2'b00;
    reg [8:0] ones = 9'd0;
    reg signed [23:0] y = 24'sd0;
    reg signed [36:0] lpf = 37'sd0;                      // dc estimate * 2^11
    wire [8:0] total = ones + {8'd0, sp[1]};
    wire signed [23:0] x  = ($signed({1'b0, total}) - 10'sd128) * 24'sd16384;
    wire signed [23:0] dc = lpf >>> 11;
    always @(posedge mclk) begin
        sp <= {sp[0], spk};
        if (sample_en) begin
            ones <= 9'd0;
            y    <= x - dc;
            lpf  <= lpf + x - dc;
        end else ones <= ones + {8'd0, sp[1]};
    end
    assign audio_l = y;
    assign audio_r = y;
endmodule
