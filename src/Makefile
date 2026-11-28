# SAM Coupé core for Karabas Go / Mini / Mini G (ISE 14.7, XST).
#   make samcoupe-xst      the core alone (samcoupe_core = machine + SID, -iobuf NO): size / Fmax
#   make samcoupe-report   LUT / FF / RAMB16 / DSP48 / Fmax of samcoupe.syr
# rtl/sv2v/ comes from tools/sv2v.sh (run it after a change of the SystemVerilog sources).
ISE_SETTINGS ?= /opt/Xilinx/14.7/ISE_DS/settings64.sh
XIL = source $(ISE_SETTINGS) > /dev/null; nice -n 19
SHELL = /bin/bash
.SHELLFLAGS = -e -o pipefail -c

prj_src = $(shell sed -n 's/^[a-z]* work "\(.*\)"/\1/p' $(1) 2>/dev/null)

samcoupe.ngc: samcoupe.prj samcoupe.xst $(call prj_src,samcoupe.prj) rtl/karabas/samrom30.hex
	mkdir -p xst/projnav.tmp
	$(XIL) xst -intstyle ise -ifn samcoupe.xst -ofn samcoupe.syr

samcoupe-xst: samcoupe.ngc

samcoupe-report:
	@sed -n '/Device utilization summary/,/Partition Resource Summary/p' samcoupe.syr | grep -E "Number of (Slice Registers|Slice LUTs|Block RAM/FIFO|DSP48)"
	@grep -E "Minimum period" samcoupe.syr | sort -u | head -3

.PHONY: samcoupe-xst samcoupe-report
