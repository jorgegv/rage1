# RAGE1 Amstrad CPC memory maps

Reference for the two CPC targets RAGE1 builds:

- **cpc-flat** — CPC 464/664 (and 6128 without banking): one flat 64 KB RAM, no
  bank switching.
- **cpc-banked** — CPC 6128 "Shape A": the upper 64 KB expansion RAM is bank
  switched into the `0x4000` window.

Games are built for cpc-flat (`PLATFORM cpc464`). Banking on the CPC 6128
(`PLATFORM cpc6128`, cpc-banked) is not supported yet: phase 5 of
`doc/MULTIPLATFORM-PLAN.md` redesigns it, and its map below is the interim
one. How to build and run a CPC game: `doc/USAGE-OVERVIEW.md`, "Building for
the Amstrad CPC".

Both targets render with the **JSP** sprite library (not SP1) and run a
RAGE1-owned IM1 interrupt at `0x0038` (no firmware ISR). All addresses below are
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

## cpc-flat (CPC 464/664) — flat 64 KB, no banking: map F2

Map F2 of `doc/MULTIPLATFORM-PLAN.md` §5.1, the default since #367: map F1
(#340) with the program from `0x0200` instead of z88dk's default `0x1200`,
4 KB more for the program. AMSDOS loads it with `RUN"GAME.` on a CPC 464
and a 6128 (checked in Caprice32, #367). Loading from tape at `0x0200` is
unverified until task 8.1 (#380). `make ... CPC_CRT_ORG_CODE=0x1200`
builds map F1, the same map with the program from `0x1200`; tier C keeps
it tested (`C-minimal_jsp-cpc464-f1`). With JSP v0.4.0 (#369). Its
numbers are in `etc/rage1-config.yml`, `memory_map.cpc-flat`, except the
stack top: JSP packs its tables for the built mode, and `Makefile.common`
takes their start from JSP (`JSP_CPC_DATA_START`, evaluated for the game's
`CPC_MODE` with the host preprocessor) as the stack top. `Makefile-cpc-flat`
passes the code origin and the stack top to z88dk, and checks the link map
against them (`tools/check-cpc-flat-map.sh`, which reads the stack top as
`REGISTER_SP` in the map); `make mem` reports it
(`tools/mem-summary-cpc464.sh`). Both ROMs off after boot; AMSDOS loads the
whole program (code, data and bss) and no firmware call is made after the
startup moves the stack (z88dk's CPC startup makes its firmware calls before
it).

The map in `CPC_MODE` `1_MONO` and `1` (JSP packs the same block for both;
`1_IMASK` adds its 256-byte mask table to the block, which then starts, and
the stack top is, 256 bytes lower, at `0xAFB3`):

```
0x0000 ┌────────────────────────────────────────────────┐
       │ Z80 RST vectors; 0x0038 = IM1 -> rage1_cpc_isr │
0x0040 ├────────────────────────────────────────────────┤
       │ free (unused)                                  │
0x0200 ├────────────────────────────────────────────────┤  crt_org_code
       │ program: code + rodata + data + bss            │
       │  ... free ...                                  │
0xA6FC ├────────────────────────────────────────────────┤  load_limit
       │  ... stack grows DOWN from 0xB0B3 ...          │  stack_size (256) kept
0xB0B3 ├────────────────────────────────────────────────┤  stack top = JSP block start
       │ JSP v0.4.0 tables (include/jsp_config.h):      │
       │   BTT    0xB0B3-0xB882                         │
       │   FTT    0xB883-0xB8FF                         │
       │   DTT    0xB983-0xB9FF                         │
       │   ROTTBL 0xBA00-0xBFFF                         │
0xC000 ├────────────────────────────────────────────────┤
       │ SCREEN RAM (CRTC)                              │
0xFFFF └────────────────────────────────────────────────┘
```

| Range           | Contents                                                       |
|-----------------|----------------------------------------------------------------|
| `0x0000-0x003F` | Z80 restart/IM1 vectors. `0x0038` = `jp rage1_cpc_isr`.        |
| `0x0040-0x01FF` | Unused (map F1 leaves `0x0040-0x11FF` unused).                 |
| `0x0200-…`      | The program, contiguous from `crt_org_code` (`0x1200` in F1).  |
| `…-0xA6FB`      | Free, up to `load_limit`.                                      |
| `0xA6FC-0xB0B2` | AMSDOS's RAM while loading: only the stack can use it.         |
| `0xB0B3-0xBFFF` | JSP's tables, packed for Mode 1 (3,917 bytes).                 |
| `0xC000-0xFFFF` | Screen RAM.                                                    |

The build fails if the program reaches the 256 bytes kept for the stack, or
`load_limit` (`0xA6FC`, where the firmware's and AMSDOS's RAM starts), or if
a JSP table is below the stack top. `0xA6FC` was measured in Caprice32 (CPC
464, AMSDOS, #377): `0xA6FC-0xA6FF` hold firmware data (AMSDOS's ROM
number, 7, at `0xA6FE`), AMSDOS's workspace starts at `0xA700` (the pointer
at `0xBE7D`), where z88dk's startup reads the drive number right after the
load, and AMSDOS refuses an image ending at `0xA740` or above (`*** PROGRAM
LOAD FAILED ***`). In `1_MONO`, `1` and `1_IMASK` `load_limit` is the bound: the
program can grow up to it, and the RAM above it is left to the stack. There
is no heap: z88dk's classic CPC startup puts its heap limit
(`0xA600`) and its floating point accumulator (`0xA680`) at fixed addresses,
in the program image or JSP's block depending on the mode and the program
size, and its floats call the firmware, which JSP's block overwrites; so a
CPC game must not use `malloc` nor floats, and neither links (no heap, no
maths library).

A build without JSP (`games/cpc-hello`) sets no stack top: z88dk's `+cpc`
startup (`TAR__register_sp = -1`, `__register_sp` = `-1` in `main.map`)
then keeps the stack the firmware's program start left, just below
`0xC000` (SP `0xBFE8` in `main()`, measured in Caprice32, #377). The RAM
from `load_limit` up stays the firmware's and AMSDOS's; `make mem` shows it
as one `firmware` row, with no stack or JSP rows.

### Where each value comes from

| Value | Source |
|---|---|
| Code origin `0x0200` (F2) | `memory_map.cpc-flat.crt_org_code` in `etc/rage1-config.yml`; `CPC_CRT_ORG_CODE=<addr>` on the `make` command line takes its place (`MM_CRT_ORG_CODE`, `Makefile-cpc-flat`). `Makefile-cpc-flat` refuses an origin below `0x0040` (`CPC_CRT_ORG_CODE_MIN`), or one that is not a number: the program would overwrite the RST vectors and the jump at `0x0038` (#393) |
| Stack kept for the program, 256 bytes | `memory_map.cpc-flat.stack_size` |
| `load_limit` `0xA6FC` | `memory_map.cpc-flat.load_limit` (measured in Caprice32, #377) |
| Stack top `0xB0B3` (`1_MONO` and `1`), `0xAFB3` (`1_IMASK`) | `JSP_CPC_DATA_START` in `external/jsp/include/jsp_config.h`, evaluated by `Makefile.common` for the game's `CPC_MODE` and passed to z88dk as `REGISTER_SP` |
| JSP's tables | `JSP_CPC_*_ADDR` in `external/jsp/include/jsp_config.h`; their addresses are `_jsp_btt`, `_jsp_ftt`, `_jsp_dtt`, `_jsp_rottbl` in `main.map` |
| `jp rage1_cpc_isr` at `0x0038` | written by `init_interrupts()` (`engine/src/interrupts.c`); `CRT_DISABLE_FIRMWARE_ISR` in `zpragma-cpc-flat.inc` keeps the firmware's handler out |
| Screen at `0xC000` | fixed in JSP's CPC code (`external/jsp/lib/cpc`) |

### Map F1

`make build ... CPC_CRT_ORG_CODE=0x1200` builds map F1: the same map with
the program from `0x1200`, z88dk's default origin. Everything else is the
same, and the program has 4,096 bytes less room below `load_limit`. F2 is
the default (decision D25); F1 stays selectable, and tier C keeps it tested
(`C-minimal_jsp-cpc464-f1`).

### Reading `make mem` and the section check

After a CPC 464 build, `make mem` runs `tools/mem-summary-cpc464.sh`
(chosen by `BUILD_FEATURE_PLATFORM_CPC464` in `features.h`), which reads
`main.map` and `memory_map.cpc-flat`. For `games/minimal_jsp_cpc_mode1`:

```
    MEMORY USAGE REPORT (CPC 464)

64K RAM, map F2
  SECTION       START  END     SIZE
  startup       $0200  $04a5    678
  code          $04a6  $447f  16346
  data          $4480  $53d1   3922
  bss           $53d2  $5e96   2757
  free          $5e97  $a6fb  18533
  noload        $a6fc  $afb2   2231
  stack         $afb3  $b0b2    256
  jspdata       $b0b3  $bfff   3917

  PROGRAM (loaded image)      23703
  FREE                        18533
```

- The first line names the map from the program's start: `F2` (`0x0200`),
  `F1` (`0x1200`), or F1 with another origin.
- `startup`, `code`, `data` and `bss` are the program image AMSDOS loads
  (`__head` to `__BSS_END_tail`); the BSS is in the image.
- `free` is the room the program can still grow into, up to `load_limit` or
  to the 256 bytes kept for the stack, whichever is lower. `FREE` repeats
  it.
- `noload` is the RAM from `load_limit` to the kept stack: the firmware's
  and AMSDOS's RAM while the game loads, so only the stack can use it.
- `stack` is the 256 bytes kept below the stack top; `jspdata` is JSP's
  tables, from the stack top to `0xBFFF`.

The section check runs at the end of every CPC 464 build
(`section-check-cpc` in `Makefile-cpc-flat`, `tools/check-cpc-flat-map.sh`).
It passes with one line:

```
  OK: program $0200-$5E96, 18533 bytes free below $A6FC (load_limit $A6FC; stack $B0B3 down, 256 bytes kept)
```

and fails the build with an `ERROR:` line for each broken rule: the
program does not start at the code origin, ends past `load_limit`, ends
inside the 256 bytes kept for the stack, or a JSP table lies below the
stack top.

---

## cpc-banked (CPC 6128) — Shape A, `0x4000` swap window

Not supported yet: this is the interim map of the cpc6128 test builds
(decision D23), until spike 5.1 of `doc/MULTIPLATFORM-PLAN.md` chooses the
128K map.

The screen is fixed at `0xC000`, so the bank-switch window is **page B**
(`0x4000-0x7FFF`). Pages A and C are always mapped; only page B swaps. Datasets,
codesets and engine banked-code live in expansion banks RAM4-7 and are paged into
page B under Gate-Array Config 4-7; the JSP renderer reads them out (datasets are
decompressed to DSBUF in page C). See `doc/obsolete/multiplatform-plan/management/
cpc-banked-bringup.md` (DC3/DC7) for the rationale.

**Status:** this is the map of `a392d15c` ("Shape A memory map - fix JSP render
crash"), the last cpc-banked map verified to draw on cap32. The later page-C
reorder (stack + BSS low, DSBUF high; `bb85e027` / `20b8cafa`) crashed in
`main()` and was backed out in #328. Its config plumbing stays: every banked
base address below comes from `memory_map.cpc-banked` in
`etc/rage1-config.yml` (`-D` to the engine via `Makefile-cpc-banked`, `-B`/`-C`
to datagen via the top-level `Makefile`).

**Since JSP v0.4.0 (#374)** the JSP tables are no longer in page B: JSP
places them itself (its `lib/jsp_data.c` takes no address override since
v0.3.0, so the `-D` overrides broke the link), packed for the built mode at
the top of page C, `0xB0B3-0xBFFF` in `1_MONO`. A JSP build's stack top is
their start (`JSP_REGISTER_SP`, `Makefile.common`, as on cpc-flat), not
`0xBF00`; the `jsp_data` and `register_sp` keys are gone from
`memory_map.cpc-banked`. Page C is then: DSBUF `0x8000-0x97FF`, BSS from
`0x9800`, the stack down from `0xB0B3`, JSP's tables. This builds; it has not
been run on cap32. The JSPBUF rows and the `0xBF00` stack below describe the
older map.

```
        page A (RAM0, always mapped)
0x0000 ┌────────────────────────────────────────────────┐
       │ Z80 RST vectors; 0x0038 = IM1 -> rage1_cpc_isr │
0x0040 ├────────────────────────────────────────────────┤
       │ z88dk reserved gap (free)                      │
0x0200 ├────────────────────────────────────────────────┤  CRT_ORG_CODE
       │ engine code (+ rodata + data) - grows up,      │
       │ spilling across 0x4000 into page B             │
0x4000 ╞════════════════════════════════════════════════╡  page B (RAM1) = swap window
       │ Config 0 (home): engine code/rodata/data tail  │
       │ ends ~0x52A4 ; then free up to JSPBUF          │
0x5800 ├────────────────────────────────────────────────┤
       │ JSPBUF - JSP data tables (0x5800-0x7FFF):      │
       │   BAT    0x5800                                │
       │   FTT    0x6000                                │
       │   DTT    0x6100                                │
       │   BTT    0x6200                                │
       │   ROTTBL 0x7200-0x7FFF                         │
       │ - - - - - - - - - - - - - - - - - - - - - - -  │
       │ Config 4-7: RAM4/5/6/7 paged over the WHOLE    │
       │   0x4000-0x7FFF window (RAM1 hidden):          │
       │   RAM4 = engine banked code (reserved)         │
       │   RAM5/6/7 = datasets + codesets (at 0x4000)   │
0x8000 ╞════════════════════════════════════════════════╡  page C (RAM2, always mapped)
       │ DSBUF - dataset decompress buffer (6 KB):      │  banked_dataset_base
       │   0x8000 .. 0x97FF (.. page_c_data_base)       │
0x9800 ├────────────────────────────────────────────────┤  page_c_data_base
       │ engine BSS (grows UP from 0x9800)              │
       │ - - - - free - - - -                           │
       │ STACK (grows DOWN from SP)                     │
0xBF00 ├────────────────────────────────────────────────┤  REGISTER_SP
       │ not allocated                                  │
0xC000 ╞════════════════════════════════════════════════╡  page D (RAM3)
       │ SCREEN RAM (CRTC)                              │
0xFFFF └────────────────────────────────────────────────┘
```

| Range            | Contents                                                           |
|------------------|--------------------------------------------------------------------|
| `0x0000-0x003F`  | Z80 restart/IM1 vectors. `0x0038` = `jp rage1_cpc_isr`.            |
| `0x0040-0x01FF`  | z88dk reserved gap (reclaimed; CRT_ORG dropped to `0x0200`).       |
| `0x0200-0x3FFF`  | Engine code (page A part).                                         |
| `0x4000-~0x52A4` | Engine code/rodata/data tail (page-B part, Config 0 home).         |
| `~0x52A4-0x57FF` | Free.                                                              |
| `0x5800-0x7FFF`  | **JSPBUF** (page-B home, Config 0). Shadowed when a bank is paged. |
| `0x4000-0x7FFF`  | (Config 4-7) **swap window** — expansion bank RAM4-7.              |
| `0x8000-0x97FF`  | **DSBUF** — dataset decompress buffer (6 KB). `banked_dataset_base`. |
| `0x9800-…`       | Engine BSS (relocated to page C; grows up). = `page_c_data_base`.  |
| `…-0xBEFF`       | Stack (grows down from `REGISTER_SP = 0xBF00`).                    |
| `0xBF00-0xBFFF`  | Not allocated by this map.                                         |
| `0xC000-0xFFFF`  | Screen RAM (page D, RAM3). No code/data.                           |

### Key constraints

- **`CRT_ORG_CODE = 0x0200`** — dropped from z88dk's default `0x1200` to reclaim
  ~4 KB of page-A budget so that engine code/rodata/data ends below the JSPBUF at
  `0x5800`.
- **JSPBUF must be in page B (home RAM1), never in an expansion bank** — it is
  co-located with the JSP render code (also page-B home). If it were in RAM4-7 it
  would be paged out whenever a bank maps into the window. (cpc-flat puts it in
  page C because nothing else competes there; cpc-banked can't — page C holds
  DSBUF + bss + stack.)
- **Only BSS is relocated to page C** (`page_c_data_base`). rodata/data stay
  contiguous with code in page B in the single RUN"-loaded image — org-jumping
  initialised data makes z88dk emit a separate binary that the single load would
  not pick up. (Moving DATA into page C alongside BSS is a planned step.)
- **Page C is laid out DSBUF-LOW / persistent-HIGH**: DSBUF at the bottom
  (`banked_dataset_base = 0x8000 .. page_c_data_base`), engine BSS above it from
  `page_c_data_base = 0x9800`, stack at the top (`REGISTER_SP = 0xBF00`).
  `page_c_data_base` caps DSBUF at 6 KB: a decompressed dataset larger than that
  overruns BSS, so datagen's `BUILD_MAX_DATASET_SIZE` must stay <= 6 KB
  (no build-time check yet). `page_c_data_base` / `banked_dataset_base` are
  tunable per game.
- **`REGISTER_SP` is set in two places**: the start of JSP's tables (passed
  as `-pragma-define:REGISTER_SP` through `JSP_CPC_CFLAGS`, #374) and
  `#pragma output REGISTER_SP` in `zpragma-cpc-banked.inc` (`0xBF00`). The
  `-pragma-define` wins when `JSP_CPC_CFLAGS` is set (a JSP build); the
  zpragma value applies otherwise (`cpc-hello-banked`).
- **Open point**: the stack (and BSS, if it grows past `0xA6FF`) lies inside the
  firmware/AMSDOS reserved area `0xA700-0xBFFF` (HIMEM `&A6FB`). This map drew
  on cap32 regardless; the reorder that moved them below it is the one that
  crashed (see Status above).
- **`loadbanks` uses a 2 KB firmware CAS buffer at `0x8000-0x87FF`** at boot (z88dk
  `target/cpc/classic/loader.asm`). That is DSBUF, which is written only at
  runtime, after `loadbanks` returns.

### Banks (expansion RAM, paged into page B under GA Config 4-7)

| Bank | GA Config | Holds                                                   |
|------|-----------|---------------------------------------------------------|
| RAM4 | 0xC4      | Engine banked code (reserved; empty in the smoke game). |
| RAM5 | 0xC5      | Datasets / codesets.                                    |
| RAM6 | 0xC6      | Datasets / codesets.                                    |
| RAM7 | 0xC7      | Datasets / codesets.                                    |

Each populated bank is shipped as a disc file `GAME.B<n>` and streamed into page B
at `0x4000` by z88dk `loadbanks` at boot. Datasets are stored ZX0-compressed and
decompressed into **DSBUF** at runtime; codesets are paged in and called in place
at `0x4000`.
