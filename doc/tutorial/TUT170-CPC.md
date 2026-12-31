_[Versión en español](es/TUT170-CPC.md)_

# Port the game to the Amstrad CPC

Our game is finished on the ZX Spectrum, both on the 48K and on the 128K.
In this last chapter we take it to another machine: the Amstrad CPC.  This
is where choosing JSP back in [chapter 2](TUT020-SKELETON.md) pays off:
JSP runs on both machines, and so does the RAGE1 engine, so the same game
data files, the same PNG graphics and the same C code build for the CPC.
What we need to add is just a few lines of CPC settings.

The CPC is a different machine, though, and before porting the game it is
worth knowing what is different about it, and how RAGE1 deals with each
difference.

## The Amstrad CPC for a Spectrum author

**The screen.**  The Spectrum screen is 256x192 pixels, 32x24 character
cells, and its colours come from the attributes: each 8x8 cell has one ink
and one paper colour.  The CPC has no attributes: each pixel has its own
colour, taken from a small palette of _pens_.  The CPC has three video
modes:

- Mode 0: 160x200 pixels (20x25 cells), 16 pens
- Mode 1: 320x200 pixels (40x25 cells), 4 pens
- Mode 2: 640x200 pixels (80x25 cells), 2 pens

**The palette.**  Each pen can be any of the 27 colours of the CPC (the
_firmware colours_, numbered 0 to 26), but the pens are shared by the whole
screen: in mode 1 the whole screen has only 4 colours, but they are 4 that
you choose.  On the Spectrum it is the other way round: 15 fixed colours,
but any 2 of them in each cell.

**The sound.**  The CPC has no beeper: it has an AY sound chip, the same as
the 128K Spectrum.

**Discs and tapes.**  The CPC 464 has a tape drive, and the CPC 6128 a disc
drive (and a 464 with a disc drive added is common).  RAGE1 makes both: a
disc image and a tape image.

**The models.**  The CPC 464 has 64K of RAM and no memory banks, like a 48K
Spectrum; the CPC 6128 has 128K, in banks, like a 128K Spectrum.  RAGE1
builds for both: `PLATFORM cpc464` and `PLATFORM cpc6128`.  A CPC 464 build
also runs on a CPC 6128.

**The firmware.**  The CPC's ROM firmware (its "operating system") owns
part of the RAM, and the interrupts.  A RAGE1 game takes the whole machine
when it starts: it turns the firmware off, runs its own interrupt routine,
and uses that RAM for JSP's tables.  So a game cannot call the firmware;
you will not need to, as the engine does everything.

How RAGE1 lays out the CPC memory is in
[CPC-MEMORY-MAP.md](../design/CPC-MEMORY-MAP.md), and everything about making a
game for the CPC is in [The Amstrad CPC](../manual/17-CPC.md), in the manual.  We only need a small part of it.

## Choosing the CPC model and mode

I ported the game to the **CPC 464**.  Our game is a 48K game with a 128K
stage on top: the CPC 464, without banks, takes the 48K game as it is,
while a CPC 6128 build, with banks, would need the datasets of chapter 15
again.  And the CPC 464 build runs on a CPC 6128 too, so everybody can play
it.

For the video mode I chose **mode 1**: 320 pixels across, so the 256 pixels
of our Spectrum screen fit with room to spare, and the graphics look the
same as on the Spectrum; and 4 colours, enough to keep the main colours of
the game.  Mode 1 is also RAGE1's default on the CPC (the `CPC_MODE 1`
setting).  RAGE1 can also use the other modes, see "Other video modes"
below.

## The cpc464 subtree

In [chapter 13](TUT130-BUILD128.md) we added a `zx128` subdirectory to the
game, with the files that only the 128K build needs.  The CPC port works the
same way: a `cpc464` subdirectory, whose `game_data` and `game_src` are
copied over the game's own when we build for the CPC 464.  The game
directory now looks like this:

```
mygame
├── game_data
├── game_src
├── zx128
│   └── game_data
└── cpc464
    └── game_data
        └── patches
            └── game_config
                └── cpc464.gdata
```

