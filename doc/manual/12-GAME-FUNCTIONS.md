# Your own code

[Manual](README.md) · previous: [Rules](11-RULES.md) · next: [Sound and music](13-SOUND.md)

A game can be made with GDATA files and very little code: a menu is all that most games need. When
the [rules](11-RULES.md) are not enough, you can write functions in C and tell the engine when to
run them. This chapter explains where that code goes, the moments when the engine can run it, and
how to print text, read keys, draw and wait. It supposes that you know some C.

![The menu of the tutorial game, made with a function of the game](../tutorial/img/110-menu.png)

## In short

1. Write a function in a `.c` file of `game_src/`:

   ```c
   #include "features.h"

   #include "rage1/gfx.h"
   #include "rage1/screen.h"
   #include "rage1/input.h"

   #include "game_data.h"

   gfx_print_ctx_t print_ctx = GFX_PRINT_CTX_INIT( full_screen, DEFAULT_BG_ATTR );

   void my_menu_screen( void ) {
      gfx_clear_rect( &full_screen, DEFAULT_BG_ATTR, ' ', GFX_CLEAR_TILE | GFX_CLEAR_COLOUR );
      gfx_print_set_pos( &print_ctx, 10, 5 );
      gfx_print_string( &print_ctx, "PRESS ANY KEY TO START" );
      gfx_update();
      input_wait_nokey();
      input_wait_key();
   }
   ```

2. Tell the engine what it is for, in the `GAME_CONFIG`:

   ```
   GAME_FUNCTION	TYPE=MENU	NAME=my_menu_screen
   ```

3. Build the game. All the `.c` and `.asm` files of `game_src/` are compiled; you do not have to
   list them anywhere.

## The files of your code

* Your code goes in the directory `game_src/` of the game, next to `game_data/`. Use as many `.c`
  files as you want, with any names. `.asm` files, for assembler, are welcome too.
