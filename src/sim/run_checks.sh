#!/bin/bash
# Quick checks of the machine with the own test ROMs (sim/tests, sjasmplus), two models at a time
# (~2.5 min: the model runs ~6 s per frame). The ROM 3.0 boot is not part of it (minutes): see
# run_sim.sh --save / --restore.
set -e
cd "$(dirname "$0")/.."
B=sim/build
mkdir -p $B
for t in sim/tests/*.asm; do
	n=$(basename $t .asm); [ $n = sam.h ] && continue
	(cd sim/tests && /opt/sjasmplus/sjasmplus --nologo --raw=../build/$n.rom $n.asm > ../build/asm_$n.log 2>&1) || { cat $B/asm_$n.log; exit 1; }
done
sim/run_sim.sh --frames 0 > /dev/null	# build the models once
sim/run_sim.sh --board --frames 0 > /dev/null
SIM=$B/obj_samcoupe_core/Vsamcoupe_core
$SIM --rom $B/mode4.rom --frames 7 --ppm $B/mode4 > $B/mode4.out &
$SIM --rom $B/mode3.rom --frames 7 --ppm $B/mode3 > $B/mode3.out &
wait
python3 -I sim/tests/mkdisk.py $B/test.mgt
$SIM --rom $B/io.rom --frames 8 --key 1A@3:10 --dump 7000:10@7 --wav $B/io.wav > $B/io.out &
$SIM --rom $B/fdc.rom --disk1 $B/test.mgt --frames 6 --dump 7000:8@5 --dump 6000:8@5 --dump 61f8:8@5 --dump 6200:8@5 --dump 63f8:8@5 > $B/fdc.out &
wait
$SIM --rom $B/sid.rom --frames 10 --dump 7000:1@9 --wav $B/sid.wav > $B/sid.out &
# the board path of the disks (samcoupe_sd_sdc on clk_bus, a kg_l2_img model), the image mounted while the
# machine is in its start reset (the firmware mounts the saved images when the core starts)
$B/obj_sim_board/Vsim_board --rom $B/fdc.rom --disk1 $B/test.mgt --mount-frame 0 --frames 6 --dump 7000:8@5 --dump 6000:8@5 --dump 61f8:8@5 --dump 6200:8@5 --dump 63f8:8@5 > $B/fdc_board.out &
wait
python3 -I sim/check.py mode4 $B/mode4_006.ppm
python3 -I sim/check.py mode3 $B/mode3_006.ppm
python3 -I sim/check.py io $B/io.out $B/io.wav
python3 -I sim/check.py fdc $B/fdc.out
python3 -I sim/check.py fdc $B/fdc_board.out
python3 -I sim/check.py sid $B/sid.out $B/sid.wav
