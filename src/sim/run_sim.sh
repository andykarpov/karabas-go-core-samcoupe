#!/bin/bash
# Verilator model of samcoupe_machine: T80 (VHDL) through ghdl --synth to Verilog, the sv2v Verilog of
# the machine (rtl/sv2v/samcoupe_machine.v, run tools/sv2v.sh after an SV change), Verilator with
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
M=rtl/sv2v/samcoupe_machine.v
BIN=$B/obj/Vsamcoupe_machine
if [ ! -x $BIN ] || [ -n "$(find $V $M sim/sim_samcoupe.cpp -newer $BIN)" ]; then
	echo "JOB-STAGE: verilator"
	verilator -O3 --x-assign fast --x-initial fast -Wno-fatal -Wno-lint -Wno-style -Wno-UNOPTFLAT -Wno-MULTIDRIVEN --no-timing --savable \
		--top-module samcoupe_machine -Mdir $B/obj --cc $M $V --exe $PWD/sim/sim_samcoupe.cpp -o Vsamcoupe_machine \
		> $B/verilator.log 2>&1 || { tail -30 $B/verilator.log; exit 1; }
	nice -n 19 make -s -j3 -C $B/obj -f Vsamcoupe_machine.mk OPT_FAST="-O2 -march=native" > $B/make.log 2>&1 || { tail -30 $B/make.log; exit 1; }
fi
echo "JOB-STAGE: sim"
exec $BIN "$@"
