// SAM Coupé machine: the body of the MiSTer top SAMCoupe.sv (SAM-Coupe_MiSTer 9888045, Sorgelig, GPL-2,
// upstream/samcoupe/SAMCoupe.sv) without the MiSTer framework (hps_io, pll, sdram, video_freak).
// Lines that differ from the MiSTer top are marked "karabas:".
//
// The board connects:
//   - the memory: one CPU byte port (512 KB main RAM + 4 MB external RAM, 23-bit address) with busy,
//     two video word reads of the main RAM (vid_addr1 / vid_addr2, as the MiSTer sdram.sv);
//   - two disk image slots (the MiSTer sd_* block interface, 512-byte blocks);
//   - ps2_key / ps2_mouse in the MiSTer hps_io format, two joysticks (bits 0..5: R L D U F1 F2);
//   - raw 15 kHz video (ce_pix, 8-bit RGB, syncs, de), audio, tape, MIDI;
//   - an external SID (karabas: the MiSTer SID is Gideon Zweijtzer's code and is not imported).
//
// clk_sys = 96 MHz (ce_24m = /4, ce_6m = /16, ce_psg = 8 MHz, ce_1m).

module samcoupe_machine
(
	input         clk_sys,
	input         reset_in,      // karabas: was buttons[1] | status[0] (board / OSD reset, F12)
	input         mem_ready,     // karabas: was the pll locked (memory controller initialised)

	// options (MiSTer status bits)
	input   [2:0] opt_cpu_speed, // status[10:8]: Normal / 6 / 9.6 / 12 / 24 MHz
	input   [1:0] opt_zx_speed,  // status[12:11]: Emulated / Full / Real
	input         opt_ext_off,   // status[5]: external RAM off (taken at reset)

	// ROM 3.0 load (optional: the ROM is in the BRAM init)
	input         bios_wr,
	input  [14:0] bios_addr,
	input   [7:0] bios_data,

	// HID
	input  [10:0] ps2_key,
	input  [24:0] ps2_mouse,
	input  [15:0] joystick_0,
	input  [15:0] joystick_1,

	// memory
	output [22:0] ram_addr,      // {ram_page, addr[13:0]}: bit 22 = external RAM
	output  [7:0] ram_din,
	input   [7:0] ram_dout,
	output        ram_we,
	output        ram_rd,
	input         ram_busy,
	output [18:0] vid_addr1,
	output [18:0] vid_addr2,
	input  [15:0] vid_data1,
	input  [15:0] vid_data2,
	output        vid_rd,

	// disks
	input   [1:0] img_mounted,
	input  [39:0] img_size,    // karabas: { drive 2, drive 1 } (wd1793 compares its scan with it live)
	input         img_readonly,
	input         img_layout,    // karabas: was ioctl_index[7:6] == 2 (.IMG = Side-Track-Sector)
	output [31:0] sd_lba1,
	output [31:0] sd_lba2,
	output  [1:0] sd_rd,
	output  [1:0] sd_wr,
	input   [1:0] sd_ack,
	input   [8:0] sd_buff_addr,
	input   [7:0] sd_buff_dout,
	output  [7:0] sd_buff_din1,
	output  [7:0] sd_buff_din2,
	input         sd_buff_wr,
	output        fdd_led,

	// video
	output        ce_pix,
	output        ce_12,         // karabas: ce_6mp | ce_6mn: every pixel of a 384-pixel line twice, of a 768 one once
	output  [7:0] vga_r,
	output  [7:0] vga_g,
	output  [7:0] vga_b,
	output        vga_hs,
	output        vga_vs,
	output        vga_de,
	output  [1:0] video_mode,

	// audio, tape, MIDI
	output [15:0] audio_l,
	output [15:0] audio_r,
	input         tape_in,       // karabas: was 0 ("tape is not implemented")
	output        tape_out,      // karabas: MIC, port FE bit 3
	output        midi_tx,       // the MiSTer "byte in flight" flag of port FD (not a serial line)
	output  [7:0] midi_data,     // karabas: the byte written to port FD
	output        midi_wr,       // karabas: a pulse per write to port FD

	// external SID (karabas)
	output        sid_wr,
	output  [4:0] sid_addr,
	output  [7:0] sid_wdata,
	output        sid_reset,
	output        sid_ce_1m,
	input  [17:0] sid_sample,    // signed
	input         sid_active
);

