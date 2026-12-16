#!/usr/bin/env python3
"""Registers the Epoch Galaxy II core in a TRX64U-MultiCore 0.3.3 tree (tag v0.3.3, 4bcf94c0).
Run from the root of the tree the overlay was copied into:  python3 cores/egal2/tools/register_egal2.py
Idempotent: every edit is skipped when its marker is already there, and must otherwise match its anchor exactly once (else the script stops
naming the file and the anchor). Files are written only after every edit of the run has been computed (plan first, write second), so a stop
leaves the tree as it was. Large core with an app of its own (cores/egal2/app: sdk.toml, gateware.toml, desc.toml, ue2emu.toml, lib/egal2.cc,
lib/egal2_regs.h; app desc id "EGL2", folder "egal2", desc name egal2_desc), mono/core.toml is the core's only descriptor, mono/host is made by tools/gen_mono.py.
Discovered by the tree itself (no edit here): the core's lane, its app, its .cor, the core table.
Edits made (each one once; all in shared files of the host tree):
  1. tools/check_core_id.py          pair (cores/egal2/rtl/trx/egal2_regs.v, cores/egal2/app/lib/egal2.cc): the register block answers the id "EGL2"
  2. host/app/lib/romreq_table.inc   row { "Epoch Galaxy II", "egal2", "Boot ROM", "boot.rom", { 616448, 0, 0 }, 1, 0 }
  3. host/layers.txt                 cores/egal2 in the ignore: section, after cores/pet
  4. tools/core_logos/build.py       name "egal2": "Epoch Galaxy II" and the icon text "EG"
  5. tools/release_notes_mc.py       core entry (id egal2), ROM file name line, ROM howto lines, file types line
  6. LICENSING.md, PROVENANCE.md (table row + a note line + category list), docs/manual/12-roms.md: one row each
  7. ci/sims.txt, ci/sims.deps, ci/sims.lane: the benches cores/egal2/sim/run_core.sh (egal2_core) -- add further benches here when they exist
Dropped against register_vectrex.py (the Vectrex's script): the coreapp/src/video.h / video.cc alt_flips patch and tests/coreapp/test_altfb.cc (the Vectrex's smooth alternative picture; egal2 has none).
Not done here: tests of the core's own, .github/ISSUE_TEMPLATE/experimental.yml, tools/d24_ledger.txt."""
import os
import re
import sys

ME = "register_egal2"
PENDING = {}      # path -> new text (nothing is written until every edit has been computed)


def cur(path):
    if path in PENDING:
        return PENDING[path]
    with open(path, encoding="utf-8", newline="") as f:
        return f.read()


def put(path, new):
    if new != cur(path):
        PENDING[path] = new


def once(text, path, marker, anchor, new, after=True):
    """Insert `new` after (or before) the one occurrence of `anchor`; nothing when `marker` is in the text already."""
    if marker in text:
        return text
    n = text.count(anchor)
    if n != 1:
        sys.exit("%s: %s: anchor matched %d times (want 1): %r" % (ME, path, n, anchor[:80]))
    i = text.index(anchor)
    j = i + len(anchor) if after else i
    return text[:j] + new + text[j:]


def edit(path, marker, anchor, new, after=True):
    put(path, once(cur(path), path, marker, anchor, new, after))


def sub(path, marker, old, new, count=1):
    """Replace `old` (exactly `count` occurrences) by `new`; nothing when `marker` is in the text already."""
    t = cur(path)
    if marker in t:
        return
    if t.count(old) != count:
        sys.exit("%s: %s: %r matched %d times (want %d)" % (ME, path, old[:80], t.count(old), count))
    put(path, t.replace(old, new))


def need(path):
    if not os.path.isfile(path):
        sys.exit("%s: missing %s (overlay not copied in?)" % (ME, path))


if not os.path.isdir("coreapp/src") or not os.path.isfile("tools/check_core_id.py") or not os.path.isfile("tools/core_move.py"):
    sys.exit("%s: run from the root of the TRX64U-MultiCore tree (0.3.0)" % ME)
with open("coreapp/version.toml", encoding="utf-8") as f:
    if 'base_api' not in f.read():
        sys.exit("%s: coreapp/version.toml has no base_api: this is not a 0.3.0 tree" % ME)
for p in ("cores/egal2/app/sdk.toml", "cores/egal2/app/gateware.toml", "cores/egal2/app/desc.toml", "cores/egal2/app/ue2emu.toml",
          "cores/egal2/app/lib/egal2.cc", "cores/egal2/app/lib/egal2_regs.h",
          "cores/egal2/mono/core.toml", "cores/egal2/mono/build_mono.tcl", "cores/egal2/mono/avid_pins.xdc", "cores/egal2/mono/host/FROM",
          "cores/egal2/rtl/trx/egal2_regs.v"):
    need(p)
if os.path.exists("coreapp/cores/egal2.cc") or os.path.exists("coreapp/cores/egal2_regs.h"):
    sys.exit("%s: coreapp/cores/egal2*.{cc,h} is in the tree: D24 forbids it (remove it)" % ME)

# 1. identity check: egal2_regs.v answers the core's id ("EGL2") byte by byte (the form check_core_id.py reads), the app's descriptor names it
edit("tools/check_core_id.py", "egal2_regs.v", '         ("cores/defender/rtl/trx/def_regs.vhd", "cores/defender/app/lib/defender.cc"),\n',
     '         ("cores/egal2/rtl/trx/egal2_regs.v", "cores/egal2/app/lib/egal2.cc"),\n')

