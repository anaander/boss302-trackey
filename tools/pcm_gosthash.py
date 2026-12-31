#!/usr/bin/env python3
"""Verify the GOST calibration hash in Boss 302 TracKey PCM images (MBTK strategies).

The TracKey code stores a 16-byte descriptor followed by four 1 KB GOST 28147-89 lookup tables
(S-boxes = GOST R 34.11-94 test parameter set, rotation by 11 built in) and a 32-byte hash:

  base+0x0000  u32  pointer to a 32-byte starting value (IV), taken from the PCM's own code
  base+0x0004  u32  start of hashed range (0x180000, the calibration)
  base+0x0008  u32  length of hashed range (to the end of the calibration)
  base+0x000C  u32  mask: for each set bit n (0-16), one byte of RAM at 0x40002618+n is hashed after the range
  base+0x0010  4 x 256 u32 lookup tables
  base+0x1010  32-byte expected hash

Hash = GOST R 34.11-94 (test S-boxes) of the range plus any mask bytes, starting from
IV = the 32 bytes at the pointer, with their eight 32-bit words in reverse order.
At start-up the PCM compares its result with base+0x1010.

The mask bytes live in RAM, so they aren't in the image. With one mask bit set, the script tries all 256
values and reports the one that matches. 5BA has mask 0x80, and its byte is 0x55.

Usage: python3 tools/pcm_gosthash.py trackey/*.VBF   (VBF, or a raw PCM backup image based at 0x10000)
"""
import struct, sys

SBOX = [[4,10,9,2,13,8,0,14,6,11,1,12,7,15,5,3],[14,11,4,12,6,13,15,10,2,3,8,1,0,7,5,9],
        [5,8,1,13,10,3,4,2,14,15,12,7,6,0,9,11],[7,13,10,1,0,8,9,15,14,4,6,12,11,2,5,3],
        [6,12,7,1,5,15,13,8,4,10,9,14,0,3,11,2],[4,11,10,0,7,2,1,13,3,6,8,5,9,12,15,14],
        [13,11,4,1,3,15,5,9,0,10,14,7,6,8,2,12],[1,15,13,0,5,7,10,4,9,2,3,14,6,11,8,12]]

def _tables():
    t = []
    for k in range(4):
        lo, hi = SBOX[2 * k], SBOX[2 * k + 1]
        row = []
        for x in range(256):
            v = ((hi[x >> 4] << 4) | lo[x & 15]) << (8 * k)
            row.append(((v << 11) | (v >> 21)) & 0xFFFFFFFF)
        t.append(row)
    return t
T = _tables()
SEQ = list(range(8)) * 3 + list(range(7, -1, -1))
C3 = bytes.fromhex("ff00ffff000000ffff0000ff00ffff0000ff00ff00ff00ffff00ff00ff00ff00")
PERM = [0,8,16,24,1,9,17,25,2,10,18,26,3,11,19,27,4,12,20,28,5,13,21,29,6,14,22,30,7,15,23,31]

def _enc(key, n1, n2):
    x = struct.unpack("<8I", key); t0, t1, t2, t3 = T
    for i in SEQ:
        a = (n1 + x[i]) & 0xFFFFFFFF
        n1, n2 = (t0[a & 255] ^ t1[(a >> 8) & 255] ^ t2[(a >> 16) & 255] ^ t3[a >> 24]) ^ n2, n1
    return n2, n1

def _xor(a, b): return bytes(x ^ y for x, y in zip(a, b))
def _A(x): return _xor(x[24:32], x[16:24]) + x[0:8] + x[8:16] + x[16:24]
def _P(x): return bytes(x[i] for i in PERM)
def _chi(y, n):
    w = list(struct.unpack(">16H", y))
    for _ in range(n):
        w = [w[15] ^ w[14] ^ w[13] ^ w[12] ^ w[3] ^ w[0]] + w[:15]
    return struct.pack(">16H", *w)

def _step(h, m):
    u, v = h, m; k1 = _P(_xor(h, m))
    u = _A(u); v = _A(_A(v)); k2 = _P(_xor(u, v))
    u = _xor(_A(u), C3); v = _A(_A(v)); k3 = _P(_xor(u, v))
    u = _A(u); v = _A(_A(v)); k4 = _P(_xor(u, v))
    out = []
    for k, hh in ((k1, h[24:32]), (k2, h[16:24]), (k3, h[8:16]), (k4, h[0:8])):
        n1, n2 = struct.unpack("<2I", hh[::-1])
        out.append(struct.pack("<2I", *_enc(k[::-1], n1, n2))[::-1])
    s = out[3] + out[2] + out[1] + out[0]
    x = _xor(_chi(s, 12), m); x = _xor(h, _chi(x, 1)); return _chi(x, 61)

class Hasher:
    def __init__(self, iv): self.h, self.cs, self.n = iv, 0, 0
    def block(self, b):  # b: 32 bytes in message order
        part = b[::-1]; self.cs = (self.cs + int.from_bytes(part, "big")) % (1 << 256)
        self.h = _step(self.h, part); self.n += 32
    def final(self, tail=b""):
        h, cs = self.h, self.cs
        if tail:
            part = bytes(32 - len(tail)) + tail[::-1]
            cs = (cs + int.from_bytes(part, "big")) % (1 << 256); h = _step(h, part)
        h = _step(h, bytes(24) + struct.pack(">Q", (self.n + len(tail)) * 8))
        return _step(h, cs.to_bytes(32, "big"))[::-1]

def load(path):
    d = open(path, "rb").read()
    if path.lower().endswith(".vbf"):
        depth = 0
        for j in range(d.index(b"{"), len(d)):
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
    i = img.find(struct.pack(">256I", *T[0]))
    if i < 0: return None
    base = i - 0x10
    ivp, start, ln, mask = struct.unpack(">4I", img[base:base + 16])
    target = img[base + 0x1010:base + 0x1030]
    iv = b"".join(img[ivp + o:ivp + o + 4] for o in range(28, -4, -4))
    data = img[start:start + ln]
    hs = Hasher(iv); full = len(data) // 32 * 32
    for o in range(0, full, 32): hs.block(data[o:o + 32])
    tail = data[full:]
    bits = [b for b in range(17) if mask >> b & 1]
    info = dict(base=base, iv=ivp, start=start, end=start + ln - 1, mask=mask, stored=target.hex())
    if not bits:
        return info, hs.final(tail) == target, None
    if len(bits) == 1 and len(tail) < 31:
        for v in range(256):
            if hs.final(tail + bytes([v])) == target: return info, True, v
        return info, False, None
    return info, None, None   # several RAM bytes: not checked

if __name__ == "__main__":
    for p in sys.argv[1:]:
        r = check(load(p))
        if r is None: print(f"n/a   no TracKey GOST hash table (not an MBTK image)  {p}"); continue
        info, ok, ram = r
        st = "PASS" if ok else ("FAIL" if ok is False else "SKIP")
        extra = f"  RAM byte 0x{ram:02X}" if ram is not None else ""
        print(f"{st}  hash@0x{info['base'] + 0x1010:06X}  range 0x{info['start']:06X}-0x{info['end']:06X}  "
              f"IV@0x{info['iv']:06X}  mask 0x{info['mask']:X}{extra}  {p}")
