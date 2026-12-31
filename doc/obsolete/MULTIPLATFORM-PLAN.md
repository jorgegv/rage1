# RAGE1 multiplatform plan: ZX Spectrum + Amstrad CPC (issue #120)

Status: **DRAFT 3, 2026-12-15: all decisions of section 7 answered by the
owner.** Route: keep the old branch and integrate `main` into it (decision D1).
Work starts when the owner gives the go for phase 1.

This plan replaces the one in `doc/multiplatform-plan/` on branch
`cpc_banked_bringup` (May-June 2026, called "the old plan" below). The code on
that branch is kept; its plan documents become history.

Goal, unchanged: build the same game for ZX Spectrum (48K, 128K) and Amstrad
CPC (464/664 with 64K, 6128 with 128K) from one shared `.gdata` tree, with
small per-platform overlays.

Every statement below was read in the code or documents named, or measured in
the trial merge of section 1.2, unless it is marked *(inferred)* or
*(to verify)*.

## 1. Review of the old plan

### 1.1 What it was and how far it got

- 19 documents, about 860 KB, 56 phases in 8 groups, each phase gated on "ZX
  output byte-identical".
- It did not stay on paper. By its own task list, on branch `cpc_banked_bringup`:
  - Phases 1-3 done: graphics types generalised (`gfx_attr_t`, 16-bit
    positions on CPC, grid constants); input and audio layers; `PLATFORM`
    setting; per-platform overlays; banking values in `etc/rage1-config.yml`;
    `datagen.pl` split into 15 modules; per-platform Makefiles.
  - Phase 4 mostly done: a playable 64K CPC build of a minimal game with
    keyboard, verified on Caprice32; AY music that runs but was never checked
    by ear or by a tool; a mode 1 pixel packer in datagen.
  - The CPC 6128 banked build stopped unfinished. One memory map booted, loaded
    banks from disc and drew a tile and the hero, but keyboard input did not
    work. The last commits changed the map again and the game then crashes at
    the first tile draw. The cause was never found.
  - Phases 5-8 (more games, clean-up, other video modes, performance) never started.
- It already made the two choices this review was asked to consider: on
  2026-06-05 it dropped cpctelera for JSP as the CPC graphics engine (cpctelera
  is byte-aligned, so sprites would move in 4-pixel steps in mode 1), and it
  chose JSP mode 1 as the first mode.

### 1.2 What it costs to resume it (trial merge, 2026-12-15)

The branch is 336 commits ahead of `main` and 717 behind. A throwaway trial
merge (branch side kept on every conflict, JSP set to v0.3.0) gave these facts:

- Only 46 files were changed on both sides. `main`'s side of them is about
  1,630 changed lines: `datagen.pl` +420/-96 in 62 commits (about 30 separate
  fixes), `loadertool.pl` +159/-40, `gfx_jsp.c` +145, `gfx.h` +139 (the
  written backend contract), the Makefiles about +170, `banktool.pl` +73. The
  rest of `main`'s 717 commits are new test files that do not conflict.
- 27 paths conflict textually. The largest is `datagen.pl`, which the branch
  emptied into modules while `main` kept fixing the single file.
- The mechanical result does not build. Three breaks appeared at once: a
  Makefile left without its closing `endif`; a platform name glued together as
  `zxcpc464`; and `cell_to_pixel_coord`, whose return type both sides changed,
  differently (a design clash, not a typo).
- `main`'s tool tests on that tree: 467 of 2,661 assertions fail, in 28 of 49
  files. Five kinds: `main`'s datagen fixes missing from the modules; golden
  files that differ because the branch emits new macros and includes; tests
  that copy `Makefile-128` and `mmap.inc` by name; the rewritten
  `loadertool.pl`; a clash in the config file layout.
- The build, unit, integration and performance tiers were not reached, so the
  full size of the work is not known yet.
- Independent of the merge: the branch's CPC code was written for a JSP commit
  (51e2fb9) that is not in today's JSP repository. JSP v0.3.0 moved its data
  block from `0x9800` to `0xA000-0xBFFF`, no longer lets the addresses be
  overridden from the command line, renamed its asset tool, clips sprites per
  cell, and largely rewrote `lib/cpc` on 2026-12-13..15. The CPC part of
  `gfx_jsp` has to be rewritten whatever the route.

Conclusion: integrating is cheaper than restarting *(inferred from the figures
above)*. Restarting would redo roughly 8-10 thousand lines of working, reviewed
code and lose the datagen split; integrating re-applies about 1.6 thousand
lines and adapts tests, with `main`'s test suite as the check the old branch
never had. The unknown is the tail of design clashes, which is why the
integration has two gates (section 6, phase 1).

### 1.3 What is sound in the old plan and its code

- JSP as the only graphics engine on CPC; SP1 stays ZX-only.
- `gfx.h` as the only graphics seam, with no second layer above it.
- Two-layer colour model: pixels everywhere, attributes on ZX only. This is
  exactly how JSP behaves on CPC (its colour arguments do nothing there).
- Shared `game_data/` plus a `<platform>/game_data/` overlay that shadows whole
  files; the platform chosen on the command line or by a `PLATFORM` setting.
- z88dk only (`zcc +cpc -compiler=sdcc`), Caprice32 for CPC runs, disc images
  made by z88dk itself.
- Facts proven on Caprice32: RAM banks 4-7 page in at `0x4000` through Gate
  Array configurations `0xC4-0xC7` (not `0xC3`); the firmware can load a file
  into a paged bank; a RAGE1-owned IM 1 handler at `0x0038` that divides the
  CPC's 300 Hz interrupt by six gives the 50 Hz tick; z88dk's bank sections
  with its stock `loadbanks` boot code load the banks.
- Lessons it paid for: a bank window in the middle of memory needs an explicit
  placement rule and a check on the link map; one large firmware file read
  cannot share a boot with other reads; a fixed `#pragma` silently overrode the
  configured stack address for days.

### 1.4 What is weak or obsolete in it

- **The 6128 window placement.** The screen stayed at `0xC000`, so the bank
  window had to go to `0x4000`, in the middle of the program. That is what the
  bring-up fought and lost against (section 5.2 offers an alternative).
- **Tests.** Its test chapter is built on `tests/00regression`, which `main`
  replaced with five test tiers. Its performance phase assumed no speed
  measurement exists; `main` has one (`make test-perf`).
- **Stale tool and address references** throughout (cpctelera, `cpcgfx.pl`,
  `0x9800`, seven JSP modes where there are now nine).
- **Decided but never built:** `SOUND_MAP` (so every beeper sound event is
  silent on CPC), any use of `CPC_PALETTE` and `CPC_COLOR_MAP`, text and
  character sets on CPC, a CPC loading screen, and one game built for both
  machines from one `.gdata` tree, which is the goal itself.
- **Internal contradictions never swept**, for example Vortex2 on CPC (decided
  yes, documented no, rejected by the code).
- **Left-over material** from the cpctelera period: dead blit and string
  routines, proof-of-concept tools, spikes, stub games.

## 2. Where `main` and JSP are today

### 2.1 RAGE1 `main` (32f1a924)

- Graphics is behind a real seam: `engine/include/rage1/gfx.h` with a written
  contract and parity tests; the engine makes no direct `jsp_*` call. Nothing
  else has a seam on `main`: input calls z88dk `in_*`, sound is
  `beeper_*`/`tracker_*` (the old branch adds both layers).
- Five test tiers that the old branch never saw: tool tests (T), builds (B),
  unit programs (U), whole-game scenarios (I), performance budgets (P). All
  assume ZX and the jnext emulator.
- New build features every Makefile must carry: out-of-tree builds
  (`RAGE1_OUT_DIR`), the `jsp-check` guard, the JSP sprite registry sized per
  game.
