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

## `cdt` and `dsk`

The tape and the disc of the CPC builds: "What the build makes" in
[USAGE-OVERVIEW.md](USAGE-OVERVIEW.md), and [CPC-LOADERS.md](CPC-LOADERS.md).
