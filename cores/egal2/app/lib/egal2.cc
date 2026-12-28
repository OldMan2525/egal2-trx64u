// The Epoch Galaxy II core's application: its descriptor and hooks (cores/egal2/app, own SDK app). Written for this project; the machine is MiSTer-devel/EpochGalaxy2_MiSTer
// (cores/egal2/rtl/NOTICE). Modelled on cores/vectrex/app/lib/vectrex.cc (descriptor, "Video system", the second picture, pads, hotkeys) and coreapp/cores/ti99.cc (ROM through the
// aperture, read back).
//
// THE ROM IS NOT A RomSpec. boot.rom is 616,448 bytes: the background (640 x 480 RGB332), the mask (640 x 480) and the 2 KB MCU ROM. The base reads a ROM file into ONE static
// buffer of 512 KiB before it calls the put operation (coreapp/src/boot.cc rombuf, romfind.cc rom_scratch) and refuses a larger file ("cannot read ..."), so a RomSpec for this file
// can never be put. The descriptor therefore lists no ROM (nroms 0; the host's maintenance page knows the file from its own table, host/app/lib/romreq_table.inc), and the release hook
// opens boot.rom itself and streams it: the MCU ROM through the ROM aperture (read back), the artwork packed into the DDR2 a few rows at a time (every write read back). Every
// start, reset and "Reload ROMs" ends in the release hook, so the same code serves them all. A missing or wrong file leaves the machine held and tells the reason on the menu's notice line.
#include <stdint.h>
#include <stdio.h>
#include <string.h>

#include "hk_defaults.h"
#include "ctx.h"
#include "boot.h"
#include "desc.h"
#include "fsif.h"
#include "romfind.h"
#include "cores.h"
#include "pad.h"
#include "video.h"
#include "picture.h"
#include "sha256.h"
#include "egal2_regs.h"

// ---- settings --------------------------------------------------------------------------------------------------------------------------------------
static const char *const joy_names[]    = { "Port 2", "Port 1" };            // CFG b0 swaps the C64 joystick ports: the machine's joystick is port 2 by default
static const char *const padmap_names[] = { "Default", "Custom" };
static const char *const rot_names[]    = { "0", "90", "180", "270" };      // clockwise from UPRIGHT (0.3.3.2): value v = artwork rotation (v + 3) & 3 of upstream's video.v
// "Video system": as the Vectrex (cores/vectrex/app/lib/vectrex.cc) and the SNES: PAL (50 Hz) or NTSC (60 Hz) through picture_set_system only. The host starts a large core at PAL 50 Hz,
// so without it the Picture list offers 50 Hz rows only. No C64_VIDEOFORMAT write: that would move sys_clk (mode_ctl) and with it the HDMI synthesizer's reference. Default NTSC.
static const char *const vsys_names[]   = { "NTSC (60 Hz)", "PAL (50 Hz)" };
static const RegBind b_joy = { EGAL2_CFG, 0, 1, 0 };
static const Setting settings[4] = {
    { "Video system",  vsys_names,   2, 0, WHEN_LIVE,  "egal2.set_system" },
    { "Joystick port", joy_names,    2, 0, WHEN_LIVE,  0, &b_joy },
    { "Pad map",       padmap_names, 2, 0, WHEN_LIVE,  "pad.set_map" },
    { "Rotate",        rot_names,    4, 0, WHEN_RESET, "egal2.set_rotate" },
};

// ---- the USB pads: bit n of the 16 bit register of each player = pad_names[n] (egal2_input: both pads drive the one player) ----------------------------------
static const char *const pad_names[5] = { "Left", "Right", "Fire", "Skill", "Start" };
static const uint8_t pad_def[5] = { PAD_SRC_LEFT, PAD_SRC_RIGHT, PAD_D3_BOTTOM, PAD_D3_SELECT, PAD_D3_START };
static const PadSpec pad_spec = { { EGAL2_PAD1, EGAL2_PAD2 }, 5, pad_names, pad_def };
static const char *const caps[] = { "pad" };

static const Task tasks[2] = {                       // Reset and Restart Core are rows of the base (SDK 0.9.0, T366)
    { "Map buttons, pad 1", "menu.pad_map_1", 0, 0, false, 0, 0, false, 0, "input" },
    { "Map buttons, pad 2", "menu.pad_map_2", 0, 0, false, 0, 0, false, 0, "input" },
};

