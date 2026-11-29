# Ядро SAM Coupé для Karabas Go / Mini / Mini G

[English version](README.md)

SAM Coupé (MGT, 1989) для плат семейства Karabas Go (Xilinx Spartan-6 XC6SLX25). Порт [ядра SAM Coupé для MiSTer](https://github.com/MiSTer-devel/SAM-Coupe_MiSTer) (Sorgelig) со свободным SID и обвязкой плат из [karabas-go-modules](https://github.com/andykarpov/karabas-go-modules).

| Плата | Файл ядра | Видео | Звук |
|---|---|---|---|
| Karabas Go | `samcoupe.kg` | VGA | I2S ЦАП (PCM5102) |
| Karabas Mini | `samcoupe.kg` | HDMI | HDMI, аналоговый выход (сигма-дельта), линейный вход |
| Karabas Mini G | `samcoupe.kg` | HDMI | HDMI, I2S ЦАП, линейный вход |

Файл ядра лежит в `src/`. ПЗУ SAM 3.0 встроено (бинарники распространяются с разрешения автора ПЗУ, Dr Andy Wright: [simonowen/samrom](https://github.com/simonowen/samrom)). Образов дисков в комплекте нет: положите свои `.mgt` / `.dsk` / `.img` на SD-карту в `/samcoupe`. Много дисков SAM свободно доступно на [World of SAM](https://www.worldofsam.org/).

Состояние: проверено на Mini G (BASIC, клавиатура, диски: игры и демо с MGT и EDSK загружаются, звук SAA1099). Сборки для Go и Mini на плате ещё не запускались.

## Возможности

- **Машина из ядра MiSTer:** Z80 6 МГц с исходными таймингами памяти и видео (contention), 512 КБ ОЗУ + 4 МБ внешней памяти, четыре экранных режима, турбо 6 / 9,6 / 12 / 24 МГц, режим скорости для программ ZX Spectrum.
- **Диски:** два дисковода. Диск 1: MGT, IMG (раскладка +D) и EDSK (`.dsk`, до 1 МБ, только простая защита от копирования); диск 2: MGT и IMG. Запись идёт обратно в образ на SD-карте (на плате ещё не проверена). Диск, вставленный в дисковод 1 на экране с полосами, запускается сам (автостарт); F9 на экране с полосами загружается с диска 1.
- **Звук:** SAA1099 (стерео), бипер, SAM DAC на порту принтера, SID 6581 (свободная реализация: голоса VHDL SID Jan Derogee и фильтр Walter Puccio из [CornN64/C64-SID-on-a-FPGA](https://github.com/CornN64/C64-SID-on-a-FPGA); не SID ядра MiSTer). Линейный вход платы (и её MIDI-синтезатор) подмешивается в звук (Mini G, Mini).
- **Видео:** картинка с удвоением строк, 1536 × 624 при 50 Гц (31,25 кГц, пиксельный клок 48 МГц), по центру, с бордюром.
- **Ввод:** USB-клавиатура, USB-мышь (мышь SAM), USB-геймпады как джойстики SAM / Sinclair и Kempston.
- **Плата:** вход и выход магнитофона (EAR / MIC у SAM) с монитором ленты в OSD, MIDI OUT (порт FD), индикаторы уровня на передней панели.

Не сделано: EDSK на диске 2, SID 8580, сохранение состояния.

## Как начать

1. Скопируйте `samcoupe.kg` (один файл для Go, Mini и Mini G) в корень SD-карты.
2. Положите образы дисков в `/samcoupe` на SD-карте.
3. Выберите SAM Coupe в меню ядер. Откройте OSD (**Menu**) и выберите образ для Disk 1 (**Menu+F1**): на экране с полосами он запустится сам, или нажмите F9. Образы остаются смонтированными до следующего запуска ядра.

«Menu» — клавиша Windows на клавиатуре.

## Меню OSD

| Пункт | Значения | Клавиша |
|---|---|---|
| Disk 1 | образ: `.mgt`, `.dsk` (MGT или EDSK), `.img` | Menu+F1 |
| Disk 2 | образ: `.mgt`, `.img` | Menu+F2 |
| Disk layout | MGT / +D IMG (раскладка файлов `.img`) | |
| CPU speed | Normal (6 МГц с исходными тактами ожидания) / 6 MHz / 9.6 MHz / 12 MHz / 24 MHz | Menu+S |
| ZX speed | Emulated / Full / Real (3,5 МГц: чистый звук бипера в играх ZX Spectrum) | |
| Ext. RAM | Off / On (4 МБ внешней памяти; действует со следующего сброса) | |
| Tape monitor | Off / In / Out / Both (сигналы ленты в звуке) | Menu+T |
| Reset | сброс машины | F12 |

## Клавиатура

Как в ядре MiSTer: большинство клавиш PC — те же клавиши SAM. **F1–F10** — клавиши SAM **F1–F0**, **Alt** — **Symbol**, **левый Shift** — **Shift**. **Правый Shift** не клавиша SAM: с ним клавиши дают символы, нарисованные на клавиатуре PC (правый Shift + 6...0 и т. д.). **Правый Shift + Ctrl** переключает раскладку для программ ZX Spectrum (стрелки как Caps Shift + 5...8). **F11** — кнопка NMI, **Ctrl+F11** — сброс, **Alt+F11** — холодный сброс (диски остаются смонтированными).

## Сборка

Клонируйте с `--recursive` (подмодуль `modules`). ISE 14.7: `cd src && make` для всех плат или `make minig` для одной. Верхи Mini и Go (и временная часть их ucf) делаются из верха Mini G скриптом `src/tools/mktops.py`; `src/rtl/sv2v/samcoupe_machine.v` из SystemVerilog — скриптом `src/tools/sv2v.sh`.

Проверки: `src/sim/run_checks.sh` (около 2 минут): машина в Verilator (T80 и SID через `ghdl --synth`) выполняет собственные тестовые ПЗУ из `src/sim/tests`: экранные режимы 4 и 3, прерывания, клавиатура и SAA1099, чтение диска через дисковод, SID; и путь дисков платы (мост монтировщика на своём клоке, монтирования в том порядке, в каком их шлёт прошивка). План и заметки по устройству — в [docs/PLAN.md](docs/PLAN.md).

## Лицензия

GPL-2.0 (см. [LICENSE](LICENSE)), как у ядра MiSTer. SID: MIT (CornN64) с условиями Jan Derogee для голосов («everyone may use it, when changes are made make them public for the benefit of all, keeping it open source»), см. `upstream/SOURCE.txt`. ПЗУ SAM 3.0 распространяется с разрешения его автора, Dr Andy Wright.

SAM Coupé — товарный знак его владельцев. Проект с ними не связан.
