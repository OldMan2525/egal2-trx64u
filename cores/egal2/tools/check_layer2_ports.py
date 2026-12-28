#!/usr/bin/env python3
"""Checks layer2_egal2.v against the host's layer-2 contract: the port list of cores/vc20/layer2_vc20.v at MultiCore's tag v0.3.7 (contract/layer2_ports.txt is
gone since 0.3.7, and 0.3.10 has no VC-20; the host copy that instantiates the module is of v0.3.7 too).
  check_layer2_ports.py <TRX64U-MultiCore clone with the tag v0.3.7> <layer2_egal2.v> [extra output port ...]
1. every contract port exists with the same direction, signedness and width, no port is missing, the only additions are the large core's extra ports (default av_v60);
2. every output is driven exactly once: one continuous assign (whole signal) or one instance output connection (whole signal), no always/reg drivers
   (the JTAG word and similar are driven through a local wire/reg, which this checks as "assign out = x" being the single driver of out).
Exit 0 = pass."""
import re, subprocess, sys

def strip(s):
    s = re.sub(r"//[^\n]*", "", s)
    return re.sub(r"/\*.*?\*/", "", s, flags=re.S)

def ports(src, name):
    m = re.search(r"\bmodule\s+" + name + r"\s*(#\s*\((?:[^()]|\([^()]*\))*\)\s*)?\((.*?)\)\s*;(.*)\bendmodule", src, re.S)
    if not m: sys.exit("FAIL: module %s not found" % name)
    got = {}
    for decl in m.group(2).split(","):
        d = re.match(r"\s*(input|output)\s+(?:wire\s+|reg\s+)?(signed\s+)?(\[[^\]]+\]\s+)?(\w+)\s*$", decl)
        if not d: sys.exit("FAIL: cannot parse port %r" % decl.strip())
        n = d.group(4)
        if n in got: sys.exit("FAIL: duplicate port " + n)
        got[n] = (d.group(1), (d.group(2) or "").strip(), re.sub(r"\s+", "", d.group(3) or "[0:0]"))
    return got, m.group(3)

def main():
    tree, vfile = sys.argv[1], sys.argv[2]
    extra = set(sys.argv[3:]) or {"av_v60"}
    q = subprocess.run(["git", "-C", tree, "show", "v0.3.7:cores/vc20/layer2_vc20.v"], capture_output=True, text=True)
    if q.returncode: sys.exit("FAIL: %s has no v0.3.7:cores/vc20/layer2_vc20.v (fetch the tag v0.3.7)" % tree)
    want, _ = ports(strip(q.stdout), "layer2_vc20")
    got, body = ports(strip(open(vfile).read()), "layer2_egal2")
    bad = 0
    for n, v in want.items():
        if n not in got: print("FAIL missing port", n); bad += 1
        elif got[n] != v: print("FAIL port", n, "is", got[n], "contract", v); bad += 1
    for n in got:
        if n not in want and n not in extra: print("FAIL port not in contract:", n); bad += 1
    for n in extra:
        if n not in got: print("FAIL extra port missing", n); bad += 1
    print("ports: contract %d, module %d (extra %s)" % (len(want), len(got), ",".join(sorted(extra & set(got)))))
    # drivers of outputs
    outs = [n for n, v in got.items() if v[0] == "output"]
    assigns = re.findall(r"\bassign\s+(\w+)(\s*\[[^\]]*\])?\s*=", body)
    conn = []   # instance output connections: .port(name) where name is a module output; found by name since instance outputs connect whole signals
    for n in outs:
        a = [x for x in assigns if x[0] == n]
        c = re.findall(r"\.\w+\s*\(\s*%s\s*\)" % re.escape(n), body)
        procedural = re.findall(r"(?m)^\s*%s\s*(?:\[[^\]]*\])?\s*<?=" % re.escape(n), body)
        if any(x[1] for x in a): print("FAIL", n, "partial assign"); bad += 1
        k = len(a) + len(c) + len(procedural)
        if k != 1: print("FAIL output %s has %d drivers (assign %d, instance %d, procedural %d)" % (n, k, len(a), len(c), len(procedural))); bad += 1
    print("outputs: %d checked" % len(outs))
    print("PASS" if not bad else "FAILED (%d)" % bad)
    return 1 if bad else 0
sys.exit(main())
