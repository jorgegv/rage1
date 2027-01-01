# The Amstrad CPC

[Manual](README.md) · previous: [Memory](16-MEMORY.md) · next: [Building, running and debugging](18-BUILDING.md)

RAGE1 builds games for the ZX Spectrum (the "ZX" in this manual) and for the Amstrad CPC 464 and CPC
6128 (the "CPC"). The screens, sprites, enemies, items and rules of a game are written in the same
way for both. This chapter explains what is different on the CPC: how it shows colours, the settings
that begin with `CPC_`, and how one game can be built for the two machines.

| The demo game on the ZX | The same game on the CPC |
|---|---|
| ![games/default on the ZX, in many colours](img/zx-default-start.png) | ![The same screen on the CPC, in the four colours of its palette](img/cpc-default-start.png) |

## In short

You have a game for the ZX and want it on a CPC too. Make one file, in a directory with the name of
the machine, beside `game_data/`:

```
mygame/
    game_data/                                         your game, as it is
    game_src/
    cpc464/game_data/patches/game_config/cpc464.gdata  what changes on the CPC 464
```

with this in it:

```
PATCH_GAME_CONFIG
	BIN_TARGET	dsk,cdt
	GFX_BACKEND	JSP
	CPC_MODE	1
	CPC_SCREEN_POSITION	LEFT=4
END_GAME_CONFIG
```

and build it with the name of the machine:

```
make build PLATFORM=cpc464
```

You get a disc, `game-cpc464.dsk`, and a tape, `game-cpc464.cdt`. `make build` alone still makes the
ZX game. The rest of the chapter explains each line, and what you can do to make the game look good.

## What changes if you know the ZX

**Cells.** On both machines the engine works in cells: squares of 8x8 pixels. A ZX screen has 32x24
cells. A CPC screen has more or fewer, depending on its mode.

**Modes.** The CPC has three screen modes. More colours mean fewer and wider pixels:

| Mode | Pixels | Cells (columns x rows) | Colours at once | Shape of a pixel |
|---|---|---|---|---|
| 0 | 160x200 | 20x25 | 16 | twice as wide as it is tall |
| 1 | 320x200 | 40x25 | 4 | square, as on the ZX |
| 2 | 640x200 | 80x25 | 2 | half as wide as it is tall |

**Pens and inks, not attributes.** On the ZX, each cell has an *attribute*: its own ink colour and
paper colour. The CPC has no attributes. Each *pixel* has a number, its *pen* (0 to 3 in mode 1),
and each pen has one colour, its *ink*, that is the same for the whole screen. The list of the inks
of all the pens is the *palette*.

So on the CPC:

- a cell can have more than two colours;
- but the whole screen has only 4 colours in mode 1, while a ZX screen can show 15;
- if you change the ink of a pen, everything that is drawn in that pen changes at once.

**27 colours.** The CPC has 27 colours to choose from. They are numbered 0 to 26, from dark to
bright. These are the numbers that the CPC's own system (its *firmware*) and its BASIC use:

![The 27 colours of the CPC with their numbers](img/17-cpc-colours.png)

| Nº | Name | RGB | Nº | Name | RGB | Nº | Name | RGB |
|---|---|---|---|---|---|---|---|---|
| 0 | Black | `000000` | 9 | Green | `008000` | 18 | Bright Green | `00FF00` |
| 1 | Blue | `000080` | 10 | Cyan | `008080` | 19 | Sea Green | `00FF80` |
| 2 | Bright Blue | `0000FF` | 11 | Sky Blue | `0080FF` | 20 | Bright Cyan | `00FFFF` |
| 3 | Red | `800000` | 12 | Yellow | `808000` | 21 | Lime | `80FF00` |
| 4 | Magenta | `800080` | 13 | White (grey) | `808080` | 22 | Pastel Green | `80FF80` |
| 5 | Mauve | `8000FF` | 14 | Pastel Blue | `8080FF` | 23 | Pastel Cyan | `80FFFF` |
| 6 | Bright Red | `FF0000` | 15 | Orange | `FF8000` | 24 | Bright Yellow | `FFFF00` |
| 7 | Purple | `FF0080` | 16 | Pink | `FF8080` | 25 | Pastel Yellow | `FFFF80` |
| 8 | Bright Magenta | `FF00FF` | 17 | Pastel Magenta | `FF80FF` | 26 | Bright White | `FFFFFF` |

In GDATA you write the numbers. In a PNG image for the CPC you use the RGB values.

## One game for the ZX and the CPC: overlays

An *overlay* is a directory with what a game has different on one machine. Its name is the name of
the machine as `PLATFORM` writes it: `cpc464` or `cpc6128` (also `zx48` and `zx128`). It can have a
`game_data/` and a `game_src/`:

```
mygame/
    game_data/                     for all the machines
    game_src/                      for all the machines
    cpc464/game_data/              only for the CPC 464
    cpc464/game_src/
    cpc6128/game_data/             only for the CPC 6128
    cpc6128/game_src/
```

`make build PLATFORM=cpc464` copies the files of `cpc464/` over your own files, in a work directory
(your files do not change). A file with the same path and name takes the place of the shared one,
and a new file is added. So there are two ways to change something:

- **Patch it.** `PATCH_GAME_CONFIG`, `PATCH_BTILE`, `PATCH_SPRITE`, `PATCH_HERO`... change some
  lines of a thing and keep the rest. This is the best way for a few settings, as in the example
  above. See [The GDATA files](03-GDATA-FILES.md).
- **Replace the file.** `games/default_jsp/cpc464/game_data/game_config/Game.gdata` is a whole
  `Game.gdata` for the CPC, and takes the place of the one in `game_data/game_config/`.

Some rules:

- The game must say a ZX machine in its own `PLATFORM`, in the shared `game_data/`. You choose the
  CPC on the command line. A game that says `PLATFORM cpc464` there is for the CPC only.
- There is no overlay for "any CPC". If you want the game on the CPC 464 and on the CPC 6128, make
  the two directories, with a copy of the files that are the same.
