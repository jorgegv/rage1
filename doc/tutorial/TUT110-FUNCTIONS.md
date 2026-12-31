_[Versión en español](es/TUT110-FUNCTIONS.md)_

# Implement special game functions

Up to now we have built the whole game with data files: graphics, screens,
enemies, items and rules.  This is how it should be with RAGE1: the less
code, the better.  But some things are better written in C: the menu and
the other screens around the game, and those bits of game logic that the
rules cannot express.  In this chapter we write our first C code.  Don't
worry if you have never written C before: the functions are short, and you
can copy them from the tutorial game and change them.

There are two ways for our code to get into the game:

- **Game functions**: the engine calls them at fixed moments of the game,
  e.g. to show the menu, or when the game is over.  We declare them in
  `Game.gdata`.

- **Custom functions**: our own checks and actions, which the flow rules
  call.  The rules declare them.

All our code goes in the `game_src` directory of the game: the build
compiles every `.c` (C) and `.asm` (assembler) file in it, whatever its
name.

## Copying the files

The code of this chapter, and the rules that use it, are in the tutorial
game.  Copy them, and delete the template's `menu.c` (its menu function is
now in `game_functions.c`, see below).  In the game directory, type:

```
cp rage1/games/tutorial/game_data/game_config/Game.gdata game_data/game_config/
cp rage1/games/tutorial/game_src/game_functions.c game_src/
cp rage1/games/tutorial/game_src/custom_functions.c game_src/
mkdir game_src/codeset_0
cp rage1/games/tutorial/game_src/codeset_0/stats.c game_src/codeset_0/
cp rage1/games/tutorial/game_data/flow/Bedroom.gdata game_data/flow/
rm game_src/menu.c
```

The new `Game.gdata` is ours with the new `GAME_FUNCTION` and
`CUSTOM_STATE_DATA` lines, and some comments.  The bedroom's flow file is
ours with the rule that we deleted from it in [chapter
10](TUT100-RULES.md) at the end.  And one more rule goes in a new file,
which we write below.  Let's see all of it, step by step.

## The life of a game

This is what a RAGE1 game does, from the moment it has finished loading,
and where it calls each game function (the `TYPE` names are explained
below):

```
USER_INIT                       once, when the game has just loaded
repeat forever:
    MENU                        the main menu
    INTRO                       the introduction, before the game starts
    USER_GAME_INIT              once at the start of each game
    the game loop, until the game is won or lost:
        ...move the hero and the enemies, check the rules...
        USER_GAME_LOOP          once in every game loop
    GAME_END (won) or GAME_OVER (lost)
```

Every one of them is optional: if the game does not declare a function of
some type, the engine just does nothing at that point.

## The menu, the intro and the end screens

The game functions are declared with `GAME_FUNCTION` lines in
`game_data/game_config/Game.gdata`.  These are the ones of our game:

```
	// game functions: the menu, intro, game end and game over screens are
	// in game_src/game_functions.c; count_game is in game_src/codeset_0/
	// (CODESET=0: a memory bank on 128K, the main program on 48K)
	GAME_FUNCTION	TYPE=MENU		NAME=my_menu_screen
	GAME_FUNCTION	TYPE=INTRO		NAME=my_intro_screen
	GAME_FUNCTION	TYPE=GAME_END		NAME=my_game_end_screen
	GAME_FUNCTION	TYPE=GAME_OVER		NAME=my_game_over_screen
	GAME_FUNCTION	TYPE=USER_GAME_INIT	NAME=count_game		CODESET=0
```

`TYPE` is the moment the function is called, and `NAME` is the name of the
C function.  A game function takes no arguments and returns nothing:
`void my_function( void )`.  It works on the global `game_state` variable,
where the engine keeps the state of the game.  [Your own
code](../manual/12-GAME-FUNCTIONS.md), in the manual, describes every type.

Remember the `menu.c` file that `make new-game` created in [chapter
2](TUT020-SKELETON.md), with a `my_menu_screen` function and its
`GAME_FUNCTION TYPE=MENU` line?  I wanted all the screens of the game in
the same file, so I moved that function to a new file,
`game_src/game_functions.c`, and deleted `menu.c` (a function cannot be in
two files).  This is the start of that file, and the menu:

