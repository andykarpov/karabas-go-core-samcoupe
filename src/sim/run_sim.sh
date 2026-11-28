#!/bin/bash
# Verilator model of samcoupe_core (machine + SID): T80 and the SID (VHDL) through ghdl --synth to Verilog,
# the sv2v Verilog of the machine (rtl/sv2v/samcoupe_machine.v, run tools/sv2v.sh after an SV change), Verilator with
# sim_samcoupe.cpp. Runs from src/ (the ROM $readmemh path is relative to it). Build in src/sim/build.
#   sim/run_sim.sh --frames 60 --ppm sim/build/boot
set -e
cd "$(dirname "$0")/.."
B=sim/build
mkdir -p $B/synth
T=rtl/samcoupe/T80
SRC="$T/T80_Reg.vhd $T/T80_MCode.vhd $T/T80_ALU.vhd $T/T80.vhd $T/T80pa.vhd"
V=$B/synth/t80pa.v
if [ ! -f $V ] || [ -n "$(find $SRC sim/run_sim.sh -newer $V)" ]; then
	echo "JOB-STAGE: ghdl synth"
	rm -f $B/synth/*.cf
	ghdl --synth --std=08 -frelaxed -fsynopsys --workdir=$B/synth --out=verilog $SRC -e t80pa > $V.tmp 2> $B/synth/synth.log \
		|| { grep -i error $B/synth/synth.log | head; exit 1; }
	# ghdl names that are SystemVerilog keywords for Verilator: the escaped \reg (REG port of T80), do (DO port)
	sed -E -e 's/\\reg /reg_q/g' -e 's/\bdo\b/do_o/g' $V.tmp > $V && rm $V.tmp
fi
SSRC="rtl/sid/sid_voice.vhd rtl/sid/Filter.vhd rtl/sid/sid_6581.vhd"
SV=$B/synth/sid6581.v
if [ ! -f $SV ] || [ -n "$(find $SSRC sim/run_sim.sh -newer $SV)" ]; then
	echo "JOB-STAGE: ghdl synth sid"
	mkdir -p $B/synth_sid; rm -f $B/synth_sid/*.cf
	ghdl --synth --std=93c -frelaxed -fsynopsys -fexplicit --workdir=$B/synth_sid --out=verilog $SSRC -e sid6581 > $SV.tmp 2> $B/synth_sid/synth.log \
		|| { grep -i error $B/synth_sid/synth.log | head; exit 1; }
	sed -E -e 's/\bdo\b/do_o/g' $SV.tmp > $SV && rm $SV.tmp
fi
M="rtl/sv2v/samcoupe_machine.v rtl/karabas/samcoupe_core.v"
TOP=samcoupe_core; DEF=-DSIM_CORE
if [ "$1" = --board ]; then
	# the board path of the disks: samcoupe_sd_sdc on clk_bus, the harness plays kg_l2_img
	shift; TOP=sim_board; DEF=-DSIM_BOARD; M="$M rtl/karabas/samcoupe_sd_sdc.v sim/sim_board.v"
fi
BIN=$B/obj_$TOP/V$TOP
if [ ! -x $BIN ] || [ -n "$(find $V $SV $M sim/sim_samcoupe.cpp -newer $BIN)" ]; then
	echo "JOB-STAGE: verilator"
	verilator -O3 --x-assign fast --x-initial fast -Wno-fatal -Wno-lint -Wno-style -Wno-UNOPTFLAT -Wno-MULTIDRIVEN --no-timing --savable \
		--top-module $TOP -Mdir $B/obj_$TOP -CFLAGS "$DEF" --cc $M $V $SV --exe $PWD/sim/sim_samcoupe.cpp -o V$TOP \
		> $B/verilator.log 2>&1 || { tail -30 $B/verilator.log; exit 1; }
	nice -n 19 make -s -j3 -C $B/obj_$TOP -f V$TOP.mk OPT_FAST="-O2 -march=native" > $B/make.log 2>&1 || { tail -30 $B/make.log; exit 1; }
fi
echo "JOB-STAGE: sim"
exec $BIN "$@"