// ---- the picture: 640 x 480 (landscape) or 480 x 640 (rotated 90 / 270) -------------------------------------------------------------------------------------
// The descriptor's x0 / y0 / scale only seed the layout: the base lays the picture out for the person's Picture, Scale (Integer / Fit / Fill) and Smoothing (video.cc set_mode,
// videomode.cc video_layout_aspect). At 1080p, Integer shows the landscape picture 2 x 2 (1280 x 960) and the portrait one 1 x 1 (480 x 640: 2 x would be 1280 tall); "Fit" scales the
// portrait picture to 810 x 1080. Both pictures use the same four buffers (row pitch = ART_W * 2); the app switches with Video::select_picture, as the Vectrex does for its smooth picture.
static const VideoDesc portrait_video = { 480, 640, 1, 720, 220, EGAL2_FB_ADDR, EGAL2_FB_STRIDE_BYTES, 4,
                                          EGAL2_FB_LATEST, EGAL2_FRAME_SEQ, EGAL2_FB_BASE, EGAL2_FB_STRIDE, 0, 0, 0 };

// ---- the load of boot.rom ----------------------------------------------------------------------------------------------------------------------------------
// MiSTer's EpochGalaxyII boot.rom, as the author's file: a727275d... (a different file only gets a warning: the person may use another dump)
static const char boot_sha256[] = "a727275d859cf73fa4060233566cac2b4a52f722fab1a57653956634e1d28971";

#define ROWS_PER_BAND 8                         // source rows read at once when the picture is rotated by 90 / 270 degrees

static int g_rot = 3;                            // default 270 (upright); 0 None, 1 90, 2 180, 3 270 (the setting "Rotate", applied at a reset)
static bool g_art_ok;                            // the artwork in the DDR2 is the one of g_art_fp, for the rotation g_art_rot
static int g_art_rot;
static uint32_t g_art_fp;
static uint8_t g_buf[2 * ROWS_PER_BAND * EGAL2_SRC_W];   // 10 KB: background rows, then mask rows (also the 4 KB..10 KB chunk of the fingerprint and the hash)
static uint8_t g_out[2 * EGAL2_SRC_W];           // one packed row (1280 bytes), or the 16 bytes of a band
static uint8_t g_chk[2 * EGAL2_SRC_W];           // the read-back
static uint8_t g_mcu[EGAL2_MCU_BYTES], g_mcu_back[EGAL2_MCU_BYTES];

// Packed word of a pixel, little endian: the low byte is the background (RGB332), the high byte the mask (egal2_pixw reads {mask, bg}).
#define PACK(o, bg, mask) do { (o)[0] = (bg); (o)[1] = (mask); } while (0)

// DDR2 write with read-back of every byte (the window is plain memory, so the compare costs little next to the file reads)
static int ddr_put(CoreCtx *c, uint32_t off, const uint8_t *p, uint32_t n, char *msg, int msglen)
{
    c->io->ddr_write(off, p, n);
    c->io->ddr_read(off, g_chk, n);
    if (memcmp(g_chk, p, n) != 0) {
        uint32_t i = 0;
        while (g_chk[i] == p[i]) i++;
        snprintf(msg, msglen, "artwork: DDR2 read-back differs at +%06X (got %02X want %02X)", (unsigned)(off + i), g_chk[i], p[i]);
        return 1;
    }
    return 0;
}

// boot.rom of the person: the core's own folder alone when the app started from a .cor (as every core since T148), else the board's first directory, then <root>/roms/egal2 of the roots.
static CoreFile *open_boot(CoreCtx *c, char *where, int wherelen)
{
    char dir[96], p[FS_PATH_MAX];
    where[0] = 0;
    if (rom_own_dir(c->cor_path, dir, sizeof(dir))) {
        snprintf(where, wherelen, "%s", dir);
        snprintf(p, sizeof(p), "%s/boot.rom", dir);
        return c->fs->open(p, false);
    }
    if (c->board && c->board->rom_dir) {
        snprintf(where, wherelen, "%s", c->board->rom_dir);
        snprintf(p, sizeof(p), "%s/boot.rom", c->board->rom_dir);
        CoreFile *f = c->fs->open(p, false);
        if (f) return f;
    }
    const char *const *rr = rom_roots_list();                       // since SDK 0.8: the mounted volumes, null-terminated, valid until the next call
    for (int r = 0; rr[r]; r++) {
        snprintf(dir, sizeof(dir), "%s/roms/%s", rr[r], c->desc->folder);
        snprintf(p, sizeof(p), "%s/boot.rom", dir);
        CoreFile *f = c->fs->open(p, false);
        if (f) {
            snprintf(where, wherelen, "%s", dir);
            return f;
        }
        if (r == 0) snprintf(where, wherelen, "%s", dir);   // the first root names the place in the message
    }
    return 0;
}

