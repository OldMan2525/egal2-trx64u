#!/usr/bin/env python3
"""Regenerate the Epoch Galaxy II LARGE core's own host copy (cores/egal2/mono/host) from MultiCore's PET large core (the model).

  python3 cores/egal2/tools/gen_mono.py [--ref <TRX64U-MultiCore checkout>] [--check]

Reads (read only) cores/pet/mono/host of the tag v0.3.7 in the git repository <ref> and writes cores/egal2/mono/host: Alex's rule 'Copies instead'
(tools/check_large_copies.py). MultiCore 0.3.8 has no PET in its tree any more, so the copy comes out of git from the last tag that has it (its tree id is
checked). The copy = the PET copy plus
  bootrom_pkg.vhd    replaced by host/bootrom_core_pkg.vhd of the checked-out tree (T320, MultiCore #392; its blob is checked)
  overlay.v          the two $readmemh paths point into cores/egal2/mono/host/mem/
  app_input.v, top.v, ultimate_sys.vhd   the T181 D2 hotkey mask (hk_mod_a, hk_mod_b, hk_mask; registers 0x60..0x6A) that host/ has and the PET copy lacks
                     (generic host feature, same text as host/; the egal2 app may write it)
  FROM               documents this
NOT carried over from the Vectrex's script (Vectrex-specific, portrait 424x540 / 848x1080 picture): hdmi_out.v .r_std(av_std)/.av_on, av_rgb.v (2..5 line steps,
side bars), pix_layer.v PX_AVOPT. hdmi_out.v keeps the PET's av_v60 -> r_std choice (av_v60, driven by layer2_egal2.v).
Every regex edit must match EXACTLY once or the script stops. --check regenerates into a temp dir and diffs the whole folder against the tree.
"""
import argparse, filecmp, hashlib, io, os, shutil, subprocess, sys, tarfile, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
EG = os.path.normpath(os.path.join(HERE, ".."))


def rd(p):
    with open(p, encoding="utf-8", newline="") as f:
        return f.read()


def wr(p, t):
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w", encoding="utf-8", newline="") as f:
        f.write(t)


def after1(t, anchor, new, what):
    """insert `new` right after the one occurrence of `anchor`"""
    n = t.count(anchor)
    if n != 1:
        sys.exit("gen_mono: %s: anchor matched %d times (need exactly 1): %r" % (what, n, anchor[:70]))
    i = t.index(anchor) + len(anchor)
    return t[:i] + new + t[i:]


def repl1(t, old, new, what):
    n = t.count(old)
    if n != 1:
        sys.exit("gen_mono: %s: text matched %d times (need exactly 1): %r" % (what, n, old[:70]))
    return t.replace(old, new)


def edit_overlay(t):
    n = t.count("../cores/pet/mono/host/mem/")
    if n != 2:
        sys.exit("gen_mono: overlay.v: expected 2 $readmemh paths into cores/pet, found %d" % n)
    return t.replace("../cores/pet/mono/host/mem/", "../cores/egal2/mono/host/mem/")


def edit_app_input(t):
    t = after1(t, "    input  wire        app_restore, app_reset, app_freeze,\n",
               "    // T181 D2 (app clock, quasi static): modifier A/B = {used, 7-bit key: 0-63 matrix, 64 RESTORE}\n"
               "    // and the action-key mask {RESTORE, 64 keys}; modifier A unused = the feature is off\n"
               "    input  wire  [7:0] hk_mod_a, hk_mod_b,\n"
               "    input  wire [64:0] hk_mask,\n", "app_input.v ports")
    t = repl1(t, "    assign keys    = (ovl_own ? 64'd0 : phys_keys) | s2[63:0];\n",
              """    // T181 D2: the mask hides physical action keys (and a physical RESTORE) from the core while
    // every used modifier key is physically down; the modifier keys themselves are not
    // masked by this logic (the app writes action keys only). A hidden key stays hidden until
    // it is physically released, so releasing the modifier first does not show the core a
    // press. The app's own keys (s2) and the app's reads of the physical keys are unchanged.
    (* ASYNC_REG = "TRUE" *) reg [80:0] h1 = 81'd0, h2 = 81'd0;
    always @(posedge clk) begin
        h1 <= {hk_mask, hk_mod_b, hk_mod_a};
        h2 <= h1;
    end
    wire [7:0]  ma = h2[7:0], mb = h2[15:8];
    wire [64:0] mask = h2[80:16];
    wire [64:0] phys_all = {phys_restore, phys_keys};
    wire [127:0] phys_x = {63'd0, phys_all};         // an index above 64 reads as up
    wire        a_down = ma[7] & phys_x[ma[6:0]];
    wire        b_down = ~mb[7] | phys_x[mb[6:0]];
    wire        mod_down = a_down & b_down;
    reg  [64:0] hid = 65'd0;
    wire [64:0] hid_now = mask & phys_all & ({65{mod_down}} | hid);
    always @(posedge clk) hid <= hid_now;
    wire [64:0] vis = phys_all & ~hid_now;
    assign keys    = (ovl_own ? 64'd0 : vis[63:0]) | s2[63:0];
""", "app_input.v keys")
    t = repl1(t, "    assign restore = phys_restore | s2[74];\n", "    assign restore = vis[64] | s2[74];\n", "app_input.v restore")
    return t


