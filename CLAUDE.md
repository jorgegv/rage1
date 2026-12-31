# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

RAGE1 (Retro Adventure Game Engine, release 1) is a game engine for the ZX Spectrum and the Amstrad CPC written in C and Z80 assembly, built on the SP1 or the JSP sprite library (chosen per game). It targets both 48K and 128K Spectrum models (`zx48`, `zx128`), and the CPC 464 and 6128 (`cpc464`, `cpc6128`; JSP only). Games are defined via `.gdata` data files and compiled using z88dk with SDCC backend.

## Build Commands

Environment setup (Linux only, not needed on Windows/Cygwin):
```bash
source env.sh
```

Build the default game (uses ZX_TARGET from game config):
```bash
make build
```

Force a specific target:
```bash
make build48                          # Force 48K build
make build128                         # Force 128K build
```

Build a specific game:
```bash
make build target_game=games/minimal
make build target_game=/path/to/external/game
```

Build all test games (CI validation):
```bash
make all-test-builds
```

Build a single test game:
```bash
make build-minimal
make build-mapgen
```

Run the last build (JNext on the ZX, Caprice32 on the CPC; `make run-fuse` for FUSE):
```bash
make run
```

Memory usage report:
```bash
make mem
```

Create a new game from template:
```bash
make new-game target=<path-to-new-game-dir>
```

## Toolchain

- **Compiler**: z88dk with SDCC backend (`zcc +zx`, `sdcc_iy` clib)
- **Compression**: z88dk-zx0 (ZX0 algorithm for datasets)
- **BASIC loader**: bas2tap
- **Data generation**: `tools/datagen.pl` (Perl) - parses `.gdata` files and generates C source
- **Map generation**: `tools/mapgen.pl` and `tools/btilegen.pl`
- **Bank management**: `tools/banktool.pl`, `tools/loadertool.pl`
- **Perl 5** with modules: Data::Compare, List::MoreUtils, GD, YAML, Algorithm::FastPermute, Digest::SHA1

## Architecture

### Directory Structure

- `engine/src/` - Core engine C source (game loop, hero, enemies, sprites, collision, map, flow rules, memory management, etc.)
- `engine/include/rage1/` - Engine headers
- `engine/banked_code/` - Code that runs from banked memory (128K mode)
- `engine/src/00*` - Code that must reside in low memory (the names make the linker put it first)
- `engine/loader-zx48/`, `engine/loader-zx128/` - Loaders for the ZX (`loader48` and `loader128` are links to them)
- `engine/loader-cpc-flat/`, `engine/loader-cpc-banked/` - Loaders for the CPC 464 and the CPC 6128; `engine/loader-cpc/` has what they share
- `engine/loader-next/` - Loader of the `.nex` for the ZX Spectrum Next (`BIN_TARGET nex`)
- `tools/` - Perl/shell build tools (datagen, mapgen, banktool, etc.)
- `games/` - Test games used for CI and as examples (default, minimal, mapgen, blobs, crumbs, etc.)
- `etc/rage1-config.yml` - Engine configuration (interrupt vectors, base addresses, banked function definitions)
- `build/` - Generated build artifacts (created during build, not in repo)

### Game Data Structure

A game consists of two directories:
- `game_data/` - `.gdata` files organized in subdirectories: `game_config/`, `btiles/`, `sprites/`, `heroes/`, `map/`, `flow/`, `patches/`
- `game_src/` - Custom C/ASM code (game functions, codeset code)

### Build Pipeline

1. `make clean` - Remove previous build artifacts
2. `make config` - Copy game_data and game_src into `build/`
3. `make data` - Run `datagen.pl` to parse `.gdata` files and generate C source, headers, and `features.h`
4. Compile engine + generated + custom source into the main binary
5. For 128K: compile datasets, codesets, banked code, and bank binaries separately
6. Generate ASM loader and BASIC loader
7. Package everything into `.tap` files, concatenate into final `game-<platform>.tap`

### Key Engine Concepts

- **BTiles** (Big Tiles): Multi-cell static graphics composed of 8x8 SP1 tiles
- **Sprites**: Moving graphic entities (hero, enemies, bullets) with animation frames
- **Screens**: Game map units composed of BTiles, enemies, hotzones, and items
- **Hotzones**: Screen zones that trigger actions (screen transitions, game events)
- **Flow Rules**: Scripted game logic (checks + actions) defined in `.gdata` files, processed per-screen or globally
- **Datasets**: Groups of screen data that get swapped in/out of low memory (128K mode)
- **Codesets**: Groups of code that get bank-switched at 0xC000 (128K mode)
- **SUBs** (Single Use Binaries): One-shot loadable code blocks

