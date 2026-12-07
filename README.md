# donkeykong-tango -- Donkey Kong and Radar Scope for the Tango FPGA system

**Version 2026-12-07** (date code `20261207`)

donkeykong-tango runs **Nintendo's Donkey Kong arcade hardware** (the TKG4 board) and its predecessor **Radar Scope**
(the TRS-02 board) on the Tango FPGA system for the **Sipeed Tang Console 138K**: Donkey Kong and its sets and Radar
Scope, the games of MiSTer's [Arcade-DonkeyKong_MiSTer](https://github.com/MiSTer-devel/Arcade-DonkeyKong_MiSTer) core.
The game logic is the Tango authors' own Verilog, written from the original boards' schematics: the video, the sprite
DMA, the colours, the inputs and the sound board, whose walk, jump and stomp circuits, DAC path and mixer are modelled
from the schematic's part values. Radar Scope's picture (the radar, the grid, the stars and the blue background) and its
sound board (laser, explosions, a buzzer, the DAC path and mixer) are modelled the same way from the TRS-02
schematics, on the same core. The CPUs are the T80 (the Z80) and the T48 (the 8035 sound CPU). Each game is launched
from an **`.mra`** file the way MiSTer launches arcade cores, and its ROMs come from **your own MAME ROM zip** at run
time: no ROM data is in the bitstream or in this repository.

