# План ядра SAM Coupé для Karabas Go / Mini / Mini G

Цель: ядро SAM Coupé для плат Karabas (XC6SLX25, ISE 14.7). ПЗУ 3.0 — в `.kg`, образы дисков (MGT / IMG / EDSK) — файлами с SD через прошивку. Загрузчика и soft-CPU в ядре нет. Открытые вопросы: `docs/BACKLOG.md`.

## Что изучено (2026-11-28)

| Проект | Что есть | Лицензия | Роль |
|---|---|---|---|
| [MiSTer-devel/SAM-Coupe_MiSTer](https://github.com/MiSTer-devel/SAM-Coupe_MiSTer) (Sorgelig, 9888045, 2026-06-03) | точные тайминги CPU и видео (contention), 512 КБ + 4 МБ внешней RAM, турбо 6 / 9,6 / 12 / 24 МГц, режим скорости ZX, 2 × WD1793 (EDSK / MGT / IMG, запись на диск 1), SAA1099, SID, SAM DAC на LPT, мышь, MIDI (только флаг занятости), джойстики | GPL-2 | **основа** |
| sorgelig/SAMCoupe_MIST (2020) | старая версия того же кода | GPL-2 | — |
| ZXMicroJack/sam-coupe (2023, ZX-Uno / ZXTres) | ядро McLeod: tv80, wd1770, SRAM; только MGT, «эффекты бордюра плохие из-за contention» | — | нет |
| [simonowen/samrom](https://github.com/simonowen/samrom) | исходник ПЗУ 3.0 (GPL-2) и бинарники «с разрешения автора ПЗУ, Dr Andy Wright»; `bios.mif` MiSTer == `roms/ROM30` (md5 1bc4fa10…) | GPL-2 | ПЗУ в `.kg` |

**SID в MiSTer-ядре** (`rtl/sid/`, Gideon Zweijtzer): «not supposed to be used in other projects without written permission» — **не импортирован** и не используется. Кандидаты на замену: [CornN64/C64-SID-on-a-FPGA](https://github.com/CornN64/C64-SID-on-a-FPGA) (MIT, VHDL-93, линия Papilio, фильтр Walter Puccio); SID нового C64_MiSTer (SV, фильтр из reDIP-SID под CERN-OHL-S v2 — совместимость с GPL-2 под вопросом).

## Решения (пользователь, 2026-11-28)

1. **v1 = всё, что есть в MiSTer:** машина, SAA1099, 2 дисковода с записью, 4 МБ внешней RAM, турбо, мышь, MIDI, джойстики, SAM DAC + базовый набор платы (ниже).
2. **SID — свободная замена** на том же порту; если не найдётся или не влезет — в беклог.
3. **Диск 2 без EDSK** (только MGT / IMG): EDSK стоит ~2 600 LUT + 7 RAMB16 на дисковод, с двумя EDSK ядро не влезает. Диск 1 — EDSK / MGT / IMG.
4. Репо `karabas-go-core-samcoupe` — локальный, публичный при релизе. Лицензия ядра — GPL v2.

Предложено (поменять — сказать):

5. Имя ядра `samcoupe` (`samcoupe.kg`), папка на SD `/samcoupe`.
6. Вывод 720 × 576 @ 50 Гц (как у ZX-ядер): строка 15 кГц удваивается (буфер строки в BRAM, 768 точек в режиме 512).
   **Изменено 2026-11-29 (ветка fix-hdmi48):** в Ф3 вышло 768 × 624 на 24 МГц (сэмпл ASIC = клок), а это ниже минимума TMDS 25 МГц: с HDMI-звуком приёмники теряли картинку на ~1 с каждые 5–10 с (на захвате ровно 9,98 с; с DVI only — нет). Теперь `clk_pix` 48 МГц (= `clk_bus`): 1536 × 624 @ 50,08 Гц, каждый сэмпл ×2, de 1280 × 576, бланк 256 клоков; сериализатор 240 МГц, АЦП на своём `clk_adc` 24 МГц.

## Базовый набор платы (в каждом верхе, Ф3)

- Аудио-пики L / R в MCU (`audio_peaks`), АЦП PCM1808 в микс (Mini G / Go), `FT_CLK_OUT` ~8 МГц (Mini / Mini G).
- **Лента:** TAPE_IN → бит 6 порта FE (`tape_in` машины), TAPE_OUT ← MIC (порт FE бит 3, `tape_out`), `kg_tape_monitor` + пункт OSD «Tape monitor».
- **MIDI_TX:** у SAM настоящий MIDI-выход (порт FD): UART 31 250 бод из `midi_data` / `midi_wr` машины.

## Архитектура (черновик)

```
 samcoupe_machine ── тело SAMCoupe.sv без hps_io / pll / sdram / video_freak:
                     T80pa + ASIC-порты + video (contention) + SAA1099 + 2 × WD1793 + клавиатура / мышь
                  ── BRAM: ПЗУ 32 КБ (16 RAMB16), буферы и таблицы WD1793
 память ─────────── порт CPU (512 КБ основной + 4 МБ внешней), 2 видео-чтения слов основной RAM (96 МГц)
 kg_mcu ─────────── образы дисков (sd_* блоки по 512 байт), HID (ps2_key / ps2_mouse), OSD
 видео ─────────── 15 кГц RGB → удвоение строк → 720 × 576 @ 50 Гц HDMI / VGA
 SID ───────────── свободная реализация на порту D4
```

clk_sys = 96 МГц (ce_24m = /4, ce_6m = /16, PSG 8 МГц, ce_1m). В SDC MiSTer multicycle 2 для cpu / psg / video и регистров hmpr / lmpr / brdr — те же ограничения в UCF.

## Фазы

Одна ветка на фазу, слияние в локальный master в конце фазы.

### Ф0. Импорт, машина, оценка размера
- `src/rtl/samcoupe/` — RTL MiSTer 9888045 без SID (коммит импорта), правки `karabas:`.
- `src/rtl/karabas/samcoupe_machine.sv` — машина с портами памяти / дисков / видео / звука / ленты / MIDI / внешнего SID.
- `src/tools/sv2v.sh` → `rtl/sv2v/samcoupe_machine.v`; `make samcoupe-xst`, `make samcoupe-report`.

Правки для XST (поведение не меняется): `video.sv` — без `video_mixer` (сырой RGB, синхры, ce_pix); `wd1793.sv` — `buff_wr`, `spt_addr` из generate на уровень модуля; `keyboard.sv`, машина — регистры с начальным значением вне `always` (sv2v делал из них блокирующие присваивания); T80 — `entity work.` в прямых инстансах; ПЗУ — `$readmemh` из `rtl/karabas/samrom30.hex` (`tools/mif2hex.py`).

XST (`-iobuf NO`, xc6slx25-2):

| Сборка | LUT | FF | RAMB16 | XST, МГц |
|---|---|---|---|---|
| два WD1793 с EDSK | 10 410 (69 %) | 5 015 | 31 | 59 (путь в SAA1099, multicycle у MiSTer) |
| **диск 2 без EDSK (итог Ф0)** | **8 011 (53 %)** | 3 423 | 25 | 59 |

По модулям (keep_hierarchy): WD1793 2 940 × 2, T80pa 1 833, SAA1099 766, video 495, верх 336, клавиатура 259, мышь 163, softmuter 82. WD1793 отдельно: EDSK=1 3 312 LUT / 8 RAMB16, EDSK=0 681 / 1.

**Итог Ф0 (2026-11-28, ветка f0-import):** `samcoupe_machine` 8 011 LUT / 25 RAMB16 (ПЗУ 16, WD1793 диска 1 8, диска 2 1). Оценка платы: + SID ~1,5–2k + обвязка ~2,5k ≈ 12k LUT (~80 %). 59 МГц XST — без multicycle; настоящая проверка 96 МГц — PAR в Ф3 (если не сойдётся, урезать турбо 24 МГц решает пользователь). Следующая — Ф1 (симуляция).

### Ф1. Симуляция
- sv2v-Verilog машины + T80 через `ghdl --synth` → Verilator, модель памяти, кадр в PNG: экран загрузки ПЗУ (полосы), BASIC.
- Свои короткие тесты (порты, режимы экрана 1–4, прерывания строки / кадра, SAA1099).

**Итог Ф1 (2026-11-28, ветка f1-sim).**
- `src/sim/run_sim.sh` (из `src/`): T80 → `ghdl --synth -fsynopsys` → Verilog (имена `\reg`, `do` переименовываются sed), sv2v-машина, Verilator `--savable` + `sim_samcoupe.cpp`. Модель: память 512 КБ + 4 МБ как `sdram.sv` MiSTer (байтовый порт CPU, 2 чтения слов видео по переключению `vid_rd`), кадры PPM / CRC, клавиши PS/2 в формате `ps2_key`, WAV, дампы памяти, диск 1 через `sd_*` (импульс `img_mounted`, блоки по 512 байт), `--rom` (своё ПЗУ через `bios_wr`), `--save FILE@FRAME` / `--restore FILE`. **~6 с на кадр** (280 тыс. тактов / с).
- **ПЗУ 3.0 грузится до экрана полос** «MILES GORDON TECHNOLOGY plc © 1990 SAM Coupé 512K» к ~29-му кадру (~3 мин); снимок `--save sim/build/boot.sav@32`, с него пробел → BASIC (курсор) за 3 кадра.
- Особенность MiSTer: после сброса `turbo_boot` (24 МГц, экран выключен, `soff`), пока порт FE не прочитан дважды. Свои ПЗУ делают настройку на 24 МГц и потом дважды читают FE (`boot_end` в `tests/sam.h.asm`).
- `src/sim/run_checks.sh` (~1 мин 40 с, по 2 модели; `check.py`), свои ПЗУ (sjasmplus `--raw`; промежуток `org` он не заполняет — `ds`): **mode4** (16 полос × 16 точек, цвета CLUT точно), **mode3** (512 точек, кадр 656 шириной; значение точки 1 → CLUT 2, 2 → CLUT 1, как `video.sv`), **io** (прерывания кадра и строки 100, ряд клавиатуры с Z, SAA1099 канал 0 = 652,7 Гц точно), **fdc** (WD1793 диска 1: restore, чтение T0/S0/1, seek 2, чтение T2/S1/5 из MGT через `sd_*`) — все PASS.
- Правки T80 для ghdl: маска `"000000111"` (было `x"7"`), метка `u_alu` (как в core-sms).
- Не проверено в симуляции: запись на диск, EDSK, мышь, внешняя RAM, режимы 1 / 2, турбо-режимы.

### Ф2. SID
- Свободная реализация (CornN64, MIT) на порту D4, XST; не влезет — в беклог.

**Итог Ф2 (2026-11-28, ветка f2-sid).**
- Источник: [CornN64/C64-SID-on-a-FPGA](https://github.com/CornN64/C64-SID-on-a-FPGA) a499b1a (MIT, Walter Puccio): голоса — VHDL SID **Jan Derogee** (через Papilio C64SID; его условия, как их цитируют MEGA65 / ZPUino: «everyone may use it, when changes are made make them public … keeping it open source»), фильтр `Filter.vhd` — Walter Puccio (C)2016. Вариант hoglet67 / fpga64 из core-bbc не взят: его `sid_filters.vhd` — «(C) Alvaro Lopes, All Rights Reserved» без лицензии. SID нового C64_MiSTer — фильтр под CERN-OHL-S v2.
- `src/rtl/sid/`: `sid_6581.vhd`, `sid_voice.vhd`, `Filter.vhd` (коммит импорта без изменений), правки `karabas:`: один клок + `ce` 1 МГц (голоса, фильтр), регистры пишутся на clk_sys (запись CPU в порт короче 1 мкс), без PWM-ЦАП `SDadc` — наружу `audio_data` (18 бит со знаком) и `active` (громкость ≠ 0, для `softmuter` машины).
- `src/rtl/karabas/samcoupe_core.v` — машина + SID (`sid_wr` машины: порт D4, не в режиме 1, как в MiSTer). XST и симуляция собирают его; верхи плат будут ставить его.
- XST `samcoupe_core`: **8 889 LUT (59 %)**, 3 999 FF, 25 RAMB16, **10 DSP48** (умножители фильтра). XST 34,6 МГц — путь через комбинационные умножители фильтра, а он работает на `ce` 1 МГц: в UCF Ф3 multicycle (96 тактов) для `sid/*`.
- Симуляция: SID через `ghdl --synth --std=93c -fexplicit` (в VHDL-2008 `release` — ключевое слово). Тест **sid** (голос 1, треугольник Fn = 0x4189): 1000,9 Гц при расчётных 1000,0. `softmuter` MiSTer поднимает SID за 0,13–0,26 с (атт. −1 / мкс) — проверка вычитает этот тренд. Уровень SID тихий (p-p 1 848 против 5 397 у канала SAA) — подстроить на плате на слух.
- `run_checks.sh` ~2 мин 50 с: mode4, mode3, io, fdc, sid — все PASS.

### Ф3. Верх Mini G
- Клоки 96 МГц, память, видео 720 × 576, образы дисков, HID, OSD (скорость CPU, режим ZX, внешняя RAM, диски, сброс), звук, базовый набор платы.
- Проверка на плате (спросить перед стендом).

**Итог Ф3 (2026-11-29, ветка f3-minig, сборка 26112906):** Mini G при 96 МГц, все ограничения выполнены: 9 073 LUT (60 %), 81 % слайсов. kg_mcu2 и мост дисков на clk_bus 48 МГц; multicycle в UCF для T80 / PSG / SID. На плате проверены: экран полос, BASIC, клавиатура, OSD, центрирование (H_DE_X 106), BEEP и музыка SAA через HDMI-звук, загрузка с MGT (SAM Demo, Defender, Juggler) и EDSK (Lemmings), образ, смонтированный при старте ядра.
- Главная находка: XST с извлечением FSM перекодировал автоматы `wd1793`, и на плате любой MGT принимался за EDSK (RNF, «19 Loading error»), в симуляции всё работало. Решение — `-fsm_extract NO`. Нашлось только по внутренностям `wd1793`, выведенным на DEBUG.
- Мост `samcoupe_sd_sdc`: монтирования во время сброса машины откладываются; `img_size` свой у каждого диска (прошивка шлёт eject перед образом и eject пустого диска 2); пауза `ack` 127 тактов шины после запроса. Модель платы `sim/run_sim.sh --board` повторяет порядок монтирований прошивки (проверка `fdc_board`).
- Не проверены на плате: диск 2, запись на диск, SID (нет программы под рукой), MIDI, лента, АЦП, мышь.

### Ф4. Go / Mini, README, релиз
- `mktops.py`, сборка всех плат, README en / ru, релиз через karabas-go (спросить про публичность).

**Итог Ф4 (2026-11-29, ветка f4-boards, сборка 26112907):** `src/tools/mktops.py` (по образцу core-sms: пины Mini / Go те же) делает верхи и ucf Go / Mini из Mini G. Go: VGA с V_CLK (clk_pix инверсный), без АЦП, без HDMI. Mini: сигма-дельта на AUDIO_L / R. LUT: Mini G 9 103 (60 %), Mini 9 069 (60 %), Go 7 668 (51 %), все ограничения выполнены. Для Go понадобились multicycle 2 от `hmpr` / `lmpr` / `brdr` (как в SDC MiSTer) и регистр на DEBUG_ADDR (`fdd_led` комбинационный из адреса CPU). Mini G 26112907 проверена на плате (SAM Demo с MGT); Go и Mini на платах не запускались. README.md / README.ru.md. Репозиторий публичный (решение пользователя 2026-11-29).

### Исправление HDMI (ветка fix-hdmi48, 2026-11-29)
- Жалоба пользователей: картинка пропадает каждые N секунд. Захват 26112907: чёрный ~1 с каждые 9,98 с, машина работает; DVI only — без пропаданий; загрузочное меню — без пропаданий. Симуляция планировщика островов `hdmi_tx` (ghdl --synth → Verilator, 12 с модельного времени): острова в бланк 128 клоков влезают. Вероятная причина — пиксельный клок 24 МГц < 25 МГц TMDS, но profi на 24 МГц (768 × 624, бланк 168, hsync после de) со звуком работает, так что точный механизм не доказан. Решение — 48 МГц (см. решение 6): на стенде 60 с без пропаданий, пользователь подтвердил.
