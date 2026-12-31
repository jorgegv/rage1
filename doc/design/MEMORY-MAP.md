# Memory Map

This document is about the ZX Spectrum. The Amstrad CPC memory maps are in
[CPC-MEMORY-MAP.md](CPC-MEMORY-MAP.md).

For 48K mode games, the memory map is like this:

```
0000-3FFF: ROM                   (16384 BYTES)
4000-5AFF: SCREEN$               ( 6912 BYTES)
5B00-5EFF: BASIC LOADER          ( 1024 BYTES)
5F00-CFFF: C PROGRAM CODE + HEAP (28928 BYTES)
D000-D100: INT VECTOR TABLE      (  257 BYTES)
D101-D1D0: STACK                 (  208 BYTES)
D1D1-D1D3: "jp <isr>" OPCODES    (    3 BYTES)
D1D4-D1EC: <free memory>         (   25 BYTES)
D1ED-FFFF: SP1 LIBRARY DATA      (11795 BYTES)
```

The same map as a diagram (48K, SP1):

```
0x0000 ┌──────────────────────────────────────────┐
       │ ROM                                      │  16,384 bytes
0x4000 ├──────────────────────────────────────────┤
       │ SCREEN$                                  │   6,912 bytes
0x5B00 ├──────────────────────────────────────────┤
       │ BASIC loader (ASM loader at 0x5E00)      │   1,024 bytes
0x5F00 ├──────────────────────────────────────────┤  CRT_ORG_CODE
       │ C program: code, data, bss + heap        │
       │  ... free ...                            │  28,928 bytes in all
0xD000 ├──────────────────────────────────────────┤
       │ IM 2 vector table (257 x 0xD1)           │     257 bytes
0xD101 ├──────────────────────────────────────────┤
       │ stack, grows DOWN from 0xD1D1            │     208 bytes
0xD1D1 ├──────────────────────────────────────────┤  REGISTER_SP
       │ jp <isr>                                 │       3 bytes
0xD1D4 ├──────────────────────────────────────────┤
       │ free                                     │      25 bytes
0xD1ED ├──────────────────────────────────────────┤
       │ SP1 library data                         │  11,795 bytes
0xFFFF └──────────────────────────────────────────┘
```

With the JSP sprite library (`zpragma-zx48-jsp.inc`, `engine/src/interrupts.c`),
the program starts at the same address, the vector table, the stack and the
ISR jump move up to `0xE600`-`0xE7E9`, just below JSP's tables, which take the
top of the RAM, `0xE840`-`0xFFFF` (JSP's default `JSPDATA_SLOT3` layout,
`external/jsp/lib/jsp_data.c`). There is no heap: only SP1 takes its sprites
from it. The diagram (48K, JSP):

```
0x0000 ┌──────────────────────────────────────────┐
       │ ROM                                      │  16,384 bytes
0x4000 ├──────────────────────────────────────────┤
       │ SCREEN$                                  │   6,912 bytes
0x5B00 ├──────────────────────────────────────────┤
       │ BASIC loader (ASM loader at 0x5E00)      │   1,024 bytes
0x5F00 ├──────────────────────────────────────────┤  CRT_ORG_CODE
       │ C program: code, data, bss               │
       │  ... free ...                            │  34,560 bytes in all
0xE600 ├──────────────────────────────────────────┤
       │ IM 2 vector table (257 x 0xE7)           │     257 bytes
0xE701 ├──────────────────────────────────────────┤
       │ stack, grows DOWN from 0xE7E7            │     230 bytes (208 kept)
0xE7E7 ├──────────────────────────────────────────┤  REGISTER_SP
       │ jp <isr>                                 │       3 bytes
0xE7EA ├──────────────────────────────────────────┤
       │ free                                     │      86 bytes
0xE840 ├──────────────────────────────────────────┤
       │ JSP tables:                              │   6,080 bytes
       │   BAT    0xE840-0xEB3F  (attributes)     │
       │   FTT    0xEB40-0xEB9F  (foreground)     │
       │   DTT    0xEBA0-0xEBFF  (dirty tiles)    │
       │   BTT    0xEC00-0xF1FF  (background)     │
       │   ROTTBL 0xF200-0xFFFF  (rotations)      │
0xFFFF └──────────────────────────────────────────┘
```

For 128K mode games, the base memory map is as follows:

```
0000-3FFF: ROM                   (16384 BYTES)
4000-5AFF: SCREEN$               ( 6912 BYTES)
5B00-7FFF: LOWMEM BUFFER + HEAP  ( 9472 BYTES)
8000-8100: INT VECTOR TABLE      (  257 BYTES)
8101-8180: STACK                 (  128 BYTES)
8181-8183: "jp <isr>" OPCODES    (    3 BYTES)
8184-D1EC: C PROGRAM CODE        (20585 BYTES)
D1ED-FFFF: SP1 LIBRARY DATA      (11795 BYTES)
```

The same map as a diagram (128K, SP1), with the RAM bank in each 16K slot:

```
0x0000 ┌──────────────────────────────────────────┐
       │ ROM (the 48K ROM)                        │  16,384 bytes
0x4000 ├──────────────────────────────────────────┤  bank 5
       │ SCREEN$                                  │   6,912 bytes
0x5B00 ├──────────────────────────────────────────┤
       │ lowmem buffer: datasets decompress here  │
       │   (from 0x5B00, BANKED_DATASET_BASE)     │
       │ heap, at the top, up to 0x7FFF           │   9,472 bytes in all
0x8000 ├──────────────────────────────────────────┤  bank 2
       │ IM 2 vector table (257 x 0x81)           │     257 bytes
0x8101 ├──────────────────────────────────────────┤
       │ stack, grows DOWN from 0x8181            │     128 bytes
0x8181 ├──────────────────────────────────────────┤  REGISTER_SP
       │ jp <isr>                                 │       3 bytes
0x8184 ├──────────────────────────────────────────┤  CRT_ORG_CODE
       │ C program: code, data, bss               │
       │  ... free ...                            │  20,585 bytes in all
0xC000 ├ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─┤  bank 0 (swap window)
       │  ... C program, continued ...            │
0xD1ED ├──────────────────────────────────────────┤
       │ SP1 library data                         │  11,795 bytes
0xFFFF └──────────────────────────────────────────┘

0xC000-0xFFFF while another bank is paged in (bank 0 hidden, so no drawing):
       ┌──────────────────────────────────────────┐
       │ bank 4: RAGE1 banked code                │
       │ bank 6: CODESET 0                        │
       │ banks 1, 3, 4, 6, 7, in this order, in   │
       │   what the code leaves free: DATASETs    │
       └──────────────────────────────────────────┘
```

With JSP, the 128K map is the same up to the program: the vector table, the
stack and the ISR jump stay at `0x8000`-`0x8183`, and JSP's tables
(`JSPDATA_SLOT3`) are at `0xE840`-`0xFFFF`, in bank 0, where SP1's data is in
an SP1 game. There is no heap, so the datasets have the whole of the lowmem
buffer, up to the vector table. JSP's C variables (555 bytes, and 18 for each
sprite of the game) are at the end of the program, and not with the engine's:
only JSP uses them, always with bank 0 paged in, and the room below `0xC000` is
for what must be there with any bank. The code of JSP that the game uses is also
at the end of the program, and so are, with SP1 too, the engine functions that
only some games call (`ENGINE_LIB_CSRC` in `Makefile.common`). The diagram (128K,
JSP):

```
0x0000 ┌──────────────────────────────────────────┐
       │ ROM (the 48K ROM)                        │  16,384 bytes
0x4000 ├──────────────────────────────────────────┤  bank 5
       │ SCREEN$                                  │   6,912 bytes
0x5B00 ├──────────────────────────────────────────┤
       │ lowmem buffer: datasets decompress here  │
       │   (from 0x5B00, BANKED_DATASET_BASE)     │   9,472 bytes
0x8000 ├──────────────────────────────────────────┤  bank 2
       │ IM 2 vector table (257 x 0x81)           │     257 bytes
0x8101 ├──────────────────────────────────────────┤
       │ stack, grows DOWN from 0x8181            │     128 bytes
0x8181 ├──────────────────────────────────────────┤  REGISTER_SP
       │ jp <isr>                                 │       3 bytes
0x8184 ├──────────────────────────────────────────┤  CRT_ORG_CODE
       │ C program: code, data, bss               │
       │  ... free ...                            │  26,300 bytes in all
0xC000 ├ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─┤  bank 0 (swap window)
       │  ... C program, continued ...            │
       │  JSP's variables, at its end             │
0xE840 ├──────────────────────────────────────────┤
       │ JSP tables:                              │   6,080 bytes
       │   BAT    0xE840-0xEB3F  (attributes)     │
       │   FTT    0xEB40-0xEB9F  (foreground)     │
       │   DTT    0xEBA0-0xEBFF  (dirty tiles)    │
       │   BTT    0xEC00-0xF1FF  (background)     │
       │   ROTTBL 0xF200-0xFFFF  (rotations)      │
0xFFFF └──────────────────────────────────────────┘
```

The banks paged in at `0xC000` are the same as with SP1 (above).

A game can have, in the free memory between the program and the data of the sprite
library, a block with the BTile cells that several datasets use
(`SHARED_BTILE_CELLS ENABLED=1 SIZE=2048` in the `GAME_CONFIG`; off by default). The build
puts it right below those data: with 2,048 bytes, at `0xE040-0xE83F` with JSP and at
`0xC9ED-0xD1EC` with SP1. The program must end below it, and the build checks it. See [SHARED-BTILE-CELLS.md](SHARED-BTILE-CELLS.md), "On the
ZX Spectrum 128K".

With `SCREEN_STORE CELLMAP` in `GAME_CONFIG` the end of the dataset buffer, below the heap or, with
JSP, below `0x8000`, is for the cells of the screen: `make mem` shows it as `cellmap`. See
[SCREEN-STORE.md](SCREEN-STORE.md).

