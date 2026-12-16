// Epoch Galaxy II core: the app's ROM aperture (a toggle per byte, host dma_win.v) onto the MCU ROM load port. Derived from vectrex_win.v.
// The host hands block-relative addresses (CHAR 0x0000, KERNAL 0x2000, BASIC 0x4000); the window undoes that (BASIC block = linear 0x0000..0x1FFF),
// adds wbadd to bits 15:8 and puts wbhi on top: bus address = {wbhi, 16'h0000} + linear + {wbadd, 8'h00}.
//   wbhi 0x01, bus 0x010000..0x0107FF: the MCU ROM, 2 KB. Written to the machine (rom_we) only while 'loading' (CTRL b2) is set; a 2 KB shadow
//   RAM keeps a copy for read-back (the machine's ROM has no read port). Reads of anything else return 0xFF.
// One byte per request; rom_addr / rom_data are held after the write, rom_we is a one clock pulse; done toggles when the byte is finished.
`timescale 1ns / 1ps
module egal2_win (
    input  wire        clk,
    input  wire        dma_req_tgl,
    input  wire [15:0] dma_addr,
    input  wire        dma_we,
    input  wire [7:0]  dma_wdata,
    input  wire [7:0]  wbhi,
    input  wire [7:0]  wbadd,
    input  wire        loading,                 // CTRL b2 (any clock; synchronised here)
    output reg         dma_done_tgl = 1'b0,
    output reg  [7:0]  dma_rdata = 8'h00,
    output reg         rom_we = 1'b0,
    output reg  [10:0] rom_addr = 11'd0,
    output reg  [7:0]  rom_data = 8'd0,
    output reg         busy = 1'b0
);
    (* ASYNC_REG = "TRUE" *) reg [2:0] rq = 3'b000;
    (* ASYNC_REG = "TRUE" *) reg [7:0] hi_a = 8'd0, hi_b = 8'd0, ad_a = 8'd0, ad_b = 8'd0;
    (* ASYNC_REG = "TRUE" *) reg [1:0] ld = 2'b00;
    reg [7:0] shadow [0:2047];
    reg [1:0] st = 2'd0;
    reg       sel = 1'b0, wr = 1'b0, gap = 1'b0;
    reg [7:0] rq_q = 8'h00;

    reg [15:0] lin;
    always @* begin
        if (dma_addr[15:13] == 3'b010)      lin = {3'b000, dma_addr[12:0]};              // BASIC block: linear 0x0000..0x1FFF
        else if (dma_addr[15:12] == 4'h0)   lin = {4'h4, dma_addr[11:0]};                // CHAR block:  linear 0x4000..0x4FFF
        else                                lin = dma_addr;                              // KERNAL (0x2000..0x3FFF) and anything else as it is
    end
    wire [23:0] wb_a = {hi_b, lin} + {8'h00, ad_b, 8'h00};
    wire        in_rom = (wb_a[23:11] == 13'h0020);                                      // 0x010000..0x0107FF

    always @(posedge clk) begin
        rq   <= {rq[1:0], dma_req_tgl};
        hi_a <= wbhi;  hi_b <= hi_a;
        ad_a <= wbadd; ad_b <= ad_a;
        ld   <= {ld[0], loading};
        rom_we <= 1'b0;
        if (gap) gap <= 1'b0;                            // one idle clock between bytes
        else case (st)
            2'd0: if (rq[2] != rq[1]) begin
                busy <= 1'b1;
                sel  <= in_rom;
                wr   <= dma_we && in_rom && ld[1];
                rom_addr <= wb_a[10:0];
                rom_data <= dma_wdata;
                rq_q <= dma_wdata;
                st   <= 2'd1;
            end
            2'd1: begin                                  // write strobe / shadow write / read address
                if (wr) begin rom_we <= 1'b1; shadow[rom_addr] <= rom_data; end
                else    rq_q <= shadow[rom_addr];
                st <= 2'd2;
            end
            default: begin
                dma_rdata <= (!dma_we && sel) ? rq_q : (!dma_we ? 8'hFF : 8'h00);
                dma_done_tgl <= ~dma_done_tgl;
                busy <= 1'b0; gap <= 1'b1; st <= 2'd0;
            end
        endcase
    end
endmodule
