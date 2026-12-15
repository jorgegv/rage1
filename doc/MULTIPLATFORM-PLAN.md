# RAGE1 multiplatform plan: ZX Spectrum + Amstrad CPC (issue #120)

Status: **DRAFT for owner review, 2026-12-15.** No code work starts before the
decisions in section 7 are answered.

This plan replaces the one in `doc/multiplatform-plan/` on branch
`cpc_banked_bringup` (May-June 2026, called "the old plan" below). The old plan
and its branch stay as reference; nothing here is merged from them.

Goal, unchanged: build the same game for ZX Spectrum (48K, 128K) and Amstrad
CPC (464/664 with 64K, 6128 with 128K) from one shared `.gdata` tree, with
small per-platform overlays.

Every statement below was read in the code or documents named, unless it is
marked *(inferred)* or *(to verify)*. Nothing was built or run for this review.

## 1. Review of the old plan

### 1.1 What it was and how far it got

- 19 documents, about 860 KB, 56 phases in 8 groups, each phase gated on "ZX
  output byte-identical".
- It did not stay on paper. By its own task list, on branch `cpc_banked_bringup`:
  - Phases 1-3 done: HALs for graphics types, input and audio; `PLATFORM`
    directive; overlays; banking values moved to `etc/rage1-config.yml`;
    `datagen.pl` split into 15 modules.
  - Phase 4 mostly done: a playable 64K CPC build of a minimal game with
    keyboard, verified on Caprice32, and AY music that runs but was never
    checked by ear or by a tool.
  - The CPC 6128 banked build stopped unfinished. One memory map booted, loaded
    banks from disc and drew a tile and the hero, but keyboard input did not
    work. The last commits changed the map again and the game then crashes at
    the first tile draw. The cause was never found.
  - Phases 5-8 (more games, clean-up, other video modes, performance) never started.
- It already made the two choices this review was asked to consider: on
  2026-06-05 it dropped cpctelera for JSP as the CPC graphics engine (cpctelera
  is byte-aligned, so sprites would move in 4-pixel steps in mode 1), and it
  chose JSP mode 1 as the first mode.

### 1.2 Why it cannot simply be resumed

- The branch is 336 commits ahead of `main` and 717 behind. A trial merge gives
  27 conflicted files; `tools/datagen.pl` alone has 3924 lines inside conflict
  markers, because `main` made 62 commits to the single file that the branch
  had emptied into modules.
- `main`'s test suite (716 files, added after the fork) is written against the
  names the branch renamed: `SPRITE_ENGINE` in 33 test files, `ZX_TARGET` in
  45, `Makefile-48/-128` in 16, `tracker_*`/`beeper_*` in 39.
- The branch's CPC code was written for a JSP commit (51e2fb9) that is not in
  the JSP repository clone used by `main`. JSP v0.3.0 differs where it matters:
  the data block moved from `0x9800` to `0xA000-0xBFFF`, its addresses can no
  longer be overridden from the command line, the asset tool was renamed and
  restructured, sprite clipping is per cell, and `lib/cpc` was largely
  rewritten on 2026-12-13..15.
- The branch head is itself broken (the 6128 crash above).

### 1.3 What is still sound in it

- JSP as the only graphics engine on CPC; SP1 stays ZX-only.
- `gfx.h` as the only graphics seam, with no second layer above it.
- Two-layer colour model: pixels everywhere, attributes on ZX only. This is
  exactly how JSP behaves on CPC (its colour arguments do nothing there).
- Shared `game_data/` plus a `<platform>/game_data/` overlay that shadows whole
  files; the platform chosen on the command line or by a `PLATFORM` directive.
- z88dk only (`zcc +cpc -compiler=sdcc`), Caprice32 for CPC runs, disc images
  made by z88dk itself.
- Facts proven on Caprice32 that carry over as they are: RAM banks 4-7 page in
  at `0x4000` through Gate Array configurations `0xC4-0xC7` (not `0xC3`); the
  firmware can load a file into a paged bank; a RAGE1-owned IM 1 handler at
  `0x0038` that divides the CPC's 300 Hz interrupt by six gives the 50 Hz tick;
  z88dk's bank sections with its stock `loadbanks` boot code load the banks.
