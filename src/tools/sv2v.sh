#!/bin/bash
# Converts the SystemVerilog of the machine (MiSTer sources + our samcoupe_machine.sv) to Verilog-2001
# for XST with sv2v (/opt/sv2v/sv2v): rtl/sv2v/samcoupe_machine.v (generated, in git: change the
# sources, with a "karabas:" comment, then run this). T80 (VHDL) is read by XST directly.
set -e
cd "$(dirname "$0")/../rtl"
SV2V=${SV2V:-/opt/sv2v/sv2v}
S=samcoupe
SRC="$S/video.sv $S/saa1099.sv $S/keyboard.sv $S/mouse.v $S/wd1793.sv karabas/samcoupe_machine.sv"
filter() { grep -v -E '^\s*$|Warning: Number literal|^ *[0-9]* \||^\s*\|' || true; }
rm -rf sv2v && mkdir sv2v
$SV2V --top=samcoupe_machine $SRC -w sv2v/samcoupe_machine.v 2>&1 | filter
wc -l sv2v/*.v
