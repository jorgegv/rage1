_[Versión en español](es/TUT130-BUILD128.md)_

# Compile for 128K

Our game is finished and it fits in the 48K Spectrum, so why bother with
the 128K?  Two reasons: memory and sound.  The 128K Spectrum has 128 KB of
RAM in eight banks of 16 KB, and RAGE1 uses the extra banks for the game
screens, for game code and for music, so a 128K game can be much bigger
than a 48K one.  And the 128K has a real sound chip, the AY, which we will
use for music in the [next chapter](TUT140-MUSIC128.md).

The good news is that RAGE1 does the memory banking for us: we only have to
say which screens go together, and build the game for the 128K.

## One game, two machines

In [chapter 2](TUT020-SKELETON.md) we wrote `PLATFORM zx48` in
`game_data/game_config/Game.gdata`, and I said that we would change it
here.  There are two ways to do it:

- If you only want a 128K game, change the line to `PLATFORM zx128`, give
  each screen the `DATASET` line that we will see below, and build the game
  as usual.
- If you want to keep the 48K game, leave `PLATFORM zx48` as it is, and put
  what the 128K version needs in a separate directory, `zx128/`.  Then
  `make build` still builds the 48K game, and `make build PLATFORM=zx128`
  builds the 128K one.

I want both, so I take the second way (and it will come in handy again in
[chapter 17](TUT170-CPC.md), when we port the game to the Amstrad CPC).  The
`zx128` directory of the game has the same layout as the game itself:
`zx128/game_data` and `zx128/game_src`.  When building for the 128K, the
build copies their files over the game's own `game_data` and `game_src`: a
file with a new name is added, and a file with the same path replaces the
game's one.  `make build PLATFORM=zx128` on a `zx48` game needs the
`zx128/game_data` directory, or it stops at once: the game "does not
declare an overlay for platform 'zx128'".  The details are in
"Per-platform overlays" in
[USAGE-OVERVIEW.md](../design/USAGE-OVERVIEW.md); the section talks about the CPC,
but it works the same for `zx128`.

## Every screen needs a dataset

On the 128K, RAGE1 keeps the game screens out of the main memory: the
screens are grouped in _datasets_, and each dataset is compressed and
stored in one of the extra memory banks.  When Marcos goes into a screen
of another dataset, the engine unpacks that dataset into a buffer in the
main memory, where it stays while he moves among its screens.  The
main memory only needs room for one dataset at a time, so the game can
have many more screens.

On the 48K all the screens are in the main memory, so our screens say
nothing about datasets.  On the 128K, every screen needs a `DATASET` line
with the number of its dataset.  We could add the line to each screen in
`game_data/map/`, but then the 48K build would get it too.  Instead, we add
it only for the 128K with a _patch_: a file that changes things that are
already defined.  `PATCH_SCREEN` adds lines to a screen, and its file goes
in a `patches/map` directory:

```
mkdir -p zx128/game_data/patches/map
```

There I created the file `zx128/game_data/patches/map/datasets.gdata`, with
all the screens in dataset 0 for a start:

```
// the 128K stage: every screen in dataset 0
PATCH_SCREEN NAME=Bedroom
	DATASET		0
END_SCREEN

PATCH_SCREEN NAME=Hallway
	DATASET		0
END_SCREEN

PATCH_SCREEN NAME=LivingRoom
	DATASET		0
END_SCREEN

PATCH_SCREEN NAME=Garden
	DATASET		0
END_SCREEN
```

`DATASET` is described in the "SCREEN data" section of
[DATAGEN.md](../design/DATAGEN.md), and the patches in its sections "Patching
automatically generated SCREEN definitions" and "Generalised PATCH
directives".  Our four screens are small and fit in one dataset; in
[chapter 15](TUT150-DATASETS.md) we split them into two, and see why and
when it is worth doing.

If you forget a screen, the build tells you.  This is what I got when I
left out the `Garden` one:

```
SCREEN: build/game_data/map/Garden.gdata, line 2: screen 'Garden' has no numeric DATASET ('home'): on 128K every SCREEN needs DATASET <n>, the 'home' default only applies on 48K
*** 1 errors were found in configuration
```

## Building and running

Now we build for the 128K:

```
make build PLATFORM=zx128
```

The build takes a bit longer than the 48K one, and its output has some new
parts.  These are the most interesting lines:

```
Game Configuration : TidyUp
Build Configuration: 128K
...
Compiling DATASET build/generated/datasets/dataset_0.bin ...
-- dataset_0.bin uncompressed size: 3660 bytes
Compressing DATASET build/generated/datasets/dataset_0.bin ...
-- dataset_0.zx0 compressed size: 1708 bytes
Compiling CODESET build/generated/codesets/codeset_0.bin ...
...
Bank layout:
  Bank 1: DS-0(1708b) - TOTAL: 1708 bytes
  Bank 3: TOTAL: 0 bytes
  Bank 4: RAGE1_RESERVED(4912b) - TOTAL: 4912 bytes
  Bank 6: CS-0(20b) - TOTAL: 20 bytes
  Bank 7: TOTAL: 0 bytes
...
Build completed SUCCESSFULLY
```

Our dataset 0 is compressed to less than half its size, and goes to bank
1 (`DS-0`).  Bank 4 holds RAGE1's own banked code, and bank 6 a codeset
(`CS-0`), which I explain below.  What each bank is for is in "Distribution
of memory banks in 128K mode" in [MEMORY-MAP.md](../design/MEMORY-MAP.md).

The result is now `game-zx128.tap`, for the 128K.  `make run` knows which
machine the last build was for, and starts JNext as a 128K Spectrum
(`jnext --machine 128k game-zx128.tap`, if you run it by hand):

```
make run
```

![Tidy Up! on the 128K Spectrum](img/130-zx128.png)

The game looks just as before, as it should: the difference is inside.

One more thing changed without us doing anything.  The function that
counts the games played, from [chapter 11](TUT110-FUNCTIONS.md), is in
`game_src/codeset_0/` and is declared with `CODESET=0` in `Game.gdata`.  On
the 48K that meant nothing; on the 128K, the function now goes to a memory
bank of its own, a _codeset_.  [Chapter 16](TUT160-CODESETS.md) explains
codesets.

If you are building the tutorial game of the RAGE1 repository, the command
is, in the RAGE1 directory:

```
make build target_game=games/tutorial PLATFORM=zx128
```

Its `zx128/` directory has the final state of chapters 13 to 16, with the
music of the next chapter and the two datasets of chapter 15.