- Lessons it paid for: a bank window in the middle of memory needs an explicit
  placement rule and a check on the link map; one large firmware file read
  cannot share a boot with other reads; a fixed `#pragma` silently overrode the
  configured stack address for days.

### 1.4 What is weak or obsolete in it

- **Too much before the first CPC pixel.** Three phases of renames and
  restructuring (keyword and macro renames, Makefile and loader renames, the
  datagen split) came before any CPC code. They are the source of nearly all
  merge conflicts and none is needed to run on a CPC.
- **16-bit X treated as a prerequisite.** Widening every engine position to 16
  bits was called the largest work item. It is only needed to use columns 32-39
  of the mode 1 screen (section 4.2).
- **The 6128 window placement.** The screen stayed at `0xC000`, so the bank
  window had to go to `0x4000`, in the middle of the program. That is what the
  bring-up fought and lost against (section 5.2 offers an alternative).
- **Tests.** Its test chapter is built on `tests/00regression`, which `main`
  replaced with five test tiers. Its performance phase assumed no speed
  measurement exists; `main` has one (`make test-perf`).
- **Stale tool and address references** throughout (cpctelera, `cpcgfx.pl`,
  `0x9800`, seven JSP modes where there are now nine).
- **Internal contradictions never swept**, for example Vortex2 on CPC (decided
  yes, documented no, rejected by the code).

## 2. Where `main` and JSP are today

### 2.1 RAGE1 `main` (32f1a924)

- Graphics is behind a real seam: `engine/include/rage1/gfx.h` with a written
  contract and parity tests; the engine makes no direct `jsp_*` call. Nothing
  else has a seam: input calls z88dk `in_*`, sound is `beeper_*`/`tracker_*`,
  and the test games' own code calls `zx_border`, `in_*`, `INK_*` and the
  beeper directly.
- The seam still carries ZX shapes: an attribute byte in every tile and print
  call, `uint8_t` coordinates, a 32x24 grid (the `row*32+col` formula in 4
  places), 8-byte 1 bpp cells.
- `ZX_TARGET 48|128` is the only target switch, and in the code "48" really
  means "one binary, no banking" and "128" means "banked, window at `0xC000`".
- Banking constants are hardcoded in about 15 places (port `0x7FFD`, `0xC000`,
  bank numbers, 16384). Only the 128K interrupt addresses come from the config file.
- Timing assumes one interrupt per frame at 50 Hz.
- Loader and packaging are entirely ZX (ROM tape loader, `bas2tap`, `appmake +zx`).
- The engine is built on z88dk's new C library (`-clib=sdcc_iy`). The installed
  z88dk has no new-library target for the CPC, only the classic one (checked in
  `lib/config/cpc.cfg`). The old branch built the engine on the classic library,
  so this is solvable, but which headers need a shim must be listed first.
- Datagen's sprite layout for JSP on ZX (column-major, blank row before each
  column, mask and graphic pairs) is the layout JSP documents for 1 bpp sprites.

### 2.2 JSP v0.3.0 on CPC

- One header for ZX and CPC. Nine build-time configurations, one per binary:
  modes 2, 1 and 0; mode 1 mono; byte-aligned "fast" variants of 2, 1 and 0;
  "imask" variants of 1 and 0 (pen 0 transparent, sprites half the size).
- Mode 1: 320x200, 4 pens, 1-pixel positioning, 8x8-pixel cells on a 40x25
  grid, 16-byte tiles.
- **Mode 1 mono takes plain 1 bpp assets, the same bytes as ZX**, for sprites
  and tiles, and expands them when drawing. Two colours for the whole screen.
- Differences a ZX caller must handle: sprite X is 16-bit and the sprite
  structure is one byte longer; sprite width is counted in screen bytes, not
  cells (except in mono); colour calls do nothing; there is no font (text
  prints blanks until glyphs are registered); the program must set the video
  mode and the palette itself.
- Memory: the screen address `0xC000` is written into the code (9 places); no
  back buffer. The tables are at fixed addresses in `0xA000-0xBFFF` and the
  stack must start at `0xA000`. In mode 1 the tables use about 3.8 KB of those
  8 KB; the gaps (`0xA9D0-0xB1FF` and `0xB800-0xBFFF`) are not offered back.
