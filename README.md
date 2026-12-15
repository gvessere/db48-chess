# Chess for DB48x / DB50x

by Gery Vessere & Claude Code

A complete chess game in native ARM Thumb-2 code for the
[DB48x](https://github.com/c3d/db48x) firmware on SwissMicros calculators:
an engine with ten levels, sliding pieces, undo, move suggestions,
two-player mode, player names, saved games, and a record of past games that
can be replayed or resumed. It runs at full processor speed. To run it you
need a special DB48x build that has a built-in assembler (`ASM`) and native
`Code` objects (see [Firmware](#firmware) below).

<a href="chess/"><img src="chess/screenshots.png" alt="Title screen, player list, a game with suggestions, past games and a replay" width="640"></a>

The game itself, how to play it and how it works:
[**chess/**](chess/). More games (Tetris, Bolt, Mochi) are in
[db48-games](https://github.com/gvessere/db48-games).

## Firmware

The official DB48x releases don't include the assembler yet. Use the
unofficial build
[**DB48X 0.10.0s**](https://github.com/gvessere/db48x/releases/tag/v0.10.0s)
from the [`built-in-assembler` branch of gvessere/db48x](https://github.com/gvessere/db48x/tree/built-in-assembler).
It is DB48X 0.10.0 "Cosmic Labs" plus that branch, which adds `ASM`.

> [!WARNING]
> This build is not a release of the DB48X project, so please don't report
> problems with it upstream. It contains firmware for the **DM42n only**. It
> has not been tested on the DM32 or the original DM42, so don't flash it on
> those.

To install it on a DM42n:

1. Download `db50x-v0.10.0s.tgz` from the
   [release page](https://github.com/gvessere/db48x/releases/tag/v0.10.0s)
   and extract it.
2. Connect the calculator over USB and choose **Activate USB disk** from the
   DMCP menu.
3. Copy everything from the archive to the root of the calculator's disk,
   keeping the folders (`help/`, `config/`, `library/`, `state/`) and
   `keymap.bin`.
4. Eject the disk. From the DMCP menu, choose **Load QSPI from FAT** and
   wait for **Flashing OK**.
5. Choose **Load Program**, select `DB50X.PG5`, and check that it reports
   the hash as OK and then **Loading OK**.

The program and the QSPI file must come from the same release. If DB50X
says **Incompatible build ID**, load both again from the archive.

> [!CAUTION]
> Machine code has no safety net: a bug can freeze or reset the calculator.
> Save your state before trying something new.

## Installing Chess

Download the two files from the
[**latest release**](https://github.com/gvessere/db48-chess/releases/latest):

| File | What it is |
|---|---|
| `Chess.48s` | The program, ready to run. Load it with **Merge state**, or put it in the `library` folder (it starts with the program itself, no comment lines) |
| `Chess_src.txt` | The source without its comments, for `ASM` on the calculator |

It runs on either hardware: the original DM42, or the DM42n and DM32. It
reads the processor's ID when it starts and calls the calculator's system
library at the right addresses.

State files go in the calculator's `STATE` folder, text files in `DATA`.
To assemble the text file on the calculator:

```
"Chess_src.txt" RCL ASM 'Chess' STO
```

then purge the text file to free its memory. [chess/](chess/#install) has
the details.

## Building on a PC

The release files are not kept in the repository: they are built from the
sources.

| Path | Contents |
|---|---|
| `chess/src/` | The assembler sources |
| `chess/tools/build.py` | Builds the two release files into `chess/dist/`, and the program for the tests into `chess/build/` |
| `chess/tests/` | Tests that run the program in a Cortex-M4 emulator |
| `tools/gamebuild.py` | The shared build (the same as in db48-games) |
| `build.py` | Builds into `dist/` |

You need Python 3 and the ARM binutils (`binutils-arm-none-eabi` on
Debian/Ubuntu, `arm-none-eabi-binutils` on Homebrew); the tests also need
`pip install unicorn pillow python-chess`.

```
python3 build.py            # -> dist/
python3 build.py --test     # and run the tests
```

The build assembles the program with GNU `as`, which gives the same bytes
as the calculator's `ASM` for this code. It checks that the stripped source
gives exactly the same program as the full one. `--test` runs the tests
twice, with the emulator acting as a DM42n and as an original DM42.

### Releases

Pushing a tag that starts with `v` (for example `git tag v1.0 && git push
origin v1.0`) makes the [build workflow](.github/workflows/build.yml) build
and test Chess and publish a release with the files from `dist/`. Every
push and pull request is built and tested the same way.

Every build knows its version, from git: the latest `v` tag and the
commit, like `v1.1 a299f1b` on the tagged commit itself, `v1.1+3 c0ffee1`
three commits after it, with a `*` at the end when built with uncommitted
changes. Chess shows it at the bottom of its title screen. In the
sources, `$VERSION$` becomes that text and `$VERSION_LEN$` its length
(see `tools/gamebuild.py`).