```c
#include "features.h"

#include "rage1/gfx.h"
#include "rage1/screen.h"
#include "rage1/game_state.h"
#include "rage1/controller.h"
#include "rage1/input.h"
#include "rage1/audio.h"

#include "game_data.h"

// prints on the whole screen
gfx_print_ctx_t print_ctx = GFX_PRINT_CTX_INIT( full_screen, DEFAULT_BG_ATTR );

void clear_screen( void ) {
   gfx_clear_rect( &full_screen, DEFAULT_BG_ATTR, ' ', GFX_CLEAR_TILE | GFX_CLEAR_COLOUR );
}

// waits until no key is pressed, and then for a key
void wait_for_key( void ) {
   gfx_update();
   input_wait_nokey();
   input_wait_key();
}

void my_menu_screen( void ) {
   clear_screen();
   gfx_print_string( &print_ctx, "\x10\x06\x16\x05\x0b" "TIDY UP!" );
   gfx_print_string( &print_ctx, "\x10\x07\x16\x09\x05" "A RAGE1 TUTORIAL GAME" );
   gfx_print_string( &print_ctx, "\x16\x0d\x07" "Q A O P: MOVE" );
   gfx_print_string( &print_ctx, "\x16\x0e\x07" "SPACE:   SHOOT" );
   gfx_print_string( &print_ctx, "\x10\x05\x16\x13\x05" "PRESS ANY KEY TO START" );
   wait_for_key();
   audio_sfx_play( SOUND_CONTROLLER_SELECTED );
   // play with the keyboard
   game_state.controller.type = CTRL_TYPE_KEYBOARD;
}
```

Some notes about it:

- `features.h` must be the first `#include` of every C file of the game,
  before the RAGE1 headers (`rage1/...`): it tells them which parts of the
  engine our game uses.  `game_data.h` is made by the build from our
  `.gdata` files: it declares everything they define (here,
  `DEFAULT_BG_ATTR`, the colours of `Game.gdata`).

- The screen is drawn with the functions of `rage1/gfx.h`, the same ones
  with JSP and SP1, on the Spectrum and on the CPC.  The header
  (`engine/include/rage1/gfx.h` in RAGE1) describes them all, and the few
  differences between the sprite libraries.  `gfx_print_string` prints a string, and a few
  control codes in it move the cursor and change the colour:
  `"\x16\x05\x0b"` moves to row 5, column 11 (the numbers are hexadecimal,
  0x05 and 0x0b), and `"\x10\x06"` selects ink colour 6 (yellow).  The
  rows and columns count from 0.

- `gfx_update()` makes sure that everything we drew is on the screen;
  then `input_wait_nokey()` and `input_wait_key()` wait until every key
  is released, and then for a key press.

- `audio_sfx_play()` (from `rage1/audio.h`) plays a sound effect when the
  key is pressed; we will see the sounds in [chapter
  12](TUT120-SOUND.md).

- The menu must select the controller before it ends: our game is played
  with the keyboard (`CTRL_TYPE_KEYBOARD`).  The menu of the RAGE1 test
  game `games/default` lets the player choose a joystick, or redefine the
  keys: have a look at it when you need that.

The intro, the game end and the game over screens are just the same:
they clear the screen, print some text, and wait for a key (the game end
and game over screens also play a sound).  Here is the
menu:

![The menu of Tidy Up!](img/110-menu.png)

## Counting the games played

As a small extra, our game end and game over screens show how many games
have been played.  The counter must be somewhere, and RAGE1 lets us add
our own bytes to the game state with `CUSTOM_STATE_DATA`, in `Game.gdata`:

```
	// one byte of game_state.custom_data: the number of games played
	CUSTOM_STATE_DATA	SIZE=1
```

Now `game_state.custom_data[ 0 ]` is ours.  It starts at 0 when the game
loads, and the engine never touches it.  The function that counts the
games is a `USER_GAME_INIT` one, so it runs at the start of each game.
It is `count_game`, in `game_src/codeset_0/stats.c`:

```c
#include "features.h"

#include "rage1/codeset.h"
#include "rage1/game_state.h"

extern struct codeset_assets_s all_codeset_assets;

void count_game( void ) {
    all_codeset_assets.game_state->custom_data[ 0 ]++;
}
```

You may wonder why it is in a `codeset_0` directory, why its
`GAME_FUNCTION` line has `CODESET=0`, and why it reaches the game state in
such a strange way, instead of just `game_state.custom_data[ 0 ]++`.  This
is a preparation for the 128K Spectrum: there, this function will live in
an extra memory bank, a *codeset*, which we will see in [chapter
16](TUT160-CODESETS.md).  On the 48K Spectrum there are no memory banks,
and the build just puts it in the main program with all the rest, so for
now you can ignore all that.

