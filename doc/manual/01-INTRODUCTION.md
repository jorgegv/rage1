# Introduction

[Manual](README.md) · next: [What a game is made of](02-GAME-LAYOUT.md)

RAGE1, the Retro Adventure Game Engine, makes games for the ZX Spectrum and the Amstrad CPC. You
describe the game in text files and PNG images, and RAGE1 turns them into a program on a tape or a
disc. This chapter says what RAGE1 can do, what you need to install, and how to build your first
game.

## What RAGE1 is

RAGE1 is a *game engine*: the part of a game that is the same in many games, already written. It
draws the screens, moves the hero and the enemies, detects when they touch, counts the lives, keeps
the inventory, plays the sound and takes the hero from one screen to the next.

You give it the rest:

- the graphics, as PNG images or drawn with characters in a text file
- the screens, and what there is in each of them
- the rules of your game: "if the hero has the key and is at the door, open it"
- the menu, the introduction and the end of the game, in a little C code

Most of a RAGE1 game is data, not code. The data is in files whose name ends in `.gdata`. This
manual is mostly about what you can write in them.

## What games it is for

RAGE1 is for adventure games in *flip screens*: the hero walks in one fixed screen at a time, and at
an exit the next screen appears. The hero moves in eight directions, takes things, avoids or shoots
enemies, and does what the rules of the game ask for.

| ZX Spectrum | Amstrad CPC |
|:---:|:---:|
| ![The bridge screen of the default game on the ZX](img/zx-default-bridge.png) | ![The start screen of the default game on the CPC](img/cpc-default-start.png) |
| `games/default` | `games/default` |
| ![The garden of the tutorial game on the ZX](img/zx-tutorial-garden.png) | ![The bedroom of the tutorial game on the CPC](img/cpc-tutorial.png) |
| `games/tutorial` | `games/tutorial` |
| ![A maze made with MAPGEN on the ZX](img/zx-mapgen-2.png) | ![A game in the 16 colours of mode 0 on the CPC](img/cpc-mode0.png) |
| `games/mapgen` | `games/minimal_jsp_cpc_mode0` |

It has no scrolling and no gravity: a game with a screen that moves, or a platform game with jumps,
needs code that the engine does not have.

## The machines

RAGE1 makes games for four machines. A game says which one it is for with the `PLATFORM` line of its
configuration, and the same game can be built for several of them.

| `PLATFORM` | Machine | Memory | What a build makes, if you ask for nothing else |
|---|---|---|---|
| `zx48` | ZX Spectrum 48K | 48K | a tape, `game-zx48.tap` |
| `zx128` | ZX Spectrum 128K, +2, +3 | 128K | a tape, `game-zx128.tap` |
| `cpc464` | Amstrad CPC 464 (it also runs on a 664 and a 6128) | 64K | a tape, `game-cpc464.cdt` |
| `cpc6128` | Amstrad CPC 6128 | 128K | a disc, `game-cpc6128.dsk` |

Start with `zx48`: it is the smallest and the one with the fewest things to learn. You need `zx128`
or `cpc6128` when the game does not fit. On the Spectrum you also need `zx128` for music, as a 48K
has only its beeper; both CPCs can play it. The other kinds of file (discs for the +3, programs for
the ZX Spectrum Next, discs for the CPC 464...) are in [Building, running and
debugging](18-BUILDING.md); what changes on the CPC is in [The Amstrad CPC](17-CPC.md).

RAGE1 draws with one of two libraries. A ZX game can use either, with the `GFX_BACKEND` line of its
configuration:

- **SP1** is the default on the ZX. It works only there.
- **JSP** takes less memory and works on both machines. The CPC always uses it.

If you start a new game, choose `GFX_BACKEND JSP`: you get more free memory, and you can move the
game to the CPC. See [The game configuration](04-GAME-CONFIG.md).

## What you need

