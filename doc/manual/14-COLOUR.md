# Colour

[Manual](README.md) · previous: [Sound and music](13-SOUND.md) · next: [Drawing the map with MAPGEN](15-MAPGEN.md)

This chapter explains how a ZX Spectrum shows colours, where the colour of each thing in a game comes
from, how to make a game of one colour, and how to let the player choose the colours in the menu. The
colours of the Amstrad CPC work in another way: here is only what a game for both machines needs, and
the rest is in [The CPC](17-CPC.md).

- [In short](#in-short)
- [How the ZX shows colours](#how-the-zx-shows-colours)
- [How the CPC shows colours](#how-the-cpc-shows-colours)
- [Where each colour comes from](#where-each-colour-comes-from)
- [Many colours or one: `COLOR`](#many-colours-or-one-color)
- [Both in the same game: `RUNTIME_MONO`](#both-in-the-same-game-runtime_mono)
- [Colour themes](#colour-themes)
- [Changing the graphics of a screen](#changing-the-graphics-of-a-screen)
- [Things to beware of](#things-to-beware-of)
- [What it costs](#what-it-costs)
- [Common mistakes](#common-mistakes)
- [See also](#see-also)

## In short

| You want | Write |
|---|---|
| scenery with the colours of its graphics | nothing: it is what a game has |
| all the scenery in one colour, and more free memory | `COLOR MODE=MONO GAMEAREA_ATTR=INK_WHITE\|PAPER_BLACK` in `GAME_CONFIG` |
| that the player chooses between the two | `COLOR MODE=FULL RUNTIME_MONO=1`, and a line of C in the menu |
| another colour for an enemy | `COLOR=INK_RED` in its `ENEMY` line |
| other colours for the empty cells and the titles | `DEFAULT_BG_ATTR` in `GAME_CONFIG` |

## How the ZX shows colours

The screen is a grid of 32x24 *cells* of 8x8 pixels. Each cell has an *attribute*, with:

- the **ink**: the colour of the pixels that are drawn;
- the **paper**: the colour of the others;
- **bright**: if on, the ink and the paper are shown in their bright versions. It is one for the two;
- **flash**: if on, the ink and the paper change places all the time.

There are 8 colours: black, blue, red, magenta, green, cyan, yellow and white. In the `.gdata` files
an attribute is written with `|` between its parts:

```
	INK_YELLOW | PAPER_BLUE | BRIGHT
```

So **a cell never has more than two colours**. That is the rule that decides how the graphics of a
ZX game are drawn: put the change from one colour to another at the border of a cell.

It also decides what happens when something moves. A sprite goes pixel by pixel, but colours only go
cell by cell, so a sprite gives its ink to all the cells that it touches, with what is behind it too.
This is the *colour clash*, and all ZX games have it:

![Two enemies side by side. A part of the red one is cyan, up to the border of the cell](img/14-colour-clash.png)

The grey lines are the borders of the cells. The left edge of the red ghost is in a cell that has
taken the ink of the cyan ghost, so it is cyan. To have less of it:

- draw the sprites over an empty background, or over scenery of their same colour;
- use one paper for all the game, usually black: a sprite does not change the paper;
- or make a [game of one colour](#many-colours-or-one-color), where only the sprites have their own.

## How the CPC shows colours

The CPC has no attributes. Each pixel has a *pen*, a number, and the *palette* says the *ink* of each
pen: one of 27 colours. There are 2, 4 or 16 pens, by the video mode, and a change of the ink of a pen
changes at once all that is drawn with it. When a game with ZX graphics is built for the CPC, the ink
and the paper of each cell become pens, so that the colours are as near as possible. In the modes of
two colours, all the scenery has those of `DEFAULT_BG_ATTR`. [The CPC](17-CPC.md) explains the modes,
the palettes, and how to have graphics of its own for the CPC.

## Where each colour comes from

![A screen of the game default, in many colours](img/zx-default-exit.png)

On the ZX:

| What | Its colour is in | Chapter |
|---|---|---|
| Scenery, items, crumbs, the lives | the `ATTR` lines of the BTile, one attribute for each cell, or the colours of its PNG image | [BTiles](05-BTILES.md) |
| Empty cells, and the place of a BTile that has been taken away | `DEFAULT_BG_ATTR` | [The game configuration](04-GAME-CONFIG.md) |
| Enemies | `COLOR=INK_...` in the `ENEMY` line. It is needed | [Enemies](09-ENEMIES.md) |
| The hero | `COLOR INK_...` in the `HERO`. Without it, the hero has the colours of the cells where it is | [The hero](08-HERO.md) |
| The bullets | `COLOR=INK_...` in the `BULLET` line. Without it, as the hero | [The hero](08-HERO.md) |
| The titles of the screens | `DEFAULT_BG_ATTR` | [The game configuration](04-GAME-CONFIG.md) |
| The text that your code prints | the attribute that you print it with | [Your own code](12-GAME-FUNCTIONS.md) |
| The messages of `debug_out()` | always white on black | [Building](18-BUILDING.md) |
| The border of the screen | black | |

**A sprite only has an ink.** Its `COLOR` is one of the 8 `INK_` colours, without `BRIGHT` or paper.
The paper, the bright and the flash are those of each cell where the sprite is. So the same enemy is
brighter when it goes over a bright BTile.

**A sprite without `COLOR`** shows how this works. This is the hero of the same game, that has none:

![The hero, with the head and the body cyan and the legs white](img/14-hero-no-color.png)

The head and the bullet are over empty cells, so they are cyan, the ink of `DEFAULT_BG_ATTR` there. The
legs are over a piece of the background, a BTile with white dots, so they are white. With
`COLOR INK_WHITE` the hero would be white in all the places.

## Many colours or one: `COLOR`

`COLOR`, in `GAME_CONFIG`, says if each cell of the scenery has its own attribute, or if there is one
for all.

```
	COLOR	MODE=MONO GAMEAREA_ATTR=INK_WHITE|PAPER_BLACK
```

| Argument | Needed? | What it is |
|---|---|---|
| `MODE` | yes | `FULL`: each cell has its own attribute. `MONO`: all have the same |
| `GAMEAREA_ATTR` | with `MODE=MONO` | the attribute for all. **Without spaces**: `INK_WHITE\|PAPER_BLACK` |
| `RUNTIME_MONO` | no | only with `MODE=FULL`: `1` lets the game change from one look to the other while it runs, as [the next section](#both-in-the-same-game-runtime_mono) explains. `0` is the same as not having it |

Without a `COLOR` line, a game is `MODE=FULL`.

`GAMEAREA_ATTR` takes the same words as `DEFAULT_BG_ATTR`, also those that begin with `FG_` and
`BG_`: `GAMEAREA_ATTR=FG_WHITE|BG_BLACK`. They are in
[The game configuration](04-GAME-CONFIG.md).

This is the screen of above in `games/monochrome`, that is `games/default` with that line:

![The same screen in one colour: the scenery is white on black, and the enemies have their colours](img/zx-monochrome-exit.png)

| | `MODE=FULL` | `MODE=MONO` |
|---|---|---|
| Scenery, items, the lives | each cell in its own colours | all in `GAMEAREA_ATTR` |
| Enemies, and the hero if it has `COLOR` | in their ink | the same |
| Empty cells and titles | `DEFAULT_BG_ATTR` | the same: in the picture the title is cyan |
| Memory | one byte for the attribute of each cell of each BTile | none |

Notes on `MODE=MONO`:

- The `ATTR` lines of the BTiles must be there all the same, but they are not stored. A PNG image is
  read as always, and its colours are not used.
- **Drawings that were seen only by their colour disappear.** In the picture, look at the exit sign
  and at the box that says "HOLA! MUNDO": what was a paper of another colour is now black or white.
  Draw the graphics for one colour.
- Use a `DEFAULT_BG_ATTR` with the same paper as `GAMEAREA_ATTR`, or the empty cells will have another
  background.

### Changing the one colour during the game

In a `MODE=MONO` game the attribute is in a variable, `game_state.default_mono_attr`, and your code can
change it. The engine puts `GAMEAREA_ATTR` in it when each game starts, so write it after that, in the
function of `GAME_FUNCTION TYPE=USER_GAME_INIT`:

```c
void my_user_game_init( void ) {
    game_state.default_mono_attr = INK_GREEN | PAPER_BLACK;
    hero_update_lives_display();	// the lives are already drawn: draw them again
}
```

The inventory is the exception: in a `MODE=MONO` game it is always in `GAMEAREA_ATTR`.

## Both in the same game: `RUNTIME_MONO`

`MODE` is fixed when the game is built. `RUNTIME_MONO=1` is for a game that wants the two looks, for
example to let the player choose one in the menu:

```
	COLOR	MODE=FULL RUNTIME_MONO=1
```

| Setting | Attributes of the BTiles | The scenery on the screen |
|---|---|---|
| `MODE=MONO GAMEAREA_ATTR=...` | not stored: less memory | all in one attribute |
| `MODE=FULL` | stored | each cell in its own |
| `MODE=FULL RUNTIME_MONO=1` | stored | the one or the other, as the game says |

The game says it with the variable `game_state.default_mono_attr`:

```c
#include "rage1/platform.h"
#include "rage1/game_state.h"

game_state.default_mono_attr = INK_GREEN | PAPER_BLACK;	// all the scenery in green
game_state.default_mono_attr = 0;				// each cell in its own colours
```

These are the two looks of `games/colour_themes`, on the ZX:

![All the scenery white on black](img/14-theme-classic.png)
![Each cell in its own colours](img/14-theme-colour.png)

**At the start** the variable is 0, so a game that does not write it looks as without `RUNTIME_MONO`.
The engine never changes it, so it stays from one game to the next.

**When it is seen.** The variable is read when something is drawn. If the game writes it in the menu,
the first screen has it already. To change it in the middle of a game, draw again after it:

```c
#include "rage1/hero.h"
#include "rage1/inventory.h"
#include "rage1/map.h"

game_state.default_mono_attr = attr;
map_draw_screen( game_state.current_screen_ptr );
hero_update_lives_display();	// if the game has a LIVES_AREA
inventory_show();		// if the game has an inventory
```

If the screen has a `BACKGROUND` with a `PROBABILITY`, its tiles are put by chance each time that it is
drawn, so the pattern changes too, as when the hero leaves the screen and comes back.

**What takes the attribute, and what does not:**

| Takes it | Does not |
|---|---|
| obstacles, decorations, harmful BTiles, backgrounds, with animation or without | the empty cells: `DEFAULT_BG_ATTR` |
| items and crumbs, on the map | the place where a BTile was, when it has been taken out: `DEFAULT_BG_ATTR` |
| the inventory and the lives, in their areas | the text: the attribute that it is printed with |
| what your code draws with `btile_draw()` | what your code draws in another way |

**The sprites.** One with `COLOR`, as all the enemies, keeps its ink; its paper is that of the cells
where it is. The hero and the bullets without `COLOR` take the whole attribute of those cells: over the
scenery they follow the variable, and over the empty cells they have `DEFAULT_BG_ATTR`. That is why the
hero is cyan in the two pictures.

**Black on black.** `INK_BLACK | PAPER_BLACK` is the value 0, that means "each cell its own", so it
cannot be the one for all. `INK_BLACK | PAPER_BLACK | BRIGHT` looks the same and is not 0.

**To draw one thing always in its own colours**, for example a panel, put the variable to 0 for a
moment:

```c
uint8_t attr = game_state.default_mono_attr;

game_state.default_mono_attr = 0;
btile_draw( row, col, btile, TT_DECORATION, &panel_area );
game_state.default_mono_attr = attr;
```

It takes 6 to 14 bytes more of the program than a game that is only `MODE=FULL`. With `MODE=MONO` it is
an error. On the CPC it is accepted and does nothing: there are no attributes there, and the colours
change with [the inks](#the-themes-on-the-cpc-the-inks).

## Colour themes

A *colour theme* is a set of colours that the player chooses, usually with a line in the menu:

![The menu of colour_themes, with the line "C: Theme - Classic"](img/14-theme-menu.png)

RAGE1 has no list of themes and no menu for them. It has the tools, and your code chooses with them:

| Tool | Machines | What it does |
|---|---|---|
| `RUNTIME_MONO`, of the section above | ZX 48 and 128 | one attribute for all the scenery, or each cell its own |
| [The inks](#the-themes-on-the-cpc-the-inks) | CPC 464 and 6128 | gives other colours to the pens |
| [A function that changes the graphics](#changing-the-graphics-of-a-screen) | ZX 128 and CPC 6128 | changes the pixels of a screen before it is drawn |

`games/colour_themes` is a small game with all three, for both machines. The pieces of code that follow
come from it. To build it:

```
make build-colour_themes                # ZX 48:     Classic, Colour
make build-colour_themes-cpc6128        # CPC 6128:  Colourful, Film, Dark
```

### The menu

The menu is the function that `GAME_FUNCTION TYPE=MENU` names (see
[Your own code](12-GAME-FUNCTIONS.md)). This one works on both machines, because it does not know what
a theme is: it only counts them, writes their names and calls `set_theme()`.

```c
static gfx_print_ctx_t menu_ctx = GFX_PRINT_CTX_INIT( full_screen, DEFAULT_BG_ATTR );

void my_menu_screen( void ) {
    uint16_t key;

    gfx_clear_rect( &full_screen, DEFAULT_BG_ATTR, ' ', GFX_CLEAR_TILE | GFX_CLEAR_COLOUR );
    // print control codes: 0x16, row, column
    gfx_print_string( &menu_ctx, "\x16\x08\x09" "COLOUR THEMES" );
    gfx_print_string( &menu_ctx, "\x16\x0b\x07" "1: Play" );
    do {
        // at each start of the menu too: the colours may have changed in the game
        set_theme();
        gfx_print_string( &menu_ctx, "\x16\x0c\x07" "C: Theme - " );
        gfx_print_string( &menu_ctx, theme_names[ theme ] );
        gfx_update();
        input_wait_nokey();
        key = input_capture_scancode();
        if ( key == INPUT_KEY_C && ++theme == num_themes )
            theme = 0;
    } while ( key != INPUT_KEY_1 );
    game_state.controller.type = CTRL_TYPE_KEYBOARD;
    gfx_clear_rect( &full_screen, DEFAULT_BG_ATTR, ' ', GFX_CLEAR_TILE | GFX_CLEAR_COLOUR );
}
```

- `theme` is a global variable of the game, 0 when the program starts. The engine does not know it, so
  the choice stays from one game to the next.
- `input_wait_nokey()` waits until the key is released. Without it, one press of C would go through
  several themes.
- On the ZX, one file of `game_src` has to include `rage1/input_capture_scancode.h`. The list of the
  includes is in `games/colour_themes/game_src/menu.c`.

The file `themes.h` has what the menu needs:

```c
#include <stdint.h>

extern uint8_t theme;			// the one chosen, from 0
extern const uint8_t num_themes;
extern char * const theme_names[];	// all with the same length

// sets the colours of the theme
void set_theme( void );
```

The names must have the same length, with spaces at the end, for a short one to cover a long one.

### The themes on the ZX

With `COLOR MODE=FULL RUNTIME_MONO=1`, a theme is one value. This is `game_src/themes.c`:

```c
#include "rage1/platform.h"
#include "rage1/game_state.h"

#include "themes.h"

uint8_t theme;
const uint8_t num_themes = 2;
char * const theme_names[] = { "Classic", "Colour " };

void set_theme( void ) {
    // one attribute for all, or 0: each cell has its own
    game_state.default_mono_attr = theme ? 0 : ( INK_WHITE | PAPER_BLACK );
}
```

There can be as many themes of one colour as you like. Put their attributes in a table:

```c
static const uint8_t theme_attrs[] = {
    0,				// Colour
    INK_WHITE | PAPER_BLACK,	// Classic
    INK_GREEN | PAPER_BLACK,	// Green screen
};

game_state.default_mono_attr = theme_attrs[ theme ];
```

But only one with many colours: that of the `ATTR` lines, or the images, of the BTiles.

### The themes on the CPC: the inks

On the CPC a theme is the inks of the pens. When the ink of a pen changes, all that is drawn with it
changes at once, with nothing to draw again. It works on the CPC 464 and the 6128.

![The theme Colourful on the CPC](img/cpc-theme-classic.png)

```c
// the inks of pens 0 to 3, by their gate array numbers
static const uint8_t theme_inks[][ 4 ] = {
    { 0x14, 0x0B, 0x13, 0x0C },	// Colourful: black, bright white, bright cyan, bright red
    { 0x14, 0x0B, 0x1B, 0x06 },	// Film: black, bright white, pastel cyan, cyan
};

// of the engine, in no header
extern void cpct_setPALColour( uint8_t pen, uint8_t hw_ink ) __z88dk_callee;

void set_theme( void ) {
    uint8_t pen;
    for ( pen = 0; pen < 4; pen++ )
        cpct_setPALColour( pen, theme_inks[ theme ][ pen ] );
}
```

Each theme has as many inks as pens has the `CPC_MODE`: 2, 4 or 16. Pen 16 is the border.

`cpct_setPALColour()` wants the numbers that the *gate array*, the chip that makes the picture, gives
to the colours. They are not the *firmware* numbers, that `CPC_PALETTE` has:

| Firmware | Gate array | Colour | | Firmware | Gate array | Colour |
|---|---|---|---|---|---|---|
| 0 | `0x14` | black | | 14 | `0x1F` | pastel blue |
| 1 | `0x04` | blue | | 15 | `0x0E` | orange |
| 2 | `0x15` | bright blue | | 16 | `0x07` | pink |
| 3 | `0x1C` | red | | 17 | `0x0F` | pastel magenta |
| 4 | `0x18` | magenta | | 18 | `0x12` | bright green |
| 5 | `0x1D` | mauve | | 19 | `0x02` | sea green |
| 6 | `0x0C` | bright red | | 20 | `0x13` | bright cyan |
| 7 | `0x05` | purple | | 21 | `0x1A` | lime |
| 8 | `0x0D` | bright magenta | | 22 | `0x19` | pastel green |
| 9 | `0x16` | green | | 23 | `0x1B` | pastel cyan |
| 10 | `0x06` | cyan | | 24 | `0x0A` | bright yellow |
| 11 | `0x17` | sky blue | | 25 | `0x03` | pastel yellow |
| 12 | `0x1E` | yellow | | 26 | `0x0B` | bright white |
| 13 | `0x00` | white | | | | |

**Everything drawn in a pen changes**, also the sprites, the text and the panel. If two things must be
apart in a theme, draw them in different pens. If they cannot be, the graphics have to change: see
[the next section](#changing-the-graphics-of-a-screen).

**With the rule action `CPC_SET_INK`** (see [Rules](11-RULES.md)), if the game has it:

- When a game ends, the engine puts the inks of `CPC_PALETTE` again. The menu above calls `set_theme()`
  when it starts, and that is enough for the menu and the next game. If the functions `GAME_END` and
  `GAME_OVER` must be in the colours of the theme too, call `set_theme()` at their start.
- The colours of the rule are the same in all the themes. If they must depend on the theme, use a rule
  with `CALL_CUSTOM_FUNCTION`, and put there the inks from a table of the theme.

A game without `CPC_SET_INK` keeps the inks that it set until it sets others.

### One game for both machines

Each machine has its own `themes.c`, and all the rest is the same:

```
colour_themes/
    game_data/game_config/Game.gdata              COLOR MODE=FULL RUNTIME_MONO=1
    game_src/menu.c                               the menu
    game_src/themes.h
    game_src/themes.c                             the themes of the ZX
    cpc6128/game_src/themes.c                     the themes of the CPC, in place of the other
    cpc6128/game_data/patches/game_config/cpc6128.gdata    the settings of the CPC
```

For the CPC 464 it would be `cpc464/game_src/themes.c`, only with the inks, and an overlay
`cpc464/game_data/`. The line `COLOR MODE=FULL RUNTIME_MONO=1` can stay for all the machines.

## Changing the graphics of a screen

This section is for a theme that the inks alone cannot make, on the CPC 6128, or for a change in the
drawings on the ZX 128. You need to write some C. Most games do not need it.

![The theme Dark: what was red is blue, but for the picture and the lives](img/cpc-theme-dark.png)

In this theme what was in the red pen goes to the pen of the walls, but the picture stays red. Both
have the same pen, so it is not a change of inks: a function of the game changes the pixels.

### The function

With `SCREEN_STORE CELLMAP` (see [Memory](16-MEMORY.md)), each time that a screen is going to be drawn
its cells are copied from a bank to low memory. A function of yours can change that copy before it is
drawn. The next time, the cells are as in the graphics again.

```
	SCREEN_STORE	CELLMAP
	GAME_FUNCTION	TYPE=USER_CELLS_LOADED NAME=my_cells_loaded
```

It can only be used on `zx128` and `cpc6128`, so in a game for more machines put the two lines in their
patches. It cannot be in a `CODESET`.

The function takes and returns nothing. It has these three, from `rage1/cell_map.h`, that can only be
called from it:

| Function | What it gives |
|---|---|
| `uint8_t *cell_map_loaded_cells( void )` | the first cell. The others come after it, `CELL_MAP_CELL_SIZE` bytes each |
| `uint16_t cell_map_num_loaded_cells( void )` | how many there are, 0 to 256. It does not fit in a `uint8_t` |
| `uint8_t *cell_map_loaded_cell_at( uint8_t row, uint8_t col )` | the cell that is drawn at that place of the game area, or 0 if there is none. Row and column count from the corner of the area: subtract `GAME_AREA_TOP` and `GAME_AREA_LEFT` from those of the `.gdata` files |

`game_state.current_screen` is already the screen that is going to be drawn.

This one takes pen 3 out of all the screen in `CPC_MODE 1`. What was in pen 3 goes to pen 2:

```c
#include "features.h"

#include "rage1/cell_map.h"
#include "rage1/game_state.h"

#include "game_data.h"

#include "themes.h"

#define THEME_DARK	2

void my_cells_loaded( void ) {
    uint8_t *cell = cell_map_loaded_cells();
    uint16_t i = cell_map_num_loaded_cells() * CELL_MAP_CELL_SIZE;

    if ( theme != THEME_DARK )
        return;
    for ( ; i; i--, cell++ )
        *cell &= ~( *cell << 4 );
}
```

What a cell is made of:

| | Bytes of a cell | Each byte |
|---|---|---|
| ZX 128 | 8 | 8 pixels, a bit each |
| CPC, `CPC_MODE 1_MONO` and `2` | 8 | 8 pixels, a bit each |
| CPC, `CPC_MODE 1` and `1_IMASK` | 16 | 4 pixels of 4 pens: the low bit of their pens in the high half, and the high bit in the low half |
| CPC, `CPC_MODE 0` and `0_IMASK` | 32 | 2 pixels of 16 pens |

**On the ZX a cell has no colour**: the attributes are not in it. There the function can only change
the drawing, for example to invert it. In `CPC_MODE 0` there are 16 pens, and it is easier to give each
thing its own and change only the inks. The expressions for the other changes of pens in `CPC_MODE 1`
are in [COLOUR-THEMES.md](../design/COLOUR-THEMES.md#what-a-cell-is-made-of).

### What the function does not see

Only the plain obstacles, those that never change, are in these cells. The decorations, the harmful and
the animated BTiles, the obstacles with a state (`CAN_CHANGE_STATE=1`), the background, the items, the
crumbs, the lives and the sprites are not. In the picture above the door has changed, because the
function of the game changes its BTile too; the lives have not, and are red.

Two more things to know:

- **Equal cells are there once.** If a sign must keep its colours and has a cell that is also in a
  wall, the two change or stay together. Draw that cell of the sign a little different: one pixel is
  enough.
- **Changing a BTile is harder**, as it is not a copy: it stays changed while its dataset is in memory.

[COLOUR-THEMES.md](../design/COLOUR-THEMES.md) explains how to leave something out, how to change the
BTiles, and the limits of each thing. `cpc6128/game_src/themes.c`, in `games/colour_themes`, does both.

## Things to beware of

- **Hidden drawings appear.** With one attribute, a drawing in the ink of its paper, that was invisible
  in its own colours, is seen. And two things that were different only in colour, as a red key and a
  green one, are now the same. Play the whole game in each theme.
- **The empty cells do not follow the theme.** `DEFAULT_BG_ATTR` is fixed. If the themes have different
  papers, the empty cells will be in another one. Use the paper of `DEFAULT_BG_ATTR` in all of them, or
  fill the background with BTiles.
- **The panel.** The lives and the inventory are BTiles, so on the ZX they follow the theme. What your
  code prints or draws once does not change until it is drawn again.
- **Day and night.** A game that changes the colours while it plays must start from those of the theme,
  and go back to them, not to fixed ones. On the ZX, save `default_mono_attr` before the change, and draw
  again. On the CPC, have a table of inks of each theme for the night.
- **In the function `USER_CELLS_LOADED`** do not call `gfx_update()`: the screen is half made, and it
  would be seen. And do not call the three functions of `rage1/cell_map.h` from any other place: they
  would give anything.

## What it costs

| | Bytes of the program |
|---|---|
| `MODE=MONO` | less than `MODE=FULL`: one byte less for each cell of each BTile |
| `RUNTIME_MONO=1`, on the ZX | 6 or 7; 13 or 14 with `SCREEN_STORE CELLMAP` |
| `RUNTIME_MONO=1`, on the CPC | 1 |
| `USER_CELLS_LOADED` | 96 on the ZX 128, 105 on the CPC 6128, and your function |
| inks on the CPC | a table of 2, 4 or 16 bytes for each theme |

If a game that was `MODE=MONO` changes to `MODE=FULL RUNTIME_MONO=1`, it now stores the attributes of
its BTiles, and with `CELLMAP` also one for each cell of the game area of each screen, before packing.
Measure it with `make mem`.

`RUNTIME_MONO` does not make the game slower while it moves. A screen takes up to 7 thousandths of a
second more to be drawn when the hero enters it. The function `USER_CELLS_LOADED` adds what you write in
it: about a tenth of a second for a whole screen, if it is in C and calls another function for each
cell.

## Common mistakes

| What you see | Why | What to do |
|---|---|---|
| a sprite paints what is near it | colour clash: a cell has one ink | see [above](#how-the-zx-shows-colours) |
| `Warning: color #FFFF00 ... detected but ignored` | an image has more than two colours in a cell of 8x8 pixels | use two in each cell |
| the hero changes colour as it walks | it has no `COLOR`, and takes that of each cell | give it one |
| `COLOR: ... missing MODE argument` | `COLOR` without `MODE=` | add it |
| `COLOR: ... MODE must be one of MONO, FULL, not 'GREY'` | another value | write one of the two |
| `COLOR: ... when MODE=MONO, GAMEAREA_ATTR parameter is mandatory` | it is not there | add it |
| `COLOR: ... '\|' is not ARGUMENT=value (there can't be blanks around '=' nor inside a value, ...` | `GAMEAREA_ATTR` was written with spaces | `INK_WHITE\|PAPER_BLACK\|BRIGHT`, without spaces |
| `COLOR: ... RUNTIME_MONO must be 0 or 1, not '2'` | another value | write one of the two |
| `COLOR: ... RUNTIME_MONO=1 is for MODE=FULL: a game with MODE=MONO already draws all with one attribute, game_state.default_mono_attr` | the two together | take `RUNTIME_MONO=1` out and [change the variable](#changing-the-one-colour-during-the-game), or use `MODE=FULL` to have the colours of each cell too |
| `default_mono_attr` is not a member of `game_state` (an error of the C compiler) | the game is `MODE=FULL` without `RUNTIME_MONO=1` | add it |
| the colour written in the menu does not stay, in a `MODE=MONO` game | the engine puts `GAMEAREA_ATTR` again when the game starts | write it in `USER_GAME_INIT` |
| the new colour is only seen in the next screen | what is already drawn does not change alone | draw again: see [above](#both-in-the-same-game-runtime_mono) |
| `GAME_FUNCTION: ... TYPE=USER_CELLS_LOADED needs SCREEN_STORE CELLMAP` | without it there are no cells to change | add the line |
| `GAME_FUNCTION: ... TYPE=USER_CELLS_LOADED can only be used on zx128 and cpc6128: ...` | on the other two the cells are not copied | put the line in the patches of the machines that can have it |
| `GAME_FUNCTION: ... TYPE=USER_CELLS_LOADED can't be in a CODESET, ...` | the functions that it calls cannot be reached from there | take `CODESET=` out |
| `GAME_FUNCTION: TYPE=USER_CELLS_LOADED: no screen has a plain OBSTACLE, so there are no cells to load` | all the BTiles are decorations, or have a state | take the function out |
| `undefined symbol: _cell_map_loaded_cells` | the function is not in a `GAME_FUNCTION TYPE=USER_CELLS_LOADED` line | add it |

## See also

- `games/colour_themes`: themes on the ZX and on the CPC 6128. `games/monochrome`: `MODE=MONO`.
- [The CPC](17-CPC.md): video modes, palettes, and `CPC_COLOR_MAP`.
- [The game configuration](04-GAME-CONFIG.md): `DEFAULT_BG_ATTR`, and the words for the colours.
- [Rules](11-RULES.md): `CPC_SET_INK`, to change a colour with a rule.
- [COLOUR-THEMES.md](../design/COLOUR-THEMES.md): more about themes, and all the measures.
