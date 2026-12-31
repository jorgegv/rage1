# Colour themes: letting the player choose the colours

This guide explains how to make a game whose colours the player chooses, usually with a line
in the menu:

```
1: Play
C: Theme - Classic
```

A theme only changes colours: the map, the rules and the graphics of the game are the
same in all of them. RAGE1 has no list of themes, and no menu for them. It has three tools,
and the game chooses with them:

| Tool | Machines | What it does | Cost |
|---|---|---|---|
| [One attribute for all](#zx-one-attribute-for-all-the-screen): `COLOR MODE=FULL RUNTIME_MONO=1` | ZX 48 and 128 | the game sets one variable, and all the scenery is drawn in one attribute, or each cell in its own | 6 to 14 bytes |
| [The inks](#cpc-the-inks-of-the-pens) | CPC 464 and 6128 | the game gives other colours to the pens, and all that is drawn in them changes at once | a table of the game |
| [Changing the cells](#changing-the-cells-of-a-screen): `GAME_FUNCTION TYPE=USER_CELLS_LOADED` | ZX 128 and CPC 6128, with `SCREEN_STORE CELLMAP` | a function of the game changes the pixels of the scenery before it is drawn, for example from one pen to another | 96 to 105 bytes, and the function |

- [A complete example](#a-complete-example)
- [ZX: one attribute for all the screen](#zx-one-attribute-for-all-the-screen)
- [The line in the menu](#the-line-in-the-menu)
- [CPC: the inks of the pens](#cpc-the-inks-of-the-pens)
- [Changing the cells of a screen](#changing-the-cells-of-a-screen)
- [Leaving something out](#leaving-something-out)
- [What is not in the cell map](#what-is-not-in-the-cell-map)
- [One game for both machines](#one-game-for-both-machines)
- [Things to beware of](#things-to-beware-of)
- [What it costs](#what-it-costs)
- [Error messages](#error-messages)
- [Inside the engine](#inside-the-engine)

## A complete example

`games/colour_themes` is a small game with all that is explained here. It has one room, and
its menu has the two lines above. Walking to the door ends the game, and the menu comes
again, to try another theme.

```
make build-colour_themes                # ZX 48:     Classic, Colour
make build-colour_themes-cpc6128        # CPC 6128:  Colourful, Film, Dark
```

| File | What it has |
|---|---|
| `game_data/game_config/Game.gdata` | the line `COLOR MODE=FULL RUNTIME_MONO=1` |
| `game_src/menu.c` | the menu, the same for the two machines |
| `game_src/themes.h` | what the menu needs to know of the themes |
| `game_src/themes.c` | the themes of the ZX |
| `cpc6128/game_src/themes.c` | the themes of the CPC, in place of the file above |
| `cpc6128/game_data/patches/game_config/cpc6128.gdata` | the settings of the CPC: palette, `SCREEN_STORE CELLMAP` and the function |

The pieces of code of this guide come from there.

## ZX: one attribute for all the screen

On the ZX a game is in one of two modes (`COLOR`, in [Colour](../manual/14-COLOUR.md)). With
`MODE=MONO` all the scenery has one attribute, and the attributes of the BTILEs are not
stored. With `MODE=FULL`, the default, each cell has its own. `RUNTIME_MONO=1` is for a game
that wants both: it stores the attributes, as any `MODE=FULL` game, and can put one in place
of all of them while it runs.

**1. The setting**, in `GAME_CONFIG`:

```
COLOR	MODE=FULL RUNTIME_MONO=1
```

**2. The variable.** The game writes `game_state.default_mono_attr`:

```c
#include "rage1/platform.h"
#include "rage1/game_state.h"

// all in white on black
game_state.default_mono_attr = INK_WHITE | PAPER_BLACK;

// each cell in its own colours
game_state.default_mono_attr = 0;
```

**0 means "each cell its own"**, and it is what the variable has when the program starts: a
game that does not write it looks as without the setting. So the attribute 0 itself,
`INK_BLACK | PAPER_BLACK` without `BRIGHT`, cannot be the one for all. In that one nothing
would be seen; if you need it, `INK_BLACK | PAPER_BLACK | BRIGHT` looks the same.

**3. When it is seen.** The variable is read when something is drawn. Set in the menu, it is
there in the first screen of the game. To change it in the middle of a game, draw again:

```c
#include "rage1/hero.h"
#include "rage1/inventory.h"
#include "rage1/map.h"

game_state.default_mono_attr = attr;
map_draw_screen( game_state.current_screen_ptr );
hero_update_lives_display();	// if the game has a LIVES_AREA
inventory_show();		// if the game has an inventory
```

`map_draw_screen()` draws the whole screen from its data. If the screen has a `BACKGROUND` with a
`PROBABILITY` under 255, its tiles are put by chance each time, so the pattern changes too,
as when the hero leaves the screen and comes back.

The engine never writes the variable in a `MODE=FULL` game, so it keeps its value from one
game to the next, as the player expects.

### What it changes, and what it does not

It is for all the BTILEs, with animation or without, in both `SCREEN_STORE` ways and with
both graphics libraries (SP1 and JSP):

| Takes the one attribute | Does not |
|---|---|
| obstacles, decorations, harmful BTILEs, backgrounds | the empty cells: they have `DEFAULT_BG_ATTR` |
| items and crumbs, on the map | the place where a BTILE was, after `DISABLE_BTILE` or after taking an item: `DEFAULT_BG_ATTR` |
| the inventory and the lives, in their areas | the text, that has the attribute that the game prints it with |
| all that the game draws with `btile_draw()` | what the game draws in another way |

The sprites depend on their `COLOR`. One that has it, as all the enemies do, keeps it: its ink
over the paper of the scenery. The hero and the bullets can be without `COLOR`, and then they take
the attribute of the cells where they are: over the scenery they follow the theme, and over the
empty cells they have `DEFAULT_BG_ATTR`, the same in all the themes.

To draw a BTILE in its own colours whatever the theme, for example a panel, put the variable
to 0 for a moment:

```c
uint8_t attr = game_state.default_mono_attr;

game_state.default_mono_attr = 0;
btile_draw( row, col, btile, TT_DECORATION, &panel_area );
game_state.default_mono_attr = attr;
```

### A theme with more than one colour

The one attribute is all or nothing. A game has two looks this way: its own colours, that are
those of the `ATTR` or `PNG_DATA` lines of its BTILEs, and any number of themes of one colour.
There can be as many of those as you like, at no cost:

```c
static const uint8_t theme_attrs[] = {
    0,				// Colour
    INK_WHITE | PAPER_BLACK,	// Classic
    INK_GREEN | PAPER_BLACK,	// Green screen
};

game_state.default_mono_attr = theme_attrs[ theme ];
```

If a game that was `MODE=MONO` becomes `MODE=FULL RUNTIME_MONO=1` to have a colour theme, it
now stores an attribute for each cell of its BTILEs, and with `CELLMAP` one for each cell of
the game area of each screen, before packing. Measure it with `make mem`.

## The line in the menu

The menu is the function of the game with `GAME_FUNCTION TYPE=MENU`. This one is that of
`games/colour_themes`, without its includes. It works on the ZX and on the CPC:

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

- `theme` is a global variable of the game, 0 when the program starts. Nothing of the engine
  touches it, so the choice stays from one game to the next.
- `set_theme()` puts the colours of `theme`. It is called for each change, and once when the
  menu starts.
- The names have spaces at the end, to have all the same length: a short one covers a long
  one.
- `input_wait_nokey()` waits until the key is released. Without it one press of C would go
  through several themes.
- On the ZX, one file of `game_src` has to include `rage1/input_capture_scancode.h` (see
  `GAME_FUNCTION`, in [Your own code](../manual/12-GAME-FUNCTIONS.md)).

## CPC: the inks of the pens

The CPC has no attributes. The graphics have pens, and each pen has an ink, one of 27
colours, that can be changed at any time: everything drawn in the pen changes at once, with
nothing to draw again. A theme that keeps which things are different from which, and only
changes in what colours, needs nothing else. It costs a table of 2, 4 or 16 bytes for each
theme (as many as pens has the `CPC_MODE`), and works on the CPC 464 too.

```c
// the inks of pens 0 to 3, by their gate array numbers
static const uint8_t theme_inks[][ 4 ] = {
    { 0x14, 0x0B, 0x13, 0x0C },	// Colourful: black, bright white, bright cyan, bright red
    { 0x14, 0x0B, 0x1B, 0x06 },	// Film: black, bright white, pastel cyan, cyan
};

// of the engine (engine/src/cpc/cpct_video.asm), in no header
extern void cpct_setPALColour( uint8_t pen, uint8_t hw_ink ) __z88dk_callee;

void set_theme( void ) {
    uint8_t pen;
    for ( pen = 0; pen < 4; pen++ )
        cpct_setPALColour( pen, theme_inks[ theme ][ pen ] );
}
```

Pen 16 is the border. `cpct_setPALColour()` wants the numbers of the gate array, which are
not the firmware numbers of `CPC_PALETTE`:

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

**Everything in a pen changes**, also the sprites, the text and the panel. If two things
must be apart in a theme, they need different pens. When they have the same one, the inks are
not enough, and the cells have to change: that is the next section.

**With `CPC_SET_INK`.** If some flow rule of the game has a `CPC_SET_INK` action, for a flash or
for the night, two things meet the themes:

- When a game ends the engine puts the inks of `CPC_PALETTE` again, before the function of the
  end of the game and the menu. The menu above calls `set_theme()` when it starts, which
  is enough for the menu and the next game. If the `GAME_END` and `GAME_OVER` functions must be
  in the colours of the theme too, call `set_theme()` at their start.
- The colours of the rule are the same in all the themes. If they must depend on the theme,
  use an action that runs a function of the game (`CALL_CUSTOM_FUNCTION`), and put there the
  inks from a table of the theme.

A game without `CPC_SET_INK` keeps the inks that it set until it sets others.

## Changing the cells of a screen

With `SCREEN_STORE CELLMAP`, on the ZX 128 and the CPC 6128, when a screen is entered its
different cells are unpacked from a bank to low memory, and drawn from there
([SCREEN-STORE.md](SCREEN-STORE.md)). The game can have a function in the middle, that changes
those cells. They are a copy: the next time that a screen is entered they are as in the
graphics again.

**1. The settings**, in `GAME_CONFIG`:

```
SCREEN_STORE	CELLMAP
GAME_FUNCTION	TYPE=USER_CELLS_LOADED NAME=my_cells_loaded
```

**2. The function**, in a file of `game_src`. It takes and returns nothing. It is called each
time that a screen is drawn: when the hero enters it, at the start of a game, and when the
game calls `map_draw_screen()`. It has these functions, in `rage1/cell_map.h`, that can only
be called from it:

| Function | What it gives |
|---|---|
| `uint8_t *cell_map_loaded_cells( void )` | the first cell. The others are after it, `CELL_MAP_CELL_SIZE` bytes each (in `game_data.h`) |
| `uint16_t cell_map_num_loaded_cells( void )` | how many there are, 0 to 256. It does not fit in a `uint8_t` |
| `uint8_t *cell_map_loaded_cell_at( uint8_t row, uint8_t col )` | the cell that is drawn at that row and column of the **game area**, both from 0; or 0 if none is: there is nothing there, or a BTILE that is not in the cell map |

`game_state.current_screen` is already the screen that is going to be drawn, if the function has
to do different things in each one.

This one takes pen 3 out of all the screen, on the CPC in `CPC_MODE 1`: what was in pen 3 is
now in pen 2.

```c
#include "features.h"

#include "rage1/cell_map.h"
#include "rage1/game_state.h"

#include "game_data.h"

#include "themes.h"		// of the game: the variable theme

void my_cells_loaded( void ) {
    uint8_t *cell = cell_map_loaded_cells();
    uint16_t i = cell_map_num_loaded_cells() * CELL_MAP_CELL_SIZE;

    if ( theme != THEME_DARK )
        return;
    for ( ; i; i--, cell++ )
        *cell &= ~( *cell << 4 );
}
```

### What a cell is made of

| | Bytes of a cell | Each byte |
|---|---|---|
| ZX 128 | 8 | 8 pixels, a bit each |
| CPC, `CPC_MODE 1_MONO` and `2` | 8 | 8 pixels, a bit each |
| CPC, `CPC_MODE 1` and `1_IMASK` | 16 | 4 pixels of 4 pens: the low bits of their pens in the high half (7 to 4, from left to right), and the high bits in the low half (3 to 0) |
| CPC, `CPC_MODE 0` and `0_IMASK` | 32 | 2 pixels of 16 pens |

**On the ZX a cell has no colour**: that is in the attributes, which are not in the cells. There
the function can only change the drawing (invert it, make it thinner), and the colours are for
`RUNTIME_MONO`.

**In `CPC_MODE 1`** these expressions change the pens of the 4 pixels of a byte `b`, of
type `uint8_t`:

| Change | Expression | Twice is the same as once |
|---|---|---|
| pen 3 to pen 2 | `b & ~( b << 4 )` | yes |
| pen 3 to pen 1 | `b & ~( b >> 4 )` | yes |
| pen 2 to pen 3 | <code>b &#124; ( b << 4 )</code> | yes |
| pen 1 to pen 3 | <code>b &#124; ( b >> 4 )</code> | yes |
| pen 1 to pen 2 | <code>( b & ( ( b << 4 ) &#124; 0x0F ) ) &#124; ( b >> 4 )</code> | yes |
| pen 2 to pen 1 | <code>( b & ( ( b >> 4 ) &#124; 0xF0 ) ) &#124; ( b << 4 )</code> | yes |
| pen 1 to pen 0 | <code>b & ( ( b << 4 ) &#124; 0x0F )</code> | yes |
| pen 2 to pen 0 | <code>b & ( ( b >> 4 ) &#124; 0xF0 )</code> | yes |
| pens 1 and 2 exchanged | <code>( b << 4 ) &#124; ( b >> 4 )</code> | **no** |

The last column matters for the BTILEs of a dataset, [below](#what-is-not-in-the-cell-map).
In `CPC_MODE 0` there are 16 pens, and it is easier to give each thing its own and change only
the inks.

## Leaving something out

A sign, or a picture, has to keep its colours. The function finds its cells with
`cell_map_loaded_cell_at()`, and does not change them. In `games/colour_themes` a picture of 2x2
cells is at `ROW=8 COL=14` of the screen:

```c
// where the picture is, in rows and columns of the game area from 0
#define PICTURE_ROW	( 8 - GAME_AREA_TOP )
#define PICTURE_COL	( 14 - GAME_AREA_LEFT )

static uint8_t keep[ 256 ];	// the cells that do not change
uint8_t *cell = cell_map_loaded_cells();
uint16_t i, num = cell_map_num_loaded_cells();
uint8_t r, c;

for ( i = 0; i < num; i++ )
    keep[ i ] = 0;
for ( r = 0; r < 2; r++ )
    for ( c = 0; c < 2; c++ )
        keep[ ( cell_map_loaded_cell_at( PICTURE_ROW + r, PICTURE_COL + c ) - cell ) / CELL_MAP_CELL_SIZE ] = 1;
for ( i = 0; i < num; i++, cell += CELL_MAP_CELL_SIZE )
    if ( ! keep[ i ] )
        red_to_pen2( cell );
```

- The rows and columns of a screen's `.gdata` are of the whole screen, those of the function are
  of the game area: subtract `GAME_AREA_TOP` and `GAME_AREA_LEFT`.
- **Cells that are the same are there once.** If the sign has a cell that is also in a wall,
  the one of the wall keeps its colours too. A plain cell, all of one colour, is the one that
  usually shows it. Draw the sign with a cell that is a little different, a pixel is enough.
- If a cell of the rectangle can be empty, or in a BTILE that is not in the cell map,
  `cell_map_loaded_cell_at()` gives 0 there: check it before you use it. In the example the four
  are always there.
- In a game with many screens, look at `game_state.current_screen` first: the picture is only in
  some of them. The screens have numbers from 0. After a build they are in
  `build/generated/game_data.c`, in the order of `screen_dataset_map`, each one with its name
  in a comment. They change if screens are added, so it is better to check them in one place.

## What is not in the cell map

Only the obstacles that never change are in the cell map. The other things are drawn over it,
from their BTILEs, and the function has to change them on its own if the theme needs it:

| What | Where its pixels are |
|---|---|
| Obstacles with a state (`CAN_CHANGE_STATE=1`), decorations, harmful BTILEs, animated BTILEs | in the dataset of the screen, in low memory |
| The background of the screen | in the dataset too, but it is not in the list of BTILEs of the screen: its number is `background_data.btile_num` |
| Items, crumbs and lives | in the program |
| Sprites | in the dataset, or in the program those of the hero and the bullets |

This is the second half of the function of the example. It changes the BTILEs of the
screen that is going to be drawn, all of them, also those that are not active now:

```c
#include "rage1/dataset.h"

struct btile_pos_s *pos = game_state.current_screen_ptr->btile_data.btiles_pos;
struct btile_s *b;
uint16_t n;
uint8_t r;

for ( n = game_state.current_screen_ptr->btile_data.num_btiles; n; n--, pos++ ) {
    b = dataset_get_banked_btile_ptr( pos->btile_id );
    for ( r = 0; r < (uint8_t) ( b->num_rows * b->num_cols ); r++ )
        red_to_pen2( b->tiles[ r ] );
}
```

(In a game with animated BTILEs the cells are in the frames: `b->frames[ f ].tiles[ r ]`, with
`f` from 0 to `b->num_frames - 1`.)

It is not as simple as with the cell map, because this is not a copy made for each screen:

- **What you change stays changed** while that dataset is in memory. The next screen of the same
  dataset finds the BTILEs already changed, and changes them again. So the change must give
  the same when it is done twice: see the table [above](#what-a-cell-is-made-of).
- **A new game starts clean**: the engine loads the first dataset again at its start, so a theme
  chosen in the menu finds the BTILEs as they are in the graphics.
- **The theme can only be chosen in the menu**, not in the middle of a game, if the function
  changes BTILEs. To go to another theme they would have to be loaded again. But the dataset has
  more than graphics: the enemies are there too, with their positions and their sprites, and
  `dataset_activate_force()` in the middle of a screen breaks them. If the function changes only
  the cells of the cell map, there is no such limit: set the new theme and call
  `map_draw_screen( game_state.current_screen_ptr )`. The inks can also change at any time.
- **The cells of a dataset are packed together**: a cell can begin in the middle of another
  ([BTILE-DATA-DEDUPE.md](BTILE-DATA-DEDUPE.md)). To change a cell may change a part of one of
  another BTILE. It does no harm if all of them have the same change, byte by byte and with
  the condition above. But a BTILE of a dataset cannot be left out for sure. If a thing must
  keep its colours, make it an obstacle without state, to have it in the cell map.
- **With `SHARED_BTILE_CELLS`** some of those cells are in a block that is loaded only once,
  when the program starts, and a new game does not load it again. Do not change the
  BTILEs of the datasets in a game with that line. With `CELLMAP` it is seldom worth having
  ([SCREEN-STORE.md](SCREEN-STORE.md#with-the-shared-cells)).

The things that are in the program (items, crumbs, lives) are never loaded again: if the
function changes them, the game has to undo it. It is better to draw them in a pen that is
right in all the themes.

## One game for both machines

The menu of the example does not know what a theme is on each machine. The file `themes.h` has
only this:

```c
extern uint8_t theme;			// the one chosen, from 0
extern const uint8_t num_themes;
extern char * const theme_names[];	// all with the same length

// sets the colours of the theme
void set_theme( void );
```

and each machine has its own `themes.c`: the one in `game_src`, and another with the same name in
`cpc6128/game_src`, that takes its place when the game is built for the CPC 6128. On the CPC 464
there would be one in `cpc464/game_src`, only with the inks.

The line `COLOR MODE=FULL RUNTIME_MONO=1` can stay in the configuration of all the machines. On
the CPC it does nothing: the variable is there, and nothing reads it.

`GAME_FUNCTION TYPE=USER_CELLS_LOADED` must be only in the patches of the machines that can
have it, the ZX 128 and the CPC 6128: on the others it is an error, not to have a
theme that does nothing without a word.

## Things to beware of

- **Black over black.** With one attribute, what a colour was hiding is seen: a drawing in the
  ink of its paper, that was invisible in its own colours, appears in the one of the theme. And
  two things that were only different in colour (a red key and a green one) are now the same.
  Play the whole game in each theme.
- **Day and night.** A game that changes the colours while it plays must start from those of the
  theme, and go back to them, not to fixed ones. On the ZX, with the one attribute, it is to
  save `default_mono_attr` before the change, and to draw again. On the CPC, it is to have a table
  of inks of each theme for the night.
- **The panel.** The lives and the inventory are BTILEs, so on the ZX they follow the one
  attribute. What the panel has besides, that the game prints or draws once, does not
  change until the game draws it again.
- **`DEFAULT_BG_ATTR` is fixed.** If the themes have different papers, the empty cells will be in
  another one. Use the same paper as `DEFAULT_BG_ATTR` in all of them, or fill the
  background with BTILEs.
- **`gfx_update()` in the function of the cells.** Do not call it: the screen is half made, and
  it would be seen.
- **The time of the function** is added to entering a screen: see below.
- **The functions of `rage1/cell_map.h` outside the function of the cells.** The table that
  they read is in the memory of the dataset, and other things use it after. They would give
  anything.

## What it costs

**Bytes of the program**, measured with the test games of RAGE1:

| | ZX 48 | ZX 128 | CPC 6128 |
|---|---|---|---|
| `RUNTIME_MONO=1`, `SCREEN_STORE BTILE` | 6 or 7 | 7 | 1, the variable |
| `RUNTIME_MONO=1`, `SCREEN_STORE CELLMAP` | 13 | 13 or 14 | the same |
| `USER_CELLS_LOADED`, with the three functions of `rage1/cell_map.h` | | 96 | 105 |

To that, add what the game writes: the function that changes the cells, and the table of inks.
A game without these settings takes the same bytes as before they existed.

**Time.** To draw a screen of 256 cells, all of them with something, on the ZX:

| | Without the setting | `RUNTIME_MONO=1`, each cell its own | `RUNTIME_MONO=1`, one attribute |
|---|---|---|---|
| ZX 48, SP1, `BTILE` | 189 ms | 192 ms | 181 ms |
| ZX 48, JSP, `BTILE` | 191 ms | 193 ms | 183 ms |
| ZX 48, SP1, `CELLMAP` | 171 ms | 175 ms | 174 ms |
| ZX 48, JSP, `CELLMAP` | 167 ms | 174 ms | 169 ms |
| ZX 128, SP1, `BTILE` | 161 ms | 163 ms | 154 ms |
| ZX 128, JSP, `BTILE` | 165 ms | 167 ms | 158 ms |
| ZX 128, SP1, `CELLMAP` | 238 ms | 242 ms | 240 ms |
| ZX 128, JSP, `CELLMAP` | 239 ms | 241 ms | 239 ms |

So a screen takes 2 to 7 ms more, a third of a frame at the most, and only when it is
entered. The game moves at the same speed.

**The function that changes the cells** takes what you write in it. The one of the example, in
C, that goes through the cells one by one calling another function for each, takes 104 ms on the
CPC 6128 for 166 cells of `CPC_MODE 1` (the fullest screen of Cesare), and 95 ms on the ZX 128 for
256 cells of 8 bytes. That is added to the time that a screen takes to be drawn, about 390 ms on
average in Cesare for the CPC 6128 in 4 colours. If it is too much, take the call out of the loop
(the first function above has none), or write the loop in assembler. What the engine adds to call
the function is less than 0.1 ms.

## Error messages

They come from datagen, and stop the build.

| Message | Why, and what to do |
|---|---|
| `COLOR: RUNTIME_MONO must be 0 or 1` | the value is another one. 0 is as not having it |
| `COLOR: RUNTIME_MONO=1 is for MODE=FULL: a game with MODE=MONO already draws all with one attribute, game_state.default_mono_attr` | a `MODE=MONO` game can already change its attribute with the same variable: take `RUNTIME_MONO=1` out. There the engine puts `GAMEAREA_ATTR` in it at the start of each game, so write it in the function `USER_GAME_INIT`, and there call `hero_update_lives_display()` too, as the lives are already drawn. To have the colours of each cell too, use `MODE=FULL` |
| `GAME_FUNCTION: TYPE=USER_CELLS_LOADED needs SCREEN_STORE CELLMAP` | with `SCREEN_STORE BTILE` there are no cells to load. Add the line, or take the function out |
| `GAME_FUNCTION: TYPE=USER_CELLS_LOADED can only be used on zx128 and cpc6128: on zx48 and cpc464 the cells are drawn from the program, with no copy to change` | put the line of the function in the patches of the machines that can have it |
| `GAME_FUNCTION: TYPE=USER_CELLS_LOADED can't be in a CODESET, where it could not call the functions of rage1/cell_map.h: remove CODESET=N` | take `CODESET` out of the line: the function goes in the program |
| `GAME_FUNCTION: TYPE=USER_CELLS_LOADED: no screen has a plain OBSTACLE, so there are no cells to load` | all the BTILEs of the game are decorations, or have a state. Take the function out |

The functions of `rage1/cell_map.h` are in the program only with the line `GAME_FUNCTION
TYPE=USER_CELLS_LOADED`. If the game calls one without it, the compiler gives the warning
`function 'cell_map_loaded_cells' implicit declaration` and the linker stops with `undefined
symbol: _cell_map_loaded_cells`.

## Inside the engine

For whoever works on the engine.

- `RUNTIME_MONO=1` is `BUILD_FEATURE_GAMEAREA_COLOR_RUNTIME_MONO`. The macro `GAMEAREA_CELL_ATTR()`,
  in `rage1/game_state.h`, chooses the attribute, in the two places where all the scenery is
  drawn: `engine/src/btile.c` and `engine/src/cell_map.c`. In code that draws scenery, use the
  macro. Without the setting it is the attribute of the cell, and the code of a game does not
  change.
- The variable is 0 at the start because the BSS is, and nothing sets it.
- `USER_CELLS_LOADED` is `BUILD_FEATURE_USER_CELLS_LOADED`. `cell_map_draw()` calls the function
  when the cells are in low memory and the bank of before is in its place again. The three
  functions are in `engine/src/cell_map.c`.
- Tests ([testing/TEST-PLAN.md](../testing/TEST-PLAN.md)): T-datagen-37 (the settings and the
  messages), the program `themes` of tier U, and C-colour_themes-cpc6128-dark and `-again`.
