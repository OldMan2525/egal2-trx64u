// Epoch Galaxy II core: the 399,998 Hz MCU clock enable from the host's sys_clk (upstream: 100 MHz * 67108 / 2^24). Derived from vectrex_nco.v
// (32-bit phase accumulator, increment chosen by the System Mode vmode_sys). 'hold' suppresses ce (pause / halt); the accumulator keeps running so
// the average rate is exact again on release.
`timescale 1ns / 1ps
module egal2_nco #(
    parameter integer F_HZ     = 399998,
    parameter integer CLK_HZ_0 = 31527778,
    parameter integer CLK_HZ_1 = 32725694,
    parameter integer CLK_HZ_2 = 32765152,
    parameter integer CLK_HZ_3 = 31584821
) (
    input  wire       clk,
    input  wire [1:0] vmode,
    input  wire       hold,
    output reg        ce = 1'b0
);
    function [31:0] inc(input [63:0] f, input [63:0] c);
        reg [63:0] r;
        begin
            r = ((f << 32) + (c >> 1)) / c;
            inc = r[31:0];
        end
    endfunction
    localparam [31:0] I0 = inc(F_HZ, CLK_HZ_0), I1 = inc(F_HZ, CLK_HZ_1), I2 = inc(F_HZ, CLK_HZ_2), I3 = inc(F_HZ, CLK_HZ_3);
    reg [31:0] i_q = I0;
    reg [31:0] acc = 32'd0;
    wire [32:0] s = {1'b0, acc} + {1'b0, i_q};
    always @(posedge clk) begin
        case (vmode)
            2'd0: i_q <= I0;
            2'd1: i_q <= I1;
            2'd2: i_q <= I2;
            default: i_q <= I3;
        endcase
        acc <= s[31:0];
        ce  <= s[32] & ~hold;
    end
endmodule
