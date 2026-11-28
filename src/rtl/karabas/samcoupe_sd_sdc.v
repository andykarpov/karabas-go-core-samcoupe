`timescale 1ns / 1ps
`default_nettype wire
/*
 samcoupe_sd_sdc.v

 The sector interface of the MiSTer hps_io (what the two wd1793 of the machine talk: sd_rd / sd_wr held
 until sd_ack rises, the transfer while sd_ack is high, its end when sd_ack falls; sd_buff_* the bytes of
 the 512-byte sector) on the file mounter of kg_mcu2 (kg_l2_img, the sdc_* signals). Slots 0 and 1 of the
 mounter = drives 1 and 2 (F items of core.json). As core-cpc cpc_sd_sdc.v; karabas for SAM: each drive
 has its own sd_lba / sd_buff_din, so one request is shown to the mounter at a time (drive 1 first) with
 its sector, and the bytes of a write come from the drive being served.

 - a request: sdc_rd / sdc_wr[n] = sd_rd / sd_wr[n] of the chosen drive until the mounter takes it
   (sdc_busy with sdc_slot n): sd_ack[n] is high from then until sdc_done of that slot;
 - read: the bytes of the mounter (sdc_byte_in_strobe / addr / data) are sd_buff_wr / addr / dout;
 - write: the mounter copies the sector by sdc_byte_addr and takes sdc_byte_out_data OUT_LATENCY
   (kg_mcu2 IMG_OUT_LATENCY = 3) clocks later: sd_buff_addr is the address, sd_buff_din comes from the
   sector RAM of wd1793 a clock later and is registered here once more;
 - mount: sdc_img_mounted[n] (one clock, sdc_img_size, img_wp[n]) = img_mounted[n] with img_size and
   img_readonly; img_size = { drive 2, drive 1 }, each changed only by its own mount (wd1793 compares
   its scan with img_size live: one shared size cut the scan of drive 1 at the eject of the empty
   drive 2 that the firmware sends next, the drive then took the image for EDSK and answered RNF).
   A mount while hold (the reset of the machine: the firmware mounts the saved images when the core
   starts, the machine is still in its start reset then and its cold reset drops the drive ready) is kept
   and given after hold, one drive at a time with a gap.
*/
module samcoupe_sd_sdc (
	input wire clk,
	input wire reset,
	input wire hold,              // the machine is in reset: keep the mounts until it ends

	// the machine (MiSTer hps_io side)
	input wire [31:0] sd_lba1,
	input wire [31:0] sd_lba2,
	input wire [1:0] sd_rd,
	input wire [1:0] sd_wr,
	output wire [1:0] sd_ack,
	output wire [8:0] sd_buff_addr,
	output wire [7:0] sd_buff_dout,
	input wire [7:0] sd_buff_din1,
	input wire [7:0] sd_buff_din2,
	output wire sd_buff_wr,
	output reg [1:0] img_mounted = 2'b00,
	output reg [39:0] img_size = 40'd0,
	output reg img_readonly = 1'b0,

	// kg_mcu2 file mounter
	input wire [7:0] sdc_img_mounted,
	input wire [63:0] sdc_img_size,
	input wire [7:0] img_wp,
	output wire [7:0] sdc_rd,
	output wire [7:0] sdc_wr,
	output wire [31:0] sdc_sector,
	input wire sdc_busy,
	input wire sdc_done,
	input wire [2:0] sdc_slot,
	input wire sdc_byte_in_strobe,
	input wire [8:0] sdc_byte_addr,
	input wire [7:0] sdc_byte_in_data,
	output reg [7:0] sdc_byte_out_data = 8'd0
);

reg [1:0] act = 2'b00;      // the request of drive n is taken, until its sdc_done
reg [6:0] quiet = 7'd0;     // clocks after a request before the next one is shown
wire mine = sdc_slot[2:1] == 2'b00;

// wd1793 sees sd_ack only on its ce (cpu_n, every 8 clocks here or less often): sd_ack must stay low
// long enough after a request for both its edges to be seen, else the drive keeps sd_rd and sd_busy
// and the mounter takes the same request again and again (seen on the board)
always @(posedge clk) begin
	if (reset) begin
		act <= 2'b00;
		quiet <= 7'd0;
	end
	else begin
		if (quiet != 7'd0)
			quiet <= quiet - 7'd1;
		if (sdc_busy && mine && act == 2'b00)
			act[sdc_slot[0]] <= 1'b1;
		if (sdc_done && mine) begin
			act[sdc_slot[0]] <= 1'b0;
			quiet <= 7'd127;
		end
	end
end

// the drive shown to the mounter: drive 1 if it asks, else drive 2
wire req1 = sd_rd[0] | sd_wr[0];
wire sel = !req1;
wire [1:0] show = (act != 2'b00 || (sdc_busy && mine) || quiet != 7'd0) ? 2'b00 : (sel ? 2'b10 : 2'b01);

assign sdc_rd = { 6'd0, sd_rd & show };
assign sdc_wr = { 6'd0, sd_wr & show };
// the sector of the drive being served, else of the one shown
assign sdc_sector = act[1] ? sd_lba2 : act[0] ? sd_lba1 : sel ? sd_lba2 : sd_lba1;
assign sd_ack = act;

assign sd_buff_addr = sdc_byte_addr;
assign sd_buff_dout = sdc_byte_in_data;
assign sd_buff_wr = sdc_byte_in_strobe && act != 2'b00;

always @(posedge clk)
	sdc_byte_out_data <= act[1] ? sd_buff_din2 : sd_buff_din1;

// the mounts: kept per drive (size, write protect), given when the machine is out of reset
reg [1:0] pend = 2'b00;
reg [19:0] p_size0 = 20'd0, p_size1 = 20'd0;
reg p_wp0 = 1'b0, p_wp1 = 1'b0;
reg [4:0] gap = 5'd0;          // clocks after hold or after a mount before the next one
wire [19:0] new_size = (sdc_img_size[63:20] != 44'd0) ? 20'hFFFFF : sdc_img_size[19:0];

always @(posedge clk) begin
	img_mounted <= 2'b00;
	if (sdc_img_mounted[0]) begin
		pend[0] <= 1'b1;
		p_size0 <= new_size;
		p_wp0 <= img_wp[0];
	end
	if (sdc_img_mounted[1]) begin
		pend[1] <= 1'b1;
		p_size1 <= new_size;
		p_wp1 <= img_wp[1];
	end
	if (hold)
		gap <= 5'd31;
	else if (gap != 5'd0)
		gap <= gap - 5'd1;
	else if (pend[0] && !sdc_img_mounted[0]) begin
		img_mounted <= 2'b01;
		img_size[19:0] <= p_size0;
		img_readonly <= p_wp0;
		pend[0] <= 1'b0;
		gap <= 5'd31;
	end
	else if (pend[1] && !sdc_img_mounted[1]) begin
		img_mounted <= 2'b10;
		img_size[39:20] <= p_size1;
		img_readonly <= p_wp1;
		pend[1] <= 1'b0;
		gap <= 5'd31;
	end
end

endmodule
