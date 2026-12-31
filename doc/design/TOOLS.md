# RAGE1 Tools

The tools are in the `tools` directory.  The ones that the author of a game can
use, and the ones that the build runs for the author, are in the
[manual](../manual/18-BUILDING.md#the-tools).  This document has what the manual
leaves out: the documents of each tool, and the tools for working on the engine.

## Tools with their own documents

* `datagen.pl`: [DATAGEN.md](DATAGEN.md)

* `mapgen.pl`: [MAPGEN.md](MAPGEN.md) and [MAPGEN-DESIGN.md](MAPGEN-DESIGN.md)

* `btilegen.pl`: [BTILEGEN.md](BTILEGEN.md)

* `banktool.pl`: lays out the datasets, the codesets, the engine's banked code
  and the cell maps in the memory banks, and writes the binary of each bank
  (`bank_N.bin`), the list of what is in each one (`bank_bins.cfg`), and
  `dataset_info.asm`: the table `dataset_info`, in the main program, that says
  where each dataset is.  See [BANKING-DESIGN.md](BANKING-DESIGN.md).

* `loadertool.pl`: writes the loader of the game, that puts the program, the
  banks and the SUBs where they belong.  See
  [SINGLE-USE-BLOBS.md](SINGLE-USE-BLOBS.md), [BIN-TARGETS.md](BIN-TARGETS.md)
  and [CPC-LOADERS.md](CPC-LOADERS.md).

* `plus3disc.pl`: [BIN-TARGETS.md](BIN-TARGETS.md)

* `dsk-interleave.pl`: puts the sectors of a CPC disc image in the order of
  the CPC's own discs, each track shifted two places from the one before it
  (that shift is ours), so that they load faster, and frees the empty
  entries of its directory.  The CPC builds run it on
  their `.dsk`: see [CPC-LOADERS.md](CPC-LOADERS.md).

* `r1sym.pl`: see [FUSE-DEBUG.md](FUSE-DEBUG.md) for an example of its use.

## Memory reports

`make mem` runs the `mem-summary-*.sh` of the build: `sp1-48`, `sp1-128`,
`jsp-48`, `jsp-128`, `cpc464` or `cpc6128`.  The older reports are still there:
`make mem_main` and `make mem_bank` run `memmap.pl -m`, and `make mem_obj` runs
`r1size.sh`.  `make mem-compare` (`mem-compare.sh`) builds `games/default` and
`games/default_jsp` and compares the memory that SP1 and JSP take.

## Checks that the build runs

| Tool | What it checks |
|---|---|
| `check_banked_code_definitions.pl` | each banked function has its ID, its type, its call macro and its place in the index of the bank |
| `check_mmap_sections.sh` | the sections of the program are all in the memory map of the linker (`mmap*.inc`) |
| `lowmemsym.pl` | the symbols that must be below 0xC000 are there; with `-b`, no bank has SP1 or JSP code |
| `check-zx-map.pl` | the program of a ZX build ends below the data of the sprite library and the stack |
| `check-cpc-flat-map.sh`, `check-cpc-banked-map.sh` | the same for the CPC 464 and the CPC 6128, with their memory maps |
| `check-input-hal-clean.sh`, `check-input-include-guard.sh` | the engine reads the keys and joysticks only through `rage1/input.h`. A game's build does not run them: `make all-test-builds-zx` does, and `make check-input-hal` and `make check-input-includes` |

`generate_banked_function_defs.pl` is not a check: from `etc/rage1-config.yml` it
writes the header with the IDs and call macros of the banked functions, and
`00banked_function_table.asm`, the index at the start of their bank.

## Other tools for working on the engine

| Tool | What it does |
|---|---|
| `binary-compare/binary-compare.sh` | builds games from another commit and from this tree, and compares their binaries byte for byte |
| `ay-music-check.sh` | checks that the Arkos2 player plays a song on the CPC as on the ZX |
| `aytrace.pl` | the writes to the AY chip in a trace of `z88dk-ticks` |
| `cap32-shot.sh` | runs a CPC disc in Caprice32 without a window, and takes a picture of its screen |
| `disasm.sh` | joins the listings of the engine with their final addresses. It needs `lis2addr.pl`, which is not in RAGE1 |
| `map2cdef.pl` | writes the symbols of a map file as C `#define`s |
| `pasmo-to-z88dk.pl` | translates assembler source of Pasmo for z88dk |
| `tiledef-mirror.pl`, `tiledef-rotate.pl` | the part of `tileset-mirror.sh` and `tileset-rotate.sh` that changes the `.tiledef` |
| `xorenc.pl`, `xordec.pl` | replaces each byte of a file by its XOR with the one before it, and back |

These two are not used now:

* `bankscaffoldtool.pl`: an earlier way to put the banks of the CPC 6128 on the
  disc, with the banks of z88dk.

* `r1datalink`: relocates a `.bin` file compiled with a $0000 ORG to any base
  address, using the relocation data output by the compiler.  It was made
  obsolete by the `__orgit` trick by Dom.