- About 30 datagen fixes, each with a tool test (stricter validation, hex
  values, codeset and dataset rules, output independent of hash order).
- JSP moved to v0.3.0; `gfx_jsp` clips per cell.
- The engine is built on z88dk's new C library (`-clib=sdcc_iy`). z88dk has
  only the classic library for the CPC (checked in `lib/config/cpc.cfg`); the
  old branch already builds the engine on it.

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
  *(JSP v0.3.0. Since v0.4.0, #369: the block is packed per mode; mode 1 and
  1_MONO use `0xB0B3-0xBFFF` and the stack starts at `0xB0B3`.)*
- JSP never calls the firmware and its tables overwrite firmware variables, so
  after `jsp_init()` the firmware cannot be used *(inferred)*: all disc loading
  must finish first. The old branch's own keyboard scan and interrupt handler
  already cover the rest.
- Asset tool: `gfxgen.pl --platform cpc` converts PNG regions and assigns pens
  per call; it has no fixed-palette option and no function a program can call.
- Speed, from JSP's own figures: 5 moving 16x16 sprites in mode 1 cost about
  2 frames per update; a full-screen redraw costs 9 frames or more.
- JSP tests CPC with Caprice32 screenshots and with `z88dk-ticks` (exact
  T-states, no emulator, no display).

## 3. Approach of the reworked plan

1. **Integrate first.** The epic branch `epic120-multiplatform` starts from
   `main`. A sub-issue branch merges `cpc_banked_bringup` into it and repairs
   the result until `main`'s ZX test tiers are green, with two gates where the
   owner can stop it. CPC builds are parked during this phase.
2. **Then bring the 64K CPC build back on JSP v0.3.0**, in mode 1, with the
   same minimal game the branch ran.
3. **Then finish what the old plan left open**, in this order: colour, the
   rest of the engine on 64K, 6128 banking, the other video modes.
4. **Each phase ends with an owner checkpoint** and a measured report; later
   phases are revised with what was learned.
5. **ZX must not change:** after the integration, every sub-issue keeps the ZX
   test tiers green and, where it touches shared code, the ZX binaries
   byte-identical.

## 4. Design points

### 4.1 Platform axis (from the old branch)

A `PLATFORM` game setting (`zx48`, `zx128`, `cpc464`, `cpc6128`), also settable
on the `make` command line; `ZX_TARGET 48|128` keeps working. Datagen emits two
families of macros, the machine and the memory model (banked or not). On a CPC
platform the sprite engine is always JSP.

### 4.2 Screen geometry

A ZX game area is at most 32x24 cells and mode 1 gives 40x25, so the same maps
run on both machines with no overlay. The old branch already made positions
16-bit on CPC (8-bit on ZX), so a CPC-only game can also use columns 32-39.
Where the 32x24 area sits inside the 40x25 screen (left or centred) is a
setting to add in phase 2.

Mode 0 has 20x25 cells: those games need their own maps.

### 4.3 Colour

- Mono: pen 1 on pen 0, two palette entries per game.
- 4 colours: a game-wide palette of 4 inks (`CPC_PALETTE`) and a table from ZX
  colour names to pens (`CPC_COLOR_MAP`), with a default and a per-game
  override. Both settings are parsed on the old branch and used by nothing
  yet. Datagen packs each cell with "set pixel = pen of its ink, clear pixel =
  pen of its paper". More than two pens inside one cell or sprite needs PNG art.
- Datagen owns the pen assignment for the whole game, because JSP's tool
  assigns pens per call.

### 4.4 Text

JSP has no font on CPC and RAGE1 games without a custom character set rely on
the ZX ROM font. Options: copy the CPC firmware's own 8x8 font out of the lower
ROM at boot *(to verify: address and layout)*, or ship a font file. Glyphs are
8 bytes in mono and must be expanded to 16 bytes in 4-colour mode 1.

### 4.5 Interrupts, input, sound (from the old branch)

- Interrupts: IM 1, RAGE1's handler at `0x0038`, firmware off after loading,
  300 Hz divided by six. To re-check: that it saves the alternate registers,
  which JSP v0.3.0 uses while redrawing.