// FNV-1a over the whole file: what tells "Reload ROMs" that the person changed boot.rom (the DDR2 artwork is then packed again). Sequential reads of 10 KB.
static bool fingerprint(CoreFile *f, uint32_t *out)
{
    uint32_t h = 2166136261u;
    for (uint32_t o = 0; o < EGAL2_BOOT_BYTES; o += sizeof(g_buf)) {
        uint32_t n = EGAL2_BOOT_BYTES - o < sizeof(g_buf) ? EGAL2_BOOT_BYTES - o : (uint32_t)sizeof(g_buf);
        if (!f->read(o, g_buf, n)) return false;
        for (uint32_t i = 0; i < n; i++) h = (h ^ g_buf[i]) * 16777619u;
    }
    *out = h;
    return true;
}

static bool is_known_file(CoreFile *f)
{
    sha256_t s;
    uint8_t d[32];
    char hex[65];
    sha256_init(&s);
    for (uint32_t o = 0; o < EGAL2_BOOT_BYTES; o += sizeof(g_buf)) {
        uint32_t n = EGAL2_BOOT_BYTES - o < sizeof(g_buf) ? EGAL2_BOOT_BYTES - o : (uint32_t)sizeof(g_buf);
        if (!f->read(o, g_buf, n)) return true;          // no verdict: no warning
        sha256_update(&s, g_buf, n);
    }
    sha256_final(&s, d);
    sha256_hex(d, hex);
    printf("[egal2] boot.rom sha256 %s\n", hex);
    return !strcmp(hex, boot_sha256);
}

// The 2 KB MCU ROM through the aperture while CTRL b2 is set (the machine is held), read back.
static int put_mcu(CoreCtx *c, char *msg, int msglen)
{
    c->io->wr(EGAL2_CTRL, EGAL2_CTRL_RESET | EGAL2_CTRL_LOAD);
    c->io->delay_ms(1);
    c->io->wr(EGAL2_WBHI, EGAL2_HI_MCU);
    c->io->wr(EGAL2_WBADD, 0);
    c->io->rom_write(0, g_mcu, EGAL2_MCU_BYTES);
    c->io->rom_read(0, g_mcu_back, EGAL2_MCU_BYTES);
    c->io->wr(EGAL2_CTRL, EGAL2_CTRL_RESET);
    if (memcmp(g_mcu_back, g_mcu, EGAL2_MCU_BYTES) != 0) {
        uint32_t first = 0, nd = 0;
        for (uint32_t i = 0; i < EGAL2_MCU_BYTES; i++)
            if (g_mcu_back[i] != g_mcu[i]) { if (!nd) first = i; nd++; }
        snprintf(msg, msglen, "MCU ROM: read-back differs, %u of %u bytes, first at +%04X (got %02X want %02X)",
                 (unsigned)nd, (unsigned)EGAL2_MCU_BYTES, (unsigned)first, g_mcu_back[first], g_mcu[first]);
        return 1;
    }
    return 0;
}

