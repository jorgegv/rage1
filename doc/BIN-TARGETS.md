# The files that a build makes

`BIN_TARGET`, in the game config, says which kinds of file to make from the game (#532):

```
	PLATFORM	zx128
	BIN_TARGET	tap,nex
```

| Platform | Target | File | What it is |
|---|---|---|---|
| `zx48` | `tap` (default) | `game-zx48.tap` | a tape |
| | `nex` | `game-zx48.nex` | a program for the ZX Spectrum Next |
| `zx128` | `tap` (default) | `game-zx128.tap` | a tape |
| | `p3dsk` | `game-zx128-p3dsk.dsk` | a disc for the +3, with files |
| | `vtdsk` | `game-zx128-vtdsk.dsk` | a disc for the +3, without files, read by tracks |
| | `nex` | `game-zx128.nex` | a program for the ZX Spectrum Next |
| `cpc464` | `cdt` (default) | `game-cpc464.cdt` | a tape |
| | `dsk` | `game-cpc464.dsk` | an AMSDOS disc |
| `cpc6128` | `dsk` (default) | `game-cpc6128.dsk` | an AMSDOS disc |
| | `cdt` | `game-cpc6128.cdt` | a tape |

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

## `nex`

A `.nex` file that runs from the browser of the ZX Spectrum Next. It has the memory as the
tape leaves it just before the SUBs run, and a small loader
(`engine/loader-next/loader.asm.in`) that:

- makes the Next a 48K or a 128K, by the platform, at 3.5 MHz: the game runs at the speed
  of the original machine;
- runs the SUBs in the order of the game config, swapping or unpacking them as the tape's
  loader does;
- starts the game.

With a `LOADING_SCREEN` the Next shows it, with a black border, while it loads the rest. `WAIT_ANY_KEY=1`
works as with the tape: the program itself waits for the key.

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