////////////////////   CLOCKS   ///////////////////
wire ram_busy_w = ram_busy; // karabas: the memory busy comes from the board

reg  ce_1m;
reg  ce_psg;   //8MHz
reg  ce_6mp;
reg  ce_6mn;
reg  ce_24m;
reg  cpu_en;
reg  cpu_p;
reg  cpu_n;

wire ce_cpu_p = cpu_en & cpu_p;
assign ce_12 = ce_6mp | ce_6mn; // karabas
wire ce_cpu_n = cpu_en & cpu_n;

reg [2:0] req_speed, cpu_speed = 0;
always_comb begin
	casex({turbo_boot, !video_mode && (opt_zx_speed == 2)})
		'b1X: req_speed = 5;
		'b01: req_speed = 0;
		'b00: req_speed = 3'd1 + opt_cpu_speed;
	default: req_speed = 1;
	endcase
end

reg turbo_boot = 0;
always @(posedge clk_sys) begin
	reg old_rd, tskip; // karabas: was skip (the divider block's skip is module scope now)
	old_rd <= port_rd;

	if(reset) {tskip,turbo_boot} <= 1;
	else if(~old_rd & port_rd & kbdr_sel) begin
		tskip <= 1;
		if(tskip) turbo_boot <= 0;
	end
end

wire [4:0] cpu_max[6] = '{26, 15, 15, 9, 7, 3};
wire [4:0] cpu_mid[6] = '{13,  8,  8, 5, 4, 2};

// karabas: the dividers moved out of the always block (sv2v makes their initial values blocking
// assignments in it, XST rejects blocking + non-blocking on one reg)
reg [3:0] counter = 0;
reg [3:0] psg_div = 0;
reg [4:0] cpu_div = 0;
reg [6:0] meg_div = 0;
reg       cnt_en  = 1;
reg       skip;
always @(posedge clk_sys) begin

	counter <=  counter + 1'd1;
	ce_24m  <= !counter[1:0];
	ce_6mp  <= !counter[3] & !counter[2:0];
	ce_6mn  <=  counter[3] & !counter[2:0];

	{cpu_p, cpu_n} <= 0;
	if(cnt_en & ~(ram_busy_w & (cpu_speed >= 3) & (cpu_div == (cpu_mid[cpu_speed])))) begin
		cpu_div <= cpu_div + 1'd1;
		if(cpu_div >= cpu_max[cpu_speed]) cpu_div <= 0;

		if(!cpu_div) cpu_en <= ~((cpu_speed == 1) & (ram_wait | io_wait));

		cpu_p <= (cpu_div == 0);
		cpu_n <= (cpu_div == cpu_mid[cpu_speed]);
	end

	if((cpu_speed != req_speed) & nWR & nRD & ce_cpu_p) begin
		cpu_div <= 1;
		cnt_en  <= 0;
		skip    <= 0;
	end

	if(~cnt_en & !counter) begin
		skip <= 1;
		if(skip) begin
			cpu_speed <= req_speed;
			cnt_en    <= 1;
		end
	end

	psg_div <= psg_div + 1'd1;
	if(psg_div == 11) psg_div <= 0;
	ce_psg  <= !psg_div;

	meg_div <= meg_div + 1'd1;
	if(meg_div == 95) meg_div <= 0;
	ce_1m  <= !meg_div;
end

// Contention model
wire ram_acc = ~nMREQ & nRFSH & ~rom0_sel & ~rom1_sel & ~ext_ram;
wire io_acc  = ~nIORQ & ~(nRD & nWR) & nM1 & &addr[7:3];
reg  ram_wait, io_wait;

