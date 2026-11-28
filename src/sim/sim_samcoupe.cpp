// Verilator harness of samcoupe_core (machine + SID) (clk_sys 96 MHz).
//   Vsamcoupe_core [--frames N] [--ppm PREFIX] [--key CODE@FRAME[:LEN]]... [--ext] [--speed S]
//                     [--disk1 FILE] [--wav FILE] [--dump ADDR:LEN@FRAME]
//                     [--save FILE@FRAME] [--restore FILE] [--rom FILE] [--mount-frame N]
// --mount-frame mounts --disk1 at the start of frame N (default: right after the reset); the options
// (--speed, --ext) are set again after --restore.
// --rom loads a test ROM (up to 32 KB) through bios_wr while the reset is held, instead of ROM 3.0.
// --save writes the whole state (model + memory + harness) at the start of FRAME, --restore continues from it
// (frame numbers stay absolute): the ROM boot (~30 frames, minutes) runs once.
// Memory: 512 KB main + 4 MB external (ram_addr bit 22) as the MiSTer sdram.sv: CPU byte port, two video
// word reads {mem[a+1], mem[a]} on a vid_rd toggle. Frames: pixels on ce_pix while de, a line per hs rise,
// a frame per vs rise; each frame prints its CRC, --ppm writes PREFIX_NNN.ppm.
// Keys: PS/2 set 2 codes in the MiSTer ps2_key format (bit 10 toggles per event, bit 9 = pressed,
// bit 8 = E0 prefix): CODE is hex, E0xx for extended keys; held LEN frames (default 3).
#ifdef SIM_BOARD
// the board path of the disks: sim_board = samcoupe_core + samcoupe_sd_sdc on clk_bus (half of clk_sys,
// edges with clk_sys as on the board); this harness plays the sdc_* side of kg_l2_img
#include "Vsim_board.h"
typedef Vsim_board Top;
#else
#include "Vsamcoupe_core.h"
typedef Vsamcoupe_core Top;
#endif
#include "verilated.h"
#include "verilated_save.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cstdint>
#include <string>
#include <vector>

static std::vector<uint8_t> mem(8u << 20);
struct Key { unsigned code; int frame, len; };

static uint32_t crc32(const uint8_t *p, size_t n) {
	uint32_t c = 0xFFFFFFFF;
	for (size_t i = 0; i < n; i++) { c ^= p[i]; for (int k = 0; k < 8; k++) c = (c >> 1) ^ (0xEDB88320 & -(c & 1)); }
	return ~c;
}

