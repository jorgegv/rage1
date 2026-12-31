# The files that a build makes

`BIN_TARGET`, in the game config, says which kinds of file to make from the game (#532):

```
	PLATFORM	zx128
	BIN_TARGET	tap,nex
```

| Platform  | Target          | File                   | What it is                                       |
|-----------|-----------------|------------------------|--------------------------------------------------|
| `zx48`    | `tap` (default) | `game-zx48.tap`        | a tape                                           |
|           | `nex`           | `game-zx48.nex`        | a program for the ZX Spectrum Next               |
| `zx128`   | `tap` (default) | `game-zx128.tap`       | a tape                                           |
|           | `p3dsk`         | `game-zx128-p3dsk.dsk` | a disc for the +3, with files                    |
|           | `vtdsk`         | `game-zx128-vtdsk.dsk` | a disc for the +3, without files, read by tracks |
|           | `nex`           | `game-zx128.nex`       | a program for the ZX Spectrum Next               |
| `cpc464`  | `cdt` (default) | `game-cpc464.cdt`      | a tape                                           |
|           | `dsk`           | `game-cpc464.dsk`      | an AMSDOS disc                                   |
| `cpc6128` | `dsk` (default) | `game-cpc6128.dsk`     | an AMSDOS disc                                   |
|           | `cdt`           | `game-cpc6128.cdt`     | a tape                                           |

All of them have the same game. A build makes the files of the platform that it builds,
and `make build` in a game copies them to the game directory. A file of an earlier build
that is not in `BIN_TARGET` any more stays there: remove it by hand.

A game for several platforms gives each one its targets in the overlay of the platform:

```
// cpc464/game_data/patches/game_config/cpc464.gdata
PATCH_GAME_CONFIG
	BIN_TARGET	dsk,cdt
	...
```

`make run` starts the first target of the list that the emulator can load, so the
order counts there. `make run BIN_TARGETS=nex` starts another one of them. FUSE
(`make run-fuse`) does not load the `nex`.

## `p3dsk`

A regular disc for the Spectrum +3, with files that `CAT` lists and that can be copied
to another disc. To start the game, choose "Loader" in the menu of the +3.

| File                | What it is                                                               |
|---------------------|--------------------------------------------------------------------------|
| `DISK`              | the BASIC program that "Loader" runs: shows `SCREEN` and starts `LOADER` |
| `SCREEN`            | the loading screen, if the game has one                                  |
| `LOADER`            | the loader, written for this game (`engine/loader-zx128/p3dsk.asm.in`)   |
| `BANK1`, `BANK3`... | the banks                                                                |
| `MAIN`              | the program and the SUBs above it, packed                                |
| `SUB0`, `SUB1`...   | the SUBs below `0x8000`, with their order in the game config             |

The SUBs run as with the tape ([SINGLE-USE-BLOBS.md](SINGLE-USE-BLOBS.md)): after all
is loaded, with the disc drive and +3DOS off, the 48K ROM, bank 0 and interrupts
disabled, and with the program and the other SUBs at their addresses.

If a file is missing or cannot be read, the loader shows `DISC ERROR:` and the name of
the file in the top line of the screen, and stops.

### What fits

The disc has 173K for files, and a 128K game always leaves room there. The limit is
the memory. +3DOS needs bank 7 and the system variables until the last file is read, so
what goes there has to wait in another place, and the program waits packed. These three
together:

- `MAIN`: the program and the SUBs from `0x8184` up, packed with ZX0;
- the contents of bank 7, up to 16,384 bytes;
- what the SUBs have between `0x5B00` and `0x5CB5` (the system variables)

have to fit in 31,744 bytes (`0x8400-0xFFFF`) plus what the SUBs leave free of
`0x5CB6-0x7FFF` (9,034 bytes). The build decides where each thing waits, and
if they do not fit it stops and says how many bytes there are too many. What helps then is
`COMPRESS=1` in a big SUB below `0x8000`, less data in bank 7, or a smaller program. A
game with all its banks full and a program that packs into 15,000 bytes fits.

The build takes some seconds more, to pack the program.

### How it works

`tools/loadertool.pl --p3dsk` makes the plan and writes the loader:

1. The loader turns the RAM disc and the cache of +3DOS off, so banks 1, 3, 4 and 6 are
   free, and reads those banks into their place. The SUBs below `0x8000` too, but for
   what goes over the system variables.
2. `MAIN` goes at the end of bank 0, up to `0xFFFF`. Bank 7 waits after the loader,
   from `0x8400`, and if there is not enough room there, the rest waits among the SUBs.
3. With everything read, +3DOS and the motor go off and what waited is moved. What waits
   in bank 0 cannot be copied straight to bank 7, as both are at `0xC000`: it goes through
   the memory that the first part has left.
4. The program is unpacked over itself: it is written from `0x8184` up, and never reaches
   the packed bytes that are still to be read. A SUB that ends at `0xFFFF` would spoil
   that by a few bytes, which the loader carries apart.
5. The SUBs run and the game starts.

`tools/plus3disc.pl` writes the disc. Two things make it load faster. The sectors of each
track are in the order 1 4 7 2 5 8 3 6 9, as +3DOS is not ready for the next one until two
more have passed. And the loader leaves its first file open, as +3DOS checks the disc again
when it opens a file and no other is open.

## `nex`

A `.nex` file that runs from the browser of the ZX Spectrum Next. It has the memory as the
tape leaves it just before the SUBs run, and a small loader
(`engine/loader-next/loader.asm.in`) that:

- makes the Next a 48K or a 128K, by the platform, at the 3.5 MHz of the original machine.
  The memory contention is not turned on, so the code in contended memory runs a little faster;
- runs the SUBs in the order of the game config, swapping or unpacking them as the tape's
  loader does;
- starts the game.

With a `LOADING_SCREEN` the Next shows it, with a black border, while it loads the rest. `WAIT_ANY_KEY=1`
works as with the tape: the program itself waits for the key.

A SUB cannot count on BASIC's system variables: that memory is zero here.

The build stops if a dataset bank has more than 16384 bytes, if the program or a SUB goes past
`0xFFFF`, or if a SUB is over the loader or the program.

## `vtdsk`

A disc image for the Spectrum +3, that the machine boots by itself ("Loader" in its menu). It
has no files: the disc has a boot sector, a loader made for the game, and the parts of the game one
after the other, each one from the start of a track. The loader
does not use +3DOS nor the memory that +3DOS needs.

```
track 0      boot sector (sector 1) and loader (sectors 2 to 9)
track 1...   loading screen, if there is one
             memory banks, in order
             the start of the program
             the rest of the program
             SUBs, in the order of the game config
```

The limits, that the build checks:

- **39 tracks** of 4608 bytes for the game. Each part takes whole tracks: a bank of 16384 bytes takes
  4. If the game needs more, the build stops and lists the tracks of each part.
- **The SUBs and the loader.** The loader goes from `0x8000` to about `0x8600`, with its stack in the
  96 bytes below it. It is bigger than the tape's one, and a SUB cannot load nor run there. A SUB is loaded in
  whole sectors of 512 bytes, so one below the loader has to leave room for its last
  sector too. (What is after its end is put back.)
- **A free place for the start of the program.** The program starts where the loader is, so its first
  1280 bytes or so wait elsewhere until the end. The tool looks for the lowest free place from `0x5B00` up,
  clear of the SUBs, where they load and where they run, and of the program. If there is none, the build
  stops.

A SUB has 94 bytes of stack. What it uses beyond that goes over what is below: another SUB, or the start of
the program. With the tape it can have more, if the game has few SUBs (see "A SUB runs on that stack" in
[SINGLE-USE-BLOBS.md](SINGLE-USE-BLOBS.md)).

A SUB must not write where the start of the program waits, and it cannot count on BASIC's system
variables: that memory is not BASIC's here.

If the disc cannot be read, the loader stops, with a red border (in track 0) or a magenta one (in the
others). It does not try a sector again.

## `cdt` and `dsk`

The tape and the disc of the CPC builds: "What the build makes" in
[USAGE-OVERVIEW.md](USAGE-OVERVIEW.md), and [CPC-LOADERS.md](CPC-LOADERS.md).
