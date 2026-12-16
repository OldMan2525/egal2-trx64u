// Models the host (cores/common/dma_win.v): the app's offset in the BASIC block (aperture +0x0000..) arrives as dma_addr 0x4000 + offset with dma_rom = 1.
`timescale 1ns / 1ps
module tb;
    reg clk = 0; always #15 clk = ~clk;
    reg req = 0, we = 0, loading = 0; reg [15:0] addr = 0; reg [7:0] wd = 0, wbhi = 0, wbadd = 0;
    wire done, rom_we, busy; wire [7:0] rd, rom_data; wire [10:0] rom_addr;
    egal2_win dut (.clk(clk), .dma_req_tgl(req), .dma_addr(addr), .dma_we(we), .dma_wdata(wd), .wbhi(wbhi), .wbadd(wbadd), .loading(loading),
        .dma_done_tgl(done), .dma_rdata(rd), .rom_we(rom_we), .rom_addr(rom_addr), .rom_data(rom_data), .busy(busy));
    reg [7:0] rom [0:2047]; reg [2047:0] wrote;
    integer wcount = 0;
    always @(posedge clk) if (rom_we) begin rom[rom_addr] <= rom_data; wrote[rom_addr] <= 1'b1; wcount = wcount + 1; end
    integer fails = 0, i, t;
    reg done_q;
    // one aperture access: app offset in the BASIC block -> host dma_addr
    task access(input [12:0] app_off, input w, input [7:0] d);
        begin
            @(negedge clk); addr = 16'h4000 + app_off; we = w; wd = d; done_q = done; req = ~req;
            t = 0;
            while (done == done_q && t < 200) begin @(negedge clk); t = t + 1; end
            if (t >= 200) begin fails = fails + 1; $display("FAIL timeout at %h", app_off); end
        end
    endtask
    function [7:0] pat(input integer k); pat = (k * 7 + (k >> 8) * 13 + 3) & 8'hFF; endfunction
    initial begin
        wrote = 0;
        wbhi = 8'h01; wbadd = 8'h00; loading = 1; repeat (6) @(negedge clk);
        for (i = 0; i < 2048; i = i + 1) access(i, 1, pat(i));
        for (i = 0; i < 2048; i = i + 1) begin
            if (rom[i] !== pat(i)) begin fails = fails + 1; if (fails < 10) $display("FAIL rom[%0d]=%h want %h", i, rom[i], pat(i)); end
        end
        if (wcount != 2048 || (&wrote) !== 1'b1) begin fails = fails + 1; $display("FAIL write count %0d", wcount); end
        // read back through the aperture
        for (i = 0; i < 2048; i = i + 1) begin
            access(i, 0, 0);
            if (rd !== pat(i)) begin fails = fails + 1; if (fails < 10) $display("FAIL readback %0d = %h want %h", i, rd, pat(i)); end
        end
        // WBADD adds to address bits 15:8
        wbadd = 8'h02; repeat (6) @(negedge clk);
        access(13'h0010, 1, 8'hC3);
        if (rom[11'h210] !== 8'hC3) begin fails = fails + 1; $display("FAIL wbadd write %h", rom[11'h210]); end
        access(13'h0010, 0, 0); if (rd !== 8'hC3) begin fails = fails + 1; $display("FAIL wbadd read %h", rd); end
        wbadd = 8'h00; repeat (6) @(negedge clk);
        // writes ignored when not loading; the shadow stays as it was
        loading = 0; repeat (6) @(negedge clk);
        wcount = 0; access(13'h0005, 1, 8'hEE);
        if (wcount != 0) begin fails = fails + 1; $display("FAIL write while not loading"); end
        access(13'h0005, 0, 0); if (rd !== pat(5)) begin fails = fails + 1; $display("FAIL shadow changed"); end
        loading = 1; repeat (6) @(negedge clk);
        // wrong WBHI / beyond 2 KB: no write, read 0xFF
        wcount = 0; access(13'h0800, 1, 8'h11); if (wcount != 0) begin fails = fails + 1; $display("FAIL write beyond 2 KB"); end
        access(13'h0800, 0, 0); if (rd !== 8'hFF) begin fails = fails + 1; $display("FAIL read beyond 2 KB %h", rd); end
        wbhi = 8'h02; repeat (6) @(negedge clk);
        access(13'h0001, 1, 8'h22); if (wcount != 0) begin fails = fails + 1; $display("FAIL write with wbhi 2"); end
        // KERNAL block (0x2000) addresses linearly: dma_addr 0x2000 + 0x10 -> 0x2010 (outside the ROM)
        wbhi = 8'h01; repeat (6) @(negedge clk);
        @(negedge clk); addr = 16'h2010; we = 1; wd = 8'h77; done_q = done; req = ~req; repeat (20) @(negedge clk);
        if (wcount != 0) begin fails = fails + 1; $display("FAIL kernal-block write reached the ROM"); end
        if (fails == 0) $display("PASS egal2_win"); else $display("FAIL egal2_win (%0d)", fails);
        $finish;
    end
endmodule