- JSP never calls the firmware and its tables overwrite firmware variables, so
  after `jsp_init()` the firmware cannot be used *(inferred)*: RAGE1 needs its
  own keyboard scan, interrupt handler and frame tick, and all disc loading
  must finish first.
- Asset tool: `gfxgen.pl --platform cpc` converts PNG regions and assigns pens
  per call; it has no fixed-palette option and no function a program can call.
- Speed, from JSP's own figures: 5 moving 16x16 sprites in mode 1 cost about
  2 frames per update; a full-screen redraw costs 9 frames or more.
- JSP tests CPC with Caprice32 screenshots and with `z88dk-ticks` (exact
  T-states, no emulator, no display).

## 3. Approach of the reworked plan

1. **Start from `main`** on a new epic branch and port by hand, one small
   reviewed sub-issue at a time. Reuse from the old branch only self-contained
   pieces (mode, palette and border routines, keyboard scan, interrupt handler,
   the CPC AY player glue), each re-checked against JSP v0.3.0.
2. **CPC first, restructuring never unless needed.** No renames, no datagen
   split. `ZX_TARGET`, `SPRITE_ENGINE`, `Makefile-48/-128` keep their names; a
   CPC target is added beside them.
3. **Smallest proof first:** a 64K CPC, mode 1 mono, an existing ZX game with
   its assets unchanged, a 32x24 game area. Then 4 colours. Then the rest of
   the engine. Then 6128 banking. Then the other modes.
4. **Each phase ends with an owner checkpoint** and a measured report; later
   phases are revised with what was learned.
5. **ZX must not change:** every sub-issue keeps the ZX test tiers green and,
   where it touches shared code, the ZX binaries byte-identical.

## 4. Design points that change

### 4.1 Platform axis

A `PLATFORM` game setting (`zx48`, `zx128`, `cpc464`, later `cpc6128`), also
settable on the `make` command line. `ZX_TARGET 48|128` keeps working and means
`zx48`/`zx128`. Datagen emits two families of macros: the machine
(`BUILD_FEATURE_PLATFORM_*`) and the memory model (banked or not), so that the
16 engine uses of `ZX_TARGET_48/_128` can move to the one they really mean. On
a CPC platform the sprite engine is always JSP.

### 4.2 Screen geometry: keep 32x24 and 8-bit coordinates

A ZX game area is at most 32x24 cells, and mode 1 gives 40x25. The CPC backend
places the 32x24 area inside the 40x25 screen with a fixed origin (for example
4 columns in). The engine keeps its 8-bit coordinates and its `*32` formulas;
only the CPC part of `gfx_jsp` adds the origin and passes a 16-bit X to JSP.
The same maps then work on both machines with no overlay.

Using the full 40 columns needs 16-bit positions through the whole engine. It
is a later, optional item (phase 6), not a prerequisite.

This does not work in mode 0 (20x25 cells): those games need their own maps.

### 4.3 Colour

- Mono (phase 1): pen 1 on pen 0, two palette entries per game.
- 4 colours (phase 2): a game-wide palette of 4 inks (`CPC_PALETTE`) and a
  table from ZX colour names to pens, with a default and a per-game override.
  Datagen packs each cell with "set pixel = pen of its ink, clear pixel = pen
  of its paper". More than two pens inside one cell or sprite needs PNG art.
- Datagen must own the pen assignment for the whole game, because JSP's tool
  assigns pens per call.

### 4.4 Text

JSP has no font on CPC and RAGE1 games without a custom character set rely on
the ZX ROM font. Options: copy the CPC firmware's own 8x8 font out of the lower
ROM at boot *(to verify: address and layout)*, or ship a font file. Glyphs are
8 bytes in mono and must be expanded to 16 bytes in 4-colour mode 1.

### 4.5 Interrupts, input, sound

- Interrupts: IM 1, RAGE1's handler at `0x0038`, firmware off after loading,
  300 Hz divided by six. The handler must save the alternate registers, which
  JSP uses while redrawing.