always @(posedge clk_sys) begin
	reg old_ram, old_io, old_memcont, old_iocont;

	old_ram <= ram_acc;
	if(~old_ram & ram_acc & mem_contention) ram_wait <= 1;

	old_memcont <= mem_contention;
	if(~mem_contention & old_memcont) ram_wait <= 0;

	old_io  <= io_acc;
	if(~old_io & io_acc & io_contention) io_wait <= 1;

	old_iocont  <= io_contention;
	if(~io_contention & old_iocont) io_wait <= 0;
end


///////////////////   CPU   ///////////////////
wire [15:0] addr;
reg   [7:0] cpu_din; // karabas: reg (assigned in always_comb)
wire  [7:0] cpu_dout;
wire        nM1;
wire        nMREQ;
wire        nIORQ;
wire        nRD;
wire        nWR;
wire        nRFSH;
reg         nINT;
wire        reset  = reset_in | cold_reset | warm_reset; // karabas: was buttons[1] | status[0] | ...
wire        cold_reset = (mod[1] & Fn[11]) | init_reset;
wire        warm_reset =  mod[2] & Fn[11];
wire        port_we    = ~nIORQ & ~nWR & nM1;
wire        port_rd    = ~nIORQ & ~nRD & nM1;

always @(posedge clk_sys) if(ce_cpu_p) nINT <= ~(INT_line | INT_frame | INT_midi);

T80pa cpu
(
	.RESET_n(~reset),
	.CLK(clk_sys),
	.CEN_p(ce_cpu_p),
	.CEN_n(ce_cpu_n),
	.WAIT_n(1'b1),
	.INT_n(nINT),
	.NMI_n((mod[2:1]==0) & Fn[11]),
	.BUSRQ_n(1'b1),
	.M1_n(nM1),
	.MREQ_n(nMREQ),
	.IORQ_n(nIORQ),
	.RD_n(nRD),
	.WR_n(nWR),
	.RFSH_n(nRFSH),
	.HALT_n(),        // karabas: an output of T80pa (MiSTer tied it to 1)
	.BUSAK_n(),
	.A(addr),
	.DO(cpu_dout),
	.DI(cpu_din),
	.REG(),
	.DIRSet(1'b0),
	.DIR(212'd0)
);

always_comb begin
	casex({nMREQ, rom0_sel | rom1_sel, ~nM1 | nIORQ | nRD})
	    'b011: cpu_din = bios_dout;
	    'b001: cpu_din = ext_ena ? ram_dout : 8'hFF;
	    'b1X0: cpu_din = asic_dout;
	  default: cpu_din = 8'hFF;
	endcase
end

// karabas: MiSTer kept the machine in reset until the first OSD reset (status[0]) after the start;
// here until the memory is ready and the board reset is released.
reg init_reset = 1;
always @(posedge clk_sys) begin
	if(~mem_ready) init_reset <= 1;
	else if(~reset_in) init_reset <= 0;
end


//////////////////   MEMORY   //////////////////
reg [8:0] ram_page; // karabas: reg (assigned in always_comb)
always_comb begin
	casex({ext_ram, addr[15:14]})
		'b1_X0: ram_page = {    1'b1, ext_c };
		'b1_X1: ram_page = {    1'b1, ext_d };
		'b0_00: ram_page = { 4'd0, page_ab        }; // karabas: explicit widths
		'b0_01: ram_page = { 4'd0, page_ab + 1'b1 };
		'b0_10: ram_page = { 4'd0, page_cd        };
		'b0_11: ram_page = { 4'd0, page_cd + 1'b1 };
	endcase
end

// karabas: the MiSTer sdram instance became ports
assign ram_addr = {ram_page, addr[13:0]};
assign ram_din  = cpu_dout;
assign ram_we   = ~(rom0_sel | rom1_sel | ram_wp) & ~nMREQ & ~nWR & ext_ena;
assign ram_rd   = ~(rom0_sel | rom1_sel ) & ~nMREQ & ~nRD;
assign vid_addr1 = vram_addr1;
assign vid_addr2 = vram_addr2;
assign vram_dout1 = vid_data1;
assign vram_dout2 = vid_data2;
assign vid_rd   = vram_rd;

