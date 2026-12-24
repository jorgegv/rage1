# RAGE1 Amstrad CPC memory maps

Reference for the two CPC targets RAGE1 builds:

- **cpc-flat** — CPC 464/664 (and 6128 without banking): one flat 64 KB RAM, no
  bank switching.
- **cpc-banked** — CPC 6128, memory map S: the 64 KB expansion RAM is bank
  switched into the `0x4000` window, which is also the screen.

Games are built for cpc-flat (`PLATFORM cpc464`). Banking on the CPC 6128
(`PLATFORM cpc6128`, cpc-banked) is phase 5 of `doc/MULTIPLATFORM-PLAN.md`:
`make build` builds it (#413); it runs RAGE1's banked test game
(`games/cpc-banked-test`, #412), the cpc6128 build of `games/default_jsp`
(#413) and those of the other 128K test games (#414). How to build and run
a CPC game:
`doc/USAGE-OVERVIEW.md`, "Building for the Amstrad CPC".

Both targets run a RAGE1-owned IM1 interrupt at `0x0038` (no firmware ISR)
and render with the **JSP** sprite library (not SP1); cpc-banked draws on
its `0x4000` screen with JSP v0.4.2's build-time screen base
(jorgegv/jsp#31). All addresses below are
sourced from the build: both from `etc/rage1-config.yml`, read with Perl YAML
(cpc-banked: `memory_map.cpc-banked`; cpc-flat: `memory_map.cpc-flat`) + `external/jsp/include/jsp_config.h` (the
`JSP_TARGET_CPC` table block, `JSP_CPC_*_ADDR`).

Region names used throughout the CPC bring-up project:

| Name         | Meaning                                                                   |
|--------------|---------------------------------------------------------------------------|
| **JSPBUF**   | The five JSP data tables (BAT, FTT, DTT, BTT, ROTTBL) — one block.        |
| **DSBUF**    | Dataset decompress buffer — datasets dzx0-decompress here in place.       |
| swap window  | The `0x4000-0x7FFF` 16 KB region the Gate Array bank-switches.            |
| RAM0..RAM7   | Physical 16 KB CPC RAM banks (RAM0-3 = base 64 KB, RAM4-7 = expansion).   |
| page A/B/C/D | The four Z80 16 KB slots: A `0x0000`, B `0x4000`, C `0x8000`, D `0xC000`. |

---

## cpc-flat (CPC 464/664) — flat 64 KB, no banking: map F3

Map F3 of `doc/MULTIPLATFORM-PLAN.md` §5.1 (#382): map F2, the default
since #367 (map F1, #340, with the program from `0x0200` instead of
z88dk's default `0x1200`, 4 KB more for the program), with JSP's tables
packed for the game's mode (JSP v0.4.0, #369) and the stack right below
them. Since #369 every cpc-flat build packs JSP's tables, so F2 and F3 are
the same map, and F1 differs from it only in the code origin. Since #456
the program starts at `0x0100` (256 bytes more), and in `CPC_MODE 2` the
stack is below it, at `0x0040-0x00FF` (256 bytes more again, below); since
#459 the stack is there in every mode. AMSDOS
loads it with `RUN"GAME.` on a CPC 464 and a 6128 (checked in Caprice32,
#367, and again for F3 in #382, with the code from `0x0200`; from
`0x0100` on a CPC 464, #456: `C-minimal_jsp_cpc_mode2-cpc464-boot`, and
through the loading screen stage `C-loadscreen_cpc-cpc464-boot`). `RUN"` loads it from the tape
too, at `0x0200`, at `0x0100` (#456) and at `0x1200` (map F1), on a CPC 464 without a disc
drive (checked in Caprice32, #380; tier C keeps
`C-minimal_jsp-cpc464-boottape`, #437). A game with a loading screen (#381) starts with the
loading screen stage, loaded at `loadscreen_org` (`0x0040`), which loads
the program (and, with `WAIT_ANY_KEY`, waits for a key before it runs it,
#436); the build checks that the stage ends at or below the code
origin. `make ... CPC_CRT_ORG_CODE=0x1200`
builds map F1, the same map with the program from `0x1200`; tier C keeps
it tested (`C-minimal_jsp-cpc464-f1`). Its
numbers are in `etc/rage1-config.yml`, `memory_map.cpc-flat`, except the
start of JSP's tables: JSP packs them for the built mode, and
`Makefile.common` takes their start from JSP (`JSP_CPC_DATA_START`,
evaluated for the game's `CPC_MODE` with the host preprocessor). The stack
top is `low_stack_top` (`0x0100`) in every mode (`CPC_STACK_TOP` in
`Makefile-cpc-flat`; mode 2 since #456, the other modes since #459; before
#459 it was the start of JSP's tables). `Makefile-cpc-flat`
passes the code origin and the stack top to z88dk, and checks the link map
against them (`tools/check-cpc-flat-map.sh`, which reads the stack top as
`REGISTER_SP` in the map); `make mem` reports it
(`tools/mem-summary-cpc464.sh`). Both ROMs off after boot. AMSDOS loads
the program's code and data; the bss is not loaded (#457): it is linked at
its usual address, right after the data, but into a file of its own, and
z88dk's startup clears it (`crt0_init`) after its last firmware call, so it
may go on past `load_limit` (checked in Caprice32 on a CPC 464 with a bss
crossing `load_limit`, #457, and with the stack below the program in every
mode by `C-minimal_jsp_cpc_mode1-cpc464-boot`,
`C-minimal_jsp_cpc_mode0-cpc464-boot`, `C-minimal_jsp_cpc_mode2-cpc464-boot`,
`C-minimal_jsp-cpc464-boottape` and `C-loadscreen_cpc-cpc464-boot`, #459). No firmware call is made after the startup
moves the stack (z88dk's CPC startup makes its firmware calls before it).

The map in `CPC_MODE` `1_MONO` and `1` (JSP packs the same block for both;
`1_IMASK` adds its 256-byte mask table to the block, which then starts 256
bytes lower, at `0xAFB3`; mode 2's block, `CPC_MODE 2`,
#430, is 4,173 bytes larger and starts at `0xA066`; mode 0's, `CPC_MODE 0`,
#431, is 2,074 bytes smaller and starts at `0xB8CD`, and `0_IMASK`'s, #432,
with the mask table, at `0xB7CD`):

```
0x0000 ┌────────────────────────────────────────────────┐
       │ Z80 RST vectors; 0x0038 = IM1 -> rage1_cpc_isr │      64 bytes
0x0040 ├────────────────────────────────────────────────┤
       │ stack, grows DOWN from 0x0100 (#459)           │     192 bytes (low_stack_size)
0x0100 ├────────────────────────────────────────────────┤  crt_org_code = low_stack_top
       │ program: code + rodata + data (loaded), bss    │
       │  ... free ...                                  │  42,492 bytes in all
0xA6FC ├────────────────────────────────────────────────┤  load_limit
       │  bss only (not loaded, #457), then free        │   2,487 bytes
0xB0B3 ├────────────────────────────────────────────────┤  JSP block start
       │ JSP v0.4.0 tables (include/jsp_config.h):      │   3,917 bytes
       │   BTT    0xB0B3-0xB882                         │
       │   FTT    0xB883-0xB8FF                         │
       │   DTT    0xB983-0xB9FF                         │
       │   ROTTBL 0xBA00-0xBFFF                         │
0xC000 ├────────────────────────────────────────────────┤
       │ SCREEN RAM (CRTC)                              │  16,384 bytes
0xFFFF └────────────────────────────────────────────────┘
```

| Range           | Contents                                                       |
|-----------------|----------------------------------------------------------------|
| `0x0000-0x003F` | Z80 restart/IM1 vectors. `0x0038` = `jp rage1_cpc_isr`.        |
| `0x0040-0x00FF` | The stack, 192 bytes down from `0x0100`, in every mode (#456 mode 2, #459); its guard word at `0x003E-0x003F` (map F1 leaves `0x0100-0x11FF` unused). |
| `0x0100-…`      | The program, contiguous from `crt_org_code` (`0x1200` in F1).  |
| `…-0xA6FB`      | Free, up to `load_limit`, where the loaded image must end.     |
| `0xA6FC-0xB0B2` | AMSDOS's RAM while loading: only the bss can use it (#457, #459). |
| `0xB0B3-0xBFFF` | JSP's tables, packed for Mode 1 (3,917 bytes).                 |
| `0xC000-0xFFFF` | Screen RAM.                                                    |

The size of each region in every `CPC_MODE`, in bytes (map F3; the RST
vectors, 64, the stack at `0x0040-0x00FF`, 192, and the screen, 16,384,
are the same in every mode). The loaded image (code and data) can grow up
to `load_limit`, and in mode 2 up to JSP's tables; the whole program, the
bss included, up to JSP's tables (#457, #459). "Above `load_limit`" is the
RAM from `load_limit` up to JSP's tables, which only the bss can use. A
game gains from it as much of its bss as fits there: the program can grow
until its image reaches `load_limit` or its bss JSP's tables, whichever
comes first. Before #456 the program started at `0x0200` (256 bytes less
in every mode) and the mode 2 stack was the 256 bytes below JSP's tables
(512 bytes less in mode 2: 42,236 and 40,294); before #457 the bss was
loaded, so the whole program had to end at `load_limit`; before #459 the
stack was the 256 bytes below JSP's tables in the modes but 2, so the
bss had 256 bytes less above `load_limit` there:

| `CPC_MODE` | JSP's tables from | Loaded image max (from `0x0100`) | Program max, with the bss | Above `load_limit` (bss only) | Stack | JSP's tables |
|---|---|---|---|---|---|---|
| `1_MONO`, `1` | `0xB0B3` | 42,492 (up to `load_limit`) | 44,979 (up to JSP's tables) | 2,487 | 192, `0x0040-0x00FF` | 3,917 |
| `1_IMASK` | `0xAFB3` | 42,492 (up to `load_limit`) | 44,723 (up to JSP's tables) | 2,231 | 192, `0x0040-0x00FF` | 4,173 |
| `0` | `0xB8CD` | 42,492 (up to `load_limit`) | 47,053 (up to JSP's tables) | 4,561 | 192, `0x0040-0x00FF` | 1,843 |
| `0_IMASK` | `0xB7CD` | 42,492 (up to `load_limit`) | 46,797 (up to JSP's tables) | 4,305 | 192, `0x0040-0x00FF` | 2,099 |
| `2` | `0xA066` | 40,806 (up to JSP's tables) | 40,806 (up to JSP's tables) | none | 192, `0x0040-0x00FF` | 8,090 |

What the demo games gained, from `make mem` (z88dk 2.4, JSP v0.4.4; the
z88dk 2.5 figures are in `doc/USAGE-OVERVIEW.md`, #271): the loaded image
and the room left (`FREE`) built for #456, with the bss loaded and the
stack below JSP's tables but in mode 2, and now. The image is smaller by
the bss; `FREE` grows by as much of the bss as fits above `load_limit`
(#457), and by up to 256 bytes more where the bss is larger than that
(#459); the stack's guard word, which every mode checks since #459, takes
22 bytes of code, so a game whose bss fits above `load_limit`
(`minimal_jsp_cpc_mode0`) has 22 bytes less than with #457 alone:

| Game (`CPC_MODE`) | bss | Image before / now | `FREE` before / now |
|---|---|---|---|
| `minimal_jsp` (`1_MONO`) | 2,001 | 23,023 / 21,045 | 19,469 / 21,447 |
| `minimal_jsp_cpc_mode1` (`1`) | 2,768 | 23,878 / 21,133 | 18,614 / 21,078 |
| `default_jsp` (`1_IMASK`) | 3,573 | 41,759 / 38,209 | 733 / 2,941 |
| `minimal_jsp_cpc_mode0` (`0`) | 4,164 | 26,652 / 22,511 | 15,840 / 19,981 |
| `minimal_jsp_cpc_mode0_imask` (`0_IMASK`) | 4,164 | 25,047 / 20,906 | 17,445 / 21,586 |
| `minimal_jsp_cpc_mode2` (`2`) | 2,126 | 21,670 / 19,532 | 19,136 / 19,148 |

The build fails if the program (its bss) reaches JSP's tables, or its
loaded image (code and data, up to `__BSS_head`) reaches `load_limit`
(`0xA6FC`, where the firmware's and AMSDOS's RAM starts), or the stack
leaves less than its 192 bytes above `0x0040`, or its top is above the
code origin (#461). `0xA6FC` was measured in Caprice32 (CPC
464, AMSDOS, #377): `0xA6FC-0xA6FF` hold firmware data (AMSDOS's ROM
number, 7, at `0xA6FE`), AMSDOS's workspace starts at `0xA700` (the pointer
at `0xBE7D`), where z88dk's startup reads the drive number right after the
load, and AMSDOS refuses an image ending at `0xA740` or above (`*** PROGRAM
LOAD FAILED ***`). In `1_MONO`, `1`, `1_IMASK`, `0` and `0_IMASK` `load_limit` bounds the
loaded image, and the RAM above it is left to the bss (#457). In `2`
JSP's tables start at `0xA066`, below `load_limit`, and the program,
image and bss, can grow up to them, to `0xA065`. The stack is below the
program in every mode (mode 2 since #456, where 256 bytes of stack below
JSP's tables would take the program's room; the other modes since #459,
where they would take RAM above `load_limit` that the bss can use), 192
bytes (`low_stack_size`) down from `0x0100` (`low_stack_top`), as on map
S, with the same guard word at `0x003E-0x003F` (`init_interrupts()` writes
it, the 50 Hz tick checks it and stops the machine with a red border if
the stack has overwritten it). 192 bytes were measured enough on map S
(#415, below); the cpc464 builds have not been measured. While the lower
ROM is paged in to copy its font, `0x0000-0x3FFF` reads the ROM, the
stack and maybe the program included: so `gfx_init()` copies the copy
code to the start of JSP's tables (`JSP_CPC_DATA_START`, above `0x4000`
in every mode; the build stops with an `#error` if they start below it)
and runs it there before `jsp_init()` clears them, and it touches no stack
while the ROM is in (`engine/src/gfx_jsp.c`, #459;
before, mode 2 ran it from the unused screen bytes at `0xC7D0-0xC7FF`,
#456, and the other modes from the stack). There
is no heap: z88dk's classic CPC startup puts its heap limit
(`0xA600`) and its floating point accumulator (`0xA680`) at fixed addresses,
in the program image or JSP's block depending on the mode and the program
size, and its floats call the firmware, which JSP's block overwrites; so a
CPC game must not use `malloc` nor floats, and neither links (no heap, no
maths library).

Every CPC game has JSP (#405), so every cpc-flat build sets the stack top
at `REGISTER_SP`; the map check and `make mem` fail on a map without it.
A stack top at or below the code origin is the stack below the program
(every build since #459); the map check and `make mem` then take JSP's
tables from `_jsp_btt`.

### Where each value comes from

| Value | Source |
|---|---|
| Code origin `0x0100` (F3; `0x0200` in F2 and before #456) | `memory_map.cpc-flat.crt_org_code` in `etc/rage1-config.yml`; `CPC_CRT_ORG_CODE=<addr>` on the `make` command line takes its place (`MM_CRT_ORG_CODE`, `Makefile-cpc-flat`). `Makefile-cpc-flat` refuses an origin below `0x0100` (`CPC_CRT_ORG_CODE_MIN`, `low_stack_top`; `0x0040` before #461), or one that is not a number: the program would overwrite the stack, the RST vectors and the jump at `0x0038` (#393, #461) |
| The stack top `0x0100`, 192 bytes, the guard word at `0x003E` | `memory_map.cpc-flat.low_stack_top` and `low_stack_size`; `Makefile-cpc-flat` uses them in every mode (`CPC_STACK_TOP`, passed to z88dk as `REGISTER_SP` by `Makefile.common`; mode 2 since #456, the other modes since #459), and passes the guard word's address, two bytes below the stack, as `CPC_STACK_GUARD_ADDRESS` |
| `load_limit` `0xA6FC`, the end of the loaded image | `memory_map.cpc-flat.load_limit` (measured in Caprice32, #377); the map check bounds the image, `__BSS_head` in `main.map`, by it (#457) |
| The bss not loaded (#457) | `-pragma-define:__crt_org_bss=-1` on the disc image's `zcc` line in `Makefile-cpc-flat`: z88dk's `crt/classic/crt_section_bss.inc` then gives the bss section `org -1` (a new binary at the next address: `game_BSS.bin`, which nothing packages) and starts it with a zero byte; the startup clears `__BSS_head` to `__BSS_END_tail` (`crt0_init`, `crt_initialise_bss.inc`) after its firmware calls |
| JSP's tables from `0xB0B3` (`1_MONO` and `1`), `0xAFB3` (`1_IMASK`), `0xB8CD` (`0`), `0xB7CD` (`0_IMASK`), `0xA066` (`2`) | `JSP_CPC_DATA_START` in `external/jsp/include/jsp_config.h`, evaluated by `Makefile.common` for the game's `CPC_MODE` (before #459 also the stack top, passed to z88dk as `REGISTER_SP`, but in mode 2) |
| JSP's tables | `JSP_CPC_*_ADDR` in `external/jsp/include/jsp_config.h`; their addresses are `_jsp_btt`, `_jsp_ftt`, `_jsp_dtt`, `_jsp_rottbl` in `main.map` |
| `jp rage1_cpc_isr` at `0x0038` | written by `init_interrupts()` (`engine/src/interrupts.c`); `CRT_DISABLE_FIRMWARE_ISR` in `zpragma-cpc-flat.inc` keeps the firmware's handler out |
| Screen at `0xC000` | fixed in JSP's CPC code (`external/jsp/lib/cpc`) |

### Map F1

`make build ... CPC_CRT_ORG_CODE=0x1200` builds map F1: the same map with
the program from `0x1200`, z88dk's default origin. Everything else is the
same, JSP's packed tables included, and the program has 4,352 bytes less
room below `load_limit` (4,096 before #456, with F3 from `0x0200`); F1
keeps the stack below the program, at `0x0040-0x00FF`, as F3. F3 is the default (decision D25 made F2, the code
origin, the default; since JSP v0.4.0 its tables are packed, which makes it
F3); F1 stays selectable, and tier C keeps it tested
(`C-minimal_jsp-cpc464-f1`).

### Map F3 against map F1

`make mem` for two CPC 464 games (#382; JSP v0.4.2), in map F3 (the
default) and F1 (`CPC_CRT_ORG_CODE=0x1200`). The columns "as planned" are
computed, not built: the maps of plan §5.1 before JSP packed its tables,
with the stack down from `0xA000` (JSP's unpacked 8 KB block at
`0xA000-0xBFFF`), so the program had to end by `0x9F00`.

| Game (`CPC_MODE`) | Program | F3 free | F1 free | F2 as planned | F1 as planned |
|---|---|---|---|---|---|
| `minimal_jsp` (`1_MONO`) | 23,130 | 19,106 | 15,010 | 17,062 | 12,966 |
| `default_jsp` (`1_IMASK`) | 41,735 | 501 | does not fit: 3,595 past `load_limit` | does not fit: 1,543 over | does not fit: 5,639 over |

F3 has 4,096 bytes more than F1 (the code origin), and 2,044 more than the
F2 and F1 of the plan (the packed tables). The packing gives the program
2,044 bytes, not the plan's estimate of about 4.2 KB: AMSDOS cannot load
past `load_limit` (`0xA6FC`, #377), and the RAM it frees from there up to
the stack (`noload`, 2,231 bytes in `1_MONO` and `1`, 1,975 in `1_IMASK`)
could then hold only the stack (since #457 the bss can use it, above). The
cpc464 build of `default_jsp` fits only in map F3.

These figures were taken with F3's code from `0x0200` (#382). Since #456
F3's code starts at `0x0100`: 256 bytes more for the program than in this
table in every mode (512 in mode 2, its stack below the program), and
4,352 more than F1. Since #457 the bss is not loaded: each game gains as
much of its bss as fits above `load_limit` (below).

### Reading `make mem` and the section check

After a CPC 464 build, `make mem` runs `tools/mem-summary-cpc464.sh`
(chosen by `BUILD_FEATURE_PLATFORM_CPC464` in `features.h`), which reads
`main.map` and `memory_map.cpc-flat`. For `games/minimal_jsp_cpc_mode1`
(z88dk 2.5, JSP v0.4.5, #271; the bss not loaded, #457; the stack below the
program, #459):

```
    MEMORY USAGE REPORT (CPC 464)

64K RAM, map F3
  SECTION       START  END     SIZE
  stack         $0040  $00ff    192
  startup       $0100  $03a5    678
  code          $03a6  $43a1  16380
  data          $43a2  $5303   3938
  bss           $5304  $5dd3   2768
  free          $5dd4  $b0b2  21215
  jspdata       $b0b3  $bfff   3917

  PROGRAM (loaded image)      20996
  FREE                        21215
```

and for `games/minimal_jsp_cpc_mode2`, whose JSP tables start below
`load_limit`:

```
    MEMORY USAGE REPORT (CPC 464)

64K RAM, map F3
  SECTION       START  END     SIZE
  stack         $0040  $00ff    192
  startup       $0100  $03a5    678
  code          $03a6  $43b8  16403
  data          $43b9  $4cc3   2315
  bss           $4cc4  $5511   2126
  free          $5512  $a065  19284
  jspdata       $a066  $bfff   8090

  PROGRAM (loaded image)      19396
  FREE                        19284
```

- The first line names the map from the program's start: `F3` (`0x0100`),
  `F1` (`0x1200`), or F1 with another origin.
- `startup`, `code`, `data` and `bss` are the program (`__head` to
  `__BSS_END_tail`); AMSDOS loads `startup`, `code` and `data` (to
  `__BSS_head`), and the startup clears the bss (#457). `PROGRAM (loaded
  image)` is their size, without the bss.
- `free` is the room the program can still grow into: until its image
  reaches `load_limit` or its bss JSP's tables, whichever comes first.
  `FREE` repeats it.
- `noload`, when there is one, is the rest of the RAM up to JSP's tables,
  which the program cannot reach: its image would pass `load_limit`
  first. In `minimal_jsp_cpc_mode1` the bss (2,768
  bytes, one of them the byte z88dk puts at the start of a bss linked
  apart) is larger than the RAM above `load_limit` (2,487), so there is
  none.
- `stack` is the 192 bytes below `0x0100`, first (in every mode since
  #459); `jspdata` is JSP's tables, from `_jsp_btt` to `0xBFFF`.

The section check runs at the end of every CPC 464 build
(`section-check-cpc` in `Makefile-cpc-flat`, `tools/check-cpc-flat-map.sh`).
It passes with one line:

```
  OK: program $0100-$5DD3, image to $5303, 21215 bytes free (load_limit $A6FC; bss up to $B0B3; stack $0100 down, 192 bytes kept)
```

(`games/minimal_jsp_cpc_mode1`; `minimal_jsp_cpc_mode2`: `OK: program
$0100-$5511, image to $4CC3, 19284 bytes free (load_limit $A6FC; bss up
to $A066; stack $0100 down, 192 bytes kept)`)

and fails the build with an `ERROR:` line for each broken rule: the
program does not start at the code origin, its loaded image ends past
`load_limit`, the program ends inside JSP's tables, or the stack leaves
less than its 192 bytes above `0x0040` or its top is above the code
origin (#461; before #459 the stack top was the start of JSP's tables, and
the check kept 256 bytes of stack below it, map F3, #382).

---

## cpc-banked (CPC 6128) — memory map S

Map S of `doc/MULTIPLATFORM-PLAN.md` section 5.2 (owner's choice after spike
5.1, #406; built in #408): the screen and the bank window are both at
`0x4000`, and the program is at `0x8000-0xFFFF`, always mapped. The video
always shows the base RAM, so a bank paged in hides only the screen, which
nothing needs while a bank is paged in ("no drawing while a bank is paged",
as on ZX 128K). The values come from `memory_map.cpc-banked` and
`banking.cpc-banked` in `etc/rage1-config.yml`, read by `Makefile-cpc-banked`.

| Range | Contents |
|---|---|
| `0x0000-0x003F` | Z80 restart vectors; `0x0038` = `jp rage1_cpc_isr` (the boot stage leaves `ei; ret` there until `init_interrupts()`); `0x003E-0x003F` the stack's guard word (below) |
| `0x0040-0x00FF` | the stack, 192 bytes (`stack_size`) down from `0x0100` (`stack_top`, `REGISTER_SP`; #415) |
| `0x0100-...` | DSBUF, the dataset buffer (`banked_dataset_base`; not below `0x0100`: JSP takes a tile below `0x100` as an index in its tile table, so a btile graphic in a dataset cannot be there, #412), up to JSP's tables; optionally after the block of BTile cells shared by the datasets (below, #516) |
| `...` | free |
| `0x30B3-0x3FFF` | JSP's tables, packed for Mode 1 below JSP's screen at `0x4000` (`JSP_CPC_SCREEN_BASE`, JSP v0.4.2; `JSP_CPC_DATA_START`, evaluated by `Makefile.common`, is their start; #412); `0x2FB3-0x3FFF` in `1_IMASK`, `0x2066-0x3FFF` in `2` (#430), `0x38CD-0x3FFF` in `0` (#431), `0x37CD-0x3FFF` in `0_IMASK` (#432) |
| `0x4000-0x7FFF` | the screen (CRTC R12 = `0x10`, R13 = 0), and the window (`swap_window`) where banks RAM4-7 are paged in, Gate Array configurations `0xC4-0xC7` |
| `0x8000-0xFFFF` | the program from `crt_org_code`: code, data, bss |

The map as a diagram, in `CPC_MODE` `1_MONO` and `1` (JSP's tables for the
other modes start lower, as listed in the table above):

```
0x0000 ┌────────────────────────────────────────────────┐
       │ Z80 RST vectors; 0x0038 = IM1 -> rage1_cpc_isr │      64 bytes
       │ 0x003E-0x003F: the stack's guard word          │
0x0040 ├────────────────────────────────────────────────┤
       │ stack, grows DOWN from 0x0100                  │     192 bytes (stack_size)
0x0100 ├────────────────────────────────────────────────┤  stack_top = banked_dataset_base
       │ DSBUF: datasets decompress here                │
       │   (as big as the largest dataset)              │
       │  ... free ...                                  │  12,211 bytes in all
0x30B3 ├────────────────────────────────────────────────┤  JSP_CPC_DATA_START
       │ JSP tables (include/jsp_config.h):             │   3,917 bytes
       │   BTT    0x30B3-0x3882                         │
       │   FTT    0x3883-0x38FF                         │
       │   DTT    0x3983-0x39FF                         │
       │   ROTTBL 0x3A00-0x3FFF                         │
0x4000 ├────────────────────────────────────────────────┤  swap_window = JSP_CPC_SCREEN_BASE
       │ SCREEN RAM (CRTC R12 = 0x10), base RAM         │  16,384 bytes
       │   or, paged in (GA 0xC4-0xC7, no drawing):     │
       │   RAM4: engine banked code, then datasets      │
       │   RAM5-RAM7: datasets / codesets               │
0x8000 ├────────────────────────────────────────────────┤  crt_org_code
       │ program: code + rodata + data + bss            │
       │  ... free ...                                  │  32,768 bytes in all
0xFFFF └────────────────────────────────────────────────┘
```

The size of each region in every `CPC_MODE`, in bytes (map S; the RST
vectors, 64, the stack, 192, the screen and bank window, 16,384, and the
program, 32,768, are the same in every mode). The dataset buffer and the
free RAM after it share the room from `0x0100` up to JSP's tables, the
largest dataset the build accepts:

| `CPC_MODE` | JSP's tables from | Dataset buffer + free (from `0x0100`) | JSP's tables |
|---|---|---|---|
| `1_MONO`, `1` | `0x30B3` | 12,211 | 3,917 |
| `1_IMASK` | `0x2FB3` | 11,955 | 4,173 |
| `0` | `0x38CD` | 14,285 | 1,843 |
| `0_IMASK` | `0x37CD` | 14,029 | 2,099 |
| `2` | `0x2066` | 8,038 | 8,090 |

The stack was below JSP's tables, 256 bytes kept, until #415 moved it into
the 192 bytes below the dataset buffer, which nothing used. Measured in
Caprice32 (#415), with the stack pre-filled and read from the snapshots of
the tier C cases and of a longer play: `games/default_jsp` uses at most 80
bytes in the main program and 33 in the interrupt's 50 Hz tick, which plays
the music through the bank 4 trampoline; `games/cpc-banked-test` 74 and 22.
With the tick's entry and one interrupt nested in the tick, 8 bytes more, at
worst 121 bytes: 71 to spare (a safe bound: the 80 already hold one
interrupt's 4-byte entry, so the real worst case is at most 117). A game
whose own code needs more stops with a red border: `init_interrupts()`
writes a guard word in the two bytes below the stack, and every 50 Hz tick
checks it
(`engine/src/interrupts.c`, `CPC_STACK_GUARD_ADDRESS` from
`Makefile-cpc-banked`). An overflow of more than the 5 free bytes above the
IM 1 jump at `0x0038` can crash before a tick sees it.

Boot (`engine/loader-cpc-banked/boot.asm`): the disc file `GAME` is the boot
stage with the program, ZX0-packed (`build/generated/main.bin.zx0`, #515), as
its payload. AMSDOS loads it at `boot_org` (`0x0200`; it must end at or below
`0x8000`, where the program goes) and runs it with the firmware on. It loads
each bank file `GAME.B<n>` (an AMSDOS file, load address `0x4000`) straight into RAM bank n, paged in at the
window while the firmware reads it; then it switches the interrupts, the
firmware and both ROMs off, puts its stack below `boot_org`, unpacks the
program to `0x8000` (it cannot be loaded there: AMSDOS's RAM is at
`0xA700-0xBFFF`), clears the screen and
moves it to `0x4000`, and jumps to the program's startup,
`crt0-cpc-banked.asm`, which uses no firmware. Nothing is loaded after
boot. The tape (`game.cdt`, #380) has the same files, with `GAME`
assembled without the firmware restart at its start (`BOOT_NO_RESTART`:
the restart brings AMSDOS back, which reads the disc), and with the
cassette messages off, so the bank files load with no "Press PLAY then
any key:". A game with a loading screen (#381): `GAME` is the loading
screen stage, at `loadscreen_org` (`0x0040`, it must end at or below
`boot_org`); it shows the screen at `0xC000` and loads the boot stage, the
file `MAIN`, built with `BOOT_NO_RESTART` (the firmware restart would
clear the screen), at `boot_org`. With `WAIT_ANY_KEY` (#436) that boot
stage is built with `BOOT_WAIT_KEY`: it waits for a key after the bank and
SUB files, with the firmware still on. The unpacked program overwrites the
loading screen once everything is loaded. A game with SUBs (#422, `doc/SINGLE-USE-BLOBS.md`): the boot stage
also loads the SUB files after the bank files, and runs the SUBs after it
switches the firmware off, before it unpacks the program. The build prints
where `GAME` ends (the longer of the two boot stages, with and without the
firmware restart), and the program's size, raw and packed. The program is
always packed (#515), as it saves boot time too: in Caprice32 a program of
31,146 bytes (17,097 packed) starts about 0.8 s earlier from disc, although
unpacking it takes 0.6 s, and one of 17,490 bytes (8,886) about 0.4 s; their
tapes are 93 s and 55 s shorter. Packing 31 KB takes about 30 s of each build.

Checks (`tools/check-cpc-banked-map.sh`, every build): the program starts at
`crt_org_code` and ends by `0xFFFF`; every address symbol of `main.map` is
in it, so none is in the window (task 5.4: on map S the whole program is
needed while a bank is paged in, so the check covers all of it, not a list
of symbols as on ZX); the stack keeps `stack_size` bytes above `0x0040`
and its top is at or below the dataset buffer, and JSP's tables are between
the buffer and the window. The build then prints the use of
`0x0040-0x3FFF`: the stack, the dataset buffer (the largest dataset), the
free bytes and JSP's tables. A dataset may not be bigger than the room from
`banked_dataset_base` up to the start of JSP's tables (the `datasets` step
fails). `boot` fails if `GAME`, or the boot stage of the tape or
of a loading screen, ends above `crt_org_code`: it would unpack the program
over itself.

The lower ROM, when paged in, hides `0x0000-0x3FFF`, the stack included: the
engine pages it in only to copy the font (`gfx_jsp.c`), without touching the
stack (#412). A codeset runs with its bank paged in over the screen, so it
must not draw.

The engine's banked code is in bank 4, as on ZX 128 (plan task 5.9, #413):
the banked functions of `etc/rage1-config.yml` (`banked_functions`; the ZX
beeper ones are left out, the CPC has none), the tracker, with its
player, songs and effects, and the AY effects of the `SOUND` events with
their player (`engine/src/audio_cpc_ay_sfx.c`, #429). Home code calls them
through the trampolines of `rage1/memory.h` (`memory_call_banked_function*`,
generated macros in `banked_function_defs.h`), which page bank 4 in and the
previous bank back; the music tick of the interrupt goes the same way, and
plays the frame of the sound effect after the music, in bank 4 (a game
without music calls the effect tick through its own trampoline). `Makefile-cpc-banked`
links the bank on its own (`banked_code`): its table first, at the window;
it reaches the home data through `main_shared_data` (`rage1/banked.h`,
set by `init_banked_code()` at start), and cannot call home code, JSP
included, so nothing in it draws: it runs paged in over the screen. Its
PSG sequences disable the interrupts and enable them again (it cannot reach
`interrupt_nesting_level`, home data; the trampolines run with interrupts
enabled).

### Banks (expansion RAM, paged in at `0x4000` under GA configurations 4-7)

| Bank | GA configuration | Holds |
|------|-----------|---------------------------------------------------------|
| RAM4 | 0xC4      | Engine banked code (`engine/banked_code/banked_code.bin`, from `0x4000`), then datasets. |
| RAM5 | 0xC5      | Datasets / codesets.                                    |
| RAM6 | 0xC6      | Datasets / codesets.                                    |
| RAM7 | 0xC7      | Datasets / codesets.                                    |

`tools/banktool.pl -p cpc-banked` lays them out (codeset N at the start of
bank `codeset_valid_banks[N]`); each populated bank is the disc file
`GAME.B<n>`. Datasets are stored ZX0-compressed and decompressed into DSBUF
by `dataset_activate()`; codesets are paged in and called in place at
`0x4000`.

### BTile cells shared by the datasets (#516)

Each dataset stores the cells of the BTiles of its screens, so a cell that
several datasets use is in the banks several times. Optionally, datagen
stores those cells once, in a block in low RAM that is never paged out nor
overwritten, and the BTiles of every dataset point to it. Drawing takes the
same time. In a game of 56 screens in 8 datasets a block of 2,048 bytes took
the datasets from 53,397 to 42,694 bytes (compressed, with the screens
regrouped too).

It is off by default. To have it, set in `memory_map.cpc-banked` of
`etc/rage1-config.yml` the size of the block, and move the dataset buffer up
to leave room for it:

```
    banked_dataset_base:        0x0900
    shared_btile_cells_base:    0x0100
    shared_btile_cells_size:    2048
```

- Only cells of two or more datasets go to the block (the BTiles of the home
  dataset do not count), those of the most datasets first, until the size is
  reached: 256 cells in 2,048 bytes in `CPC_MODE` `1_MONO` and `2`, 128 in `1`
  and `1_IMASK`, 64 in `0` and `0_IMASK`. The build prints how much of it is
  used (`shared BTile cells:`): the rest can go back to the buffer.
- The largest dataset must fit in what is left of the buffer; it gets
  smaller too, by its cells in the block.
- The block is `build/generated/shared_btile_cells.bin`. It travels in
  `GAME`, not packed (in that game packing it would have saved 291 bytes), and
  copying it is the last thing the boot stage does, over its own code. It
  takes no bank memory and no program memory, but `GAME` with it must still
  end at or below `crt_org_code`, and the SUBs may not be loaded over it: the
  checks of `boot` (above) count it.
- The build stops if the block starts below `0x0100` or `stack_top`, starts
  above `boot_org`, or ends above `banked_dataset_base`.
- It is for the CPC 6128 only: on ZX 128 low memory is the ROM.

### Reading `make mem`

After a CPC 6128 build, `make mem` runs `tools/mem-summary-cpc6128.sh`
(chosen by `BUILD_FEATURE_PLATFORM_CPC_BANKED` in `features.h`, #424), which
reads `main.map`, `memory_map.cpc-banked`, `banking.cpc-banked` and the
files the build leaves in `build/generated` (`bank_bins.cfg`,
`bank_<n>.bin`, the datasets and codesets) and
`engine/banked_code/banked_code.bin`. For `games/cpc-banked-test` (z88dk
2.5, JSP v0.4.5, #271):

```
    MEMORY AND BANK USAGE REPORT (CPC 6128)

PROGRAM (always mapped), map S
  SECTION       START  END     SIZE
  startup       $8000  $8100    257
  code          $8101  $b9d0  14544
  data          $b9d1  $c2d7   2311
  bss           $c2d8  $ca36   1887
  free          $ca37  $ffff  13769

  PROGRAM                     18999
  FREE                        13769

LOW MEMORY, $0040-$3fff
  SECTION       START  END     SIZE
  stack         $0040  $00ff    192
  databuf       $0100  $0181    130
  free          $0182  $30b2  12081
  jspdata       $30b3  $3fff   3917

  Largest dataset: 130 bytes; max. allowed: 12211 bytes

  FREE                        12081

BANKS 4-7, 16384 bytes each, paged in at $4000

BANK 4
  CONTENTS          SIZE
  banked_code      10572

  USED                        10572
  FREE                         5812

BANK 5
  CONTENTS          SIZE
  codeset_0           48
  dataset_0           94  (130 uncompressed)
  dataset_1           43  (68 uncompressed)

  USED                          185
  FREE                        16199
...
```

- `PROGRAM` is the program at `crt_org_code` (`__head` to
  `__BSS_END_tail`); `free` is the room up to `0xFFFF`.
- `LOW MEMORY` is `0x0040` up to the window, its rows in address order and
  the gaps between them as `free`; `FREE` adds them up. `databuf` is the
  dataset buffer from `banked_dataset_base`, as big as the largest dataset
  (uncompressed); `max. allowed` is the room up to the next row above the
  buffer, the most the `datasets` step accepts. `stack` is the `stack_size`
  bytes below `REGISTER_SP`; `jspdata` is JSP's tables, from `_jsp_btt`
  (`JSP_CPC_DATA_START`) up to the window. A game with the block of shared
  BTile cells (above) has it as `sharedcells`.
- Each bank of `banking.cpc-banked` (4-7) lists what banktool put in it: the
  banked code in bank 4, the codesets and the datasets (their size in the
  bank, compressed, and uncompressed); `USED` is the size of its bank file,
  `bank_<n>.bin` (`GAME.B<n>` on the disc), and a bank without one is empty.

The figures agree with those the build prints: the section check's
`OK: program ...` line (program end and bytes free), its `low memory:` line
(stack, buffer, free bytes, JSP's tables) and banktool's `Bank layout:`.