int main(int argc, char **argv) {
	int frames = 50, speed = 0, mount_frame = -1;
	bool ext_off = true;
	std::string ppm, disk1, wav;
	std::vector<Key> keys;
	struct Dump { unsigned addr, len; int frame; };
	std::vector<Dump> dumps;
	std::string save_file, restore_file, rom_file;
	std::vector<uint8_t> rom;
	int save_frame = -1;
	for (int i = 1; i < argc; i++) {
		std::string a = argv[i];
		auto next = [&]() { if (i + 1 >= argc) { fprintf(stderr, "%s needs a value\n", a.c_str()); exit(2); } return std::string(argv[++i]); };
		if (a == "--frames") frames = atoi(next().c_str());
		else if (a == "--ppm") ppm = next();
		else if (a == "--ext") ext_off = false;
		else if (a == "--speed") speed = atoi(next().c_str());
		else if (a == "--disk1") disk1 = next();
		else if (a == "--wav") wav = next();
		else if (a == "--key") {
			std::string v = next(); Key k{0, 0, 3};
			sscanf(v.c_str(), "%x@%d:%d", &k.code, &k.frame, &k.len); keys.push_back(k);
		} else if (a == "--dump") {
			std::string v = next(); Dump d{0, 0, 0};
			sscanf(v.c_str(), "%x:%x@%d", &d.addr, &d.len, &d.frame); dumps.push_back(d);
		} else if (a == "--save") {
			std::string v = next(); size_t at = v.rfind('@');
			save_file = v.substr(0, at); save_frame = atoi(v.c_str() + at + 1);
		} else if (a == "--restore") restore_file = next();
		else if (a == "--rom") rom_file = next();
		else if (a == "--mount-frame") mount_frame = atoi(next().c_str());
		else { fprintf(stderr, "unknown option %s\n", a.c_str()); return 2; }
	}
	if (!rom_file.empty()) {
		FILE *f = fopen(rom_file.c_str(), "rb"); if (!f) { perror(rom_file.c_str()); return 2; }
		rom.resize(32768); size_t n = fread(rom.data(), 1, rom.size(), f); fclose(f); rom.resize(n);
	}
	std::vector<uint8_t> img1;
	if (!disk1.empty()) {
		FILE *f = fopen(disk1.c_str(), "rb"); if (!f) { perror(disk1.c_str()); return 2; }
		fseek(f, 0, SEEK_END); img1.resize(ftell(f)); fseek(f, 0, SEEK_SET);
		if (fread(img1.data(), 1, img1.size(), f) != img1.size()) { perror(disk1.c_str()); return 2; }
		fclose(f);
	}
	// drive 1 as the MiSTer hps_io block interface: img_mounted pulse (the WD1793 scans the image on
	// its fall), sd_rd -> sd_ack + 512 bytes on sd_buff_wr (one per 2 clocks), sd_wr -> the bytes of
	// sd_buff_din written back
	int sd_state = 0, sd_pos = 0; uint32_t sd_lba = 0; bool sd_write = false;
#ifdef SIM_BOARD
	uint64_t mount_at = img1.empty() ? 0 : 5000 + 65536;
#else
	uint64_t mount_at = img1.empty() ? 0 : 5000 + 32768;
#endif
	unsigned sd_reads = 0, sd_writes = 0;

	Verilated::commandArgs(argc, argv);
	auto *m = new Top;
	m->opt_cpu_speed = speed; m->opt_zx_speed = 0; m->opt_ext_off = ext_off;
	m->joystick_0 = 0; m->joystick_1 = 0; m->ps2_mouse = 0; m->ps2_key = 0;
	m->mem_ready = 1; m->reset_in = 1; m->tape_in = 0;
#ifndef SIM_BOARD
	m->img_mounted = 0; m->sd_ack = 0;
#endif

	const int W = 1024, H = 320;
	std::vector<uint8_t> fb(W * H * 3);
	int x = 0, y = 0, frame = 0, maxx = 0, maxy = 0;
	unsigned old_hs = 0, old_vs = 0, old_vidrd = 0, toggle = 0;
	std::vector<int16_t> audio;
	uint64_t cyc = 0;
	FILE *wf = nullptr;
	if (!restore_file.empty()) {
		VerilatedRestore rs; rs.open(restore_file.c_str());
		rs >> *m;
		rs.read(mem.data(), mem.size());
		rs.read(&frame, sizeof frame); rs.read(&cyc, sizeof cyc); rs.read(&toggle, sizeof toggle);
		rs.read(&old_hs, sizeof old_hs); rs.read(&old_vs, sizeof old_vs); rs.read(&old_vidrd, sizeof old_vidrd);
		rs.close();
		printf("restored %s at frame %d\n", restore_file.c_str(), frame);
		m->opt_cpu_speed = speed; m->opt_ext_off = ext_off;
	}
	if (mount_frame >= 0) mount_at = 0;

#ifdef SIM_BOARD
	// kg_l2_img model (clk_bus): 0 idle, 1 waiting (the mcu), 2 bytes out, 3 done
	int k_state = 0, k_wait = 0, k_pos = 0, k_slot = 0; uint32_t k_lba = 0; bool k_write = false;
	m->sdc_img_mounted = 0; m->img_wp = 0; m->sdc_busy = 0; m->sdc_done = 0; m->sdc_slot = 0;
	m->sdc_byte_in_strobe = 0; m->sdc_byte_addr = 0; m->sdc_byte_in_data = 0;
#endif
	while (frame < frames) {
		if (frame == save_frame && x == 0 && y == 0 && !save_file.empty()) {
			VerilatedSave os; os.open(save_file.c_str());
			os << *m;
			os.write(mem.data(), mem.size());
			os.write(&frame, sizeof frame); os.write(&cyc, sizeof cyc); os.write(&toggle, sizeof toggle);
			os.write(&old_hs, sizeof old_hs); os.write(&old_vs, sizeof old_vs); os.write(&old_vidrd, sizeof old_vidrd);
			os.close();
			printf("saved %s at frame %d\n", save_file.c_str(), frame);
			save_file.clear();
		}
		if (cyc < rom.size()) { m->bios_wr = 1; m->bios_addr = cyc; m->bios_data = rom[cyc]; }
		else m->bios_wr = 0;
		if (cyc == 2000 + rom.size()) m->reset_in = 0;
		// keys: press at the start of the frame, release LEN frames later
#ifdef SIM_BOARD
		bool bus_edge = !(cyc & 1);
		m->clk_sys = 0; if (bus_edge) m->clk_bus = 0; m->eval();
		m->clk_sys = 1; if (bus_edge) m->clk_bus = 1; m->eval();
#else
		m->clk_sys = 0; m->eval();
		m->clk_sys = 1; m->eval();
#endif
		cyc++;
		// memory (registered like the sdram.sv dout: valid on the next clock)
		uint32_t a = m->ram_addr & 0x7FFFFF;
		if (m->ram_we) mem[a] = m->ram_din;
		m->ram_dout = mem[a];
		m->ram_busy = 0;
		if (m->vid_rd != old_vidrd) {
			old_vidrd = m->vid_rd;
			uint32_t v1 = m->vid_addr1 & 0x7FFFE, v2 = m->vid_addr2 & 0x7FFFE;
			m->vid_data1 = mem[v1] | (mem[v1 + 1] << 8);
			m->vid_data2 = mem[v2] | (mem[v2 + 1] << 8);
		}
#ifdef SIM_BOARD
		if (bus_edge) {
			if (mount_frame >= 0 && frame == mount_frame && !img1.empty() && !mount_at) mount_at = cyc + 1;
			m->sdc_img_mounted = 0; m->sdc_done = 0; m->sdc_byte_in_strobe = 0;
			// the mounts as the firmware sends them (link_img_mount): an eject (size 0) before each image,
			// and the eject of the empty drive 2 right after drive 1
			if (mount_at && mount_at != 1) {
				static const struct { unsigned dt, slot; bool img; } mseq[] = { { 0, 0, false }, { 200, 0, true }, { 400, 1, false } };
				static int mi = 0;
				if (cyc >= mount_at + mseq[mi].dt) {
					m->sdc_img_mounted = 1u << mseq[mi].slot;
					m->sdc_img_size = mseq[mi].img ? img1.size() : 0;
					if (++mi == 3) mount_at = 1;
				}
			}
			switch (k_state) {
			case 0: {
				unsigned req = (m->sdc_rd | m->sdc_wr) & 0xFF;
				if (req) {
					k_slot = __builtin_ctz(req); k_write = (m->sdc_wr >> k_slot) & 1; k_lba = m->sdc_sector;
					m->sdc_slot = k_slot; m->sdc_busy = 1; k_wait = 300; k_pos = 0; k_state = 1;
					if (k_write) sd_writes++; else sd_reads++;
				}
				break; }
			case 1: if (--k_wait == 0) k_state = 2; break;
			case 2:
				if (k_write) { if (++k_pos >= 512 * 4) k_state = 3; break; }
				if ((k_pos & 3) == 0) {
					uint32_t o = k_lba * 512 + (k_pos >> 2);
					m->sdc_byte_addr = k_pos >> 2; m->sdc_byte_in_data = (k_slot == 0 && o < img1.size()) ? img1[o] : 0;
					m->sdc_byte_in_strobe = 1;
				}
				if (++k_pos >= 512 * 4) k_state = 3;
				break;
			case 3: m->sdc_busy = 0; m->sdc_done = 1; k_state = 0; break;
			}
		}
#else
		// drive 1
		if (mount_frame >= 0 && frame == mount_frame && !img1.empty() && !mount_at) mount_at = cyc + 1;
		if (mount_at) {
			if (cyc == mount_at) { m->img_mounted = 1; m->img_size = img1.size(); m->img_readonly = 0; m->img_layout = 0; }
			if (cyc == mount_at + 16) m->img_mounted = 0;
		}
		m->sd_buff_wr = 0;
		switch (sd_state) {
		case 0:
			if (m->sd_rd & 1) { sd_lba = m->sd_lba1; sd_write = false; sd_state = 1; sd_reads++; }
			else if (m->sd_wr & 1) { sd_lba = m->sd_lba1; sd_write = true; sd_state = 1; sd_writes++; }
			else if (m->sd_rd & 2 || m->sd_wr & 2) m->sd_ack = 2, sd_state = 4; // drive 2: no image, just ack
			break;
		case 1: m->sd_ack = 1; sd_pos = 0; sd_state = 2; break;
		case 2: {
			uint32_t o = sd_lba * 512 + (sd_pos >> 1);
			if (sd_pos & 1) {
				if (sd_write && o < img1.size()) img1[o] = m->sd_buff_din1;
			} else {
				m->sd_buff_addr = sd_pos >> 1;
				if (!sd_write) { m->sd_buff_dout = o < img1.size() ? img1[o] : 0; m->sd_buff_wr = 1; }
			}
			if (++sd_pos == 1024) sd_state = 3;
			break; }
		case 3: m->sd_ack = 0; sd_state = 0; break;
		case 4: m->sd_ack = 0; sd_state = 0; break;
		}
#endif
		// video
		if (m->ce_pix) {
			if (m->vga_de && x < W && y < H) {
				uint8_t *p = &fb[(y * W + x) * 3]; p[0] = m->vga_r; p[1] = m->vga_g; p[2] = m->vga_b;
			}
			if (m->vga_de) { x++; if (x > maxx) maxx = x; }
		}
		if (m->vga_hs && !old_hs) { if (x) { y++; if (y > maxy) maxy = y; } x = 0; }
		old_hs = m->vga_hs;
		if (cyc % 2000 == 0) audio.push_back((int16_t)m->audio_l); // 48 kHz
		if (m->vga_vs && !old_vs) {
			int fw = maxx < W ? maxx : W, fh = maxy < H ? maxy : H;
			std::vector<uint8_t> img(fw * fh * 3);
			for (int r = 0; r < fh; r++) memcpy(&img[r * fw * 3], &fb[r * W * 3], fw * 3);
			printf("frame %3d %dx%d crc %08x\n", frame, fw, fh, crc32(img.data(), img.size()));
			if (!ppm.empty() && fw && fh) {
				char n[512]; snprintf(n, sizeof n, "%s_%03d.ppm", ppm.c_str(), frame);
				FILE *f = fopen(n, "wb"); fprintf(f, "P6\n%d %d\n255\n", fw, fh); fwrite(img.data(), 1, img.size(), f); fclose(f);
			}
			for (auto &d : dumps) if (d.frame == frame) {
				printf("dump %05x:", d.addr);
				for (unsigned i = 0; i < d.len; i++) printf(" %02x", mem[(d.addr + i) & 0x7FFFFF]);
				printf("\n");
			}
			frame++;
			std::fill(fb.begin(), fb.end(), 0);
			y = 0; maxx = maxy = 0;
			for (auto &k : keys) {
				bool ext = k.code > 0xFF;
				unsigned base = (ext ? 0x100 : 0) | (k.code & 0xFF);
				if (frame == k.frame) { toggle ^= 1; m->ps2_key = (toggle << 10) | 0x200 | base; }
				if (frame == k.frame + k.len) { toggle ^= 1; m->ps2_key = (toggle << 10) | base; }
			}
		}
		old_vs = m->vga_vs;
	}
	if (!wav.empty() && (wf = fopen(wav.c_str(), "wb"))) {
		uint32_t n = audio.size() * 2;
		uint32_t h[11] = {0x46464952, 36 + n, 0x45564157, 0x20746d66, 16, 0x00010001, 48000, 96000, 0x00100002, 0x61746164, n};
		fwrite(h, 4, 11, wf); fwrite(audio.data(), 2, audio.size(), wf); fclose(wf);
	}
	int16_t lo = 32767, hi = -32768;
	for (auto s : audio) { if (s < lo) lo = s; if (s > hi) hi = s; }
	printf("cycles %llu, audio %d..%d, sd reads %u writes %u\n", (unsigned long long)cyc, lo, hi, sd_reads, sd_writes);
	delete m;
	return 0;
}
