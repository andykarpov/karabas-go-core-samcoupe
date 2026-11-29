# SAM Coupé core for Karabas Go / Mini / Mini G

[Русская версия](README.ru.md)

The SAM Coupé (MGT, 1989) for the Karabas Go board family (Xilinx Spartan-6 XC6SLX25). A port of the [MiSTer SAM Coupé core](https://github.com/MiSTer-devel/SAM-Coupe_MiSTer) by Sorgelig, with a free SID and the board glue of [karabas-go-modules](https://github.com/andykarpov/karabas-go-modules).

| Board | Core file | Video | Sound |
|---|---|---|---|
| Karabas Go | `samcoupe.kg` | VGA | I2S DAC (PCM5102) |
| Karabas Mini | `samcoupe.kg` | HDMI | HDMI, analog output (sigma-delta), line in |
| Karabas Mini G | `samcoupe.kg` | HDMI | HDMI, I2S DAC, line in |

The core file is in `src/`. The SAM ROM 3.0 is built in (its binaries are distributed with the permission of the ROM author, Dr Andy Wright: [simonowen/samrom](https://github.com/simonowen/samrom)). No disk images are included: put your own `.mgt` / `.dsk` / `.img` files on the SD card in `/samcoupe`. Many SAM disks are free to download from [World of SAM](https://www.worldofsam.org/).

Status: checked on Mini G (BASIC, the keyboard, disks: MGT and EDSK games and demos boot, SAA1099 sound). The Go and Mini builds have not been run on a board yet.

## Features

- **The machine of the MiSTer core:** Z80 at 6 MHz with the original memory and video timings (contention), 512 KB of RAM + 4 MB of external RAM, the four screen modes, turbo 6 / 9.6 / 12 / 24 MHz, a speed mode for the ZX Spectrum programs.
- **Disks:** two drives. Drive 1: MGT, IMG (+D layout) and EDSK (`.dsk`, up to 1 MB, basic copy protection only); drive 2: MGT and IMG. Writes go back to the image on the SD card (not yet checked on a board). A disk put into drive 1 at the stripes screen starts by itself (autostart); F9 at the stripes screen boots drive 1.
- **Sound:** SAA1099 (stereo), the beeper, the SAM DAC on the printer port, a SID 6581 (a free implementation: the voices of Jan Derogee's VHDL SID and the filter of Walter Puccio, via [CornN64/C64-SID-on-a-FPGA](https://github.com/CornN64/C64-SID-on-a-FPGA); not the SID of the MiSTer core). The line input of the board (and its MIDI synth) is mixed in (Mini G, Mini).
- **Video:** the picture line-doubled to 1536 x 624 at 50 Hz (31.25 kHz, pixel clock 48 MHz), centred, with the border.
- **Input:** the USB keyboard, the USB mouse (the SAM mouse), USB pads as the SAM / Sinclair and Kempston joysticks.
- **The board:** the tape input and output (the EAR / MIC of the SAM) with a tape monitor in the OSD, MIDI OUT (port FD), the level meters of the front panel.

Not done: EDSK on drive 2, the SID 8580, save states.

## Getting started

1. Copy `samcoupe.kg` (one file for Go, Mini and Mini G) to the root of the SD card.
2. Put your disk images in `/samcoupe` on the SD card.
3. Choose SAM Coupe in the core menu: the SAM starts with its stripes screen (MILES GORDON TECHNOLOGY, SAM Coupé 512K).

"Menu" is the Windows key of the keyboard.

## Running a disk

1. At the stripes screen press **Menu+F1** (or open the OSD with **Menu** and choose **Disk 1**) and pick an image from `/samcoupe`.
2. The disk starts by itself: the core presses **F9** (BOOT) for you when the image is in the drive. If nothing happens (you pressed a key before, or the machine is in BASIC), press **F12** (reset) and then **F9** at the stripes screen.
3. BOOT loads the DOS from the disk and runs its auto-start program (the menu of the game or demo).

The image stays in the drive: the next time you start the core it is mounted again, so just press **F9** at the stripes screen.

**From BASIC** (the stripes screen, then any key other than F9): type `BOOT` and Enter. Once the DOS is loaded: `DIR` lists the disk, `LOAD "name"` or `LOAD 3` (the file number in the list) loads and runs a program.

**Another disk:** choose it with **Menu+F1** and press **F12**, then **F9**. A game on two disks asks for the second one: put it into Disk 1 too (Menu+F1) and press a key, or into **Disk 2** (Menu+F2) if the game reads drive 2.

**Which files:**

- `.mgt` (819200 bytes): a SAM disk, the usual format.
- `.dsk`: either a raw SAM disk (the same as `.mgt`) or an EDSK (Extended DSK, copy-protected disks); drive 1 only.
- `.img`: a raw disk in the +D track order; set **Disk layout** to **+D IMG** for these (back to **MGT** for the others).
- A disk without the DOS on it (a data disk) cannot be booted: boot a disk with the DOS first, then `DIR` / `LOAD` the data disk.
- If a game does not start, try **CPU speed: Normal** and a reset.

## OSD menu

| Item | Values | Hotkey |
|---|---|---|
| Disk 1 | an image: `.mgt`, `.dsk` (MGT or EDSK), `.img` | Menu+F1 |
| Disk 2 | an image: `.mgt`, `.img` | Menu+F2 |
| Disk layout | MGT / +D IMG (the layout of the `.img` files) | |
| CPU speed | Normal (6 MHz with the original wait states) / 6 MHz / 9.6 MHz / 12 MHz / 24 MHz | Menu+S |
| ZX speed | Emulated / Full / Real (3.5 MHz: clean beeper sound in ZX Spectrum games) | |
| Ext. RAM | Off / On (the 4 MB of external RAM; takes effect at the next reset) | |
| Tape monitor | Off / In / Out / Both (the tape signals in the sound) | Menu+T |
| Reset | resets the machine | F12 |

## Keyboard

As in the MiSTer core: most PC keys are the same SAM keys. **F1–F10** are the SAM keys **F1–F0**, **Alt** is **Symbol**, **Left Shift** is **Shift**. **Right Shift** is not a SAM key: with it the keys give the symbols printed on the PC keyboard (Right Shift + 6...0, and so on). **Right Shift + Ctrl** switches to a layout for ZX Spectrum programs (the arrows as Caps Shift + 5...8). **F11** is the NMI button, **Ctrl+F11** resets, **Alt+F11** is a cold reset (the disks stay mounted).

## Building

Clone with `--recursive` (the `modules` submodule). ISE 14.7: `cd src && make` for all boards or `make minig` for one. The Mini and Go tops (and the timing part of their ucf) are made from the Mini G top by `src/tools/mktops.py`; `src/rtl/sv2v/samcoupe_machine.v` from the SystemVerilog by `src/tools/sv2v.sh`.

Checks: `src/sim/run_checks.sh` (about 2 minutes): the machine in Verilator (T80 and the SID through `ghdl --synth`) running the own test ROMs of `src/sim/tests`: the screen modes 4 and 3, the interrupts, the keyboard and the SAA1099, a disk read through the drive, the SID; also the disk path of the board (the mounter bridge on its clock, the mounts in the order the firmware sends them). The plan and the design notes are in [docs/PLAN.md](docs/PLAN.md) (Russian).

## Licence

GPL-2.0 (see [LICENSE](LICENSE)), as the MiSTer core. The SID: MIT (CornN64) with Jan Derogee's terms for the voices ("everyone may use it, when changes are made make them public for the benefit of all, keeping it open source"), see `upstream/SOURCE.txt`. The SAM ROM 3.0: distributed with the permission of its author, Dr Andy Wright.

SAM Coupé is a trademark of its owners. This project is not affiliated with them.
