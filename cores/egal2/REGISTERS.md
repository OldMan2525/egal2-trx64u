# egal2 register map (core window, cpu_clk; app sees it at 0x101A0000)

Same protocol as vectrex_regs.v (ack one clock after re/we, read data registered, page 6 forwarded to the pixel layer).
Multi-byte values are little endian. Values read from other clock domains pass a 'two samples agree' filter.

| Offset | Name | R/W | Reset | Meaning |
|---|---|---|---|---|
| 000-003 | ID | R | "EGL2" | must equal the descriptor ID |
| 004 / 005 | CAPS / CAPS2 | R | 0xC0 / 0x02 | as Vectrex |
| 008-00B | BUILD | R | | build word from layer 2 |
| 010 | IRQ_EN | RW | 0 | |
| 014 | IRQ_CAUSE | RW1C | 0 | b5 frame, b6 vsync, b7 flip (as Vectrex) |
| 020-027 | DDR_CAL | R | | |
| 0A0 | CTRL | RW | 0x00 | b0 reset hold, b1 halt (MCU enable held, picture keeps running), b2 ROM load (window writes the MCU ROM) |
| 0A1 | CFG | RW | 0x00 | b0 swap joysticks; b2:1 unlit style (0 dim as upstream, 1 off, 2 faint), reserved for phase 10 |
| 0A2 | WBADD | RW | 0 | added to bus address bits 15:8 (egal2_win) |
| 0A3 | WBHI | RW | 0 | bus address bits 23:16: 0x01 = MCU ROM (2 KB) |
| 0A4 | STATUS | R | | b0 machine in reset, b1 held, b2 ROM load |
| 0A5 | ARTCTL | RW | 0x00 | b0 artwork valid in DDR2 (app sets it after loading and verifying; the frame writer draws only while set) |
| 0A8-0A9 | FRAMES | R | | frames drawn |
| 0B0-0B9 | DIAG | R | | 16-bit probes: grid/latch bits 0-15, seg bits 16-31, art read timeouts, frame requests skipped, speaker toggles |
| 0C0 | FB_LATEST | R | | b7 valid, b1:0 newest complete buffer |
| 0C1 | FRAME_SEQ | R | | |
| 0C2-0C3 | FB_OVERRUNS | R | | frame requests that arrived while a frame was still being drawn |
| 0C4-0C7 | FB_BASE | RW | 0x01D00000 | 4 buffers, RGB565, row pitch = ART_W * 2 bytes |
| 0C8-0CB | FB_STRIDE | RW | 0x00100000 | |
| 0CC-0CF | ART_BASE | RW | 0x01100000 | packed artwork: one 16-bit word per pixel = {mask, bg RGB332}, row pitch ART_W * 2 bytes |
| 0D0-0D1 | ART_W | RW | 640 | picture width (multiple of 8; 480 when rotated) |
| 0D2-0D3 | ART_H | RW | 480 | picture height (640 when rotated) |
| 0F4-0F5 | PAD1 | RW | 0 | USB pad 1: low byte latched, high-byte write commits {hi, lo}; b0 left b1 right b2 fire b3 skill (select) b4 start |
| 0F6-0F7 | PAD2 | RW | 0 | USB pad 2, same layout (both pads drive the one player) |

## Machine inputs (all active high into egal2_core)
left / right / fire / select / start = C64 joystick (port by CFG b0) | C64 keys | PAD1 | PAD2.
C64 keys: cursor left/right (and A/D), Space = fire, F1 = start, F3 = select (skill).
