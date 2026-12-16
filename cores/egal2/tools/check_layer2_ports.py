#!/usr/bin/env python3
"""Checks layer2_egal2.v against the host's layer-2 contract.
  check_layer2_ports.py <contract/layer2_ports.txt> <layer2_egal2.v> [extra output port ...]
1. every contract port exists with the same direction, signedness and width, no port is missing, the only additions are the layer2_extra ports (default av_v60);
2. every output is driven exactly once: one continuous assign (whole signal) or one instance output connection (whole signal), no always/reg drivers
   (the JTAG word and similar are driven through a local wire/reg, which this checks as "assign out = x" being the single driver of out).
Exit 0 = pass."""
import re, sys

def strip(s):
    s = re.sub(r"//[^\n]*", "", s)
    return re.sub(r"/\*.*?\*/", "", s, flags=re.S)

def main():
    contract, vfile = sys.argv[1], sys.argv[2]
    extra = set(sys.argv[3:]) or {"av_v60"}
    want = {}
    for ln in open(contract):
        if ln.startswith("#") or not ln.strip(): continue
        f = ln.split()
        if f[1] in ("signed", "unsigned"): d, sg, w, n = f[0], f[1], f[2], f[3]
        else: d, sg, w, n = f[0], "", f[1], f[2]
        want[n] = (d, sg, w)
    src = strip(open(vfile).read())
    m = re.search(r"\bmodule\s+layer2_egal2\s*(#\s*\((?:[^()]|\([^()]*\))*\)\s*)?\((.*?)\)\s*;(.*)\bendmodule", src, re.S)
    if not m: sys.exit("FAIL: module layer2_egal2 not found")
    hdr, body = m.group(2), m.group(3)
    got = {}; order = []
    for decl in hdr.split(","):
        d = re.match(r"\s*(input|output)\s+(?:wire\s+)?(signed\s+)?(\[[^\]]+\]\s+)?(\w+)\s*$", decl)
        if not d: sys.exit("FAIL: cannot parse port %r" % decl.strip())
        n = d.group(4)
        if n in got: sys.exit("FAIL: duplicate port " + n)
        got[n] = (d.group(1), (d.group(2) or "").strip(), re.sub(r"\s+", "", d.group(3) or "[0:0]")); order.append(n)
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
