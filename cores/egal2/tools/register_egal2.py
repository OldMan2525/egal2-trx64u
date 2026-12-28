#!/usr/bin/env python3
"""Registers the Epoch Galaxy II core in a TRX64U-MultiCore 0.3.10 tree (tag v0.3.10, 2395b4d8).
Run from the root of the tree the overlay was copied into:  python3 cores/egal2/tools/register_egal2.py
Idempotent: every edit is skipped when its marker is already there, and must otherwise match its anchor exactly once (else the script stops
naming the file and the anchor). Files are written only after every edit of the run has been computed (plan first, write second), so a stop
leaves the tree as it was. Large core with an app of its own (cores/egal2/app: sdk.toml, gateware.toml, desc.toml, ue2emu.toml, lib/egal2.cc,
lib/egal2_regs.h; app desc id "EGL2", folder "egal2", desc name egal2_desc), mono/core.toml is the core's only descriptor, mono/host is made by tools/gen_mono.py.
Discovered by the tree itself (no edit here): the core's lane, its app, its .cor, the core table.
Edits made (each one once):
  1. tools/check_core_id.py   pair (cores/egal2/rtl/trx/egal2_regs.v, cores/egal2/app/lib/egal2.cc): the register block answers the id "EGL2"
  2. host/layers.txt          cores/egal2 in the ignore: section, after cores/diag (ci/layers_check.sh: every file of cores/ is in exactly one section)
No longer made (the 0.3.3 form of this script did): the host's ROM table, core logos, release text, licence / provenance / manual rows and the CI sim lists. They
are the host release's own texts; since 0.3.8 the released cores live in repositories of their own, and none of these files is an input of this core's .cor."""
import os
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


def need(path):
    if not os.path.isfile(path):
        sys.exit("%s: missing %s (overlay not copied in?)" % (ME, path))


if not os.path.isdir("coreapp/src") or not os.path.isfile("tools/check_core_id.py") or not os.path.isfile("tools/core_move.py"):
    sys.exit("%s: run from the root of the TRX64U-MultiCore tree (0.3.10)" % ME)
with open("coreapp/version.toml", encoding="utf-8") as f:
    if 'base_api' not in f.read():
        sys.exit("%s: coreapp/version.toml has no base_api: this is not a 0.3.x tree" % ME)
if os.path.isdir("cores/pet"):
    sys.exit("%s: this tree has cores/pet: it is a MultiCore before 0.3.8 (use the overlay of tag v0.3.3.1)" % ME)
for p in ("cores/egal2/app/sdk.toml", "cores/egal2/app/gateware.toml", "cores/egal2/app/desc.toml", "cores/egal2/app/ue2emu.toml",
          "cores/egal2/app/lib/egal2.cc", "cores/egal2/app/lib/egal2_regs.h",
          "cores/egal2/mono/core.toml", "cores/egal2/mono/build_mono.tcl", "cores/egal2/mono/avid_pins.xdc", "cores/egal2/mono/host/FROM",
          "cores/egal2/rtl/trx/egal2_regs.v"):
    need(p)
if os.path.exists("coreapp/cores/egal2.cc") or os.path.exists("coreapp/cores/egal2_regs.h"):
    sys.exit("%s: coreapp/cores/egal2*.{cc,h} is in the tree: D24 forbids it (remove it)" % ME)

# 1. identity check: egal2_regs.v answers the core's id ("EGL2") byte by byte (the form check_core_id.py reads), the app's descriptor names it
edit("tools/check_core_id.py", "egal2_regs.v", '("cores/diag/rtl/diag_regs.v", "cores/diag/app/lib/portdiag.cc"),',
     '\n         ("cores/egal2/rtl/trx/egal2_regs.v", "cores/egal2/app/lib/egal2.cc"),')

# 2. every tracked file of cores/ is in exactly one section of host/layers.txt (ci/layers_check.sh): a large core is in ignore:
edit("host/layers.txt", "\ncores/egal2\n", "\ncores/diag\n", "cores/egal2\n")

changed = sorted(PENDING)
for p in changed:
    with open(p, "w", encoding="utf-8", newline="") as f:
        f.write(PENDING[p])
print("changed:" if changed else "no changes", *changed, sep="\n  ")
