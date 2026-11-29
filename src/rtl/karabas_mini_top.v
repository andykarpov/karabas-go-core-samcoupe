`timescale 1ns / 1ps
`default_nettype wire

/*
 SAM Coupé core for Karabas Mini before rev.G (HDMI, sigma-delta audio). Made by tools/mktops.py
 from karabas_minig_top.v (do not edit: change that one and run it): the same except the pins, the
 MCU link (MCU_SCK not on a clock pin) and the audio (AUDIO_L / AUDIO_R).
 samcoupe_core (the machine of SAM-Coupe_MiSTer + the free SID, rtl/karabas) with the board glue of
 karabas-go-modules.

 Clocks (samcoupe_clocks, one PLL, phase aligned): clk_sys 96 MHz (the machine with its enables as on
 MiSTer, the SDRAM, the line buffer writes, the audio, the DAC, MIDI), clk_bus 48 MHz (kg_mcu2: it does not
 meet 96 MHz; the mounter bridge, the HID formats, the OSD writes, the peaks), clk_pix = clk_bus 48 MHz (the
 doubled picture, the OSD, HDMI), clk_adc 24 MHz (the ADC), clk_hdmi / clk_hdmi_n 240 MHz (the serialiser),
 clk_8 (FT_CLK_OUT).

 Memory: the 512 KB of the SAM and the 4 MB of the external RAM in the SDRAM (samcoupe_sdram = the sdram.sv
 of upstream: a CPU byte port, two video word reads, CAS 2 at 96 MHz). The ROM 3.0 is in block RAM (the .kg
 bitstream). The SRAM is not used.

 Disks: two wd1793 of the machine (drive 1 EDSK / MGT / IMG, drive 2 MGT / IMG) on the file mounter of
 kg_mcu2 (samcoupe_sd_sdc: slots 0 and 1). The layout of an .IMG (+D: side-track-sector) is an OSD item
 (the mounter does not give the file extension).

 Video: the 15.625 kHz picture of the ASIC line-doubled by samcoupe_video_out with its own timing: 1536 x 624
 at 48 MHz (31.25 kHz, 50.08 Hz): 4 clocks a 6 MHz pixel, 2 a pixel of the 512-pixel mode; de a window of
 H_DE_W x V_DE_H; the OSD of link v2 over it, HDMI with audio. Syncs negative. (Until 2026-11-29 768 x 624 at
 24 MHz: under the 25 MHz minimum of TMDS, the sinks lost the picture every 5..10 s with HDMI audio.)

 Audio: the machine (SAA1099, beeper, SAM DAC on the LPT, SID) + the tape monitor + the ADC (line in),
 to the PCM5102 and HDMI (48 kHz); the peaks of the mix to the MCU. Tape: TAPE_IN -> port FE bit 6,
 MIC (port FE bit 3) -> TAPE_OUT. MIDI: the bytes written to port FD -> MIDI_TX (31250 baud).

 Soft switches (the "index" of the items of core.json):
   0 Disk layout (MGT / +D IMG)   1 CPU speed (Normal / 6 / 9.6 / 12 / 24 MHz)   2 ZX speed (Emulated /
   Full / Real)   3 External RAM (Off / On)   4 Tape monitor (Off / In / Out / Both)   5 Reset (F12)
*/