def edit_top(t):
    t = after1(t, "    wire  [7:0] tone_sel;               // T189, cpu_clk, quasi static: 0 Flat, 1 Bass boost, 2 Treble boost\n",
               "    wire  [7:0] hk_mod_a, hk_mod_b;     // T181 D2 (cpu_clk, quasi static): modifier keys, action-key mask\n"
               "    wire [64:0] hk_mask;\n", "top.v wires")
    t = after1(t, "        .mix_l(mix_l), .mix_r(mix_r), .mix_spk(mix_spk), .master_vol(master_vol), .tone_sel(tone_sel),\n",
               "        .hk_mod_a(hk_mod_a), .hk_mod_b(hk_mod_b), .hk_mask(hk_mask),\n", "top.v ultimate_sys connection")
    t = after1(t, "        .app_restore(app_restore), .app_reset(app_reset), .app_freeze(app_freeze),\n",
               "        .hk_mod_a(hk_mod_a), .hk_mod_b(hk_mod_b), .hk_mask(hk_mask),\n", "top.v app_input connection")
    return t


def edit_sys(t):
    t = after1(t, "    tone_sel        : out std_logic_vector(7 downto 0);\n",
               "    -- T181 D2 hotkey mask (0x10100560..0x1010056A, byte writes, write only): modifier A/B\n"
               "    -- (b7 = used, b6..0 = key 0-63 or 64 = RESTORE) and the action-key mask (bytes 0-7 =\n"
               "    -- bit col*8+row as MATRIX_KEYB, 0x6A b0 = RESTORE); consumed by app_input.v\n"
               "    hk_mod_a        : out std_logic_vector(7 downto 0);\n"
               "    hk_mod_b        : out std_logic_vector(7 downto 0);\n"
               "    hk_mask         : out std_logic_vector(64 downto 0);\n", "ultimate_sys ports")
    t = after1(t, '    signal spk_gain     : t_gains := (others => X"00");\n',
               '    signal hk_mod_a_i   : std_logic_vector(7 downto 0) := X"00";   -- T181 D2, off until the app writes it\n'
               '    signal hk_mod_b_i   : std_logic_vector(7 downto 0) := X"00";\n'
               "    signal hk_mask_i    : std_logic_vector(64 downto 0) := (others => '0');\n", "ultimate_sys signals")
    t = after1(t, '                when X"51" => tone_sel_i <= io_req.data;\n',
               '                when X"60" => hk_mod_a_i <= io_req.data;\n'
               '                when X"61" => hk_mod_b_i <= io_req.data;\n'
               '                when X"62" => hk_mask_i(7 downto 0)   <= io_req.data;\n'
               '                when X"63" => hk_mask_i(15 downto 8)  <= io_req.data;\n'
               '                when X"64" => hk_mask_i(23 downto 16) <= io_req.data;\n'
               '                when X"65" => hk_mask_i(31 downto 24) <= io_req.data;\n'
               '                when X"66" => hk_mask_i(39 downto 32) <= io_req.data;\n'
               '                when X"67" => hk_mask_i(47 downto 40) <= io_req.data;\n'
               '                when X"68" => hk_mask_i(55 downto 48) <= io_req.data;\n'
               '                when X"69" => hk_mask_i(63 downto 56) <= io_req.data;\n'
               '                when X"6A" => hk_mask_i(64) <= io_req.data(0);\n', "ultimate_sys register write")
    t = after1(t, "                app_keys_i <= (others => '0');\n",
               '                hk_mod_a_i <= X"00";\n'
               '                hk_mod_b_i <= X"00";\n'
               "                hk_mask_i <= (others => '0');\n", "ultimate_sys reset")
    t = after1(t, "    tone_sel <= tone_sel_i;\n",
               "    hk_mod_a <= hk_mod_a_i;\n    hk_mod_b <= hk_mod_b_i;\n    hk_mask  <= hk_mask_i;\n", "ultimate_sys outputs")
    return t


EDITS = {"overlay.v": edit_overlay, "app_input.v": edit_app_input, "top.v": edit_top, "ultimate_sys.vhd": edit_sys}


PET_TAG = "v0.3.7"                                          # the last MultiCore release with the PET in its tree
PET_TREE = "6b50cd7f0333cc9734b260867557494ec17af8a7"       # the git tree id of cores/pet/mono/host at that tag
BOOTROM_BLOB = "886c4cff075681ba3df1a55db1cf78de51772815"   # git blob of host/bootrom_core_pkg.vhd (v0.3.4 .. v0.3.8)