Like every Tango core it is built on the framework [sys-tango](https://github.com/Tango-FPGA/sys-tango), which this
repository includes as a git submodule at `sys/`. The BL616 firmware that reads the `.mra`, loads the core and draws
its menu is [firmware-tango](https://github.com/Tango-FPGA/firmware-tango); the launcher is
[menu-tango](https://github.com/Tango-FPGA/menu-tango).

## Support and news

Support Tango FPGA and get news on the latest updates and core releases at https://www.patreon.com/cw/TangoFPGA

Guides and documentation: the [Tango FPGA wiki](https://github.com/Tango-FPGA/docs-tango/wiki).

## Contents

- [On the board](#on-the-board)
- [The games](#the-games)
- [Playing](#playing)
- [Known limits](#known-limits)
- [Building from source](#building-from-source)
- [Layout](#layout)
- [Licence](#licence)

## On the board

You need a Tang Console 138K with [firmware-tango](https://github.com/Tango-FPGA/firmware-tango) 20261124 or later in its
BL616 (the firmware this release was tested with), and [menu-tango](https://github.com/Tango-FPGA/menu-tango)'s
launcher on a FAT32 SD card (firmware-tango's README, "The SD card"), and your own ROM sets in MAME's format.

The core is in this repository's **`releases/`** folder, one file per release named `Arcade-donkeykong_<YYYYMMDD>.bin`
(this version: `releases/Arcade-donkeykong_20261207.bin`). Take the latest (the newest date) and copy it to the
card's `/_Arcade/cores/` under the same name.

| On the card | What |
|---|---|
| `/_Arcade/Donkey Kong (US, Set 1).mra` | the `.mra` file of this repository's `mra/` folder |
| `/_Arcade/_alternatives/_Donkey Kong/<set>.mra` | the 7 `.mra` files of `mra/_alternatives/_Donkey Kong/`, in the same folder, as on MiSTer |
| `/_Arcade/Radar Scope (rev. D).mra` | the Radar Scope `.mra` file of `mra/` |
| `/_Arcade/_alternatives/_Radar Scope/Radar Scope (rev. C).mra` | the `.mra` file of `mra/_alternatives/_Radar Scope/`, in the same folder |
| `/_Arcade/cores/Arcade-donkeykong_<YYYYMMDD>.bin` | the core: the newest **`releases/Arcade-donkeykong_<YYYYMMDD>.bin`** from this repository (the card build, `build/build_donkeykong.sh`), or your own build (below); the firmware resolves the `.mra`'s `<rbf>donkeykong</rbf>` to `Arcade-donkeykong_<date>.bin` (or `donkeykong_<date>.bin`), the greatest name winning |
| `/games/mame/<set>.zip` | your MAME ROM zips (`/_Arcade/mame/` works too): `dkong.zip`, and for an alternative in a split set also its own zip (`dkongo.zip`, `dkongj.zip`, `dkongjo.zip`, `dkongjo1.zip`, `dkonghrd.zip`, `dkongf.zip`, `dkongpe.zip`), as each `.mra`'s `zip=` attribute says; for Radar Scope, `radarscp.zip` (both versions read it) |
| `/games/mame/samples/dkong.zip` | optional: your own MAME Donkey Kong samples zip, for **Sound Effects: Sampled** (below); the `.mra` names its three files, `effect00.wav`, `effect01.wav` and `effect02.wav`, and matches them by name and CRC |

**Use the `.mra` files from this repository, not MiSTer's.** They are made from MiSTer's, with the DIP switches of
the original board and the buttons this core has, and without the inline sound samples MiSTer's files carry (this
core makes its sounds from its model of the sound board, or from your own samples zip: Sound Effects, below). The
firmware checks each image's md5 before it sends
anything: a different ROM set is refused, not half-loaded.

## The games

`mra/` holds **Donkey Kong (US, Set 1)**. `mra/_alternatives/_Donkey Kong/` holds 7 more sets: Donkey Kong (US set
2), (Japan set 1), (Japan set 2), (Japan set 3), (hard kit), and two homebrew hacks, Donkey Kong Foundry and Donkey
Kong Pauline Edition Rev 5.

`mra/` also holds **Radar Scope** (rev. D), Nintendo's arcade game before Donkey Kong, on its own board, TRS-02;
`mra/_alternatives/_Radar Scope/` holds Radar Scope (rev. C).

Both are portrait games whose monitor was turned counter-clockwise in the cabinet; the core turns them the same way.

## Playing

Launch a game from the launcher's Arcade list. The menu (hold Start and Select together on a pad) has the core's
pages:

- **Video**: Aspect ratio, Scale, Scanlines and the framework's video processing, and **Rotation** (Normal, CW,
  CCW). CW shows the game upright on a landscape screen; CCW turns it the other way; Normal is the board's own
  orientation, for a screen turned on its side.
- **Audio Boost**: +15 dB (the default), 4x, 2x or No (quieter steps). A limiter keeps the loudest sounds clean at
  every step.
- **Sound Effects** (Donkey Kong only): Emulated (the default) plays walk, jump and stomp from the model of the
  board's sound circuits. Sampled plays your own MAME Donkey Kong samples instead, if `/games/mame/samples/dkong.zip`
  is on the card; without it, Emulated plays in both settings. No samples come with the core. Radar Scope always plays
  its sound from the model of the TRS-02 sound board; inserting a coin makes no sound in Radar Scope, as on the real
  board.
- **DIP Switches**: Lives (3 to 6), Bonus Life, Coinage (Donkey Kong Foundry adds Free Play) and Cabinet (Upright or
  Cocktail; in Cocktail the picture turns over for player 2's turn, as the board does); Radar Scope has the same
  four. A change takes effect when you choose **Reset to apply**; the switches are kept per game once applied.
- **Reset**, **Reset and close OSD**.

The core's buttons are **Jump, Start 1P, Start 2P, Coin**. With no saved layout the firmware maps them by name:

| Game | Pad button (DualShock 4 in brackets) |
|---|---|
| Move (Radar Scope: left and right only) | D-pad |
| Jump (Donkey Kong), Fire (Radar Scope) | A (Circle) |
| 1 Player Start | Start (Options) |
| 2 Players Start | Select (Share) |
| Coin | R (R1) |

System, then Define DonkeyKong buttons, changes the layout; System, then Save settings, keeps the menu's options.

**Hi-scores:** the hi-score table is saved as a `.nvm` file when you leave the game through the menu (System, then
Reboot) and restored at the next launch.

**Timing:**

| Item | Original board | This core |
|---|---|---|
| Crystal | Donkey Kong 61.44 MHz; Radar Scope 73.728 MHz | from the Tang's 50 MHz oscillator: 50 -> 48 -> 24.576 MHz, exact |
| Pixel clock | 6.144 MHz | 6.144 MHz (24.576 / 4) |
| CPU (Z80) and DMA (8257) | 3.072 MHz | 3.072 MHz |
| Sound CPU (8035) | 6.000 MHz crystal | 6.000 MHz on average (a 125/512 clock enable on 24.576 MHz) |
| Raster | 384 x 264 | 384 x 264 |
| Frame rate | 60.606061 Hz | 60.606061 Hz |

The HDMI output runs at the board's frame rate by default: a 75.6 MHz pixel clock with 1650 x 756 totals gives a
16.5 ms frame, the same as the board's, so no frame is dropped or repeated; measured on the board with a capture card,
it is within 1 ppm of the board's rate. Some displays may not accept the non-standard rate; `VSYNC_ADJUST=0` in
`Tango.ini` selects standard 720p at 60.000 Hz instead.

**Changes in this version (2026-12-07):** the exact board clocks and the native-rate HDMI output above. The 7 Donkey
Kong sets, Donkey Kong Foundry and Radar Scope rev. C sound different from 20261205: the 8035's timer and interrupt
entry now follow the Intel MCS-48 manual (the timer steps at the prescaler wrap, and a pending interrupt is taken after
the instruction that samples it); Radar Scope rev. D's sound is unchanged. The hi-score restore no longer pauses the
CPU.

## Known limits

- **No 4-way filter.** Donkey Kong's cabinet stick is 4-way; the core passes the D-pad through as it is, so a diagonal
  reaches the game as two directions at once.
- **Both pads drive the one control panel.** Either pad plays the current turn (the game reads one set of controls
  in an upright cabinet); a second player takes turns, as on the arcade.
- **No Service button**: the board's service input is not mapped.
- **DIP switches** apply only after "Reset to apply", not as you change them.
- **Hi-scores** are saved when you leave the game through the menu (System, then Reboot).
- **Radar Scope's table can keep a score without a name.** The game puts a player's score into the table, without a
  name, as soon as that player is out, and asks for names only when the whole game ends; leaving or resetting in
  between saves the score without a name, as MAME's hiscore plugin does.
- **"< exit" on the core's menu page** closes the menu; it does not quit to the launcher. To quit, use System, then
  Reboot (the framework's menu, the same on every Tango core).

## Building from source

You need, on Linux (x86-64):

- **Gowin EDA** (the IDE with `gw_sh`), V1.9.11.03, with a licence for the GW5AST-138 and its DDR3 Memory Interface
  IP. The framework's `build_core.sh` runs it headless from `$GOWIN_HOME/IDE` (default `~/gowin`) and takes Gowin's
  `PLL_INIT` and the DDR3 IP from that installation (sys-tango README, "Building").
- **GHDL 4.1** with its `--synth` Verilog output (4.1.0 tested): the T80 and the T48 become two Verilog netlists,
  `build/out/ghdl/T80pa.v` and `t48_core.v` (`build/donkeykong_ghdl.sh`, with `tools/ghdl_fix_verilog.py`);
  **Verilator** (5.020 tested) is needed too: the script checks each netlist with `--lint-only` and stops on an error.
- **Python 3**, and **systemd** user scopes for `tango_capped.sh`, which runs each job in a memory-capped cgroup.
  A 138K build needs a few GB of memory; run one build at a time.

Get the sources with the framework:

    git clone https://github.com/Tango-FPGA/donkeykong-tango.git
    cd donkeykong-tango
    git submodule update --init          # sys/ = sys-tango, at the commit this release was built with

Build:

    build/build_donkeykong.sh      # the card build: scaler + DDR3 frame buffers, video and audio processing, rotation

It makes the CPU netlists, runs the framework's `sys/board/console138k/build_core.sh` (the Gowin project in
`build/out/<name>/`), then the STA gate (`sys/build_tools/sta_gate.py`: no setup or hold violation, every clock at
or above its constraint, logic and block RAM at most 98%; never use a build whose gate failed), and archives the
result in `bitstreams/` as `<name>_<YYYYMMDD-HHMM>_g<commit>_ddr3_rotate.{fs,bin,txt}` (`..._STA-FAIL` when the gate
failed; the `.txt` holds the gate's report, the resource use and the netlists' sha256). Copy the `.bin` to the card as
`/_Arcade/cores/Arcade-donkeykong_<date>.bin`. The core has no debug build: the release build is the only one.

`TANGO_BUILD_DATE=<YYMMDD>` sets the build date the menu shows (`V,v<YYMMDD>`; the default is today); this release's
`releases/Arcade-donkeykong_20261207.bin` was built with `TANGO_BUILD_DATE=261207`, and the same command with that
date rebuilds it bit for bit (Gowin V1.9.11.03, GHDL 4.1.0). The build's timing depends on placement, which changes
with the build date: if its STA gate fails, build again with another `TANGO_BUILD_DATE`.

## Layout

| Path | What |
|---|---|
| `releases/` | the core bitstreams, `Arcade-donkeykong_<YYYYMMDD>.bin`, one per release (copy the latest to the card's `/_Arcade/cores/`) |
| `rtl/dk/` | the game logic, the Tango authors' own Verilog (`dk_top.v` and its modules: video timing, tiles, sprites, the 8257 DMA, colours, inputs, the sound CPU's bus and the sound board, the cabinet tone stage, the output limiter and the sample player of Sound Effects: Sampled; the Radar Scope modules `dk_rs_*.v`: the radar and star dots, the grid, the blue background, the pixel select and colour table, the TRS-02 sound board and their shared multiplier) |
| `rtl/tango_donkeykong.v` | the core (module `tango_core`): the framework's interface around `dk_top`, the ROM / DIP / hi-score downloads, the pads, rotation, audio and the Audio Boost |
| `rtl/donkeykong_clocks.v`, `rtl/pll_donkeykong_mod.v` | the core's clock: 50 MHz to exactly 24.576 MHz through two cascaded PLLs (50 -> 48 -> 24.576) |
| `rtl/tango/` | the wrapper's own modules: the download decode, the hi-score reset sequencer, the pad map, the Audio Boost `tg16_aboost.v` |
| `rtl/donkeykong/` | the T80 and T48 CPUs from Arcade-DonkeyKong_MiSTer, unchanged, and MiSTer's hi-score module `hiscore.v` with five changes (`rtl/donkeykong/README.md`: the commit and each file's sha256) |
| `mra/` | the `.mra` files: Donkey Kong (US, Set 1) and Radar Scope (rev. D), the other sets in `mra/_alternatives/_Donkey Kong/` and `mra/_alternatives/_Radar Scope/` |
| `build/` | the Gowin build, the GHDL netlist script and its file list, the core's timing constraints |
| `tools/` | the netlist post-processor (`ghdl_fix_verilog.py`), the generator of the colour table `rtl/dk/dk_colour_dac.v` (`gen_dk_colour_dac.py`) and the fixed-point models that derive the sound board's constants in `rtl/dk/` from the schematic's part values (`dk_snd_model.py`, `dk_snd_dac_model.py`); for Radar Scope, the generator of `rtl/dk/dk_rs_colour_dac.v` (`gen_dk_rs_colour_dac.py`) and the reference models of the `dk_rs_*` modules (`dk_rs_*.py`; `dk_rs_bg.py` also writes `rtl/dk/dk_rs_amp_rom.v`) |
| `sys/` | the framework, [sys-tango](https://github.com/Tango-FPGA/sys-tango) (git submodule) |

## Licence

The Tango authors' files are **GPL-3.0-or-later** (`LICENSE`), `Copyright (c) 2026 the Tango authors`, as their
`SPDX-License-Identifier` headers say. The files from Arcade-DonkeyKong_MiSTer keep their own authors and terms, which
`NOTICE` sets out in full:

- **T80** (`rtl/donkeykong/T80/`), Copyright (c) 2001-2002 Daniel Wallner, under a BSD-style licence whose text
  `NOTICE` reproduces.
- **T48** (`rtl/donkeykong/t48/`), Copyright (c) 2004, 2005 Arnim Laeuger: 17 files under a BSD-style licence whose
  text `NOTICE` reproduces; the 8 package files, which carry no licence text, under the GPL of the T48 project's
  `COPYING` (kept unchanged as `rtl/donkeykong/t48/COPYING`), as `NOTICE` explains.
- **`rtl/donkeykong/hiscore.v`**, MiSTer's hi-score module (Copyright (c) 2021 Alan Steremberg and Jim Gregory),
  GPL-3.0-or-later, with the Tango authors' changes.
- The `.mra` files are made from MiSTer's. They contain no ROM data and no sample data.

**The bitstream (`releases/Arcade-donkeykong_<YYYYMMDD>.bin`)** combines all of these with sys-tango (MIT, with
GPL-2.0-or-later files derived from MiSTer; its `NOTICE`). It is distributed under the terms of **GPL-3.0-or-later**
(`LICENSE`), together with the T80 and T48 notices; its source is this repository at the release's commit, with
sys-tango at `sys/` (the commit the submodule points at). No ROM data and no sample data are in the bitstream. `PLL_INIT` and the DDR3
Memory Interface IP, which the build takes from the Gowin installation, keep Gowin's terms.

Donkey Kong and Radar Scope are trademarks of Nintendo; the other names belong to their owners. This project is not affiliated with or
endorsed by any of them.