// Packs the artwork into the DDR2: one little endian 16 bit word per pixel, (mask << 8) | background, rows of ART_W pixels (ART_W * 2 bytes), ART_H rows.
//
// Rotation (the setting "Rotate", clockwise as upstream's video.v, which reads source (sx, sy) = (dst_y, 479 - dst_x) for 90): dst is the picture that is shown, src the file's 640 x 480.
//   0:   dst(x, y) = src(x, y)                       640 x 480
//   90:  dst(x, y) = src(y, 479 - x)                 480 x 640   inverse: src (sx, sy) goes to dst x = 479 - sy, dst y = sx
//   180: dst(x, y) = src(639 - x, 479 - y)           640 x 480   inverse: dst x = 639 - sx, dst y = 479 - sy
//   270: dst(x, y) = src(639 - y, x)                 480 x 640   inverse: dst x = sy, dst y = 639 - sx          (counter clockwise by 90: the source's top left goes to the bottom left)
// The file is read in order and the destination is written by its inverse: 0 and 180 one source row at a time (1280 bytes, one destination row); 90 and 270 ROWS_PER_BAND source rows
// at a time, which are ROWS_PER_BAND adjacent destination pixels (2 * ROWS_PER_BAND bytes) in each of the 640 destination rows, so the file is read sequentially (no seek per pixel)
// and the DDR2 is written in 16 byte pieces, each read back.
static int pack_art(CoreCtx *c, CoreFile *f, int rot, char *msg, int msglen)
{
    uint8_t *const bg = g_buf, *const mk = g_buf + ROWS_PER_BAND * EGAL2_SRC_W;
    if (rot == 0 || rot == 2) {
        for (int sy = 0; sy < EGAL2_SRC_H; sy++) {
            if (!f->read(EGAL2_BG_OFF + (uint32_t)sy * EGAL2_SRC_W, bg, EGAL2_SRC_W) || !f->read(EGAL2_MASK_OFF + (uint32_t)sy * EGAL2_SRC_W, mk, EGAL2_SRC_W)) {
                snprintf(msg, msglen, "cannot read boot.rom (the medium is gone?)");
                return 1;
            }
            const int dy = rot == 0 ? sy : EGAL2_SRC_H - 1 - sy;
            for (int sx = 0; sx < EGAL2_SRC_W; sx++) {
                const int dx = rot == 0 ? sx : EGAL2_SRC_W - 1 - sx;
                PACK(g_out + 2 * dx, bg[sx], mk[sx]);
            }
            if (ddr_put(c, EGAL2_ART_WOFF + (uint32_t)dy * (2 * EGAL2_SRC_W), g_out, 2 * EGAL2_SRC_W, msg, msglen)) return 1;
        }
        return 0;
    }
    // 90 / 270: the picture is EGAL2_SRC_H wide and EGAL2_SRC_W tall
    const uint32_t pitch = 2 * EGAL2_SRC_H;
    for (int sy0 = 0; sy0 < EGAL2_SRC_H; sy0 += ROWS_PER_BAND) {
        if (!f->read(EGAL2_BG_OFF + (uint32_t)sy0 * EGAL2_SRC_W, bg, ROWS_PER_BAND * EGAL2_SRC_W) ||
            !f->read(EGAL2_MASK_OFF + (uint32_t)sy0 * EGAL2_SRC_W, mk, ROWS_PER_BAND * EGAL2_SRC_W)) {
            snprintf(msg, msglen, "cannot read boot.rom (the medium is gone?)");
            return 1;
        }
        for (int dy = 0; dy < EGAL2_SRC_W; dy++) {
            int dx0;                              // the first destination pixel of this piece of the row
            if (rot == 1) {
                // 90: sx = dy; the band's source row sy0 + k lands at dx = 479 - sy0 - k, so the piece, in increasing dx, runs through the band's rows backwards
                dx0 = EGAL2_SRC_H - ROWS_PER_BAND - sy0;
                for (int k = 0; k < ROWS_PER_BAND; k++) {
                    const int r = ROWS_PER_BAND - 1 - k, i = r * EGAL2_SRC_W + dy;
                    PACK(g_out + 2 * k, bg[i], mk[i]);
                }
            } else {
                // 270: sx = 639 - dy; the band's source row sy0 + k lands at dx = sy0 + k
                dx0 = sy0;
                for (int k = 0; k < ROWS_PER_BAND; k++) {
                    const int i = k * EGAL2_SRC_W + (EGAL2_SRC_W - 1 - dy);
                    PACK(g_out + 2 * k, bg[i], mk[i]);
                }
            }
            if (ddr_put(c, EGAL2_ART_WOFF + (uint32_t)dy * pitch + (uint32_t)dx0 * 2, g_out, 2 * ROWS_PER_BAND, msg, msglen)) return 1;
        }
    }
    return 0;
}

static void wr16(CoreCtx *c, uint32_t reg, uint16_t v) { c->io->wr(reg, (uint8_t)v); c->io->wr(reg + 1, (uint8_t)(v >> 8)); }
static void wr32(CoreCtx *c, uint32_t reg, uint32_t v) { for (int i = 0; i < 4; i++) c->io->wr(reg + i, (uint8_t)(v >> (8 * i))); }

