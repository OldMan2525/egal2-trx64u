# Notes for layer2_egal2.v (derived from layer2_vectrex.v / gen_layer2_vectrex.py)

Same port list as layer2_vectrex.v (tools/check_layer2_ports.py checks it); egal2 core replaces vectrex_core. Clocks in brackets.

| Contract ports | Feed | Clock |
|---|---|---|
| sys_clk, vmode_sys[1:0] | egal2_nco (vmode), egal2_core clk, egal2_input, egal2_win | sys_clk |
| core_reset_req, sys_rst, regs ctrl[0] (sync 2 flops) | egal2_core.reset = rst_q (rst_q <= sys_rst or core_reset_req or ctrl_s2[0]; reset initial 1) | sys_clk |
| c64_halt_req, machine_ctl[1], app_stop, mc_halt_s[1], regs ctrl[1] (synced) | hold -> egal2_nco.hold (ce_mcu stops). Picture writer keeps running. c64_halted = held_q; c64_leds = {4'b0, running} | sys_clk |
| c64_joy1, c64_joy2, c64_keys, regs cfg[0] (synced), regs pad1/pad2 | egal2_input -> in_left/right/fire/select/start of egal2_core (joys/keys active high, joy bit0 up .. bit4 fire) | sys_clk (host signals already sys_clk; input syncs again) |
| dma_req_tgl, dma_addr, dma_we, dma_wdata, regs wbhi, wbadd, ctrl[2] | egal2_win -> dma_done_tgl, dma_rdata_q; rom_we/rom_addr/rom_data -> egal2_core ROM port. dma_rom, dma_bus not needed (window decodes the block-relative address) | sys_clk (toggles resync inside) |
| cw_we, cw_re, cw_addr, cw_wdata -> cw_rdata, cw_ack, cw_irq; build = usr_access, ddr_cal | egal2_regs; px_we/px_re/px_rdata/ev_* go to the pixel writer (egal2_pixw, written elsewhere) | cpu_clk |
| mclk, audio_sample_en | egal2_audio (mclk, sample_en, spk from core) -> audio_l, audio_r | mclk (spk synced inside) |
| e_* DDR2 port, c_rd_data, e_rd_valid, ui_clk, ui_rst | egal2_pixw / frame writer, fb_base, fb_stride, art_base, art_w, art_h, artctl from egal2_regs (cpu_clk values: sync or two-sample-agree in the writer, as Vectrex) | ui_clk |
| dbg_addr / dbg_re / dbg_trx_sel -> j_rdata, j_rvalid | JTAG word mux: word 0 "EGL2", 1 status, 2 frames | sys_clk |
| pix_color/pix_x/pix_y | idle raster for the scaler lock (pix_color = 0, counters as in vectrex_core.v) | sys_clk |

Regs inputs: status = {5'b0, loading, held_q, rst_q} (b0 reset, b1 held, b2 ROM load); dbg0..dbg4 = grid/latch bits, seg bits, art read timeouts, frame requests skipped, speaker toggles.

Tied off as in layer2_vectrex.v (idle values of the host decoupler): IEC_*_O = 1, c64_atn/clk/data_o = 1, all SLOT_* outputs (ADDRDIR/ADDROEn/BA/DATADIR/DATAOEn/IO1n/IO2n/ROMHn/ROMLn = 1, DOTCLK/PHI2 = 0), slot_a = all 1, slot_ahi_t = 1, slot_d_o = FF, slot_d_t = 1, slot_rst_o = 0, slot_rw = 1; ap_* = 0; c64_ce = 1; c_* (second DDR port) = 0; cart_active, cram_rdata, d7ff_*, dbg_ev/own/stop, gate_frz = 0; reu_* , sid_lv_data, sid_sock*_n = 1/0 as there; smp_f_*, tx_view = 0; c2n_*: motor_o 0, write_o 1, read_o 1, sense_o 0, all _en = 0; drive_dbg = 0, drive_leds_n = 111, drv_* outputs (clk_o/data_o 1, rest 0, drv_io_nc = 1), gcr_io_* (ack 0, nc 1, rdata 0); win_port_* = 0; ram_rdata = 0; paddle_* = 0; pp_* = 0; win_cram_* = 0; av_v60 = 0 (50 Hz) unless the picture is 60 Hz.
