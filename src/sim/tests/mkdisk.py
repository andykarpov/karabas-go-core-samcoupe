#!/usr/bin/env python3
"""Test MGT image (80 tracks x 2 sides x 10 sectors x 512, Track-Side-Sector order):
   byte i of (track t, side s, sector n) = (t * 7 + s * 31 + n * 13 + i) & 0xFF.
   mkdisk.py OUT.mgt"""
import sys
out = bytearray()
for t in range(80):
    for s in range(2):
        for n in range(1, 11):
            out += bytes((t * 7 + s * 31 + n * 13 + i) & 0xFF for i in range(512))
open(sys.argv[1], 'wb').write(out)
