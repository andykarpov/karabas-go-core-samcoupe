`timescale 1ns / 1ps
`default_nettype wire
/*
 samcoupe_clocks.v

 The clocks of the SAM Coupé core from CLK_50MHZ (the pin), all from one PLL VCO, phase aligned:
   DCM_CLKGEN 50 * 24 / 25 = 48 MHz (no PLL setting gives 96 from 50: VCO 400..1080 MHz, PFD >= 19 MHz;
   as core-bbc) -> BUFG -> PLL x20, VCO 960 MHz:
     clk_sys    /10   96 MHz: the machine (clk_sys of MiSTer), the SDRAM, the MIDI UART, the line buffer
                      writes, the DAC, the audio
     clk_adc    /40   24 MHz: the ADC (PCM1808 SCKI, its I2S master)
     clk_hdmi   /4   240 MHz and clk_hdmi_n (180 degrees): the TMDS serialiser (5 x clk_pix)
     clk_8      /120   8 MHz: FT_CLK_OUT
     clk_bus    /20   48 MHz: the MCU link (kg_mcu2 does not meet 96 MHz), the file mounter bridge, the HID
                      formats, the OSD writes, the audio peaks (synchronous with clk_sys, 1:2)
     clk_pix    = clk_bus, 48 MHz: the doubled picture (1536 clocks a line = 4 x 384 pixels of 6 MHz), the
                      OSD, HDMI. karabas 2026-11-29: was /40 = 24 MHz, under the 25 MHz minimum of TMDS: with
                      HDMI audio the sinks lost the picture for ~1 s every 5..10 s (DVI only was fine).
 locked: the DCM and the PLL.
*/
module samcoupe_clocks (
	input wire clk_in,
	output wire clk_sys,
	output wire clk_pix,
	output wire clk_adc,
	output wire clk_hdmi,
	output wire clk_hdmi_n,
	output wire clk_8,
	output wire clk_bus,
	output wire locked
);

wire clk_50_ibufg, clk_50_bufg;
IBUFG ibufg_50 (.I(clk_in), .O(clk_50_ibufg));
BUFG bufg_50 (.I(clk_50_ibufg), .O(clk_50_bufg));

wire fx, fx_buf, dcm_locked;
DCM_CLKGEN #(
	.CLKFX_MULTIPLY(24),
	.CLKFX_DIVIDE(25),
	.CLKFXDV_DIVIDE(2),
	.CLKFX_MD_MAX(0.96),
	.CLKIN_PERIOD(20.0),
	.SPREAD_SPECTRUM("NONE"),
	.STARTUP_WAIT("FALSE")
) dcm (
	.CLKIN(clk_50_bufg),
	.RST(1'b0),
	.FREEZEDCM(1'b0),
	.PROGCLK(1'b0),
	.PROGDATA(1'b0),
	.PROGEN(1'b0),
	.CLKFX(fx),
	.CLKFX180(),
	.CLKFXDV(),
	.LOCKED(dcm_locked),
	.PROGDONE(),
	.STATUS()
);
BUFG bufg_fx (.I(fx), .O(fx_buf));

wire [5:0] pll_clk;
wire pll_locked;
kg_pll #(
	.CLKIN_PERIOD(20.833),
	.DIVCLK_DIVIDE(1),
	.CLKFBOUT_MULT(20),
	.CLKOUT0_DIVIDE(10),
	.CLKOUT1_DIVIDE(40),
	.CLKOUT2_DIVIDE(4),
	.CLKOUT3_DIVIDE(4),
	.CLKOUT3_PHASE(180.0),
	.CLKOUT4_DIVIDE(120),
	.CLKOUT5_DIVIDE(20),
	.IBUFG(0),
	.BUFG_MASK(6'b111111)
) pll (
	.clk_in(fx_buf),
	.rst(!dcm_locked),
	.clk_out(pll_clk),
	.locked(pll_locked)
);

assign clk_sys = pll_clk[0];
assign clk_adc = pll_clk[1];
assign clk_pix = pll_clk[5];
assign clk_hdmi = pll_clk[2];
assign clk_hdmi_n = pll_clk[3];
assign clk_8 = pll_clk[4];
assign clk_bus = pll_clk[5];
assign locked = dcm_locked & pll_locked;

endmodule