The game end and game over screens print the counter with a small
function, `print_games_played`, in `game_src/game_functions.c`.

## Our own checks and actions

The rules of [chapter 10](TUT100-RULES.md) can do a lot, but sooner or
later a game needs a check or an action that RAGE1 does not have.  Then we
write it in C, and the rules call it with `CALL_CUSTOM_FUNCTION`.

Our game has one of each, in `game_src/custom_functions.c`.  The check,
`toys_carried`, answers the question "does Marcos carry at least N toys?":

```c
// check: does Marcos carry at least <param> toys?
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

It counts the bits of the inventory (one bit per item, as we saw in
[chapter 9](TUT090-INVENTORY.md)), and compares the count with its
parameter.  A check function receives one byte, the `PARAM` of the rule,
and returns 1 if the check is true and 0 if it is false.

The action, `show_message`, prints a message of two lines in the free
space between the lives and the inventory, at the bottom of the screen:

```c
// the message box: rows 22-23, columns 10-21, between the lives and the
// inventory
gfx_rect_t message_box = { 22, 10, 12, 2 };
gfx_print_ctx_t message_ctx = GFX_PRINT_CTX_INIT( message_box, DEFAULT_BG_ATTR );

// the two lines of each message, 12 characters at most (13 with the 0
// that ends a string)
char messages[][ 2 ][ 13 ] = {
   { "DAD: IT'S", "LATE! HURRY!" },
   { "ALL AT ONCE!", "EXTRA LIFE" },
};

// action: show message <param> (1 or 2) in the message box
void show_message( uint8_t param ) {
   gfx_clear_rect( &message_box, DEFAULT_BG_ATTR, ' ', GFX_CLEAR_TILE | GFX_CLEAR_COLOUR );
   // rows and columns count from the top left corner of the box
   gfx_print_set_pos( &message_ctx, 0, 0 );
   gfx_print_string( &message_ctx, messages[ param - 1 ][ 0 ] );
   gfx_print_set_pos( &message_ctx, 1, 0 );
   gfx_print_string( &message_ctx, messages[ param - 1 ][ 1 ] );
   gfx_update();
}
```

An action function also receives the `PARAM` of the rule, and returns
nothing.  Here the parameter selects the message.

Now a rule can use them.  This one is in `game_data/flow/Bedroom.gdata`:
it gives Marcos a bonus when he comes into his bedroom carrying the three
toys at once:

```
// a bonus: Marcos comes into his bedroom carrying the three toys at once
// (a custom check), gets an extra life and a message (a custom action);
// user flag 0x02: only once per game
BEGIN_RULE
	SCREEN	Bedroom
	WHEN	ENTER_SCREEN
	CHECK	CALL_CUSTOM_FUNCTION NAME=toys_carried PARAM=3
	CHECK	USER_FLAG_IS_RESET 0x02
	DO	SET_USER_FLAG 0x02
	DO	INC_LIVES 1
	DO	CALL_CUSTOM_FUNCTION NAME=show_message PARAM=2
