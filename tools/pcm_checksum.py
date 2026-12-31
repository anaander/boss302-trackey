#!/usr/bin/env python3
"""Verify (or compute) the internal checksum of a Boss 302 PCM image (MBTK / FPRD / FPRH strategies).

Header at PCM 0x1029C:
  0x1029C  u32  pointer (purpose unknown, not part of the checksum)
  0x102A0  u16  extra field (non-zero in Ford's standard releases, 0x0000 in the TracKey files)
  0x102A2  u16  checksum
  0x102A4  3 x (start u32, end u32), end inclusive
  0x102BC  u32  range count (3)

Rule (the PCM's own check routine, verified on ABB, ZC, 5BB and 5BA): the 16-bit big-endian word sum
over all three ranges, including the two halfwords at 0x102A0, is 0x0000 mod 0x10000.
The 212 bytes of ID and header area at 0x10000-0x1029F are not covered.

Usage: python3 tools/pcm_checksum.py trackey/*.VBF stock/*.VBF   (VBF, or a raw PCM backup image based at 0x10000)
"""
import struct, sys

def load(path):
    d = open(path, "rb").read()
    if path.lower().endswith(".vbf"):
        i = d.index(b"{"); depth = 0
        for j in range(i, len(d)):
            if d[j] == 0x7B: depth += 1
            elif d[j] == 0x7D:
                depth -= 1
                if depth == 0: break
        img = bytearray(b"\xff" * 0x200000); k = j + 1
        while k < len(d):
            a, l = struct.unpack(">II", d[k:k + 8]); img[a:a + l] = d[k + 8:k + 8 + l]; k += 8 + l + 2
        return bytes(img)
    if len(d) == 0x1F0000: return bytes(0x10000) + d
    if len(d) == 0x200000: return d
    raise SystemExit(f"{path}: unexpected size 0x{len(d):X}")

def check(img):
    w = struct.unpack(">9I", img[0x1029C:0x102C0])
    if w[8] != 3: raise ValueError(f"range count {w[8]} != 3")
    rngs = [(w[2], w[3]), (w[4], w[5]), (w[6], w[7])]
    s = 0
    for a, b in rngs:
        seg = img[a:b + 1]
        s += sum(struct.unpack(">%dH" % (len(seg) // 2), seg))
    stored = struct.unpack(">H", img[0x102A2:0x102A4])[0]
    correct = (stored - s) & 0xFFFF   # value at 0x102A2 that makes the total 0
    return rngs, stored, correct, (s & 0xFFFF) == 0

if __name__ == "__main__":
    for p in sys.argv[1:]:
        img = load(p); rngs, stored, correct, ok = check(img)
        r = ", ".join(f"0x{a:06X}-0x{b:06X}" for a, b in rngs)
        print(f"{'PASS' if ok else 'FAIL'}  stored 0x{stored:04X}  expected 0x{correct:04X}  extra 0x{struct.unpack('>H', img[0x102A0:0x102A2])[0]:04X}  [{r}]  {p}")
