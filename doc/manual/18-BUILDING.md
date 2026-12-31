# Building, running and debugging

[Manual](README.md) · previous: [The Amstrad CPC](17-CPC.md) · next: [All the directives](19-REFERENCE.md)

To *build* a game is to turn its `.gdata` files, images and C code into a file that a ZX or a CPC
can load. You do it with one command, `make build`. This chapter explains that command and the
others, the kinds of file that you can make (`BIN_TARGET`), how to run the game in an emulator, and
how to find out what is wrong when it does not work.

To install what you need, see [the introduction](01-INTRODUCTION.md) and the list in
[REQUIREMENTS.md](../REQUIREMENTS.md).

## In short

In the directory of your game:

```
make build        make the game: game-zx48.tap, for example
make run          start it in an emulator
make mem          see how much memory it takes
```

## Two places to build from

You can type `make` in two directories, and the commands are not all the same:

- **The directory of your game.** It has your `game_data/` and `game_src/`, a copy of RAGE1 in
  `rage1/`, and a `Makefile` of two lines, that you don't need to touch:

  ```
  RAGE1DIR ?= rage1
  include $(RAGE1DIR)/Makefile.game
  ```

- **The directory of RAGE1.** It has the demo games in `games/`, and more commands, for looking
  inside.

If you have no game yet, make one from the RAGE1 directory. You get a small game that works, with
all its files:

```
make new-game target=../mygame
```

The directory must not exist, or must be empty (a `.git` in it is fine). If it is a git repository,
RAGE1 is added to it as a submodule: a copy at a fixed version, that your game remembers. If not, it
is a plain copy.

## Commands in the game's directory