END_RULE
```

`CALL_CUSTOM_FUNCTION` is the same word as a `CHECK` and as a `DO`: as a
check it calls `toys_carried` with the parameter 3, and as an action it
calls `show_message` with the parameter 2 ("ALL AT ONCE! EXTRA LIFE").

The **user flags** make the bonus happen only once per game.  They are 8
on/off switches for our own use, given as the values 0x01, 0x02, 0x04 and
so on up to 0x80, and they are all off when a game starts.  The rule checks
that flag 0x02 is off (`USER_FLAG_IS_RESET`), and switches it on
(`SET_USER_FLAG`), so the next time Marcos enters the bedroom with the
three toys, the rule does nothing.  Without the flag, Marcos could get an
extra life each time he goes out of the bedroom and back in.

Notice what we did *not* write: there is no `GAME_FUNCTION` line for
`toys_carried` nor for `show_message`.  The build finds them in the rules,
and declares them in `game_data.h` for us, like this:

```c
uint8_t toys_carried( uint8_t param );
void show_message( uint8_t param );
```

So our functions must have exactly these forms:
`uint8_t name( uint8_t param )` for a check, and
`void name( uint8_t param )` for an action, also when the rule has no
`PARAM` (then `param` is 0).  Two more things to keep in mind:

- They must be in `game_src` itself, not in a `codeset_N` directory: the
  rules call them through a table that is always in memory.

- `GAME_FUNCTION TYPE=CUSTOM` is something else, for functions that our C
  code calls (mostly to put them in a codeset, see [chapter
  16](TUT160-CODESETS.md)).  Functions called from rules do not need it.

[Rules](../manual/11-RULES.md), in the manual, lists
`CALL_CUSTOM_FUNCTION` with the other checks and actions.

## Things that happen with time

Our second custom rule is driven by time: after the first minute of the
game, Marcos's father calls him to hurry up.  RAGE1 has no timers that we
could set to call a function some seconds later.  What it has is the
**game time**: the seconds since the game started, which the rules can
check with `GAME_TIME_EQUAL`, `GAME_TIME_MORE_THAN` and
`GAME_TIME_LESS_THAN`.  So a timed event is a rule that checks the game
time.

But which screen does the rule belong to?  The father's call can happen in
any of them, and the rules of a screen are only checked while Marcos is in
it: we would need the same rule in the flow file of each of the four
screens.  Instead, I used the other kind of rule that we saw at the end of
[chapter 10](TUT100-RULES.md): an event rule, with `WHEN GAME_EVENT` and
no `SCREEN`.  Event rules belong to no screen: they are checked, whatever
the screen, each time something happens in the game (Marcos shoots, a
bubble kills an enemy, Marcos picks up a toy or loses a life), and not
the rest of the time.  So one rule is enough.  It goes in a new file,
`game_data/flow/Events.gdata`:

```
// the first game event after the first minute of the game (Marcos shoots,
// a bubble kills an enemy, Marcos picks up a toy or loses a life): his
// father calls him (user flag 0x01: only once)
BEGIN_RULE
	WHEN	GAME_EVENT ANY
	CHECK	GAME_TIME_MORE_THAN 60
	CHECK	USER_FLAG_IS_RESET 0x01
	DO	SET_USER_FLAG 0x01
	DO	CALL_CUSTOM_FUNCTION NAME=show_message PARAM=1
END_RULE
```

Some decisions I made here:

- `WHEN GAME_EVENT` takes the names of the events that the rule is for, or
  `ANY`.  Here any of them will do: the message does not come exactly at
  second 60, but at the first event after it, which is good enough for our
  story, and costs almost nothing.  In [chapter 12](TUT120-SOUND.md) we
  will add more rules to this file, for one event each.

- Again, a user flag (0x01 this time) makes it happen only once.

- I used `GAME_TIME_MORE_THAN` and not `GAME_TIME_EQUAL`: an event rule
  would only see second 60 if something happened just at that second.
  And a `GAME_LOOP` rule that checks `GAME_TIME_EQUAL 60` would be true for
  a whole second, that is, for dozens of game loops in a row: it would
  need the flag anyway.

## Code that runs in every game loop

There is one more way to run our code: a `USER_GAME_LOOP` function, which
the engine calls once in every iteration of the game loop.  With it, the
father's call could come exactly when the first minute is over, and not at
the next event:

```
	GAME_FUNCTION	TYPE=USER_GAME_LOOP	NAME=hurry_up
```

```c
void hurry_up( void ) {
   if ( ( game_state.game_time > 60 ) && ! GET_USER_FLAG( 0x01 ) ) {
      SET_USER_FLAG( 0x01 );
      show_message( 1 );
   }
}
```

(`GET_USER_FLAG` and `SET_USER_FLAG` are in `rage1/game_state.h`, and
`game_state.game_time` is the game time, in seconds.)  But I did not do
it: this function runs in every game loop, all the time, also when there
is nothing to do.  The game loop must be fast, or the game slows down: [the
manual](../manual/12-GAME-FUNCTIONS.md#user_game_loop-something-in-each-turn)
warns that this function must be very short.  Our rule is only checked when something happens.

`USER_GAME_LOOP` is the right tool for something that really has to be
done all the time, e.g. an animation or an effect that changes in every
frame; keep it as short as you can.

## Let's play

Build and run the game again.  Now it has a menu and an intro, and when
the game is won or lost, its end screen.  If Marcos manages to bring the
three toys to his bedroom in one go, he gets the bonus:

![The bedroom: Marcos has brought the three toys at once](img/110-bonus.png)

And when the last toy is in its place:

![The game end screen, with the games played](img/110-game-end.png)

The game is complete!  It even makes some sounds already: the menu, a toy
left in its place and the end screens play sound effects.  In the next
chapter we will see how sound effects work, and add the sounds of the game
events: a shot, an enemy hit, Marcos losing a life, a toy picked up.
