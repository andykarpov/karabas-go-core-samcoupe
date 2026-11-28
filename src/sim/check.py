#!/usr/bin/env python3
"""Checks of the frames of the own test ROMs (sim/tests).
   check.py mode4 FRAME.ppm
   check.py mode3 FRAME.ppm
   check.py io SIM_OUTPUT WAV
   check.py fdc SIM_OUTPUT
   check.py sid SIM_OUTPUT WAV"""
import sys

def ppm(path):
    d = open(path, 'rb').read().split(b'\n', 3)
    w, h = map(int, d[1].split())
    px = d[3]
    return w, h, [[tuple(px[(y * w + x) * 3:(y * w + x) * 3 + 3]) for x in range(w)] for y in range(h)]

def sam_rgb(v):
    """CLUT value {G1 R1 B1 I G0 R0 B0} -> the 8-bit RGB of video.sv ({c1 c0 c1 I c1 c0 c1 I})."""
    i = (v >> 3) & 1
    def ch(b1, b0):
        x = (b1 << 3) | (b0 << 2) | (b1 << 1) | i
        return (x << 4) | x
    return (ch((v >> 5) & 1, (v >> 1) & 1), ch((v >> 6) & 1, (v >> 2) & 1), ch((v >> 4) & 1, v & 1))

def fail(msg):
    print('FAIL', msg); sys.exit(1)

def mode4(path):
    w, h, img = ppm(path)
    clut = [(n * 9) & 0x7F for n in range(16)]
    col = [sam_rgb(v) for v in clut]
    rows = [y for y in range(h) if col[1] in img[y]]
    if len(rows) != 192 or rows[-1] - rows[0] != 191: fail('paper rows %d (want 192)' % len(rows))
    y0 = rows[0]
    x0 = img[y0].index(col[1]) - 16
    for y in rows:
        for x in range(256):
            if img[y][x0 + x] != col[x // 16]: fail('pixel %d,%d = %s, want %s' % (x, y - y0, img[y][x0 + x], col[x // 16]))
    for y in (y0 - 1, y0 + 192):
        if any(p != col[0] for p in img[y]): fail('border line %d not index 0' % y)
    print('PASS mode4: 16 bars x 16 px, 192 rows at %d,%d, border index 0' % (x0, y0))

def mode3(path):
    # MiSTer video.sv: index = {MD3S (HMPR 6..5), pixel bit 0, pixel bit 1}: value 1 -> CLUT 2, 2 -> CLUT 1
    w, h, img = ppm(path)
    if w != 656: fail('frame width %d, want 656 (512-pixel mode)' % w)
    col = [sam_rgb((n * 9) & 0x7F) for n in range(4)]
    want = [col[0], col[2], col[1], col[3]]
    rows = [y for y in range(h) if col[2] in img[y]]
    if len(rows) != 192 or rows[-1] - rows[0] != 191: fail('paper rows %d (want 192)' % len(rows))
    y0 = rows[0]
    x0 = img[y0].index(col[2]) - 128
    for y in rows:
        for x in range(512):
            if img[y][x0 + x] != want[x // 128]: fail('pixel %d,%d = %s, want %s' % (x, y - y0, img[y][x0 + x], want[x // 128]))
    print('PASS mode3: 4 bars x 128 px (values 0 1 2 3 -> CLUT 0 2 1 3), 192 rows at %d,%d' % (x0, y0))

def io(out, wav):
    import struct
    dump = [l for l in open(out) if l.startswith('dump 07000:')][-1].split()[2:]
    m = [int(x, 16) for x in dump]
    if m[0] != 0x5A: fail('DONE = %02x' % m[0])
    if not (6 <= m[1] <= 8) or m[2] not in (m[1], m[1] + 1): fail('interrupts frame %d line %d' % (m[1], m[2]))
    rows = m[4:4 + m[1]]
    if rows[:2] != [0x1F, 0x1F] or any(r != 0x1D for r in rows[2:]): fail('keyboard rows %s (Z from the 3rd frame: 1d)' % rows)
    d = open(wav, 'rb').read()[44:]
    a = list(struct.unpack('<%dh' % (len(d) // 2), d))
    a = a[next(i for i, v in enumerate(a) if v):]
    mid = (max(a) + min(a)) / 2
    cr = [i for i in range(1, len(a)) if a[i - 1] < mid <= a[i]]
    f = 48000 * (len(cr) - 1) / (cr[-1] - cr[0])
    if abs(f - 652.7) > 3: fail('SAA tone %.1f Hz, want 652.7' % f)
    print('PASS io: %d frame / %d line interrupts, keyboard Z = bit 1, SAA1099 %.1f Hz (level %d)' % (m[1], m[2], f, max(a)))

def fdc(out):
    d = {}
    for l in open(out):
        if l.startswith('dump '):
            a, *v = l.split()[1:]; d[int(a.rstrip(':'), 16)] = [int(x, 16) for x in v]
    pat = lambda t, s, n, i: (t * 7 + s * 31 + n * 13 + i) & 0xFF
    if d[0x7000][:5] != [0x5A, 0, 0, 0, 0]: fail('DONE / status / counts %s' % d[0x7000][:5])
    for base, (t, s, n) in ((0x6000, (0, 0, 1)), (0x6200, (2, 1, 5))):
        for off in (0, 0x1F8):
            want = [pat(t, s, n, off + i) for i in range(8)]
            if d[base + off] != want: fail('%04x: %s, want track %d side %d sector %d %s' % (base + off, d[base + off], t, s, n, want))
    print('PASS fdc: restore, read T0/S0/1, seek 2, read T2/S1/5 (MGT through sd_*), status 00')

def sid(out, wav):
    import struct
    dump = [l for l in open(out) if l.startswith('dump 07000:')][-1].split()[2:]
    if int(dump[0], 16) != 0x5A: fail('DONE = %s' % dump[0])
    d = open(wav, 'rb').read()[44:]
    s = list(struct.unpack('<%dh' % (len(d) // 2), d))
    a = s[-2400:]
    # the machine's softmuter fades the SID in: out = in - att, att falls 1 per us (/8 in the 16-bit audio)
    k = 1e6 / 48000 / 8
    a = [x - k * i for i, x in enumerate(a)]
    m = sum(a) / len(a); a = [x - m for x in a]
    if max(a) - min(a) < 1000: fail('SID level p-p %.0f' % (max(a) - min(a)))
    f = lambda L: sum(a[i] * a[i + L] for i in range(len(a) - L))
    best = max(range(30, 70), key=f)
    y0, y1, y2 = f(best - 1), f(best), f(best + 1)
    per = best + 0.5 * (y0 - y2) / (y0 - 2 * y1 + y2)
    hz = 48000 / per
    if abs(hz - 1000.0) > 5: fail('SID tone %.1f Hz, want 1000.0' % hz)
    print('PASS sid: voice 1 triangle %.1f Hz (want 1000.0), p-p %.0f' % (hz, max(a) - min(a)))

{'mode4': mode4, 'mode3': mode3, 'io': io, 'fdc': fdc, 'sid': sid}[sys.argv[1]](*sys.argv[2:])