| Tool | What for |
|---|---|
| [z88dk](https://github.com/z88dk/z88dk/wiki) 2.5, with SDCC | the C compiler and the assembler |
| Perl 5 and some modules, `m4`, `make`, `git`, `rsync` | the tools of RAGE1 |
| [bas2tap](https://github.com/speccyorg/bas2tap) | the tapes of the ZX |
| [2cdt](https://github.com/cpcitor/2cdt) | the builds for the CPC |
| [JNext](https://www.jnext.es) | to run the game on the ZX (Fuse works too) |
| [Caprice32](https://github.com/ColinPitrat/caprice32) | to run the game on the CPC |

You work on Linux, or on Windows with Cygwin or WSL2. The full list, with the command that installs
the packages in each system, is in [REQUIREMENTS](../REQUIREMENTS.md).

There is also a Docker image with all the tools of the build in it, but with no emulator: see [its
README](../../docker/README.md). The [first chapter of the
tutorial](../tutorial/TUT010-REQUIREMENTS.md) goes through both ways of installing, step by step,
with a test at the end.

You also need a text editor and, for the graphics, an image editor that can save PNG files, such as
GIMP. If you draw the map of the game as an image, [Tiled](https://www.mapeditor.org/), a free map
editor, makes it much easier: see [Drawing the map with MAPGEN](15-MAPGEN.md#drawing-the-map-with-tiled).

## Your first build

Get RAGE1 with git. `--recursive` is necessary: it also brings the JSP library.

```
git clone --recursive https://github.com/jorgegv/rage1.git
cd rage1
```

On Linux, tell the terminal where z88dk is. `env.sh` looks for a directory called `z88dk` beside the
one of RAGE1; if yours is in another place, set `Z88DK` first. Do this once in each new terminal:

```
export Z88DK=$HOME/z88dk        # only if it is not beside rage1
source env.sh
```

Now build one of the demo games, and run it:

```
make build target_game=games/minimal
make run
```

The build takes a minute or two, and ends with these lines:

```
Building final TAP game-zx48.tap...
Checking all compiler sections in MMAP.INC...
Build completed SUCCESSFULLY
```

The game is the file `game-zx48.tap`. `make run` opens it in the emulator:

![The minimal game: the hero, a heart, and three lives](img/zx-minimal.png)

Move the hero with the keys Q (up), A (down), O (left) and P (right), and shoot with the space bar.
Y stops the game, and Y again goes on.

`make build` without `target_game` builds the biggest demo game, `games/default`, for the ZX
Spectrum 128K. To build a game for another of its machines, add `PLATFORM`:

```
make build target_game=games/default PLATFORM=cpc6128
make run
```

This works only for the machines that the game is prepared for: the table of the [demo
games](#the-demo-games) says which ones.

## Your own game

Your game does not go inside the directory of RAGE1. It has its own, and RAGE1 is a part of it. From
the directory of RAGE1:

```
git init ../mygame
make new-game target=../mygame
```

The directory must be new, or empty except for its `.git`. `make new-game` copies there the demo
game `games/minimal`, and this is what you get:

```
mygame/
    Makefile        two lines, that use the build of RAGE1
    game_data/      the .gdata files: the game
    game_src/       your C code: here, a menu that starts the game at once
    rage1/          RAGE1, as a git submodule
```

- A *git submodule* is a copy of another project inside yours, fixed at one version. Your game is
  always built with the RAGE1 that is in `rage1/`, and it does not change until you change it: a
  newer RAGE1 never breaks a game that you have finished.
- `git init` is not mandatory. Without it `rage1/` is a plain copy (a clone) and not a submodule.
- You do not change anything inside `rage1/`.

From now on you work in your game directory:

```
cd ../mygame
make build
make run
```

`make build` leaves the game (`game-zx48.tap`) there. `make mem` says how much memory it uses.

If you get your game from its own git repository in another computer, use `git clone --recursive`,
so that RAGE1 comes with it. How to change to a newer RAGE1, and the other options of the build, are
in [Building, running and debugging](18-BUILDING.md).

What to change first? Open the files of `game_data/` in your editor and look at them beside [What a
game is made of](02-GAME-LAYOUT.md), which goes through all of them.

## The demo games

The games in the directory `games/` of RAGE1 are small, and most of them exist to show, or to test,
one thing. When a chapter of this manual explains something, it names the game that uses it: open
its files and copy from them.

These are the ones to look at first:

| Game | Machines | What it shows |
|---|---|---|
| `minimal` | zx48, cpc464 | The smallest game: one screen, a hero, a shot. `make new-game` copies it |
| `tutorial` | zx48, zx128, cpc464 | The game that the tutorial makes: 4 screens, MAPGEN, items, rules, and music on the 128K |
| `default` | zx128, cpc6128 | A bit of everything: enemies, items, crumbs, animated BTiles, music, a loading screen, a font, datasets, a codeset |
| `default_jsp` | zx128, cpc464, cpc6128 | The same game with JSP, also in the 4 colours of the CPC |
| `mapgen` | zx48, cpc464 | Screens that MAPGEN makes from one PNG image of the map |

And these show one subject each:

| Game | Machines | What it shows |
|---|---|---|
| `crumbs` | zx128, cpc6128 | Crumbs: things that the hero takes and counts |
| `damage_mode` | zx128, cpc6128 | A hero with health, and safe for a moment after a hit |
| `get_weapon` | zx128, cpc6128 | A hero that cannot shoot until it finds the weapon |
| `blobs` | zx128, cpc6128 | Binary data of your own inside the program (`BINARY_DATA`) |
| `monochrome` | zx128, cpc6128 | A game area in one colour |
| `colour_themes` | zx48, cpc6128 | Colours that the player chooses in the menu |
| `vortex2` | zx128, cpc6128 | Music made with Vortex Tracker II |
| `minimal_jsp` | zx48, cpc464, cpc6128 | `minimal` with JSP |
| `overlay_shadow` | zx128 | A file of the game replaced for one machine |
| `sub_bufs_48`, `sub_bufs_128`, `sub_bufs_cpc` | zx48; zx128, cpc6128; cpc464, cpc6128 | Code that runs only once, while the game loads (SUBs) |
| `minimal_jsp_cpc_mode1`, `..._mode2`, `..._mode0`, `..._mode0_imask` | cpc464, cpc6128 | The video modes of the CPC |
| `palette_cpc`, `palette_mono_cpc` | cpc464, cpc6128 | Colours that change during the game |
| `loadscreen_cpc`, `loadscreen_wait_cpc`, `loadscreen_mode0_cpc`, `loadscreen_mode2_cpc` | cpc464, cpc6128 | Loading screens on the CPC |
| `minimal_audio_cpc`, `minimal_vortex2_cpc` | cpc464 | Music on the CPC, made with Arkos Tracker 2 and with Vortex Tracker II |
| `cpc-banked-test` | cpc6128 | Datasets and codesets on the CPC 6128 |

The first machine of each row is the one that `make build` takes; for the others, add
`PLATFORM=...`. `00cpc-compile-test` and `00cpc-banked-compile-test` are not games: they only check
that the engine compiles.

## This manual and the tutorial

The [tutorial](../tutorial/README.md) makes one game, from an empty directory to a finished program
for three machines. It explains each thing when that game needs it, and only as much as it needs.

This manual goes by subjects. Each chapter takes one part of a game and says everything that you can
write about it, with short examples that do not depend on each other. If you have never made a game
with RAGE1, do the tutorial first, or read chapters 1 to 3 here and then go to the subject that you
need.

The documents in [doc/design](../design/) are for those who want to know how the engine works
inside.

## Words used in this manual

| Word | Meaning |
|---|---|
| **attribute** | The two colours of a cell of the ZX screen (*ink* and *paper*), and whether they are bright or flash |
| **bank** | A piece of 16K of the extra memory of a 128K machine. The program sees only one of them at a time |
| **BTile** | Short for "big tile": a graphic of one or more cells that does not move, such as a tree, a wall or a key |
| **build** | To make the tape or disc from the files of the game, with `make build` |
| **cell** | A square of 8x8 pixels of the screen. The ZX screen has 32 columns and 24 rows of them |
| **codeset** | A group of functions of yours that lives in a bank. Only on 128K machines |
| **crumb** | A thing that the hero takes by touching it, and that is counted: a coin, a pill |
| **DATAGEN** | The tool of RAGE1 that reads the `.gdata` files. Its errors are the ones that you see when a build stops at once |
| **dataset** | A group of screens, with their graphics and rules, that is packed in a bank and unpacked when the hero enters one of its screens |
| **directive** | A line of a `.gdata` file: a word such as `NAME` or `OBSTACLE`, and its values |
| **flag** | A value that is only "yes" or "no", and that rules set and check: "the door is open" |
| **frame** | One picture of an animation. Also, the time that the screen takes to be drawn once: 1/50 of a second |
| **game area** | The part of the screen where the game happens, inside which the hero moves |
| **GDATA** | The text files that describe the game, and the way of writing them |
| **hotzone** | An invisible rectangle of a screen. Rules check if the hero is in it: that is how exits are made |
| **item** | A thing that the hero takes and carries in the inventory |
| **mask** | The part of a sprite that says which of its pixels let the background be seen |
| **overlay** | The files that a game changes or adds for one machine only |
| **patch** | A block of a `.gdata` file that changes something that another file has defined |
| **pen** | On the CPC, one of the few colours (2, 4 or 16) that the whole screen can have at the same time |
| **platform** | The machine that a game is built for: `zx48`, `zx128`, `cpc464` or `cpc6128` |
| **rule** | "If these checks are true, do these actions": the logic of the game |
| **screen** | One of the rooms or places of the game |
| **sequence** | The frames of an animation, in the order in which they are shown |
| **sprite** | A graphic that moves: the hero, an enemy, a bullet |
| **SUB** | A "single use binary": code that runs once, when the game loads, and leaves its memory free |

## Common mistakes

| What you see | Why | What to do |
|---|---|---|
| `zcc: command not found` | The terminal does not know where z88dk is | `source env.sh` in this terminal |
| `env.sh: no z88dk at ...; set Z88DK to the z88dk directory` | z88dk is not beside RAGE1 | `export Z88DK=<directory>`, and `source env.sh` again |
| `** Error: detect-platform.sh: '.../game_data/game_config' not found` | `target_game` is not the directory of a game | Look at the path: it must be the directory that has `game_data` in it |
| `** Error: game '...' does not declare an overlay for platform '...'` | You asked for a machine that the game is not prepared for | Choose one from the tables above, or [add an overlay](03-GDATA-FILES.md#files-for-one-machine-only-overlays) |
| `Existing game directory ... found, won't overwrite!` | `make new-game` wants a new or empty directory | Give it another one |
| `** Error: there is no build to run: run 'make build' first` | `make run` runs the last build, and there is none | `make build` |
| `make run` on the CPC does not find `cap32` | It looks for Caprice32 in `~/src/cpc/caprice32` | `make run CAP32DIR=<its directory>` |

## See also

- [What a game is made of](02-GAME-LAYOUT.md), the next chapter
- [The tutorial](../tutorial/README.md)
- [REQUIREMENTS](../REQUIREMENTS.md): what to install
- [Building, running and debugging](18-BUILDING.md)