reg [7:0] bios_dout;
reg [7:0] bios[32768];
initial $readmemh("rtl/karabas/samrom30.hex", bios); // karabas: was (* ram_init_file = "rtl/bios.mif" *)
always @(posedge clk_sys) if (bios_wr) bios[bios_addr] <= bios_data;
always @(posedge clk_sys) bios_dout <= bios[{addr[15], addr[13:0]}];


//////////////////////  EXT.RAM  ////////////////////
reg  [7:0] ext_c;
reg  [7:0] ext_d;
reg        ext_dis;
wire       ext_ena   = ~(ext_ram & ext_dis);

wire       ext_c_sel = (addr[7:0] == 128);
wire       ext_d_sel = (addr[7:0] == 129);

always @(posedge clk_sys) begin
	reg old_we;
	old_we <= port_we;
	if(port_we & ~old_we) begin
		if(ext_c_sel) ext_c <= cpu_dout;
		if(ext_d_sel) ext_d <= cpu_dout;
	end

	if(reset) ext_dis <= opt_ext_off;
end


////////////////////  ASIC PORTS  ///////////////////
reg  [7:0] brdr;
wire       ear_out  = brdr[4];
wire       mic_out  = 0; // brdr[3]; it seems not used in SAM Coupe.
assign     tape_out = brdr[3]; // karabas: MIC to the tape output (not in the mix, as MiSTer)

reg  [7:0] lmpr;
wire [4:0] page_ab  = lmpr[4:0];
wire       rom0_sel =~lmpr[5] & !addr[15:14];
wire       rom1_sel = lmpr[6] & &addr[15:14];
wire       ram_wp   = lmpr[7] & !addr[15:14];

reg  [7:0] hmpr;
wire [4:0] page_cd  = hmpr[4:0];
wire [1:0] mode3_hi = hmpr[6:5];
wire       ext_ram  = hmpr[7] &  addr[15];

wire       sid_sel  = (addr[7:0] == 212); // D4
wire       fdd_sel  = &addr[7:5] & ~addr[3]; // 224-231(E0-E7), 240-247(F0-F7)
wire       lptd_sel = (addr[7:0] == 232); // E8
wire       lpts_sel = (addr[7:0] == 233); // E9
//clut, hpen, lpen  = (addr[7:0] == 248); // F8
wire       stat_sel = (addr[7:0] == 249); // F9
wire       lmpr_sel = (addr[7:0] == 250); // FA
wire       hmpr_sel = (addr[7:0] == 251); // FB
//         vmpr_sel = (addr[7:0] == 252); // FC
wire       midi_sel = (addr[7:0] == 253); // FD
wire       kbdr_sel = (addr[7:0] == 254); // FE
wire       brdr_sel = (addr[7:0] == 254); // FE
//         attr_sel = (addr[7:0] == 255); // FF

always @(posedge clk_sys) begin
	reg old_we;

	if(reset) begin
		lmpr <= 0;
		hmpr <= 0;
		brdr <= 0;
	end else begin
		old_we <= port_we;
		if(port_we & ~old_we) begin
			if(brdr_sel) brdr <= cpu_dout;
			if(lmpr_sel) lmpr <= cpu_dout;
			if(hmpr_sel) hmpr <= cpu_dout;
		end
	end
end

reg [7:0] asic_dout;
always_comb begin
	casex({kbdr_sel, stat_sel, lmpr_sel, hmpr_sel, vid_sel, fdd_sel, kjoy_sel, lptd_sel | lpts_sel})
		'b1XXXXXXX: asic_dout = {soff, ~tape_in, 1'b0, hid_data};
		'b01XXXXXX: asic_dout = {key_data[7:5], ~INT_midi, ~INT_frame, 2'b11, ~INT_line};
		'b001XXXXX: asic_dout = lmpr;
		'b0001XXXX: asic_dout = hmpr;
		'b00001XXX: asic_dout = vid_dout;
		'b000001XX: asic_dout = fdd1_io ? fdd1_dout : fdd2_dout;
		'b0000001X: asic_dout = {2'b00, joystick_0[5:0] | joystick_1[5:0]};
		'b00000001: asic_dout = 0; // fake LPT port.
		'b00000000: asic_dout = 8'hFF;
	endcase