- The overlay needs its `game_data/` directory, even if it is empty. An overlay with only a
  `game_src/` is not enough.

### A game for the CPC only

You need no overlay. Say so in the game config:

```
BEGIN_GAME_CONFIG
	NAME		MinimalGame
	PLATFORM	cpc464
	CPC_MODE	1
	CPC_SCREEN_POSITION	LEFT=4
	SCREEN		INITIAL=Screen01
	...
END_GAME_CONFIG
```

`games/palette_cpc` is one. `ZX_TARGET`, the old name of `PLATFORM`, is not valid for a CPC. A game
for the CPC 464 can have a `cpc6128/` overlay, as this one has.

### GFX_BACKEND

`GFX_BACKEND` is the library that draws the sprites: `SP1` or `JSP`. SP1 is for the ZX only. On the
CPC it is always JSP, and it is the default there. On the ZX the default is SP1. You need the line
`GFX_BACKEND JSP` in the overlay only if your shared game config says `GFX_BACKEND SP1`. It does no
harm if you always write it. More in [The game configuration](04-GAME-CONFIG.md).

## CPC_MODE: the screen mode

`CPC_MODE` chooses the mode of the screen, and how the graphics are kept in memory. It is the
setting that changes most how your game looks.

```
	CPC_MODE	1
```

There are six values. If you don't write it, it is `1`. A ZX build checks that the value is a good
one and then ignores it, so you can write it in the shared game config or in the overlay.

| `CPC_MODE` | Colours | Choose it when |
|---|---|---|
| `1_MONO` | 2, or 4 with a `CPC_PALETTE` | you want the game that takes the least memory, and one colour is enough for the scenery |
| `1` | 4 | you want your ZX graphics in colour, or art drawn for the CPC |
| `1_IMASK` | 4 | the same, but the sprites take too much memory |
| `2` | 2 | you want 80 columns and very fine pixels |
| `0` | 16 | you want many colours, and you will draw all the art for the CPC |
| `0_IMASK` | 16 | the same, but the sprites take too much memory |

Here is almost the same game in each one:

| `1_MONO` | `1_MONO` with a `CPC_PALETTE` |
|---|---|
| ![A game in 1_MONO: everything is in one colour](img/cpc-mode1-mono.png) | ![1_MONO with a palette: the scenery is in one colour and each sprite in its own](img/cpc-mode1-mono-palette.png) |

| `1` (`1_IMASK` looks the same) | `2` |
|---|---|
| ![A game in mode 1, with four colours](img/cpc-mode1.png) | ![A game in mode 2: the same art, half as wide](img/cpc-mode2.png) |

| `0` (`0_IMASK` looks the same) |
|---|
| ![A game in mode 0, with sixteen colours and wide pixels](img/cpc-mode0.png) |

And the hero of those screens, enlarged:

![The hero in 1_MONO, in 1_MONO with a palette, and in modes 1, 2 and 0](img/17-cpc-modes.png)

### The six modes side by side

| | `1_MONO` | `1` | `1_IMASK` | `2` | `0` | `0_IMASK` |
|---|---|---|---|---|---|---|
| Screen | 320x200 | 320x200 | 320x200 | 640x200 | 160x200 | 160x200 |
| Cells | 40x25 | 40x25 | 40x25 | 80x25 | 20x25 | 20x25 |
| Pens | 2, or 4 with `CPC_PALETTE` | 4 | 4 | 2 | 16 | 16 |
| Art it draws | the ZX art | the ZX art, in colour, or `CPC_PNG_DATA` | as `1` | the ZX art | `CPC_PNG_DATA` only | `CPC_PNG_DATA` only |
| Bytes for a cell of a BTile or of the font | 8 | 16 | 16 | 8 | 32 | 32 |
| Bytes for a cell of a sprite frame | 16 | 32 | 16 | 16 | 64 | 32 |
| `CPC_PALETTE` | 4 colours, or none | 4 colours, or automatic | 4 colours, or automatic | an error | 16 colours, or automatic | 16 colours, or automatic |
| `CPC_SCREEN_POSITION` | `TOP` 0-1, `LEFT` 0-8 | `TOP` 0-1, `LEFT` 0-8 | `TOP` 0-1, `LEFT` 0-8 | `TOP` 0-1, `LEFT` 0-48 | `TOP` 0-1, `LEFT` 0 | `TOP` 0-1, `LEFT` 0 |
| Demo game | `minimal_jsp`, `palette_mono_cpc` | `minimal_jsp_cpc_mode1`, `palette_cpc` | `default_jsp` | `minimal_jsp_cpc_mode2` | `minimal_jsp_cpc_mode0` | `minimal_jsp_cpc_mode0_imask` |

A sprite takes more than a BTile because, besides its graphic, it has a *mask*: which pixels let the
background be seen. The `_IMASK` modes ("implicit mask") do not keep it.

### `1_MONO`

The same graphics as on the ZX, in two colours for the whole screen: the paper (pen 0) and the ink
(pen 1) of `DEFAULT_BG_ATTR`, with its `BRIGHT` if it has it. The colours of BTiles and sprites are
not used.

With a `CPC_PALETTE` you get 4 colours. The BTiles and the text are still in pen 1 on pen 0, but
each sprite is drawn, whole, in pen 1, 2 or 3, as its `COLOR` says (the `COLOR` of the enemy, of the
hero or of its bullets). This is from `games/palette_mono_cpc`:

```
	CPC_MODE	1_MONO
	// pens 0-3: black, bright cyan, bright white, bright red
	CPC_PALETTE	0,20,26,6
	// the colours of COLOR in those pens
	CPC_COLOR_MAP	CYAN=20 WHITE=26 RED=6
```

