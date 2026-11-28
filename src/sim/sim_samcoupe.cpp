// Verilator harness of samcoupe_machine (clk_sys 96 MHz).
//   Vsamcoupe_machine [--frames N] [--ppm PREFIX] [--key CODE@FRAME[:LEN]]... [--ext] [--speed S]
//                     [--disk1 FILE] [--wav FILE] [--dump ADDR:LEN@FRAME]
// Memory: 512 KB main + 4 MB external (ram_addr bit 22) as the MiSTer sdram.sv: CPU byte port, two video
// word reads {mem[a+1], mem[a]} on a vid_rd toggle. Frames: pixels on ce_pix while de, a line per hs rise,
// a frame per vs rise; each frame prints its CRC, --ppm writes PREFIX_NNN.ppm.
// Keys: PS/2 set 2 codes in the MiSTer ps2_key format (bit 10 toggles per event, bit 9 = pressed,
// bit 8 = E0 prefix): CODE is hex, E0xx for extended keys; held LEN frames (default 3).
#include "Vsamcoupe_machine.h"
#include "verilated.h"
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
	int frames = 50, speed = 0;
	bool ext_off = true;
	std::string ppm, disk1, wav;
	std::vector<Key> keys;
	struct Dump { unsigned addr, len; int frame; };
	std::vector<Dump> dumps;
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
		} else { fprintf(stderr, "unknown option %s\n", a.c_str()); return 2; }
	}
	if (!disk1.empty()) { fprintf(stderr, "--disk1: not yet\n"); return 2; }

	Verilated::commandArgs(argc, argv);
	auto *m = new Vsamcoupe_machine;
	m->opt_cpu_speed = speed; m->opt_zx_speed = 0; m->opt_ext_off = ext_off;
	m->joystick_0 = 0; m->joystick_1 = 0; m->ps2_mouse = 0; m->ps2_key = 0;
	m->mem_ready = 1; m->reset_in = 1; m->tape_in = 0;
	m->img_mounted = 0; m->sd_ack = 0; m->sid_sample = 0; m->sid_active = 0;

	const int W = 1024, H = 320;
	std::vector<uint8_t> fb(W * H * 3);
	int x = 0, y = 0, frame = 0, maxx = 0, maxy = 0;
	unsigned old_hs = 0, old_vs = 0, old_vidrd = 0, toggle = 0;
	std::vector<int16_t> audio;
	uint64_t cyc = 0;
	FILE *wf = nullptr;

	while (frame < frames) {
		if (cyc == 2000) m->reset_in = 0;
		// keys: press at the start of the frame, release LEN frames later
		m->clk_sys = 0; m->eval();
		m->clk_sys = 1; m->eval();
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
	printf("cycles %llu, audio %d..%d\n", (unsigned long long)cyc, lo, hi);
	delete m;
	return 0;
}
