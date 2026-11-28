module video (
	reset,
	CLK_VIDEO,
	CE_PIXEL,
	ce_6mp,
	ce_6mn,
	ce_24m,
	addr,
	din,
	dout,
	dout_en,
	port_we,
	mem_contention,
	io_contention,
	INT_line,
	INT_frame,
	vram_addr1,
	vram_addr2,
	vram_dout1,
	vram_dout2,
	vram_rd,
	hq2x,
	scandoubler,
	gamma_bus,
	soff,
	video_mode,
	mode3_hi,
	midi_tx,
	full_zx,
	crop,
	VGA_R,
	VGA_G,
	VGA_B,
	VGA_VS,
	VGA_HS,
	VGA_DE
);
	reg _sv2v_0;
	input reset;
	input CLK_VIDEO;
	output wire CE_PIXEL;
	input ce_6mp;
	input ce_6mn;
	input ce_24m;
	input [15:0] addr;
	input [7:0] din;
	output wire [7:0] dout;
	output wire dout_en;
	input port_we;
	output wire mem_contention;
	output wire io_contention;
	output reg INT_line;
	output reg INT_frame;
	output wire [18:0] vram_addr1;
	output wire [18:0] vram_addr2;
	input [15:0] vram_dout1;
	input [15:0] vram_dout2;
	output reg vram_rd;
	input hq2x;
	input scandoubler;
	inout [21:0] gamma_bus;
	input soff;
	output wire [1:0] video_mode;
	input [1:0] mode3_hi;
	input midi_tx;
	input full_zx;
	input crop;
	output wire [7:0] VGA_R;
	output wire [7:0] VGA_G;
	output wire [7:0] VGA_B;
	output wire VGA_VS;
	output wire VGA_HS;
	output wire VGA_DE;
	reg [8:0] hc = 0;
	assign io_contention = |hc[2:0];
	reg fetch;
	reg [6:0] vmpr;
	wire [1:0] mode = vmpr[6:5];
	assign mem_contention = |{(fetch | ((!mode & !full_zx) & hc[6])) & hc[2], hc[1:0]};
	reg [18:0] vaddr1;
	assign vram_addr1 = vaddr1;
	reg [18:0] vaddr2;
	assign vram_addr2 = vaddr2;
	reg HBlank;
	reg HSync;
	reg VBlank;
	reg VSync;
	reg [7:0] attr;
	reg [31:0] shift;
	reg [4:0] flashcnt;
	reg paper;
	reg [8:0] vc = 0;
	wire [4:0] col = {~hc[7], hc[6:3]};
	reg [7:0] lpen;
	reg [7:0] hpen;
	reg [3:0] border;
	reg mode512;
	reg [7:0] INT_line_no = 255;
	reg [7:0] brdr;
	wire [3:0] border_color = {brdr[5], brdr[2:0]};
	reg [111:0] clut;
	reg [111:0] clut_raw;
	reg [3:0] index;
	reg [1:0] m3_idx;
	wire [4:0] page = vmpr[4:0];
	always @(posedge CLK_VIDEO) begin : sv2v_autoblock_1
		reg m512;
		INT_line <= (((hc >= 3) & (hc < 132)) & (INT_line_no < 192)) & (INT_line_no == vc);
		INT_frame <= ((hc >= 3) & (hc < 132)) & (vc == 244);
		if (ce_6mp) begin
			if (~HBlank && ~VBlank)
				m512 <= m512 | (mode == 2);
			if (hc == 383) begin
				hc <= 0;
				if (vc == 311) begin
					vc <= 0;
					flashcnt <= flashcnt + 1'd1;
				end
				else
					vc <= vc + 1'd1;
				if (vc == 240) begin
					mode512 <= m512;
					m512 <= 0;
				end
			end
			else
				hc <= hc + 1'd1;
			if (mode == 2)
				shift <= shift << 2;
		end
		if (ce_6mn) begin
			if (hc == 51) begin
				HSync <= 1;
				if (vc == 240)
					VSync <= 1;
				if (vc == 244)
					VSync <= 0;
			end
			if (hc == 80)
				HSync <= 0;
			if (crop) begin
				if (hc == 13)
					HBlank <= 1;
				if (hc == 131)
					HBlank <= 0;
			end
			else begin
				if (hc == 44)
					HBlank <= 1;
				if (hc == 100)
					HBlank <= 0;
			end
			if (hc == 100) begin
				if (vc == 226)
					VBlank <= 1;
				if (vc == 274)
					VBlank <= 0;
			end
			case (mode)
				0, 1: shift <= shift << 1;
				2: shift <= shift << 2;
				3: shift <= shift << 4;
			endcase
			if (!hc)
				fetch <= 0;
			if (((hc >= 128) & (vc < 192)) & !hc[2:0]) begin
				fetch <= ~soff;
				if (~soff) begin
					vram_rd <= ~vram_rd;
					case (mode)
						0: {vaddr1, vaddr2} <= {page, 1'b0, vc[7:6], vc[2:0], vc[5:3], col, page, 4'b0110, vc[7:3], col};
						1: {vaddr1, vaddr2} <= {page, 1'b0, vc[7:0], col, page, 1'b1, vc[7:0], col};
						2, 3: {vaddr1, vaddr2} <= {page[4:1], vc[7:0], col, 2'b00, page[4:1], vc[7:0], col, 2'b10};
					endcase
				end
			end
			if (!hc[2:0]) begin
				paper <= fetch;
				shift <= {vram_dout1[7:0], vram_dout1[15:8], vram_dout2[7:0], vram_dout2[15:8]};
				attr <= (fetch ? vram_dout2[7:0] : 8'hff);
				clut <= clut_raw;
			end
			if (~io_contention) begin
				lpen <= {{5 {paper}} & col, 1'b0, midi_tx, index[0]};
				hpen <= (soff | (vc > 192) ? 8'd192 : vc[7:0]);
				border <= border_color;
				m3_idx <= mode3_hi;
			end
		end
	end
	always @(*) begin
		if (_sv2v_0)
			;
		casex ({paper, mode})
			'b0xx: index = border;
			'b10x: index = (shift[31] ^ (attr[7] & flashcnt[4]) ? {attr[6], attr[2:0]} : {attr[6], attr[5:3]});
			'b110: index = {m3_idx, shift[30], shift[31]};
			'b111: index = shift[31:28];
		endcase
	end
	wire I;
	wire [1:0] R;
	wire [1:0] G;
	wire [1:0] B;
	assign {G[1], R[1], B[1], I, G[0], R[0], B[0]} = (soff ? 7'b0000000 : clut[(15 - index) * 7+:7]);
	assign CE_PIXEL = ce_6mp | (mode512 & ce_6mn);
	assign VGA_R = {R, R[1], I, R, R[1], I};
	assign VGA_G = {G, G[1], I, G, G[1], I};
	assign VGA_B = {B, B[1], I, B, B[1], I};
	assign VGA_HS = HSync;
	assign VGA_VS = VSync;
	assign VGA_DE = ~(HBlank | VBlank);
	wire attr_sel = addr[7:0] == 255;
	wire hpen_sel = addr[8:0] == 504;
	wire lpen_sel = addr[8:0] == 248;
	wire vmpr_sel = addr[7:0] == 252;
	assign dout_en = ((vmpr_sel | attr_sel) | lpen_sel) | hpen_sel;
	reg [7:0] port_data;
	assign dout = port_data;
	assign video_mode = mode;
	wire clut_sel = addr[7:0] == 248;
	wire intl_sel = addr[7:0] == 249;
	wire brdr_sel = addr[7:0] == 254;
	always @(posedge CLK_VIDEO)
		if (reset)
			vmpr <= 0;
		else if (port_we) begin
			if (vmpr_sel)
				vmpr <= din[6:0];
			if (clut_sel)
				clut_raw[(15 - addr[11:8]) * 7+:7] <= din[6:0];
			if (intl_sel)
				INT_line_no <= din;
			if (brdr_sel)
				brdr <= din;
		end
	always @(*) begin
		if (_sv2v_0)
			;
		casex ({vmpr_sel, attr_sel, lpen_sel, hpen_sel})
			'b1xxx: port_data = {1'b1, vmpr};
			'b1xx: port_data = attr;
			'b1x: port_data = lpen;
			'b1: port_data = hpen;
			'b0: port_data = 0;
		endcase
	end
	initial _sv2v_0 = 0;
endmodule
`default_nettype none
module saa1099 (
	clk_sys,
	ce,
	rst_n,
	cs_n,
	a0,
	wr_n,
	din,
	out_l,
	out_r
);
	input clk_sys;
	input ce;
	input rst_n;
	input cs_n;
	input a0;
	input wr_n;
	input [7:0] din;
	output wire [7:0] out_l;
	output wire [7:0] out_r;
	reg [7:0] amplit0;
	reg [7:0] amplit1;
	reg [7:0] amplit2;
	reg [7:0] amplit3;
	reg [7:0] amplit4;
	reg [7:0] amplit5;
	reg [7:0] freq0;
	reg [7:0] freq1;
	reg [7:0] freq2;
	reg [7:0] freq3;
	reg [7:0] freq4;
	reg [7:0] freq5;
	reg [7:0] oct10;
	reg [7:0] oct32;
	reg [7:0] oct54;
	reg [7:0] freqenable;
	reg [7:0] noiseenable;
	reg [7:0] noisegen;
	reg [7:0] envelope0;
	reg [7:0] envelope1;
	reg [7:0] ctrl;
	reg [4:0] addr;
	wire rst = ~rst_n | ctrl[1];
	reg wr;
	always @(posedge clk_sys) begin : sv2v_autoblock_1
		reg old_wr;
		old_wr <= wr_n;
		wr <= 0;
		if (~rst_n) begin
			addr <= 0;
			{amplit0, amplit1, amplit2, amplit3, amplit4, amplit5} <= 0;
			{freq0, freq1, freq2, freq3, freq4, freq5} <= 0;
			{oct10, oct32, oct54} <= 0;
			{freqenable, noiseenable, noisegen} <= 0;
			{envelope0, envelope1} <= 0;
			ctrl <= 0;
		end
		else if ((!cs_n & old_wr) & !wr_n) begin
			wr <= 1;
			if (a0)
				addr <= din[4:0];
			else
				case (addr)
					'h0: amplit0 <= din;
					'h1: amplit1 <= din;
					'h2: amplit2 <= din;
					'h3: amplit3 <= din;
					'h4: amplit4 <= din;
					'h5: amplit5 <= din;
					'h8: freq0 <= din;
					'h9: freq1 <= din;
					'ha: freq2 <= din;
					'hb: freq3 <= din;
					'hc: freq4 <= din;
					'hd: freq5 <= din;
					'h10: oct10 <= din;
					'h11: oct32 <= din;
					'h12: oct54 <= din;
					'h14: freqenable <= din;
					'h15: noiseenable <= din;
					'h16: noisegen <= din;
					'h18: envelope0 <= din;
					'h19: envelope1 <= din;
					'h1c: ctrl <= din;
				endcase
		end
	end
	wire [21:0] out0;
	saa1099_triplet top(
		.rst(rst),
		.clk_sys(clk_sys),
		.ce(ce),
		.vol({amplit0, amplit1, amplit2}),
		.env(envelope0),
		.freq({freq0, freq1, freq2}),
		.octave({oct10[2:0], oct10[6:4], oct32[2:0]}),
		.freq_en(freqenable[2:0]),
		.noise_en(noiseenable[2:0]),
		.noise_freq(noisegen[1:0]),
		.wr_addr((wr & a0) & (din[4:0] == 'h18)),
		.wr_data((wr & !a0) & (addr == 'h18)),
		.out(out0)
	);
	wire [21:0] out1;
	saa1099_triplet bottom(
		.rst(rst),
		.clk_sys(clk_sys),
		.ce(ce),
		.vol({amplit3, amplit4, amplit5}),
		.env(envelope1),
		.freq({freq3, freq4, freq5}),
		.octave({oct32[6:4], oct54[2:0], oct54[6:4]}),
		.freq_en(freqenable[5:3]),
		.noise_en(noiseenable[5:3]),
		.noise_freq(noisegen[5:4]),
		.wr_addr((wr & a0) & (din[4:0] == 'h19)),
		.wr_data((wr & !a0) & (addr == 'h19)),
		.out(out1)
	);
	saa1099_output_mixer outmix_l(
		.clk_sys(clk_sys),
		.ce(ce),
		.en(ctrl[0]),
		.in0(out0[10:0]),
		.in1(out1[10:0]),
		.out(out_l)
	);
	saa1099_output_mixer outmix_r(
		.clk_sys(clk_sys),
		.ce(ce),
		.en(ctrl[0]),
		.in0(out0[21:11]),
		.in1(out1[21:11]),
		.out(out_r)
	);
endmodule
module saa1099_triplet (
	rst,
	clk_sys,
	ce,
	vol,
	env,
	freq,
	octave,
	freq_en,
	noise_en,
	noise_freq,
	wr_addr,
	wr_data,
	out
);
	input rst;
	input clk_sys;
	input ce;
	input [23:0] vol;
	input [7:0] env;
	input [23:0] freq;
	input [8:0] octave;
	input [2:0] freq_en;
	input [2:0] noise_en;
	input [1:0] noise_freq;
	input wr_addr;
	input wr_data;
	output wire [21:0] out;
	wire tone0;
	wire tone1;
	wire tone2;
	wire noise;
	wire pulse_noise;
	wire pulse_envelope;
	wire [17:0] out0;
	wire [17:0] out1;
	wire [17:0] out2;
	saa1099_tone freq_gen0(
		.rst(rst),
		.clk_sys(clk_sys),
		.ce(ce),
		.out(tone0),
		.octave(octave[6+:3]),
		.freq(freq[16+:8]),
		.pulse(pulse_noise)
	);
	saa1099_tone freq_gen1(
		.rst(rst),
		.clk_sys(clk_sys),
		.ce(ce),
		.out(tone1),
		.octave(octave[3+:3]),
		.freq(freq[8+:8]),
		.pulse(pulse_envelope)
	);
	saa1099_tone freq_gen2(
		.rst(rst),
		.clk_sys(clk_sys),
		.ce(ce),
		.out(tone2),
		.octave(octave[0+:3]),
		.freq(freq[0+:8]),
		.pulse()
	);
	saa1099_noise noise_gen(
		.rst(rst),
		.clk_sys(clk_sys),
		.ce(ce),
		.pulse_noise(pulse_noise),
		.noise_freq(noise_freq),
		.out(noise)
	);
	saa1099_amp amp0(
		.rst(rst),
		.clk_sys(clk_sys),
		.noise(noise),
		.wr_addr(wr_addr),
		.wr_data(wr_data),
		.pulse_envelope(pulse_envelope),
		.mixmode({noise_en[0], freq_en[0]}),
		.tone(tone0),
		.envreg(0),
		.vol(vol[16+:8]),
		.out(out0)
	);
	saa1099_amp amp1(
		.rst(rst),
		.clk_sys(clk_sys),
		.noise(noise),
		.wr_addr(wr_addr),
		.wr_data(wr_data),
		.pulse_envelope(pulse_envelope),
		.mixmode({noise_en[1], freq_en[1]}),
		.tone(tone1),
		.envreg(0),
		.vol(vol[8+:8]),
		.out(out1)
	);
	saa1099_amp amp2(
		.rst(rst),
		.clk_sys(clk_sys),
		.noise(noise),
		.wr_addr(wr_addr),
		.wr_data(wr_data),
		.pulse_envelope(pulse_envelope),
		.mixmode({noise_en[2], freq_en[2]}),
		.tone(tone2),
		.envreg(env),
		.vol(vol[0+:8]),
		.out(out2)
	);
	assign out[10:0] = ({2'b00, out0[8:0]} + {2'b00, out1[8:0]}) + {2'b00, out2[8:0]};
	assign out[21:11] = ({2'b00, out0[17:9]} + {2'b00, out1[17:9]}) + {2'b00, out2[17:9]};
endmodule
module saa1099_tone (
	rst,
	clk_sys,
	ce,
	octave,
	freq,
	out,
	pulse
);
	input rst;
	input clk_sys;
	input ce;
	input [2:0] octave;
	input [7:0] freq;
	output reg out;
	output reg pulse;
	wire [16:0] fcount = ((17'd511 - freq) << (4'd8 - octave)) - 1'd1;
	always @(posedge clk_sys) begin : sv2v_autoblock_1
		reg [16:0] count;
		pulse <= 0;
		if (rst) begin
			count <= fcount;
			out <= 0;
		end
		else if (ce) begin
			if (!count) begin
				count <= fcount;
				pulse <= 1;
				out <= ~out;
			end
			else
				count <= count - 1'd1;
		end
	end
endmodule
module saa1099_noise (
	rst,
	clk_sys,
	ce,
	pulse_noise,
	noise_freq,
	out
);
	input rst;
	input clk_sys;
	input ce;
	input pulse_noise;
	input [1:0] noise_freq;
	output wire out;
	reg [16:0] lfsr = 0;
	wire [16:0] new_lfsr = {(lfsr[0] ^ lfsr[2]) ^ !lfsr, lfsr[16:1]};
	wire [10:0] fcount = (11'd256 << noise_freq) - 1'b1;
	always @(posedge clk_sys) begin : sv2v_autoblock_1
		reg [10:0] count;
		if (rst)
			count <= fcount;
		else if (noise_freq != 3) begin
			if (ce) begin
				if (!count) begin
					count <= fcount;
					lfsr <= new_lfsr;
				end
				else
					count <= count - 1'd1;
			end
		end
		else if (pulse_noise)
			lfsr <= new_lfsr;
	end
	assign out = lfsr[0];
endmodule
module saa1099_amp (
	rst,
	clk_sys,
	envreg,
	mixmode,
	tone,
	noise,
	wr_addr,
	wr_data,
	pulse_envelope,
	vol,
	out
);
	reg _sv2v_0;
	input rst;
	input clk_sys;
	input [7:0] envreg;
	input [1:0] mixmode;
	input tone;
	input noise;
	input wr_addr;
	input wr_data;
	input pulse_envelope;
	input [7:0] vol;
	output reg [17:0] out;
	wire [0:7] phases = 8'h0c;
	wire [31:0] env = 32'h0588eecc;
	wire [255:0] levels = 256'h0000000000000000fffffffffffffffffedcba98765432100123456789abcdef;
	reg [2:0] shape;
	reg stereo;
	wire resolution = envreg[4];
	wire enable = envreg[7];
	reg [3:0] counter;
	reg phase;
	wire [3:0] mask = {3'b000, resolution};
	always @(posedge clk_sys) begin : sv2v_autoblock_1
		reg clock;
		reg new_data;
		if (rst | ~enable) begin
			new_data <= 0;
			stereo <= envreg[0];
			shape <= envreg[3:1];
			clock <= envreg[5];
			phase <= 0;
			counter <= 0;
		end
		else begin
			if (wr_data)
				new_data <= 1;
			if ((clock ? wr_addr : pulse_envelope)) begin
				counter <= (counter + resolution) + 1'd1;
				if ((counter | mask) == 15) begin
					if (phase >= phases[shape]) begin
						if (~shape[0])
							counter <= 15;
						if (new_data | shape[0]) begin
							new_data <= 0;
							stereo <= envreg[0];
							shape <= envreg[3:1];
							clock <= envreg[5];
							phase <= 0;
							if (new_data)
								counter <= 0;
						end
					end
					else
						phase <= 1;
				end
			end
		end
	end
	wire [3:0] env_l = levels[(((3 - env[(((7 - shape) * 2) + (1 - phase)) * 2+:2]) * 16) + (15 - counter)) * 4+:4] & ~mask;
	wire [3:0] env_r = (stereo ? (4'd15 & ~mask) - env_l : env_l);
	reg [1:0] outmix;
	always @(*) begin
		if (_sv2v_0)
			;
		case (mixmode)
			0: outmix <= 0;
			1: outmix <= {tone, 1'b0};
			2: outmix <= {noise, 1'b0};
			3: outmix <= {tone & ~noise, tone & noise};
		endcase
	end
	wire [8:0] vol_mix_l = {vol[3:1], vol[0] & ~enable, 5'b00000} >> outmix[0];
	wire [8:0] vol_mix_r = {vol[7:5], vol[4] & ~enable, 5'b00000} >> outmix[0];
	wire [8:0] env_out_l;
	wire [8:0] env_out_r;
	saa1099_mul_env mod_l(
		.vol(vol_mix_l[8:4]),
		.env(env_l),
		.out(env_out_l)
	);
	saa1099_mul_env mod_r(
		.vol(vol_mix_r[8:4]),
		.env(env_r),
		.out(env_out_r)
	);
	always @(*) begin
		if (_sv2v_0)
			;
		case ({enable, outmix})
			'b100, 'b101: out = {env_out_r, env_out_l};
			'b1, 'b10: out = {vol_mix_r, vol_mix_l};
			default: out = 0;
		endcase
	end
	initial _sv2v_0 = 0;
endmodule
module saa1099_mul_env (
	vol,
	env,
	out
);
	input [4:0] vol;
	input [3:0] env;
	output wire [8:0] out;
	assign out = (((env[0] ? vol : 9'd0) + (env[1] ? {vol, 1'b0} : 9'd0)) + (env[2] ? {vol, 2'b00} : 9'd0)) + (env[3] ? {vol, 3'b000} : 9'd0);
endmodule
module saa1099_output_mixer (
	clk_sys,
	ce,
	en,
	in0,
	in1,
	out
);
	input clk_sys;
	input ce;
	input en;
	input [10:0] in0;
	input [10:0] in1;
	output reg [7:0] out;
	wire [17:0] o = 18'd91 * ({1'b0, in0} + {1'b0, in1});
	always @(posedge clk_sys) begin : sv2v_autoblock_1
		reg ced;
		ced <= ce;
		if (ced)
			out <= (~en ? 8'h00 : o[17:10]);
	end
endmodule
module keyboard (
	reset,
	restart,
	clk_sys,
	ps2_key,
	addr,
	key_data,
	autostart,
	Fn,
	mod
);
	input reset;
	input restart;
	input clk_sys;
	input [10:0] ps2_key;
	input [15:0] addr;
	output wire [7:0] key_data;
	input autostart;
	output reg [11:1] Fn = 0;
	output reg [2:0] mod = 0;
	reg [7:0] keys [8:0];
	wire [7:0] kcode = {ps2_key[7:0]};
	wire release_btn = ~ps2_key[9];
	assign key_data = (((((((({8 {addr[8]}} | keys[0]) & ({8 {addr[9]}} | keys[1])) & ({8 {addr[10]}} | keys[2])) & ({8 {addr[11]}} | keys[3])) & ({8 {addr[12]}} | keys[4])) & ({8 {addr[13]}} | keys[5])) & ({8 {addr[14]}} | keys[6])) & ({8 {addr[15]}} | keys[7])) & ({8 {~&addr[15:8]}} | keys[8]);
	wire anykey = &((((((((keys[0] & keys[1]) & keys[2]) & keys[3]) & keys[4]) & keys[5]) & keys[6]) & keys[7]) & keys[8]);
	wire shift = mod[0];
	reg old_reset = 0;
	always @(posedge clk_sys) begin : sv2v_autoblock_1
		reg auto_en;
		reg old_anykey;
		reg old_auto;
		reg old_sw;
		reg mode;
		reg old_stb;
		old_sw <= mod[2] & mod[0];
		if ((~old_sw & mod[2]) & mod[0])
			mode <= ~mode;
		old_anykey <= anykey;
		old_auto <= autostart;
		if (restart)
			auto_en <= 1;
		else if (old_anykey & ~anykey)
			auto_en <= 0;
		if ((~old_auto & autostart) & auto_en)
			keys[2][7] <= 0;
		if (old_auto & ~autostart)
			keys[2][7] <= 1;
		old_stb <= ps2_key[10];
		old_reset <= reset;
		if ((~old_reset & reset) | ((~old_sw & mod[2]) & mod[0])) begin
			if (reset)
				mode <= 0;
			keys[0] <= 'hff;
			keys[1] <= 'hff;
			keys[2] <= 'hff;
			keys[3] <= 'hff;
			keys[4] <= 'hff;
			keys[5] <= 'hff;
			keys[6] <= 'hff;
			keys[7] <= 'hff;
			keys[8] <= 'hff;
		end
		else if (old_stb != ps2_key[10]) begin
			case (kcode)
				8'h59: mod[0] <= ~release_btn;
				8'h11: mod[1] <= ~release_btn;
				8'h14: mod[2] <= ~release_btn;
				8'h05: Fn[1] <= ~release_btn;
				8'h06: Fn[2] <= ~release_btn;
				8'h04: Fn[3] <= ~release_btn;
				8'h0c: Fn[4] <= ~release_btn;
				8'h03: Fn[5] <= ~release_btn;
				8'h0b: Fn[6] <= ~release_btn;
				8'h83: Fn[7] <= ~release_btn;
				8'h0a: Fn[8] <= ~release_btn;
				8'h01: Fn[9] <= ~release_btn;
				8'h09: Fn[10] <= ~release_btn;
				8'h78: Fn[11] <= ~release_btn;
			endcase
			case (kcode)
				8'h12: keys[0][0] <= release_btn;
				8'h1a: keys[0][1] <= release_btn;
				8'h22: keys[0][2] <= release_btn;
				8'h21: keys[0][3] <= release_btn;
				8'h2a: keys[0][4] <= release_btn;
				8'h1c: keys[1][0] <= release_btn;
				8'h1b: keys[1][1] <= release_btn;
				8'h23: keys[1][2] <= release_btn;
				8'h2b: keys[1][3] <= release_btn;
				8'h34: keys[1][4] <= release_btn;
				8'h15: keys[2][0] <= release_btn;
				8'h1d: keys[2][1] <= release_btn;
				8'h24: keys[2][2] <= release_btn;
				8'h2d: keys[2][3] <= release_btn;
				8'h2c: keys[2][4] <= release_btn;
				8'h16: keys[3][0] <= release_btn;
				8'h1e: keys[3][1] <= release_btn;
				8'h26: keys[3][2] <= release_btn;
				8'h25: keys[3][3] <= release_btn;
				8'h2e: keys[3][4] <= release_btn;
				8'h4d: keys[5][0] <= release_btn;
				8'h44: keys[5][1] <= release_btn;
				8'h43: keys[5][2] <= release_btn;
				8'h3c: keys[5][3] <= release_btn;
				8'h35: keys[5][4] <= release_btn;
				8'h5a: keys[6][0] <= release_btn;
				8'h4b: keys[6][1] <= release_btn;
				8'h42: keys[6][2] <= release_btn;
				8'h3b: keys[6][3] <= release_btn;
				8'h33: keys[6][4] <= release_btn;
				8'h29: keys[7][0] <= release_btn;
				8'h11: keys[7][1] <= release_btn;
				8'h3a: keys[7][2] <= release_btn;
				8'h31: keys[7][3] <= release_btn;
				8'h32: keys[7][4] <= release_btn;
			endcase
			if (mode)
				case (kcode)
					8'h45:
						if (shift) begin
							keys[7][1] <= release_btn;
							keys[4][1] <= release_btn;
						end
						else
							keys[4][0] <= release_btn;
					8'h46:
						if (shift) begin
							keys[7][1] <= release_btn;
							keys[4][2] <= release_btn;
						end
						else
							keys[4][1] <= release_btn;
					8'h3e:
						if (shift) begin
							keys[7][1] <= release_btn;
							keys[4][6] <= release_btn;
						end
						else
							keys[4][2] <= release_btn;
					8'h3d:
						if (shift) begin
							keys[7][1] <= release_btn;
							keys[4][4] <= release_btn;
						end
						else
							keys[4][3] <= release_btn;
					8'h36:
						if (shift) begin
							keys[7][1] <= release_btn;
							keys[4][0] <= release_btn;
						end
						else
							keys[4][4] <= release_btn;
					8'h6b: begin
						keys[0][0] <= release_btn;
						keys[3][4] <= release_btn;
					end
					8'h72: begin
						keys[0][0] <= release_btn;
						keys[4][4] <= release_btn;
					end
					8'h75: begin
						keys[0][0] <= release_btn;
						keys[4][3] <= release_btn;
					end
					8'h74: begin
						keys[0][0] <= release_btn;
						keys[4][2] <= release_btn;
					end
					8'h66: begin
						keys[0][0] <= release_btn;
						keys[4][0] <= release_btn;
					end
					8'h58: begin
						keys[0][0] <= release_btn;
						keys[3][1] <= release_btn;
					end
					8'h76: begin
						keys[0][0] <= release_btn;
						keys[7][0] <= release_btn;
					end
					8'h49: begin
						keys[7][1] <= release_btn;
						if (shift)
							keys[2][4] <= release_btn;
						else
							keys[7][2] <= release_btn;
					end
					8'h41: begin
						keys[7][1] <= release_btn;
						if (shift)
							keys[2][3] <= release_btn;
						else
							keys[7][3] <= release_btn;
					end
					8'h4a: begin
						keys[7][1] <= release_btn;
						if (shift)
							keys[0][3] <= release_btn;
						else
							keys[0][4] <= release_btn;
					end
					8'h4c: begin
						keys[7][1] <= release_btn;
						if (shift)
							keys[0][1] <= release_btn;
						else
							keys[5][1] <= release_btn;
					end
					8'h52: begin
						keys[7][1] <= release_btn;
						if (shift)
							keys[4][3] <= release_btn;
						else
							keys[5][0] <= release_btn;
					end
					8'h54: begin
						keys[7][1] <= release_btn;
						keys[4][2] <= release_btn;
					end
					8'h5b: begin
						keys[7][1] <= release_btn;
						keys[4][1] <= release_btn;
					end
					8'h4e: begin
						keys[7][1] <= release_btn;
						if (shift)
							keys[4][0] <= release_btn;
						else
							keys[6][3] <= release_btn;
					end
					8'h55: begin
						keys[7][1] <= release_btn;
						if (shift)
							keys[6][2] <= release_btn;
						else
							keys[6][1] <= release_btn;
					end
					8'h0e: begin
						keys[7][1] <= release_btn;
						keys[4][3] <= release_btn;
					end
					8'h5d: begin
						keys[7][1] <= release_btn;
						keys[7][4] <= release_btn;
					end
					default:
						;
				endcase
			else
				case (kcode)
					8'h45:
						if (shift) begin
							keys[0][0] <= release_btn;
							keys[4][1] <= release_btn;
						end
						else
							keys[4][0] <= release_btn;
					8'h46:
						if (shift) begin
							keys[0][0] <= release_btn;
							keys[4][2] <= release_btn;
						end
						else
							keys[4][1] <= release_btn;
					8'h3e:
						if (shift) begin
							keys[0][0] <= release_btn;
							keys[4][6] <= release_btn;
						end
						else
							keys[4][2] <= release_btn;
					8'h3d:
						if (shift) begin
							keys[0][0] <= release_btn;
							keys[4][4] <= release_btn;
						end
						else
							keys[4][3] <= release_btn;
					8'h36:
						if (shift) begin
							keys[0][0] <= release_btn;
							keys[4][0] <= release_btn;
						end
						else
							keys[4][4] <= release_btn;
					8'h05: keys[0][5] <= release_btn;
					8'h06: keys[0][6] <= release_btn;
					8'h04: keys[0][7] <= release_btn;
					8'h0c: keys[1][5] <= release_btn;
					8'h03: keys[1][6] <= release_btn;
					8'h0b: keys[1][7] <= release_btn;
					8'h83: keys[2][5] <= release_btn;
					8'h0a: keys[2][6] <= release_btn;
					8'h01: keys[2][7] <= release_btn;
					8'h76: keys[3][5] <= release_btn;
					8'h0d: keys[3][6] <= release_btn;
					8'h58: keys[3][7] <= release_btn;
					8'h4e:
						if (shift) begin
							keys[0][0] <= release_btn;
							keys[5][5] <= release_btn;
						end
						else
							keys[4][5] <= release_btn;
					8'h55:
						if (shift)
							keys[5][5] <= release_btn;
						else
							keys[4][6] <= release_btn;
					8'h66: keys[4][7] <= release_btn;
					8'h0e: keys[5][5] <= release_btn;
					8'h52:
						if (shift) begin
							keys[0][0] <= release_btn;
							keys[4][3] <= release_btn;
						end
						else
							keys[5][6] <= release_btn;
					8'h09: keys[5][7] <= release_btn;
					8'h4c:
						if (shift)
							keys[6][6] <= release_btn;
						else
							keys[6][5] <= release_btn;
					8'h1f: keys[6][7] <= release_btn;
					8'h41: keys[7][5] <= release_btn;
					8'h49: keys[7][6] <= release_btn;
					8'h5d:
						if (shift) begin
							keys[7][1] <= release_btn;
							keys[4][1] <= release_btn;
						end
						else
							keys[7][7] <= release_btn;
					8'h14: keys[8][0] <= release_btn | mod[0];
					8'h75: keys[8][1] <= release_btn;
					8'h72: keys[8][2] <= release_btn;
					8'h6b: keys[8][3] <= release_btn;
					8'h74: keys[8][4] <= release_btn;
					8'h54: begin
						keys[7][1] <= release_btn;
						if (shift)
							keys[1][3] <= release_btn;
						else
							keys[2][3] <= release_btn;
					end
					8'h5b: begin
						keys[7][1] <= release_btn;
						if (shift)
							keys[1][4] <= release_btn;
						else
							keys[2][4] <= release_btn;
					end
					8'h4a:
						if (shift) begin
							keys[7][1] <= release_btn;
							keys[0][2] <= release_btn;
						end
						else begin
							keys[0][0] <= release_btn;
							keys[4][5] <= release_btn;
						end
					default:
						;
				endcase
		end
	end
endmodule
module mouse (
	clk_sys,
	ce_6mp,
	reset,
	ps2_mouse,
	rd,
	dout
);
	input clk_sys;
	input ce_6mp;
	input reset;
	input [24:0] ps2_mouse;
	input rd;
	output wire [4:0] dout;
	reg [3:0] data;
	assign dout = {1'b1, data};
	reg [3:0] button;
	reg [11:0] dx;
	reg [11:0] ldx;
	reg [11:0] dy;
	reg [11:0] ldy;
	wire [11:0] mdx = {{4 {ps2_mouse[4]}}, ps2_mouse[15:8]};
	wire [11:0] mdy = {{4 {ps2_mouse[5]}}, ps2_mouse[23:16]};
	wire [11:0] newdx = dx + mdx;
	wire [11:0] newdy = dy + mdy;
	reg [3:0] queue;
	always @(*)
		case ({~rd, queue})
			2: data = ~button;
			3: data = ldy[11:8];
			4: data = ldy[7:4];
			5: data = ldy[3:0];
			6: data = ldx[11:8];
			7: data = ldx[7:4];
			8: data = ldx[3:0];
			default: data = 'hf;
		endcase
	always @(posedge clk_sys) begin : sv2v_autoblock_1
		reg old_rd;
		reg [7:0] timout;
		reg old_stb;
		if (reset) begin
			dx <= 0;
			dy <= 0;
			button <= 0;
			queue <= 0;
			timout <= 0;
			old_rd <= 0;
		end
		else begin
			old_rd <= rd;
			if (old_rd & ~rd)
				queue <= (queue == 8 ? 4'd1 : queue + 1'd1);
			if (~old_rd & rd) begin
				timout <= 0;
				if (queue == 2) begin
					ldx <= dx;
					ldy <= dy;
				end
				if (queue == 8) begin
					dx <= dx - ldx;
					dy <= dy - ldy;
				end
			end
			else begin
				old_stb <= ps2_mouse[24];
				if (old_stb != ps2_mouse[24]) begin
					button <= ps2_mouse[2:0];
					dx <= (mdx[11] ? (dx[11] & ~newdx[11] ? 12'h800 : newdx) : (~dx[11] & newdx[11] ? 12'h7ff : newdx));
					dy <= (mdy[11] ? (dy[11] & ~newdy[11] ? 12'h800 : newdy) : (~dy[11] & newdy[11] ? 12'h7ff : newdy));
				end
				if (ce_6mp) begin
					if (timout < 181)
						timout <= timout + 1'd1;
					if (timout == 180)
						queue <= 0;
				end
			end
		end
	end
endmodule
module wd1793 (
	clk_sys,
	ce,
	reset,
	io_en,
	rd,
	wr,
	addr,
	din,
	dout,
	drq,
	intrq,
	busy,
	wp,
	size_code,
	layout,
	side,
	ready,
	img_mounted,
	img_size,
	prepare,
	sd_lba,
	sd_rd,
	sd_wr,
	sd_ack,
	sd_buff_addr,
	sd_buff_dout,
	sd_buff_din,
	sd_buff_wr,
	input_active,
	input_addr,
	input_data,
	input_wr,
	buff_addr,
	buff_read,
	buff_din
);
	parameter RWMODE = 0;
	parameter EDSK = 1;
	input clk_sys;
	input ce;
	input reset;
	input io_en;
	input rd;
	input wr;
	input [1:0] addr;
	input [7:0] din;
	output wire [7:0] dout;
	output wire drq;
	output wire intrq;
	output wire busy;
	input wp;
	input [2:0] size_code;
	input layout;
	input side;
	input ready;
	input img_mounted;
	input [19:0] img_size;
	output wire prepare;
	output wire [31:0] sd_lba;
	output reg sd_rd;
	output reg sd_wr;
	input sd_ack;
	input [8:0] sd_buff_addr;
	input [7:0] sd_buff_dout;
	output wire [7:0] sd_buff_din;
	input sd_buff_wr;
	input input_active;
	input [19:0] input_addr;
	input [7:0] input_data;
	input input_wr;
	output wire [19:0] buff_addr;
	output wire buff_read;
	input [7:0] buff_din;
	reg [7:0] q;
	assign dout = q;
	reg [1:0] s_drq_busy;
	wire s_drq = s_drq_busy[1];
	assign drq = s_drq;
	wire s_busy = s_drq_busy[0];
	assign busy = s_busy;
	reg s_intrq;
	assign intrq = s_intrq;
	reg [19:0] buff_a;
	reg scan_active = 0;
	reg [19:0] scan_addr;
	reg [1:0] sd_block = 0;
	assign sd_lba = (scan_active ? scan_addr[19:9] : buff_a[19:9] + sd_block);
	assign prepare = (EDSK ? scan_active : img_mounted);
	reg [10:0] byte_addr;
	assign buff_addr = {buff_a[19:9], 9'd0} + byte_addr;
	localparam A_DATA = 3;
	reg buff_rd;
	assign buff_read = (addr == A_DATA) && buff_rd;
	reg [7:0] sectors_per_track;
	reg [7:0] edsk_spt = 0;
	reg [1:0] wd_size_code;
	wire [10:0] sector_size = 11'd128 << wd_size_code;
	reg sd_busy;
	wire [7:0] buff_dout;
	reg format;
	reg buff_wr;
	wire wre = wr & io_en;
	generate
		if (RWMODE) begin : genblk1
			wd1793_dpram sbuf(
				.clock(clk_sys),
				.address_a({sd_block, sd_buff_addr}),
				.data_a(sd_buff_dout),
				.wren_a((sd_buff_wr & sd_ack) & sd_busy),
				.q_a(sd_buff_din),
				.address_b((scan_active ? {2'b00, scan_addr[8:0]} : byte_addr)),
				.data_b((format ? 8'd0 : din)),
				.wren_b(((wre & buff_wr) & (addr == A_DATA)) & ~scan_active),
				.q_b(buff_dout)
			);
		end
		else begin : genblk1
			assign buff_dout = 0;
			assign sd_buff_din = 0;
		end
	endgenerate
	reg var_size = 0;
	reg [19:0] disk_size;
	reg layout_r;
	wire [19:0] hs = (layout_r & side ? disk_size >> 1 : 20'd0);
	reg [7:0] disk_track;
	wire [7:0] dts = {disk_track[6:0], side} >> layout_r;
	reg [19:0] edsk_offset = 0;
	reg [1:0] edsk_sizecode = 0;
	reg [7:0] wdreg_sector;
	always @(*) begin
		case ({var_size, size_code})
			0: buff_a = hs + {((({1'b0, dts, 4'b0000} + {dts, 3'b000}) + {dts, 1'b0}) + wdreg_sector) - 1'd1, 7'd0};
			1: buff_a = hs + {({dts, 4'b0000} + wdreg_sector) - 1'd1, 8'd0};
			2: buff_a = hs + {(({dts, 3'b000} + dts) + wdreg_sector) - 1'd1, 9'd0};
			3: buff_a = hs + {(({dts, 2'b00} + dts) + wdreg_sector) - 1'd1, 10'd0};
			4: buff_a = hs + {(({dts, 3'b000} + {dts, 1'b0}) + wdreg_sector) - 1'd1, 9'd0};
			default: buff_a = edsk_offset;
		endcase
		case ({var_size, size_code})
			0: sectors_per_track = 26;
			1: sectors_per_track = 16;
			2: sectors_per_track = 9;
			3: sectors_per_track = 5;
			4: sectors_per_track = 10;
			default: sectors_per_track = edsk_spt;
		endcase
		case ({var_size, size_code})
			0: wd_size_code = 0;
			1: wd_size_code = 1;
			2: wd_size_code = 2;
			3: wd_size_code = 3;
			4: wd_size_code = 2;
			default: wd_size_code = edsk_sizecode;
		endcase
	end
	reg [1:0] blk_size;
	always @(*)
		case (wd_size_code)
			0: blk_size = 0;
			1: blk_size = 0;
			2: blk_size = (buff_a[8:0] ? 2'd1 : 2'd0);
			3: blk_size = (buff_a[8:0] ? 2'd2 : 2'd1);
		endcase
	localparam A_COMMAND = 0;
	localparam A_STATUS = 0;
	localparam A_TRACK = 1;
	localparam A_SECTOR = 2;
	wire s_readonly = wp | !RWMODE;
	reg s_crcerr;
	reg s_headloaded;
	reg s_seekerr;
	reg s_index;
	reg s_lostdata;
	reg s_wrfault;
	reg cmd_mode;
	reg [7:0] wdreg_track;
	reg [7:0] wdreg_data;
	wire [7:0] wdreg_status = (cmd_mode == 0 ? {~ready, s_readonly, s_headloaded, s_seekerr | ~ready, s_crcerr, !disk_track, s_index, s_busy} : {~ready, s_readonly, s_wrfault, s_seekerr | ~ready, s_crcerr, s_lostdata, s_drq, s_busy});
	reg [7:0] read_addr [0:5];
	reg [31:0] state = 32'd0;
	always @(*)
		case (addr)
			A_STATUS: q = wdreg_status;
			A_TRACK: q = wdreg_track;
			A_SECTOR: q = wdreg_sector;
			A_DATA: q = (state == 32'd0 ? wdreg_data : (buff_rd ? (RWMODE ? buff_dout : buff_din) : read_addr[byte_addr[2:0]]));
		endcase
	reg step_direction;
	reg [10:0] data_length;
	wire [7:0] next_track = ((din[6] ? din[5] : step_direction) ? disk_track - 1'd1 : disk_track + 1'd1);
	wire [10:0] next_length = data_length - 1'b1;
	reg watchdog_set;
	reg [15:0] wd_timer;
	wire watchdog_bark = wd_timer == 0;
	always @(posedge clk_sys)
		if (ce) begin
			if (watchdog_set)
				wd_timer <= 4096;
			else if (wd_timer != 0)
				wd_timer <= wd_timer - 1'b1;
		end
	always @(posedge clk_sys) begin : sv2v_autoblock_1
		integer cnt;
		if (ce) begin
			if (ready) begin
				if (cnt)
					cnt <= cnt - 1;
				else
					cnt <= 35000;
			end
			else
				cnt <= 0;
			s_index <= cnt < 100;
		end
	end
	wire rde = rd & io_en;
	reg [10:0] edsk_addr;
	reg [10:0] edsk_size = 0;
	wire [10:0] edsk_next = ((edsk_addr + 1'd1) >= edsk_size ? 11'd0 : edsk_addr + 1'd1);
	reg [10:0] edsk_next_r = 0;
	reg [7:0] edsk_sector = 0;
	reg [7:0] edsk_sidef = 0;
	reg [10:0] edsk_start;
	reg [7:0] edsk_trackf = 0;
	reg scan_wr;
	reg [7:0] spt_addr;
	reg [7:0] spt_size = 0;
	reg srch_rd = 0;
	reg srch_wr = 0;
	reg srch_wrap = 0;
	always @(posedge clk_sys) begin : sv2v_autoblock_2
		reg old_wr;
		reg old_rd;
		reg [2:0] cur_addr;
		reg read_data;
		reg write_data;
		reg rw_type;
		integer wait_time;
		reg [3:0] read_timer;
		reg [9:0] seektimer;
		reg [7:0] ra_sector;
		reg multisector;
		reg write;
		reg old_ack;
		reg old_mounted;
		reg [3:0] scan_state;
		reg [1:0] scan_cnt;
		reg [1:0] blk_max;
		if (RWMODE) begin
			old_mounted <= img_mounted;
			if (old_mounted && ~img_mounted) begin
				if (EDSK) begin
					scan_active <= 1;
					scan_addr <= 0;
					scan_state <= 0;
					scan_wr <= 0;
					sd_block <= 0;
				end
				disk_size <= img_size[19:0];
				layout_r <= layout;
			end
		end
		else begin
			scan_active <= input_active;
			scan_addr <= input_addr;
			scan_wr <= input_wr;
			if (scan_active & ~input_active) begin
				disk_size <= input_addr + 1'd1;
				layout_r <= layout;
			end
		end
		if (reset & ~scan_active) begin
			read_data <= 0;
			write_data <= 0;
			multisector <= 0;
			step_direction <= 0;
			disk_track <= 0;
			wdreg_track <= 0;
			wdreg_sector <= 0;
			wdreg_data <= 0;
			data_length <= 0;
			byte_addr <= 0;
			buff_rd <= 0;
			if (RWMODE)
				buff_wr <= 0;
			state <= 32'd0;
			cmd_mode <= 0;
			{s_headloaded, s_seekerr, s_crcerr, s_intrq} <= 0;
			{s_wrfault, s_lostdata} <= 0;
			s_drq_busy <= 0;
			watchdog_set <= 0;
			seektimer <= 'h3ff;
			{old_ack, sd_wr, sd_rd, sd_busy} <= 0;
			ra_sector <= 1;
		end
		else if (ce) begin
			old_ack <= sd_ack;
			if (~old_ack & sd_ack)
				{sd_rd, sd_wr} <= 0;
			if (old_ack & ~sd_ack)
				sd_busy <= 0;
			if (RWMODE & scan_active) begin
				if (scan_addr >= img_size[19:0])
					scan_active <= 0;
				else
					case (scan_state)
						0: begin
							sd_rd <= 1;
							sd_busy <= 1;
							scan_wr <= 0;
							scan_state <= 1;
						end
						1:
							if (!sd_busy) begin
								scan_wr <= 1;
								scan_cnt <= 1;
								scan_state <= 2;
							end
						2: begin
							scan_cnt <= scan_cnt + 1'd1;
							if (!scan_cnt) begin
								scan_wr <= ~scan_wr;
								if (scan_wr) begin
									scan_addr <= scan_addr + 1'b1;
									if (&scan_addr[8:0]) begin
										scan_active <= var_size;
										scan_state <= 0;
									end
								end
							end
						end
					endcase
			end
			old_wr <= wre;
			old_rd <= rde;
			if ((!old_rd && rde) || (!old_wr && wre))
				cur_addr <= addr;
			if ((old_rd && !rde) && (cur_addr == A_STATUS))
				s_intrq <= 0;
			if ((old_rd && !rde) && (cur_addr == A_DATA))
				read_data <= 1;
			if ((old_wr && !wre) && (cur_addr == A_DATA))
				write_data <= 1;
			case (state)
				32'd0:
					;
				32'd1:
					if (!ready) begin
						s_seekerr <= 1;
						state <= 32'd19;
					end
					else begin
						seektimer <= seektimer - 1'b1;
						if (!seektimer) begin
							byte_addr <= 0;
							if (var_size) begin
								if (~format)
									edsk_addr <= edsk_start;
								if (EDSK)
									spt_addr <= (side ? spt_size >> 1 : 8'd0) + disk_track;
								state <= 32'd2;
							end
							else if (!wdreg_sector || (wdreg_sector > sectors_per_track)) begin
								if (~format)
									s_seekerr <= 1;
								state <= 32'd19;
							end
							else
								state <= (rw_type ? 32'd3 : 32'd6);
						end
					end
				32'd2:
					if (rw_type & srch_rd)
						state <= 32'd3;
					else if (~rw_type & srch_wr) begin
						read_addr[0] <= edsk_trackf;
						read_addr[1] <= edsk_sidef;
						read_addr[2] <= edsk_sector;
						read_addr[3] <= edsk_sizecode;
						state <= 32'd6;
					end
					else if (srch_wrap) begin
						if (~format)
							s_seekerr <= 1;
						state <= 32'd19;
					end
					else
						edsk_addr <= edsk_next_r;
				32'd3: begin
					data_length <= sector_size;
					byte_addr <= buff_a[8:0];
					blk_max <= blk_size;
					sd_block <= 0;
					state <= (RWMODE ? 32'd4 : (write ? 32'd13 : 32'd6));
				end
				32'd4: begin
					sd_busy <= 1;
					sd_rd <= 1;
					state <= 32'd5;
				end
				32'd5:
					if (!sd_busy) begin
						sd_block <= sd_block + 1'd1;
						state <= (write ? 32'd13 : 32'd6);
						if (sd_block < blk_max)
							state <= 32'd4;
					end
				32'd6: begin
					watchdog_set <= 1;
					read_timer <= 15;
					state <= 32'd7;
				end
				32'd7: begin
					read_timer <= read_timer - 1'b1;
					if (!read_timer) begin
						read_data <= 0;
						watchdog_set <= 0;
						s_lostdata <= 0;
						s_drq_busy <= 2'b11;
						state <= 32'd8;
					end
				end
				32'd8:
					if (watchdog_bark | (read_data & s_drq)) begin
						s_drq_busy <= 2'b01;
						s_lostdata <= watchdog_bark;
						if (next_length == 0) begin
							if (multisector) begin
								wdreg_sector <= wdreg_sector + 1'b1;
								state <= 32'd1;
							end
							else
								state <= 32'd19;
						end
						else begin
							byte_addr <= byte_addr + 1'd1;
							data_length <= next_length;
							state <= 32'd6;
						end
					end
				32'd10:
					if (!ready) begin
						s_wrfault <= 1;
						state <= 32'd19;
					end
					else begin
						sd_block <= 0;
						state <= 32'd11;
					end
				32'd11: begin
					sd_busy <= 1;
					sd_wr <= 1;
					state <= 32'd12;
				end
				32'd12:
					if (!sd_busy) begin
						sd_block <= sd_block + 1'd1;
						if (sd_block < blk_max)
							state <= 32'd11;
						else if ((format && var_size) && !edsk_next)
							state <= 32'd19;
						else if (multisector) begin
							edsk_addr <= edsk_next;
							wdreg_sector <= wdreg_sector + 1'b1;
							state <= 32'd1;
						end
						else
							state <= 32'd19;
					end
				32'd13: begin
					watchdog_set <= 1;
					read_timer <= 15;
					state <= 32'd14;
				end
				32'd14: begin
					read_timer <= read_timer - 1'b1;
					if (!read_timer) begin
						write_data <= 0;
						watchdog_set <= 0;
						s_lostdata <= 0;
						s_drq_busy <= 2'b11;
						state <= 32'd15;
					end
				end
				32'd15:
					if (watchdog_bark | (write_data & s_drq)) begin
						s_drq_busy <= 2'b01;
						s_lostdata <= watchdog_bark;
						if (!next_length)
							state <= 32'd10;
						else begin
							byte_addr <= byte_addr + 1'd1;
							data_length <= next_length;
							state <= 32'd13;
						end
					end
				32'd16: begin
					data_length <= 0;
					{s_wrfault, s_seekerr, s_crcerr, s_lostdata} <= 0;
					state <= 32'd19;
				end
				32'd17: begin
					wait_time <= 4000;
					state <= 32'd18;
				end
				32'd18:
					if (wait_time)
						wait_time <= wait_time - 1;
					else
						state <= 32'd19;
				32'd19: begin
					format <= 0;
					buff_rd <= 0;
					if (RWMODE)
						buff_wr <= 0;
					state <= 32'd0;
					s_drq_busy <= 2'b00;
					seektimer <= 'h3ff;
					s_intrq <= 1;
				end
			endcase
			if (!old_wr & wre)
				case (addr)
					A_COMMAND: begin
						s_intrq <= 0;
						if ((state == 32'd0) | (din[7:4] == 'hd)) begin
							cmd_mode <= din[7];
							case (din[7:4])
								'h0: begin
									s_headloaded <= din[3];
									wdreg_track <= 0;
									disk_track <= 0;
									s_drq_busy <= 2'b01;
									state <= 32'd17;
								end
								'h1: begin
									disk_track <= wdreg_data;
									s_headloaded <= din[3];
									s_drq_busy <= 2'b01;
									state <= 32'd17;
								end
								'h2, 'h3, 'h4, 'h5, 'h6, 'h7: begin
									if (din[6] == 1)
										step_direction <= din[5];
									disk_track <= next_track;
									if (din[4])
										wdreg_track <= next_track;
									s_headloaded <= din[3];
									s_drq_busy <= 2'b01;
									state <= 32'd17;
								end
								'h8, 'h9, 'ha, 'hb, 'hf: begin
									s_drq_busy <= 2'b01;
									{s_wrfault, s_seekerr, s_crcerr, s_lostdata} <= 0;
									{write, buff_rd} <= (din[5] ? 2'b10 : 2'b01);
									if (RWMODE)
										buff_wr <= din[5];
									if (din[6])
										wdreg_sector <= 1;
									format <= din[6];
									multisector <= din[4];
									rw_type <= 1;
									write_data <= 0;
									read_data <= 0;
									edsk_start <= 0;
									edsk_addr <= 0;
									state <= 32'd1;
									if (s_readonly & din[5]) begin
										s_wrfault <= 1;
										state <= 32'd17;
									end
								end
								'hc: begin
									s_drq_busy <= 2'b01;
									{s_wrfault, s_seekerr, s_crcerr, s_lostdata} <= 0;
									{write, buff_rd} <= 0;
									if (RWMODE)
										buff_wr <= 0;
									format <= 0;
									multisector <= 0;
									rw_type <= 0;
									read_data <= 0;
									edsk_start <= edsk_next;
									data_length <= 6;
									read_addr[0] <= disk_track;
									read_addr[1] <= {7'b0000000, side};
									read_addr[2] <= ra_sector;
									read_addr[3] <= wd_size_code;
									read_addr[4] <= 0;
									read_addr[5] <= 0;
									if (ra_sector >= sectors_per_track)
										ra_sector <= 1;
									else
										ra_sector <= ra_sector + 1'd1;
									state <= 32'd1;
								end
								'hd: begin
									cmd_mode <= 0;
									if (state != 32'd0)
										state <= 32'd16;
									else
										{s_wrfault, s_seekerr, s_crcerr, s_lostdata, s_drq_busy} <= 0;
								end
								'he: begin
									{s_wrfault, s_crcerr, s_lostdata} <= 0;
									s_seekerr <= 1;
									s_drq_busy <= 2'b01;
									state <= 32'd17;
								end
							endcase
						end
					end
					A_TRACK:
						if (!s_busy)
							wdreg_track <= din;
					A_SECTOR:
						if (!s_busy)
							{ra_sector, wdreg_sector} <= {din, din};
					A_DATA: wdreg_data <= din;
				endcase
		end
	end
	reg edsk_side = 0;
	reg [6:0] edsk_track = 0;
	always @(posedge clk_sys) begin
		edsk_next_r <= edsk_next;
		srch_wr <= (edsk_track == disk_track) & (edsk_side == side);
		srch_rd <= ((edsk_track == disk_track) & (edsk_side == side)) & (format | (edsk_sector == wdreg_sector));
		srch_wrap <= edsk_next == edsk_start;
	end
	generate
		if (EDSK) begin : genblk2
			wire [7:0] scan_data = (RWMODE ? buff_dout : input_data);
			reg [53:0] edsk [0:1991];
			reg [7:0] spt [0:165];
			reg spt_we = 0;
			reg [7:0] spt_wa = 0;
			reg [7:0] spt_wd = 0;
			always @(posedge clk_sys)
				if (spt_we)
					spt[spt_wa] <= spt_wd;
			always @(posedge clk_sys) begin
				{edsk_track, edsk_side, edsk_trackf, edsk_sidef, edsk_sector, edsk_sizecode, edsk_offset} <= edsk[edsk_addr];
				edsk_spt <= spt[spt_addr];
			end
			reg [7:0] tpos;
			reg [7:0] tsize;
			reg [7:0] tsizes [0:165];
			always @(posedge clk_sys) tsize <= tsizes[tpos];
			wire [127:0] edsk_sig = "EXTENDED CPC DSK";
			wire [127:0] sig_pos = edsk_sig >> (8'd120 - (scan_addr[7:0] << 3));
			always @(posedge clk_sys) begin : sv2v_autoblock_3
				reg old_active;
				reg old_wr;
				reg [13:0] hdr_pos;
				reg [13:0] bcnt;
				reg [7:0] idStatus;
				reg [6:0] track;
				reg side;
				reg [7:0] sector;
				reg [1:0] sizecode;
				reg [7:0] crc1;
				reg [7:0] crc2;
				reg [7:0] sectors;
				reg [15:0] track_size;
				reg [15:0] track_pos;
				reg [19:0] offset;
				reg [19:0] offset1;
				reg [7:0] size_lo;
				reg [10:0] secpos;
				reg [7:0] trackf;
				reg [7:0] sidef;
				spt_we <= 0;
				old_active <= scan_active;
				if (scan_active & ~old_active) begin
					edsk_size <= 0;
					spt_size <= 0;
					track_pos <= 0;
					var_size <= 1;
				end
				old_wr <= scan_wr;
				if ((scan_wr & ~old_wr) & scan_active) begin
					if ((scan_addr[19:0] < 16) & (sig_pos[7:0] != scan_data))
						var_size <= 0;
					if (var_size) begin
						if (scan_addr == 48)
							spt_size <= scan_data;
						else if ((scan_addr == 49) & (scan_data == 2))
							spt_size <= spt_size << 1;
						else if (scan_addr == 52) begin
							track_size <= {scan_data, 8'd0};
							track_pos <= 0;
							tpos <= 1;
						end
						else if ((scan_addr > 52) & (scan_addr < 218)) begin
							tsizes[scan_addr - 52] <= scan_data;
							spt_we <= 1;
							spt_wa <= scan_addr - 52;
							spt_wd <= 0;
						end
						else if ((scan_addr >= 256) && track_size) begin
							track_pos <= track_pos + 1'd1;
							case (track_pos)
								0: offset <= scan_addr + 9'd256;
								16: track <= scan_data[6:0];
								17: side <= scan_data[0];
								21: sectors <= scan_data;
								22: begin
									spt_we <= 1;
									spt_wa <= (side ? spt_size >> 1 : 8'd0) + track;
									spt_wd <= sectors;
								end
								default:
									if ((track_pos >= 24) && sectors)
										case (track_pos[2:0])
											0: begin
												trackf <= scan_data;
												secpos <= edsk_size;
												offset1 <= offset;
											end
											1: sidef <= scan_data;
											2: sector <= scan_data;
											3: sizecode <= scan_data[1:0];
											6: size_lo <= scan_data;
											7: begin
												if ({scan_data, size_lo}) begin
													edsk[secpos] <= {track, side, trackf, sidef, sector, sizecode, offset1};
													edsk_size <= edsk_size + 1'd1;
													offset <= offset + {scan_data, size_lo};
												end
												sectors <= sectors - 1'd1;
											end
											default:
												;
										endcase
							endcase
							if (track_pos >= (track_size - 1'd1)) begin
								track_size <= {tsize, 8'd0};
								track_pos <= 0;
								tpos <= tpos + 1'd1;
							end
						end
					end
				end
			end
		end
	endgenerate
endmodule
module wd1793_dpram (
	clock,
	address_a,
	data_a,
	wren_a,
	q_a,
	address_b,
	data_b,
	wren_b,
	q_b
);
	parameter DATAWIDTH = 8;
	parameter ADDRWIDTH = 11;
	input clock;
	input [ADDRWIDTH - 1:0] address_a;
	input [DATAWIDTH - 1:0] data_a;
	input wren_a;
	output reg [DATAWIDTH - 1:0] q_a;
	input [ADDRWIDTH - 1:0] address_b;
	input [DATAWIDTH - 1:0] data_b;
	input wren_b;
	output reg [DATAWIDTH - 1:0] q_b;
	reg [DATAWIDTH - 1:0] ram [0:(1 << ADDRWIDTH) - 1];
	always @(posedge clock)
		if (wren_a) begin
			ram[address_a] <= data_a;
			q_a <= data_a;
		end
		else
			q_a <= ram[address_a];
	always @(posedge clock)
		if (wren_b) begin
			ram[address_b] <= data_b;
			q_b <= data_b;
		end
		else
			q_b <= ram[address_b];
endmodule
module samcoupe_machine (
	clk_sys,
	reset_in,
	mem_ready,
	opt_cpu_speed,
	opt_zx_speed,
	opt_ext_off,
	bios_wr,
	bios_addr,
	bios_data,
	ps2_key,
	ps2_mouse,
	joystick_0,
	joystick_1,
	ram_addr,
	ram_din,
	ram_dout,
	ram_we,
	ram_rd,
	ram_busy,
	vid_addr1,
	vid_addr2,
	vid_data1,
	vid_data2,
	vid_rd,
	img_mounted,
	img_size,
	img_readonly,
	img_layout,
	sd_lba1,
	sd_lba2,
	sd_rd,
	sd_wr,
	sd_ack,
	sd_buff_addr,
	sd_buff_dout,
	sd_buff_din1,
	sd_buff_din2,
	sd_buff_wr,
	fdd_led,
	ce_pix,
	ce_12,
	vga_r,
	vga_g,
	vga_b,
	vga_hs,
	vga_vs,
	vga_de,
	video_mode,
	audio_l,
	audio_r,
	tape_in,
	tape_out,
	midi_tx,
	midi_data,
	midi_wr,
	sid_wr,
	sid_addr,
	sid_wdata,
	sid_reset,
	sid_ce_1m,
	sid_sample,
	sid_active
);
	reg _sv2v_0;
	input clk_sys;
	input reset_in;
	input mem_ready;
	input [2:0] opt_cpu_speed;
	input [1:0] opt_zx_speed;
	input opt_ext_off;
	input bios_wr;
	input [14:0] bios_addr;
	input [7:0] bios_data;
	input [10:0] ps2_key;
	input [24:0] ps2_mouse;
	input [15:0] joystick_0;
	input [15:0] joystick_1;
	output wire [22:0] ram_addr;
	output wire [7:0] ram_din;
	input [7:0] ram_dout;
	output wire ram_we;
	output wire ram_rd;
	input ram_busy;
	output wire [18:0] vid_addr1;
	output wire [18:0] vid_addr2;
	input [15:0] vid_data1;
	input [15:0] vid_data2;
	output wire vid_rd;
	input [1:0] img_mounted;
	input [39:0] img_size;
	input img_readonly;
	input img_layout;
	output wire [31:0] sd_lba1;
	output wire [31:0] sd_lba2;
	output wire [1:0] sd_rd;
	output wire [1:0] sd_wr;
	input [1:0] sd_ack;
	input [8:0] sd_buff_addr;
	input [7:0] sd_buff_dout;
	output wire [7:0] sd_buff_din1;
	output wire [7:0] sd_buff_din2;
	input sd_buff_wr;
	output wire fdd_led;
	output wire ce_pix;
	output wire ce_12;
	output wire [7:0] vga_r;
	output wire [7:0] vga_g;
	output wire [7:0] vga_b;
	output wire vga_hs;
	output wire vga_vs;
	output wire vga_de;
	output wire [1:0] video_mode;
	output wire [15:0] audio_l;
	output wire [15:0] audio_r;
	input tape_in;
	output wire tape_out;
	output wire midi_tx;
	output wire [7:0] midi_data;
	output wire midi_wr;
	output wire sid_wr;
	output wire [4:0] sid_addr;
	output wire [7:0] sid_wdata;
	output wire sid_reset;
	output wire sid_ce_1m;
	input [17:0] sid_sample;
	input sid_active;
	wire ram_busy_w = ram_busy;
	reg ce_1m;
	reg ce_psg;
	reg ce_6mp;
	reg ce_6mn;
	reg ce_24m;
	reg cpu_en;
	reg cpu_p;
	reg cpu_n;
	wire ce_cpu_p = cpu_en & cpu_p;
	assign ce_12 = ce_6mp | ce_6mn;
	wire ce_cpu_n = cpu_en & cpu_n;
	reg [2:0] req_speed;
	reg [2:0] cpu_speed = 0;
	reg turbo_boot = 0;
	always @(*) begin
		if (_sv2v_0)
			;
		casex ({turbo_boot, !video_mode && (opt_zx_speed == 2)})
			'b1x: req_speed = 5;
			'b1: req_speed = 0;
			'b0: req_speed = 3'd1 + opt_cpu_speed;
			default: req_speed = 1;
		endcase
	end
	wire [15:0] addr;
	wire kbdr_sel = addr[7:0] == 254;
	wire nIORQ;
	wire nM1;
	wire nRD;
	wire port_rd = (~nIORQ & ~nRD) & nM1;
	wire [11:1] Fn;
	reg init_reset = 1;
	wire [2:0] mod;
	wire cold_reset = (mod[1] & Fn[11]) | init_reset;
	wire warm_reset = mod[2] & Fn[11];
	wire reset = (reset_in | cold_reset) | warm_reset;
	always @(posedge clk_sys) begin : sv2v_autoblock_1
		reg old_rd;
		reg tskip;
		old_rd <= port_rd;
		if (reset)
			{tskip, turbo_boot} <= 1;
		else if ((~old_rd & port_rd) & kbdr_sel) begin
			tskip <= 1;
			if (tskip)
				turbo_boot <= 0;
		end
	end
	wire [29:0] cpu_max = 30'h34f7a4e3;
	wire [29:0] cpu_mid = 30'h1a841482;
	reg [3:0] counter = 0;
	reg [3:0] psg_div = 0;
	reg [4:0] cpu_div = 0;
	reg [6:0] meg_div = 0;
	reg cnt_en = 1;
	reg skip;
	reg io_wait;
	wire nWR;
	reg ram_wait;
	always @(posedge clk_sys) begin
		counter <= counter + 1'd1;
		ce_24m <= !counter[1:0];
		ce_6mp <= !counter[3] & !counter[2:0];
		ce_6mn <= counter[3] & !counter[2:0];
		{cpu_p, cpu_n} <= 0;
		if (cnt_en & ~((ram_busy_w & (cpu_speed >= 3)) & (cpu_div == cpu_mid[(5 - cpu_speed) * 5+:5]))) begin
			cpu_div <= cpu_div + 1'd1;
			if (cpu_div >= cpu_max[(5 - cpu_speed) * 5+:5])
				cpu_div <= 0;
			if (!cpu_div)
				cpu_en <= ~((cpu_speed == 1) & (ram_wait | io_wait));
			cpu_p <= cpu_div == 0;
			cpu_n <= cpu_div == cpu_mid[(5 - cpu_speed) * 5+:5];
		end
		if ((((cpu_speed != req_speed) & nWR) & nRD) & ce_cpu_p) begin
			cpu_div <= 1;
			cnt_en <= 0;
			skip <= 0;
		end
		if (~cnt_en & !counter) begin
			skip <= 1;
			if (skip) begin
				cpu_speed <= req_speed;
				cnt_en <= 1;
			end
		end
		psg_div <= psg_div + 1'd1;
		if (psg_div == 11)
			psg_div <= 0;
		ce_psg <= !psg_div;
		meg_div <= meg_div + 1'd1;
		if (meg_div == 95)
			meg_div <= 0;
		ce_1m <= !meg_div;
	end
	reg [7:0] hmpr;
	wire ext_ram = hmpr[7] & addr[15];
	wire nMREQ;
	wire nRFSH;
	reg [7:0] lmpr;
	wire rom0_sel = ~lmpr[5] & !addr[15:14];
	wire rom1_sel = lmpr[6] & (&addr[15:14]);
	wire ram_acc = (((~nMREQ & nRFSH) & ~rom0_sel) & ~rom1_sel) & ~ext_ram;
	wire io_acc = ((~nIORQ & ~(nRD & nWR)) & nM1) & (&addr[7:3]);
	wire io_contention;
	wire mem_contention;
	always @(posedge clk_sys) begin : sv2v_autoblock_2
		reg old_ram;
		reg old_io;
		reg old_memcont;
		reg old_iocont;
		old_ram <= ram_acc;
		if ((~old_ram & ram_acc) & mem_contention)
			ram_wait <= 1;
		old_memcont <= mem_contention;
		if (~mem_contention & old_memcont)
			ram_wait <= 0;
		old_io <= io_acc;
		if ((~old_io & io_acc) & io_contention)
			io_wait <= 1;
		old_iocont <= io_contention;
		if (~io_contention & old_iocont)
			io_wait <= 0;
	end
	reg [7:0] cpu_din;
	wire [7:0] cpu_dout;
	reg nINT;
	wire port_we = (~nIORQ & ~nWR) & nM1;
	wire INT_frame;
	wire INT_line;
	reg INT_midi;
	always @(posedge clk_sys)
		if (ce_cpu_p)
			nINT <= ~((INT_line | INT_frame) | INT_midi);
	T80pa cpu(
		.RESET_n(~reset),
		.CLK(clk_sys),
		.CEN_p(ce_cpu_p),
		.CEN_n(ce_cpu_n),
		.WAIT_n(1'b1),
		.INT_n(nINT),
		.NMI_n((mod[2:1] == 0) & Fn[11]),
		.BUSRQ_n(1'b1),
		.M1_n(nM1),
		.MREQ_n(nMREQ),
		.IORQ_n(nIORQ),
		.RD_n(nRD),
		.WR_n(nWR),
		.RFSH_n(nRFSH),
		.HALT_n(),
		.BUSAK_n(),
		.A(addr),
		.DO(cpu_dout),
		.DI(cpu_din),
		.REG(),
		.DIRSet(1'b0),
		.DIR(212'd0)
	);
	reg [7:0] asic_dout;
	reg [7:0] bios_dout;
	reg ext_dis;
	wire ext_ena = ~(ext_ram & ext_dis);
	always @(*) begin
		if (_sv2v_0)
			;
		casex ({nMREQ, rom0_sel | rom1_sel, (~nM1 | nIORQ) | nRD})
			'b11: cpu_din = bios_dout;
			'b1: cpu_din = (ext_ena ? ram_dout : 8'hff);
			'b1x0: cpu_din = asic_dout;
			default: cpu_din = 8'hff;
		endcase
	end
	always @(posedge clk_sys)
		if (~mem_ready)
			init_reset <= 1;
		else if (~reset_in)
			init_reset <= 0;
	reg [8:0] ram_page;
	reg [7:0] ext_c;
	reg [7:0] ext_d;
	wire [4:0] page_ab = lmpr[4:0];
	wire [4:0] page_cd = hmpr[4:0];
	always @(*) begin
		if (_sv2v_0)
			;
		casex ({ext_ram, addr[15:14]})
			'b1x0: ram_page = {1'b1, ext_c};
			'b1x1: ram_page = {1'b1, ext_d};
			'b0: ram_page = {4'd0, page_ab};
			'b1: ram_page = {4'd0, page_ab + 1'b1};
			'b10: ram_page = {4'd0, page_cd};
			'b11: ram_page = {4'd0, page_cd + 1'b1};
		endcase
	end
	assign ram_addr = {ram_page, addr[13:0]};
	assign ram_din = cpu_dout;
	wire ram_wp = lmpr[7] & !addr[15:14];
	assign ram_we = ((~((rom0_sel | rom1_sel) | ram_wp) & ~nMREQ) & ~nWR) & ext_ena;
	assign ram_rd = (~(rom0_sel | rom1_sel) & ~nMREQ) & ~nRD;
	wire [18:0] vram_addr1;
	assign vid_addr1 = vram_addr1;
	wire [18:0] vram_addr2;
	assign vid_addr2 = vram_addr2;
	wire [15:0] vram_dout1;
	assign vram_dout1 = vid_data1;
	wire [15:0] vram_dout2;
	assign vram_dout2 = vid_data2;
	wire vram_rd;
	assign vid_rd = vram_rd;
	reg [7:0] bios [0:32767];
	initial $readmemh("rtl/karabas/samrom30.hex", bios);
	always @(posedge clk_sys)
		if (bios_wr)
			bios[bios_addr] <= bios_data;
	always @(posedge clk_sys) bios_dout <= bios[{addr[15], addr[13:0]}];
	wire ext_c_sel = addr[7:0] == 128;
	wire ext_d_sel = addr[7:0] == 129;
	always @(posedge clk_sys) begin : sv2v_autoblock_3
		reg old_we;
		old_we <= port_we;
		if (port_we & ~old_we) begin
			if (ext_c_sel)
				ext_c <= cpu_dout;
			if (ext_d_sel)
				ext_d <= cpu_dout;
		end
		if (reset)
			ext_dis <= opt_ext_off;
	end
	reg [7:0] brdr;
	wire ear_out = brdr[4];
	wire mic_out = 0;
	assign tape_out = brdr[3];
	wire [1:0] mode3_hi = hmpr[6:5];
	wire sid_sel = addr[7:0] == 212;
	wire fdd_sel = &addr[7:5] & ~addr[3];
	wire lptd_sel = addr[7:0] == 232;
	wire lpts_sel = addr[7:0] == 233;
	wire stat_sel = addr[7:0] == 249;
	wire lmpr_sel = addr[7:0] == 250;
	wire hmpr_sel = addr[7:0] == 251;
	wire midi_sel = addr[7:0] == 253;
	wire brdr_sel = addr[7:0] == 254;
	always @(posedge clk_sys) begin : sv2v_autoblock_4
		reg old_we;
		if (reset) begin
			lmpr <= 0;
			hmpr <= 0;
			brdr <= 0;
		end
		else begin
			old_we <= port_we;
			if (port_we & ~old_we) begin
				if (brdr_sel)
					brdr <= cpu_dout;
				if (lmpr_sel)
					lmpr <= cpu_dout;
				if (hmpr_sel)
					hmpr <= cpu_dout;
			end
		end
	end
	wire [7:0] fdd1_dout;
	wire fdd1_io = ((fdd_sel & ~addr[4]) & ~nIORQ) & nM1;
	wire [7:0] fdd2_dout;
	wire [7:0] key_data;
	wire [4:0] mouse_data;
	wire [4:0] hid_data = ((key_data[4:0] & mouse_data) & (addr[12] ? 5'b11111 : ~{joystick_0[1], joystick_0[0], joystick_0[2], joystick_0[3], joystick_0[4] | joystick_0[5]})) & (addr[11] ? 5'b11111 : ~{joystick_1[4] | joystick_1[5], joystick_1[3], joystick_1[2], joystick_1[0], joystick_1[1]});
	wire kjoy_sel = addr[7:0] == 'h1f;
	wire soff = (brdr[7] & video_mode[1]) | (turbo_boot & ~reset);
	wire [7:0] vid_dout;
	wire vid_sel;
	always @(*) begin
		if (_sv2v_0)
			;
		casex ({kbdr_sel, stat_sel, lmpr_sel, hmpr_sel, vid_sel, fdd_sel, kjoy_sel, lptd_sel | lpts_sel})
			'b1xxxxxxx: asic_dout = {soff, ~tape_in, 1'b0, hid_data};
			'b1xxxxxx: asic_dout = {key_data[7:5], ~INT_midi, ~INT_frame, 2'b11, ~INT_line};
			'b1xxxxx: asic_dout = lmpr;
			'b1xxxx: asic_dout = hmpr;
			'b1xxx: asic_dout = vid_dout;
			'b1xx: asic_dout = (fdd1_io ? fdd1_dout : fdd2_dout);
			'b1x: asic_dout = {2'b00, joystick_0[5:0] | joystick_1[5:0]};
			'b1: asic_dout = 0;
			'b0: asic_dout = 8'hff;
		endcase
	end
	reg midi_tx_r;
	assign midi_tx = midi_tx_r;
	always @(posedge clk_sys) begin : sv2v_autoblock_5
		reg old_we;
		reg [8:0] tx_time;
		reg available;
		if (reset) begin
			INT_midi <= 0;
			tx_time <= 0;
			midi_tx_r <= 0;
			available <= 0;
		end
		else begin
			if (ce_1m) begin
				if (tx_time) begin
					tx_time <= tx_time - 1'd1;
					if (tx_time == 15)
						INT_midi <= 1;
				end
				else begin
					{INT_midi, midi_tx_r} <= 0;
					if (available) begin
						midi_tx_r <= 1;
						tx_time <= 319;
						available <= 0;
					end
				end
			end
			old_we <= port_we;
			if ((port_we & ~old_we) & midi_sel)
				available <= 1;
		end
	end
	reg [7:0] midi_data_r;
	reg midi_wr_r;
	assign midi_data = midi_data_r;
	assign midi_wr = midi_wr_r;
	always @(posedge clk_sys) begin : sv2v_autoblock_6
		reg old_we;
		old_we <= port_we;
		midi_wr_r <= (port_we & ~old_we) & midi_sel;
		if ((port_we & ~old_we) & midi_sel)
			midi_data_r <= cpu_dout;
	end
	wire [7:0] psg_ch_l;
	wire [7:0] psg_ch_r;
	saa1099 psg(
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
	wire [17:0] sid_out;
	reg [7:0] vox_l;
	wire [18:0] aud_l = (({1'b0, psg_ch_l, psg_ch_l, 2'd0} + {1'b0, ear_out, mic_out, tape_in, 15'd0}) + {vox_l, vox_l, 2'd0}) + sid_out;
	reg [7:0] vox_r;
	wire [18:0] aud_r = (({1'b0, psg_ch_r, psg_ch_r, 2'd0} + {1'b0, ear_out, mic_out, tape_in, 15'd0}) + {vox_r, vox_r, 2'd0}) + sid_out;
	assign audio_l = aud_l[18:3];
	assign audio_r = aud_r[18:3];
	always @(posedge clk_sys) begin : sv2v_autoblock_7
		reg old_we;
		reg old_stb;
		reg [7:0] data;
		if (reset)
			{vox_l, vox_r, old_stb, data} <= 0;
		else begin
			old_we <= port_we;
			if (port_we & ~old_we) begin
				if (lptd_sel)
					data <= cpu_dout;
				if (lpts_sel) begin
					if (~old_stb & cpu_dout[0])
						vox_l <= data;
					if (old_stb & ~cpu_dout[0])
						vox_r <= data;
					old_stb <= cpu_dout[0];
				end
			end
		end
	end
	wire sid_act = sid_active;
	wire [17:0] sid_outraw = sid_sample;
	softmuter sid_muter(
		.clk_sys(clk_sys),
		.ce(ce_1m),
		.enable(sid_act),
		.vol_in({~sid_outraw[17], sid_outraw[16:0]}),
		.vol_out(sid_out)
	);
	assign sid_reset = reset;
	assign sid_addr = addr[12:8];
	assign sid_wr = (port_we && sid_sel) && video_mode;
	assign sid_wdata = cpu_dout;
	assign sid_ce_1m = ce_1m;
	video video(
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
	reg autostart;
	keyboard kbd(
		.reset(reset),
		.restart(((rom0_sel & (addr == 0)) & ~nMREQ) & ~nRD),
		.clk_sys(clk_sys),
		.ps2_key(ps2_key),
		.addr(addr),
		.key_data(key_data),
		.autostart(autostart),
		.Fn(Fn),
		.mod(mod)
	);
	mouse mouse(
		.clk_sys(clk_sys),
		.ce_6mp(ce_6mp),
		.reset(reset),
		.ps2_mouse(ps2_mouse),
		.rd((((kbdr_sel & (&addr[15:8])) & nM1) & ~nIORQ) & ~nRD),
		.dout(mouse_data)
	);
	wire fdd2_io = ((fdd_sel & addr[4]) & ~nIORQ) & nM1;
	assign fdd_led = fdd1_io | fdd2_io;
	wire fdd1_busy;
	reg fdd1_ready;
	reg fdd1_side;
	reg fdd1_wp;
	always @(posedge clk_sys) begin : sv2v_autoblock_8
		reg old_wr;
		reg old_mounted;
		old_wr <= nWR;
		if ((old_wr & ~nWR) & fdd1_io)
			fdd1_side <= addr[2];
		old_mounted <= img_mounted[0];
		if (cold_reset)
			fdd1_ready <= 0;
		else if (~old_mounted & img_mounted[0])
			{fdd1_ready, fdd1_wp} <= {1'b1, img_readonly};
	end
	wd1793 #(.RWMODE(1)) fdd1(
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
	always @(posedge clk_sys) begin : sv2v_autoblock_9
		reg old_busy;
		reg [19:0] counter;
		if (reset) begin
			autostart <= 0;
			counter <= 0;
		end
		else begin
			old_busy <= fdd1_busy;
			if ((old_busy & ~fdd1_busy) & fdd1_ready) begin
				autostart <= 1;
				counter <= 1000000;
			end
			else if (ce_6mp && counter) begin
				counter <= counter - 1'd1;
				if (counter == 1)
					autostart <= 0;
			end
		end
	end
	reg fdd2_ready;
	reg fdd2_side;
	reg fdd2_wp;
	always @(posedge clk_sys) begin : sv2v_autoblock_10
		reg old_wr;
		reg old_mounted;
		old_wr <= nWR;
		if ((old_wr & ~nWR) & fdd2_io)
			fdd2_side <= addr[2];
		old_mounted <= img_mounted[1];
		if (cold_reset)
			fdd2_ready <= 0;
		else if (~old_mounted & img_mounted[1])
			{fdd2_ready, fdd2_wp} <= {1'b1, img_readonly};
	end
	wd1793 #(
		.RWMODE(1),
		.EDSK(0)
	) fdd2(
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
	initial _sv2v_0 = 0;
endmodule
module softmuter (
	clk_sys,
	ce,
	enable,
	vol_in,
	vol_out
);
	input clk_sys;
	input ce;
	input enable;
	input [17:0] vol_in;
	output wire [17:0] vol_out;
	reg [17:0] att = 1'sb1;
	assign vol_out = (vol_in > att ? vol_in - att : 18'd0);
	always @(posedge clk_sys)
		if (ce) begin
			if (enable && att)
				att <= att - 1'd1;
			if (~enable && ~&att)
				att <= att + 1'd1;
		end
endmodule