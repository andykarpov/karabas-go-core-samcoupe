`timescale 1ns / 1ps
`default_nettype wire
/*
 samcoupe_sdram.v

 The SDRAM controller of SAM-Coupe_MiSTer (upstream/samcoupe/sdram.sv: Sorgelig, after Till Harbaum,
 GPL) in Verilog-2001 for XST, for the one MT48LC16M16A2 of the boards (the chip MiSTer has too).
 karabas changes, the behaviour is the one of upstream:
   - SDRAM_DQ: an output register dq_out with its enable dq_oe (upstream: an inout reg set to Z
     every clock and to the data in STATE_WRITE);
   - the state enum and the variables of the always block are module registers;
   - no altddio for SDRAM_CLK: the top drives the chip clock (ODDR2, clk inverted);
   - SDRAM_CKE / nCS: CKE is always 1 on the boards (no pin), nCS = command[3] for the top.
 clk = clk_sys 96 MHz, CAS latency 2, single accesses with auto precharge.

 Ports as upstream: a CPU byte port (addr, din, dout, we, rd: an access starts at their rising edge;
 ram_busy while it runs; a read of the last word read is served from the cache without busy), two
 video word reads (vid_addr1 / vid_addr2: byte addresses; one each when vid_rd toggles; vid_data* =
 {byte a+1, byte a} for an even a), refresh when idle.
*/
module samcoupe_sdram (
	input  wire        init,        // reset to initialize RAM
	input  wire        clk,         // SDRAM clock

	output reg  [15:0] dq_out = 16'd0,
	output reg         dq_oe = 1'b0,
	input  wire [15:0] dq_in,
	output reg  [12:0] SDRAM_A = 13'd0,
	output wire        SDRAM_DQML,
	output wire        SDRAM_DQMH,
	output reg  [1:0]  SDRAM_BA = 2'd0,
	output wire        SDRAM_nCS,
	output wire        SDRAM_nWE,
	output wire        SDRAM_nRAS,
	output wire        SDRAM_nCAS,

	input  wire [24:0] addr,
	output reg  [7:0]  dout = 8'd0,
	input  wire [7:0]  din,
	input  wire        we,
	input  wire        rd,
	output reg         ram_busy = 1'b0,

	input  wire [24:0] vid_addr1,
	input  wire [24:0] vid_addr2,
	output reg  [15:0] vid_data1 = 16'd0,
	output reg  [15:0] vid_data2 = 16'd0,
	input  wire        vid_rd
);

// no burst configured
localparam BURST_LENGTH        = 3'b000;   // 000=1, 001=2, 010=4, 011=8
localparam ACCESS_TYPE         = 1'b0;     // 0=sequential, 1=interleaved
localparam CAS_LATENCY         = 3'd2;     // 2 for < 100MHz, 3 for >100MHz
localparam OP_MODE             = 2'b00;    // only 00 (standard operation) allowed
localparam NO_WRITE_BURST      = 1'b1;     // 0= write burst enabled, 1=only single access write