- Input: keyboard matrix scan and joystick read, a hand translation from
  cpctelera (LGPL-3.0, compatible with RAGE1's GPL-3.0; credit kept).
- Sound: the Arkos 2 player built for CPC ports exists. Missing: the
  per-platform table from sound events to AY effects, and any check that the
  music is right.

### 4.6 Tests

- `main`'s five ZX tiers are the check for the integration.
- Tier T (tool tests) and tier B (builds) extend to CPC with no emulator.
- CPC unit programs run under `z88dk-ticks`, as JSP's do: the guest computes
  its verdicts and a screen hash; no display, exact T-states.
- Caprice32 gives screenshots at a frame count (the old branch has the
  script). It has no scripted debugger, no scripted held keys and no AY log,
  so scenarios with input (menu, win, lose) and audio comparison do not port
  from the ZX tiers. This thinner tier is accepted for now (decision D8).

## 5. CPC memory maps

Common to all: both ROMs off after boot; `0x0038` holds the jump to the
interrupt handler; the image is loaded by AMSDOS `RUN"GAME` and no firmware
call is made after `jsp_init()`.

### 5.1 64K (cpc464, also runs on 664 and 6128)

| Map | Layout | Program area (code, data, bss, stack) | Needs |
|---|---|---|---|
| **F1** | Code from `0x1200` (z88dk default), stack down from `0xA000`, JSP tables `0xA000-0xBFFF`, screen `0xC000` *(since #369 on JSP v0.4.0: stack down from the packed block start, `0xB0B3` in mode 1; the AMSDOS `load_limit` `0xA6FC` bounds the loaded program)* | 36,352 B | Nothing: JSP as shipped. The old branch's map with the JSP block moved from `0x9800` |
| F2 | F1 with code from `0x0200` | 40,448 B | Check that the firmware loader tolerates it on a 464 (the old branch ran `0x0200` on an emulated 6128 only) |
| F3 | F2 with JSP's tables packed for the mode (JSP v0.4.0, #369: 3,917 B in mode 1/MONO, 4,173 B in 1_IMASK), the stack right below them | 42,236 B loaded image (0x0200 up to `load_limit` 0xA6FC; the 2,231 B above it hold only the stack) | Done: the cpc464 default (#382). Since #456 the code is from `0x0100` (42,492 B), and in mode 2 the stack is at `0x0040-0x00FF` (40,806 B, up to JSP's tables). Since #457 the bss is not loaded and may use the RAM above `load_limit`, and since #459 the stack is at `0x0040-0x00FF` in every mode (`doc/design/CPC-MEMORY-MAP.md`) |

For comparison, ZX 48K with JSP has 33,024 B (`0x5F00-0xE000`; 34,560 B,
`0x5F00-0xE600`, since #455), and
`minimal_jsp` is 19,022 B there. 4-colour mode 1 doubles the size of graphics.

Recommendation: F1 first, F2 once verified, F3 only if a real game needs the space. *(Superseded by D24: F3 is task 8.3; its JSP change shipped in JSP v0.4.0, #369. Superseded by D25: F2 is the cpc464 default since #367, verified on emulated 464 and 6128; minimal_jsp had 19,642 B free under F2. #382: since JSP v0.4.0 every cpc-flat build packs the tables, so F2 = F3, and F1 = F3 with the code from 0x1200; F3 is the cpc464 default. minimal_jsp has 19,106 B free in F3 and 15,010 B in F1. Packing gains 2,044 B, not ~4.2 KB, because of `load_limit`. The cpc464 default_jsp fits only in F3, with 501 B free (#444).)*

Notes from the JSP implementer of jsp#29 (2026-12-15), to check in task 2.3:

- *(verified in cap32, #377)* An image loaded by AMSDOS probably cannot reach past about
  `0xA6FB`, because loading would overwrite AMSDOS's own RAM. Above that, only
  uninitialised data and the stack can live, not loaded code or data.
- z88dk's CPC startup puts its floating-point accumulator at `0xA680` and caps
  the heap at `0xA600`, both inside JSP's block, as with the old layout. A
  program that uses floats or `malloc` together with JSP clashes with it.

### 5.2 128K (cpc6128)

Hardware facts: extra RAM appears only at `0x4000-0x7FFF` (four banks); the
video hardware always shows the base RAM, whatever is paged; the CRTC can show
any of the four 16K pages of base RAM as the screen.

**Map C, "window in the middle"** (what the old branch did, in several variants):

| Range | Content |
|---|---|
| `0x0040-0x3FFF` | interrupt handler, bank switch, everything that runs while a bank is paged |
| `0x4000-0x7FFF` | bank window; the base RAM here holds code and data usable only while no bank is paged |
| `0x8000-0x9FFF` | dataset buffer, bss, stack (8 KB in all; about 5.5 KB left for the buffer) |
| `0xA000-0xBFFF` | JSP tables *(JSP v0.4.0: `0xB0B3-0xBFFF` in mode 1, stack below them; interim cpc-banked map until 5.1, D23)* |
| `0xC000-0xFFFF` | screen |

- No JSP change.
- The window cuts the program in two. Engine functions and data linked at
  `0x4000-0x7FFF` vanish while a bank is paged, so a codeset cannot call them.
  On ZX a codeset can call any home function. Each function and variable has to
  be assigned to the right side by hand, with a build check.
- Always-mapped memory is about 24 KB. Variants that move the JSP tables buy
  buffer space (up to 16 KB) at the price of a JSP change; the branch's only
  working map was one of them (tables at `0x5800-0x7FFF`).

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

**Decision (owner, 2026-12-17, #406): map S.** The 5.1 spike ran it on an emulated 6128.

Recommendation: decide between S and C with a spike at the start of phase 5
(task 5.1), building the same banked smoke test both ways. Phases 1-4 do not
depend on the choice. My expectation is that S is the better target, because
it removes the problem the old bring-up failed on *(inferred, unproven)*.

In both maps: banks 4-7 hold datasets, codesets and, later, banked engine
code. Bank contents are laid out by RAGE1's `banktool`; the bank files are put
on the disc and loaded at boot by z88dk's own bank loader, as on the old branch.

## 6. Tasks

One line per task. Sizes are rough: S = a day or less of agent work with
review, M = a few days, L = a week or more. Phases 2-8 will be revised at the
checkpoint that ends the phase before them.

### Phase 0: decisions and set-up (S)

- [x] 0.1 Route decided: integrate the old branch (owner, 2026-12-15)
- [x] 0.2 Owner answered the decisions in section 7 (2026-12-15)
- [x] 0.3 Update #120: this plan replaces the old one; the old branch is merged, not resumed
- [x] 0.4 File one sub-issue per task of phase 1 under #120 (#322-#336); phases 2 and 3 filed too (#338-#355), phase 4 too (#356-#368)
- [x] 0.5 Check that the pinned CI container (z88dk v22110) builds JSP's CPC tests and RAGE1's CPC games (#383: a55e29da; `cpc-banked-test` gap accepted, D26)
  - Result (2026-12-16, pinned image, z88dk v22110 = tag v2.3, on 405a107c + c3f7069d): JSP CPC builds and host unit tests 32/32 OK (Caprice32 comparisons not run); `make test-build` 305 PASS, 0 FAIL (native 205, variants 100; both CPC rows pass); `make all-test-builds` 14/14 ZX; `make all-test-builds-cpc` 8/9: `cpc-banked-test` fails, because `crt0-cpc-banked.asm` (copied from z88dk 2.4's CPC crt0) INCLUDEs `crt/classic/*.inc` files that v22110 doesn't have. CI's `make test-build` doesn't build that game. The image also had no `yq`, and that broke all five cpc6128 games; c3f7069d fixes it (Perl YAML instead of yq)

### Phase 1: integrate `cpc_banked_bringup` with `main` (L)

Work on one sub-issue branch off the epic branch. CPC builds are parked until
phase 2. Exit: gate 2 passed and the branch merged into the epic branch.

- [x] 1.1 Merge `cpc_banked_bringup` into a sub-issue branch of the epic; resolve the 27 textual conflicts, taking `main`'s tests and JSP v0.3.0 (#322: afcc7232, 90e0062e)
- [x] 1.2 Makefiles: `RAGE1_OUT_DIR`, `jsp-check`, registry size and the test-suite include carried into the per-platform Makefile family (#323: 65c5bd5b)
- [x] 1.3 Datagen: `main`'s fixes (62 commits, about 30 changes) re-applied in the `lib/RAGE/Datagen` modules, checked by the 18 datagen tool tests (#324: 342404a3)
- [x] 1.4 `loadertool.pl`, `banktool.pl`, `lowmemsym.pl`, `check_mmap_sections.sh`: `main`'s changes re-applied in the branch's versions; one definition of the codeset banks in the config file (#325: 06f98513)
- [x] 1.5 Engine clashes settled one by one (`cell_to_pixel_coord` type, `hero.c`, `flow.c`, `game_loop.c`, `main.c`, `collision.c`, `enemy.h`) (#326: 2dd54795)
- [x] 1.6 `gfx_jsp` for ZX taken from `main` (per-cell clipping, written contract); its old CPC part removed until phase 2 (#327: 907a3ff2)
- [x] 1.7 The broken 6128 memory-map commits backed out to the last map that drew (a392d15c); CPC targets left out of `all-test-builds` for now (#328: 4d49bc65)
- [x] 1.8 Old test framework `tests/00regression` and the old CI workflow removed in favour of `main`'s tiers; its Caprice32 script kept (#329: 65c5bd5b)
- [x] 1.9 Tool tests adapted: golden files regenerated and each difference reviewed; test sandboxes know the per-platform Makefile and linker-map names (#330: 5a15f4d9)
- [x] 1.10 **Gate 1:** every ZX test game builds and tier T is green; report the number and kind of design clashes found; owner decides go or stop (#331: 5a15f4d9, owner go 2026-12-15)
- [x] 1.11 Tier U adapted to the renamed engine files; feature-coverage test taught the new `BUILD_FEATURE_*` macros (#332: ff2373f7)
- [x] 1.12 Tiers B, U, I and P green on ZX (#333: 6c43da29; full run on the integration branch at gate 2)
- [x] 1.13 ZX binaries of every test game compared with `main`'s: identical, or each difference explained (#334: f455a2b3; 8 of 13 identical, 5 differ only in bank_4 by link order)
- [x] 1.14 **Gate 2:** independent review of the whole integration; merge into the epic branch; owner checkpoint (#335: review APPROVE e3d16fc3; tiers B 297, T 2864, U 453, I 77, P 42 all pass; owner checkpoint decided ahead, D15-D17)
- [x] 1.15 Old plan documents moved to `doc/obsolete/multiplatform-plan/`; dead cpctelera blit and string code, proof-of-concept tools and spikes deleted (decision D13) (#336: 026639b6; CPC test games kept, owner)
- [x] 1.16 Stale comments and stray files left by the merge (old-plan paths, audio HAL wording, root `btile.c`, unused T-cov-01 allow entry) (#370: comments d89e8cc5; root `btile.c` removed 82c268d6, owner OK)

### Phase 2: 64K CPC running again on JSP v0.4.0, mode 1 (M)

Exit: the minimal game built for `cpc464`, playable in Caprice32 with keyboard.

- [x] 2.0 JSP pin moved to v0.4.0 (data block packed for the built mode, jsp#29); ZX binaries unchanged, checked with `tools/binary-compare`; tasks 2.1-2.3 then use v0.4.0's layout and stack address (#369: 300f2401)
- [x] 2.1 `Makefile-cpc-flat` moved to JSP v0.4.0: `lib/cpc` sources, mode flags, stack at the start of v0.4.0's data block (#338: b35463a6)
- [x] 2.2 CPC part of `gfx_jsp` rewritten for v0.4.0: 14-byte sprite structure, widths in screen bytes, per-cell clipping, 40x25 grid, video mode, palette and border in `gfx_init` (#339: b35463a6)
- [x] 2.3 Memory map F1 in the config file; link-map range check; `make mem` report for CPC (#340: b35463a6)
  *2.3 note after #369 (JSP v0.4.0): the cpc-flat stack top is JSP's block start for the game's mode, computed from `JSP_CPC_DATA_START` (0xB0B3 in 1_MONO and 1), not a config value. The AMSDOS `load_limit` 0xA6FC now bounds the program: minimal_jsp has 15,546 B free (was 13,502); 0xA6FC-0xAFB2 is stack-only. BSS is in the loaded image (until #457: since then the bss is not loaded and may use 0xA6FC-0xAFB2). Floats and malloc fail to link (no maths library, no heap). 0xA6FC was measured in cap32 by #377: 0xA6FC-0xA6FF and 0xA700+ hold live AMSDOS data; an image ending at 0xA740 is refused.*
- [x] 2.4 Interrupt handler re-checked against JSP v0.3.0's register use (#341: b35463a6)
- [x] 2.5 `CPC_MODE` game setting selecting JSP flags and datagen cell format; first value `1_MONO` (#342: b35463a6)
- [x] 2.6 Mono build of the minimal game: datagen's ZX 1 bpp output linked unchanged (#343: b35463a6)
- [x] 2.7 Text on CPC: firmware font copied from the lower ROM at boot (a font file if that proves impractical), glyph registration, print path with colour codes ignored (#344: 372079da)
- [x] 2.8 `debug_panic` and other writes to fixed ZX addresses made safe on CPC (#345: b35463a6)
- [x] 2.9 `games/minimal_jsp` built for `cpc464` from its own unchanged `game_data`; the `minimal_cpc` stub retired (#346: minimal_jsp on cpc464 merged b35463a6; `minimal_cpc` retired d6a1c013, owner OK)
- [x] 2.10 Position of the 32x24 game area inside the 40x25 screen as a setting (#347: 372079da)
- [x] 2.11 Tests: CPC build in tier B; tier T cases for the CPC datagen paths; a Caprice32 screenshot check (#348: e4a68dd7; tier C = `make test-cpc`)
- [x] 2.12 Report: sizes, free memory, frame cost on CPC, what broke; owner checkpoint (#349: f25dcf38; CPC ~1.4x ZX per update, both 50 updates/s; checkpoint decided ahead by D15; found #371)
- [x] 2.13 Follow-up (found by 2.12): CPC main loop ran up to 6 times per frame under the 300 Hz interrupts; halt until the frame changes, CPC only (#371: be1bc0e6)
- [x] 2.14 Follow-up (found during 2.13): `all-test-builds-cpc` builds every CPC test game again (`cpc-hello`, `cpc-banked-test`), on JSP v0.4.0 (#374: 300f2401)
- [x] 2.15 Follow-up (review of 2.0/2.14): `make mem` and check B-23 for a cpc-flat build without JSP; stale CPC map texts (#377)

### Phase 3: 4-colour mode 1 (M)

Exit: the same game in 4 colours, chosen by `CPC_MODE 1`.

- [x] 3.1 The branch's mode 1 packer checked byte for byte against JSP v0.3.0's `gfxgen.pl --platform cpc --mode 1` (its old tests name a tool that no longer exists) (#350: 0285b573)
- [x] 3.2 Cell-size-aware btile dedupe for 16-byte cells (#351: 0285b573)
- [x] 3.3 `CPC_PALETTE` and `CPC_COLOR_MAP` put to use: palette set in `gfx_init`, pens chosen per cell from its ink and paper (#352: ca0bb948)
- [x] 3.4 Character set expanded to 16-byte glyphs (#353: ca0bb948)
- [x] 3.5 PNG art with more than two pens per cell, for btiles and sprites (#354: ca0bb948; pixel in PIXELS+MASK follow-up #373)
- [x] 3.7 Follow-up (D19): datagen checks that every `*_AREA` fits inside the `CPC_SCREEN_POSITION` game area (#372)
- [x] 3.8 Follow-up (D20): a pixel set in both PIXELS and MASK is ink in `1_MONO` as on ZX, an error in `CPC_MODE 1` (#373)
- [x] 3.9 Follow-up (owner, 2026-12-16): CPC/ZX test-game lists chosen by each game's `PLATFORM`, not by name (#375)
- [x] 3.10 Follow-up (found by 3.7): ZX builds check that every `*_AREA` fits on the 32x24 screen (#376)
- [x] 3.6 Reference screenshots for mono and 4 colours; size and speed comparison; owner checkpoint (#355). *JSP v0.4.0, cpc464: free 15,546 B mono, 14,739 B 4-colour; 4 colours about 4% faster than mono; CPC 1.3-1.5x the ZX time per update. Owner saw both versions 2026-12-16.*

### Phase 4: complete engine on 64K CPC (L)

Exit: every test game that builds for ZX 48K also builds and runs on `cpc464`, with sound, and so does the 48K-style variant of `default_jsp`.

Added exit (owner, 2026-12-17): the owner reviews everything phases 1-4 added and likes it, and `cpc464` games build in mode 1 with four colours. The epic may then merge into `main` before phase 5.

- [x] 4.1 A small seam for game code: border, wait-for-key, key names, so test games' menus compile on both machines (#356; merged dd729bed)
- [x] 4.2 Controller selection and key redefinition on CPC, through overlays where the code cannot be shared (#357; merged dd729bed)
- [x] 4.3 Sound effects: per-platform table from sound events to AY effects (`SOUND_MAP`) (#358; merged 9ee05da9)
- [x] 4.4 AY music on CPC checked by a tool (register writes against the ZX build of the same song) *(to verify: feasible under `z88dk-ticks`)* (#359; merged 9ee05da9)
- [x] 4.5 Vortex2 music on CPC: player built for CPC ports, datagen accepts it there (#360; merged bccb39b6)
- [x] 4.6 Tracker music on a 48K ZX with an AY add-on: datagen accepts it, player resident (#107; #361 closed as its duplicate; merged bccb39b6)
- [x] 4.7 `input_inkey()` removed from the input layer; games moved to scancode capture with their own key table (#362; merged dd729bed)
- [x] 4.8 Controller types split per platform: Kempston and Sinclair on ZX only, joysticks on CPC only (#363; merged dd729bed)
- [x] 4.9 `minimal`, `mapgen` and `sub_bufs_48` content on `cpc464` (as JSP builds); SUBs on a non-banked CPC (#364: c11f980e)
- [x] 4.10 `default_jsp` as a 48K-style variant on `cpc464`: a `cpc464/` overlay with no banking (one resident dataset, no codesets or 48K-style codesets, music resident if it fits, content trimmed only where memory forces it), playable in Caprice32 (decision D14) (#365: d4eb8d7c)
- [x] 4.11 CPC unit tests under `z88dk-ticks`; Caprice32 screenshot scenarios; CI job (#366: 305b80cd)
- [x] 4.12 Memory map F2 (code from `0x0200`) verified on an emulated 464 (#367: 0829cc8d)
- [x] 4.13 Documentation: CPC memory map, building for CPC, new game settings; owner checkpoint (#368: be8db7cd)
- [x] 4.14 Follow-up (owner, 2026-12-16: fewer test runs): binary-compare caches reference builds, one build per ref commit and game (#384: 3f881d75)
- [x] 4.15 Follow-up (found by 4.5): Vortex2 on CPC plays about 10 semitones low; CPC periods as for Arkos 2 (#385: f35e178a)
- [x] 4.16 Follow-up (found by 4.6): 48K builds fail when the main binary overlaps the SP1 data (#386: eab4e0a0)
- [x] 4.17 Follow-up (found by 4.6): Arkos 2 music without `FX_CHANNEL` probably fails to link on ZX (#387) — not reproducible at f1081f73, closed
- [x] 4.18 Follow-up (found by 4.11): the CI `cpc-units` job runs green in the pinned z88dk 2.3 image before the epic lands (#388: d1ed7a47)
- [x] 4.19 Follow-up (found by the 4.3, 4.11 and 4.12 reviews): binary-compare picks ZX games by `PLATFORM`, not by name (#389: 3f881d75)
- [x] 4.20 Follow-up (found by 4.13): an external CPC game built with `Makefile.game` fails copying back `game.tap` (#390: ed522dbd)
- [x] 4.21 Follow-up (found by 4.13): a CPC game without `SPRITE_ENGINE JSP` defaults to SP1 and fails unclearly (#391: ed522dbd)
- [x] 4.22 Follow-up (found by 4.9): cpc-flat `game.cpc`/`game.cdt` carry two AMSDOS headers and hang (#392: e020a9d1)
- [x] 4.23 Follow-up (found by 4.12): `CPC_CRT_ORG_CODE` has no lower bound (#393: ed522dbd)
- [x] 4.24 Follow-up (found by 4.1): `blobs`, `crumbs`, `damage_mode` call `bit_beepfx()` directly, so no CPC build (#394: 668e437c)
- [x] 4.25 Owner decision (phase 4 checkpoint): the CPC pause key is Y, as on ZX (#395: 172026f8)
- [x] 4.26 Owner decision (phase 4 checkpoint): the CPC SUB of `sub_bufs_48` waits for a key and loses the name `sp1buf` (#396: 172026f8)
- [x] 4.27 Follow-up (found by 4.22): cpc-banked `game.cpc`/`game.cdt` have the same double AMSDOS header and broken 2cdt call; fix with phase 5 (#397); done in #408. Done in #408 (merged fc232ef9): game.cpc without a second AMSDOS header, 2cdt -n -r (#397)
- [x] 4.28 Owner request (phase 4 checkpoint): `default_jsp` on `cpc464` in mode 1 with colours; measure the fit first; regular mode 1 884 B over, `CPC_MODE 1_IMASK` added, 735 B free (#399: 1be48779)
- [x] 4.29 Owner review (owner, 2026-12-17): list of everything added, one line each, split user-facing / internal; explanations and the changes the owner asks for (new directive names, defaults). Done 2026-12-17: changes in 4.34 (#403), phase 5 items 5.14 (#402) and 5.15 (#404)
- [x] 4.31 Follow-up (owner, 2026-12-17: default_jsp CPC intro box grows very slowly): CPC `input_pause()` waits ~20x longer than asked; now timed by the 300 Hz interrupt, 100 ms takes 98 ms (#400: d3fa10e0)
- [x] 4.32 Follow-up (found by 4.28): `default`, `default_jsp` and 7 more test games: LIVES_AREA overlaps TITLE_AREA at col 10, titles lose their first letter, ZX and CPC; TITLE_AREA now cols 11-20 (#401: ea1bd4d5)
- [x] 4.34 Owner review result (2026-12-17): names, defaults and docs changed as decided on the review list (R01-R19; `CPC_MODE` default `1`) (#403); merged 85ea88e2, grep-warning fix 0dd49f97
- [x] 4.35 Owner decision on R02 (2026-12-17): JSP is the default for every CPC game (every RAGE1 game has a screen and a sprite engine); `games/cpc-hello` removed (#405); merged 9d6341d0
- [x] 4.36 Follow-up (found by the epic CI run 50195307401): T-aytrace-02/03 fail on z88dk 2.3, JSP's ticks_crt0 includes 2.4-only CRT pieces; blocks the merge to main (#411); merged cca48292
- [ ] 4.30 Optional (owner, 2026-12-17): merge the epic into `main` after 4.29, then continue with phase 5

### Phase 5: CPC 6128 banking (L)

Exit: the 128K test games run on `cpc6128` with datasets, codesets and music.

- [x] 5.1 Spike: one banked smoke test (1 dataset, 1 codeset) built with map S and with map C on JSP v0.4.0; measure; owner picks the map. The smoke test replaces `cpc-banked-test`, which is redesigned here, crt0 included (owner, 2026-12-16) (#406; started 2026-12-17, minimal: S proof of concept + memory budget of both maps) (#406). Done 2026-12-17: owner picked map S. Spike: a standalone map S program ran on an emulated 6128 (firmware off, screen at 0x4000, JSP drawing there, a bank paged at 0x4000 calling home code with interrupts on, image above AMSDOS moved at boot, keyboard), all PASS; budget for default_jsp S ~8K free and ~11.5K buffer, C ~1-1.5K and ~8.3K. Not done here: loading banks at boot, and the RAGE1 smoke test that replaces cpc-banked-test (both move to 5.6, with #378)
- [x] 5.2 JSP changes the chosen map needs, released as a JSP tag, RAGE1 pin moved (jorgegv/jsp#31: build-time screen base 0x4000, table addresses that follow it); when jsp#31 is closed, move the pin to JSP v0.4.2 (owner, 2026-12-17) (#409); merged 7eb4ee2d, JSP v0.4.2 (2ea9f811), cpc464 and ZX JSP games byte-identical
- [x] 5.3 Hardcoded banking values left in engine and tools (`0xC000`, port `0x7FFD`, 16384, bank lists) replaced by the per-platform config values; ZX byte-identical (#407); merged 7bef2675, ZX byte-identical
- [x] 5.4 Build check that nothing needed while a bank is paged lies inside the window (#408); merged fc232ef9 (tools/check-cpc-banked-map.sh)
- [x] 5.5 Datasets on CPC: buffer placement, decompression from the window, build-time size guard (size guard and buffer at 0x0100 done in #412; stack moved to 0x0040-0x00FF to reclaim 192 bytes, owner 2026-12-18: #415); merged 985a95fb (#415)
- [x] 5.6 Disc boot with bank files, as on the old branch; relocation stage if map S (#408, with the smoke test replacing cpc-banked-test, #378, and #397); merged fc232ef9: boot stage loads bank files, own crt0; cpc-hello-banked, cpc-bswitch-test, cpc-isr-test removed (owner OK 2026-12-18)
- [x] 5.7 Keyboard input on the banked build (never worked on the old branch) (#412, merged d5b2095e: hero moves with the keyboard on a 6128, tier C move case)
- [x] 5.8 Codesets on CPC (#418); merged dc0d7ac7: no engine change needed, cpc-banked-test covers banks 5-7, nested bank-4 calls and the ISR over a codeset
- [x] 5.9 Banked engine code on CPC (bank 4) (#413, merged 05e668d2: engine banked code, tracker and AY backend in bank 4, as ZX 128)
- [x] 5.10 SUBs on banked CPC (#419); merged 5492d3c2: BASIC loader runs the SUBs (cpc464 model), then RUN"MAIN; sub_bufs_128 cpc6128 overlay
- [x] 5.11 `default_jsp` and the other 128K test games on `cpc6128`, with AY music (#413: default_jsp, with 5.9 if it does not fit; #414: the other 128K test games, Vortex2 in bank 4); merged 05e668d2 (#413), 51e6bbbd (#414)
- [x] 5.12 Tests and documentation for the banked build; owner checkpoint (second review approved 2026-12-18). Docs and comments behind the code (found by the phase 5 list): #423, merged 8882b68e. `make mem` on cpc6128 (owner, 2026-12-18): #424, merged 546fa6b3. Owner review (2026-12-18), as in 4.29: list of everything phase 5 added, one line each, user-facing / internal; then merge the epic into `main`, push, CI, and go on with phase 8. Phases 6 and 7 come last (owner, 2026-12-18) Owner review follow-ups (2026-12-18): #425 = R13 CI cpc6128 builds and tier C (#426, merged 2876e2ec; tier C nightly in test-full, owner OK), R14 reviewer test gaps (#427, merged 75a3d435; CPC SUB test game renamed `sub_bufs_cpc`, owner), R15 binary-compare names (#428). U35 SOUND effects on cpc6128, code in bank 4 (#429, merged 5ddbb256).
- [x] 5.13 Follow-up (found by the 2.0 review): `cpc-banked-test` builds but does not run, its codeset bank is never packaged or loaded (#378); folded into 5.1, whose redesigned smoke test must also run (owner, 2026-12-16); moved to 5.6 with the smoke test (2026-12-17); done in #408 (merged fc232ef9)
- [x] 5.14 Owner request (2026-12-17, moved to phase 5): CPC test games centred on the 40-column screen with `CPC_SCREEN_POSITION LEFT=4`; default stays 0 (#402); merged ac5d9703, 7 cpc464 games at LEFT=4
- [x] 5.15 Owner review (2026-12-17, U67): ZX defaults to the keyboard controller, as CPC does (#404); merged 009e4fe7
- [x] 5.16 Follow-up (found by #407): binary-compare misses the CPC outputs (GAME.BIN, game.dsk), so a CPC difference reads IDENTICAL (#410); merged 2a2b4663
- [x] 5.17 JSP v0.4.2 and the rest of the engine linked on map S; `cpc-banked-test` runs as a game on a 6128, keyboard included (5.7) (#412); merged d5b2095e
- [x] 5.18 Follow-up (found by #415): on CPC the Arkos2 player moves SP into song data while the 50 Hz tick runs with interrupts on; a 300 Hz interrupt can corrupt the song (#421, merged 54884e50)
- [x] 5.19 Owner decision (2026-12-18, after #419): SUBs on cpc6128 as on ZX, loaded and run by the boot stage with the firmware off; ZX SUB options (bank, COMPRESS, ORG ≠ LOAD) on cpc6128; cpc464 keeps its model (#422); merged 69985a8d (no BANK= option: banks have no load-time gap a SUB could reuse; one-shot banked code is a codeset; owner 2026-12-18)

Phases 6-8 are tracked under the follow-up epic #420 (#120 covers phases 0-5 and is near GitHub's limit of 100 sub-issues; owner, 2026-12-18). Order: phase 8 first, then 6 and 7.

### Phase 6: other video modes (M-L)

Cheapest first; the owner can stop after any of them. Exit: `CPC_MODE` accepts
every JSP configuration, each with a demo and a reference screenshot.

- [x] 6.1 Mode 1 imask (pen 0 transparent, sprites half the size): datagen output without mask bytes; done early as `CPC_MODE 1_IMASK` in 4.28 (#399: 1be48779), used by default_jsp cpc464 and the 7 cpc6128 games with tier C refs
- [x] 6.2 Mode 2 (80x25, 2 colours): ZX 1 bpp assets as they are; origin and aspect handled (#430, merged 3df54701)
- [x] 6.3 Mode 0 (20x25, 16 pens): 4 bpp packer, 16-ink palette, PNG-only art, CPC-specific maps through an overlay; JSP gfxgen mode 0 pen bit order worked around in datagen (#431, merged f2f81927)
- [x] 6.3a Move to JSP v0.4.3 (mode 0 pen bit order fixed in gfxgen, jorgegv/jsp#32) and drop the `hw_pen_grid` workaround (owner, 2026-12-19) (#439, merged 395a1c17)
- [x] 6.4 Mode 0 imask: mode 0 with graph-only sprites, pen 0 transparent, `CPC_MODE 0_IMASK` (#432, merged 1808bb18)
- [ ] ~~6.5 Byte-aligned "fast" variants of modes 2, 1 and 0~~ dropped (D15)
- [x] 6.6 Palette change at run time: a flow action on CPC, nothing on ZX; `DO CPC_SET_INK PEN=<0..15|BORDER> FW=<0..26|colour name>`, start inks restored at each new game (#433, merged fb139bcb)
- [x] 6.6a T-cov-01 coverage of `CPC_SET_INK`: UC-core-05 on the CPC, T-cov-01 counts the CPC tier U programs (#438, merged 61d568db)
- [x] 6.7 A demo and reference screenshots per mode; documentation; owner checkpoint (#434, merged 61d568db; checkpoint done 2026-12-20, mode 0 text fault filed as #447; the owner sees the demos again after #447)
- [x] 6.8 Follow-ups of the owner's phase 6-8 review (owner, 2026-12-19: all as phase 6 follow-ups):
  - [x] 6.8a CPC games with `CPC_PNG_DATA` do not need ZX art (R03) (#440, merged cb30e31f)
  - [x] 6.8b Datagen checks: pen 0 in IMASK sprites warns, SUBs + `LOADING_SCREEN` on cpc464 fails in datagen, `CPC_SET_INK` pen range per mode and nothing on ZX, `CPC_PALETTE` per mode (R04, R09, R12, R13) (#441, merged cb30e31f)
  - [x] 6.8c `LOADING_SCREEN` video mode option, independent of the game mode (R08) (#442, merged 3c73d808)
  - [x] 6.8d `2cdt` a required tool, like `bas2tap` (R16) (#443, merged e6996b4a)
  - [x] 6.8e Docs mismatches U30-U33 (#444, merged e6996b4a)
  - [x] 6.8f Nightly tier C split into parallel jobs (R07) (#445, merged e96beac1)
  - [x] 6.8g Mode 0 text glyphs drawn wrong, found at the #434 checkpoint (#447, merged 75436fac)
  - [x] 6.8h IMASK pen 0 warning only for CPC art (`CPC_PNG_DATA`) sprites (owner, 2026-12-20, R04 follow-up) (#448, merged 97918a47)

### Phase 7: engine speed, both machines (M-L, optional, D27)

Optional (owner, 2026-12-18, D27). The phase dates from when JSP was slow on
CPC, which is probably no longer the case. It comes last: after phases 8 and 6
are merged to `main`, step 7.0 is done and the owner reviews most of the CPC
test games by hand, then decides whether to do 7.1-7.7 now or leave them for
the future.

- [x] 7.0 Analysis, no code changes: read the per-frame paths in detail (engine loop, enemies, bullets, btiles, collision, animation, text, the existing asm), measure where frame time goes on ZX and CPC, list the remaining candidate optimizations with an estimated gain and cost each, and give a recommendation: worth the time or not. Input to the owner's go/no-go (#446; owner, 2026-12-19: started during phase 6, report by the morning; 7.1-7.7 wait for the owner's decision; done: report `phase7.0-report.md`, reviewed by the owner 2026-12-20, D28)

Rules kept from the old plan's approved design: measure first; a change stays
only on a measured win; the check is behaviour (test tiers) plus measured
speed, not byte identity; no growth in total size; JSP is not touched here.
Exit: per-game speed and size changes recorded, budgets updated.

- [x] 7.1 Baselines: per-game frame cost on ZX (`make test-perf`) and on CPC (Caprice32 timing hook, D18) recorded (done by 7.0, #446)
- [x] 7.2 Per-frame clean-ups A-D of the 7.0 report: tiles below the hero, enemy BOUNCE probes, flow rule walk, `btile_draw_frame`, each measured (#449; done: merged cbe4b4d3; ZX ~4.5%, CPC ~3.4% per update; 7 CPC refs re-recorded as timing-only, owner OK 2026-12-20)
- [ ] ~~7.3 Local-to-static conversion on the hottest leaf functions~~ dropped (D28: folded into 7.2)
- [ ] ~~7.4 Compiler flag and pragma tuning per hot source file~~ dropped (D28)
- [ ] ~~7.5 Asm versions of the hottest loops~~ dropped (D28: the targets are under 1%; B removes the pixel-to-cell calls)
- [ ] ~~7.6 Existing hot-path asm reviewed~~ dropped (D28: measured, nothing to gain)
- [x] 7.6a JSP enhancements from the 7.0 report, released as JSP v0.4.4: bulk rect/row path for screen enter (jorgegv/jsp#33, J1), redraw internals visible to profilers (jorgegv/jsp#34, J2), faster CPC IMASK kernels (jorgegv/jsp#35, J3) (owner, 2026-12-20, D28; done: JSP main 09eda67 = v0.4.4, merges 39b24b0 #33, 66b741f #34, 09eda67 #35)
- [x] 7.7 Move to JSP v0.4.4; optimisation log; performance budgets re-recorded (#450; done: `external/jsp` at v0.4.4 09eda67, `profile.pl` books JSP's `smc_user` internals under their own names, tier P budgets re-recorded, log below)
- [x] 7.8 Follow-up (found by 3.6): CPC text costs about 1.9 ms per character; profile and fix the CPC text path (#379); in progress during phase 4 (owner, 2026-12-17: visible in default_jsp); done: JSP pin moved to v0.4.1 (jorgegv/jsp#30, shift-add row index), CPC screen entry −21.5%, merged ce771d8b
- [x] 7.9 Follow-up (found by the epic's final suite in the CI image): test-full tier C had no `CAP32DIR/rom`, so the TEXT checks of #447 failed (#452; done: merged a8bf6e4e)

#### Phase 7 optimisation log (#450)

Done:

- 7.2 (#449): four per-frame engine clean-ups from the 7.0 report:
  - A: the cells under the hero (cell coordinates and row once, not per cell);
  - B: the enemy BOUNCE probes (cell columns and rows once per move, `PIXEL_TO_CELL_COORD` a shift);
  - C: the flow rule walk with pointers;
  - D: `btile_draw_frame` (the frame loaded once, clipping per row).
- 7.6a / 7.7 (JSP v0.4.4, moved to in #450):
  - J1 (jsp#33): `jsp_clear_rect`, `jsp_tile_put` and `jsp_draw_background_tile` in asm, with a bulk rect path;
  - J2 (jsp#34): the redraw internals public, so `tests/perf/profile.pl` now books them (section `smc_user`) as `rd_*`/`dc_*` instead of `asm_mtx_init`;
  - J3 (jsp#35): faster CPC IMASK kernels.

Measured: deterministic idle runs (no input after the start; JNEXT `--profile`, cap32 perf hook). Columns: 4afdc83d (before 7.2) → after #449 → after v0.4.4.

- Update, µs (T): ZX at 3.5 MHz, CPC at 4 MHz.
- Screen enter: the idle run with a warp every 150 frames.
- Updates/s: the 7.0 full/move runs replayed with the measured savings; "full" includes the screen enters.

| Game | Update µs (T) | Screen enter ms | Updates/s full | Updates/s move |
|---|---|---|---|---|
| default, ZX 128 (SP1) | 15,555 (54.4 K) → 14,848 (52.0 K) → same | 528 → 512 → 512 | 30.3 → 30.9 → 30.9 | 42.7 → 43.5 → 43.5 |
| default_jsp, ZX 128 | 15,117 (52.9 K) → 14,405 (50.4 K) → same | 826 → 807 → 405 | 30.1 → 30.6 → 35.5 | 47.6 → 48.0 → 48.1 |
| minimal_jsp, ZX 48 | 2,331 (8.2 K), unchanged | 367 → 367 → 95 | 44.7 → 44.7 → 49.0 | 50 |
| default_jsp, cpc464 (IMASK) | 19,565 (78.3 K) → 18,904 → 18,571 (74.3 K) | 882 → 866 → 481 | 25.4 → 25.8 → 28.5 | 34.6 → 35.2 → 35.6 |
| default_jsp, cpc6128 | 20,467 (81.9 K) → 19,851 → 19,550 (78.2 K) | 937 → 920 → 533 | 22.7 → 23.1 → 26.6 | 38.0 → 38.6 → 38.9 |
| minimal_jsp_cpc_mode0, cpc464 | 3,047 (12.2 K), unchanged | 351 → 351 → 182 | 44.9 → 44.9 → 47.3 | 50 |

Gains:

- 7.2: −4.5% per update on ZX, −3.0 to −3.4% on CPC.
- v0.4.4:
  - J3: another −1.5 to −1.8% per update on CPC.
  - J1: screen enters 42-74% shorter on every JSP game, the biggest visible change.

Sizes (`make mem`, program bytes, after #449 → after v0.4.4):

- JSP on ZX: +72;
- default_jsp on CPC: −15;
- the mode 0 game: +49;
- SP1 games: unchanged (byte-identical).

Tier P budgets re-recorded from a container build on v0.4.4 (default_jsp worst 5.20 M → 2.24 M T, minimal_jsp 1.30 M → 0.34 M).

Tier C: 21 CPC refs re-recorded as timing-only (#450):

- 10 moved by v0.4.4;
- 11 moved by #449's timing, which its own runs did not cover;
- the stairs scenarios take fewer right taps (40 on the cpc464, 50 on the cpc6128).

Dropped (D28):

- 7.3-7.6;
- the 7.0 candidates B2 (a behaviour change), E (one banked per-frame entry), F, G, H and K: each is under +1-3% updates/s.

### Phase 8: CPC loading and map F3 (owner, 2026-12-16: all three are done, D24)

- [x] 8.1 Tape (`.cdt`) loading for a 464 without disc (#380, merged 60878972; cpc464 games with SUBs: 8.4)
- [x] 8.2 Loading screen on CPC (#381, merged 60878972; LOADING_SCREEN PNG=, mode 1)
- [x] 8.3 Memory map F3: the cpc464 default (F2's origin plus JSP v0.4.0's packed tables); the config, map check and `make mem` name it; the check requires the stack top at the packed block start; F3 vs F1 figures in CPC-MEMORY-MAP (#382, merged 55e7ff40)
- [x] 8.4 Follow-up of 8.1: tape loading for cpc464 games with SUBs (tape BASIC loader with `!` file names, no cassette messages) (owner, 2026-12-19) (#435, merged f0ff1eef)
- [x] 8.5 Follow-up of 8.2: `LOADING_SCREEN ... WAIT_ANY_KEY` on CPC waits for a key after loading, instead of a warning; cpc464 in the loading screen stage, cpc6128 after the bank and SUB files (owner, 2026-12-19) (#436, merged 9fce2448)
- [x] 8.6 Tape tier C cases: skipped unless `CPC_TAPE=1` (nightly sets it), one per tape path (5 kept, 6 removed); game behaviour is tested from disc (owner, 2026-12-19) (#437, merged 06ab2e10)

## 7. Decisions (owner, 2026-12-15)

Numbers are kept from draft 1.

| # | Question | Decision |
|---|---|---|
| D1 | Route | Integrate `cpc_banked_bringup` with `main`, with two gates |
| D2 | First CPC mode | Mode 1 mono first, then 4 colours (phase 3) |
| D3 | Geometry | Follows from D1: positions stay 16-bit on CPC as the branch has them; ZX maps run unchanged |
| D4 | The branch's renames (`GFX_BACKEND`, `Makefile-zx48/-zx128`, `audio_*`, loader directories) | Keep them, with their permanent aliases; `main`'s tests are adapted |
| D5 | 128K memory map, S or C | Decide after spike 5.1 |
| D6 | Keyboard scan | Follows from D1: the branch's translation from cpctelera is kept, with its credit |
| D7 | Mode 1 packer | Keep the copy inside RAGE1's datagen, tested byte for byte against JSP's tool |
| D8 | CPC test depth | Thinner tier for now: builds, tool tests, `z88dk-ticks` unit programs, Caprice32 screenshots |
| D9 | Font on CPC | Copy the firmware font from ROM at boot; a font file only if that proves impractical |
| D10 | Old decisions the old code did not follow | All four still wanted: Vortex2 on CPC, tracker on a 48K ZX with AY, `input_inkey()` removed, controller types split per platform (tasks 4.5-4.8) |
| D11 | Loading media | Disc first; tape is task 8.1 (required since D24) |
| D12a | Engine speed pass | Kept as a full phase for both machines (phase 7); made optional by D27 |
| D12b | Order of the other video modes | Cheapest first: mode 1 imask, mode 2, mode 0 and its imask (byte-aligned variants dropped, D15) |
| D13 | Left-overs brought by the merge | Old plan documents moved to `doc/obsolete/`; dead code, proof-of-concept tools and spikes deleted |
| D14 | `default_jsp` on CPC before banking | A 48K-style variant on `cpc464` in phase 4 (task 4.10); the full 128K game stays in phase 5 (task 5.11) |
| D15 | 2.12 checkpoint, decided ahead (owner, 2026-12-15) | CPC should not be much slower than ZX: JSP's speeds on the two machines are in the same ballpark. RAGE1 uses the pixel-positioned modes only; the byte-aligned modes are dropped (negligible gain in JSP, and they complicate RAGE1's design). If CPC is slow, the lever is phase 7 |
| D16 | 3.6 checkpoint, decided ahead (owner, 2026-12-15) | Maps F2 and F3 are not expected to be needed at first; F3's JSP change (per-mode table packing) is worth having anyway ; at the checkpoint the owner sees the game running in 4 colours (owner, 2026-12-16) |
| D17 | Map for 128K (owner, 2026-12-15) | Spike 5.1 ends with the owner's own assessment; the run stops there |
| D18 | CPC frame-cost measurement (owner, 2026-12-16) | z88dk-ticks cannot run a game (no CPC keyboard, no 300 Hz interrupts): 7.1 uses the Caprice32 timing hook from #349, its patch and scripts committed in the repo |
| D19 | `CPC_SCREEN_POSITION` (owner, 2026-12-16) | Name kept; datagen fails if any `*_AREA` falls outside the game area |
| D20 | Pixel set in both PIXELS and MASK on CPC (owner, 2026-12-16) | `1_MONO` follows ZX (drawn in ink: graphic bit packed too); `CPC_MODE 1` datagen rejects it (bg pen OR sprite pen would give a third colour) |
| D21 | CPC colour defaults (owner, 2026-12-16) | Mono pens from `DEFAULT_BG_ATTR`; mode 1: automatic palette without `CPC_PALETTE`, one pen per sprite, text in `DEFAULT_BG_ATTR`, `CPC_COLOR_MAP` maps to firmware colours |
| D22 | Mode 1 test game (owner, 2026-12-16) | A new game dir (`games/minimal_jsp_cpc_mode1`, PLATFORM cpc464, CPC_MODE 1, PNG art) with tier B and C coverage, in 3.6; tier C stays required in `make test` (cap32 + Xvfb) |
| D23 | Interim maps and defaults (owner, 2026-12-16) | cpc-banked keeps JSP's tables at the top of page C with the stack below them until spike 5.1 decides the 128K map; the RAM between `load_limit` and the stack stays stack-only (revisit in phase 7); the mode 1 test game prints a line of text so tier C covers the 4-colour font |
| D24 | Phase 8 (owner, 2026-12-16) | Not optional: 8.1 tape loading, 8.2 loading screen and 8.3 map F3 are all done in this epic |
| D25 | cpc464 code origin (owner, 2026-12-16) | Map F2 (code from `0x0200`) is the cpc464 default after #367 showed it boots on emulated 464 and 6128 (+4,096 B free); F1 (`0x1200`) stays selectable with `CPC_CRT_ORG_CODE` and tested in tier C; tape loading at `0x0200` is checked in 8.1 (#382: with JSP v0.4.0's packing this default is map F3) |
| D26 | `cpc-banked-test` in the CI image (owner, 2026-12-16) | The pinned CI image (z88dk 2.3) builds everything but `cpc-banked-test`, whose crt0 is copied from z88dk 2.4; the gap is accepted (CI does not build it); the test and its crt0 are redesigned in spike 5.1, which must also build in the CI image or with #271 (#383). No longer applies (#426, 2876e2ec): the pinned z88dk 2.4 `:test` image builds `cpc-banked-test` and every cpc6128 game; tier B builds three of them and tier C runs nightly in `test-full` |
| D27 | Phase 7 optional (owner, 2026-12-18) | Phase 7 is optional and last: after phases 8 and 6 are merged to `main`, a 7.0 analysis (code read in detail, measurements, candidate optimizations with estimated gain and cost) and the owner's manual review of most CPC test games decide whether 7.1-7.7 are done now or left for the future |
| D28 | Phase 7 scope (owner, 2026-12-20) | After the 7.0 report (#446): do candidates A-D (7.2, #449) and the three JSP enhancements J1-J3 (jsp#33-#35, JSP v0.4.4, 7.6a; JSP is touched in phase 7 by this decision); drop 7.3-7.6; 7.7 moves RAGE1 to v0.4.4 and re-records budgets (#450). Then phase 7 and the plan are done |

Still to come, each at its own point: the 128K map after spike 5.1; the go or
stop at gate 1; and the owner's yes for any JSP change this plan asks for
(build-time screen base and settable table addresses for map S, per-mode table
packing for map F3, a fixed-palette option in the asset tool).

## 8. Risks

- **The integration tail.** The trial merge reached only the tool tests. Each
  design clash like `cell_to_pixel_coord` needs a decision, not a merge. Gate 1
  exists to measure this before most of the cost is spent.
- **Silent wrong merges.** Git merged many files without a conflict; some of
  those merges are wrong. `main`'s ZX tiers and the binary comparison (1.13)
  catch them on ZX. Nothing catches them on CPC until phase 2 runs a game.
- **Speed.** JSP's own numbers suggest a CPC game will update every 2 frames or
  slower with a handful of sprites. Task 2.12 measures a real game; if it is
  too slow, the speed phase (7) is the lever (byte-aligned modes dropped, D15).
- **JSP's CPC code is days old.** Expect to find JSP defects; each goes to JSP
  as an issue and comes back as a new tag.
- **Memory with 4 colours.** Graphics double in size; the imask modes halve
  masked sprites again. Phase 3's comparison decides whether F2/F3 are needed.
- **Map S is unproven**, and so is every 128K map with JSP v0.3.0.
- **CPC tests are weaker than ZX tests**, so regressions in CPC input or audio
  can go unnoticed until someone plays the game.

## 9. What happens to the old work

- `cpc_banked_bringup` is merged into the epic in phase 1 with its history. The
  branch itself, `refactor_for_multiplatform` (an ancestor of it) and the two
  `wip/` branches are left untouched until the epic is finished.
  `wip/input-hal-hero` holds nothing that is not already on `cpc_banked_bringup`.
- Kept as it is: platform setting, overlays, input and audio layers, datagen
  modules and asset backends, per-platform Makefiles, config-driven banking,
  CPC interrupt handler and keyboard scan, the 64K CPC runtime, the bank
  switch, the disc boot with bank files, the test games.
- Rewritten: the CPC part of `gfx_jsp` (for JSP v0.3.0); the 6128 memory map.
- Replaced by `main`'s: the test framework, the CI workflows, the ZX part of
  `gfx_jsp`.
- Moved to `doc/obsolete/`: the old plan documents. Deleted: dead cpctelera
  routines, proof-of-concept tools, spikes.