module karabas_mini_top (
	input wire CLK_50MHZ,

	inout wire UART_RX,
	inout wire UART_TX,
	inout wire UART_CTS,
	inout wire ESP_RESET_N,
	inout wire ESP_BOOT_N,

	output wire [20:0] MA,
	inout wire [15:0] MD,
	output wire [1:0] MWR_N,
	output wire [1:0] MRD_N,

	output wire [1:0] SDR_BA,
	output wire [12:0] SDR_A,
	output wire SDR_CLK,
	output wire [1:0] SDR_DQM,
	output wire SDR_WE_N,
	output wire SDR_CAS_N,
	output wire SDR_RAS_N,
	inout wire [15:0] SDR_DQ,

	output wire SD_CS_N,
	output wire SD_CLK,
	output wire SD_DI,
	input wire SD_DO,
	input wire SD_DET_N,

	input wire [7:0] VGA_R,
	input wire [7:0] VGA_G,
	input wire [7:0] VGA_B,
	input wire VGA_HS,
	input wire VGA_VS,

	output wire [3:0] TMDS_P,
	output wire [3:0] TMDS_N,

	output wire FT_SPI_CS_N,
	output wire FT_SPI_SCK,
	input wire FT_SPI_MISO,
	output wire FT_SPI_MOSI,
	input wire FT_INT_N,
	input wire FT_CLK,
	input wire FT_DE,
	input wire FT_AUDIO,
	input wire FT_DISP,
	output wire FT_RESET,
	output wire FT_CLK_OUT,

	output wire [2:0] WA,
	output wire [1:0] WCS_N,
	output wire WRD_N,
	output wire WWR_N,
	output wire WRESET_N,
	inout wire [15:0] WD,

	output wire TAPE_OUT,
	input wire TAPE_IN,

	output wire AUDIO_L,
	output wire AUDIO_R,

	output wire ADC_CLK,
	inout wire ADC_BCK,
	inout wire ADC_LRCK,
	input wire ADC_DOUT,

	input wire MCU_CS_N,
	input wire MCU_SCK,
	inout wire MCU_MOSI,
	output wire MCU_MISO,
	inout wire [3:0] MCU_IO, // [1] INT of link v2, [2] sd2 cs_n, [3] ft cs_n

	output wire MIDI_TX,

	output wire MIDI_CLK,
	output wire MIDI_RESET_N,

	output wire FLASH_CS_N,
	input wire FLASH_DO,
	output wire FLASH_DI,
	output wire FLASH_SCK,
	output wire FLASH_WP_N,
	output wire FLASH_HOLD_N
);

// the de window of the doubled picture (samcoupe_video_out: clk_pix clocks from the rising edge of the
// hsync of the ASIC, output lines from the line after its vsync). The ASIC shows 328 pixels of 6 MHz
// (hc 100..427 of 384, hsync from hc 51): 656 clocks from clock 98; the window cuts 8 pixels a side.
// (The clocks here are of 24 MHz = 2 a 6 MHz pixel; at 48 MHz the window and the sync are twice as long.)
// On the board (26112901, H_DE_X 114) the left border was 8 clocks thinner than the right (56 / 72 of the
// window): the window starts 8 clocks earlier (the left border = paper start - H_DE_X): 64 / 64.
// Lines: vblank 226..273, vsync 240: 264 picture lines from output line 2 * 33, in the middle of 576.
localparam H_DE_X = 2 * 106;
localparam H_DE_W = 2 * 640;
localparam V_DE_Y = 42;
localparam V_DE_H = 576;

// ------------------------------------------------------------------ unused

assign WA = 3'b000;
assign WCS_N = 2'b11;
assign WRD_N = 1'b1;
assign WWR_N = 1'b1;
assign WRESET_N = 1'b1;
assign WD = 16'bz;

assign ESP_RESET_N = 1'bz;
assign ESP_BOOT_N = 1'bz;
assign MIDI_CLK = 1'b0;      // the SAM2695 synth: held in reset, no use for it here
assign MIDI_RESET_N = 1'b0;
assign FT_RESET = 1'b1;
assign UART_RX = 1'bz;
assign UART_TX = 1'bz;
assign UART_CTS = 1'bz;

// the SRAM is not used: deselected
assign MA = 21'd0;
assign MD = 16'bz;
assign MWR_N = 2'b11;
assign MRD_N = 2'b11;

// FLASH_CS_N (T3) is the SDRAM /CS of Mini G2 (rev G: tied low on the board): always selected
assign FLASH_CS_N = 1'b0;
assign FLASH_DI = 1'b1;
assign FLASH_SCK = 1'b0;
assign FLASH_WP_N = 1'b1;
assign FLASH_HOLD_N = 1'b1;

// ------------------------------------------------------------------ clocks

wire clk_sys, clk_pix, clk_adc, clk_hdmi, clk_hdmi_n, clk_8, clk_bus, pll_locked;
samcoupe_clocks clocks (
	.clk_in(CLK_50MHZ),
	.clk_sys(clk_sys),
	.clk_pix(clk_pix),
	.clk_adc(clk_adc),
	.clk_hdmi(clk_hdmi),
	.clk_hdmi_n(clk_hdmi_n),
	.clk_8(clk_8),
	.clk_bus(clk_bus),
	.locked(pll_locked)
);
(* KEEP = "TRUE" *) wire areset_async = ~pll_locked;
// the reset in each clock: synchronised (the ucf takes the path into the first stage out of the timing)
wire areset, areset_pix, areset_adc, areset_bus;
kg_sync #(.W(1), .STAGES(2), .INIT(1'b1)) sync_areset (.clk(clk_sys), .d(areset_async), .q(areset));
kg_sync #(.W(1), .STAGES(2), .INIT(1'b1)) sync_areset_pix (.clk(clk_pix), .d(areset_async), .q(areset_pix));
kg_sync #(.W(1), .STAGES(2), .INIT(1'b1)) sync_areset_adc (.clk(clk_adc), .d(areset_async), .q(areset_adc));
kg_sync #(.W(1), .STAGES(2), .INIT(1'b1)) sync_areset_bus (.clk(clk_bus), .d(areset_async), .q(areset_bus));