end

reg        INT_midi;
reg        midi_tx_r; // karabas: was midi_tx (now an output port)
assign     midi_tx = midi_tx_r;
always @(posedge clk_sys) begin
	reg       old_we;
	reg [8:0] tx_time;
	reg       available;

	if(reset) begin
		INT_midi <=0;
		tx_time <= 0;
		midi_tx_r <= 0;
		available <= 0;
	end else begin
		if(ce_1m) begin
			if(tx_time) begin
				tx_time <= tx_time - 1'd1;
				if(tx_time == 15) INT_midi <= 1;
			end else begin
				{INT_midi, midi_tx_r} <= 0;
				if(available) begin
					midi_tx_r <= 1;
					tx_time   <= 319;
					available <= 0;
				end
			end
		end

		old_we <= port_we;
		if(port_we & ~old_we & midi_sel) available <= 1;
	end
end

// karabas: the MIDI byte for a board UART (MiSTer had no MIDI line)
reg [7:0] midi_data_r;
reg       midi_wr_r;
assign    midi_data = midi_data_r;
assign    midi_wr   = midi_wr_r;
always @(posedge clk_sys) begin
	reg old_we;
	old_we    <= port_we;
	midi_wr_r <= port_we & ~old_we & midi_sel;
	if(port_we & ~old_we & midi_sel) midi_data_r <= cpu_dout;
end

////////////////////   AUDIO   ///////////////////
wire [7:0] psg_ch_l;
wire [7:0] psg_ch_r;
// karabas: tape_in is a port (MiSTer: wire tape_in = 0)

saa1099 psg
(
	.clk_sys(clk_sys),
	.ce(ce_psg),
	.rst_n(~reset),
	.cs_n((addr[7:0] != 255) | nIORQ),
	.a0(addr[8]),
	.wr_n(nWR),
	.din(cpu_dout),
	.out_l(psg_ch_l),
	.out_r(psg_ch_r)
);