// Everything boot.rom gives the machine, with the machine held. 0, or 1 with the reason in msg.
static int load_boot(CoreCtx *c, char *msg, int msglen)
{
    char where[96];
    CoreFile *f = open_boot(c, where, sizeof(where));
    if (!f) {
        snprintf(msg, msglen, "boot.rom not found in %s. Put the MiSTer EpochGalaxyII boot.rom (616,448 bytes) there and choose Reload ROMs.", where);
        return 1;
    }
    int rc = 1;
    const uint32_t size = fs_size32(f->size());
    uint32_t fp = 0;
    if (size != EGAL2_BOOT_BYTES) {
        snprintf(msg, msglen, "boot.rom has %u bytes, the machine takes %u (the MiSTer EpochGalaxyII boot.rom).", (unsigned)size, (unsigned)EGAL2_BOOT_BYTES);
    } else if (!f->read(EGAL2_MCU_OFF, g_mcu, EGAL2_MCU_BYTES) || !fingerprint(f, &fp)) {
        snprintf(msg, msglen, "cannot read boot.rom (the medium is gone?). The machine stays held.");
    } else if (put_mcu(c, msg, msglen)) {
        // msg says why
    } else {
        // The artwork stays in the DDR2 across resets: it is packed again only for another file, another rotation, or a core that was loaded anew (its registers are back at their
        // reset values: ARTCTL reads 0).
        const bool have = g_art_ok && g_art_fp == fp && g_art_rot == g_rot && (c->io->rd(EGAL2_ARTCTL) & EGAL2_ARTCTL_VALID);
        rc = 0;
        if (!have) {
            g_art_ok = false;
            c->io->wr(EGAL2_ARTCTL, 0);                       // the frame writer stops reading the artwork while it is packed
            const uint16_t w = (g_rot & 1) ? EGAL2_SRC_H : EGAL2_SRC_W, h = (g_rot & 1) ? EGAL2_SRC_W : EGAL2_SRC_H;
            wr32(c, EGAL2_ART_BASE, EGAL2_ART_ADDR);
            wr16(c, EGAL2_ART_W, w);
            wr16(c, EGAL2_ART_H, h);
            const uint32_t t0 = c->io->now_ms();
            rc = pack_art(c, f, g_rot, msg, msglen);
            if (!rc) {
                g_art_ok = true;
                g_art_fp = fp;
                g_art_rot = g_rot;
                printf("[egal2] artwork %ux%u packed and verified in %u ms\n", (unsigned)w, (unsigned)h, (unsigned)(c->io->now_ms() - t0));
                if (!is_known_file(f)) {                      // not an error: a told difference (the notice line shows it when the menu opens)
                    snprintf(c->notice, sizeof(c->notice), "boot.rom is not the MiSTer EpochGalaxyII file the core was made with: it may not work.");
                    c->notice_pending = true;
                }
            }
        }
        if (!rc) c->io->wr(EGAL2_ARTCTL, EGAL2_ARTCTL_VALID);
    }
    c->fs->close(f);
    return rc;
}

// ---- operations ---------------------------------------------------------------------------------------------------------------------------------------
static int op_set_system(CoreCtx *c, const OpArgs &a, OpOut &)
{
    picture_set_system(c, a.i(0) == 1 ? VID_SYS_PAL50 : VID_SYS_NTSC60);   // as the Vectrex and the SNES: no C64_VIDEOFORMAT write, the System Mode (sys_clk) stays PAL
    c->io->wr(EGAL2_VMODE, a.i(0) == 1 ? 0 : EGAL2_VMODE_V60);           // the idle raster and A/V scan-out follow it (60 Hz menu recipe); its own register, never reg_bind
    return OPE_OK;
}
// The rotation is written while the core is held (WHEN_RESET): the release hook packs the artwork for it and switches the picture.
static int op_set_rotate(CoreCtx *, const OpArgs &a, OpOut &) { g_rot = (a.i(0) + 3) & 3; return OPE_OK; }   // menu 0 = upright = the artwork turned 270
static const ArgSpec sys_arg[] = { ARG_INT("value", 0, 1) };
static const ArgSpec rot_arg[] = { ARG_INT("value", 0, 3) };

static void egal2_register(OpRegistry &r)
{
    r.contributor("egal2");
    r.add_op("egal2.set_system", sys_arg, 1, op_set_system);
    r.add_op("egal2.set_rotate", rot_arg, 1, op_set_rotate);
}