Without a `cpc464/game_data` directory, the game cannot be built for the
CPC 464: `make build PLATFORM=cpc464` stops with an error that tells you to
add it.

We do not want to change anything of the game for the CPC, only to add
some settings to the game configuration.  So, as the 128K stage did, the
subtree does not replace `Game.gdata`: it patches it, with a
`PATCH_GAME_CONFIG` block, which adds its settings to those of
`Game.gdata`.  This is my first version of
`cpc464/game_data/patches/game_config/cpc464.gdata`:

```
PATCH_GAME_CONFIG
	BIN_TARGET		dsk,cdt
	CPC_MODE		1
	CPC_SCREEN_POSITION	LEFT=4
END_GAME_CONFIG
```

- `BIN_TARGET dsk,cdt`: the files to make, a disc and a tape.  Without it,
  a CPC 464 build makes only the tape, which takes minutes to load.

- `CPC_MODE 1`: mode 1, in 4 colours.  It is the default, but I like to
  see it written.

- `CPC_SCREEN_POSITION LEFT=4`: where the Spectrum screen goes on the CPC
  screen.  All our screen areas (`GAME_AREA`, `TITLE_AREA` and the others,
  [chapter 5](TUT050-SCREENS.md)) are in Spectrum cells, 32 columns wide,
  and the mode 1 screen has 40: with `LEFT=4` there are 4 empty columns on
  each side, so the game is centred.  Without it, the game would sit in the
  top left corner of the screen.

