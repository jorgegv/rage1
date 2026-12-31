# What a game is made of

[Manual](README.md) · previous: [Introduction](01-INTRODUCTION.md) · next: [The GDATA files](03-GDATA-FILES.md)

This chapter shows a RAGE1 game from above: which pieces it has, in which files they are, how a
build makes a program from them, and what that program does while you play. At the end there is the
smallest game, file by file. Read it before you go to the chapters of each part.

## What you see on the screen

Almost everything in a screen of a game is one of a few kinds of pieces:

![A screen of the default game with its pieces named](img/02-pieces.png)

- **BTiles** are the graphics that do not move: trees, walls, stairs, and also the items and the
  hearts of the lives. Their name comes from "big tile": each one is a rectangle of *cells*, the
  squares of 8x8 pixels that the screen is divided into.
- **Sprites** are the graphics that move: the hero, the enemies and the bullets.
- A **screen** says which pieces there are in one place of the game, and where. The same tree can be
  in many screens, many times: the graphic is stored once.
- A **hotzone** cannot be seen. It is a rectangle of the screen, and the rules can ask if the hero
  is in it.
- The **rules** are not in the picture either, but they decide what happens: here, two pieces of the
  wall go away when the hero has all the items.

## The pieces and how they fit together

Each piece has a name, and the others use it by that name:

```
   GAME_CONFIG                          the machine, the areas of the screen,
     |                                  the sounds, the first screen...
     | first screen     | your functions
     v                  v
   SCREEN  Screen01   game_src/*.c      menu, intro, end of the game
     |
     |-- OBSTACLE, DECORATION, ITEM ... --->  BTILE   Tree01, Heart
     |-- ENEMY ---------------------------->  SPRITE  Ghost01
     |-- HERO: where it starts
     |-- HOTZONE  Stairs
     |
     ^
   RULE    in Screen01, if the hero is over Stairs, go to Screen02

   HERO    speed, lives, shots  ---------->  SPRITE  Jorge, Bullet01
                                ---------->  BTILE   Live
```

Read it like this: a screen puts an `OBSTACLE` with the BTile `Tree01`, an `ENEMY` with the sprite
`Ghost01` and a `HOTZONE` called `Stairs`; a rule of that screen says what happens in `Stairs`.
There is no map of the game anywhere: the screens are joined by the rules that take the hero from
one to another, so they can be joined in any way.

| Piece | What it says | How many | Chapter |
|---|---|---|---|
| `GAME_CONFIG` | the machine, the areas of the screen, sounds, music, your functions | one | [04](04-GAME-CONFIG.md) |
| `BTILE` | a graphic that does not move | as many as fit in memory | [05](05-BTILES.md) |
| `SPRITE` | a graphic that moves, with its frames | as many as fit in memory | [06](06-SPRITES.md) |
| `SCREEN` | what there is in a place of the game | one or more | [07](07-SCREENS.md), [09](09-ENEMIES.md), [10](10-ITEMS.md) |
| `HERO` | how the hero moves, its lives and its shots | one | [08](08-HERO.md) |
| `RULE` | the logic of the game | none, or many | [11](11-RULES.md) |
| C functions | the menu, the intro, and what the rules cannot do | none, or many | [12](12-GAME-FUNCTIONS.md) |

## The directories

A game has two directories: `game_data/` for the data and `game_src/` for the code.

```
mygame/
    Makefile                    two lines; made by "make new-game"
    game_data/
        game_config/            the configuration of the game      (.gdata)
        btiles/                 the BTiles                         (.gdata)
        sprites/                the sprites                        (.gdata)
        map/                    the screens                        (.gdata)
        heroes/                 the hero                           (.gdata)
        flow/                   the rules                          (.gdata)
        patches/                changes to things defined above    (.gdata)
            game_config/  btiles/  sprites/  map/  heroes/  flow/
        png/                    images, fonts, loading screens
        music/                  songs and sound effects
    game_src/                   your code                          (.c, .asm, .h)
        codeset_0/  ...         code that goes in a memory bank
        sub_<name>/  ...        code that runs once, at load time
    zx128/                      only for that machine: an overlay
        game_data/  ...
        game_src/  ...
    rage1/                      the engine: do not touch it
```