// the clock of the FT812
ODDR2 oddr_ft_clk (.Q(FT_CLK_OUT), .C0(clk_8), .C1(~clk_8), .CE(1'b1), .D0(1'b1), .D1(1'b0), .R(1'b0), .S(1'b0));

// ------------------------------------------------------------------ MCU

// kg_mcu2 and its side (the mounter bridge, the HID formats, the OSD writes, the peaks) run on clk_bus 48 MHz,
// synchronous with clk_sys (1:2): levels cross as they are; a pulse of clk_bus lasts 2 clocks of clk_sys (the
// machine takes img_mounted by its edges, a byte of sd_buff_wr written twice at one address is the same).

// MCU_SCK is not on a clock pin before rev.G (CLOCK_DEDICATED_ROUTE = FALSE in the ucf)
wire mcu_sck = MCU_SCK, mcu_sck_ibufg = MCU_SCK;

// MCU link v2 (karabas-go-firmware docs/link_v2.md, kg_mcu2); INT on IO1
wire mcu_int;
assign MCU_IO[1] = mcu_int;
assign MCU_IO[0] = 1'bz;
assign MCU_IO[3:2] = 2'bzz;

wire [15:0] joy_l, joy_r;
wire [7:0] ms_x, ms_y, ms_b;
wire ms_wr;
wire [7:0] ps2_code;
wire ps2_kind, ps2_wr;
wire [7:0] sdc_img_mounted, img_wp, sdc_rd, sdc_wr, sdc_byte_in_data, sdc_byte_out_data;
wire [63:0] sdc_img_size;
wire [31:0] sdc_sector;
wire sdc_busy, sdc_done, sdc_byte_in_strobe;
wire [2:0] sdc_slot;
wire [8:0] sdc_byte_addr;
wire [8*8-1:0] sw;
wire dvi_only;
wire ft_cs_n, ft_mosi, ft_spi_on, sd2_cs_n, sd2_mosi;
wire [15:0] dbg_addr;
reg [15:0] dbg_data = 16'd0;
wire osd_wr, osd_en, osd_zoom;
wire [11:0] osd_waddr;
wire [7:0] osd_wdata;
wire [23:0] osd_fg, osd_bg;
wire [1:0] osd_alpha, osd_place;
wire [4:0] osd_px, osd_ph;
wire [3:0] osd_py;
wire [5:0] osd_pw;
wire [23:0] matrix_cmd;
wire matrix_cmd_wr;

kg_mcu2 #(
	.SW_N(8),
	.CS_FILTER(3),
	.CAPS(16'h0004),     // bit 2: write protected images
	.ENABLE_OSD(1),
	.ENABLE_IMG(1),
	.IMG_OUT_LATENCY(3), // the address register of kg_l2_img, sd_buff_din of wd1793 (BRAM), the register of samcoupe_sd_sdc
	.ENABLE_AUX(1),      // MATRIX_CMD: the audio peaks; DEBUG_*
	.ENABLE_FT(1),
	.ENABLE_SD2(1)
) mcu (
	.CLK(clk_bus),
	.N_RESET(~areset_bus),

	.MCU_SCK(mcu_sck),
	.MCU_MOSI(MCU_MOSI),
	.MCU_MISO(MCU_MISO),
	.MCU_SS(MCU_CS_N),
	.MCU_INT(mcu_int),
	.MCU_SPI_FT_SS(MCU_IO[3]),
	.MCU_SPI_SD2_SS(MCU_IO[2]),

	.SW(sw), .SW_WR(), .SW_INDEX(), .SW_VALUE(), .HW_ID(), .DVI_ONLY(dvi_only), .CORE_BUILD(), .FW_BUILD(),
	.BUSY(), .BTNS(), .RELOAD_REQ(1'b0), .RELOAD_CORE(8'd0),

	.KBD(), .KBD_WR(),
	.PS2_CODE(ps2_code), .PS2_KIND(ps2_kind), .PS2_WR(ps2_wr),
	.MS_X(ms_x), .MS_Y(ms_y), .MS_Z(), .MS_B(ms_b), .MS_WR(ms_wr),
	.JOY_L(joy_l), .JOY_R(joy_r), .JOY_WR(),
	.PS2_CMD(16'h0000), .PS2_CMD_WR(1'b0),

	.LD_KIND(), .LD_SLOT(), .LD_SIZE(), .LD_EXT(), .LD_START(), .LD_ACTIVE(), .LD_END(),
	.LD_ADDR(), .LD_DATA(), .LD_WR(), .LD_READY(1'b1),

	.OSD_WR(osd_wr), .OSD_WADDR(osd_waddr), .OSD_WDATA(osd_wdata), .OSD_EN(osd_en),
	.OSD_FG(osd_fg), .OSD_BG(osd_bg), .OSD_ALPHA(osd_alpha), .OSD_PX(osd_px), .OSD_PY(osd_py),
	.OSD_PW(osd_pw), .OSD_PH(osd_ph), .OSD_PLACE(osd_place), .OSD_ZOOM(osd_zoom),

	.SDC_IMG_MOUNTED(sdc_img_mounted), .SDC_IMG_SIZE(sdc_img_size), .SDC_RD(sdc_rd), .SDC_WR(sdc_wr),
	.SDC_SECTOR(sdc_sector), .SDC_BUSY(sdc_busy), .SDC_DONE(sdc_done), .SDC_ERROR(), .SDC_SLOT(sdc_slot),
	.SDC_BYTE_IN_STROBE(sdc_byte_in_strobe), .SDC_BYTE_ADDR(sdc_byte_addr), .SDC_BYTE_IN_DATA(sdc_byte_in_data),
	.SDC_BYTE_OUT_DATA(sdc_byte_out_data), .IMG_WP(img_wp), .IMG_PHYS_WR(), .IMG_PHYS(), .IMG_FLUSH(), .FDD_CHNG_WR(), .FDD_CHNG(),
	.FDD_CHNG_REQ(1'b0), .FDD_CHNG_DS(2'd0), .IMG_ACTIVE(),
	.PORT_OUT_DATA(), .PORT_OUT_WR(), .PORT_OUT_READY(4'b1111), .PORT_IN_DATA(32'd0), .PORT_IN_WR(4'd0),
	.PORT_CFG(128'd0), .PORT_IN_FULL(), .PORT_STAT(), .PORT_STAT_WR(),
	.RTC_A(8'd0), .RTC_DI(8'd0), .RTC_CS(1'b0), .RTC_WR_N(1'b1), .MATRIX_CMD(matrix_cmd), .MATRIX_CMD_WR(matrix_cmd_wr),
	.DEBUG_ADDR(dbg_addr), .DEBUG_DATA(dbg_data), .RTC_DO(),

	.FT_SPI_ON(ft_spi_on), .FT_VGA_ON(), .FT_RESET(), .FT_SCK(), .FT_MOSI(ft_mosi), .FT_MISO(FT_SPI_MISO),
	.FT_CS_N(ft_cs_n),
	.SD2_SCK(), .SD2_MOSI(sd2_mosi), .SD2_MISO(SD_DO), .SD2_CS_N(sd2_cs_n)
);

assign FT_SPI_CS_N = ft_spi_on ? ft_cs_n : 1'b1;
assign FT_SPI_SCK = ft_spi_on ? mcu_sck_ibufg : 1'b1;
assign FT_SPI_MOSI = ft_spi_on ? ft_mosi : 1'b1;
assign SD_CS_N = sd2_cs_n;
assign SD_DI = sd2_mosi;
assign SD_CLK = mcu_sck_ibufg;

// ------------------------------------------------------------------ soft switches, reset

wire       sw_layout = sw[0*8];
wire [2:0] sw_cpu_speed = (sw[1*8 +: 3] > 3'd4) ? 3'd0 : sw[1*8 +: 3];
wire [1:0] sw_zx_speed = (sw[2*8 +: 2] > 2'd2) ? 2'd0 : sw[2*8 +: 2];
wire       sw_ext_off = ~sw[3*8];   // the item is Off / On (a two-value item shows as a check box: on = 1)
wire [1:0] tape_mon = sw[4*8 +: 2];
wire       sw_reset = sw[5*8];

// the machine is held in reset after the start until the SDRAM is initialised (upstream: ~100 us after
// its init; MiSTer held it until the first OSD reset): ~340 us at 96 MHz
reg [15:0] start_cnt = 16'd0;
always @(posedge clk_sys)
	if (areset)
		start_cnt <= 16'd0;
	else if (!start_cnt[15])
		start_cnt <= start_cnt + 16'd1;
wire mem_ready = start_cnt[15];

// ------------------------------------------------------------------ keyboard, mouse, pads (MiSTer formats)

// PS/2 set 2 -> ps2_key of hps_io (as core-cpc)
reg [10:0] ps2_key = 11'd0;
reg ps2_ext = 1'b0, ps2_rel = 1'b0;
always @(posedge clk_bus)
	if (ps2_wr && !ps2_kind) begin
		if (ps2_code == 8'hE0)
			ps2_ext <= 1'b1;
		else if (ps2_code == 8'hF0)
			ps2_rel <= 1'b1;
		else if (ps2_code == 8'hE1 || ps2_code == 8'hFA || ps2_code == 8'hAA) begin
			ps2_ext <= 1'b0;
			ps2_rel <= 1'b0;
		end
		else begin
			ps2_key <= { ~ps2_key[10], ~ps2_rel, ps2_ext, ps2_code };
			ps2_ext <= 1'b0;
			ps2_rel <= 1'b0;
		end
	end

// mouse deltas -> ps2_mouse of hps_io (as core-cpc)
reg [24:0] ps2_mouse = 25'd0;
wire [7:0] ms_y_up = 8'd0 - ms_y;
always @(posedge clk_bus)
	if (ms_wr)
		ps2_mouse <= { ~ps2_mouse[24], ms_y_up, ms_x, 2'b00, ms_y_up[7], ms_x[7], 1'b1, ms_b[2:0] };

// pads -> MiSTer joystick bits (0 right, 1 left, 2 down, 3 up, 4 fire 1, 5 fire 2)
function [15:0] mister_joy;
	input [15:0] j;
	mister_joy = j[0] ? { 9'd0, j[8], j[7], j[6], j[1], j[2], j[3], j[4] } : 16'd0;
endfunction

// ------------------------------------------------------------------ the core

reg [1:0] tape_in_s = 2'b00;
always @(posedge clk_sys)
	tape_in_s <= { tape_in_s[0], TAPE_IN };

wire [22:0] ram_addr;
wire [7:0] ram_din, ram_dout;
wire ram_we, ram_rd, ram_busy;
wire [18:0] vid_addr1, vid_addr2;
wire [15:0] vid_data1, vid_data2;
wire vid_rd;
wire [1:0] img_mounted, sd_rd, sd_wr, sd_ack;
wire [39:0] img_size;
wire img_readonly;
wire [31:0] sd_lba1, sd_lba2;
wire [8:0] sd_buff_addr;
wire [7:0] sd_buff_dout, sd_buff_din1, sd_buff_din2;
wire sd_buff_wr, fdd_led;
wire ce_pix, ce_12, vga_hs, vga_vs, vga_de;
wire [7:0] vga_r, vga_g, vga_b;
wire [1:0] video_mode;
wire [15:0] audio_l, audio_r;
wire tape_out, midi_tx_flag, midi_wr;
wire [7:0] midi_data;

// the reset of the machine registered (a high fanout from one flip-flop)
reg core_reset = 1'b1;
always @(posedge clk_sys)
	core_reset <= areset | !mem_ready | sw_reset;

samcoupe_core core (
	.clk_sys(clk_sys),
	.reset_in(core_reset),
	.mem_ready(mem_ready),
	.opt_cpu_speed(sw_cpu_speed),
	.opt_zx_speed(sw_zx_speed),
	.opt_ext_off(sw_ext_off),
	.bios_wr(1'b0),
	.bios_addr(15'd0),
	.bios_data(8'd0),
	.ps2_key(ps2_key),
	.ps2_mouse(ps2_mouse),
	.joystick_0(mister_joy(joy_l)),
	.joystick_1(mister_joy(joy_r)),
	.ram_addr(ram_addr),
	.ram_din(ram_din),
	.ram_dout(ram_dout),
	.ram_we(ram_we),
	.ram_rd(ram_rd),
	.ram_busy(ram_busy),
	.vid_addr1(vid_addr1),
	.vid_addr2(vid_addr2),
	.vid_data1(vid_data1),
	.vid_data2(vid_data2),
	.vid_rd(vid_rd),
	.img_mounted(img_mounted),
	.img_size(img_size),
	.img_readonly(img_readonly),
	.img_layout(sw_layout),
	.sd_lba1(sd_lba1),
	.sd_lba2(sd_lba2),
	.sd_rd(sd_rd),
	.sd_wr(sd_wr),
	.sd_ack(sd_ack),
	.sd_buff_addr(sd_buff_addr),
	.sd_buff_dout(sd_buff_dout),
	.sd_buff_din1(sd_buff_din1),
	.sd_buff_din2(sd_buff_din2),
	.sd_buff_wr(sd_buff_wr),
	.fdd_led(fdd_led),
	.ce_pix(ce_pix),
	.ce_12(ce_12),
	.vga_r(vga_r),
	.vga_g(vga_g),
	.vga_b(vga_b),
	.vga_hs(vga_hs),
	.vga_vs(vga_vs),
	.vga_de(vga_de),
	.video_mode(video_mode),
	.audio_l(audio_l),
	.audio_r(audio_r),
	.tape_in(tape_in_s[1]),
	.tape_out(tape_out),
	.midi_tx(midi_tx_flag),
	.midi_data(midi_data),
	.midi_wr(midi_wr)
);

assign TAPE_OUT = tape_out;

samcoupe_sd_sdc disks (
	.clk(clk_bus),
	.reset(areset_bus),
	.hold(core_reset),
	.sd_lba1(sd_lba1),
	.sd_lba2(sd_lba2),
	.sd_rd(sd_rd),
	.sd_wr(sd_wr),
	.sd_ack(sd_ack),
	.sd_buff_addr(sd_buff_addr),
	.sd_buff_dout(sd_buff_dout),
	.sd_buff_din1(sd_buff_din1),
	.sd_buff_din2(sd_buff_din2),
	.sd_buff_wr(sd_buff_wr),
	.img_mounted(img_mounted),
	.img_size(img_size),
	.img_readonly(img_readonly),
	.sdc_img_mounted(sdc_img_mounted),
	.sdc_img_size(sdc_img_size),
	.img_wp(img_wp),
	.sdc_rd(sdc_rd),
	.sdc_wr(sdc_wr),
	.sdc_sector(sdc_sector),
	.sdc_busy(sdc_busy),
	.sdc_done(sdc_done),
	.sdc_slot(sdc_slot),
	.sdc_byte_in_strobe(sdc_byte_in_strobe),
	.sdc_byte_addr(sdc_byte_addr),
	.sdc_byte_in_data(sdc_byte_in_data),
	.sdc_byte_out_data(sdc_byte_out_data)
);

// ------------------------------------------------------------------ SDRAM

wire [15:0] sdr_dq_out;
wire sdr_dq_oe, sdr_cs_n;
wire [15:0] sdr_dq_in = SDR_DQ;
assign SDR_DQ = sdr_dq_oe ? sdr_dq_out : 16'bz;

samcoupe_sdram sdram (
	.init(areset),
	.clk(clk_sys),
	.dq_out(sdr_dq_out),
	.dq_oe(sdr_dq_oe),
	.dq_in(sdr_dq_in),
	.SDRAM_A(SDR_A),
	.SDRAM_DQML(SDR_DQM[0]),
	.SDRAM_DQMH(SDR_DQM[1]),
	.SDRAM_BA(SDR_BA),
	.SDRAM_nCS(sdr_cs_n),
	.SDRAM_nWE(SDR_WE_N),
	.SDRAM_nRAS(SDR_RAS_N),
	.SDRAM_nCAS(SDR_CAS_N),
	.addr({ 2'b00, ram_addr }),
	.dout(ram_dout),
	.din(ram_din),
	.we(ram_we),
	.rd(ram_rd),
	.ram_busy(ram_busy),
	.vid_addr1({ 6'd0, vid_addr1 }),
	.vid_addr2({ 6'd0, vid_addr2 }),
	.vid_data1(vid_data1),
	.vid_data2(vid_data2),
	.vid_rd(vid_rd)
);

// the chip clock: clk_sys inverted (as the altddio of upstream: data_h 0, data_l 1)
ODDR2 oddr_sdr_clk (.Q(SDR_CLK), .C0(clk_sys), .C1(~clk_sys), .CE(1'b1), .D0(1'b0), .D1(1'b1), .R(1'b0), .S(1'b0));

// ------------------------------------------------------------------ MIDI

kg_midi_tx #(.CLK_HZ(96000000), .BAUD(31250), .AW(6)) midi (
	.clk(clk_sys),
	.data(midi_data),
	.wr(midi_wr),
	.overflow(),
	.tx(MIDI_TX)
);

// ------------------------------------------------------------------ video

wire [23:0] vid_rgb;
wire vid_hs_o, vid_vs_o, vid_de;
samcoupe_video_out #(.H_DE_X(H_DE_X), .H_DE_W(H_DE_W), .V_DE_Y(V_DE_Y), .V_DE_H(V_DE_H), .H_TOTAL(1536), .H_SYNC(128),
	.PIX_X2(1)) video_out (
	.clk_sys(clk_sys),
	.vid_ce(ce_12),
	.vid_r(vga_r),
	.vid_g(vga_g),
	.vid_b(vga_b),
	.vid_hs(vga_hs),
	.vid_vs(vga_vs),
	.vid_hbl(~vga_de),
	.vid_vbl(1'b0),
	.clk_pix(clk_pix),
	.rgb(vid_rgb),
	.hs(vid_hs_o),
	.vs(vid_vs_o),
	.de(vid_de)
);

// the bitmap OSD of link v2 (kg_l2_osd_overlay): centred in de, 2 clocks of latency with its syncs and de
wire [23:0] osd_rgb;
wire osd_hs, osd_vs, osd_de;
kg_l2_osd_overlay osd (
	.wclk(clk_bus),
	.osd_wr(osd_wr), .osd_waddr(osd_waddr), .osd_wdata(osd_wdata), .osd_en(osd_en),
	.osd_fg(osd_fg), .osd_bg(osd_bg), .osd_alpha(osd_alpha), .osd_px(osd_px), .osd_py(osd_py),
	.osd_pw(osd_pw), .osd_ph(osd_ph), .osd_place(osd_place), .osd_zoom(osd_zoom),
	.icon_on(8'd0), .icon_act(8'd0),
	.clk(clk_pix),
	.rgb_i(vid_rgb), .hs_i(vid_hs_o), .vs_i(vid_vs_o), .de_i(vid_de),
	.rgb_o(osd_rgb), .hs_o(osd_hs), .vs_o(osd_vs), .de_o(osd_de)
);

// ------------------------------------------------------------------ audio

// the machine: MiSTer audio is unsigned with silence at 0 (AUDIO_S = 0): halved, as a positive value
reg [15:0] snd_l = 16'd0, snd_r = 16'd0;
always @(posedge clk_sys) begin
	snd_l <= { 1'b0, audio_l[15:1] };
	snd_r <= { 1'b0, audio_r[15:1] };
end

// the tape monitor (modules kg_tape_monitor): TAPE_IN and TAPE_OUT heard in the mix
wire signed [15:0] tape_mon_sample;
kg_tape_monitor #(.CLK_HZ(96000000), .HOLD_US(37000), .LEVEL_IN(4096), .LEVEL_OUT(2048)) tape_monitor (
	.clk(clk_sys), .mode(tape_mon), .tape_in(tape_in_s[1]), .tape_out(tape_out), .in_on(), .out_on(),
	.sample(tape_mon_sample));

// the ADC (PCM1808: the line in and the MIDI synth of the board): i2s_transceiver is the master on clk_adc:
// SCKI = ADC_CLK = 24 MHz, BCK = 3 MHz, LRCK = BCK / 64 (46.875 kHz, SCKI = 512 fs), 24 bits; half of the
// scale into the mix (clk_adc and clk_sys are phase aligned: the samples are taken into clk_sys directly)
wire [23:0] adc_l, adc_r;
i2s_transceiver #(.mclk_sclk_ratio(8), .sclk_ws_ratio(64), .d_width(24)) adc (
	.reset_n(~areset_adc),
	.mclk(clk_adc),
	.sclk(ADC_BCK),
	.ws(ADC_LRCK),
	.sd_tx(),
	.sd_rx(ADC_DOUT),
	.l_data_tx(24'b0),
	.r_data_tx(24'b0),
	.l_data_rx(adc_l),
	.r_data_rx(adc_r)
);
ODDR2 oddr_adc (.Q(ADC_CLK), .C0(clk_adc), .C1(~clk_adc), .CE(1'b1), .D0(1'b1), .D1(1'b0), .R(1'b0), .S(1'b0));
reg [15:0] adc_mix_l = 16'd0, adc_mix_r = 16'd0;
always @(posedge clk_sys) begin
	adc_mix_l <= {adc_l[23], adc_l[23:9]};
	adc_mix_r <= {adc_r[23], adc_r[23:9]};
end

// the final mix, saturated to 16 bits
function [15:0] sat16(input [17:0] v);
	sat16 = (v[17:15] == 3'b000 || v[17:15] == 3'b111) ? v[15:0] : v[17] ? 16'h8000 : 16'h7FFF;
endfunction
function [17:0] sx18(input [15:0] v);
	sx18 = {{2{v[15]}}, v};
endfunction
wire [17:0] mix_l = sx18(snd_l) + sx18(tape_mon_sample) + sx18(adc_mix_l);
wire [17:0] mix_r = sx18(snd_r) + sx18(tape_mon_sample) + sx18(adc_mix_r);
reg [15:0] out_l = 16'd0, out_r = 16'd0;
always @(posedge clk_sys) begin
	out_l <= sat16(mix_l);
	out_r <= sat16(mix_r);
end

// the level meters of the mcu: the peaks of the final mix (CMD_AUDIO_PEAKS_L / _R)
audio_peaks #(.PERIOD_BITS(19)) peaks (.clk(clk_bus), .audio_l(out_l), .audio_r(out_r), .cmd_wr(matrix_cmd_wr), .cmd(matrix_cmd));

// no I2S DAC on this board: sigma-delta outputs into an RC filter, offset binary input
kg_sigma_delta_dac dac_l (.clk(clk_sys), .reset(areset), .din({ ~out_l[15], out_l[14:0] }), .dout(AUDIO_L));
kg_sigma_delta_dac dac_r (.clk(clk_sys), .reset(areset), .din({ ~out_r[15], out_r[14:0] }), .dout(AUDIO_R));

// 48 kHz for hdmi_tx on clk_pix: a sample every 1000 clocks of 48 MHz (exact); out_l / out_r change on
// clk_sys, phase aligned with clk_pix: taken directly
reg [9:0] aud_cnt = 10'd0;
reg aud_stb = 1'b0;
reg [23:0] hdmi_l = 24'd0, hdmi_r = 24'd0;
always @(posedge clk_pix) begin
	aud_stb <= 1'b0;
	if (aud_cnt == 10'd999) begin
		aud_cnt <= 10'd0;
		aud_stb <= 1'b1;
		hdmi_l <= { out_l, 8'd0 };
		hdmi_r <= { out_r, 8'd0 };
	end
	else
		aud_cnt <= aud_cnt + 10'd1;
end

// ------------------------------------------------------------------ HDMI

reg dvi_only_p = 1'b0;
always @(posedge clk_pix)
	dvi_only_p <= dvi_only;

// negative syncs
reg hdmi_hs = 1'b1, hdmi_vs = 1'b1, hdmi_de = 1'b0;
reg [23:0] hdmi_rgb = 24'd0;
always @(posedge clk_pix) begin
	hdmi_hs <= ~osd_hs;
	hdmi_vs <= ~osd_vs;
	hdmi_de <= osd_de;
	hdmi_rgb <= osd_rgb;
end

hdmi_tx #(.SAMPLE_FREQ(48000)) hdmi (
	.clk(clk_pix),
	.sclk(clk_hdmi),
	.sclk_n(clk_hdmi_n),
	.reset(areset_pix),
	.rgb(hdmi_rgb),
	.vsync(hdmi_vs),
	.hsync(hdmi_hs),
	.de(hdmi_de),
	.audio_en(~dvi_only_p),
	.audio_l(hdmi_l),
	.audio_r(hdmi_r),
	.audio_clk(aud_stb),
	.tx_clk_n(TMDS_N[3]),
	.tx_clk_p(TMDS_P[3]),
	.tx_d_n(TMDS_N[2:0]),
	.tx_d_p(TMDS_P[2:0])
);

// ------------------------------------------------------------------ debug

// DEBUG_ADDR: { fdd_led, video_mode, 10'd0, cpu speed }
// registered on clk_sys (fdd_led is combinational from the CPU address)
reg [15:0] dbg_addr_r = 16'd0;
always @(posedge clk_sys)
	dbg_addr_r <= { fdd_led, video_mode, 10'd0, sw_cpu_speed };
assign dbg_addr = dbg_addr_r;
always @(posedge clk_bus)
	dbg_data <= out_l;

endmodule