wire [18:0] aud_l = {1'b0, psg_ch_l, psg_ch_l, 2'd0} + {1'b0, ear_out, mic_out, tape_in, 15'd0} + {vox_l,vox_l,2'd0} + sid_out;
wire [18:0] aud_r = {1'b0, psg_ch_r, psg_ch_r, 2'd0} + {1'b0, ear_out, mic_out, tape_in, 15'd0} + {vox_r,vox_r,2'd0} + sid_out;

assign audio_l = aud_l[18:3];
assign audio_r = aud_r[18:3];


reg [7:0] vox_l, vox_r;
always @(posedge clk_sys) begin
	reg old_we, old_stb;
	reg [7:0] data;

	if(reset) {vox_l, vox_r, old_stb, data} <= 0;
	else begin
		old_we <= port_we;
		if(port_we & ~old_we) begin
			if(lptd_sel) data <= cpu_dout;
			if(lpts_sel) begin
				if(~old_stb & cpu_dout[0]) vox_l <= data;
				if(old_stb & ~cpu_dout[0]) vox_r <= data;
				old_stb <= cpu_dout[0];
			end
		end
	end
end

// SID uses signed samples and requires special handling
softmuter sid_muter
(
	.clk_sys(clk_sys),
	.ce(ce_1m),

	.enable(sid_act),
	.vol_in({~sid_outraw[17], sid_outraw[16:0]}),
	.vol_out(sid_out)
);

wire [17:0] sid_out;
wire [17:0] sid_outraw = sid_sample; // karabas: the SID is outside (MiSTer sid_top not imported)
wire        sid_act    = sid_active;
assign sid_reset = reset;
assign sid_addr  = addr[12:8];
assign sid_wr    = port_we && sid_sel && video_mode; // disable in ZX mode
assign sid_wdata = cpu_dout;
assign sid_ce_1m = ce_1m;


////////////////////   VIDEO   ///////////////////
wire [18:0] vram_addr1;
wire [18:0] vram_addr2;
wire        vram_rd;
wire [15:0] vram_dout1;
wire [15:0] vram_dout2;
wire  [7:0] vid_dout;
wire        vid_sel;
wire        soff = (brdr[7] & video_mode[1]) | (turbo_boot & ~reset);
wire        INT_line;
wire        INT_frame;
wire        mem_contention;
wire        io_contention;

// karabas: explicit connections (MiSTer used .*), no scandoubler / hq2x / crop / gamma
video video
(
	.reset(reset),
	.CLK_VIDEO(clk_sys),
	.CE_PIXEL(ce_pix),
	.ce_6mp(ce_6mp),
	.ce_6mn(ce_6mn),
	.ce_24m(ce_24m),
	.addr(addr),
	.din(cpu_dout),
	.dout(vid_dout),
	.dout_en(vid_sel),
	.port_we(port_we),
	.mem_contention(mem_contention),
	.io_contention(io_contention),
	.INT_line(INT_line),
	.INT_frame(INT_frame),
	.vram_addr1(vram_addr1),
	.vram_addr2(vram_addr2),
	.vram_dout1(vram_dout1),
	.vram_dout2(vram_dout2),
	.vram_rd(vram_rd),
	.hq2x(1'b0),
	.scandoubler(1'b0),
	.gamma_bus(),
	.soff(soff),
	.video_mode(video_mode),
	.mode3_hi(mode3_hi),
	.midi_tx(midi_tx_r),
	.full_zx(opt_zx_speed == 1),
	.crop(1'b0),
	.VGA_R(vga_r),
	.VGA_G(vga_g),
	.VGA_B(vga_b),
	.VGA_VS(vga_vs),
	.VGA_HS(vga_hs),
	.VGA_DE(vga_de)
);

////////////////////   HID   /////////////////////
wire [11:1] Fn;
wire  [2:0] mod;
wire  [7:0] key_data;
reg         autostart;
keyboard kbd
(
	.reset(reset),
	.restart(rom0_sel & (addr == 0) & ~nMREQ & ~nRD),
	.clk_sys(clk_sys),
	.ps2_key(ps2_key),
	.addr(addr),
	.key_data(key_data),
	.autostart(autostart),
	.Fn(Fn),
	.mod(mod)
);

wire        kjoy_sel = (addr[7:0] == 'h1F);
wire  [4:0] hid_data = key_data[4:0] & mouse_data
	& (addr[12] ? 5'b11111 : ~{joystick_0[1],  joystick_0[0], joystick_0[2], joystick_0[3], joystick_0[4] | joystick_0[5]})
	& (addr[11] ? 5'b11111 : ~{joystick_1[4] | joystick_1[5], joystick_1[3], joystick_1[2], joystick_1[0],  joystick_1[1]});

wire  [4:0] mouse_data;
mouse mouse
(
	.clk_sys(clk_sys),
	.ce_6mp(ce_6mp),
	.reset(reset),
	.ps2_mouse(ps2_mouse),
	.rd(kbdr_sel & &addr[15:8] & nM1 & ~nIORQ & ~nRD),
	.dout(mouse_data)
);


///////////////////   FDC   ///////////////////
assign fdd_led = fdd1_io | fdd2_io; // karabas: MiSTer LED_USER = ioctl_download | fdd2_io

// FDD1
wire        fdd1_busy;
reg         fdd1_ready;
reg         fdd1_side;
wire        fdd1_io   = fdd_sel & ~addr[4] & ~nIORQ & nM1;
wire  [7:0] fdd1_dout;
reg         fdd1_wp;

always @(posedge clk_sys) begin
	reg old_wr;
	reg old_mounted;

	old_wr <= nWR;
	if(old_wr & ~nWR & fdd1_io) fdd1_side <= addr[2];

	old_mounted <= img_mounted[0];
	if(cold_reset) fdd1_ready <= 0;
		else if(~old_mounted & img_mounted[0]) {fdd1_ready, fdd1_wp} <= {1'b1, img_readonly};
end


wd1793 #(1) fdd1
(
	.clk_sys(clk_sys),
	.ce(cpu_n),
	.reset(reset),
	.io_en(fdd1_io & fdd1_ready),
	.rd(~nRD),
	.wr(~nWR),
	.addr(addr[1:0]),
	.din(cpu_dout),
	.dout(fdd1_dout),
	.drq(),
	.intrq(),
	.busy(),

	.img_mounted(img_mounted[0]),
	.img_size(img_size[19:0]),
	.sd_lba(sd_lba1),
	.sd_rd(sd_rd[0]),
	.sd_wr(sd_wr[0]),
	.sd_ack(sd_ack[0]),
	.sd_buff_addr(sd_buff_addr),
	.sd_buff_dout(sd_buff_dout),
	.sd_buff_din(sd_buff_din1),
	.sd_buff_wr(sd_buff_wr),

	.wp(fdd1_wp),

	.size_code(3'd4),
	.layout(img_layout),
	.side(fdd1_side),
	.ready(fdd1_ready),
	.prepare(fdd1_busy),

	.input_active(1'b0),
	.input_addr(20'd0),
	.input_data(8'd0),
	.input_wr(1'b0),
	.buff_addr(),
	.buff_read(),
	.buff_din(8'd0)
);

always @(posedge clk_sys) begin
	reg old_busy;
	reg [19:0] counter; // karabas: was integer (1000000 fits 20 bits)

	if(reset) begin
		autostart <= 0;
		counter   <= 0;
	end else begin
		old_busy <= fdd1_busy;
		if(old_busy & ~fdd1_busy & fdd1_ready) begin
			autostart <= 1;
			counter   <= 1000000;
		end else if(ce_6mp && counter) begin
			counter   <= counter - 1'd1;
			if(counter == 1) autostart <= 0;
		end
	end
end



// FDD2
reg         fdd2_ready;
reg         fdd2_side;
wire        fdd2_io   = fdd_sel & addr[4] & ~nIORQ & nM1;
wire  [7:0] fdd2_dout;
reg         fdd2_wp;

always @(posedge clk_sys) begin
	reg old_wr;
	reg old_mounted;

	old_wr <= nWR;
	if(old_wr & ~nWR & fdd2_io) fdd2_side <= addr[2];

	old_mounted <= img_mounted[1];
	if(cold_reset) fdd2_ready <= 0;
		else if(~old_mounted & img_mounted[1]) {fdd2_ready, fdd2_wp} <= {1'b1, img_readonly};
end

wd1793 #(1, 0) fdd2 // karabas: EDSK=0 (MGT / IMG only): EDSK costs ~2600 LUT + 7 RAMB16 per drive (user 2026-11-28)
(
	.clk_sys(clk_sys),
	.ce(cpu_n),
	.reset(reset),
	.io_en(fdd2_io & fdd2_ready),
	.rd(~nRD),
	.wr(~nWR),
	.addr(addr[1:0]),
	.din(cpu_dout),
	.dout(fdd2_dout),
	.drq(),
	.intrq(),
	.busy(),

	.img_mounted(img_mounted[1]),
	.img_size(img_size[39:20]),
	.sd_lba(sd_lba2),
	.sd_rd(sd_rd[1]),
	.sd_wr(sd_wr[1]),
	.sd_ack(sd_ack[1]),
	.sd_buff_addr(sd_buff_addr),
	.sd_buff_dout(sd_buff_dout),
	.sd_buff_din(sd_buff_din2),
	.sd_buff_wr(sd_buff_wr),

	.wp(fdd2_wp),

	.size_code(3'd4),
	.layout(img_layout),
	.side(fdd2_side),
	.ready(fdd2_ready),
	.prepare(),

	.input_active(1'b0),
	.input_addr(20'd0),
	.input_data(8'd0),
	.input_wr(1'b0),
	.buff_addr(),
	.buff_read(),
	.buff_din(8'd0)
);

endmodule

module softmuter
(
	input         clk_sys,
	input         ce,

	input         enable,
	input  [17:0] vol_in,
	output [17:0] vol_out
);

reg [17:0] att = '1;
assign vol_out = (vol_in > att) ? vol_in - att : 18'd0;

always @(posedge clk_sys) begin
	if(ce) begin
		if( enable &&   att) att <= att - 1'd1;
		if(~enable && ~&att) att <= att + 1'd1;
	end
end

endmodule
