#!/usr/bin/env python3
"""Converts the MiSTer bios.mif (SAM ROM 3.0, 32 KB) to a $readmemh file for XST / simulators.
   tools/mif2hex.py rtl/samcoupe/bios.mif rtl/karabas/samrom30.hex"""
import sys
src, dst = sys.argv[1], sys.argv[2]
d = bytearray(32768)
for line in open(src):
    if ':' in line and line[0] in '0123456789ABCDEF':
        a, v = line.split(':')
        a = int(a, 16)
        for i, b in enumerate(v.strip().rstrip(';').split()):
            d[a + i] = int(b, 16)
with open(dst, 'w') as f:
    f.write('\n'.join('%02X' % b for b in d) + '\n')