| Command | What it does |
|---|---|
| `make` or `make info` | says the directories of the game and of RAGE1, and the version of RAGE1 |
| `make build` | builds the game for the machine of its `PLATFORM` |
| `make build PLATFORM=cpc464` | builds it for another machine, if the game has an overlay for it ([The Amstrad CPC](17-CPC.md)) |
| `make build-debug` | builds it with the checks for debugging: see [`RAGE1_DEBUG`](#checks-in-a-debug-build-rage1_debug) |
| `make run` | starts the last build in an emulator: JNext for the ZX, Caprice32 for the CPC |
| `make run-fuse` | the same in FUSE (ZX only) |
| `make run-jnext` | the same in JNext (ZX only) |
| `make mem` | the memory that the last build takes ([Memory](16-MEMORY.md)) |

`make build` leaves the game there, with the name of the machine (`game-zx128.tap`...), and what the
build prints in `build.log`. The error messages are not in that file: they are only in the terminal.
The work itself is done inside `rage1/`: your files do not change.

You can add your own commands in a file `Makefile.custom`, beside the `Makefile`. It is read if it
is there:

```
backup:
	tar czf backup.tar.gz game_data game_src
```

(The second line begins with a tab.)

### Another copy of RAGE1

If you have several games and only one RAGE1, or want to try another version, say where it is:

```
make RAGE1DIR=../rage1 build
```

The directories of the game and of RAGE1 cannot have spaces in their names.

## Commands in the RAGE1 directory

`make help` shows them all. (`make` alone does not: it starts to compile, and stops with an error.)
These are the ones that you will use:

| Command | What it does |
|---|---|
| `make build-minimal` | builds the demo game `games/minimal`. There is one for each game: `build-default`, `build-blobs`, `build-tutorial`... |
| `make build-tutorial-zx128`, `make build-minimal_jsp-cpc464`, `make build-minimal_jsp-cpc6128` | a demo game for another machine, if it has the overlay |
| `make build target_game=games/minimal` | the same as `build-minimal`. The directory can be any one, also that of your game |
| `make build target_game=games/minimal_jsp PLATFORM=cpc464` | the same, for another machine |
| `make build` | builds `games/default` |
| `make run`, `make run-fuse`, `make run-jnext` | start the last build |
| `make debug` | starts the last build in FUSE, with its debugger: see [Debugging](#debugging) |
| `make mem` | the memory that the last build takes |
| `make mem_obj` | the size of each compiled file, to find what is big |
| `make mem_main`, `make mem_bank` | the parts ("sections") of the program, and those of the engine's code in a bank |
| `make new-game target=<dir>` | a new game |
| `make clean` | removes what the builds have made |
| `make all-test-builds` | builds the demo games of the ZX, one after another, to see that nothing is broken. It takes long |
| `make all-test-builds-zx`, `make all-test-builds-cpc` | those of the ZX, or those of the CPC, several at once |

To see a demo game, for example:

```
make build-damage_mode
make run
```

Rare ones:

- `make build-zx48`, `build-zx128`, `build-cpc464` and `build-cpc6128`, with `target_game=<dir>`,
  force the machine without looking if the game has an overlay for it. `build48` and `build128` are
  old names of the first two.
- `MAX_PARALLEL_JOBS=<n>` says how many games `all-test-builds-zx` and `all-test-builds-cpc` build
  at once (4 if you don't say), and `BUILD_JOBS=<n>` how many files of each game (4).

### Several builds at the same time

A build uses the RAGE1 directory to work, so you cannot make two at once there. `RAGE1_OUT_DIR`
gives a build a directory of its own:

```
make build target_game=games/minimal RAGE1_OUT_DIR=/tmp/minimal-build
```

RAGE1 is copied there, and all the results are left there. It also works in the directory of a game.
**Give it a new or empty directory**, or one that you already used for this: a build begins by
deleting the results of the one before. Any other directory is refused.

## BIN_TARGET: the kinds of file

`BIN_TARGET`, in the game config, says which files a build makes, one or more:

```
	PLATFORM	zx128
	BIN_TARGET	tap,nex
```

| Argument | Needed? | What it is |
|---|---|---|
| the list | yes | one or more of the targets of the machine, separated by commas |

| `PLATFORM` | Target | File | What it is |
|---|---|---|---|
| `zx48` | `tap` (default) | `game-zx48.tap` | a tape, for any ZX and any emulator |
| | `nex` | `game-zx48.nex` | a program for the ZX Spectrum Next |
| `zx128` | `tap` (default) | `game-zx128.tap` | a tape, for a ZX with 128K |
| | `p3dsk` | `game-zx128-p3dsk.dsk` | a disc for the Spectrum +3, with files |
| | `vtdsk` | `game-zx128-vtdsk.dsk` | a disc for the Spectrum +3, without files, read by tracks |
| | `nex` | `game-zx128.nex` | a program for the ZX Spectrum Next |
| `cpc464` | `cdt` (default) | `game-cpc464.cdt` | a tape |
| | `dsk` | `game-cpc464.dsk` | a disc |
| `cpc6128` | `dsk` (default) | `game-cpc6128.dsk` | a disc |
| | `cdt` | `game-cpc6128.cdt` | a tape |

- Without `BIN_TARGET` you get only the one that says "default".
- Capital or small letters are the same, and a target written twice counts once.
- If there are several `BIN_TARGET` lines, the last one counts, whole. They are not added.
- A target of another machine, or an empty list, is an error. So a game for several machines gives
  each one its `BIN_TARGET` in its overlay:

  ```
  // cpc464/game_data/patches/game_config/cpc464.gdata
  PATCH_GAME_CONFIG
  	BIN_TARGET	dsk,cdt
  END_GAME_CONFIG
  ```

- The first target of the list is the one that `make run` starts.
- If you take a target out of the list, its old file stays in the directory. Remove it by hand, so
  that you don't give an old game to someone.

All the files have the same game. The disc files of the +3 and the Next files are tested in
emulators, not on the real machines.

### Which one?

| You want | Use |
|---|---|
| the ZX game to work everywhere | `tap` |
| it to load fast in a Spectrum +3, and a disc that can be copied file by file | `p3dsk` |
| the same, but the game does not fit in `p3dsk` | `vtdsk` |
| to start it from the browser of a ZX Spectrum Next | `nex` |
| a CPC 464 without a disc drive | `cdt` |
| any CPC with a disc drive | `dsk` |

### `p3dsk`

A normal disc for the Spectrum +3. `CAT` lists its files, and they can be copied to another disc. To
start the game, choose "Loader" in the menu of the +3. It has `DISK` (a small BASIC program),
`SCREEN` (the loading screen, if there is one), `LOADER`, the banks (`BANK1`...), `MAIN` (the
program) and the SUBs (`SUB0`...). If a file is missing or cannot be read, you see `DISC ERROR:` and
its name.

The disc always has room for a 128K game. The limit is the memory, as the machine needs some of it
to read the files. If the game does not fit, the build stops and says how many bytes there are too
many. Then: write `COMPRESS=1` in a big SUB that loads below `0x8000`, put less data in bank 7, make
the program smaller, or use `vtdsk`.

This target makes the build some seconds longer.

### `vtdsk`

A disc for the Spectrum +3 that starts in the same way, but without files: the game is one piece
after the other. Its loader does not need the memory of the +3's system. The build checks its
limits:

- **39 tracks** of 4,608 bytes for the game. Each part of the game takes whole tracks (a full bank
  takes 4). If there are more, the build says what each part takes.
- **The SUBs**: none can load or run where the loader is, from `0x8000` to about `0x8600`. A SUB has
  only 94 bytes of stack.
- **A free place of about 1,280 bytes** from `0x5B00` up, for a part of the program while the rest
  loads.

If the disc cannot be read, the loading stops with a red or a magenta border. It does not try again.

### `nex`

A file for the ZX Spectrum Next. The Next behaves as a 48K or a 128K, at their speed, 3.5 MHz. The
game can go a little faster than on the original, because the Next does not make the slow memory
wait. The loading screen and `WAIT_ANY_KEY` work as on the tape.

### With SUBs

A SUB is a piece of code that runs once, while the game loads ([Memory](16-MEMORY.md)). With `vtdsk`
and `nex` it cannot read the variables of the ZX's BASIC: they are not there.

[BIN-TARGETS.md](../design/BIN-TARGETS.md) has all the details of these files, and how they work
inside. [The Amstrad CPC](17-CPC.md) says how to start a disc or a tape on a CPC.

## What a build leaves

In the directory of the game: the files of its `BIN_TARGET`, and `build.log`.

In the RAGE1 directory (`rage1/`, inside your game):

| File | What it is good for |
|---|---|
| `game-<platform>...` | the same files |
| `main.map` | the address in memory of each function and variable |
| `build/generated/features.h` | the parts of the engine that your game uses, and the palette on a CPC |
| `build/generated/game_data.c` | your `.gdata` files, turned into C |
| `build/generated/packing.txt` | how the cells of the BTiles were packed |
| `build/game_data/`, `build/game_src/` | the files that were built: yours, with those of the overlay over them. Look here if an overlay does not do what you expect |
| `*.c.lis`, beside each `.c` file | the assembly code of each line of C |

The next build deletes them. Never change a file in `build/`: change yours.

## Running the game

`make run` starts the last build, of any game, in the emulator of its machine.

### JNext (ZX)

[JNext](https://www.jnext.es) must be in your `PATH`. `make run` chooses the machine: 48K, 128K, +3
for a disc, or Next for a `nex`.

```
make run
make run BIN_TARGETS=nex
make run JNEXT="jnext --speed 200 --joy1-source keys"
```

- `BIN_TARGETS=<target>`: starts that file, and not the first of the list.
- `JNEXT=<command>`: another JNext, or one with options. `--speed` is the speed (100 is the normal
  one), and `--joy1-source keys` makes the arrow keys and space a Kempston joystick. `jnext --help`
  lists the rest.
- `JNEXT_SD_CARD=<file>`: the SD card image of the Next. Without it, JNext uses its own.

### FUSE (ZX)

`make run-fuse` starts it in FUSE. It loads tapes and discs, but not a `nex`. `FUSE_RUN_OPTS` gives
it other options. They take the place of the normal one, that chooses the machine:

```
make run-fuse FUSE_RUN_OPTS="--machine 48 --graphics-filter 2x"
```

### Caprice32 (CPC)

`make run` starts Caprice32 as a CPC 464 or a CPC 6128, and types the command that loads the game. A
tape takes minutes, as on the real machine: press F9 to let the emulator go as fast as it can, and
F9 again when the game starts.

It does not look for the emulator in your `PATH`, but in the directory `~/src/cpc/caprice32`, that
must have the program `cap32` and its file `cap32.cfg`. If yours are in another place, say it:

```
make run CAP32=/usr/local/bin/cap32 CAP32DIR=/etc
```

`CAP32` is the program, and `CAP32DIR` the directory of `cap32.cfg`.

## Debugging

What to do when the game builds but does not do what it should. Begin with the first ones: they need
no knowledge of the machine.

### Texts on the screen: DEBUG_AREA and debug_out()

`DEBUG_AREA` ([The game configuration](04-GAME-CONFIG.md)) is a part of the screen for your
messages:

```
	DEBUG_AREA	TOP=0 LEFT=1 BOTTOM=0 RIGHT=15
```

Then print in it from your code. This is from `games/damage_mode`, that shows the health of the
hero:

```c
#include "rage1/debug.h"
#include "rage1/game_state.h"

void my_hero_display_health( void ) {
    debug_out( "\nH:" ); debug_out( i8toa( game_state.hero.health.health_amount ) );
}
```

| Function | What it does |
|---|---|
| `debug_out( text )` | prints the text after the one before. If it begins with `\n`, it first clears the area and goes to its start |
| `i8toa( n )` | the text of a number from 0 to 255, with 3 digits |
| `itohex( n )` | the text of a number from 0 to 65535, with 4 hexadecimal digits |
| `debug_flush()` | shows at once what is printed. The game loop does it in each turn; you need it in a function that takes long |
| `debug_waitkey()` | waits for a key |

- `i8toa()` and `itohex()` write in the same place. Print the first text before you ask for the
  second.
- When you don't need the messages any more, remove the calls and then the `DEBUG_AREA`. With calls
  and without the area, the game does not compile.

### Checks in a debug build: RAGE1_DEBUG

`DEBUG_ASSERT` checks something that must always be true. If it is false, the game stops there, and
its border flashes black and yellow:

```c
DEBUG_ASSERT( game_state.hero.health.health_amount < 200, PANIC_GENERIC );
```

The second argument is a number of 8 bits that says which check it was: `PANIC_GENERIC` (`0x40`) or
one of yours. Look for it with the debugger of the emulator: at the address `0xFFFF` on the ZX, or
in the variable `debug_panic_code` on the CPC. The engine has checks too: `PANIC_SPRITE_IS_NULL`
(`0x41`) says that there are no more sprites.

The checks are only in a debug build. In a normal one they are not there, and take no memory:

```
make build-debug                  in the directory of the game
make build RAGE1_DEBUG=1          in that of RAGE1
```

A debug build needs a `DEBUG_AREA` in the game config.

`debug_panic( code )` stops the game in the same way, in any build. It needs the `DEBUG_AREA` too.

### Stopping at a function: make debug

(ZX only.) `make debug`, in the RAGE1 directory, starts the last build in FUSE with *breakpoints*:
places where the game stops and the debugger opens. They are in the file `debug_script.cfg` of the
RAGE1 directory:

```
# stop at the start of the program
br {_main}
# and 12 bytes after
br {_main+0x0c}
# at an address
br $8184
```

- `br` is a command of FUSE's debugger. You can write any of its commands.
- `{_name}` becomes the address of a function or a variable, that is taken from `main.map`. The name
  is that of C with a `_` before it. You can add or subtract a number: `{_main+12}`, `{_main+0x0c}`
  or `{_main-$2f}`.
- `#` begins a comment.
- To stop in the middle of a function, open the `.c.lis` file beside its source. The numbers at the
  left are the bytes from the start of the file: subtract that of the start of your function.
- If the name is not in the game, there is a message (`Use of uninitialized value`) and the address
  is wrong.

`make debug` is not in the `Makefile` of a game. Use `make -C rage1 debug`, that reads
`rage1/debug_script.cfg`. Or write your own in `Makefile.custom`, to have the script with your game:

```
debug:
	fuse --machine 48 game-zx48.tap --debugger-command "$$(rage1/tools/r1sym.pl -m rage1/main.map < debug_script.cfg)"
```

JNext has a debugger too, that can read `main.map`: see `jnext --help`.

### The map file

`main.map` has a line for each function and variable, with its address. Use it when the emulator
says an address and you want to know what is there. `rage1/tools/map.sh rage1/main.map` shows it in
the order of the addresses, without the names that don't matter.

### If something is not on the screen

| Look at | To know |
|---|---|
| `build/game_data/` | if your file was read, and if an overlay took its place |
| `build/generated/game_data.c` | what the build understood. Search for the name of your screen or enemy |
| `build/generated/features.h` | if the engine has the part that you need |
| `make mem` | if the game is close to the end of the memory |

## The game's own engine configuration: rage1-config.yml

`etc/rage1-config.yml`, in RAGE1, has the addresses and the banks that the engine uses. Most games
never touch it. If yours needs another value, don't change that file: write a `rage1-config.yml` in
the directory of your game, beside `game_data/`, with only what changes. This one gives a 128K ZX
game more room for its datasets ([Memory](16-MEMORY.md)):

```
interrupts:
  zx128:
    iv_table_addr: 0x8C00
    isr_vector_byte: 0x8D
    isr_vector_address: 0x8D8D
    base_code_address: 0x8D90
```

- The rest is taken from the engine's file. A value or a list of yours takes the place of the
  engine's one.
- One file is enough for all the machines, as the values are separate for each one: `zx128`,
  `cpc-flat` (the CPC 464) and `cpc-banked` (the CPC 6128). An overlay cannot have one.
- What you can change: the four values above, the banks for datasets and codesets (`banking`) and
  the addresses of the memory of the CPC (`memory_map`). The comments of the engine's file explain
  each one. `banked_functions` is the engine's own, and cannot be changed.
- The build stops if a name does not exist in the engine's file, if a value is empty, is not a
  number or is of another kind, or if the four values above do not agree with each other. The other
  values are not checked, so change them with care.

[MEMORY-MAP.md](../design/MEMORY-MAP.md) says which values of `interrupts` are good, and why.

## Moving a game to a newer RAGE1

Your game remembers the version of RAGE1 that it uses, and never changes it by itself. To change it:

1. Read `CHANGELOG.md`, in RAGE1, from your version up to the new one. It says what you must change
   in your files.
2. In the directory of the game, get the new version. `<tag>` is its name; `git -C rage1 tag` lists
   them, after the first command:

   ```
   git -C rage1 fetch --tags
   git -C rage1 checkout <tag>
   git -C rage1 submodule update --init --recursive
   ```

3. Build and try the game: `make build`, `make run`.
4. If all is well, save the change in your game:

   ```
   git add rage1
   git commit -m "Build with RAGE1 <tag>"
   ```

To go back, do the same with the old `<tag>`.

Two changes that old games find:

- After 0.7.5, the names of the files have the machine in them: `game.tap` is now `game-zx48.tap`.
  Change your scripts and your `.gitignore`, and remove the old files. A CPC game that wants the
  disc and the tape must say `BIN_TARGET dsk,cdt`.
- From 0.7.7, `ACTIVE` and `CAN_CHANGE_STATE` go together, both or none, and `CPC_COLOR_MAP` is
  a line of the game configuration, not a block.

If the game is from 0.6.0 or before, its `Makefile` is a long one, and must be changed for the two
lines [above](#two-places-to-build-from). Follow the steps of "Migrating a game created with an
older RAGE1" in [USAGE-OVERVIEW.md](../design/USAGE-OVERVIEW.md).

When you copy your game to another computer with git, get RAGE1 with it:

```
git clone --recursive <address of your game>
```

### The version of z88dk

z88dk is the C compiler. Each RAGE1 is tested with one version of it, that `etc/z88dk-version` says.
If yours is another one, `make build` in a game shows a warning and goes on. The game will most
likely work, but it can be bigger or smaller, or not fit.

## The tools

They are in the `tools/` directory of RAGE1 (`rage1/tools/` from your game). The build runs some of
them for you.

**For making your data**

| Tool | What it does |
|---|---|
| `mapgen.pl` | makes the screens from a PNG with the whole map: see [MAPGEN](15-MAPGEN.md) |
| `btilegen.pl <png>...` | makes BTiles from a PNG with many tiles and the `.tiledef` file beside it, that says where each one is ([BTILEGEN.md](../design/BTILEGEN.md)) |
| `tileset-mirror.sh -h\|-v <png>` | mirrors a PNG of tiles and its `.tiledef` |
| `tileset-rotate.sh -r\|-l <png>` | turns them to the right or to the left |
| `itemgen.pl` | makes the patches that put items on the screens, and take them when the hero arrives at a place, from a list of one line for each item. The start of the file explains it |
| `inverse.pl <file>` | turns on the pixels that are off in the `PIXELS` and `MASK` lines, and the other way round. The result is on the terminal |
| `vmirror.pl <file>` | mirrors those lines: left becomes right |
| `png2scr.pl <png>` | turns a PNG of 256x192 into a ZX screen (`.scr`) |
| `png2cpcscr.pl` | the same for a CPC. You don't need it for `LOADING_SCREEN`: the build does it |
| `ZX-Spectrum.gpl`, `ZXBlue7.gpl`, `ZXYellow7.gpl` | palettes for GIMP |

**For looking at a build**

| Tool | What it does |
|---|---|
| `memmap.pl -m <map>` | the sections of a program, their addresses and sizes. `-s` lists all its names. `make mem` is easier to read |
| `map.sh <map>` | the names of a map file, in the order of the addresses |
| `r1size.sh` | the size of each compiled file (`make mem_obj`) |
| `r1sym.pl -m <map>` | changes `{_name}` for its address in the text that it gets |
| `dsinfo.sh` | what each dataset has, in bytes (`zx128`) |
| `dsopt.pl [-p] [-n <screens>] <report>` | proposes how to share the screens among the datasets, `<screens>` in each (5 if you don't say), so that they repeat fewer BTiles. It reads the report that MAPGEN writes with `--generate-btile-report <file>`. With `-p` it writes the patches |
| `tapdump.pl <tap>` | the blocks of a tape |

**The ones that the build uses**

| Tool | What it does |
|---|---|
| `datagen.pl` | reads the `.gdata` files and writes the C code. All the messages about your data are from it |
| `detect-platform.sh` | finds the machine of the game |
| `merge-config.pl` | joins your `rage1-config.yml` and that of the engine |
| `banktool.pl` | puts the datasets and the codesets in the banks |
| `loadertool.pl` | writes the loader |
| `plus3disc.pl`, `dsk-interleave.pl` | write the discs of the +3 and put in order those of the CPC |

The other files of the directory are for those who work on the engine.
[TOOLS.md](../design/TOOLS.md) has more about some of these.

## Common mistakes

When a build fails, look for the **first** error: the rest often come from it. It is in the terminal,
not in `build.log`. If it names a `.gdata` file and a line, look there first.

| Message or symptom | Why | What to do |
|---|---|---|
| `A config file must be specified...` after `make` | `make` alone, in the RAGE1 directory | `make help`, or `make build-minimal` |
| `does not declare a PLATFORM` | there is no `PLATFORM` in `game_data/game_config/` | write it in the game config |
| `unknown platform '...' (accepted: zx48, zx128, cpc464, cpc6128)` | a name that is not one of them, as `cpc` or `48` | use one of the four |
| `does not declare an overlay for platform '...'` | you ask for a machine that the game has nothing for | make `<platform>/game_data/` in the game, even if it is empty |
| `no JSP sources in external/jsp ...: run 'git submodule update --init'` | RAGE1 was copied without its submodules | `git -C rage1 submodule update --init --recursive` |
| `external/jsp is at commit ..., but this RAGE1 records JSP ...` | you changed the version of RAGE1, but not its submodules | the same command |
| `WARNING: z88dk commit ... is installed, but this RAGE1 version expects ...` | another version of the compiler | the build goes on. If it fails, install the version that it says |
| `2cdt: command not found` | the program that makes the CPC tapes is not installed | install it, or write only `dsk` in `BIN_TARGET` |
| `'...' is not a target of platform ...` | a `BIN_TARGET` of another machine | see the [table](#bin_target-the-kinds-of-file) |
| `the main binary ends at $..., ... bytes into ...` | the program does not fit in the memory | [Memory](16-MEMORY.md) |
| `dataset_0.bin size (...) is greater than ... bytes` | too many screens, or too many different BTiles, in one dataset | move screens to another dataset, or try `SCREEN_STORE CELLMAP` |
| `these symbols must be below $C000` | the program is so big that a part of it is where the banks go | make the program smaller, or move functions to a codeset |
| `undefined symbol: __malloc_heap` | your code calls `malloc()`, and with JSP there is none | use a fixed array |
| `undefined symbol: _...` | you call a function that does not exist, or a part of the engine that the game has not | look at the name, without its first `_`. See also `features.h` |
| `undefined symbol: _debug_panic` in a debug build | there is no `DEBUG_AREA` | add it |
| `__DEBUG_AREA_should_be_defined_when_usng_debug_out__` | there is a `debug_out()`, and no `DEBUG_AREA` | add the area, or remove the call |
| `LOADING_SCREEN must be exactly 6912 bytes long` | the file of `SCR=` is not a ZX screen | make it again, or use `PNG=` |
| `there is no build to run: run 'make build' first` | you ran `make run` before the first build, or after `make clean` | `make build` |
| `FUSE cannot load what the last build makes` | the game only makes a `nex` | add `tap` to `BIN_TARGET`, or `make run` |
| `Existing game directory ... found, won't overwrite!` | the directory for `make new-game` has files | choose another one |
| `RAGE1_OUT_DIR ... is not empty and was not made by RAGE1_OUT_DIR` | the directory has other files | give a new one |
| The game that starts is not the last one | `make run` in the RAGE1 directory starts the last game built there. Or the file is an old one, that is no longer in `BIN_TARGET` | build again, and remove the old files |
| A change in an image or a `.gdata` file is not seen | the file is replaced by one of the overlay | look in `rage1/build/game_data/` |

## See also

- Demo games: all of them build with `make build-<name>`. `games/default` and `games/damage_mode`
  have a `DEBUG_AREA`, and `games/minimal_jsp` and `games/default_jsp` have overlays for the two
  CPCs.
- [What a game is made of](02-GAME-LAYOUT.md), [Memory](16-MEMORY.md) and
  [The Amstrad CPC](17-CPC.md).
- [BIN-TARGETS.md](../design/BIN-TARGETS.md), [USAGE-OVERVIEW.md](../design/USAGE-OVERVIEW.md),
  [FUSE-DEBUG.md](../design/FUSE-DEBUG.md) and [TOOLS.md](../design/TOOLS.md).
