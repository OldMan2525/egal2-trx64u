`timescale 1ns / 1ps
module tb;
    reg mclk = 0; always #40.69 mclk = ~mclk;           // 12.288 MHz
    reg [7:0] cnt = 0; reg en = 0;
    always @(posedge mclk) begin cnt <= cnt + 1; en <= (cnt == 8'd255); end
    reg spk = 0;
    wire signed [23:0] l, r;
    egal2_audio dut (.mclk(mclk), .sample_en(en), .spk(spk), .audio_l(l), .audio_r(r));
    integer fails = 0, n = 0;
    integer mx = -9999999, mn = 9999999; real sum = 0; integer k = 0;
    reg meas = 0;
    always @(posedge mclk) if (en) begin
        n = n + 1;
        if (meas) begin
            if (l > mx) mx = l; if (l < mn) mn = l; sum = sum + l; k = k + 1;
        end
    end
    always #500000 spk = ~spk;                           // 1 kHz square (asynchronous to mclk)
    reg run1k = 1;
    initial begin
        spk = 0;
        #1_000_000_000;                                  // settle 1 s
        meas = 1; #200_000_000; meas = 0;                // 200 ms, 200 cycles of 1 kHz
        $display("1 kHz: max %0d min %0d mean %0f over %0d samples", mx, mn, sum / k, k);
        if (mx < 16'sd0 + 2000000 || mx > 2200000) begin fails = fails + 1; $display("FAIL max amplitude"); end
        if (mn > -2000000 || mn < -2200000) begin fails = fails + 1; $display("FAIL min amplitude"); end
        if (mx + mn > 150000 || mx + mn < -150000) begin fails = fails + 1; $display("FAIL asymmetric"); end
        if (sum / k > 100000 || sum / k < -100000) begin fails = fails + 1; $display("FAIL mean not near zero"); end
        // constant high: decays to ~0 (after the 5-tau of 43 ms * 5 plus margin)
        force spk = 1'b1; #1_000_000_000;
        $display("constant 1 after 1 s: %0d", l);
        if (l > 2000 || l < -2000) begin fails = fails + 1; $display("FAIL constant does not decay"); end
        force spk = 1'b0; #1_000_000_000;
        $display("constant 0 after 1 s: %0d", l);
        if (l > 2000 || l < -2000) begin fails = fails + 1; $display("FAIL constant 0 does not decay"); end
        if (l !== r) begin fails = fails + 1; $display("FAIL l != r"); end
        if (fails == 0) $display("PASS egal2_audio"); else $display("FAIL egal2_audio");
        $finish;
    end
endmodule