// ---- control -------------------------------------------------------------------------------------------------------------------------------------------
static int egal2_init(CoreCtx *c, char *, int)
{
    c->io->wr(EGAL2_CTRL, EGAL2_CTRL_RESET);
    c->io->mode_reset(true);
    return 0;
}
// The only place the machine is let go: after boot.rom is in (MCU ROM read back, artwork packed and read back, ARTCTL set). Without it the machine stays held and the notice says why.
static int egal2_release(CoreCtx *c, char *msg, int msglen)
{
    if (load_boot(c, msg, msglen)) {
        printf("[egal2] %s\n", msg);
        snprintf(c->notice, sizeof(c->notice), "%s", msg);
        c->notice_pending = true;
        return 1;                                  // held (CTRL b0 stays set)
    }
    if (c->video) c->video->select_picture((g_rot & 1) ? 1 : 0);   // 480 x 640 for 90 / 270; the buffers are the same
    // Scale: the base gives frame-buffer cores Integer, which shows the upright 480 x 640 picture at 1x on 1080p. Set Fit ONCE (the first start of a version
    // that has this), then leave the person's choice alone. The flag is a settings extra; extras must start with "Pad " (settings.h T156).
    if (c->settings && c->video) {
        char v[8];
        const int si = c->settings->find(SCALE_KEY);
        if (si >= 0 && !c->settings->extra_get("Pad egal2 fit", v, sizeof(v))) {
            c->settings->set(si, VID_SCALE_FIT);
            c->video->set_scale_mode(VID_SCALE_FIT);
            c->settings->extra_set("Pad egal2 fit", "1");
            c->settings->save();
        }
    }
    c->io->wr(EGAL2_CTRL, 0);
    c->io->mode_reset(false);
    return 0;
}

// T162 D3: the state block of the bug report. Side-effect-free reads only.
static const ReportReg report_regs[] = {
    { "CTRL (b0 reset, b1 halt, b2 ROM load)", EGAL2_CTRL, 1 }, { "CFG", EGAL2_CFG, 1 }, { "STATUS (b0 in reset, b1 held, b2 ROM load)", EGAL2_STATUS, 1 },
    { "ARTCTL (b0 artwork valid)", EGAL2_ARTCTL, 1 }, { "ART_W", EGAL2_ART_W, 2 }, { "ART_H", EGAL2_ART_H, 2 },
    { "FRAMES", EGAL2_FRAMES, 2 }, { "FB_LATEST", EGAL2_FB_LATEST, 1 }, { "FRAME_SEQ", EGAL2_FRAME_SEQ, 1 }, { "FB_OVERRUNS", EGAL2_FB_OVERRUNS, 2 },
    { "Art read timeouts", EGAL2_ART_TIMEOUTS, 2 }, { "Frame requests skipped", EGAL2_REQ_SKIPPED, 2 }, { "Speaker toggles", EGAL2_SPK_TOGGLES, 2 },
};

extern const CoreDesc egal2_desc;
const CoreDesc egal2_desc = {
    { 'E', 'G', 'L', '2' },
    "Epoch Galaxy II",
    "Epoch Galaxy II",
    "GALAXY II",
    "egal2",
    "Epoch Galaxy II Settings",
    1,
    0, 0,                                      // roms: none (see the top of this file: boot.rom is 616,448 bytes, the base's ROM buffer 512 KiB); the release hook loads it
    settings, 4,
    tasks, 2,
    0, 0,                                      // filetypes
    0, 0,                                      // media slots
    // 640 x 480 shown 2 x 2 (1280 x 960), centred on 1920 x 1080; the buffers are the core's reset values of FB_BASE / FB_STRIDE. The rotated picture is portrait_video.
    { 640, 480, 2, 320, 60, EGAL2_FB_ADDR, EGAL2_FB_STRIDE_BYTES, 4, EGAL2_FB_LATEST, EGAL2_FRAME_SEQ, EGAL2_FB_BASE, EGAL2_FB_STRIDE },
    { EGAL2_STATUS, EGAL2_ST_HELD, 200 },
    egal2_init, egal2_release, 0, 20,
    "pad.poll", 16, false,                     // the USB pads
    0, 0,                                      // the machine boots by itself
    egal2_register,
    caps, 1,                                   // capabilities: the USB pads
    false, false, 0, 0, 0, 0, 0, 0, 0,         // board_caps, id_shared, reset_writes, n, romset, window_media, sector_media, mouse, fbwin
    0,                                         // type script
    0,                                         // run
    0,                                         // memory size
    0, 0, 0, 0,                                // cold_start, id_feat_reg, id_feat_mask, id_feat_val
    0, 0,                                      // menu_rec, menu_rec_n
    0,                                         // core_id
    report_regs, (int)(sizeof(report_regs) / sizeof(report_regs[0])),
    0, false, &pad_spec, 0, false,             // rawkeys, own_volume, pad, live_ms, menu_first
    0, 0,                                      // media flush / pending
    0,                                         // mount slots
    &hk_console,                               // the default hotkey map of the consoles (hk_defaults.h)
    &portrait_video, false, 0,                 // alt_video (the rotated picture), no_tone, rom_key
    0,                                         // machine_info
};
