`timescale 1ns / 1ps
module tb;
    // four sys_clk rates (host/mode_ctl.v modes 0..3), one DUT each
    reg c0 = 0, c1 = 0, c2 = 0, c3 = 0;
    always #(1e9/31527778.0/2) c0 = ~c0;
    always #(1e9/32725694.0/2) c1 = ~c1;
    always #(1e9/32765152.0/2) c2 = ~c2;
    always #(1e9/31584821.0/2) c3 = ~c3;
    reg hold = 0;
    wire e0, e1, e2, e3;
    egal2_nco d0 (.clk(c0), .vmode(2'd0), .hold(hold), .ce(e0));
    egal2_nco d1 (.clk(c1), .vmode(2'd1), .hold(hold), .ce(e1));
    egal2_nco d2 (.clk(c2), .vmode(2'd2), .hold(hold), .ce(e2));
    egal2_nco d3 (.clk(c3), .vmode(2'd3), .hold(hold), .ce(e3));
    integer n0 = 0, n1 = 0, n2 = 0, n3 = 0;
    always @(posedge c0) if (e0) n0 = n0 + 1;
    always @(posedge c1) if (e1) n1 = n1 + 1;
    always @(posedge c2) if (e2) n2 = n2 + 1;
    always @(posedge c3) if (e3) n3 = n3 + 1;
    integer fails = 0;
    task chk(input integer m, input integer n);
        real hz;
        begin
            hz = n / 0.020;
            $display("mode %0d: %0d enables in 20 ms = %0.1f Hz", m, n, hz);
            if (hz < 399998.0 * 0.999 || hz > 399998.0 * 1.001) begin fails = fails + 1; $display("FAIL mode %0d rate", m); end
        end
    endtask
    initial begin
        #20_000_000;
        chk(0, n0); chk(1, n1); chk(2, n2); chk(3, n3);
        hold = 1; #1000;
        n0 = 0; n1 = 0; n2 = 0; n3 = 0;
        #1_000_000;
        if (n0 + n1 + n2 + n3 != 0) begin fails = fails + 1; $display("FAIL hold still gives enables (%0d)", n0 + n1 + n2 + n3); end
        if (fails == 0) $display("PASS egal2_nco"); else $display("FAIL egal2_nco");
        $finish;
    end
endmodule