* On the machines with 128K, some functions can go to directories `game_src/codeset_0/`,
  `codeset_1/`... to save main memory. See [Functions in another memory
  bank](#functions-in-another-memory-bank).

Start each `.c` file with these lines, in this order:

| Line | What for |
|---|---|
| `#include "features.h"` | What the game uses, and its machine. It must be the first one of RAGE1, because the others look at it |
| `#include "rage1/<name>.h"` | The parts of the engine that you use (see [the table](#the-parts-of-the-engine-that-you-can-use)) |
| `#include "game_data.h"` | The names that `datagen`, the tool that reads your GDATA files, has made from them |

`game_data.h` gives you, among other things:

| Name | What it is |
|---|---|
| `DEFAULT_BG_ATTR` | The colours of the background, from the `GAME_CONFIG` |
| `BTILE_<NAME>` | Each BTile, to draw it (the name in capitals: `BTILE_TABLE`) |
| `INVENTORY_ITEM_<NAME>` | Each item |
| `SOUND_<EVENT>` | Each sound of your `SOUND` lines |
| `TRACKER_SONG_<NAME>`, `TRACKER_IN_GAME_SONG` | The songs |
| `game_area`, `lives_area`, `inventory_area`, `title_area`, `debug_area` | Rectangles with the screen areas that you have defined. `inventory_area` is only there if the game has items, and `title_area` if some screen has a title |
| `GAME_AREA_TOP`, `GAME_AREA_LEFT`, `GAME_AREA_BOTTOM`, `GAME_AREA_RIGHT`... | The same, as numbers. There are the same four for each area |
| `MAP_NUM_SCREENS`, `MAP_INITIAL_SCREEN` | How many screens there are, and the number of the first one |
| `GAME_NUM_TOTAL_ENEMIES` | How many enemies the whole game has |

After a build you can read it, in `build/generated/game_data.h`.

## GAME_FUNCTION: tell the engine to run a function

`GAME_FUNCTION` goes in the `GAME_CONFIG`, one line for each function:

```
	GAME_FUNCTION	TYPE=MENU		NAME=my_menu_screen
	GAME_FUNCTION	TYPE=INTRO		NAME=my_intro_screen
	GAME_FUNCTION	TYPE=GAME_END		NAME=my_game_end_screen
	GAME_FUNCTION	TYPE=GAME_OVER		NAME=my_game_over_screen
```

| Argument | Needed? | What it is |
|---|---|---|
| `TYPE` | yes | When the engine runs it: one of the table below |
| `NAME` | yes | The name of the C function |
| `CODESET` | no | `home` (the default), or the number of a codeset. See [Functions in another memory bank](#functions-in-another-memory-bank) |

All of them are written the same way: they get nothing and give nothing back.

```c
void my_function( void ) {
   ...
}
```

| `TYPE` | When it runs |
|---|---|
| `USER_INIT` | Once, when the program has loaded |
| `MENU` | At the start, and again after each game |
| `INTRO` | After the menu, before the game |
| `USER_GAME_INIT` | At the start of each game, just before the first turn of the game loop |
| `USER_GAME_LOOP` | In each turn of the game loop |
| `GAME_END` | When the game is won (the action `END_OF_GAME` of a rule) |
| `GAME_OVER` | When the hero has lost his last life |
| `USER_CELLS_LOADED` | (`zx128` and `cpc6128` only) Each time that a screen is drawn: see [Change the cells of a screen](#change-the-cells-of-a-screen) |
| `CUSTOM` | Never: you call it from your code. See [Functions in another memory bank](#functions-in-another-memory-bank) |

None of them is needed. Give one function for each type; if you give two, the last one counts.
`CUSTOM` is the exception: use as many as you like.

This is the life of the program:

```
USER_INIT
repeat for ever:
    MENU
    INTRO
    lives, inventory, flags... go back to the start; the IN_GAME_SONG starts, if there is one
    USER_GAME_INIT
    game loop, with USER_GAME_LOOP in each turn
    the music stops
    GAME_END or GAME_OVER
```

### A menu

The menu has two jobs: to wait until the player wants to start, and to say what he plays with. The
keyboard (Q, A, O, P and the space bar) is chosen when the program starts, so a game with only the
keyboard needs nothing more than the function of [In short](#in-short). This is a menu with a
choice. It also needs `rage1/controller.h` and `rage1/game_state.h`:

```c
void my_menu_screen( void ) {
   uint16_t key;

   gfx_clear_rect( &full_screen, DEFAULT_BG_ATTR, ' ', GFX_CLEAR_TILE | GFX_CLEAR_COLOUR );
   gfx_print_set_pos( &print_ctx, 10, 9 );
   gfx_print_string( &print_ctx, "1: KEYBOARD" );
   gfx_print_set_pos( &print_ctx, 11, 9 );
   gfx_print_string( &print_ctx, "2: KEMPSTON" );
   gfx_update();
   do {
      input_wait_nokey();
      key = input_capture_scancode();
      if ( key == INPUT_KEY_1 ) game_state.controller.type = CTRL_TYPE_KEYBOARD;
      if ( key == INPUT_KEY_2 ) game_state.controller.type = CTRL_TYPE_KEMPSTON;
   } while ( key != INPUT_KEY_1 && key != INPUT_KEY_2 );
}
```

`input_capture_scancode()` waits for a key and tells you which one it was. On the ZX it needs a line
in **one** file of your `game_src/` (a file with only this line is good), and no other file must
have it:

```c
#include "rage1/input_capture_scancode.h"
```

What the player can use:

| Value for `game_state.controller.type` | ZX | CPC |
|---|---|---|
| `CTRL_TYPE_KEYBOARD` | yes | yes |
| `CTRL_TYPE_KEMPSTON` | yes | no |
| `CTRL_TYPE_SINCLAIR1` | yes | no |
| `CTRL_TYPE_JOY1`, `CTRL_TYPE_JOY2` | no | yes, the two joysticks of the machine |

A value that the machine does not have does not compile. `games/default` has a menu for both
machines: the part that is different is in `menu_controllers.h`, with one version in `game_src/` and
another one in `cpc464/game_src/`.

### Let the player choose the keys

Ask for a key, and keep it in `game_state.controller.keys`: `up`, `down`, `left`, `right` and
`fire`.

```c
gfx_print_set_pos( &print_ctx, 19, 6 );
gfx_print_string( &print_ctx, "KEY UP:   " );
gfx_update();
input_wait_nokey();
game_state.controller.keys.up = input_capture_scancode();
```

and the same for the other four. `input_wait_nokey()` before each one waits until the player lets go
of the last key: without it, the same key is taken five times. The key Y is the pause of the game,
so do not let the player choose it.

### Intro, game end and game over

These are functions that show a screen and wait for a key:

```c
void my_game_over_screen( void ) {
   gfx_clear_rect( &full_screen, DEFAULT_BG_ATTR, ' ', GFX_CLEAR_TILE | GFX_CLEAR_COLOUR );
   gfx_print_string( &print_ctx, "\x10\x02\x16\x09\x0b" "GAME OVER" );
   gfx_update();
   audio_sfx_play( SOUND_GAME_OVER );
   input_wait_nokey();
   input_wait_key();
}
```

* If the menu or the intro fills the whole screen, clear it at the end. The engine draws the game
  area, the lives, the inventory and the title, and nothing more: the rest of the screen stays as
  you left it. That is also the place to draw a frame around the game.
* In `GAME_END` and `GAME_OVER` the last screen of the game is still there, so you can put a box in
  the middle and leave the rest.

### USER_INIT and USER_GAME_INIT: get things ready

Use `USER_INIT` for what is done once, and `USER_GAME_INIT` to put your own variables as they must
be when a game starts. Do not draw in the game area in `USER_GAME_INIT`: the first screen is drawn
after it, on top.

### USER_GAME_LOOP: something in each turn

It runs up to 50 times a second, after the rules for events and before the drawing. Keep it very
short, or the whole game will go slower. When you need it only now and then, get out at once:

```c
void my_game_loop( void ) {
   // go on only in frames 0 and 32 of each second
   if ( current_time.frame & 31 )
      return;
   gfx_set_border( rand() & 7 );
}
```

`current_time` is in `rage1/interrupts.h`. For something in one screen, or when something happens, a
rule that calls a function is better than `USER_GAME_LOOP`.

## Functions called from the rules

A rule can call a function of yours to check something, or to do something:

```
	CHECK	CALL_CUSTOM_FUNCTION NAME=toys_carried PARAM=3
```

```
	DO	CALL_CUSTOM_FUNCTION NAME=show_message PARAM=2
```

You do not need a `GAME_FUNCTION` line for them.

| In the rule | The function in C |
|---|---|
| `CHECK`, with or without `PARAM` | `uint8_t toys_carried( uint8_t param )`: gives back 0 for false, any other number for true |
| `DO`, with or without `PARAM` | `void show_message( uint8_t param )` |

This one is of the tutorial game. It counts the items that the hero has:

```c
uint8_t toys_carried( uint8_t param ) {
   uint16_t items = game_state.inventory.owned_items;
   uint8_t n = 0;
   while ( items ) {
      n += items & 1;
      items >>= 1;
   }
   return ( n >= param );
}
```

* `PARAM` is a number from 0 to 255 (0 if you leave it out). With it, one function does
  several jobs: `show_message` shows message 1 or message 2.
* `game_data.h` declares these functions. If yours is not the same as in the table, the compiler
  complains, also when it does not use `param`.
* The same function can't be in a `CHECK` and in a `DO`.
* They must be in `game_src/`, not in a codeset.

There are two other kinds of functions that the engine can call: the action of a
[crumb](10-ITEMS.md), and the one that draws the health of the [hero](08-HERO.md).

## Print text

To print, you need a *context*: it keeps the rectangle where the text goes, the position, and the
colours.

```c
#include "rage1/gfx.h"
#include "rage1/screen.h"

gfx_print_ctx_t print_ctx = GFX_PRINT_CTX_INIT( full_screen, DEFAULT_BG_ATTR );
```

`full_screen` is a rectangle with the whole screen. The areas of your game are rectangles too
(`game_area`, `lives_area`...), and you can make your own: row, column, width and height, in *cells*
(a cell is a square of 8x8 pixels, the size of a letter).

```c
gfx_rect_t message_box = { 22, 10, 12, 2 };
gfx_print_ctx_t message_ctx = GFX_PRINT_CTX_INIT( message_box, DEFAULT_BG_ATTR );
```

Then, inside a function:

```c
gfx_print_set_pos( &message_ctx, 0, 0 );
gfx_print_string( &message_ctx, "HELLO" );
gfx_update();
```

* The position is the row and the column **inside the rectangle**: 0, 0 is its top left corner.
* Give a position before you print for the first time, and again after `gfx_print_set_clip()`.
* What does not fit in the rectangle is not seen. The text does not go on to the next line, and the
  screen does not scroll.
* **Nothing is seen until you call `gfx_update()`.** That is true for all that you draw. During the
  game the engine calls it in each turn, so a function called by a rule does not need to.
* To erase, clear the rectangle:

  ```c
  gfx_clear_rect( &message_box, DEFAULT_BG_ATTR, ' ', GFX_CLEAR_TILE | GFX_CLEAR_COLOUR );
  ```

### Position and colour inside the text

Some codes inside the text change the position and the colours, so that you do not have to write a
line of code for each thing:

| In the text | What it does |
|---|---|
| `\x16` row column | Moves to that row and column of the rectangle |
| `\x10` n | Colour of the ink, 0 to 7: black, blue, red, magenta, green, cyan, yellow, white |
| `\x13` n | Bright: 1 on, 0 off |
| `\r` | Goes to the start of the next row |

Each number is written as `\x` and two hexadecimal digits: row 11 is `\x0b`.

```c
gfx_print_string( &print_ctx, "\x10\x06\x16\x05\x0b" "TIDY UP!" );
```

This is: ink 6 (yellow), row 5, column 11, and the text. Do not use other codes under 32.

* **Close the quotes after the codes** and open them again for the text, as above. In `"\x0bBALL"`
  the C language takes the B and the A for more digits of the number.
* The colour stays in the context for the next texts, until you change it.
* On the CPC, `\x10` and `\x13` do nothing: all the text has the colours of `DEFAULT_BG_ATTR`. They
  do no harm, so the same text is good for both machines.

To make a colour in C, use `INK_...`, `PAPER_...` and `BRIGHT`
(`INK_YELLOW | PAPER_BLACK | BRIGHT`), as in the GDATA files. They are in `rage1/platform.h`.

### Print a number

Turn it into letters first. For a number from 0 to 255:

```c
void print_number( uint8_t n ) {
   static char number[ 4 ];
   number[ 0 ] = '0' + n / 100;
   number[ 1 ] = '0' + ( n / 10 ) % 10;
   number[ 2 ] = '0' + n % 10;
   number[ 3 ] = 0;
   gfx_print_string( &print_ctx, number );
}
```

## Keys and waits

They are in `rage1/input.h` and are the same on both machines.

| Function | What it does |
|---|---|
| `input_wait_key()` | Waits until a key is pressed |
| `input_wait_nokey()` | Waits until no key is pressed |
| `input_capture_scancode()` | Waits for a key and gives it back |
| `input_key_pressed( INPUT_KEY_M )` | True if that key is pressed now |
| `input_pause( 500 )` | Waits so many thousandths of a second (500 is half a second), or less if a key is pressed |

The keys are `INPUT_KEY_0` to `INPUT_KEY_9`, `INPUT_KEY_A` to `INPUT_KEY_Z`, `INPUT_KEY_SPACE` and
`INPUT_KEY_ENTER`.

* To wait for a new key, call `input_wait_nokey()` and then `input_wait_key()`. If not, the key that
  the player still has pressed from the last screen ends the wait at once.
* On the CPC, `input_key_pressed()` looks at the last reading of the keyboard. The game loop makes
  one in each turn. In a loop of your own (in the menu, for example) call `input_scan()` before it;
  on the ZX it does nothing.
* `input_pause( 0 )` is not the same on the two machines: do not use it.

What the player is doing now, with keys or with a joystick, is in `game_state.controller.state`:

```c
if ( game_state.controller.state & INPUT_STATE_FIRE )
   show_message( 1 );
```

`INPUT_STATE_UP`, `INPUT_STATE_DOWN`, `INPUT_STATE_LEFT`, `INPUT_STATE_RIGHT` and
`INPUT_STATE_FIRE`.

## Draw a BTile

```c
#include "rage1/btile.h"

btile_draw( 14, 10, BTILE_TABLE, TT_DECORATION, &full_screen );
gfx_update();
```

| Argument | What it is |
|---|---|
| 1, 2 | Row and column of the screen, in cells |
| 3 | `BTILE_` and the name of the BTile in capitals |
| 4 | What it is for the hero: `TT_DECORATION` (nothing) or `TT_OBSTACLE` (he can't walk over it) |
| 5 | The rectangle where it is drawn: what falls outside is not drawn |

`btile_remove( 14, 10, BTILE_TABLE )` erases it.

* When the hero goes to another screen, the game area is drawn from the start, and what you have
  drawn there is lost. For things of the scenery that appear and go away it is better to use the
  rules (`ENABLE_BTILE`): the engine remembers them.
* On the machines with 128K, only the BTiles that are always in memory have a `BTILE_...` name:
  those of the items, the crumbs and the lives, and those that you put in the dataset `home`
  ([BTiles](05-BTILES.md)).

## Play a sound

```c
#include "rage1/audio.h"

audio_sfx_play( SOUND_GAME_WON );
```

[Sound and music](13-SOUND.md) explains the names, and also the music.

## The parts of the engine that you can use

All that the game knows of itself is in `game_state` (in `rage1/game_state.h`). You can read all of
it. Write only where the table says how.

| What | Where |
|---|---|
| Number of the current screen | `game_state.current_screen` (they are numbered from 0, in the order in which they are read) |
| Position of the hero, in pixels | `game_state.hero.position.x.part.integer`, `game_state.hero.position.y.part.integer` |
| Move the hero | `hero_set_position_x( &game_state.hero, 120 )`, `hero_set_position_y( &game_state.hero, 88 )` (`rage1/hero.h`) |
| Lives | `game_state.hero.health.num_lives`. If you change them, call `hero_update_lives_display()` (`rage1/hero.h`; the game needs a `LIVES_AREA`) |
| Can the hero shoot? | `SET_HERO_FLAG( game_state.hero, F_HERO_CAN_SHOOT )`, `RESET_HERO_FLAG( ... )` |
| Has the hero an item? | `INVENTORY_HAS_ITEM( &game_state.inventory, INVENTORY_ITEM_BALL )` |
| Give an item | `inventory_add_item( &game_state.inventory, INVENTORY_ITEM_BALL )`, then `inventory_show()` (`rage1/inventory.h`) |
| Take an item away | `REMOVE_FROM_INVENTORY( &game_state.inventory, INVENTORY_ITEM_BALL )`, then `inventory_show()` |
| Enemies | `game_state.enemies_alive`, `game_state.enemies_killed`: read only |
| Flags of the game | `GET_GAME_FLAG( F_GAME_GOT_ALL_ITEMS )` |
| Win or lose the game | `SET_GAME_FLAG( F_GAME_END )`, `SET_GAME_FLAG( F_GAME_OVER )` |
| Your user flags | `GET_USER_FLAG( 0x01 )`, `SET_USER_FLAG( 0x01 )`, `RESET_USER_FLAG( 0x01 )` |
| Events of this turn | `GET_GAME_EVENT( E_ENEMY_WAS_HIT )`, in `USER_GAME_LOOP` |
| Flow variables | `all_flow_vars[ 0 ]` (`rage1/game_state.h`), if some rule uses them |
| Seconds since the game started | `game_state.game_time`, if some rule uses a `GAME_TIME_...` check |
| Clock of the program | `current_time.sec`, `current_time.frame` (0 to 49) (`rage1/interrupts.h`) |
| A random number | `rand()` (`<stdlib.h>`): a new series in each game |
| Colour of the border | `gfx_set_border( GFX_BLUE )` (0 to 7: `GFX_BLACK` to `GFX_WHITE`) |
| Size of the screen in cells | `GFX_SCREEN_COLS`, `GFX_SCREEN_ROWS` |

An example, an action for a rule that gives lives:

```c
void give_lives( uint8_t param ) {
   game_state.hero.health.num_lives += param;
   hero_update_lives_display();
}
```

To go to another screen from your code, ask for it as the rules do. The change is done when the
`GAME_LOOP` rules of the screen have run, in this turn or in the next one:

```c
game_state.warp_next_screen.num_screen = 2;
game_state.warp_next_screen.hero_x = 120;
game_state.warp_next_screen.hero_y = 88;
SET_LOOP_FLAG( F_LOOP_WARP_TO_SCREEN );
```

## CUSTOM_STATE_DATA: your own data

You can keep your data in variables of your own, as in any C program. `CUSTOM_STATE_DATA`, in the
`GAME_CONFIG`, gives you some bytes more, inside `game_state`:

```
	CUSTOM_STATE_DATA	SIZE=1
```

| Argument | Needed? | What it is |
|---|---|---|
| `SIZE` | yes | How many bytes |

```c
void count_game( void ) {
   game_state.custom_data[ 0 ]++;
}
```

* They are bytes, from `custom_data[ 0 ]` to `custom_data[ CUSTOM_STATE_DATA_SIZE - 1 ]`.
* They are 0 when the program has loaded, and **the engine never changes them**, not even when a new
  game starts. So they are good for a record, or for the number of games played. If they must start
  again in each game, do it in `USER_GAME_INIT`.
* They are for passing data between the functions in a codeset and the rest of the program, which
  can't see each other's variables.

## Functions in another memory bank

On `zx128` and `cpc6128` you can take functions out of main memory. Put the file in
`game_src/codeset_0/`, and say it in the line of the function:

```
	GAME_FUNCTION	TYPE=USER_GAME_INIT	NAME=count_game		CODESET=0
```

* On `zx128` there is one codeset, 0. On `cpc6128` there are three: 0, 1 and 2.
* On `zx48` and `cpc464` there are no banks: the function goes to the main program, and the same
  files are good for all the machines.
* A function in a codeset **can't draw or print**, and can't call the functions of the engine or of
  the main program. It reaches the data of the game in another way: this is the whole file of the
  tutorial game.

  ```c
  #include "features.h"

  #include "rage1/codeset.h"
  #include "rage1/game_state.h"

  extern struct codeset_assets_s all_codeset_assets;

  void count_game( void ) {
     all_codeset_assets.game_state->custom_data[ 0 ]++;
  }
  ```

* So menus, intros and end screens can't go in a codeset. A long calculation can.
* `TYPE=CUSTOM` is for a function in a codeset that you want to call yourself, from the main
  program. It takes nothing and returns nothing. If it is `void my_sums( void )`:

  ```c
  #include "game_data.h"

  void do_my_sums( uint8_t param ) {
     CALL_CODESET_FUNCTION_MY_SUMS();
  }
  ```

  `do_my_sums` is in `game_src/`, so a rule can call it: that is how a rule reaches a function in a
  codeset.

[Memory](16-MEMORY.md) says when this is worth it, and [CODESET-TIPS.md](../design/CODESET-TIPS.md)
has more advice.

## Change the cells of a screen

`TYPE=USER_CELLS_LOADED` is for a special case: it runs each time that a screen is drawn, when its
background cells are in memory and before they are seen, so that you can change them. A game can,
for example, draw a room with other colours on the CPC.

* Only on `zx128` and `cpc6128`, and only with `SCREEN_STORE CELLMAP` ([Memory](16-MEMORY.md)).
* The function can't be in a codeset.
* The functions to find the cells are in `rage1/cell_map.h`.

See [Colour](14-COLOUR.md) and [COLOUR-THEMES.md](../design/COLOUR-THEMES.md); the demo game is
`games/colour_themes`.

## One code for the ZX and the CPC

What is in this chapter works on both machines, unless it says otherwise. Three rules:

* Use the functions of the engine, not those of the machine: `gfx_set_border()`, `input_wait_key()`,
  `audio_sfx_play()`. Include `rage1/platform.h`, not the headers of the ZX (`<arch/zx.h>`).
* If a piece is different, look at the machine:

  ```c
  #if defined( BUILD_FEATURE_PLATFORM_CPC464 ) || defined( BUILD_FEATURE_PLATFORM_CPC6128 )
     // for the CPC
  #else
     // for the ZX
  #endif
  ```

  There are also `BUILD_FEATURE_PLATFORM_ZX48` and `BUILD_FEATURE_PLATFORM_ZX128`.
* If a whole file is different, put the other version in the directory of the machine, with the same
  name: `cpc464/game_src/menu_controllers.h` takes the place of `game_src/menu_controllers.h`.

[The Amstrad CPC](17-CPC.md) explains the rest. Remember that the CPC has 20, 40 or 80 columns, as
its video mode.

## Fast code for a slow machine

The Z80 processor of these machines does one thing at a time, with numbers of 8 bits, and slowly.
What helps most:

* Use `uint8_t` for all that fits in 0 to 255, and numbers without sign.
* In long functions, make the local variables `static`. Give them their value in a line of its own,
  not where you declare them: `static uint8_t i; i = 0;`.
* Give few arguments to a function. If it has only one, add `__z88dk_fastcall` after the brackets.
* Count down: `while ( i-- ) { ... }`.
* Do not multiply or divide inside a loop, and do not use `float`.
* Do not ask for memory with `malloc()`. Use variables of a fixed size.

[OPTIMIZATIONS.md](../design/OPTIMIZATIONS.md) explains why, with more cases.

## Common mistakes

| What you see | Why | What to do |
|---|---|---|
| `GAME_FUNCTION: <file>, line N: Invalid game function type: x` | The `TYPE` does not exist | Use one of the table |
| `GAME_FUNCTION: ... TYPE=CRUMB_ACTION is not a game function type...` | The function of a crumb is declared in another way | Use `ACTION_FUNCTION` in its `CRUMB_TYPE`: [Items and crumbs](10-ITEMS.md) |
| `CODESET: <file>, line N: invalid CODESET '1', it must be 'home' or in range 0..0` | The machine does not have that codeset | Use a number that it has |
| `GAME_FUNCTION: TYPE=USER_CELLS_LOADED can only be used on zx128 and cpc6128...` | The other machines draw the cells in another way | Put the line in the directory of those machines |
| `Syntax error: ... 'CUSTOM_STATE_DATA' not recognized (GAME_CONFIG section)` | The `SIZE` is missing | `CUSTOM_STATE_DATA SIZE=<bytes>` |
| `GAME_FUNCTION: ... unknown argument FILE`, or `PARAM` | Older games and examples can have them, but they were never used. The build compiles all the files of `game_src/`, and `PARAM` is for the `CALL_CUSTOM_FUNCTION` of a [rule](#functions-called-from-the-rules) | Take them out |
| `CALL_CUSTOM_FUNCTION: function 'x' is used in a CHECK and in a DO...` | The one of a `CHECK` returns a value, and the one of a `DO` does not | Write two functions |
| `undefined symbol: _my_menu_screen` when the program is linked | There is no function with the `NAME` of the line, or its file is not in `game_src/` | Check the name and the place |
| `undefined symbol: _input_capture_scancode` (ZX) | No file includes `rage1/input_capture_scancode.h` | Add the line to one file |
| You have printed and there is nothing on the screen | There is no `gfx_update()`, or no position before the first text | Add them |
| Strange letters, or the start of a text is missing | The C language has taken letters for digits of a `\x` code | Close the quotes after the codes |
| The screen after the menu passes at once | The key of the menu is still pressed | `input_wait_nokey()` before `input_wait_key()` |
| The keys that the player has chosen are all the same | The same | The same |
| A message in the game area disappears | The screen has been drawn again | Use an area out of the game area for messages |
| The game is slow since you wrote a function | `USER_GAME_LOOP`, or a rule of `GAME_LOOP`, does too much | Do it less often, or in smaller pieces |

## See also

* `games/minimal`: the shortest menu. `games/default`: a menu with joysticks, new keys and music,
  and boxes with text
* `games/tutorial`: menu, intro, both endings, functions for the rules, and one in a codeset
* `games/colour_themes`: a menu that changes the colours of the game
* `games/damage_mode`: a function that draws the health of the hero
* [Rules](11-RULES.md), [Sound and music](13-SOUND.md), [Memory](16-MEMORY.md), [The Amstrad
  CPC](17-CPC.md)
* [CODESET-TIPS.md](../design/CODESET-TIPS.md), [OPTIMIZATIONS.md](../design/OPTIMIZATIONS.md)