- Input: own keyboard matrix scan and joystick read (the old branch has a
  working one, a hand translation from cpctelera, LGPL-3.0, compatible with
  RAGE1's GPL-3.0; credit kept).
- Sound: the CPC has no beeper. Phase 1 compiles sound events to nothing.
  Phase 3 adds the Arkos 2 player built for CPC ports and a per-platform table
  from sound events to AY effects (`SOUND_MAP` in the old plan, never written).

### 4.6 Tests

- Tier T (tool tests) and tier B (builds) extend to CPC with no emulator.
- CPC unit programs run under `z88dk-ticks`, as JSP's do: the guest computes
  its verdicts and a screen hash; no display, exact T-states.
- Caprice32 gives screenshots at a frame count. It has no scripted debugger,
  no scripted held keys and no AY log, so scenarios with input (menu, win,
  lose) and audio comparison do not port from the ZX tiers. Accepting this
  thinner tier or extending an emulator is decision D8.

## 5. CPC memory maps

Common to all: both ROMs off after boot; `0x0038` holds the jump to the
interrupt handler; the image is loaded by AMSDOS `RUN"GAME` and no firmware
call is made after `jsp_init()`.

### 5.1 64K (cpc464, also runs on 664 and 6128)

| Map | Layout | Program area (code, data, bss, stack) | Needs |
|---|---|---|---|
| **F1** | Code from `0x1200` (z88dk default), stack down from `0xA000`, JSP tables `0xA000-0xBFFF`, screen `0xC000` | 36,352 B | Nothing: JSP as shipped |
| F2 | F1 with code from `0x0200` | 40,448 B | Check that the firmware loader tolerates it on a 464 (the old branch ran `0x0200` on an emulated 6128 only) |
| F3 | F2 with the JSP tables packed for the mode in use (mode 1: about 3.8 KB instead of 8 KB) | about 44,700 B | A JSP change: per-mode table packing |

For comparison, ZX 48K with JSP has 33,024 B (`0x5F00-0xE000`), and
`minimal_jsp` is 19,022 B there. 4-colour mode 1 doubles the size of graphics.

Recommendation: F1 for the proof of concept, F2 once verified, F3 only if a
real game needs the space.

### 5.2 128K (cpc6128)

Hardware facts: extra RAM appears only at `0x4000-0x7FFF` (four banks); the
video hardware always shows the base RAM, whatever is paged; the CRTC can show
any of the four 16K pages of base RAM as the screen.

**Map C, "window in the middle"** (what the old branch did):

| Range | Content |
|---|---|
| `0x0040-0x3FFF` | interrupt handler, bank switch, everything that runs while a bank is paged |
| `0x4000-0x7FFF` | bank window; the base RAM here holds code and data usable only while no bank is paged |
| `0x8000-0x9FFF` | dataset buffer, bss, stack (8 KB in all; about 5.5 KB left for the buffer) |
| `0xA000-0xBFFF` | JSP tables |
| `0xC000-0xFFFF` | screen |

- No JSP change.
- The window cuts the program in two. Engine functions and data linked at
  `0x4000-0x7FFF` vanish while a bank is paged, so a codeset cannot call them.
  On ZX a codeset can call any home function. Each function and variable has to
  be assigned to the right side by hand, with a build check.
- Always-mapped memory is about 24 KB. Variants that move the JSP tables buy
  buffer space (up to 16 KB) at the price of a JSP change.

**Map S, "screen under the window"** (new in this review):

| Range | Content |
|---|---|
| `0x0040-0x3FFF` | interrupt handler, dataset buffer, JSP tables, stack |
| `0x4000-0x7FFF` | **screen** (CRTC start moved here) **and** bank window |
| `0x8000-0xFFFF` | code, data, bss: 32 KB in one piece |

- The 16K of base RAM hidden by a paged bank is the screen, which nothing needs
  while a bank is paged: on ZX 128K today JSP's tables are already inside the
  bank window, so "no drawing while a bank is paged" is an existing RAGE1 rule.
- The whole program is always mapped (about 48 KB), as on ZX 128K. Codesets can
  call any home function. The build check stays the ZX one ("no symbol inside
  the window").
- Costs:
  - Two JSP changes: a build-time screen base (9 places in `lib/cpc`) and
    table addresses that can be set by the program.
  - A boot stage: AMSDOS cannot load over its own variables at
    `0xA700-0xBFFF`, so the image is loaded low and a short routine moves the
    upper part into place before switching the screen.
  - It has never been run.

Recommendation: decide between S and C with a spike at the start of phase 4
(task 4.1), building the same banked smoke test both ways. The 64K phases 1-3
do not depend on the choice. My expectation is that S is the better target,
because it removes the problem the old bring-up failed on *(inferred, unproven)*.

In both maps: banks 4-7 hold datasets, codesets and, later, banked engine
code. Bank contents are laid out by RAGE1's `banktool`; the bank files are put
on the disc and loaded at boot by z88dk's own bank loader.

## 6. Tasks

One line per task. Sizes are rough: S = a day or less of agent work with
review, M = a few days, L = a week or more. Phases 2-6 will be revised at the
checkpoint that ends the phase before them.

### Phase 0: decisions and set-up (S)

- [ ] 0.1 Owner answers the decisions in section 7
- [ ] 0.2 Update #120: this plan replaces the old one; old branches are reference only
- [ ] 0.3 File one sub-issue per task of phase 1 under #120
- [ ] 0.4 Check that the pinned CI container (z88dk v22110) builds JSP's CPC tests

### Phase 1: proof of concept, 64K CPC, mode 1 mono (M-L)

Exit: `games/minimal_jsp` built for `cpc464` from its unchanged `game_data`,
playable in Caprice32 with keyboard, no sound; ZX tiers green.

- [ ] 1.1 Spike: a JSP mode 1 mono test program built inside RAGE1's tree with RAGE1's compiler flags boots from `.dsk` in Caprice32
- [ ] 1.2 Spike: list which library headers the engine uses that the classic `+cpc` library lacks, and the shim for each
- [ ] 1.3 `PLATFORM` setting in datagen and Makefile dispatch, machine and memory-model macros; `ZX_TARGET` unchanged for ZX
- [ ] 1.4 `Makefile-cpc464`: compiler flags, JSP `lib/cpc` sources and mode flags, `.dsk` packaging, `RAGE1_OUT_DIR`, `jsp-check`
- [ ] 1.5 `rage1/platform.h`: one place for machine headers; `INK_*`/`PAPER_*` names defined inert on CPC
- [ ] 1.6 Grid constants in `gfx.h` (columns, rows, off-screen row) replacing the 32/24 literals in the engine; ZX byte-identical
- [ ] 1.7 CPC part of `gfx_jsp`: video mode, palette and border in `gfx_init`; game-area origin; 16-bit X and sprite-width units inside the backend only
- [ ] 1.8 Text on CPC: font source (decision D9), glyph registration, print path with colour codes ignored
- [ ] 1.9 CPC interrupts: IM 1 handler at `0x0038`, divide by six, alternate registers saved, firmware off after boot
- [ ] 1.10 CPC input behind `controller.c`: keyboard matrix scan and joystick (decision D6)
- [ ] 1.11 Sound events compile to nothing on CPC
- [ ] 1.12 Memory map F1: pragmas, stack, link-map range check, `make mem` report for CPC
- [ ] 1.13 `debug_panic` and other writes to fixed ZX addresses made safe on CPC
- [ ] 1.14 `games/minimal_jsp` builds and plays on `cpc464`; menu code gets a CPC overlay file only if it cannot be shared
- [ ] 1.15 Tests: CPC build in tier B; tier T cases for the new datagen and Makefile paths; a Caprice32 screenshot check; a tier U feature set covering the new macros
- [ ] 1.16 Report: sizes, free memory, frame cost on CPC, what broke; owner checkpoint

### Phase 2: 4-colour mode 1 (M)

Exit: the same game in 4 colours, chosen by a game setting.

- [ ] 2.1 `CPC_MODE` game setting selecting JSP flags and datagen cell format (`1_MONO`, `1`)
- [ ] 2.2 `CPC_PALETTE` and the ZX-colour-to-pen table, default plus per-game override
- [ ] 2.3 Mode 1 pixel packer for btile cells (16 bytes, column-major) with a cell-size-aware dedupe (decision D7)
- [ ] 2.4 Mode 1 packer for sprites (byte columns, mask and graphic pairs)
- [ ] 2.5 Byte-for-byte test of the packer against JSP's `gfxgen.pl --platform cpc --mode 1`
- [ ] 2.6 Character set expanded to 16-byte glyphs
- [ ] 2.7 PNG art with more than two pens per cell, for btiles and sprites
- [ ] 2.8 Reference screenshots for mono and 4 colours; size and speed comparison; owner checkpoint

### Phase 3: complete engine on 64K CPC (L)

Exit: every test game that builds for ZX 48K also builds and runs on `cpc464`.

- [ ] 3.1 Per-platform overlays: `<platform>/game_data` and `<platform>/game_src` shadow files at `make config`
- [ ] 3.2 A small seam for game code: border, wait-for-key, key names, so test games' menus compile on both machines
- [ ] 3.3 Controller selection and key redefinition on CPC
- [ ] 3.4 AY music on CPC: Arkos 2 player built for CPC ports, always resident, driven by the 50 Hz tick
- [ ] 3.5 Sound effects: per-platform table from sound events to AY effects
- [ ] 3.6 Rule on the old audio and input decisions that the old code did not follow (decision D10)
- [ ] 3.7 `minimal`, `mapgen` and `sub_bufs_48` content on `cpc464` (as JSP builds); SUBs on a non-banked CPC
- [ ] 3.8 CPC unit tests under `z88dk-ticks`; Caprice32 screenshot scenarios; CI job
- [ ] 3.9 Memory map F2 (code from `0x0200`) verified on an emulated 464
- [ ] 3.10 Documentation: CPC memory map, building for CPC, new game settings; owner checkpoint

### Phase 4: CPC 6128 banking (L)

Exit: the 128K test games run on `cpc6128` with datasets, codesets and music.

- [ ] 4.1 Spike: one banked smoke test (1 dataset, 1 codeset) built with map S and with map C; measure; owner picks (decision D5)
- [ ] 4.2 JSP changes the chosen map needs, released as a JSP tag, RAGE1 pin moved
- [ ] 4.3 Banking values per platform in `etc/rage1-config.yml` (window address, bank list, bank size, switch method), replacing the hardcoded ones in engine and tools; ZX byte-identical
- [ ] 4.4 CPC bank switch (Gate Array `0xC4-0xC7`) and the build check that nothing needed while a bank is paged lies inside the window
- [ ] 4.5 Datasets on CPC: buffer placement, decompression from the window, build-time size guard
- [ ] 4.6 Disc boot: bank files on the `.dsk`, loaded by z88dk's bank loader; relocation stage if map S
- [ ] 4.7 Codesets on CPC
- [ ] 4.8 Banked engine code on CPC (bank 4)
- [ ] 4.9 SUBs on banked CPC
- [ ] 4.10 `default_jsp` and the other 128K test games on `cpc6128`, with AY music
- [ ] 4.11 Tests and documentation for the banked build; owner checkpoint

### Phase 5: other video modes (M-L)

Exit: `CPC_MODE` accepts every JSP configuration, each with a demo and a reference screenshot.

- [ ] 5.1 Mode 1 imask (pen 0 transparent, sprites half the size): datagen output without mask bytes
- [ ] 5.2 Mode 2 (80x25, 2 colours): ZX 1 bpp assets as they are; origin and aspect handled
- [ ] 5.3 Mode 0 (20x25, 16 pens): 4 bpp packer, 16-ink palette, PNG-only art, CPC-specific maps through an overlay
- [ ] 5.4 Mode 0 imask
- [ ] 5.5 Byte-aligned "fast" variants of modes 2, 1 and 0
- [ ] 5.6 Palette change at run time: a flow action on CPC, nothing on ZX
- [ ] 5.7 A demo and reference screenshots per mode; documentation; owner checkpoint

### Phase 6: optional, each needs its own decision

- [ ] 6.1 16-bit X through the engine, to use all 40 columns in mode 1
- [ ] 6.2 Tape (`.cdt`) loading for a 464 without disc
- [ ] 6.3 Loading screen on CPC
- [ ] 6.4 Datagen split into modules (redo on `main`, now checkable by the tool tests)
- [ ] 6.5 Engine speed work on CPC, measured with the phase 1 harness

## 7. Decisions for the owner

| # | Question | Recommendation |
|---|---|---|
| D1 | Restart from `main` on a new epic branch and port by hand, keeping the old branches as reference only? | Yes |
| D2 | First proof in mode 1 **mono** (ZX assets unchanged, 2 colours), then 4 colours as phase 2? The alternative is 4 colours at once, which puts the packer and the colour model before the first playable build. | Mono first |
| D3 | Keep the 32x24 game area and 8-bit coordinates on CPC, with 16-bit X as optional phase 6? This sets aside the old plan's "widen first". | Yes |
| D4 | Drop the old plan's renames (`SPRITE_ENGINE` to `GFX_BACKEND`, `Makefile-48` to `Makefile-zx48`, `beeper_*`/`tracker_*` to `audio_*`, loader directories)? They were recorded as decided, with permanent aliases. | Drop: no visible gain, hundreds of test lines touched |
| D5 | 128K memory map: S (screen moved under the bank window) or C (screen at `0xC000`, window in the middle)? S needs two small JSP changes and a boot stage. | Decide after spike 4.1; I expect S |
| D6 | CPC keyboard scan: reuse the old branch's translation from cpctelera (LGPL-3.0, credit kept, as decided then) or write a new one (about 200 lines)? | Reuse |
| D7 | 4-colour packer: a module in RAGE1's datagen copied from JSP's tool (the old decision), or a callable packer exposed by JSP and used by both? The second needs a JSP change. | JSP exposes it: one authority for the pixel format |
| D8 | CPC test depth: accept a thinner tier (`z88dk-ticks` unit programs plus Caprice32 screenshots, no scripted input, no audio comparison), or plan emulator work for parity with the ZX tiers? | Accept the thinner tier for now |
| D9 | Font on CPC when a game has no custom character set: copy the firmware font from ROM at boot, or ship a font file with RAGE1? | Copy from ROM if task 1.8 confirms it is practical |
| D10 | Old decisions the old code did not follow: Vortex2 on CPC, tracker on a 48K ZX with AY, removing `input_inkey()`, splitting controller types per platform. Still wanted? | Decide when phase 3 starts |
| D11 | Disc only for now, tape for the 464 as optional 6.2? | Yes |
| D12 | The old plan's performance phase and its "all modes, nothing deferred" rule: replaced by phase 5 as written here and optional 6.5? | Yes |

JSP changes this plan may ask for, each needing the owner's yes when it comes
up: per-mode table packing (map F3), build-time screen base and settable table
addresses (map S), a callable pixel packer (D7), a fixed-palette option in the
asset tool.

## 8. Risks

- **Classic C library on CPC.** The engine's library calls may not all exist
  there. Task 1.2 measures this before any porting.
- **Speed.** JSP's own numbers suggest a CPC game will update every 2 frames or
  slower with a handful of sprites. Task 1.16 measures a real game; if it is
  too slow, the byte-aligned modes or engine work (6.5) are the levers.
- **JSP's CPC code is days old.** Expect to find JSP defects; each goes to JSP
  as an issue and comes back as a new tag.
- **Memory with 4 colours.** Graphics double in size; the imask modes halve
  masked sprites again. Phase 2's comparison decides whether F2/F3 are needed.
- **Map S is unproven**, and so is every 128K map with JSP v0.3.0.
- **CPC tests are weaker than ZX tests**, so regressions in CPC input or audio
  can go unnoticed until someone plays the game.
- **Nothing in this plan has been built.** Phase 1's two spikes exist to turn
  the main assumptions into facts in the first days.

## 9. What happens to the old work

- Branches `cpc_banked_bringup`, `refactor_for_multiplatform`,
  `wip/cpc_banked_bringup-config` and `wip/input-hal-hero` are kept unchanged
  until the epic is finished. `wip/input-hal-hero` holds nothing that is not
  already on `cpc_banked_bringup`.
- Reused from them, by hand and re-verified: mode, palette and border routines;
  keyboard scan; IM 1 handler; CPC AY player glue; the bank-switch routine; the
  recorded facts and lessons listed in 1.3.
- Not reused: the renames, the datagen modules, the CPC part of `gfx_jsp`, the
  banked crt0 and linker maps, the loader templates, `tests/00regression`.
