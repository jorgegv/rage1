_[Versión en español](es/TUT020-SKELETON.md)_

# Create the game skeleton

## General Design Procedure

The procedure that I followed with Famargon, and the one we will follow in
this tutorial, is the following:

1.  Think of an adventure idea or plot: make up a general story, think about
    the main characters, goals, possible enemies, items, etc.  You don't
    need to be too concise, just something to get you started.

2.  Make a draft of your hero graphics, items, enemies (paper)

3.  Draw a few (2 or 3) of the initial screens (paper) and connect them in a
    map

4.  Draw your graphics in some graphics tool (e.g.  GIMP, Photoshop), export
    them in a format that RAGE1 can load (PNG), define them in RAGE1 data
    files

5.  Create data files for the game map screens: add tiles, enemies, rules,
    etc.

6.  Test the game and continue adding elements (map screens, tiles, enemies,
    rules, items) to support your game story

7.  Repeat until you are satisfied with your game

But before all that, we need a game to start with.  You don't need to
create its files by hand: RAGE1 can create a minimal but fully functional
game that compiles out of the box, and you build your game upon it, adding
features and elements step by step.

## Creating the game

We create the game from the RAGE1 directory that we cloned in [chapter
1](TUT010-REQUIREMENTS.md).  My game will be called `mygame`, and it will
live beside the `rage1` directory (you name yours :-) ).

**Docker users:** `make new-game` needs `rsync`, which the `rage1-z88dk`
image does not include.  Install it in the container first with
`dnf install -y rsync` (the container forgets it when you leave, so you
will need to do it again the next time you create a game).  Otherwise the
command fails with `rsync: command not found`.

Now type:

```
cd rage1
git init ../mygame
make new-game target=../mygame
```

`git init` creates the game directory as an empty GIT repository, so that
you can keep track of your changes from the very beginning (this step is
optional, but recommended).  `make new-game` creates the game:

```
Creating game directory ../mygame...
Syncing library and game template files... Done!
Adding RAGE1 as the submodule 'rage1' of ../mygame...
```

`make new-game` copies a template game (the `minimal` game from [chapter
1](TUT010-REQUIREMENTS.md)) into the new directory, writes a `Makefile` for
it and adds its own copy of RAGE1 as the `rage1` directory: since our game
directory is a GIT repository, RAGE1 is added as a git submodule, so the
game's own commits pin the RAGE1 version it is built with.  You can now
record this first version of your game:

```
cd ../mygame
git add .
git commit -m "New game from the RAGE1 template"
```

(If GIT asks who you are, it shows the two `git config` commands to type
first.)

See [USAGE-OVERVIEW.md](../USAGE-OVERVIEW.md) (section "New game
creation") for all the details, e.g. how to create the game in a directory
that is not a GIT repository, how to build it with another RAGE1 checkout,
or how to move it to a newer RAGE1 version.

## Directory Layout

This is what our new game directory looks like:

```
mygame
├── Makefile
├── game_data
│   ├── btiles
│   ├── game_config
│   ├── heroes
│   ├── map
│   └── sprites
├── game_src
│   ├── README.md
│   └── menu.c
└── rage1
```

- `Makefile`: just two lines that include RAGE1's `Makefile.game`, where
  all the build rules are.  If you ever need rules of your own, put them in
  a file called `Makefile.custom` in the game directory, and they are
  included automatically.

- `game_data`: the game's data files (`.gdata` files), which describe
  everything in the game.  They are spread over several directories for
  tidiness:
  - `game_config`: the general game configuration (`Game.gdata`)
  - `btiles`: the background tiles (BTiles) that decorate the screens
  - `sprites`: the sprites of the hero, the enemies and the bullets
  - `heroes`: the hero
  - `map`: the screens of the game map

  As the game grows we will add more of them, e.g. `flow` for the game
  rules (chapter 10).  The build reads the `.gdata` files of these
  directories; their syntax is described in [DATAGEN.md](../DATAGEN.md).

- `game_src`: your custom game code (C or assembler).  The template has
  just a menu function in `menu.c`, which selects the keyboard as the
  controller and starts the game at once.

- `rage1`: the RAGE1 engine, the GIT submodule.  You don't need to change
  anything in it.

The template's graphics are drawn with ASCII characters in the `.gdata`
files.  This works for tiny graphics, but it is much clumsier than drawing
them in an image editor: from chapter 4 on we will replace them with PNG
files.

## Selecting the sprite library

As I explained in the [introduction](TUT000-INTRO.md), this tutorial uses
the JSP sprite library, while a ZX game that says nothing uses SP1.  So
let's change that right now: open `game_data/game_config/Game.gdata` in
your text editor, and add a `GFX_BACKEND JSP` line after the `PLATFORM`
line, so that it starts like this:

```
BEGIN_GAME_CONFIG
	NAME		MinimalGame
	PLATFORM	zx48
	GFX_BACKEND	JSP
	SCREEN		INITIAL=Screen01
	...
```

The `PLATFORM zx48` line says that our game is built for the 48K
Spectrum.  We will change it in chapter 13, when we move the game to the
128K Spectrum.

## Building and running the game

Building the game is easy: in the game directory, type:

```
make build
```

The build runs in the game's `rage1` directory.  It prints the game and
RAGE1 directories and the RAGE1 version, and then the progress of the
build.  After a couple of minutes, your game will be compiled into a TAP
file called `game.tap` in the game directory, which you can then distribute
or use as you wish; the whole build output is also saved in `build.log`.

After the `game.tap` file is created, run it in JNext from the game
directory:

```
make run
```

Docker users type `jnext --machine 48k game.tap` in the game directory
instead, outside the container, as the image has no emulator.  If you
prefer FUSE, `make run-fuse` loads the game in it.  You should see the
same screen as the `minimal` game in [chapter 1](TUT010-REQUIREMENTS.md),
now drawn by JSP.

There is also a `make mem` command, which shows how much memory your game
uses; it will come in handy when the game grows.

`make run` also works after a build for the Amstrad CPC: it then starts the
Caprice32 emulator (set `CAP32DIR` to the directory where it is installed).
We will see it in chapter 17.

Congratulations, you have a working game!  Now we can start making it our
own.