- A sprite without a `COLOR` is in pen 1.
- The `COLOR` becomes a CPC colour (see
  [`CPC_COLOR_MAP`](#cpc_color_map-which-cpc-colour-is-each-zx-colour)), and the sprite takes the
  pen with the nearest colour. It is never pen 0, as it would not be seen. There is no warning if
  the nearest one is far.
- A ZX colour without `BRIGHT` becomes one of the dark CPC colours. That is why the example says
  `WHITE=26`: without it, `WHITE` is 13, a grey, and could take another pen.
- With `CPC_PALETTE` the sprites that move take 8 to 10 % more time to draw, all of them, also those
  in pen 1. The program is about 2 KB smaller.

Two more settings are only for this mode: [`CPC_FAST_SPRITES`](#cpc_fast_sprites-faster-sprites) and
[`CPC_SPRITE_SECOND_PEN`](#cpc_sprite_second_pen-three-colours-in-a-sprite).

### `1`

The default. The same graphics as on the ZX, in 4 colours:

- **BTiles**: in each cell, the ink pixels take the pen of the cell's ink, and the paper pixels the
  pen of its paper. In a one-colour game (`COLOR MODE=MONO`), those of `GAMEAREA_ATTR`.
- **Sprites**: each one is drawn in one pen, on every screen. It is the colour that most of the
  enemies that use the sprite have. The `COLOR` of the hero and of the bullets count as one enemy
  more each. If nobody gives the sprite a colour, it is the ink of `DEFAULT_BG_ATTR`. The pixels
  that hide the background without being drawn (the black outline) are in pen 0.
- **Text**: always in the ink of `DEFAULT_BG_ATTR` on its paper, whatever colour the game prints it
  in.

A ZX colour becomes a CPC colour, and then the pen with the nearest colour. If the ink and the paper
of a cell are different on the ZX but fall in the same pen, the ink takes the next nearest pen, so
that you can still see the drawing.

You can also draw your own art for this mode, with up to 4 colours in any cell: see
[Art for the CPC](#art-for-the-cpc-cpc_png_data).

A sprite pixel that is set in the graphic and in the mask at the same time is an error in this mode.

### `1_IMASK`

It is mode `1` with sprites that take half the memory. The price: pen 0 is transparent in the
sprites. A black outline around the hero, on a game with black in pen 0, is not drawn: you see the
background there.

If you draw a sprite with `CPC_PNG_DATA` and it has pixels in the colour of pen 0, the build warns
you:

```
Sprite 'Hero': frame 7: 8 opaque pixels in pen 0, which CPC_MODE 1_IMASK draws transparent (the first at row 7, column 6)
```

(Rows and columns count from 0.) Repeating the colour in another pen does not help: art always takes
the first pen that has its colour. Draw those pixels in another dark colour of the palette, or give
pen 0 a colour that the sprites don't use. There is no warning for sprites that use their ZX art:
their outline is always in pen 0.

The mode uses 256 bytes of memory more for a table, so it pays off when you have some sprites.

### `2`

The ZX graphics in two colours, as in `1_MONO`, but with pixels half as wide. So a square on the ZX
is a tall rectangle here, and the 32 columns of a ZX screen take only 32 of the 80 of the CPC.
`CPC_SCREEN_POSITION LEFT=24` puts them in the centre.

For art that looks right, draw it for this mode, with twice as many pixels across. RAGE1 does not
stretch it. A game only for the CPC can use the 80 columns, also in a map drawn for
[MAPGEN](15-MAPGEN.md#the-size-of-the-screens).

- `CPC_COLOR_MAP` and `CPC_PNG_DATA` are ignored.
- `CPC_PALETTE` is an error: the two colours are those of `DEFAULT_BG_ATTR`.
- It leaves the least memory to the game of all the modes.

### `0`

16 colours, with wide pixels. RAGE1 cannot turn ZX art into this, so **every BTile and every sprite
needs its `CPC_PNG_DATA`**. The build stops at the first one without it. If the game is only for
this mode you can leave out `PIXELS`, `MASK` and `ATTR`.

The screen has only 20 columns, so a map for the ZX does not fit. The game needs a map of its own,
with screens of 20 columns at most, and all its areas and positions inside them. If you share a game
with the ZX, put in the overlay a whole game config and the files of `map/`, with the same names as
the shared ones, so that they take their place. If you draw the map for MAPGEN, it can [write them
there](15-MAPGEN.md#the-size-of-the-screens), but its BTiles have no `CPC_PNG_DATA`: you [add it with a
patch](15-MAPGEN.md#the-colours-on-the-cpc).

The text is in the colours of `DEFAULT_BG_ATTR`.

### `0_IMASK`

It is mode `0` with sprites that take half the memory, and pen 0 is transparent in them, as in
`1_IMASK`.

### Memory

The library that draws keeps tables in memory, and their size depends on the mode:

| `CPC_MODE` | Tables | CPC 464: the program, as it is loaded, ends by | CPC 464: its variables end by | CPC 6128: largest dataset |
|---|---|---|---|---|
| `1_MONO`, `1` | 3,917 bytes | `0xA6FB` | `0xB0B2` | 12,211 bytes |
| `1_IMASK` | 4,173 bytes | `0xA6FB` | `0xAFB2` | 11,955 bytes |
| `2` | 8,090 bytes | `0xA065` | `0xA065` | 8,038 bytes |
| `0` | 1,843 bytes | `0xA6FB` | `0xB8CC` | 14,285 bytes |
| `0_IMASK` | 2,099 bytes | `0xA6FB` | `0xB7CC` | 14,029 bytes |

A *dataset* is a group of screens with their graphics ([Memory](16-MEMORY.md)). The table looks good
for mode `0`, but its graphics are four times bigger than those of `1_MONO`: that counts much more.
`make mem` shows what your game takes.

## CPC_PALETTE: the colours of the pens

`CPC_PALETTE` says the colour of each pen: 4 numbers in the modes `1`, `1_IMASK` and `1_MONO`, 16 in
`0` and `0_IMASK`. The first is for pen 0.

```
	// pens 0-3: black, bright cyan, bright red, bright white
	CPC_PALETTE	0,20,6,26
```

| Argument | Needed? | What it is |
|---|---|---|
| the list | yes | 4 or 16 colours of the CPC, 0 to 26, separated by commas |

- **Pen 0 is the background**: the empty cells, and the pixels of the sprites that are "off".
- You can repeat a colour. What you draw takes the first pen that has it. If all the pens have the
  same one, you get a warning.
- In `CPC_MODE 2` it is an error. On the ZX it is ignored.

The colours stay the same in all the game, unless a rule changes them with
[`CPC_SET_INK`](#cpc_set_ink-changing-a-colour-in-the-game).

### Without CPC_PALETTE: the automatic palette

Leave the line out and RAGE1 chooses the colours for you (there is no word for "automatic"):

- pen 0 is the paper of `DEFAULT_BG_ATTR`, and pen 1 its ink;
- the others are the colours that your BTiles and sprites use in most cells. If a pen is left over,
  it repeats the colour of pen 0.

After a build, look for the palette in `build/generated/features.h`:

```
// CPC_MODE 1 palette: firmware colours 0,10,6,0
```

It is a good start: copy the numbers to a `CPC_PALETTE` and change what you don't like. If you write
no palette, a new BTile can change the colours of the whole game.

In `1_MONO` nothing is chosen: without `CPC_PALETTE` the game has 2 colours.

<details>
<summary>How the cells are counted</summary>

The ink and the paper of each cell of a BTile count, or the colours of its `CPC_PNG_DATA`. A BTile
counts once for each time that it is on a screen: as `BTILE` or `SCREEN_DATA`, as an `ITEM` or
`CRUMB`, and in the positions of a `BACKGROUND`, times the chance that its `PROBABILITY` gives to
each. If it is on no screen, it counts once. A sprite counts once for each frame. If two colours are
used the same, the one with the lower number goes first.
</details>

## CPC_COLOR_MAP: which CPC colour is each ZX colour

Your BTiles, enemies and `DEFAULT_BG_ATTR` have ZX colours. `CPC_COLOR_MAP` says which CPC colour
each one becomes:

```
	CPC_COLOR_MAP	RED=6 BRIGHT_RED=15
	CPC_COLOR_MAP	WHITE=26
```

| Argument | Needed? | What it is |
|---|---|---|
| `<COLOUR>=<n>` | one or more | `<COLOUR>`: `BLACK`, `BLUE`, `RED`, `MAGENTA`, `GREEN`, `CYAN`, `YELLOW` or `WHITE`, alone or with `BRIGHT_` before it. `<n>`: the CPC colour, 0 to 26 |

You can write several lines, also in an overlay. If a colour is in more than one, the last counts.
The colours that you don't write take these:

| ZX colour | CPC colour | With `BRIGHT` | CPC colour |
|---|---|---|---|
| `BLACK` | 0 Black | `BRIGHT_BLACK` | 0 Black |
| `BLUE` | 1 Blue | `BRIGHT_BLUE` | 2 Bright Blue |
| `RED` | 3 Red | `BRIGHT_RED` | 6 Bright Red |
| `MAGENTA` | 4 Magenta | `BRIGHT_MAGENTA` | 8 Bright Magenta |
| `GREEN` | 9 Green | `BRIGHT_GREEN` | 18 Bright Green |
| `CYAN` | 10 Cyan | `BRIGHT_CYAN` | 20 Bright Cyan |
| `YELLOW` | 12 Yellow | `BRIGHT_YELLOW` | 24 Bright Yellow |
| `WHITE` | 13 White (grey) | `BRIGHT_WHITE` | 26 Bright White |

The colours without `BRIGHT` are darker on the CPC than on the ZX. If your game looks dark, map them
to the bright ones: `CPC_COLOR_MAP WHITE=26 CYAN=20 RED=6`.

**The palette and the map work together.** A ZX colour becomes a CPC colour with the map, and the
CPC colour goes to the pen of the palette that has the nearest one. So, to draw a ZX colour in a
certain pen, map it to the colour of that pen. This is from `games/default_jsp`, for the CPC. It
says the pen of every colour but black: what was red, magenta or yellow is drawn in pen 3, bright
red:

```
	CPC_PALETTE	0,20,18,6
	CPC_COLOR_MAP	BLUE=20 BRIGHT_BLUE=20 CYAN=20 BRIGHT_CYAN=20 WHITE=20 BRIGHT_WHITE=20
	CPC_COLOR_MAP	GREEN=18 BRIGHT_GREEN=18
	CPC_COLOR_MAP	RED=6 BRIGHT_RED=6 MAGENTA=6 BRIGHT_MAGENTA=6 YELLOW=6 BRIGHT_YELLOW=6
```

Where it is used:

- `1` and `1_IMASK`: all the ZX art and the text;
- `1_MONO`: only the colour of the sprites, with a `CPC_PALETTE`;
- `0` and `0_IMASK`: only the text, as the art has its own CPC colours;
- `2`: ignored. On the ZX: checked, and ignored.

## CPC_SCREEN_POSITION: where the game is on the screen

A CPC screen in mode 1 has 40x25 cells, and a game made for the ZX uses 32x24. `CPC_SCREEN_POSITION`
says where to put them. Without it, they are at the top left corner. `LEFT=4` puts them in the
centre:

```
	CPC_SCREEN_POSITION	LEFT=4
```

![The 40x25 cells of the CPC screen, and the 32x24 of the game four columns to the right](img/17-screen-position.png)

| Argument | Needed? | What it is |
|---|---|---|
| `TOP` | no | the row of the CPC screen where row 0 of the game is: 0 (default) or 1 |
| `LEFT` | no | the column of the CPC screen where column 0 of the game is. Default 0. In the modes `1`, `1_MONO` and `1_IMASK`, 0 to 8 (4 for the centre). In `2`, 0 to 48 (24 for the centre). In `0` and `0_IMASK`, only 0 |

- **All the positions of the game count from there**: areas, BTiles, sprites, hotzones... You don't
  change any of them.
- The cells above and to the left of the game stay empty.
- The cells to the right and below can be used. A game for the CPC can have an area as wide as
  `40 - LEFT` columns (`80 - LEFT` in mode 2, 20 in mode 0) and as tall as `25 - TOP` rows. The
  screens of a map drawn for [MAPGEN](15-MAPGEN.md#the-size-of-the-screens) can be that large too.
- The build checks that `GAME_AREA`, `LIVES_AREA`, `INVENTORY_AREA`, `DEBUG_AREA` and `TITLE_AREA`
  are inside those limits. An area that fits on the ZX fits here, but not in mode 0.
- A ZX build ignores it.

## CPC_ROM_FONT: the letters

The ZX uses the letters of its ROM, and so does the CPC. When the game starts, it copies characters
33 to 127 from the ROM of the CPC to memory. `CPC_ROM_FONT 0` leaves the copy out:

```
	CPC_ROM_FONT	0
```

| Value | What it does |
|---|---|
| `1` (default) | the game has the letters of the CPC |
| `0` | the game has only the characters of its `CUSTOM_CHARSET` ([The game configuration](04-GAME-CONFIG.md)). The others are drawn as spaces |

What you save with `0`, and also the little code that makes the copy:

| `CPC_MODE` | Bytes |
|---|---|
| `1_MONO`, `2` | 760 |
| `1`, `1_IMASK` | 1,520 |
| `0`, `0_IMASK` | 3,040 |

Use it if the game has its own font with all the characters that it needs, or if it writes no text,
or draws it with BTiles. A screen `TITLE` with a missing character is an error. But RAGE1 does not
know the texts that your own code prints (`gfx_print_string()`, `gfx_tile_put()`, `debug_out()`):
look at them on the screen. A ZX build checks the value and ignores it.

## CPC_FAST_SPRITES: faster sprites

(Only in `CPC_MODE 1_MONO`.) With `1`, the sprites that move are drawn in about a third less time,
in the frames where nothing else changes on the screen. The picture is the same, and you change
nothing in the data or the code of the game. The default is `0`.

```
	CPC_MODE	1_MONO
	CPC_FAST_SPRITES	1
```

**With `0`**, the screen is drawn by cells of 8x8 pixels. A sprite that moves marks all the cells of
its old place and of its new place. Then each marked cell is made again, the background and the
sprites over it, and copied to the screen. This is right in all cases, but it does the work of a
whole cell also where the sprite is only in one or two of its lines.

**With `1`**, a sprite that moved does not mark cells. It is drawn over the background straight to
the screen, in one go, and only the pixel lines of its old and new places. Sprites that touch each
other (their old and new places share cell columns and pixel lines) are first put together in a
small buffer, and then drawn in one go too: for two of them, that takes about a fifth less time.

This way cannot be used always. The engine decides it again in each frame, and a sprite that cannot
be drawn so is drawn by cells, as with `0`. The picture is never wrong: that frame only takes
longer.

| In this frame | How the sprites are drawn with `1` |
|---|---|
| the hero and an enemy move, apart from each other | the two in the fast way |
| the hero moves and touches an enemy | the two together, in the fast way |
| anything else changes a cell, **anywhere on the screen**: a tile, an animated BTile, a counter, a text, a sprite that appears or disappears (a bullet, an enemy killed) | **all** by cells |
| a sprite is over a cell that is drawn in front of the sprites (RAGE1 makes none, only game code that calls JSP) | that one by cells |
| a sprite is partly outside its area | that one by cells |
| the old and new places of a sprite take more than 8 cells across, or it moved 16 pixels or more | that one by cells |

If a sprite that has to be drawn by cells touches another one, all the sprites that touch another
one are drawn by cells in that frame. It is the same if two of those are one above the other without
touching (in a column of three, the first and the last), or if together they are more than 64 lines
high in one cell column.

- **When to use it:** when what slows the game down is the drawing of the sprites, and the rest of
  the screen does not change in most frames. For example, a room with an enemy or two and the hero
  walking. In a game of 56 screens for the CPC 6128, with the hero walking and music on, a turn of
  the game loop went from 35.0-47.8 ms to 25.8-41.1 ms in four rooms of 2 and 3 enemies. Measure
  your own.
- **When not to use it:** in a game that changes a tile, a counter or a text in most frames. You pay
  the memory and the slower full redraw for almost nothing. It also does little for a game that is
  slow for another reason.
- **Memory:** about 1.6 KB of the program, or 2.3 KB with coloured sprites (a `CPC_PALETTE`), with
  the buffer in them, and 3 bytes for each sprite.
- **Full redraw:** to draw the whole screen, as when the hero enters one, takes 21 % longer, about
  43 ms more. The code that draws cells is made shorter, to pay for the rest.

`1` in another `CPC_MODE` is an error. A ZX build checks the value and ignores it.

Your own code can notice the difference only if it uses the insides of the JSP library: its marked
("dirty") cells and its table `jsp_frame_sprites` no longer say what moved. The document
`external/jsp/doc/CPC-USAGE.md`, in the RAGE1 directory, explains it ("Lone MONO sprites").

## CPC_SPRITE_SECOND_PEN: three colours in a sprite

(Only in `CPC_MODE 1_MONO` with a `CPC_PALETTE`.) In that mode a sprite has one colour, the pen of
its `COLOR`, and black (pen 0). With `CPC_SPRITE_SECOND_PEN 1` its pixels can also be in a second
pen, **the same one for all the sprites of the game**. The default is `0`.

```
	CPC_MODE	1_MONO
	CPC_PALETTE	0,13,26,6
	CPC_COLOR_MAP	WHITE=26 RED=6
	CPC_SPRITE_SECOND_PEN	1
```

The mask and the graphic of the sprite say the colour of each pixel:

| Mask | Graphic | The pixel is |
|---|---|---|
| on | off | transparent |
| off | off | in pen 0 |
| off | on | in the pen of the sprite's `COLOR` |
| on | on | in the second pen |

If you take the graphic and the mask from the same PNG, no pixel is of the last kind. Draw two PNGs:

- one for the graphic, with the pixels of the two pens in the `FGCOLOR`. Use it in `PNG_DATA`;
- one for the mask, with the transparent pixels and those of the second pen in the `MASKCOLOR`. Use
  it in `PNG_MASK`.

[Sprites](06-SPRITES.md) explains those two lines.

The second pen is pen 1 at the start, that of the BTiles. Your code can change it (with
`#include "rage1/gfx.h"`):

```c
jsp_mono_second_pen = 2;	// 0 to 3
```

A sprite shows the change the next time that it is drawn. To see it at once in all of them, move
each sprite of the screen to the place where it is, and call `gfx_update()`.

- It takes about 0.1 KB of the program, and the sprites take 1 to 5 % more time to draw.
- If your sprites already have pixels that are on in the mask and in the graphic, they change
  colour: without this setting they are drawn in the pen of the sprite.
- In another `CPC_MODE`, or without a `CPC_PALETTE`, `1` is an error. A ZX build checks the value
  and ignores it.

## Art for the CPC: CPC_PNG_DATA

In the modes `1` and `1_IMASK` your ZX art is drawn in colour, but it is still art of two colours in
each cell, and each sprite has one colour. With `CPC_PNG_DATA` you give a BTile or a sprite another
drawing for the CPC, where each pixel can be in any of the colours of the palette. In the modes `0`
and `0_IMASK` you must give it to all of them.

The line goes in the BTile or the sprite. This is the hero of `games/minimal_jsp_cpc_mode1`:

```
	CPC_PNG_DATA	FILE=game_data/png/hero.png XPOS=0 YPOS=0 WIDTH=16 HEIGHT=128 MASKCOLOR=ff00ff
```

How to do it:

1. **Choose the palette first** and write it in `CPC_PALETTE`.
2. **Draw the PNG with the RGB values** of the table [above](#what-changes-if-you-know-the-zx), only
   with the colours of the palette. Each of red, green and blue is `00`, `80` or `FF`. Another value
   becomes the nearest one, with a warning. A colour that is not in the palette is an error.
3. **The size is that of the BTile or the sprite**: 8 pixels for each of its `COLS`, and 8 for each
   of its `ROWS`, times its `FRAMES` (one frame below the other). In mode 0 too: a cell has 8x8
   pixels, but they are wide.
4. **In a sprite, paint what is transparent** in a colour that is not in the sprite, and say it in
   `MASKCOLOR`. The transparent pixels of the PNG itself count as black, also in a BTile.

You can write several lines in one BTile or sprite: their pieces go one below the other. The
arguments, one by one, are in [BTiles](05-BTILES.md) and [Sprites](06-SPRITES.md).

If the game is also for the ZX, put the line in the overlay with a patch, and the PNG in the `png/`
directory of the overlay:

```
// cpc464/game_data/patches/btiles/cpc_art.gdata
PATCH_BTILE NAME=Live
	CPC_PNG_DATA	FILE=game_data/png/live_cpc.png XPOS=0 YPOS=0 WIDTH=8 HEIGHT=8
END_BTILE
```

The path in `FILE` begins with `game_data/`, also in an overlay: the files are already together when
the build reads them. For a sprite it is the same, with `PATCH_SPRITE` and `END_SPRITE`, and
`MASKCOLOR`.

The modes `1_MONO` and `2`, and the ZX, do not draw `CPC_PNG_DATA`. So keep the ZX art too
(`PNG_DATA` or `PIXELS`), unless the game is never built for them.

## CPC_SET_INK: changing a colour in the game

(CPC only.) `CPC_SET_INK` is an action of a rule ([Rules](11-RULES.md)) that changes the colour of a
pen. All that is drawn in that pen, on all the screen, changes at once, and no time is lost in
drawing anything again. Use it for a storm, a room without light, or an alarm.

This rule, from `games/palette_cpc`, changes three colours after two seconds:

```
BEGIN_RULE
	SCREEN	Screen01
	WHEN	GAME_LOOP
	CHECK	GAME_TIME_MORE_THAN 2
	DO	CPC_SET_INK PEN=0 FW=1
	DO	CPC_SET_INK PEN=2 FW=BRIGHT_GREEN
	DO	CPC_SET_INK PEN=BORDER FW=BRIGHT_RED
END_RULE
```

| Before | After |
|---|---|
| ![The game with its palette](img/cpc-set-ink-before.png) | ![The background is blue, the hero green and the border red](img/cpc-set-ink.png) |

| Argument | Needed? | What it is |
|---|---|---|
| `PEN` | yes | the pen, or `BORDER` for the border of the screen. The pens are 0-1 in the modes `1_MONO` and `2`; 0-3 in `1`, `1_IMASK` and `1_MONO` with a `CPC_PALETTE`; 0-15 in `0` and `0_IMASK` |
| `FW` | yes | the new colour: a CPC colour, 0 to 26, or the name of a ZX colour, as `RED` or `BRIGHT_GREEN`. A name becomes a CPC colour as in `CPC_COLOR_MAP` |

- The colour stays, also on the other screens, until another rule changes it or the game ends. To go
  back to the first colour, write another rule.
- When the game ends, the engine puts back the palette of the game and the black border, before the
  "game over" or the end screen. So the menu and the next game have the right colours.
- On the ZX it does nothing. You can leave the rule in the shared `flow/` files.

## The loading screen

`LOADING_SCREEN` ([The game configuration](04-GAME-CONFIG.md)) works on the CPC with an image of its
own size, not with that of the ZX:

```
	LOADING_SCREEN	PNG=game_data/png/loading_screen.png CPC_MODE=0 WAIT_ANY_KEY=1
```

| `CPC_MODE` in the line | Size of the PNG | Colours at most | Demo game |
|---|---|---|---|
| `0` | 160x200 | 16 | `loadscreen_mode0_cpc` |
| `1` (default) | 320x200 | 4 | `loadscreen_cpc` |
| `2` | 640x200 | 2 | `loadscreen_mode2_cpc` |

| Mode 0 | Mode 1 | Mode 2 |
|---|---|---|
| ![A loading screen in mode 0](img/cpc-loading-mode0.png) | ![A loading screen in mode 1](img/cpc-loading-mode1.png) | ![A loading screen in mode 2](img/cpc-loading-mode2.png) |

- This `CPC_MODE` is only for the loading screen. It can be different from that of the game.
- The image can have any of the 27 colours: it does not use the palette of the game. The colour with
  most pixels is also that of the border. A transparent pixel counts as black.
- `WAIT_ANY_KEY=1` waits for a key, or for a joystick, when all is loaded.
- `SCR=` is a file of a ZX screen. A CPC build ignores that line, with a warning, also its
  `WAIT_ANY_KEY`, and the game has no loading screen.
- If the ZX game has a loading screen of 256x192, put another `LOADING_SCREEN` in the overlay, or a
  PNG with the same name.
- A CPC 464 game with SUBs ([Memory](16-MEMORY.md)) cannot have a loading screen.

## Keys and joysticks

The keys are the same as on the ZX: `Q`, `A`, `O`, `P` and space, and `Y` for the pause. The game
starts with the keyboard, and your menu can choose a joystick. The names of the joysticks are
different:

| In the code of the menu | ZX | CPC |
|---|---|---|
| `CTRL_TYPE_KEYBOARD` | yes | yes |
| `CTRL_TYPE_KEMPSTON`, `CTRL_TYPE_SINCLAIR1` | yes | no |
| `CTRL_TYPE_JOY1`, `CTRL_TYPE_JOY2` | no | yes |

A name that the machine does not have does not compile. Put them in a small header, and another one
with the same name in the overlay, as `games/default_jsp` does with `game_src/menu_controllers.h`
and `cpc464/game_src/menu_controllers.h`:

```c
#define MENU_OPTION_2_TYPE	CTRL_TYPE_JOY1
#define MENU_OPTION_3_TYPE	CTRL_TYPE_JOY2
```

The second joystick of the CPC uses the same wires as the keys `6`, `5`, `R`, `T` and `G`: the
machine cannot tell one from the other. In joysticks with two buttons, only the first one is read.

## Sound

The CPC has no beeper: the effects and the music are played by its sound chip, the AY, as
[Sound and music](13-SOUND.md) explains.

## Code for both machines

The C code of your game ([Your own code](12-GAME-FUNCTIONS.md)) compiles for both machines if it
uses only what RAGE1 gives:

| Instead of | Use | From |
|---|---|---|
| `#include <arch/spectrum.h>` | `#include "rage1/platform.h"` (it has `INK_*`, `PAPER_*` and `BRIGHT`) | |
| `zx_border( colour )` | `gfx_set_border( colour )` | `rage1/gfx.h` |
| `in_wait_key()`, `in_wait_nokey()`, `in_pause( ms )` | `input_wait_key()`, `input_wait_nokey()`, `input_pause( ms )` | `rage1/input.h` |
| `in_inkey()` | `input_capture_scancode()`: waits for a key and returns it. Compare it with `INPUT_KEY_0` to `INPUT_KEY_9`, `INPUT_KEY_A` to `INPUT_KEY_Z`, `INPUT_KEY_SPACE` or `INPUT_KEY_ENTER` (the big Return key on the CPC) | `rage1/input.h` |
| `bit_beepfx( ... )` | `audio_sfx_play( SOUND_<EVENT> )` | [Sound](13-SOUND.md) |

- For `input_capture_scancode()`, one of the `.c` files of the game must have this line. On the CPC
  it adds nothing:

  ```c
  #include "rage1/input_capture_scancode.h"
  ```

- If your menu lets the player choose the keys, call `input_wait_nokey()` after each
  `input_capture_scancode()`. Without it, one press can count for several keys.
- On the CPC 6128 `SOUND_<EVENT>` is a number, not the address of the sound. Pass it to
  `audio_sfx_play()` and do nothing else with it.
- Don't use numbers with decimals (`float`), nor `malloc()`, nor the routines of the CPC firmware:
  the game uses the memory of the firmware.

Where the code must be different, ask for the machine:

```c
#include "features.h"
#include "rage1/gfx.h"

void my_colours( void ) {
#ifdef BUILD_FEATURE_PLATFORM_CPC464
    gfx_set_border( INK_BLACK );
#else
    gfx_set_border( INK_BLUE );
#endif
}
```

The names are `BUILD_FEATURE_PLATFORM_ZX48`, `BUILD_FEATURE_PLATFORM_ZX128`,
`BUILD_FEATURE_PLATFORM_CPC464` and `BUILD_FEATURE_PLATFORM_CPC6128`. There is also one for the mode
of the game, as `BUILD_FEATURE_CPC_MODE_1_MONO` or `BUILD_FEATURE_CPC_MODE_1`.

## What there is not on the CPC

| On the ZX | On the CPC |
|---|---|
| each cell has its own ink and paper | 2, 4 or 16 colours for the whole screen |
| `FLASH` | nothing flashes. Change an ink with `CPC_SET_INK` |
| `GFX_BACKEND SP1` | JSP only |
| `COLOR` with `RUNTIME_MONO=1` ([Colour](14-COLOUR.md)) | it does nothing: change the inks |
| `LOADING_SCREEN SCR=` | `PNG=` only |
| the beeper | the AY chip |
| Kempston and Sinclair joysticks | the two joysticks of the CPC |
| `BIN_TARGET` with `tap`, `nex`, `p3dsk`, `vtdsk` | `cdt` and `dsk` |

## CPC 464 or CPC 6128?

| | `cpc464` | `cpc6128` |
|---|---|---|
| Runs on | CPC 464, 664 and 6128 | CPC 6128 only |
| Memory | 64K | 128K, in banks |
| Which ZX build it is like | `zx48` | `zx128` |
| Datasets | the game has only one, always in memory | in the banks, brought in when they are needed |
| Codesets | the code goes in the program | in the banks. Their functions must not draw |
| Music and effects | in the program | in a bank |
| `SHARED_BTILE_CELLS` | ignored, as in `zx48` | yes |
| A function `USER_CELLS_LOADED` ([Colour](14-COLOUR.md)) | an error, as in `zx48` | yes |
| SUBs | yes, without `COMPRESS`, and they load where they run | yes |
| Without `BIN_TARGET` you get | a tape, `cdt` | a disc, `dsk` |

[Memory](16-MEMORY.md) explains the words of this table. In short: if the game fits in `cpc464`,
that build runs on all the CPCs. If it is a 128K game on the ZX, `cpc6128` is the one for it.

`games/minimal_jsp` and `games/default_jsp` have the two overlays.

## Starting the game on a CPC

- **From a disc:** `RUN"GAME`
- **From a tape:** `RUN"`, then PLAY on the tape and any key. On a CPC 664 or 6128, type `|TAPE`
  first.

`make run` does it for you in an emulator: see [Building, running and debugging](18-BUILDING.md). A
tape loads as slowly as in 1985, about 5 seconds for each K.

If you copy the files to another disc, copy all of them. Besides `GAME`, a CPC 6128 game has a file
for each bank (`GAME.B4`...). A game with a loading screen has `SCREEN` and `MAIN`, and one with
SUBs has `MAIN` and `SUB0.BIN`, `SUB1.BIN`...

## Common mistakes

| What you see | Why | What to do |
|---|---|---|
| `the CPC sprite engine is JSP, not SP1: remove the SP1 setting ...` | the shared game config says `GFX_BACKEND SP1` | write `GFX_BACKEND JSP` in the overlay |
| `game '...' does not declare an overlay for platform 'cpc464'` | there is no `cpc464/game_data/` directory in the game | make it, even if it is empty |
| `the game declares PLATFORM cpc464, not a ZX platform` | you build for the ZX a game whose own `PLATFORM` is a CPC | say a ZX machine in the shared game config, and use overlays for the CPC |
| `'nex' is not a target of platform cpc464, whose targets are: cdt, dsk` | the `BIN_TARGET` of the ZX is used for the CPC | write another `BIN_TARGET` in the overlay |
| `LEFT must be 0..8` | the game does not fit so far to the right | see the limits of [`CPC_SCREEN_POSITION`](#cpc_screen_position-where-the-game-is-on-the-screen) |
| `RIGHT=30 does not fit on the CPC screen: ... RIGHT must be 0..19` | mode 0 has 20 columns | give the game other areas and another map for that mode |
| `CPC_MODE 0 needs 16 colours, CPC_PALETTE gives 4` | the palette is of another mode | write 16 numbers |
| `CPC_PALETTE must be 4 CPC firmware colours 0..26 ...` | a name, `AUTO`, or a number of colours that is not 4 or 16 | write numbers. For the automatic palette, remove the line |
| `CPC_MODE 2 takes its 2 colours from DEFAULT_BG_ATTR ...` | mode 2 has no `CPC_PALETTE` | remove it |
| `CPC_MODE 0 draws CPC art only, and it has none: give it CPC_PNG_DATA` | mode 0 cannot draw ZX art | draw it, or use mode `1` |
| `colour ff00ff (firmware colour 8) is not in the palette ...` | the PNG has a colour that the game does not | change the PNG or the `CPC_PALETTE`. In a sprite, see if `MASKCOLOR` is missing |
| `CPC_PNG_DATA gives 16x8 pixels, it needs 8x8 (COLS*8 x ROWS*8*FRAMES)` | the piece of the image is not the size of the BTile | correct `WIDTH` and `HEIGHT`, or `COLS` and `ROWS` |
| `it needs CPC_MODE 1_MONO, and the game is in CPC_MODE 1` | `CPC_FAST_SPRITES 1` in another mode | remove it, or use `1_MONO` |
| `it needs CPC_MODE 1_MONO and a CPC_PALETTE` | the same, with `CPC_SPRITE_SECOND_PEN` | remove it, or add what is missing |
| `PEN=5, but CPC_MODE 1_MONO has pens 0..3 (and BORDER)` | a `CPC_SET_INK` with a pen that the mode does not have | use a pen of the mode |
| The game is dark | ZX colours without `BRIGHT` are dark on the CPC | map them with `CPC_COLOR_MAP` |
| Two things that had different colours are the same on the CPC | their colours go to the same pen | map one of them to the colour of another pen |
| The hero has holes, and you see the background in them | pen 0 is transparent in the `_IMASK` modes | draw those pixels in the colour of another pen, or use the mode without `_IMASK` |
| The game is at the left of the screen | there is no `CPC_SCREEN_POSITION` | `CPC_SCREEN_POSITION LEFT=4` |
| A text is not there, or has gaps | `CPC_ROM_FONT 0`, and the characters are not in `CUSTOM_CHARSET` | add them, or remove the line |

## See also

- Demo games: `games/minimal_jsp` and `games/default_jsp` (a ZX game with overlays for the two
  CPCs), `games/minimal_jsp_cpc_mode1`, `games/minimal_jsp_cpc_mode2`, `games/minimal_jsp_cpc_mode0`
  and `games/minimal_jsp_cpc_mode0_imask` (one mode each), `games/palette_cpc` and
  `games/palette_mono_cpc` (palettes and `CPC_SET_INK`), `games/loadscreen_cpc` (loading screen).
- [The game configuration](04-GAME-CONFIG.md), [Colour](14-COLOUR.md), [Memory](16-MEMORY.md) and
  [Building, running and debugging](18-BUILDING.md).
- [CPC-MEMORY-MAP.md](../design/CPC-MEMORY-MAP.md): the memory of the two machines, in detail.
- [CPC-LOADERS.md](../design/CPC-LOADERS.md): how a game is loaded from disc and tape.