localparam MODE                = {3'b000, NO_WRITE_BURST, OP_MODE, CAS_LATENCY, ACCESS_TYPE, BURST_LENGTH};

localparam sdram_startup_cycles= 14'd12100;// 100us, plus a little more, @ 100MHz
localparam cycles_per_refresh  = 14'd400;  // approximately half of required period to schedule in advance
localparam startup_refresh_max = 14'b11111111111111;

// SDRAM commands
localparam CMD_INHIBIT         = 4'b1111;
localparam CMD_NOP             = 4'b0111;
localparam CMD_ACTIVE          = 4'b0011;
localparam CMD_READ            = 4'b0101;
localparam CMD_WRITE           = 4'b0100;
localparam CMD_BURST_TERMINATE = 4'b0110;
localparam CMD_PRECHARGE       = 4'b0010;
localparam CMD_AUTO_REFRESH    = 4'b0001;
localparam CMD_LOAD_MODE       = 4'b0000;

// karabas: the enum of upstream
localparam STATE_STARTUP = 4'd0;
localparam STATE_OPEN_1  = 4'd1;
localparam STATE_WRITE   = 4'd2;
localparam STATE_READ    = 4'd3;
localparam STATE_IDLE    = 4'd4;
localparam STATE_IDLE_1  = 4'd5;
localparam STATE_IDLE_2  = 4'd6;
localparam STATE_IDLE_3  = 4'd7;
localparam STATE_IDLE_4  = 4'd8;
localparam STATE_IDLE_5  = 4'd9;
localparam STATE_IDLE_6  = 4'd10;
localparam STATE_IDLE_7  = 4'd11;

reg [13:0] refresh_count = startup_refresh_max - sdram_startup_cycles;
reg  [3:0] command = CMD_INHIBIT;
reg [24:0] save_addr = 25'd0;

assign SDRAM_nCS  = command[3];
assign SDRAM_nRAS = command[2];
assign SDRAM_nCAS = command[1];
assign SDRAM_nWE  = command[0];
assign {SDRAM_DQMH,SDRAM_DQML} = SDRAM_A[12:11];

// karabas: the variables of the always block of upstream
reg [CAS_LATENCY+1:0] data_ready_delay = 0;
reg        old_we = 1'b0, old_rd = 1'b0;
reg        vid_rd1 = 1'b0, vid_rd2 = 1'b0;
reg  [7:0] save_data = 8'd0;
reg        save_we = 1'b0;
reg        refresh = 1'b0;
reg        cache_we = 1'b1;
reg [15:0] cache_data = 16'd0;
reg [15:0] ram_data = 16'd0;
reg [24:0] cache_addr = 25'd0;
reg  [1:0] cli = 2'd0;
reg  [3:0] state = STATE_STARTUP;

always @(posedge clk) begin
	dq_oe    <= 1'b0;   // karabas: was SDRAM_DQ <= 16'bZ
	ram_data <= dq_in;
	command  <= CMD_NOP;

	if(~&refresh_count) refresh_count <= refresh_count+1'b1;

	data_ready_delay <= data_ready_delay >> 1;

	if(data_ready_delay[1] && !cli) ram_busy <= 0;
	if(data_ready_delay[0]) begin
		case(cli)
			0: begin dout <= save_addr[0] ?  ram_data[15:8] : ram_data[7:0];     cache_data <= ram_data; end
			1:  vid_data1 <= save_addr[0] ? {ram_data[7:0],   ram_data[15:8]} : {ram_data[15:8], ram_data[7:0]};
			2:  vid_data2 <= save_addr[0] ? {ram_data[7:0],   ram_data[15:8]} : {ram_data[15:8], ram_data[7:0]};
			default: ;
		endcase
	end

	old_we <= we;
	old_rd <= rd;
	if((~old_we & we) | (~old_rd & rd)) begin
		if(~cache_we & ~we & (cache_addr[24:1] == addr[24:1])) dout <= addr[0] ? cache_data[15:8] : cache_data[7:0];
			else ram_busy <= 1;
	end

	case(state)
		STATE_STARTUP: begin
			SDRAM_A    <= 0;
			SDRAM_BA   <= 0;

			// All the commands during the startup are NOPS, except these
			if(refresh_count == startup_refresh_max-31) begin
				// ensure all rows are closed
				command     <= CMD_PRECHARGE;
				SDRAM_A[10] <= 1;  // all banks
				SDRAM_BA    <= 2'b00;
			end else if (refresh_count == startup_refresh_max-23) begin
				// these refreshes need to be at least tREF (66ns) apart
				command     <= CMD_AUTO_REFRESH;
			end else if (refresh_count == startup_refresh_max-15)
				command     <= CMD_AUTO_REFRESH;
			else if (refresh_count == startup_refresh_max-7) begin
				// Now load the mode register
				command     <= CMD_LOAD_MODE;
				SDRAM_A     <= MODE;
			end

			if(&refresh_count) begin
				state   <= STATE_IDLE;
				refresh_count <= 0;
			end
		end

		STATE_IDLE_7: state <= STATE_IDLE_6;
		STATE_IDLE_6: state <= STATE_IDLE_5;
		STATE_IDLE_5: state <= STATE_IDLE_4;
		STATE_IDLE_4: state <= STATE_IDLE_3;
		STATE_IDLE_3: state <= STATE_IDLE_2;
		STATE_IDLE_2: state <= STATE_IDLE_1;
		STATE_IDLE_1: state <= STATE_IDLE;

		STATE_IDLE: begin
			if((~old_we & we) | (~old_rd & rd & ((cache_addr[24:1] != addr[24:1]) | cache_we)) | ram_busy) begin
				cli         <= 0;
				save_we     <= we;
				save_data   <= din;
				save_addr   <= addr;
				SDRAM_A     <= addr[13:1];
				SDRAM_BA    <= addr[24:23];
				state       <= STATE_OPEN_1;
				command     <= CMD_ACTIVE;
				cache_addr  <= addr;
				cache_we    <= we;
				if(refresh_count > cycles_per_refresh) refresh <= 1;
			end else if(vid_rd1 != vid_rd) begin
				cli         <= 1;
				save_we     <= 0;
				save_data   <= 0;
				save_addr   <= vid_addr1;
				SDRAM_A     <= vid_addr1[13:1];
				SDRAM_BA    <= vid_addr1[24:23];
				state       <= STATE_OPEN_1;
				command     <= CMD_ACTIVE;
				vid_rd1     <= vid_rd;
			end else if(vid_rd2 != vid_rd) begin
				cli         <= 2;
				save_we     <= 0;
				save_data   <= 0;
				save_addr   <= vid_addr2;
				SDRAM_A     <= vid_addr2[13:1];
				SDRAM_BA    <= vid_addr2[24:23];
				state       <= STATE_OPEN_1;
				command     <= CMD_ACTIVE;
				vid_rd2     <= vid_rd;
			end else if(refresh) begin
				cli         <= 3;
				state       <= STATE_IDLE_7;
				command     <= CMD_AUTO_REFRESH;
				refresh     <= 0;
				refresh_count <= 0;
			end
		end

		STATE_OPEN_1: begin
			SDRAM_A     <= {save_we & ~save_addr[0], save_we &  save_addr[0], 2'b10, save_addr[22:14]};
			state       <= save_we ? STATE_WRITE : STATE_READ;
		end

		STATE_READ: begin
			state       <= STATE_IDLE_5;
			command     <= CMD_READ;
			data_ready_delay[CAS_LATENCY+1] <= 1;
		end

		STATE_WRITE: begin
			state       <= STATE_IDLE_2;
			command     <= CMD_WRITE;
			dq_out      <= {save_data, save_data};  // karabas: was SDRAM_DQ <= ...
			dq_oe       <= 1'b1;
			if(!cli) ram_busy <= 0;
		end
		default: ;
	endcase

	if(init) begin
		state <= STATE_STARTUP;
		refresh_count <= startup_refresh_max - sdram_startup_cycles;
	end
end

endmodule
