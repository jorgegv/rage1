_[Versión en español](es/TUT160-CODESETS.md)_

# Using extra memory banks for game code

In [chapter 15](TUT150-DATASETS.md) we moved the screens to the extra
memory banks of the 128K Spectrum.  But data is not the only thing that
fills the memory: our own C code takes its share too, and in a big game it
can add up to several KB.  RAGE1 can also put code in an extra bank: this is a
**codeset**.  In this chapter we see the one in our game, and the rules
that code in a codeset must follow.

## How a codeset works

A codeset is a group of our own functions that the build compiles on their
own, into a binary that lives at the start of a memory bank.  Codeset 0
goes in bank 6 (the banks for codesets are listed in
`etc/rage1-config.yml`, `codeset_valid_banks`).

Unlike a dataset, a codeset is not copied anywhere: its code runs right
from its bank.  When the game calls one of its functions, RAGE1 pages the
bank in at `0xC000`, calls the function there, and pages bank 0 back in
when it returns.  This is quick, but it has a price that we will see in a
moment: while the function runs, everything that bank 0 holds above
`0xC000` is out of sight.

The design is in [CODESET-DESIGN.md](../design/CODESET-DESIGN.md), and the
practical steps in [CODESET-TIPS.md](../design/CODESET-TIPS.md).

## The games-played counter

Our game has one function in a codeset, the games-played counter of
[chapter 11](TUT110-FUNCTIONS.md).  Back then we wrote it in a strange way
and promised an explanation: here it is.

A codeset function needs two things.  First, its source file must be in
the directory `game_src/codeset_N` of its codeset; all the files in that
directory go into the codeset.  Ours is `game_src/codeset_0/stats.c`:

```c
// count_game: counts the games played, in game_state.custom_data[ 0 ]
// (CUSTOM_STATE_DATA SIZE=1).  It runs at the start of each game
// (USER_GAME_INIT).  It is in CODESET 0: on 128K it runs from a memory
// bank, where it cannot call home functions nor draw; it reaches the
// game state through all_codeset_assets.  The game end and game over
// screens, in home memory, print the count.

#include "features.h"

#include "rage1/codeset.h"
#include "rage1/game_state.h"

extern struct codeset_assets_s all_codeset_assets;

void count_game( void ) {
    all_codeset_assets.game_state->custom_data[ 0 ]++;
}
```

Second, its `GAME_FUNCTION` line in `game_data/game_config/Game.gdata`
must say which codeset it goes to, with `CODESET=0`:

```
	GAME_FUNCTION	TYPE=USER_GAME_INIT	NAME=count_game		CODESET=0
```

That's all: there is nothing to add to the `zx128/` subtree.  `datagen`
writes the code that calls the function: when a new game starts, the
engine calls `count_game` through the codeset, with bank 6 paged in.

## What a codeset function cannot do

Remember that while `count_game` runs, bank 6 is at `0xC000-0xFFFF`
instead of bank 0.  Bank 0 holds there the end of the main program and the
sprite library's data, so a codeset function lives with these rules (the
full list, with the reasons, is in [CODESET-DESIGN.md](../design/CODESET-DESIGN.md)):

- **It cannot draw.**  The sprite library (JSP) is not linked into the
  codeset, and its tables are out of sight.  This is why the counter only
  counts, and the game end and game over screens, in the main program,
  print it.

- **It cannot call functions of the main program by name.**  The codeset
  is linked on its own, before the main program, so the linker does not
  know where they are.

- **It reaches the game data through `all_codeset_assets`.**  This is a
  structure at the start of the codeset, which the engine fills at startup
  with pointers to the game state and to the asset tables (those of the
  main program and those of the dataset in the buffer).  That is why the counter writes
  `all_codeset_assets.game_state->custom_data[ 0 ]` instead of
  `game_state.custom_data[ 0 ]`.

So a codeset function and the rest of the game talk through the game
state.  `CUSTOM_STATE_DATA SIZE=1` in `Game.gdata` gave us one byte of it,
`custom_data[ 0 ]`: the codeset writes it, and `print_games_played`, in
`game_src/game_functions.c`, reads it:

```c
// prints "GAMES PLAYED: n" (n from 1 to 255, counted by count_game)
void print_games_played( void ) {
   static char number[ 4 ];
   uint8_t n = game_state.custom_data[ 0 ];
   ...
```

Let's see what happens if we break the second rule.  I made a copy of the
game where `count_game` also prints the counter itself, calling
`print_games_played()`:

```c
void print_games_played( void );

void count_game( void ) {
    all_codeset_assets.game_state->custom_data[ 0 ]++;
    print_games_played();
}
```

Building it for the 48K works, but the 128K build stops while it compiles
the codeset:

```
Compiling CODESET build/generated/codesets/codeset_0.bin ...
build/generated/codesets/codeset_0.src/stats.c:693: error: undefined symbol: _print_games_played
  ^---- _print_games_played
```

(The line number is that of the preprocessed file, not ours.)  The 48K
build cannot catch this, as we will see next, so if your game is going to
run on the 128K, build it for the 128K often.

## On the 48K Spectrum and the CPC 464

The 48K Spectrum and the CPC 464 have no memory banks, so they have no
codesets either.  When we build for them, `datagen` moves the files of
`game_src/codeset_0` to `game_src`, and they are compiled into the main
program with the rest of our code, as the 48K build output shows:

```
Compiling build/game_src/stats.c ...
```

The functions are then called directly, and `all_codeset_assets` is still
there: `datagen` creates it in the main program, pointing at the same game
state.  So the same `stats.c` works on the three machines without a single
change, and the 48K build is happy to call a function of the main program
from it, because there it *is* in the main program.  Only the 128K build
enforces the rules.

The CPC 6128 has memory banks, and RAGE1 does use codesets there, with
other addresses (the bank window is at `0x4000`, which is also the
screen): see "CODESETs on the CPC 6128" in
[CODESET-DESIGN.md](../design/CODESET-DESIGN.md).  Our game is built for the CPC
464, as we will see in [chapter 17](TUT170-CPC.md).

## Checking the bank

The 128K build (`make build PLATFORM=zx128`) compiles the codeset on its
own:

```
Compiling CODESET build/generated/codesets/codeset_0.bin ...
```

and puts it in bank 6:

```
Bank layout:
  ...
  Bank 6: CS-0(20b) - TOTAL: 20 bytes
```

`make mem` shows it too, at the end of its report:

```
BANK 6 [codeset/dataset]

  SECTION                      SIZE
  codeset_0                      20

  TOTAL                          20
  FREE                        16364
```

Twenty bytes: the table of the codeset's functions, the
`all_codeset_assets` structure and our tiny `count_game`.  Not a big
saving for our game, but the room is there: almost 16 KB for code that
would otherwise take main memory.

And it works: here is the game over screen of the 128K game after the
first game, with the count that `count_game` keeps from bank 6:

![The game over screen on the 128K, with the games played](img/160-gameover128.png)

## When to use a codeset

Each call to a codeset function pages its bank in and out, and the
function cannot draw nor call the main program by name.  So the best
candidates are functions that:

- run now and then, not in every game loop (a `USER_GAME_LOOP` function
  in a codeset would page its bank in and out in every game loop);
- work on the game state and leave the drawing to the main program,
  through the game state, as our counter does;
- are big enough to be worth it.

The engine helps with the rest: besides `GAME_FUNCTION` lines, the
`CODESET` parameter also works for `CRUMB_TYPE` action functions and for
`BINARY_DATA` (see [Memory](../manual/16-MEMORY.md#codesets) in the manual).  And if your own C code
needs to call a codeset function, declare it with `GAME_FUNCTION
TYPE=CUSTOM` and its `CODESET`, and call it with the macro that `datagen`
creates for it, `CALL_CODESET_FUNCTION_<NAME>()` (with the function name in
capitals): on the 128K it calls the function through its bank, and on the
48K and the CPC 464 it is a plain function call.

That's all for the 128K Spectrum.  In the next chapter we take our game to
another machine: the Amstrad CPC.