A game always has files in the first five: a configuration, a hero, and at least one BTile, one
sprite and one screen. The rest exist when the game needs them.

### `game_data/`

- **The six directories of `.gdata` files** (`game_config`, `btiles`, `sprites`, `map`, `heroes`,
  `flow`) are the ones that the build reads, in this order. It reads all the files in them whose
  name ends in `.gdata`, and *only* those: a file in another directory, or in a directory inside one
  of these, is not read, and there is no message about it.
- You choose the names of the files. One file for each screen, for each sprite and for each group of
  BTiles is a good way: you find things at once.
- **`patches/`** has the same six directories inside. They are read after the others, to change or
  add to things that are already defined. See
  [Patches](03-GDATA-FILES.md#patches-changing-what-is-already-defined).
- **`png/` and `music/`** are only a custom. Any directory works, because the `.gdata` files say
  where each image and song is, with its path from the directory of the game:
  `FILE=game_data/png/hero.png`.

### `game_src/`

- The build compiles all the `.c` and `.asm` files that are directly in `game_src/`. There is no
  list of files to keep.
- `game_src/codeset_0/`, `codeset_1/`... have functions that go to a memory bank on a 128K machine.
  See [Memory](16-MEMORY.md).
- `game_src/sub_<name>/` has the sources of a SUB, code that runs once while the game loads. See
  [Memory](16-MEMORY.md) too.

### The directories of a machine

`zx48/`, `zx128/`, `cpc464/` and `cpc6128/`, beside `game_data/`, are *overlays*: files that replace
or add to the ones of the game, only when it is built for that machine. In this way one game can be
on the ZX and on the CPC, and only the differences are written twice. See [Files for one machine
only](03-GDATA-FILES.md#files-for-one-machine-only-overlays).

## From the files to the tape

This is what `make build` does:

```
  game_data/, game_src/
        |
        |  1. copy them to build/, and the overlay of the machine over them
        v
  build/game_data/*.gdata  +  PNG images
        |
        |  2. DATAGEN reads them, checks them and writes C code
        v
  build/generated/game_data.c ...   +   your code   +   the engine
        |
        |  3. compile and link; on a 128K machine, pack the banks
        v
  4. a loader and the tape or disc:   game-zx48.tap
```

Three things are worth knowing:

- **`build/` is inside the directory of RAGE1** (`rage1/build/` in your game). That is why the
  errors name files such as `build/game_data/map/Hall.gdata`: it is the copy of your
  `game_data/map/Hall.gdata`. Correct yours: the copy is made again in each build.
- **Your mistakes in the data stop the build in step 2**, in the first seconds, with a message that
  says what is wrong. See [When datagen finds an
  error](03-GDATA-FILES.md#when-datagen-finds-an-error).
- **Only what you use goes in the game.** If no screen has an item, the program has no code for the
  inventory; if the hero has no shot, there is none for bullets. You do not switch these things on:
  DATAGEN sees what your files use. A game pays in memory only for what it has.

The rest about builds is in [Building, running and debugging](18-BUILDING.md).

## How the game runs

When the program starts, it prepares the machine and then repeats this for ever:

```
          start
            |
        USER_INIT                 once
            |
   +------> MENU                  your screen: controls, options...
   |        |
   |      INTRO                   your screen: the story, instructions
   |        |
   |    USER_GAME_INIT            at the start of each game
   |        |
   |    +-> GAME LOOP ---+        the game itself; 50 times a second, if there is time
   |    |        |       |
   |    +--------+       |
   |                     |
   |     no lives left   |   a rule did END_OF_GAME
   |          |          |          |
   |      GAME_OVER      |      GAME_END
   |          |                     |
   +----------+---------------------+
```

The names in capitals, except the game loop, are functions that you write in C and that you give to
the engine in the configuration:

```
	GAME_FUNCTION	TYPE=MENU	NAME=my_menu_screen
	GAME_FUNCTION	TYPE=GAME_OVER	NAME=my_game_over_screen
```

| ![The menu of the default game](img/zx-default-menu.png) | ![Its intro](img/zx-default-intro.png) | ![Its game over screen](img/zx-default-gameover.png) | ![Its end screen](img/zx-default-win.png) |
|:---:|:---:|:---:|:---:|
| `MENU` | `INTRO` | `GAME_OVER` | `GAME_END` |

None of them is mandatory. Without `MENU` and `INTRO` the program goes directly into the game,
played with the keyboard; without `GAME_OVER` and `GAME_END`, it goes back to the menu when the game
finishes. When a game starts again everything is as at the beginning: lives, items, doors and
enemies. You do not have to write any code for that.

The functions, and what they can call, are in [Your own code](12-GAME-FUNCTIONS.md).

### What the engine does in each turn of the game loop

One turn of the loop is one step of everything that happens in the game. The order is always the
same:

1. Update the clocks, if some rule uses the time.
2. If the player presses the pause key (Y), wait until it is pressed again.
3. Run the rules of the current screen (`WHEN GAME_LOOP`). If one of them takes the hero to another
   screen: run the `EXIT_SCREEN` rules of the old one, change to the new one (on a 128K machine,
   unpack its dataset if it is not the current one), and run the `ENTER_SCREEN` rules of the new
   one.
4. Move the enemies.
5. Move the bullets.
6. Read the keyboard or the joystick.
7. Move the hero. Then see what it touches: items and crumbs, which it takes, and BTiles that do
   harm. If the player shoots, add a bullet.
8. Look for collisions: hero with enemies, bullets with enemies.
9. Run the rules for the *events* of this turn: an enemy was hit, the hero died, an item was
   taken... These are the rules of the special screen `__EVENTS__`, which work in all the screens.
10. Call your `USER_GAME_LOOP` function, if there is one.
11. Draw again what has changed, play the sound effects that are waiting, and animate the BTiles
    that have frames.
12. Send it all to the screen, and wait for the next *frame*: the 1/50 of a second that the
    television takes to draw the screen once.

Some consequences that you will notice:

- **Rules come before movement.** When a rule checks if the hero is over a hotzone, it sees the
  position of the turn before.
- **Your `USER_GAME_LOOP` function runs in every turn.** If it is slow, the whole game is slow.
- **If a turn takes more than 1/50 of a second**, the next one starts at once, and the game goes
  slower but does not stop. It happens with many sprites, or with big ones.
- **The music does not depend on the loop.** It has its own time, 50 times a second.

### What is yours and what is the engine's

| You write | The engine does |
|---|---|
| The graphics, and their frames | Draws them, with the background behind the sprites |
| Where each thing is in each screen | Draws the screen when the hero enters |
| How an enemy moves: between which points, how fast | Moves it, animates it, sends it back at the ends |
| How fast the hero is, how many lives | Reads the keys, moves the hero, stops it at the obstacles |
| Which things are items, and their graphic | Lets the hero take them, and shows the inventory |
| What must happen, and when, in rules | Checks the rules in each turn and does their actions |
| The menu, the intro, the end | Calls them at their moment |
| Which effect goes with each sound | Plays it |

## The smallest game, file by file

`games/minimal` is a complete game: a hero that walks and shoots in one screen with a heart in it.
It is also what `make new-game` gives you. It has seven files:

```
game_data/game_config/Game.gdata        the configuration
game_data/btiles/Live.gdata             a BTile: the heart
game_data/sprites/Hero.gdata            a sprite: the hero
game_data/sprites/Bullet01.gdata        a sprite: the bullet
game_data/map/Screen01.gdata            the screen
game_data/heroes/Hero01.gdata           the hero
game_src/menu.c                         the menu
```

![The minimal game](img/zx-minimal.png)

**`game_config/Game.gdata`**: a ZX Spectrum 48K game that starts in `Screen01`, with cyan ink on
black paper where nothing else is drawn. The `*_AREA` lines divide the screen, in rows and columns.
The file also has one `SOUND` line for each effect. (`FILE=menu.c` is only a note for you: the build
compiles all the files of `game_src/`.)

```
BEGIN_GAME_CONFIG
	NAME		MinimalGame
	PLATFORM	zx48
	SCREEN		INITIAL=Screen01
	DEFAULT_BG_ATTR	INK_CYAN | PAPER_BLACK
	SOUND		ENEMY_KILLED=BEEPFX_HIT_3
	...
	GAME_FUNCTION	TYPE=MENU NAME=my_menu_screen FILE=menu.c
	GAME_AREA	TOP=1 LEFT=1 BOTTOM=21 RIGHT=30
	LIVES_AREA	TOP=23 LEFT=1 BOTTOM=23 RIGHT=10
	...
END_GAME_CONFIG
```

**`btiles/Live.gdata`**: a BTile of one cell, called `Live`. `##` is a pixel with ink, `..` one
without it. `ATTR` gives the colours of the cell.

```
BEGIN_BTILE
	NAME	Live
	ROWS	1
	COLS	1

	PIXELS	..####..####....
	PIXELS	##############..
	PIXELS	##############..
	PIXELS	##############..
	PIXELS	..##########....
	PIXELS	....######......
	PIXELS	......##........
	PIXELS	................

	ATTR	INK_RED | PAPER_BLACK | BRIGHT
END_BTILE
```

**`sprites/Hero.gdata`**: the hero, of 2x2 cells and 8 frames, two for each direction. `PIXELS`
draws the frames, and `MASK` says where the background is seen. `SEQUENCE` gives a name to each pair
of frames.

```
BEGIN_SPRITE
	NAME	Hero
	ROWS	2
	COLS	2
	FRAMES	8

	PIXELS	............########............
	PIXELS	..........##........##..........
	...
	MASK	############........############
	MASK	##########............##########
	...
	SEQUENCE	NAME=WalkUp	FRAMES=0,1
	SEQUENCE	NAME=WalkDown	FRAMES=2,3
	SEQUENCE	NAME=WalkLeft	FRAMES=4,5
	SEQUENCE	NAME=WalkRight	FRAMES=6,7
END_SPRITE
```

`sprites/Bullet01.gdata` is the same with one cell and one frame.

**`heroes/Hero01.gdata`**: how the hero is. It uses, by their names, the sprite `Hero` and its
sequences, the sprite `Bullet01` for the shots, and the BTile `Live` to show the lives.

```
BEGIN_HERO
	NAME		Hero
	SPRITE		Hero
	SEQUENCE_UP	WalkUp
	SEQUENCE_DOWN	WalkDown
	SEQUENCE_LEFT	WalkLeft
	SEQUENCE_RIGHT	WalkRight
	ANIMATION_DELAY	3
	HSTEP		2
	VSTEP		2
	LIVES		NUM_LIVES=3 BTILE=Live
	BULLET		SPRITE=Bullet01 DX=3 DY=3 DELAY=0 MAX_BULLETS=4 RELOAD_DELAY=3
END_HERO
```

**`map/Screen01.gdata`**: the only screen, with the hero at 20 pixels from the top and from the
left, and one decoration: the heart, in row 16 and column 18. `DATASET` says where the screen is
stored on a 128K machine, and on this one it changes nothing.

```
BEGIN_SCREEN
	NAME		Screen01
	DATASET		0

	HERO		STARTUP_XPOS=20 STARTUP_YPOS=20
	DECORATION	NAME=Test BTILE=Live ROW=16 COL=18
END_SCREEN
```

**`game_src/menu.c`**: a menu that shows nothing. It chooses the keyboard and returns, and so the
game starts at once.

```c
#include <rage1/controller.h>
#include <rage1/game_state.h>

void my_menu_screen(void) {
    game_state.controller.type = CTRL_TYPE_KEYBOARD;
}
```

To this you add your own: another `BEGIN_SCREEN` with another name, a rule to go to it, an enemy, an
item. `minimal` has no enemies and no rules, so nobody can win or lose: the hero walks for ever.

## Common mistakes

| What you see | Why | What to do |
|---|---|---|
| A new file changes nothing in the game | It is not in one of the six directories, it is in a directory inside them, or its name does not end in `.gdata` | Move it or rename it |
| You correct a file and the error is still there | You corrected the copy in `rage1/build/` | Correct the one in your `game_data/` |
| The compiler or the linker says that a function of yours does not exist | Its file is in a directory inside `game_src/`, other than those of the codesets that the game uses | Put it in `game_src/` |

## See also

- `games/minimal` and `games/default`
- [The GDATA files](03-GDATA-FILES.md): how to write all these files
- [Building, running and debugging](18-BUILDING.md)
- The [tutorial](../tutorial/README.md), which starts from `minimal` and grows it