def core_bootrom(ref):
    """The cores' boot ROM. The PET copy carries the host's fast-start ROM (blob fbd3547c), which takes the FTST marker that "Core program = Flash" leaves for
    a failed fast start and waits for JTAG. Another blob than the known one stops the script: look before taking it."""
    p = os.path.join(ref, "host/bootrom_core_pkg.vhd")
    if not os.path.isfile(p):
        sys.exit("gen_mono: %s not found (--ref must be a TRX64U-MultiCore checkout)" % p)
    with open(p, "rb") as f:
        data = f.read()
    h = hashlib.sha1(b"blob %d\0" % len(data) + data).hexdigest()
    if h != BOOTROM_BLOB:
        sys.exit("gen_mono: host/bootrom_core_pkg.vhd is blob %s, not %s: check it is still the core boot ROM before taking it" % (h, BOOTROM_BLOB))
    return data


def build(ref, out):
    g = ["git", "-C", ref]
    tree = subprocess.run(g + ["rev-parse", "-q", "--verify", PET_TAG + ":cores/pet/mono/host"], capture_output=True, text=True).stdout.strip()
    if not tree:
        sys.exit("gen_mono: %s has no tag %s with cores/pet (--ref must be a TRX64U-MultiCore clone that has the tag)" % (ref, PET_TAG))
    if tree != PET_TREE:
        sys.exit("gen_mono: cores/pet/mono/host of %s is tree %s, not %s: the tag moved?" % (PET_TAG, tree, PET_TREE))
    rom = core_bootrom(ref)
    tmp = tempfile.mkdtemp()
    tar = subprocess.run(g + ["archive", PET_TAG, "cores/pet/mono/host"], capture_output=True, check=True).stdout
    tarfile.open(fileobj=io.BytesIO(tar)).extractall(tmp)
    src = os.path.join(tmp, "cores/pet/mono/host")
    dst = os.path.join(out, "mono/host")
    if os.path.isdir(dst):
        shutil.rmtree(dst)
    shutil.copytree(src, dst)
    for name, fn in EDITS.items():
        wr(os.path.join(dst, name), fn(rd(os.path.join(src, name))))
    with open(os.path.join(dst, "bootrom_pkg.vhd"), "wb") as f:
        f.write(rom)
    files = sorted(os.path.relpath(os.path.join(r, f), dst) for r, _, fs in os.walk(dst) for f in fs if f != "FROM")
    frm = rd(os.path.join(src, "FROM"))
    frm = frm[:frm.index("Files:")] if "Files:" in frm else frm
    frm = ("Copy of the host files cores/egal2/mono/build_mono.tcl reads, made by cores/egal2/tools/gen_mono.py (overlay layout: the copy is regenerated from the\n"
           "clone it is built in).\n"
           "It is a copy of cores/pet/mono/host/ of the tag v0.3.7 (TRX64U-MultiCore 0.3.8 has no PET) plus these edits:\n"
           "- bootrom_pkg.vhd: replaced by host/bootrom_core_pkg.vhd (blob 886c4cff07, the cores' boot ROM); the PET copy's fbd3547c is the host's fast-start ROM,\n"
           "  which hangs a core started with Core program = Flash (T320, MultiCore #392);\n"
           "- overlay.v: the two $readmemh paths point into this folder (mem/);\n"
           "- app_input.v, top.v, ultimate_sys.vhd: the T181 D2 hotkey mask (hk_mod_a, hk_mod_b, hk_mask, registers 0x60..0x6A, byte writes), as host/ has it. The PET copy lacks it.\n"
           "hdmi_out.v, av_rgb.v and pix_layer.v are the PET copy's, unchanged: the A/V port's standard comes from av_v60, driven by layer2_egal2.v.\n\n"
           "--- the PET copy's FROM ---\n" + frm + "Files:\n" + "\n".join(files) + "\n")
    wr(os.path.join(dst, "FROM"), frm)
    shutil.rmtree(tmp)
    return files


def same_tree(a, b):
    la = sorted(os.path.relpath(os.path.join(r, f), a) for r, _, fs in os.walk(a) for f in fs)
    lb = sorted(os.path.relpath(os.path.join(r, f), b) for r, _, fs in os.walk(b) for f in fs)
    if la != lb:
        return "file lists differ: %s" % sorted(set(la) ^ set(lb))[:6]
    for rel in la:
        if not filecmp.cmp(os.path.join(a, rel), os.path.join(b, rel), shallow=False):
            return "%s differs" % rel
    return None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--ref", default=os.path.expanduser(os.environ.get("TRX_TREE", ".")))
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--out", default=EG, help="(testing) write into this folder instead of cores/egal2")
    a = ap.parse_args()
    if a.check:
        tmp = tempfile.mkdtemp()
        build(a.ref, tmp)
        bad = same_tree(os.path.join(tmp, "mono/host"), os.path.join(a.out, "mono/host"))
        shutil.rmtree(tmp)
        if bad:
            sys.exit("gen_mono --check: %s" % bad)
        print("gen_mono --check: identical")
    else:
        files = build(a.ref, a.out)
        print("gen_mono: wrote mono/host (%d files + FROM)" % len(files))


if __name__ == "__main__":
    main()