In 128K mode, the additional banks are mapped into $C000 address range in
the usual way.  Also, the ROM page mapped at address $0000 is the 48K ROM,
since this is required for correct SP1 library initialization.

While the game loads, the ASM loader runs at 0x5E00 (48K) or 0x8000 (128K),
with its stack between its own end and the start of the C program code
(0x5F00 or 0x8184), which it loads right after itself; see
[SINGLE-USE-BLOBS.md](SINGLE-USE-BLOBS.md) for the stack room left to a SUB.

The interrupt map (vector table, stack, ISR jump and start of the program)
may be moved up, for larger datasets and a smaller program, from the game's
own `rage1-config.yml` (see [USAGE-OVERVIEW.md](USAGE-OVERVIEW.md), "Changing
the engine configuration for one game"). The four values go together:
`iv_table_addr` is 256-aligned, `isr_vector_address` is `isr_vector_byte`
twice, `base_code_address` is `isr_vector_address` + 3, and the stack, at
least 128 bytes, is between the end of the table (`iv_table_addr` + 257) and
`isr_vector_address`. The build stops if they do not match. For example:

| `iv_table_addr` | `isr_vector_byte` | `isr_vector_address` | `base_code_address` | Datasets (+ heap, SP1) | Stack | Program, SP1 |
|---|---|---|---|---|---|---|
| `0x8000` (default) | `0x81` | `0x8181` | `0x8184` | 9,472 | 128 | 20,585 |
| `0x8C00` | `0x8D` | `0x8D8D` | `0x8D90` | 12,544 | 140 | 17,501 |

For the rest of the memory layout for 128K mode, please refer to the [BANKING-DESIGN.md](BANKING-DESIGN.md) document for a
full reference on the memory banking implementation in RAGE1.

## Distribution of memory banks in 128K mode

The regular mapping of banks 5,2,0 is used at program startup.

- Bank 5 is used for screen, lowmem buffer and heap (the heap, only with SP1)

- Banks 2 and 0 are used for lowmem code and SP1 or JSP data (their code is not
  currently banked in RAGE1)

- Bank 4 is used by RAGE1 for its banked code (owned by RAGE1; non-contended)

- Bank 6 can be used for CODESET 0 (user code and data; non-contended)

- Banks 1,3,7 can be used for DATASETs (user data assets: sprites, tiles,
  screens and rules; contended)

- If needed, some of the DATASET banks can be used for CODESETs (append
  them to `codeset_valid_banks` in `etc/rage1-config.yml`), but keeping in
  mind that the code will live in contended memory, so it will run a bit
  slower.

- As a rule of thumb, even banks should be used for code, odd banks for
  data.

Note: contended banks: 1,3,5,7; non-contended: 0,2,4,6.

## Per-platform `mmap.inc` policy (Phase B3-2)

The z88dk link step is driven by `mmap.inc`, a `--mmap`-style file that
lists every section the linker has to know about and the memory regions
they belong to. Across the supported platforms RAGE1 follows this
policy (see `doc/obsolete/multiplatform-plan/banking.md` §B3 for the long form):

- **ZX 48 and ZX 128** share one map, `mmap-zx.inc`, which encodes the
  resident / banked / lowmem layout in §"128K mode" above. Their pragma
  files (`zpragma-zx48.inc`, `zpragma-zx48-jsp.inc`, `zpragma-zx128.inc`)
  set `__MMAP = -1`, so z88dk links with the user map `./mmap.inc`:
  `Makefile-zx48` and `Makefile-zx128` (`MMAP_SRC = mmap-zx.inc`) copy
  `mmap-zx.inc` there right before the main link (`STAGE_MMAP`,
  `Makefile.common`; `./mmap.inc` is a transient, git-ignored file).
  The section-presence check (`section-check`,
  `tools/check_mmap_sections.sh main.map mmap-zx.inc`) runs on both; the
  lowmem-symbol check (`lowmemcheck`) on ZX 128 only.

- **Amstrad CPC**: `mmap-cpc-flat.inc` (CPC 464/664, 64K flat) and
  `mmap-cpc-banked.inc` (CPC 6128, Gate Array banking) exist, but the
  cpc-flat build does not use its file: z88dk's `+cpc` startup keeps its
  own section layout (`zpragma-cpc-flat.inc`), and the build checks the
  link map with `tools/check-cpc-flat-map.sh` instead (see
  [CPC-MEMORY-MAP.md](CPC-MEMORY-MAP.md)).

The `--mmap` argument added to `tools/check_mmap_sections.sh` (B3-3) and
the `--threshold` argument added to `tools/lowmemsym.pl` (B3-1, default
`0xC000`, sourced from `banking.<platform>.swap_window` in
`etc/rage1-config.yml`) are the two seams that let a future platform
plug its own mmap and its own swap-window address into the existing
build-system checks without touching the tools again.
