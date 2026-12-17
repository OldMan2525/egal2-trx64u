// The Epoch Galaxy II core's register block as the application uses it. Source: cores/egal2/REGISTERS.md and cores/egal2/rtl/trx/egal2_regs.v (same protocol as the Vectrex's vectrex_regs.v).
// The registers are named by the driver table of the app (drvtab.h, made from the TOML A: cores/egal2/app/gateware.toml and the blocks of the base that sdk.toml names); the offset the core's
// register interface (RegBind, CoreIo rd/wr) takes is the address in the table minus the address of the block "ident", which sits at the start of the core's window (0x101A0000).
#ifndef COREAPP_EGAL2_REGS_H
#define COREAPP_EGAL2_REGS_H

#include "drvtab.h"
#define EGAL2_OFS(addr)   ((addr) - DRV_ident_ADDR)

#define EGAL2_ID0         EGAL2_OFS(DRV_ident_id_ADDR)             // "EGL2"
#define EGAL2_CTRL        EGAL2_OFS(DRV_eg_machine_ctrl_ADDR)      // b0 reset hold, b1 halt (the MCU stops, the picture keeps running), b2 ROM load
#define EGAL2_CTRL_RESET  DRV_eg_machine_ctrl_reset_hold_MASK
#define EGAL2_CTRL_LOAD   DRV_eg_machine_ctrl_load_MASK
#define EGAL2_CFG         EGAL2_OFS(DRV_eg_machine_cfg_ADDR)       // b0 swap joysticks, b2:1 unlit segment style (reserved)
#define EGAL2_WBADD       EGAL2_OFS(DRV_eg_machine_wbadd_ADDR)     // added to bits 15:8 of the bus address
#define EGAL2_WBHI        EGAL2_OFS(DRV_eg_machine_wbhi_ADDR)      // bits 23:16 of the bus address behind the ROM aperture: 0x01 = the MCU ROM
#define EGAL2_STATUS      EGAL2_OFS(DRV_eg_machine_status_ADDR)    // b0 the machine is in reset, b1 held (Freeze), b2 ROM load
#define EGAL2_ST_HELD     DRV_eg_machine_status_held_MASK
#define EGAL2_ARTCTL      EGAL2_OFS(DRV_eg_machine_artctl_ADDR)    // b0 the artwork in the DDR2 is valid: the frame writer draws only while it is set
#define EGAL2_ARTCTL_VALID DRV_eg_machine_artctl_valid_MASK
#define EGAL2_VMODE       EGAL2_OFS(DRV_eg_machine_vmode_ADDR)     // b0 60 Hz idle raster + A/V scan-out (written by the Video system op only; not reg_bind)
#define EGAL2_VMODE_V60   DRV_eg_machine_vmode_v60_MASK
#define EGAL2_FRAMES      EGAL2_OFS(DRV_eg_machine_frames_ADDR)
#define EGAL2_PAD1        EGAL2_OFS(DRV_eg_pads_pad1_ADDR)         // 16 bit, low byte first, the high byte commits: b0 left, b1 right, b2 fire, b3 skill, b4 start
#define EGAL2_PAD2        EGAL2_OFS(DRV_eg_pads_pad2_ADDR)
#define EGAL2_FB_LATEST   EGAL2_OFS(DRV_eg_video_fb_latest_ADDR)   // b7 valid, b1:0 the buffer of the newest complete frame
#define EGAL2_FRAME_SEQ   EGAL2_OFS(DRV_eg_video_frame_seq_ADDR)
#define EGAL2_FB_OVERRUNS EGAL2_OFS(DRV_eg_video_fb_overruns_ADDR)
#define EGAL2_FB_BASE     EGAL2_OFS(DRV_eg_video_fb_base_ADDR)     // 32 bit, DDR2 byte address of buffer 0 (reset value 0x01D00000)
#define EGAL2_FB_STRIDE   EGAL2_OFS(DRV_eg_video_fb_stride_ADDR)   // 32 bit (reset value 0x00100000)
#define EGAL2_ART_BASE    EGAL2_OFS(DRV_eg_art_art_base_ADDR)      // 32 bit, DDR2 byte address of the packed artwork (reset value 0x01100000)
#define EGAL2_ART_W       EGAL2_OFS(DRV_eg_art_art_w_ADDR)         // 16 bit, a multiple of 8: 640, or 480 when rotated
#define EGAL2_ART_H       EGAL2_OFS(DRV_eg_art_art_h_ADDR)         // 16 bit: 480, or 640 when rotated
#define EGAL2_GRID        EGAL2_OFS(DRV_eg_diag_grid_ADDR)
#define EGAL2_SEG         EGAL2_OFS(DRV_eg_diag_seg_ADDR)
#define EGAL2_ART_TIMEOUTS EGAL2_OFS(DRV_eg_diag_art_timeouts_ADDR)
#define EGAL2_REQ_SKIPPED EGAL2_OFS(DRV_eg_diag_req_skipped_ADDR)
#define EGAL2_SPK_TOGGLES EGAL2_OFS(DRV_eg_diag_spk_toggles_ADDR)

// the picture: four buffers of ART_W x ART_H RGB565 at the core's reset values of FB_BASE / FB_STRIDE (row pitch ART_W * 2)
#define EGAL2_FB_ADDR          0x01D00000u
#define EGAL2_FB_STRIDE_BYTES  0x00100000u

// the packed artwork: the DDR2 byte address the core reads (ART_BASE's reset value), and the offset of it in the app's DDR2 window (which starts at 0x01000000)
#define EGAL2_ART_ADDR         0x01100000u
#define EGAL2_ART_WOFF         (EGAL2_ART_ADDR - 0x01000000u)

// the ROM aperture (2 KB MCU ROM at offset 0): EGAL2_WBHI selects the memory, EGAL2_WBADD = 0
#define EGAL2_HI_MCU       0x01u
#define EGAL2_MCU_BYTES    2048u

// boot.rom (the MiSTer EpochGalaxyII image): background 640 x 480 RGB332, mask 640 x 480, MCU ROM
#define EGAL2_SRC_W        640
#define EGAL2_SRC_H        480
#define EGAL2_BG_OFF       0u
#define EGAL2_MASK_OFF     307200u
#define EGAL2_MCU_OFF      614400u
#define EGAL2_BOOT_BYTES   616448u

#endif