Being in the `cpc464` subtree, these settings are only seen by the CPC
464 build.  In the manual, see [Building, running and debugging](../manual/18-BUILDING.md)
for `BIN_TARGET`, [The Amstrad CPC](../manual/17-CPC.md) for `CPC_MODE`,
`CPC_SCREEN_POSITION` and `CPC_PALETTE`, and [The GDATA
files](../manual/03-GDATA-FILES.md#patch_game_config) for `PATCH_GAME_CONFIG`.

## Building for the CPC

We build for the CPC as we did for the 128K, naming the platform in the
game directory:

```
make build PLATFORM=cpc464
```

The build ends with these lines:

```
Checking the link map against the cpc-flat memory map (code from 0x0100)...
  OK: program $0100-$932C, image to $8854, 7558 bytes free (load_limit $A6FC; bss up to $B0B3; stack $0100 down, 192 bytes kept)
Build completed SUCCESSFULLY (cpc-flat)
```

and it copies two files to the game directory:

- `game-cpc464.dsk`: a disc image.  The game is the file `GAME` on the disc.
- `game-cpc464.cdt`: a tape image of the same game.

`make mem` tells how much memory the game uses on the CPC 464, as it did on
the Spectrum: see "Reading `make mem` and the section check" in
[CPC-MEMORY-MAP.md](../design/CPC-MEMORY-MAP.md).

If you are working on the RAGE1 repository instead of your own copy of the
game, the command is `make build target_game=games/tutorial
PLATFORM=cpc464`.

## Running the game in Caprice32

The CPC emulator I use is
[Caprice32](https://github.com/ColinPitrat/caprice32).  After a CPC build,
`make run` starts it with `game-cpc464.dsk`, as a CPC 464 with a disc
drive, and types `RUN"GAME.` for you, so the game starts at once.

`make run` needs to know where Caprice32 is.  It runs `$(CAP32DIR)/cap32`
with the configuration file `$(CAP32DIR)/cap32.cfg`, and `CAP32DIR` is
`~/src/cpc/caprice32` unless you say otherwise.  That is where I have it: I
build Caprice32 from its sources, and the program and its configuration file
are both in its directory.  If yours is somewhere else, give the directory:

```
make run CAP32DIR=$HOME/caprice32
```

If you installed Caprice32 with its own `make install`, or from a package
of your Linux distribution, the program and the configuration file are in
different places.  `make install` puts the program in
`/usr/local/bin/cap32` and the configuration in `/etc/cap32.cfg` (a
package may put the program somewhere else: `which cap32` tells you
where).  Then name both: `CAP32` is the program, and `CAP32DIR` the
directory of `cap32.cfg`:

```
make run CAP32=/usr/local/bin/cap32 CAP32DIR=/etc
```

You can also set them once in your environment, e.g. with `export
CAP32=/usr/local/bin/cap32 CAP32DIR=/etc` in your shell's start-up file,
and then `make run` is enough.

If you use the Docker image, there is no emulator inside it: run Caprice32
on your own computer, in the directory of your game:

```
cap32 -a 'run"GAME.' game-cpc464.dsk
```

`-a` types the command for you when the CPC starts (if Caprice32 does not
find its ROMs, give it its configuration file too: `-c
<path>/cap32.cfg`).  Without `-a`, type
`RUN"GAME` and Return at the CPC's prompt.  Out of the box Caprice32 is a CPC 6128, and
our game runs on it as well.  The full command line that `make run` uses,
as a CPC 464, is in [USAGE-OVERVIEW.md](../design/USAGE-OVERVIEW.md), section
"Running in Caprice32".

On Windows and macOS, JNext and Caprice32 may not be in your `PATH` after
installing them: add their directories to it, or type the full path of the
program.

First comes the menu, then the intro, and after them the game:

![The menu on the CPC](img/170-cpc-menu.png)

![The game on the CPC, with datagen's palette](img/170-cpc-auto-palette.png)

It works!  The same game, with the same graphics... but something is wrong
with the colours: Marcos's lives, bright yellow on the Spectrum, are white
(looks grey).

## The palette

To understand what happened, we must look at how RAGE1 colours our
Spectrum graphics in mode 1.  Our BTiles are drawn from PNG files, but they
are still Spectrum graphics: each 8x8 cell has an ink and a paper colour.
In mode 1, RAGE1 draws the ink pixels of each cell in the pen of its ink
colour, and the paper pixels in the pen of its paper colour.  Each sprite is
drawn in one pen.  But there are only 4 pens, and our game uses more than
4 colours, so some colours must share a pen.

Which 4 colours?  When the game does not say, datagen chooses them: pens 0
and 1 are the paper and ink of `DEFAULT_BG_ATTR` (black and white, in our
game), and pens 2 and 3 are the two other colours used in most 8x8 cells of
the BTiles and sprites.  datagen writes the palette it chose in a comment
in `build/generated/features.h`, in the RAGE1 directory:

```
// CPC_MODE 1 palette: firmware colours 0,13,3,26
```

Firmware colours 0 and 13 are black and white, from `DEFAULT_BG_ATTR`;
3 is red, the colour of the walls, and 26 is bright white, the colour of
the furniture.  datagen counts the cells of each BTile once for each time
it is placed on the screens: our wall is a small 2x2 BTile, only 4 cells,
but it is placed all over the house, so red gets a pen.  And the yellow of
the lives?  The life icon is not placed on any screen (the engine draws it
in the lives area), so its 4 cells count only once, and yellow lost
against the colours of the walls and the furniture.

A colour that is not in the palette is drawn in the pen whose colour is
nearest to it.  For our bright yellow that is white, so the lives are
drawn in white.

The fix is to choose the palette ourselves, with `CPC_PALETTE`: the
firmware colours of pens 0 to 3.  I want black for the background, red for
the walls, white for most of the graphics, and bright yellow for the
lives:

```
// the CPC stage: the Amstrad CPC 464 build, in mode 1 (4 colours), with the
// 32 columns of the ZX screen in the middle of the 40 of the CPC.
// The palette: without CPC_PALETTE datagen picks black, white (looks
// grey), red and bright white (the colours of most cells of the graphics
// on the screens), and the bright yellow lives come out white; so the
// palette is given here: firmware colours 0 (black), 3 (red), 13 (white)
// and 24 (bright yellow)
PATCH_GAME_CONFIG
	BIN_TARGET		dsk,cdt
	CPC_MODE		1
	CPC_SCREEN_POSITION	LEFT=4
	CPC_PALETTE		0,3,13,24
END_GAME_CONFIG
```

This is the final `cpc464/game_data/patches/game_config/cpc464.gdata` of
the game.  Firmware colour 3 is red, 13 white and 24 bright yellow (the
CPC colour that each Spectrum colour becomes is in the table of
`CPC_COLOR_MAP` in [the
manual](../manual/17-CPC.md#cpc_color_map-which-cpc-colour-is-each-zx-colour)).  Pen 0 is the
background, the colour of the cells where nothing is drawn, so it is the
black of our `DEFAULT_BG_ATTR`.  We build and run again:

![The game on the CPC, with its own palette](img/170-cpc-bedroom.png)

Now the lives are yellow again.  Nothing is free, though: with only 4 pens,
bright white is gone, and the furniture is drawn in white, the nearest
colour.  Choosing the palette of a mode 1 game is always choosing which
colours to give up (mode 0, below, has 16 colours, at a price).

## What changed, and what did not

That is the whole port: one file.  Everything else is the game we built for
the Spectrum:

- **The graphics** are the same PNG files.  For graphics with more than
  two colours in a cell, or drawn for the CPC, a BTile or sprite can also
  have CPC art of its own, `CPC_PNG_DATA` (see [the
  manual](../manual/17-CPC.md#art-for-the-cpc-cpc_png_data)).

- **The text** is drawn in the ink and paper of `DEFAULT_BG_ATTR` in mode 1,
  whatever colour the game prints it in: the menu, which is yellow, white
  and cyan on the Spectrum, is all in one colour on the CPC.

- **The C code** of chapter 11 builds for the CPC as it is, because it
  only uses the engine's functions: e.g. `input_wait_key()` from
  `rage1/input.h` instead of z88dk's own Spectrum functions.  If your game
  has code of its own, read [Code for both
  machines](../manual/17-CPC.md#code-for-both-machines) in the manual.

- **The sound effects** of chapter 12 are beeper effects, and the CPC has
  no beeper: RAGE1 plays a similar AY effect for each one, without any
  change in the game (`CPC_SOUND_MAP` lets you choose them).  This is also
  why our rules and game functions play sounds by their event name
  (`PLAY_SOUND SOUND_ITEM_GRABBED` in a rule, `audio_sfx_play(
  SOUND_GAME_WON )` in C): a beeper effect named directly does not build
  for the CPC.

- **The codeset** of chapter 16: the CPC 464 has no banks, so the
  games-played counter goes in the main program, as on the 48K.

- **The keys** are the same: Q, A, O, P and Space.

## The CPC 6128

The CPC 6128 has 128K in banks, as the 128K Spectrum, and RAGE1 uses them
in the same way: datasets, codesets and music in the banks (see
[CPC-MEMORY-MAP.md](../design/CPC-MEMORY-MAP.md), memory map S).  A CPC 6128 build
of our game would need a `cpc6128` subtree with the CPC settings, as
`cpc464`, and the datasets of the 128K stage again (the
`zx128/game_data/patches/map/datasets.gdata` of [chapter
15](TUT150-DATASETS.md)), since a build only uses the subtree of its own
platform.  The game does not need the extra memory, so I left it at the
CPC 464.

## Other video modes

Mode 1 in 4 colours is not the only way to draw the game on the CPC.
`CPC_MODE` has other values:

- `1_MONO`: mode 1 in only 2 colours, those of `DEFAULT_BG_ATTR`; the
  graphics take half the memory.
- `1_IMASK`: as `1`, but the sprites take half the memory.
- `2`: mode 2, 2 colours, and the Spectrum graphics drawn half as wide.
- `0`: mode 0, 16 colours, but only 20 columns: the game needs its own
  map and its own CPC graphics.

They are compared side by side, with their memory, in
[the manual](../manual/17-CPC.md#cpc_mode-the-screen-mode).

## The end

And that is it: our game runs on three machines, from the same files.  I
hope this tutorial helps you build your own game with RAGE1.  If it does,
I would love to hear about it!
