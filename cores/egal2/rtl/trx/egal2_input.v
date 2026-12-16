// Epoch Galaxy II core: C64 joystick, C64 keys and the USB pads into the machine's five active-high inputs, all synchronised into sys_clk.
//   joyN[4:0] bit 0 up, 1 down, 2 left, 3 right, 4 fire, 1 = active (host/app_input.v: 'everything active high = pressed'; vectrex_keys.v:262,278-291)
//   keys[col*8+row] = 1 while down (host/c64u_keyboard.v header; vectrex_keys.v:261): F1 = 4, F3 = 5, A = 10, D = 18, Space = 60 (vectrex_keys.v:281-285);
//   cursor left/right key = 2 (col 0, row 2: C64 matrix, same column as F7=3/F1=4, NOT in the Vectrex sources); left = that key with a shift,
//   LSHIFT = 15 (col 1, row 7), RSHIFT = 52 (col 6, row 4) (C64 matrix, not in the sources either).
//   pads (16 bit, cpu_clk domain, REGISTERS.md): b0 left b1 right b2 fire b3 select b4 start; taken when two successive samples agree.
// Joystick port: cfg b0 = 0 uses C64 port 2 (joy2), 1 uses port 1 (joy1), as vectrex_keys.v player 1.
`timescale 1ns / 1ps
module egal2_input (
    input  wire        clk,
    input  wire [4:0]  joy1, joy2,
    input  wire [63:0] keys,
    input  wire        cfg_swap,
    input  wire [15:0] pad1, pad2,
    output wire        left, right, fire, select, start
);
    (* ASYNC_REG = "TRUE" *) reg [4:0] j1a = 0, j1b = 0, j2a = 0, j2b = 0;
    (* ASYNC_REG = "TRUE" *) reg [63:0] ka = 0, kb = 0;
    (* ASYNC_REG = "TRUE" *) reg [1:0] sw = 2'b00;
    (* ASYNC_REG = "TRUE" *) reg [15:0] p1a = 0, p1b = 0, p2a = 0, p2b = 0;
    reg [15:0] p1q = 0, p2q = 0;
    always @(posedge clk) begin
        j1a <= joy1; j1b <= j1a; j2a <= joy2; j2b <= j2a;
        ka <= keys; kb <= ka;
        sw <= {sw[0], cfg_swap};
        p1a <= pad1; p1b <= p1a; if (p1a == p1b) p1q <= p1b;
        p2a <= pad2; p2b <= p2a; if (p2a == p2b) p2q <= p2b;
    end
    wire [4:0] j = sw[1] ? j1b : j2b;
    wire shift = kb[15] | kb[52];
    wire k_cl = kb[2] & shift, k_cr = kb[2] & ~shift;
    assign left   = j[2] | k_cl | kb[10] | p1q[0] | p2q[0];
    assign right  = j[3] | k_cr | kb[18] | p1q[1] | p2q[1];
    assign fire   = j[4] | kb[60] | p1q[2] | p2q[2];
    assign select = kb[5] | p1q[3] | p2q[3];
    assign start  = kb[4] | p1q[4] | p2q[4];
endmodule