# 2. the host's ROM table (host/app/lib/romreq_table.inc: core name, id, role, names, sizes, required, set)
edit("host/app/lib/romreq_table.inc", '"egal2"', '    { "Defender", "defender", "Defender", "defender.rom", { 36864, 0, 0 }, 1, 0 },\n',
     '    { "Epoch Galaxy II", "egal2", "Boot ROM", "boot.rom", { 616448, 0, 0 }, 1, 0 },\n')

# 3. every tracked file of cores/ is in exactly one section of host/layers.txt (ci/layers_check.sh): a large core is in ignore:
edit("host/layers.txt", "\ncores/egal2\n", "\ncores/pet\n", "cores/egal2\n")

# 4. icon and release text
P = "tools/core_logos/build.py"
sub(P, '"egal2": "Epoch Galaxy II"', '"vc20": "VIC-20", "zx": "ZX Spectrum"', '"vc20": "VIC-20", "egal2": "Epoch Galaxy II", "zx": "ZX Spectrum"')
edit(P, 'identity == "egal2"', '    elif identity == "zx":\n', '    elif identity == "egal2":\n        centred_text(draw, "EG", 123, y_adjust=-3)\n', after=False)
R = "tools/release_notes_mc.py"
edit(R, 'id="egal2"', '    dict(id="amiga", match=("amiga (ocs"',
     '    dict(id="egal2", match=("epoch galaxy",), title="Epoch Galaxy II", folder="egal2",\n'
     '         files="`boot.rom` 616,448 bytes", needed="the boot ROM",\n'
     '         sources="cores/egal2/app/lib/egal2.cc (roms[], names and sizes); cores/egal2/app/lib/egal2_regs.h"),\n', after=False)
edit(R, '    "egal2": "boot.rom', '    "amiga": "any name.rom, 256 KB or 512 KB (Kickstart)",\n',
     '    "egal2": "boot.rom (616,448 bytes, the MiSTer EpochGalaxyII boot ROM)",\n', after=False)
edit(R, '    "egal2": [\n', '    "apple2": [\n',
     '    "egal2": [\n'
     '        "Needs the MiSTer EpochGalaxyII boot ROM in `cores/egal2/roms/`: `boot.rom`, exactly 616,448 bytes (a file of another size is refused with its size).",\n'
     '        "It holds the game\'s CPU program, sounds and VFD artwork as used by the MiSTer core.",\n'
     '        "Where to get it: **we cannot point you to a download.** Use the `boot.rom` that goes with your copy of the MiSTer Epoch Galaxy II core.",\n'
     '    ],\n', after=False)
edit(R, '    "egal2": "none', '    "defender": "none (no disk, no tape, no file): the game starts from its ROM image.",\n',
     '    "egal2": "none (no disk, no tape, no file): the game starts from the boot ROM.",\n')

# 5. licences, provenance, ROM manual (the egal2 rows; every anchor is the neighbouring row)
edit("LICENSING.md", "| Epoch Galaxy II (EpochGalaxy2_MiSTer) |", "| Atari 800 XL (Atari800_MiSTer) |",
     "| Epoch Galaxy II (EpochGalaxy2_MiSTer) | `cores/egal2/rtl` | GPL-2.0 (upstream LICENSE) | see NOTICE |\n", after=False)
sub("PROVENANCE.md", "vc20, egal2, zx, zxnext): upstream", "vc20, zx, zxnext): upstream", "vc20, egal2, zx, zxnext): upstream")
edit("PROVENANCE.md", "| `egal2` | EpochGalaxy2_MiSTer", "| `c264` (C16, Plus/4) | FPGATED",
     "| `egal2` | EpochGalaxy2_MiSTer (MiSTer-devel) `rtl/`: `ucom43.v` (uCOM-43 CPU; clock-enable patch, see `cores/egal2/rtl/NOTICE`), `vfd.v` (reference only) | https://github.com/MiSTer-devel/EpochGalaxy2_MiSTer, c82e68a424a7c08c7892d5d41a53d2cae1089043 | GPL-2.0 (repository LICENSE) | see NOTICE |\n", after=False)
edit("PROVENANCE.md", "- **`egal2`**:", "- **`atari800`**: Watson's non-commercial terms",
     "- **`egal2`**: GPL-2.0 upstream; the boot ROM (616,448 bytes) is not vendored and is supplied from the person's stick\n", after=False)
edit("docs/manual/12-roms.md", "| Epoch Galaxy II |", "| Commodore 264 | `cores/c264/roms/`",
     "| Epoch Galaxy II | `cores/egal2/roms/` | `boot.rom` 616,448 (the MiSTer EpochGalaxyII boot ROM) |\n", after=False)

# 6. simulations (CI sim lists: on demand / integration only; every bench has a row in each of the three files, ci/orchestrate.py check)
edit("ci/sims.txt", "egal2_core", "1|pet_tape|900|sh cores/pet/sim/run_tape.sh\n",
     "1|egal2_core|1200|sh cores/egal2/sim/run_core.sh\n")
edit("ci/sims.deps", "egal2_core", "pet_tape: cores/pet/sim cores/pet/rtl\n",
     "egal2_core: cores/egal2/sim cores/egal2/rtl\n")
edit("ci/sims.lane", "egal2_core", "pet_tape: large:pet\n", "egal2_core: large:egal2\n")

changed = sorted(PENDING)
for p in changed:
    with open(p, "w", encoding="utf-8", newline="") as f:
        f.write(PENDING[p])
print("changed:" if changed else "no changes", *changed, sep="\n  ")