### Conditional Compilation

Features are auto-detected by `datagen.pl` from game data and emitted as `BUILD_FEATURE_*` macros in `build/generated/features.h`. All engine code uses `#ifdef BUILD_FEATURE_*` guards. Custom code should include `features.h` as the first non-system include.

### Memory Layout (128K mode)

Configured in `etc/rage1-config.yml`. Key regions:
- `0x0000-0x3FFF`: ROM
- `0x4000-0x5AFF`: SCREEN$
- `0x5B00-0x7FFF`: Low memory buffer (dataset swap area) + heap (SP1 only)
- `0x8000+`: Interrupt vector table, stack, ISR, then C program code
- `0xD1ED-0xFFFF`: SP1 library data
- Upper 16K page (`0xC000`): Bank-switched for datasets/codesets

### Makefile Structure

- `Makefile` - Top-level: clean, config, build orchestration, test game targets
- `Makefile.common` - Shared variables, compiler flags, generic rules, data generation
- `Makefile-zx48` - 48K-specific build (org at 0x5F00)
- `Makefile-zx128` - 128K-specific build (datasets, codesets, banked code, banks)
- `Makefile-cpc-flat` - CPC 464 build (one binary, no banks)
- `Makefile-cpc-banked` - CPC 6128 build (datasets, codesets, banked code, banks)
- `Makefile.game` - For external games using RAGE1 as a library

### Entry Point

`engine/src/main.c`: initializes memory, SP1, interrupts, datasets, controllers, hero; then runs the main loop: `menu -> intro -> game_loop -> game_over/game_end` (repeating).

## Coding requirements

- No Co-Authored-by headers in commit
- Commit messages should be terse but concise
- Any changes should be tested before commit. Test games should build successfully.

## Work method (owner, 2026-12-05)

- `main` is the default branch. The owner's checkout (`~/src/spectrum/rage1`) stays on `main`: never switch it to another branch.
- Every issue gets its own branch, `gh<N>-<slug>`, and its own worktree, `~/tmp/worktrees/rage1/<branch>`. Never edit `main` directly; never create a worktree inside the repository.
- An epic gets an `epic<E>-<slug>` branch off `main`. Its sub-issues branch off the epic branch and merge back into it; the epic reaches `main` in one merge when it is finished. Merge `main` into the epic branch from time to time.
- Parallel work uses agent teams: give an issue to its own agent when it is a sizeable piece of work that can run alongside others; do small sequential steps (a one-line doc fix, a merge, updating run files) directly. At most **7** agents and at most **3** build/test runs at once (owner's budget, changed only by the owner). Agents never write to `main`: only to their own branch and worktree.
- Use `git -C /abs/path ...` for commands on a worktree, not `cd /abs/path && git ...`.
- Tests on the branch (owner, 2026-12-17): test only what the change touches, never the whole suite.
  - Tool change: `prove` that tool's own `tests/tools/T-*.t` files.
  - Engine or build change: build, and binary-compare, only the games whose `build/generated/features.h` enables the changed code, on the platforms the change affects.
  - Docs change: no builds; check the text against the code.
  - One mutation check per change: break the changed code once and show that a test fails.
  - The implementer runs these tests. The reviewer reads the code and the implementer's logs, and runs at most one targeted check of its own.
  - After a merge, rerun nothing when the merged tree equals the reviewed tree; otherwise rerun only what the difference touches.
  - The whole suite (`LANG=C make all-test-builds`, `LANG=C make test`, binary-compare of every game) runs only at the end of an epic phase and before an epic merges into `main`.
- Every change gets an independent review by an agent that did not write it, in its own worktree, with a binary APPROVE / REJECT verdict. On REJECT: fix and review again.
- On APPROVE the main session merges the branch (`git -C ~/src/spectrum/rage1 merge --no-ff <branch>`, into `main`, or into the epic branch for a sub-issue), one branch at a time. A merge conflict is fixed by the branch being merged: it merges its target into itself and resolves the conflict on its own branch.
- After the merge: close the issue with a one-line note naming the merge commit (owner, 2026-12-05: close it even while the commit is only local), and continue with the next item in the queue. Removing the issue's worktree and merged branch waits for the owner's OK (global rule).
- Pushing follows the global rule: there is no standing push authorization in this repository.
