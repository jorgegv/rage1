# RAGE1 Test Plan

Status: **DRAFT for review** — design only, nothing here is implemented yet.
Tracking issue: #123.

This document defines an exhaustive, automatable test suite for the RAGE1
engine: the runtime engine (C + Z80 asm), the build tools (Perl), and the
build system, across every supported build configuration (48K/128K ×
SP1/JSP). Runtime tests run headless in the JNEXT emulator, with the verdict
delivered as the process exit status and per-case result lines, so the whole
suite can run unattended and in CI.

Contents:

1. [Goals and non-goals](#1-goals-and-non-goals)
2. [Test tiers](#2-test-tiers)
3. [Test infrastructure](#3-test-infrastructure)
4. [Tier B — build tests](#4-tier-b--build-tests)
5. [Tier T — tool tests](#5-tier-t--tool-tests)
6. [Tier U — subsystem test programs](#6-tier-u--subsystem-test-programs)
7. [Tier I — integration tests](#7-tier-i--integration-tests)
8. [Tier P — performance, coverage and soak](#8-tier-p--performance-coverage-and-soak)
9. [CI](#9-ci)
10. [Known defects found while writing this plan](#10-known-defects-found-while-writing-this-plan)
11. [Existing tests: reuse and retirement](#11-existing-tests-reuse-and-retirement)
12. [Implementation phases and task list](#12-implementation-phases-and-task-list)
13. [Open questions](#13-open-questions)

Appendices: [A. JNEXT facts the design relies on](#appendix-a-jnext-facts-the-design-relies-on),
[B. Feature coverage of the existing games](#appendix-b-feature-coverage-of-the-existing-games),
[C. Out of scope](#appendix-c-out-of-scope),
[D. Test checklist](#appendix-d-test-checklist).

---

## 1. Goals and non-goals

### Goals

- **Every engine subsystem has a small, dedicated test program** that
  exercises it in isolation, plus **integration tests** that run the real
  test games end to end.
- **Every `BUILD_FEATURE_*`** referenced by the engine, every flow CHECK and
  ACTION type, every `.gdata` keyword accepted by datagen (not only those
  documented in `doc/design/DATAGEN.md`, which is incomplete), and every build
  target (48K SP1, 48K JSP, 128K SP1, 128K JSP) is exercised by at least one
  test. This is checked mechanically (T-cov-01, §5.5), not by hand.
- **Build tools are unit-tested** without an emulator (Perl `Test::More`),
  including negative tests for their error paths.
- **Build invariants** (memory map, sizes, limits, reproducibility) are
  checked mechanically on every build, instead of by reading reports.
- **Tests are deterministic and robust to unrelated changes**: runtime tests
  count emulated events, never wall-clock time; references do not depend on
  exact engine timing (§3.8).
- **One command runs the per-push suite locally** (`make test`; `make
  test-full` adds the nightly matrix and tier P), and the same entry points
  run in CI.
- **A failing test says why**: the log names the test case, the check and
  the values involved.

### Non-goals

- Real-hardware testing. JNEXT is the reference machine; its T-state figures
  are deterministic and good for comparing builds with each other, not a
  guarantee of real-hardware cycle counts.
- Testing z88dk, SP1 or JSP themselves. They are exercised only through
  RAGE1's use of them.
- Testing the multiplatform (CPC) work on `cpc_banked_bringup` (#120): the
  suite is ZX Spectrum only, with a harness kept target-agnostic where that
  costs nothing (Q7). Since epic #120 decision D8 (#348) a thinner CPC tier
  is added: CPC builds in tier B, CPC datagen cases in tier T, and tier C,
  Caprice32 screen checks (§7a).
- Fixing the defects listed in §10, or any other engine change (no test
  hooks either, Q3). Tests that expose them are handled as
  described in §3.9; fixes are separate issues. The exceptions are D-21
  (old test runner), D-23 and D-53 (documentation mismatches) and D-24
  (dead test targets), which task 10 and the new runner remove.

---

## 2. Test tiers

| Tier | What | Runs in | Verdict |
|---|---|---|---|
| **B** — build | builds every configuration; checks map/size/layout invariants and reproducibility | host (z88dk) | script exit status |
| **T** — tools | unit, golden and negative tests of datagen, banktool, loadertool, mapgen, btilegen, `lib/RAGE/*.pm`; coverage checker | host (Perl) | `prove` |
| **U** — subsystem programs | one small purpose-built RAGE1 game per subsystem, with in-guest test cases and scripted scenarios | JNEXT headless | per-case result lines + JNEXT exit status |
| **I** — integration | the real games in `games/`, booted through loader, menu and gameplay with injected input; screen and audio regression | JNEXT headless | per-case result lines + JNEXT exit status |
| **U** on the CPC | tier U programs built for the Amstrad CPC, with in-guest test cases only (§6a, #366) | z88dk-ticks | per-case result lines |
| **C** — CPC | games built for the Amstrad CPC, booted from their disc image; screen regression (§7a, #348) | Caprice32 headless | per-case result lines |
| **P** — performance, coverage, soak | T-state budgets, engine code coverage, long pseudo-random-input runs | JNEXT headless | budgets + reports |

Cost is dominated by **builds**, not by emulation (headless JNEXT runs a
RAGE1 game at roughly 800–1300 frames per second). Every tier U program ×
variant × target is one z88dk build. §6.1 lists every program with its
variants and targets; §9 splits them into a per-push set (a few primary
variant@target pairs per program) and a nightly full matrix, with time budgets measured
in the phase 0 CI spike.

Tiers B and T need no emulator. Tiers U and I need JNEXT and an SD-card image
(§3.4, §9). Tier P runs nightly or on demand.

**IDs.** `B-nn`, `T-<tool>-nn`, `U-<program>-nn` (the prefix is always the
program directory name, so `ONLY=` and XFAIL keys match), `UC-<program>-nn`
(tier U on the CPC), `I-<game>-<scenario>`,
`C-<game>-<platform>-<scenario>`, `P-nn`. Every test has a priority: **P1** protects core behaviour or targets
a known defect (implement first); **P2** completes coverage of a documented
feature; **P3** reports and rare options.

---

## 3. Test infrastructure

### 3.1 Directory layout

```
tests/
├── Makefile               # test targets, included from the top Makefile
├── README.md              # how to run, add and update tests; JNEXT version and SD image used for references
├── lib/
│   ├── testlib.sh         # shared shell helpers: logging, per-case PASS/FAIL/XFAIL/XPASS/MISSING/SKIP accounting
│   ├── stage.sh           # stages a tier U program variant into a buildable game directory (3.2)
│   ├── jnext.sh           # JNEXT runner (3.4)
│   ├── run-units.sh       # tier U runner: stage, build, run, account (3.2, 3.3)
│   ├── run-cpc-units.sh   # tier U runner on the CPC, z88dk-ticks (§6a)
│   ├── run-integration.sh # tier I runner (3.10)
│   ├── jdspp.pl           # .jds preprocessor: symbols, banked addresses, guards (3.6)
│   ├── offsets.c          # offsetof() constants for the state fields scripts read (3.6)
│   ├── audiocmp.pl        # audio-log comparison from an anchor (3.8)
│   ├── scrcmp.pl          # .scr comparison with sprite masks (3.8)
│   ├── capture.jds        # paused capture and sprite positions, a jdspp include (3.6, 3.8)
│   ├── buildcheck.pl      # build invariant checker (tier B, also run after every U build)
│   ├── cap32.sh           # Caprice32 runner (tier C, §7a)
│   ├── cpcscr.pl          # CPC screen state from a Caprice32 snapshot, and its comparison (§7a)
│   ├── cpc/               # tier U on the CPC: ticks_crt0.asm (startup), ticksout.pl (run result) (§6a)
│   └── rt/                # in-guest test library, C (3.5)
├── coverage/keywords.txt  # datagen keywords/options and their owning test IDs (T-cov-01)
├── build/                 # tier B: run.sh, test.conf (XFAIL only), forced.txt, warnings allowlist, size baselines
├── tools/                 # tier T: *.t files and fixtures/
├── units/
│   ├── common/            # shared base game: game_config, hero, sprites, btiles, menu (3.2)
│   └── <program>/
│       ├── game_data/     # this program's .gdata (added on top of common/)
│       ├── game_src/      # test cases and hooks
│       ├── variants/<v>/  # optional: game_data/, game_src/, *.extra, test.jds for that variant
│       ├── test.conf      # targets, primary target, variants, frame bound, XFAILs
│       ├── test.jds       # JNEXT script: input, scenario checks, verdict
│       └── ref/           # reference files, if any: <name>[@<variant>][@<target>].<ext> (§3.2)
├── cpcunits/<program>/   # tier U on the CPC: as units/<program>/, without test.jds (§6a)
├── integration/<game>-<scenario>/   # test.conf (references games/<game>), test.jds, ref/
├── integration/shared/<name>/       # input scripts and reference traces shared by parity pairs (§3.10)
├── cpc/                   # tier C: run.sh, <game>-<platform>-<scenario>/ (test.conf, ref/) (§7a)
├── perf/                  # tier P budgets and baselines
└── results/               # run output (gitignored)
```

Test programs live under `tests/units/`, not `games/`: `make
all-test-builds` builds every directory in `games/` and needs a
`build-<name>` rule for each, while test programs are built by the runner.

### 3.2 Staging and building tier U programs

`make build target_game=<dir>` works for any directory (the external-game
mechanism), but it builds one fixed configuration: `ZX_TARGET` and
`SPRITE_ENGINE` come from the game's `.gdata`, and there is no way to select
feature variants. (`make config` copies `game_src/` recursively, but only
top-level `game_src/*.c` are compiled into the main binary; code for codeset
*N* lives in `game_src/codeset_N/`.)
`tests/lib/stage.sh` therefore builds each **program × variant × target**
from a staged copy:

1. Copy `tests/units/common/` into
   `tests/results/<program>/<variant>@<target>/game/`, then the program's
   `game_data/` and `game_src/`, then `variants/<variant>/game_data/` and
   `game_src/` if any (`*.extra` and `test.jds` are never copied into the
   game). `stage.sh` also writes `game_src/test_variant.h` with
   `#define TEST_VARIANT_<variant>`, so the program's test code compiles
   only the cases of the variant being built (a variant never reports a
   case it does not list); cases limited to some targets are gated with the
   `BUILD_FEATURE_ZX_TARGET_*` / sprite-engine macros. Script-side cases
   are selected the same way by giving a variant its own `test.jds`
   (step 4), which `#include`s the program's shared script parts (kept
   as `*.jds` next to `test.jds`; include paths are relative to the
   program directory). No script-side case is limited to some targets
   today; if one is, `@@opt:` on a target-only symbol selects it. In every directory and file name a target is written `48-sp1`,
   `128-jsp`..., never with `:` (CI artifact uploads and Windows checkouts
   reject it). Files
   are added or replaced whole, except two fragments: datagen accepts only
   one `BEGIN_GAME_CONFIG` and one `BEGIN_HERO` block, and most variant
   settings live inside them (HERO: `BULLET`, `HSTEP`, `DAMAGE_MODE`, lives;
   GAME_CONFIG: `GAME_AREA`, `TRACKER`, `CUSTOM_CHARSET`, `COLOR`,
   `CRUMB_TYPE`, `LOADING_SCREEN`, `BINARY_DATA`, `SINGLE_USE_BLOB`,
   `GAME_FUNCTION`...). So a program or variant may provide
   `game_config.extra` and `hero.extra`, whose lines `stage.sh` inserts
   before `END_GAME_CONFIG` / `END_HERO`, in the order common → program →
   variant. Datagen validates HERO and GAME_CONFIG after all files are read, on
   the final values, so a later line may repeat a directive (checked: a second
   `HSTEP`, `BULLET`, `GAME_AREA` or `GAME_FUNCTION` line is accepted). What a
   repeated line does depends on the directive: `HSTEP`, `GAME_AREA`,
   `LOADING_SCREEN`: the last line wins; `GAME_FUNCTION` of the same TYPE: the
   last line wins (on 128K an earlier one with `CODESET=` is still referenced
   from the codeset table and must link), and `TYPE=CUSTOM` lines accumulate;
   `BULLET`, `DAMAGE_MODE`: the last line replaces the whole option set (no
   merge), and only its features are enabled; `TRACKER`: option sets merge (two
   TYPEs enable both tracker features); `CRUMB_TYPE`, `BINARY_DATA`,
   `SINGLE_USE_BLOB`, `TRACKER_SONG`: accumulate; features enabled by area
   lines and `TRACKER` stay enabled whatever a later line says. Fragments never
   set `ZX_TARGET` or `SPRITE_ENGINE`: `stage.sh` writes those lines (step 2).
   Where a fragment cannot express a variant, the base file is replaced whole.
2. Rewrite (or insert, if absent) the `ZX_TARGET` and `SPRITE_ENGINE`
   lines of the staged game config for the target (`48:sp1`, `48:jsp`,
   `128:sp1`, `128:jsp`). The game config file must keep the name
   `Game.gdata` (hard-coded in `stage.sh`).
3. Copy `tests/lib/rt/*.c`, `*.h` into the staged `game_src/` top level
   (only top-level sources are compiled into the main binary).
4. If `variants/<variant>/test.jds` exists it replaces the program's
   `test.jds` for that variant; `POSTCHECK` is called with the variant,
   the target and the run's artifact directory as arguments. Reference
   files are looked up as `ref/<name>@<variant>@<target>.<ext>`, then
   `ref/<name>@<variant>.<ext>`, then `ref/<name>@<target>.<ext>`, then
   `ref/<name>.<ext>` (the first that exists), where `<name>` is the case
   ID, plus `.<n>` for the n-th capture of a case with several; so a
   reference shared by every target (e.g. U-gfx-05) is a single file.
5. Build with `LANG=C make clean build target_game=<staged dir>
   RAGE1_DEBUG=1`, then copy the TAP, `main.map`, `build/generated/`
   (which holds `bank_bins.cfg`, the bank, codeset and dataset binaries and
   their map files), `engine/banked_code/banked_code.{bin,map}` and
   `engine/src/memory.c.lis` into the staging directory, keeping their
   paths relative to the repository root (the layout `buildcheck.pl -d`
   reads), and run `buildcheck.pl -u -l <build log> -i .` on them (`-i .`:
   B-24 reads the build's C listings in the repository tree, where the
   build left them, #483). A failed build
   reports `CASE B-01 FAIL` for that variant and target and the run is
   skipped (its cases are `MISSING`). `buildcheck.pl` prints its checks as
   `CASE B-nn` lines, including B-02
   (warnings in the build log); they are accounted per variant and target like the
   program's other cases, are exempt from `CASES_*`, and are XFAILed with
   the usual keys (`XFAIL="B-04@maxds:#nnn B-08@maxds:#nnn"` in `banking`
   while D-01 was open, fixed, #219;
   `XFAIL="B-02@charset255:#nnn"` in `gfx`, D-20, whose loop made SDCC
   warn "comparison is always true" (fixed, #235); and `B-16b:D-22` in every program while
   D-22 was open (fixed, #237)); a failed
   build check does not stop the run. In `test.conf` and in `CASE` lines a
   target is written `48:sp1`; only file and directory names use `48-sp1`.

`test.conf` example (shell-sourceable):

```bash
# variant@target,target,...  — every variant lists its own targets (full matrix, nightly)
VARIANTS="always@48:sp1,48:jsp,128:sp1 autofire@48:sp1 weapon_item@48:sp1 right31@48:sp1,128:sp1"
# variant@target pairs run on every push
PRIMARY="always@48:sp1 autofire@48:sp1 weapon_item@48:sp1 right31@48:sp1"
FRAMES=3000                              # exit bound (frames)
MUTATES=0                                # 1 = script changes machine state on purpose (reason in a comment)
AUDIO_LOG=0                              # 1 = JNEXT writes audio.csv in the run directory (--audio-log; task 34)
# cases each variant must report (MISSING if one does not); a case that runs
# on some targets only carries a suffix: U-x-nn@48:sp1 or U-x-nn@48:sp1,48:jsp;
# a case reported but not listed for that variant/target is a runner error
# (build checks B-nn excepted)
CASES_always="U-bullet-01 U-bullet-02 U-bullet-04 U-bullet-06"
CASES_autofire="U-bullet-02"
CASES_weapon_item="U-bullet-05"
CASES_right31="U-bullet-03"
# known failures: <case>[@<variant>][@<target>]:#issue (or :D-nn until filed)
XFAIL="U-bullet-03@right31:#nnn"
# optional host-side checks after the run; they print CASE lines too
POSTCHECK="postcheck.sh"
```

The runner builds and runs every pair in `PRIMARY` (or all of `VARIANTS`
with `FULL=1`), and accounts each case per variant and target.

`common/` holds a minimal working game (one screen, hero, one enemy sprite,
basic btiles, a DEBUG_AREA, a menu that selects the keyboard without
waiting), so a program only adds what its subsystem needs. The hero has a
weapon (`BULLET`, as in `minimal`): it was added because a 128K game whose
hero had none did not link (D-52, fixed in #193; tier B's `<game>@noweapon`
builds cover it), and staging cannot drop a line, so no program can drop it;
a program changes it with a `BULLET` line in `hero.extra`.

**As built (task 7).** `tests/lib/stage.sh <program> <variant> <target>
<outdir>` does steps 1–3; the fragments are `game_config.extra` and
`hero.extra` at the top of `common/`, of the program directory and of
`variants/<variant>/` (all optional). It fails on a fragment that sets
`ZX_TARGET` or `SPRITE_ENGINE`, and
on a staged game without exactly one `END_HERO`. `tests/lib/run-units.sh`
(`make test-units`) does steps 4–5 for each variant@target, one at a time:
everything of a run is in `tests/results/<program>/<variant>@<target>/`
(`game/`, `build.log`, `build.cases`, the build artifacts of step 5 plus
`engine/src/interrupts.c.lis` for `jdspp.pl --isr-lis`, `offsets.c.lis`,
`test.jds.out`, then `jnext.sh`'s `run.log`, `magic.out`, `jnext.out`,
captures and `.pos` files, `scr.cases`, `postcheck.cases`). B-01 also fails
when `features.h` lacks the requested target's `BUILD_FEATURE_ZX_TARGET_*`
or `BUILD_FEATURE_SPRITE_ENGINE_*` (a staging error must not run one build
four times). The script is `jdspp.pl --guards u -I <program dir> -I
tests/lib`, with the banked map, `bank_bins.cfg` and codeset maps on 128K.
`FRAMES` is required in a tier U `test.conf`. Each run prints its build and
run times. For the CI split (§9, task 22, #145), `BUILD_ONLY=1` does steps
1–2 and the build checks only (no accounting; exit status non-zero if a
build failed, unless `B-01` is XFAIL-listed for that variant and target,
which the `NOBUILD=1` run then accounts as XFAIL or XPASS; task 28), and `NOBUILD=1` does the rest on the run directories as an
earlier `BUILD_ONLY=1` run left them, accounting a failed or missing build as
`CASE B-01 FAIL`. Unlike tier I there is no source key: `NOBUILD=1` trusts
the run directory.

Builds are serial (an in-tree build uses one shared `build/` directory and
writes artifacts to the repository root and next to the engine sources).
Parallel builds need per-build output directories: since #168 (task 45),
`make <goals> RAGE1_OUT_DIR=<dir>` copies what a build reads (the
Makefiles, `mmap.inc`, `zpragma*.inc`, `engine/`, `etc/`, `external/`,
`games/`, `lib/`, `tools/` and `tests/Makefile`, without `.git` and the
objects and listings an in-tree build leaves there) into `<dir>` and runs
the goals there, so every output, and every tool's (datagen, banktool,
loadertool, mapgen... run with `<dir>` as their working directory), is in
`<dir>` at the path it has in the tree after an in-tree build: the TAP,
`main.map`, `build/generated/`, `engine/src/*.c.lis`... (the layout
`buildcheck.pl -d` reads). Empty, the default, builds in the tree as
before. A relative `target_game` is resolved where make runs. `<dir>`
must be new, empty, or marked by an earlier call (`<dir>/.rage1-out-dir`):
a build starts with `make clean`, which removes `*.tap`, `*.log`... at
`<dir>`'s top, so an existing non-empty directory without the marker is
refused (found in #168's review: `make clean RAGE1_OUT_DIR=<dir>` removed
a user's files there, `RAGE1_OUT_DIR=.` in a game overwrote its
`Makefile`, `RAGE1_OUT_DIR=tests` overwrote `tests/Makefile`). The tree
itself and a directory that is copied or inside one are refused too,
with symlinks resolved (`realpath -m`); so are the test-suite goals, and
`Makefile-48`/`Makefile-128` refuse it (they would build in the tree). `make all-test-builds RAGE1_OUT_DIR=<dir>` writes its logs in `<dir>/build` (#301). The runners still build in the tree, one at a time
(the CI jobs build in parallel with one checkout each, §9); a runner that
builds in parallel gives each build its own `RAGE1_OUT_DIR` and reads the
artifacts there. Shown on the development host (#168): `make build` of
`minimal` and `default` started together with two directories overlapped
for 60 s (60 s and 103 s), left the tree unwritten, and their TAPs
files, and that of `make build-minimal_jsp RAGE1_OUT_DIR=...`, equal those of
in-tree builds before and after the change (`main.map` differs only in
zcc's random `/tmp/tmpXX*` names, as between any two builds); `make mem`
with the same directory reports that build. T-make-03 checks it with
`config` and `data` (§5.3). (An earlier version exists on
`cpc_banked_bringup`, "Task 7".) The fixed `/tmp` paths
builds used to write (`/tmp/screen.scr`, `/tmp/game_data.dep`,
`/tmp/build-<game>.log`, `/tmp/all-test-builds.log`) are gone since #268:
they are now under `build/generated/` and `build/`, so builds in separate
trees no longer share files. The same holds for the `.aks` conversions of
`lib/RAGE/Arkos2.pm` (`/tmp/song-<pid>.asm`, `/tmp/song_<symbol>.asm`,
`/tmp/fxtable_all_sound_effects.asm`) since #277/#280: datagen passes
`build/generated/` and the temporary file is removed.

### 3.3 Entry points and result accounting

| Target | Runs |
|---|---|
| `make test` | tiers B (native targets) + T + U (primary targets, ZX and CPC) + I + C |
| `make test-build [FULL=1]` | tier B on native targets; with `FULL=1` also B-21 (forced targets, with a JNEXT step) |
| `make test-tools` | tier T (`prove -r tests/tools tests/datagen`) |
| `make test-units [ONLY=prog,...] [FULL=1] [SHARD=i/n]` | tier U, primary targets, or the full matrix with `FULL=1`; `SHARD=i/n` (also in `test-build`, `test-cpc` and `test-soak`) runs only one build in n (the nightly shards, §9) |
| `make test-cpc-units [ONLY=prog,...] [FULL=1]` | tier U on the CPC (§6a; needs z88dk-ticks) |
| `make test-integration [ONLY=...]` | tier I |
| `make test-cpc [ONLY=...] [CPC_TAPE=1] [CPC_PLATFORM=cpc464\|cpc6128] [CPC_MEDIA=disc\|tape] [SHARD=i/n]` | tier C (§7a; needs Caprice32 and Xvfb); `CPC_TAPE=1` also runs the tape (`MEDIA=tape`) scenarios; `CPC_PLATFORM` and `CPC_MEDIA` run only the scenarios of that platform, or only the disc or only the tape ones (the nightly shards, §9, #445) |
| `make test-perf` | tier P |
| `make test-full` | `make test` with `FULL=1` everywhere, plus tier P (the nightly job) |
| `make test-update-refs ONLY=...` | regenerate reference files for the named tests (review before committing): an update rewrites the file the §3.2 lookup resolves, and a new reference is created shared (`<name>.<ext>`) unless the test's table row says per backend or per target (e.g. U-gfx-02); a reference shared by several targets or variants is written by the first variant@target in `VARIANTS` that runs the case, and a tier I parity reference by the SP1 game of the pair; a reference that would record a known defect (e.g. U-gfx-01's trace, whose first target is SP1, affected by D-19 until #234) is written by hand as the expected result; a tier T name (`tests/tools/<ID>.t` exists) is run as `UPDATE_REFS=1 perl tests/tools/<ID>.t`, which rewrites that test's goldens; an `I-*` name goes to the tier I runner, a `U-*` name to the tier U runner, a `UC-*` name to the CPC tier U runner and a `C-*` name to the tier C runner (any other name is an error); tier I references come from builds of the pinned container (§3.10, as built); a tier C tape scenario (`MEDIA=tape`, §7a) is a SKIP and its reference is not written unless `CPC_TAPE=1` is set (`make test-update-refs ONLY=C-... CPC_TAPE=1`); a local `make test-full` does not set `CPC_TAPE` either, so it skips the tape scenarios (only the nightly workflow's `cpc` job, its `tape` shard, runs `make test-cpc CPC_MEDIA=tape CPC_TAPE=1`, #437, #445) |

Results are accounted **per test case**, not per program: a program run
produces lines `CASE <id> PASS` / `CASE <id> FAIL <details>` (§3.5), and the
runner checks each case against `test.conf`:

- `PASS`, `FAIL`; `XFAIL` (failed and listed in `XFAIL=` for that
  variant/target); `XPASS` (listed but passed — **fails** the run, so the
  marker is removed with the fix); `MISSING` (a case listed in `CASES_<variant>`
  that never reported — fails).
- `CASE` lines come from five places: the build checks (§3.2 step 5),
  `scrcmp.pl` (§3.8), the magic-port output of the guest
  (`rt`), `log` lines of the JNEXT script (the runner strips JNEXT's
  `[timestamp] [debugger] ...` prefix and `[client N]` suffix), and the
  optional `POSTCHECK` script (host-side comparisons within one run, such
  as dataset dumps against `dataset_N.bin.save` or an event trace against
  a checked-in reference). There are no cross-run cases: "parity" between
  configurations means that each run matches the same checked-in reference
  (trace or `.scr`), so every case belongs to exactly one run.
- The JNEXT exit status must also be 0 (the program reached its end
  without a crash, hang or guard hit); otherwise every unreported case is a
  failure and the run fails. The one exception: when the exit status is
  **3** (a guard `stop`, a failed assert, or the frame bound reached
  without the verdict), the run is accounted as XFAIL if the runtime cases
  (every case except the build checks `B-nn`; `.scr` and POSTCHECK cases
  included — `scrcmp.pl` and POSTCHECK run after any exit) of that run
  that did not pass (reported FAIL, or unreported) are **at
  least one, and all of them XFAIL** for that variant and target, **and
  either at least one XFAIL case is unreported** (the case whose defect
  plausibly stopped the run) **or every runtime case of the variant is
  XFAIL-listed** (a variant that runs one defect's case alone, where the
  stop can hide nothing else); reported cases keep their own verdicts. (So
  exit 3 with every case passed is a failure, and so is exit 3 in a mixed
  variant after every XFAIL case has reported, PASS or FAIL: a final
  `rt_done` assertion or a late guard hit is never hidden. Task 7 found the
  earlier rule, without the last condition, accounting a guard hit after
  every case had reported as XFAIL in any variant with an XFAIL case that
  reports FAIL, e.g. `collision` base with U-collision-05-cell32.) Exit 1 (load or script error, a capture never written when
  nothing failed before it), a signal, the wall-clock timeout, a `SCRIPT
  ERROR` line and the missing-card lines always fail the run. A clean exit
  falls back to the normal per-case rules (so a fixed defect shows up as
  XPASS). A capture still pending when the run stops may not be written
  (the exit status stays 3); a missing one makes its `<id>.scr` case FAIL
  like any other non-passing case.
- Waits are state-driven with no per-case timeout: a wait that never
  completes runs into the frame bound (exit 3) and the remaining cases are
  `MISSING`. So a case whose known defect can **hang, crash or corrupt
  memory** runs alone in a variant of its own — today U-banking-03 (D-01, fixed by #219),
  U-map-03 (D-03, fixed by #220, kept alone because a lost warp leaves the
  game on the wrong screen), U-btile-06 (D-11, fixed by #226), U-gfx-06 (D-20), U-game_state-03
  (D-30, fixed by #245) — and a case whose defect only loses an event or leaves state
  that blocks later cases (e.g. U-bullet-03 D-12, fixed by #227, U-collision-03 D-04,
  fixed by #221, U-damage-04 D-06, fixed by #223, `U-hero-03-rb` D-07, fixed by #169, U-gfx-01 D-19, fixed by #234) runs **last** in its
  variant (at most one such case per variant). A case alone in its
  variant (its `CASES_<variant>` lists nothing else) is XFAILed by the
  exception even when it reports its FAIL before the stop (U-btile-06,
  U-game_state-03); a case run last is XFAILed only while it is
  unreported, so a stop after it has reported fails the run, as would any
  later guard hit.
- A case that has captures reports them as a separate case `<id>.scr`
  (listed in `CASES_*` like any other), produced by `scrcmp.pl`; a case
  with several captures names them `<id>.<n>`, and `<id>.scr` fails with
  the failing capture numbers. Captures and reference files are paired:
  a capture without a reference ("no reference"), a reference without a
  capture, and a `.scr` case with neither are all FAILs (only
  `test-update-refs` writes missing references). The
  case's other checks report under `<id>`.
- `SKIP` only for a missing optional prerequisite, or for a behaviour under
  investigation (owner decision 2026-12-05: issues #169–#176; the case reports
  `CASE <id> SKIP #<issue>` until it is decided), always with the reason; a
  run in which every runtime case (not `B-nn`, which always report) is
  skipped, or with no case listed or reported, fails.
- An **in-guest XFAIL**, `CASE <id> XFAIL #<issue> <detail>`, is accounted
  XFAIL whether or not `XFAIL=` lists the case (once; a case listed and
  reported so is not counted twice); without a `#<issue>` key it is a
  malformed line (ERROR, as a SKIP without a reason). It is only for a known
  defect whose appearance depends on the build's layout, so that a static
  `XFAIL=` listing would XPASS on the builds that do not show it: the
  script reports it only when a probe has seen the defect's signature in
  that run (since task 41: D-101's freeze, no ISR entry for 100 frames while
  the game loop runs, in `I-default-trace`, `I-default_jsp-trace`,
  `I-monochrome-screens`; D-101 is fixed by #214, so these probes must not
  fire any more), and otherwise judges the case. A defect that
  shows on every correct build stays `XFAIL=`-listed (`I-default-win` until
  #214).
- A part of a case whose expected verdict differs from the rest (an
  undecided behaviour that reports SKIP, a known defect that is XFAIL) is a
  case of its own, `<id>-<aspect>` (e.g. `U-hero-03-rb`, `B-03-zxtarget`),
  listed and accounted like any other, so the rest keeps its own verdict.
- A case reports once per run. `USER_GAME_INIT` runs once per game, so in
  programs that play more than one game the `rt` cases there are guarded by
  a run-once flag; a case reported twice is a runner error.
- Tier B checks run per game: their case IDs are `B-nn@<game>` (the release
  builds `B-nn@<game>@release`, the no-weapon builds `B-nn@<game>@noweapon`,
  the template `B-nn@template`, the forced
  targets `B-21@<game>@48|128`), and their known failures are
  listed with those keys in `tests/build/test.conf` (`XFAIL=` only).
- Tier T uses Perl `TODO` blocks for known failures; the runner fails the
  run when `prove` reports a passing TODO test, which is the XPASS rule.

The runner prints one line per case and a summary, and exits non-zero on any
`FAIL`, `XPASS`, `MISSING` or abnormal JNEXT exit. (JUnit XML is not needed:
GitHub Actions uses the exit status and the logs.)

**Where the accounting runs** (task 1, as built). `tests/lib/testlib.sh`
owns every verdict: `tl_account <variant> <target> <jnext-exit|-> <run-dir>
[extra CASE files...]` reads `<run-dir>/run.log` and `<run-dir>/magic.out`
(written by `jnext.sh`), extracts the `CASE` lines from them and from the
extra files (build checks, `scrcmp.pl`, POSTCHECK), and applies the
`run.log` checks of §3.4 itself: `SCRIPT ERROR` and the missing-card lines
always fail the run, `ASSERT FAILED` / `SCRIPT STOP` fail it on exit 0,
and the MUTATE check. `jnext.sh` does no parsing: it returns JNEXT's raw exit
status (124 on the wall-clock timeout, 2 when JNEXT could not be started),
which `tl_account` takes as given. `-` means no emulator run (failed build,
tier B). Runner errors (duplicate, unlisted or malformed `CASE` lines) are
reported as `ERROR`. An `XFAIL` entry names `#<issue>`, or `D-nn` until the
issue is filed (owner decision 2026-12-05). A tier whose runner does not
exist yet makes its `make test-*` target print `NOT IMPLEMENTED` and fail.
`make test` runs every tier and fails if any tier failed. T-lib-01 is
`tests/tools/T-lib-01.t`, with one fixture directory per scenario under
`tests/tools/fixtures/lib-01/`. `tl_ev_lines` extracts the `EV` lines
the same way, for POSTCHECK; they are not accounted.

**Reference update, tier U** (task 7, as built). `make test-update-refs`
sends `U-*` names to `tests/lib/run-units.sh` and `I-*` names to
`tests/lib/run-integration.sh` (any other name that is not a tier T test is
an error); `ONLY=U-x-nn,...` runs `run-units.sh` with `UPDATE_REFS=1`: every
variant@target of `VARIANTS` (full matrix) whose `CASES_*` lists a named
case (`U-x-nn` or `U-x-nn.scr`) is run, and before `scrcmp.pl` each capture
`<name>.scr` of a named case is copied, with its `.pos` (a `.pos` the run
did not write is removed), to the reference the §3.2 lookup resolves; a
shared reference (`<name>.scr`, or a new one) is written only by the first
of those pairs. The runner cannot read the per-target notes of the test
tables, so a new per-backend or per-target reference is created by hand
the first time (e.g. by copying the shared one to `<name>@<target>.scr`);
updates then rewrite it. `POSTCHECK` gets `UPDATE_REFS` in its environment
and updates its own references.

### 3.4 JNEXT runner (`tests/lib/jnext.sh`)

`jnext.sh` finds and checks the binary and the SD card, isolates the run,
runs JNEXT once and leaves the artifacts in the run directory. It does not
judge the run: it exits with JNEXT's own status (124 when the wall-clock
timeout fires; 2 when JNEXT was not started: bad usage, no binary, no card,
card checksum mismatch, missing input; the JNEXT command exits 2 only on a
script `exit 2`, which tests never use). Every
verdict on the artifacts — `CASE`/`EV` line extraction from `run.log` and
`magic.out`, the log fail-safes, the missing-card lines and the `MUTATE`
check below — is made by `testlib.sh` (task 1), from `run.log`,
`magic.out` and that exit status.

```
tests/lib/jnext.sh --out DIR --machine 48k|128k --tap FILE --map FILE \
                   --script FILE --frames N [-- EXTRA_JNEXT_ARGS...]
```

Environment: `JNEXT`, `JNEXT_SD_CARD`, `JNEXT_SD_SHA256`, `JNEXT_VERSION`,
`JNEXT_TIMEOUT` (wall-clock guard in seconds, default `60 + N/100`),
`JNEXT_COVERAGE` (`1`: add `--coverage --export-skoolkit DIR/coverage`, for
P-04; task 44). A signal to `jnext.sh` is passed on to JNEXT.

- **Binary**: `$JNEXT`, else `jnext` on `PATH`. The version used for the
  references is pinned in `tests/Makefile` (`JNEXT_VERSION`); a different
  version produces a warning in the summary (results may legitimately
  differ): `jnext.sh` writes a `WARNING:` line to `jnext.out` when it
  differs from `$JNEXT_VERSION`. The pinned version is the installed
  `jnext`, 1.5.52, the release CI installs (1.5.0 until 2027-01-01, #316). Several versions may be
  installed (on the development host, a JNEXT source build besides
  `/usr/bin/jnext`), so the runner always prints which binary and version
  it used.
- **Environment**: run as `env -u WAYLAND_DISPLAY QT_QPA_PLATFORM=offscreen
  jnext --headless ...` so nothing ever opens on the user's desktop.
- **SD card**: every machine, 48K and 128K included, loads its ROMs from the
  SD-card image. The runner resolves the card **before** relocating JNEXT's
  config: `$JNEXT_SD_CARD` (always set in CI), else the default card under the
  real `~/.jnext/sdcard/` (`jnext-sdcard.img`, then
  `cspect-next-1gb-fixed.img`). It fails (not
  skips, exit 2) if none exists, because JNEXT itself exits 0 with only a warning
  when the card is missing (Appendix A), and `testlib.sh` also fails the test if the
  run log contains `will not boot` or `could not extract`. `--sdcard-readonly`
  is always passed. The reference card is the image `jnext
  --sdcard-download-confirm` fetches, pinned by SHA-256 (never committed):
  when `$JNEXT_SD_SHA256` is set, `jnext.sh` hashes the card before every
  run (about 1 s for 1 GB) and refuses a mismatch (exit 2).
- **Isolation**: each run gets its own `JNEXT_CONFIG_DIR`, `<run dir>/jnext/`,
  recreated empty for every run. The card lock lives in
  `$JNEXT_CONFIG_DIR/locks/` (user guide `03-first-run/07-upgrading-nextzxos.md`),
  so separate config dirs let runs share one image [V]. Each run still
  mounts its own hard link of the card, `<run dir>/jnext/sdcard.img`,
  removed when `jnext.sh` exits; when the link cannot be made (card on
  another filesystem) the card path itself is mounted.
- **Command shape**:
  ```
  jnext --headless --sdcard-readonly --sdcard <card> --machine <48k|128k> \
        --load <TAP> --map <test-main.map> --script <test.jds.out> \
        --delayed-automatic-exit-frames <FRAMES> --log-file <run.log> \
        --magic-port 0xCAFF --magic-port-mode line 2> <magic.out> \
        [--audio-log audio.csv] [--profile ...] [--coverage --export-skoolkit DIR]
  ```
  The map is copied under a name different from the tape's, so JNEXT does
  not auto-attach a same-named map as a source map. The magic port is
  0xCAFF: JNEXT decodes all 16 bits and swallows matching writes, so the port
  must not be one the engine writes (its low byte must not be 0xFE, or a
  ULA `out (0xFE),a` with that high byte would be swallowed), and A0=1, A1=1
  keep it clear of the ULA, 0x7FFD and AY decoding. Checked in task 2 on
  `minimal` (48K): a script's `out 0xCAFF` bytes arrive in `magic.out` as
  one line, and the engine wrote nothing else to it over 3000 frames
  (boot, menu, game loop with no input). The exit bound is
  always set, in frames. A wall-clock `timeout` wraps the process only as a
  guard against an emulator hang. A run stopped by the timeout or a signal
  leaves `run.log` empty (JNEXT 1.5.1 buffers `--log-file`) [V].
- **Fail-safes on the log** (`testlib.sh`): any `ASSERT FAILED`, `SCRIPT STOP` or
  `SCRIPT ERROR` line fails the run even if the exit status is 0 (JNEXT has
  no exit-time hook; an assertion logged in `on stop` after `exit 0` does
  not change the status).
- **Observation-only check**: JNEXT logs a `MUTATE` line for every change a
  script makes to the machine (`MUTATE mem`, `MUTATE reg`, `MUTATE port
  out`, `MUTATE audio mute mask`, ...), including input. `testlib.sh` fails a
  test on any `MUTATE` line except: input (`MUTATE key matrix`, `MUTATE key
  pulse`, `MUTATE joystick`); a `MUTATE reg HL` line that directly follows
  the `SRAND` log line of the seed fix (§3.8; MUTATE lines carry no frame or
  rule tag, so adjacency is the only link); anything at all when `test.conf`
  declares `MUTATES=1` (with the reason in a comment). Snapshots saved as
  artifacts use `.szx`: saving a 48K `.sna` pushes PC onto the guest stack.
- **Artifacts** per run: `run.log`, `magic.out`, `jnext.out` (the
  runner's report: binary and version, card, command line, exit status),
  `test-main.map`, screenshots, audio CSV, profile data. CI never uploads
  `jnext/` (a run killed with SIGKILL leaves the card hard link there);
  `jnext.sh` writes a `.gitignore` of `*` into it so the link is never
  committed. JNEXT is started in the run's results directory (its
  `--load`, `--map`, `--script` and `--sdcard` arguments absolute), so the
  relative paths of `screenshot` and the other capture actions land there
  (a capture into a missing directory makes the run exit 1). CI uploads them on failure (file names contain no `:`; the spike
  uploaded `run.log`, `magic.out`, `jnext.out` and `test-main.map`, with
  `jnext/` excluded, without problems).

### 3.5 In-guest test library (`tests/lib/rt/`)

Tier U programs run unit cases inside the emulated machine, as C code
compiled into the test game and calling engine functions directly (the
engine's functions are ordinary global symbols; on 128K, banked engine
functions are called through the generated `banked_function_defs.h`
trampolines):

```c
void rt_case_begin(const char *case_id);           // e.g. "U-collision-01"
void rt_check(uint8_t cond, uint8_t check_no);
void rt_check_eq16(uint16_t got, uint16_t want, uint8_t check_no);
void rt_case_end(void);                            // prints "CASE <id> PASS|FAIL ..."
void rt_case_skip(const char *reason);             // prints "CASE <id> SKIP <reason>[ check=...]" (task 24)
void rt_event(uint8_t code, uint8_t arg);          // prints "EV <code> <arg>": game-event trace for parity checks
void rt_mark(uint8_t n) __z88dk_fastcall;          // empty, non-inlined: script sync point (n in L)
void rt_done(void);                                // empty, non-inlined: end of program
void rt_reset_game(void);                          // back to the initial game state (see below)
```

- `rt_case_end()` writes `CASE <id> PASS` or `CASE <id> FAIL check=<n>
  got=<x> want=<y> fails=<k>` (the first failed check, and the number of
  failed checks; decimal; a failed `rt_check()` reports `got=0 want=1`)
  through the JNEXT **magic port** (0xCAFF, `RT_MAGIC_PORT` in `rt.h`) in
  line mode; the runner parses these lines from `magic.out`. `rt_event()`
  writes `EV <code> <arg>` (decimal) the same way. `rt_case_skip()`
  ends a case under investigation instead (§3.3; the reason names the
  issue, e.g. `"#169"`): its checks still run, and the first failed one is
  appended in the `FAIL` format, so the line shows what the case would
  report once decided. The library is
  `tests/lib/rt/rt.h`, `rt.c` (output and accounting, no engine
  dependency) and `rt_game.c` (`rt_reset_game()`).
- Scenario cases checked inside the JNEXT script report the same way, with
  `log "CASE U-hero-03 PASS"` / `... FAIL ...` lines in `run.log` (an
  `if ... then ... else ... end` per case).
- `rt_done()` is the program's end marker. Every script ends with:
  ```
  on execute @rt_done do
      <final assertions: guards, panic flag, stack floor>
      exit 0
  end
  ```
  Because the script declares a verdict, a program that crashes or hangs
  before `rt_done` exits 3 at the frame bound, and every case that has not
  reported is `MISSING`. A program that captures at the end
  (`save_snapshot`, `screenshot`) requests the capture at `rt_done` and
  exits from a frame rule at least two edges later (Appendix A).
- Where cases run:
  - `GAME_FUNCTION TYPE=USER_INIT` runs once after `init_program()` and
    **before** `game_state_reset_initial()` (`current_screen_ptr` is still
    NULL) — only for cases that need no game state.
  - `TYPE=USER_GAME_INIT` runs once per game after the state reset and the
    `srand()` call — for unit cases that need a valid game state. Unit cases
    that change state (flow actions, inventory, flags) end by calling
    `rt_reset_game()`, so scenarios start from the initial state. It
    first leaves the current screen the way
    `game_state_switch_to_next_screen()` does: hero, enemies and bullets
    moved off-screen (`hero_move_offscreen`, `enemy_move_offscreen_all`,
    `bullet_move_offscreen_all`), then
    `map_exit_screen(game_state.current_screen_ptr)` (SP1's
    `sp1_DeleteSpr()` needs a sprite that is not displayed: freeing a
    displayed one corrupted the screen and hung `default`, found in the
    task 4 review); then it repeats what `run_main_game_loop` does around
    the hook: `game_state_reset_initial()`, the lives/health and inventory
    displays and the in-game song restart. Without the `map_exit_screen()`
    the initial screen's enemy sprites are allocated twice: they leak, and
    the heap (SP1, sized for the largest screen) or the static sprite pool
    (JSP, `GFX_JSP_MAX_SPRITES`) may run out: `PANIC_SPRITE_IS_NULL`. The
    enemies' sprite pointers live in the dataset copy at 0x5B00, and
    activating a dataset decompresses a fresh copy (with NULL pointers), so
    **cases that activate a dataset** (`dataset_activate`,
    `dataset_activate_force`) run in `USER_INIT` instead, before any screen
    sprite exists, and leave dataset 0 active (the menu and intro run
    after them); `game_state_reset_initial()` later loads the right
    dataset. `USER_GAME_INIT` cases never switch datasets.
    `USER_GAME_INIT` finally calls `srand(<constant>)` so that random backgrounds
    are identical whatever the engine timing (the first screen is drawn
    after this hook).
  - `TYPE=USER_GAME_LOOP` runs once per game-loop iteration — scenario
    state machines and per-iteration oracles.
- Which engine functions rt cases can call: home-memory functions, and on
  128K the banked functions listed in `etc/rage1-config.yml` through their
  trampolines (`banked_function_defs.h`). Other banked internals (hero,
  enemy, bullet, animation code under `engine/banked_code/`) are tested by
  scenario cases, or by rt cases on 48K only, where they are linked into the
  main binary. Functions without a prototype in a header (e.g. the
  `do_rule_*` functions) are declared in the test with their
  `__z88dk_fastcall` attribute.
- On 128K the `rt` library is linked into the main (home) binary.
  `buildcheck.pl` asserts (B-22) that all `rt` and top-level test `game_src` code (with its
  data and BSS) ends below 0xC000, so test code that switches banks is never paged out. Codesets are
  linked separately and cannot call `rt`: test functions placed in a codeset
  report by writing markers into `game_state` (reachable through the codeset
  assets) that home code or the script checks.
- Programs build with `RAGE1_DEBUG=1` so `DEBUG_ASSERT` and `debug_panic`
  are compiled in (§3.7).

### 3.6 Scripts, symbols and banked code (`tests/lib/jdspp.pl`)

- JNEXT accepts one `--map`. Home-memory symbols come from `main.map`. C
  names resolve without the leading underscore; symbols defined in asm
  (z88dk library and RAGE1's own, e.g. `_current_time`, `_sp1_UpdateNow`)
  need it. Some engine "functions" are macros with no symbol (`gfx_update`
  → `sp1_UpdateNow()` / `jsp_redraw()`, `run_game_function_*`); scripts
  hook the real function.
- Banked engine code and codesets run at 0xC000 in other banks and have
  their own maps (`engine/banked_code/banked_code.map`, `codeset_N.map`).
  `jdspp.pl` replaces `@@banked:sym@@` / `@@codeset<N>:sym@@` with the
  numeric address and a page filter (placeholder syntax below). JNEXT numbers pages in 8K units: 128K
  bank *N* at 0xC000 is page **2N** for 0xC000–0xDFFF and **2N+1** for
  0xE000–0xFFFF; an `execute A..B page P` filter takes a single page.
  Dataset and codeset banks come from the build's `bank_bins.cfg`; the
  banked engine code is in `ENGINE_CODE_MEMORY_BANK` (4, from
  `engine/include/rage1/memory.h`), which `bank_bins.cfg` does not list as
  banked code (it may list datasets placed in bank 4 too). In
  expressions, banked memory is read with `phys[P, ADDR & 0x1FFF]`. ROM
  pages reuse numbers 0–7, so a bare `page P` filter without an address range
  is never used. On 48K the banked functions and codeset code and assets
  are linked into the main binary: `@@banked:sym@@` and
  `@@codeset<N>:sym@@` resolve from `main.map` without a page filter. A
  banked object that crosses 0xE000 spans two pages: `jdspp.pl` reads
  offsets at or above 0x2000 from page P+1 (an offset computed at run
  time inside a script needs an explicit `if` on the page).
- A `@sym` missing from the loaded map is a load error (JNEXT exits 1 and
  runs nothing), and many engine functions exist only when their feature
  is enabled. Rules that are optional in a build use `@@opt:sym@@`:
  `jdspp.pl` drops the whole rule when the symbol is absent, and any
  `enable`/`disable` naming that rule's label (a label that names no rule
  is also a load error). Required symbols stay plain `@sym`, so a missing
  one still fails the run. A missing symbol in a placeholder without
  `opt:` is a `jdspp.pl` error.
- Placeholder syntax (task 4): `@@[opt:][banked:|codeset<N>:]SYM[+OFF][:FIELD]@@`.
  Without a kind, `SYM` comes from `main.map`; on 128K a home symbol at
  0xC000 or above is in bank 0 (pages 0 and 1) and gets the page filter
  like a banked one, since banked code and codesets run at the same
  addresses in other banks (128K JSP home code reaches 0xCFAE). `SYM` is the C name (no
  leading underscore; only for symbols defined in a `.c` file)
  or the exact map name. `+OFF` (decimal or `0x` hex) is added before the
  page is computed (so `sym+OFF` at or above 0xE000 is page P+1). `FIELD`:
  none (the address, plus ` page P` for banked/codeset symbols on 128K: an
  event filter), `addr` (the address only, for expressions), `page` (the
  page only; 128K banked/codeset, or home at 0xC000 or above), `end` / `range` (the last address /
  `START..END` of a function, plus ` page P` on 128K banked/codeset; a range
  that crosses 0xE000 is an error). A function ends just before the next
  function symbol of `code_compiler` in the same map, where a function
  symbol is a name starting with `_`; `l_` locals and inline asm labels
  (e.g. the Arkos player's `PLY_AKG_*`) are skipped; the last function ends
  at `__code_compiler_tail - 1`. `@@isr_reti@@` is the address of the ISR's
  `RETI`: `service_interrupt` plus the offset of the `reti` in the
  `_service_interrupt` block of `engine/src/interrupts.c.lis`. Placeholders
  are replaced in rules, `var` initial values and strings (for `${...}`),
  never in comments; `opt:` in a `var` is an error.
- Aliased hooks (#492): under z88dk 2.5 functions share addresses. Every
  empty C function (body compiled out by a `BUILD_FEATURE_*` guard) gets
  the address of `l_ret`, and so of every other empty function; a C
  function whose body is only a tail call gets the address of the function
  it calls. An `on execute` on such a symbol also fires for the other
  functions, so a count or a "was called" check can be wrong (U-sound-05
  counted startup calls of `init_timer` and `tracker_specific_init` as
  `TRACKER_PLAY_FX`, #480). `jdspp.pl` fails when the start address of an
  `on execute` symbol (`@sym`, or a placeholder without offset, plain,
  `:addr` or `:range`) is shared, in that symbol's map, with `l_ret` or
  with another `_` symbol where one of the two is a C function (defined in
  a `.c` file). Two asm labels at one address are not reported: they are
  entry points of one library function (`asm_in_wait_key` /
  `_in_wait_key`). Symbols in `when` conditions and other events are not
  checked. The fix is to filter the callers (U-sound-05 tests the return
  address, `mem16[SP]`, against the caller's range) or to hook another
  symbol; an alias that is harmless (a tail call: running the alias *is*
  a call of the hooked function) is allowed by a comment line
  `; alias-ok: NAME ...` (C or map names; `*` for any, when the rule
  filters its callers itself) among the comments right before the rule,
  with the reason above it.
- Command line: `jdspp.pl --target 48|128 --map main.map [--banked-map
  banked_code.map] [--codeset-map N=codeset_N.map ...] [--bank-bins
  bank_bins.cfg] [--offsets offsets.c.lis] [--isr-lis interrupts.c.lis]
  [--guards u|i] [-I DIR ...] [-o OUT] test.jds`. A codeset without `--codeset-map` is
  treated as absent (`opt:` drops its rules). With no `-I`, includes resolve
  against the directory of the input file.
- Struct fields: `cvar()` needs a z88dk `-debug` map, which RAGE1 does not
  produce, and the `game_state` layout depends on the enabled features. For
  every build (tier U and tier I alike), the runner calls
  `tests/lib/offsets.sh <48|128> <dir>` right after the build, while
  `build/` still holds it: it compiles `tests/lib/offsets.c` — a list of
  `const uint16_t OFF_<NAME>` (`offsetof()`) and `SIZE_<NAME>` (`sizeof()`)
  constants for the fields scripts read — with the build's own `%.o: %.c`
  rule (`make -f Makefile-<48|128> build/offsets/offsets.o`, so the flags and
  generated headers are the game's; `RAGE1_DEBUG` is not passed, and it
  changes no struct layout) and leaves `<dir>/offsets.c.lis`.
  `jdspp.pl --offsets` reads the values from that listing and prepends them
  as `var` definitions (`mem[@game_state + OFF_HERO_LIVES]`). The game
  itself is not modified. Confirmed in task 4: a script read
  `OFF_HERO_LIVES` and `OFF_ENEMIES_KILLED` and got the values the guest
  printed, on all four targets. Most tier U assertions are done in the
  guest anyway.
- `jdspp.pl --guards u|i` prepends the standard guards (§3.7) with
  addresses taken from the build (map files, `etc/rage1-config.yml` for
  128K, the hard-coded 48K values in `engine/src/interrupts.c`: the
  `IV_ADDR` whose `ISR_ADDR` is the build's `REGISTER_SP`, as
  `buildcheck.pl` does). `u` (tier U) includes the panic guard, `i` (tier
  I) leaves it out. They are generated, not an include file, because the
  code-section rules depend on the map (task 5).
- Guards are declared `disabled` and enabled from
  `on execute @interrupt_enable_periodic_isr_tasks once` — the last call in
  `init_program()`, after the IV table and ISR are set up and before
  `user_init`, the menu and the intro — because the ROM RAM test and tape
  loading legitimately write everywhere.
- Captures (`screenshot`, `save_snapshot`) happen at the next frame edge,
  not at the event, and the game keeps running meanwhile, so gameplay
  screens are captured while the game is **paused** with the engine's own
  pause key (`check_game_pause()`, at the start of every iteration, before
  that iteration's redraw). Recipe:
  1. at the anchor event: `press "y"`, release every key the scenario
     holds (`in_wait_nokey` waits for all keys up), and set a script
     variable;
  2. on the first `on execute @_in_wait_nokey` while the variable is set
     (the pause has been entered; the rule fires on every pass of its loop,
     so it clears the variable): `release "y"`, and record the count of
     redraws (`@_sp1_UpdateNow` / `@_jsp_redraw`, counted by a rule);
  3. in a later frame rule: check that the redraw count has not moved, and
     capture;
  4. resume with `press "y" for 3`; press the scenario's keys again only
     after the pause has ended (at the next `check_flow_rules` hit), since
     the second `in_wait_nokey` waits for all keys up and would keep the
     game paused.
  A press and a release in the same rule land on the same frame edge and
  the guest never sees the key. Releasing Y only after step 2 is what makes
  the pause certain even when an iteration takes several frames. The frozen
  state is the start of the first iteration after the press is seen, not the
  anchor itself (up to one iteration of play passes; §3.8 handles moving
  sprites). Verified by experiment on 128K SP1 and 48K SP1, and in task 5 on
  all four targets (`minimal`, `minimal_jsp`, `default`, `default_jsp`: no
  redraw while paused, a second screenshot during the same pause
  byte-identical to the first; T-lib-02's real fixtures).
  Task 5 implements the recipe as the include `tests/lib/capture.jds`
  (`jdspp.pl -I tests/lib`, needs `--offsets`): the script presses Y,
  releases its keys and sets `cap_state = 1` at the anchor; the include
  does steps 2 and 4, stops the run (`stop "capture: ..."`) if the screen
  was redrawn while paused, and sets `cap_state = 3` when the script may
  capture (`screenshot "<name>.scr"`, `log "POS <name> BEGIN"`, `set
  cap_state = 4`); it then logs the sprite positions (§3.8), one sprite per
  frame while the game stays paused, and `POS END`, resumes, and sets
  `cap_state = 0` (and increments `cap_count`) at the next
  `check_flow_rules` hit, after which the scenario may press its keys
  again.
  The only `MUTATE` lines are key presses. Static screens
  (loading screen, menu, intro) need no pause. Never at an absolute frame
  number.

### 3.7 Standard guards (every U and I run)

| Guard | Detects | Notes |
|---|---|---|
| `guard_panic`: `on execute @debug_panic` → `stop` | engine panic (`PANIC_SPRITE_IS_NULL` from `sprite.c`/`gfx_jsp.c` — sprite allocation failure) | needs `RAGE1_DEBUG=1` **and** a DEBUG_AREA; active in all U programs; **inactive in tier I**, where games run as shipped |
| `guard_iv`: `on write <IV table>..<IV table + 0x100>` → `stop` | IM2 vector table corruption, and stack overflow: on every target the stack grows down towards the IV table (128K stack 0x8101–0x8180; 48K stack tops from `zpragma-48.inc` / `zpragma-48-jsp.inc`), so the first write below the stack floor hits this range | IV table from the build; exact, unlike sampling SP at interrupts; `jdspp.pl` refuses a build whose `REGISTER_SP` is not in `IV+0x102..IV+0x200` |
| `guard_code_N`: one `on write` per **code** section of the main binary → `stop` | stray writes into code | ranges from the map's `__code_*_head/_tail` (and `__CODE_head/_tail`) constants, **excluding** `code_crt_common` (holds `current_time`, `interrupt_nesting_level` etc., written every frame) and all data/bss sections, which are interleaved with code; on 128K, ranges at 0xC000+ get page filters (bank 0: page 0, page 1 from 0xE000; a section across 0xC000 or 0xE000 is split); self-modifying code is allow-listed explicitly, byte by byte, in `jdspp.pl` (`@smc_allow`: the patched operand bytes of JSP's `jsp_dtt.asm` and `jsp_ftt.asm`, labels `smc_bit_set_res_bit`, `smc_bit_number` and their `ftt_` twins, +1; a listed module linked without its label is an error). Without the allow-list the guard stops `minimal_jsp` at its first redraw (task 5) |
| `guard_jump0`: `on execute 0x0000` (after the guards are armed) → `stop` | jump to address 0 | |

Every guard logs a `GUARD ...` line (address, value, PC) before its `stop`.

**Validation (task 5).** Builds of `minimal` (48:sp1), `minimal_jsp`
(48:jsp), `default` (128:sp1) and `default_jsp` (128:jsp) with
`RAGE1_DEBUG=1` and the guards of `--guards u`, played by a script
(pseudo-random direction and fire keys, menus answered) for 200 000 frames
each: no guard fired (false positives: 0). Game-loop iterations / games
started / screen switches: `minimal` 1 064 404 / 1 / 0, `minimal_jsp`
272 487 / 1 / 0, `default` 222 204 / 18 / 152, `default_jsp` 127 456 / 4 /
89; the 17 and 3 game-overs went through the D-37 cleanup path without a
guard hit. Each guard was then
shown to fire once on each of the four targets, from deliberate faults in a
throw-away `USER_GAME_LOOP` of scratch game copies (no engine change): a
write into `code_compiler` (`guard_code_N`), a write into the IV table
(`guard_iv`), unbounded recursion (`guard_iv`, stack overflow), a jump to
0x0000 (`guard_jump0`), and `gfx_sprite_create()` until
`PANIC_SPRITE_IS_NULL` (`guard_panic`, code 0x41); on 128K also a write
into the last byte of home code above 0xC000 (page 0: fires) and the same
address with bank 6 paged in (page 12: does not fire). SDCC drops a
`*p = *p` through a `volatile` pointer cast, so such faults are written in
asm.

All final checks (for example "no panic happened") are asserted in the
`rt_done` verdict rule itself, never in an exit hook, which JNEXT does not
have.

### 3.8 Reference files and robustness to timing

The engine's game loop runs as fast as it can, and movement, collisions and
animations are gated to at most once per frame (`RUN_ONLY_ONCE_PER_FRAME`).
How many loop iterations and frames a given movement takes therefore depends
on CPU time: it differs between SP1 and JSP, between 48K and 128K, and after
any engine change. The suite is designed so that none of this breaks it:

- **Scenarios are driven by state, not time.** Scripts press a key until a
  condition on game state holds (`on frame when <hero x ≥ N> do release ...`),
  with the frame bound only as a watchdog. Movement oracles live in the
  guest: the `USER_GAME_LOOP` hook compares state with the previous
  iteration and checks each change (e.g. every hero position delta is 0,
  exactly the configured step, or a shorter step that ends exactly at the
  game-area limit), and counts changes. Exact step counts are
  asserted only in programs that measure them on purpose.
- **Parity between configurations** (SP1 vs JSP, 48K vs 128K) is defined on
  the **sequence of game events** (screen changes, pickups, kills, deaths,
  flag changes) logged by the guest (`rt_event`) or by the script (`EV`
  lines), not on per-frame or per-iteration positions. Each configuration's
  run is compared with the same checked-in reference trace.
- **Random backgrounds**: the engine seeds `rand()` in `run_main_game_loop`
  from `current_time`, which depends on how long init and menus took. U
  programs reseed with a constant in `USER_GAME_INIT`; tier I scripts fix the
  seed at the call itself (`on execute @asm_srand do log "SRAND
  HL=${HL:x4}" set HL = <K> end`), which cannot race with the ISR; the
  runner allows a `MUTATE reg HL` line only directly after a `SRAND` log
  line (§3.4).
- **Screen references** are raw ULA dumps (`.scr`, 6912 bytes; no border)
  captured with `screenshot "<case>.scr"` at a paused, event-anchored point
  (§3.6) and compared on the host by `tests/lib/scrcmp.pl`, which prints the
  case's `CASE` line, so a mismatch is an ordinary FAIL or XFAIL and the
  later cases still run. (`compare_scr` is not used: a mismatch stops the
  script with exit 3, and the case cannot be accounted or XFAILed.) The
  reference is found with the lookup of §3.2. What moves on its own clock
  is masked: sprites (hero included: it may take one more step after the
  anchor, since `do_hero_actions` runs once per frame) and animated btiles
  are where CPU time left them. At the pause the script logs the position
  of every sprite (hero; every enemy of the screen through
  `current_screen_ptr`, dead ones included, which only over-masks; bullets
  in `bullet_state_data`), through the sprite pointers in those structures
  (offsets `OFF_HERO_SPRITE`, `OFF_SCREEN_*`, `OFF_ENEMY_SPRITE`,
  `SIZE_ENEMY_INFO`, `OFF_BULLET_SPRITE`, `SIZE_BULLETS`). As built
  (`tests/lib/capture.jds`, task 5) it logs, between `log "POS <name>
  BEGIN"` and `POS END`, a line `ENGINE sp1|jsp` and one line `SPR b0 b1
  b2 b3 b4` per sprite: the first five bytes of the backend's own sprite
  struct, with `log` interpolations rather than `dump_mem` (no hex address
  to strip, and the backend's struct is what was drawn); a NULL sprite
  pointer is logged as a line `SPR NULL` (#306; it was skipped before), so
  the lines are the sprite slots in a fixed order. The runner
  extracts each block into `<name>.pos` (`tl_pos_extract` in `testlib.sh`;
  `<name>` as in §3.2: case ID plus capture number); `test-update-refs`
  keeps the reference run's `.pos` next to the `.scr`. `scrcmp.pl`
  excludes, pixels and attributes, the cells covered by any sprite in
  either run, with the backend's footprint: SP1 (`struct sp1_ss` row, col,
  width, height): `height` × `width` cells from `(row, col)`, which for a
  RAGE1 sprite is `rows+1` × `cols+1` from `(y/8, x/8)`, all of them
  coloured; JSP (`struct jsp_sprite_s` rows, cols, xpos, ypos, flags; task
  5, from `jsp_redraw_begin()`): only an initialized and active sprite is
  drawn, from `ypos/8` over `rows+1` rows when `ypos` is not a multiple of
  8, else `rows`, and from `xpos/8` over `cols+1` columns when `xpos` is
  not a multiple of 8, else `cols` (the redraw also colours exactly those
  cells, ink only; before JSP v0.2.0 the rows were always `rows+1`, D-134,
  and so was the mask until #307). Masking alone cannot see a
  sprite missing from one run: the other run's footprint masks its cells
  (#306: a capture with the ghost's cells blanked and its `SPR` line gone
  passed). So when both the capture and the reference have a `.pos`,
  `scrcmp.pl` also pairs their sprite slots by index (0 is the hero, then
  the screen's enemies, then the bullets), a sprite being *drawn* when its
  footprint above has a cell on the screen (SP1: not parked at row 24; JSP:
  also initialized and active). The capture fails, naming the slot and the
  cells, when slot *i* is drawn on one side only or NULL on one side only;
  two `.pos` with different slot counts (another screen, another bullet
  count) fail without pairing ("N sprites in the capture, M in the
  reference"). Masking is unchanged, so the timing robustness of this
  section holds: a sprite may still be anywhere within its masked cells;
  it may not appear or vanish (a bullet that ended in one run and not in
  the other fails, which within one build and toolchain does not happen).
  A `.pos` on one side only is not paired. A sprite that is active in its
  struct but never composited (a full JSP registry, D-133; since #313 the
  registry holds the game's whole pool) is not seen.
  Animated btiles are masked by
  `.pos` lines `BTILE row col rows cols`; no game in `games/` has animated
  btiles, so the script side that logs them (from the screen's
  `animated_btile_data` and the dataset btile table) is left to the `btile`
  program (task 29), with `scrcmp.pl` and T-lib-02 already handling the
  lines. Tests whose subject is a sprite's image (U-gfx-02) use
  sprites that never move and dump no `.pos`: a capture without a `.pos`
  on either side is compared unmasked, so a forgotten dump can never
  over-mask. `scrcmp.pl --case <id> --run-dir DIR --ref-dir DIR [--variant
  V] [--target T]` pairs the captures `<id>.scr` / `<id>.<n>.scr` with
  their references (lookup of §3.2) and prints the case's one `CASE
  <id>.scr` line. PNGs are artifacts for humans, not compared.
- **Audio references** compare content, not timing, from an anchor event
  on (rows before it — 128K ROM AY setup, tape loader — are dropped). The
  comparison is done by `tests/lib/audiocmp.pl`. Anchors are located by
  frame and T-state: the CSV's `frame` column is the frame number and its
  `tstate` column is in T-states; the script's `TFRAME` is in master cycles (8 per T-state at 3.5 MHz), so the
  script's position is (`FRAME`, `TFRAME / 8`). Never by an interpolated
  `${CYCLE}`, which is signed and goes negative after about 77 emulated
  seconds:
  - AY: the (chip, register, value) writes of a fixed number of player ticks
    after a song-start or FX-trigger anchor (the tracker ticks once per frame
    in the ISR, so a section whose length depends on game speed is never
    compared). Ticks are delimited by the ISR entries the script logs, not
    by CSV frames: an interrupt missed while the engine runs with interrupts
    disabled (bank switch, dataset decompression) would shift a frame
    window.
  - Beeper: intervals between EAR (bit 4) edges of one effect, dropping the
    intervals that contain an interrupt (`bit_beepfx_fastcall` runs with interrupts
    enabled, so the RAGE1 ISR stretches whichever interval it lands in). The
    interrupt is not taken at the frame boundary, so the script logs
    `FRAME`/`TFRAME` at each `on interrupt` during the effect and
    `audiocmp.pl` drops the intervals containing those times. MIC-only rows
    are ignored.
  - Absolute frame and T-state columns are never compared.
  - As built (task 34): anchors are located by the master cycle instead of
    (frame, T-state). Every script log line starts with
    `[jds F:<frame> C:<cycle>]`, where `C` is the same 64-bit master-cycle
    count as the CSV's `cycle` column (it does not go negative), so the
    script logs `AUD BEGIN|END|TICK|INT|MARK` lines and `audiocmp.pl`
    places them in the CSV by that number. The script's own `${CYCLE}` is
    only used in differences (ISR durations), which 32-bit wrapping keeps
    right. Only rows with `reason` `none` (applied writes) of target
    `beeper` or `ay` are read. An AY tick is the writes from one `TICK` to
    the next (tick 0: from `BEGIN` to the first `TICK`); a section ends at
    its `END` or at the next `BEGIN`. Beeper intervals are in T-states
    (cycles / 8, rounded) and must have the reference's edge count; each
    interval not dropped must be within 8 % + 6 T of the reference (ULA
    contention moves an edge by up to about 5 % between runs: 6 T per
    `OUT` over a player loop of at least 76 T), and at least half of them
    must be compared. A test enables the CSV with `AUDIO_LOG=1` in its
    `test.conf` (§3.2); the runner passes `--audio-log <run dir>/audio.csv`.
    References are written by `audiocmp.pl --write-ref` (one
    `BEEPER <tag> <edges> <intervals...>` or `AY <tag> <tick> <writes...>`
    line per section or tick, after `#` comment lines saying how they were
    made).
- **Tier I state access** uses the same generated offsets (§3.6). Event
  traces are taken at home-memory engine functions: `run_main_game_loop`,
  `check_flow_rules` (iteration counter), `game_state_switch_to_next_screen`,
  `hero_handle_hit`, `inventory_add_item` (every pickup: hero pickups, and
  since #172 flow pickups too),
  `crumb_was_grabbed` and `do_rule_action_add_to_inventory` (flow pickups,
  which then call `inventory_add_item`, so a flow pickup logs `EV
  flow_item` then `EV item`; no game uses that action today, so
  only tier U exercises it). These rules use `@@opt:` (§3.6), since each
  function exists only with its feature. Kills and flag changes have no
  function to hook (kills are inline in `collision.c`): the script derives
  them by diffing `enemies_killed` and the flag words at each
  `check_flow_rules` hit. The script logs an `EV` line for each event.
  Parity scenarios avoid enemy contact, whose iteration can legitimately
  differ between backends.
- **End-of-game verdicts**: `run_game_function_*` are macros generated in
  `game_data.h`, not functions, so they have no symbol. A win/lose verdict
  is taken at the game's own GAME_END / GAME_OVER function symbol
  (`@sym`, or `@@codeset0:sym@@` when it is in a codeset); a scenario that
  plays a second game (I-default-lose) checks it at the second entry of
  `run_main_game_loop`, where `F_GAME_END` / `F_GAME_OVER` (read through the
  offsets) still hold the previous game's result. Games that cannot end
  (`minimal`, `minimal_jsp`, `mapgen`, `sub_bufs_*`: no enemies, harmful
  tiles or END_OF_GAME rules) take the verdict at the scenario's own last
  expected event (for boot, the second `check_flow_rules` hit anchors the
  paused capture — the first gameplay screen is drawn at the end of the
  first iteration — and the verdict rule fires at least two frame edges
  after the capture request (a capture requested at edge F is written after
  the rules of edge F+1 run, so an `exit` at F+1 loses it), or at a
  `check_flow_rules` hit after the resume; for `I-mapgen-warps`, the last
  expected screen switch). Boot and menu scenarios of the games that can
  end use the same boot verdict.
- References are regenerated only with `make test-update-refs ONLY=...`, and
  every change is reviewed (screens rendered to PNG next to the old ones)
  before commit. References are tied to the pinned JNEXT version, the SD
  image (which supplies the ROMs) and the pinned build container (its z88dk
  toolchain: the host's z88dk builds a different tape, §9), so they are made
  from builds in that container; all three are recorded in `tests/README.md`.

### 3.9 Known failures (XFAIL) and unconfirmed defects

- A case that fails because of an **open, confirmed** defect is listed as
  `XFAIL="<case-id>:#<issue>"` in its `test.conf` (or a `TODO` block in Perl
  tests). Every XFAIL names an issue.
- §10 statuses: **code** = found by reading the code (and checked by an
  independent reviewer), **run** = reproduced by running a tool, neither =
  suspected. Every defect not yet **reproduced by its test** is written as
  a normal test. If the test fails, the defect is reproduced, an issue is
  filed, and only then is the case marked XFAIL. If it passes, the §10 entry
  is corrected. Only the defect's designated reproducer — the first test in
  its §10 test column — confirms or clears it; the others may pass when the
  defect is not triggered (e.g. B-04 on today's games, whose datasets do not
  reach the 388-byte window of D-01, fixed by #219). Defects marked **latent** in §10 are
  not cleared by a passing test. Filing the issues is part of the
  definition of done of the task that adds the test. The "XFAIL D-nn" notes in the tables below mean
  "expected to become XFAIL under this rule".

### 3.10 Tier I harness

- `tests/integration/<game>-<scenario>/test.conf` holds `GAME=<games/...>`,
  `RELEASE=0|1`, `FRAMES`, `CASES`, `XFAIL`, `MUTATES`, `POSTCHECK`,
  `AUDIO_LOG` (same meaning as in §3.2; no variants or targets: each game is
  built for its own target; `AUDIO_LOG` since task 41), optionally
  `PLATFORM=zx48|zx128` (#462: the game built for that platform, through
  its overlay when the game declares the other one, cache
  `<game>@<platform>`; not with `RELEASE=1`), optionally `MAKEVARS="<var>=<value>
  ..."`, more make variables for the build, as in tier C (cache
  `<game>@<vars>`; not with `RELEASE=1`), and optionally
  `SHARED=<dir>`: a directory under
  `tests/integration/shared/` holding the input script and reference trace
  that a parity pair uses. JNEXT scripts have no include directive:
  `jdspp.pl` expands an `#include "<file>"` line in `test.jds` itself
  (paths resolve against the scenario directory, then the `SHARED=`
  directory),
  and fails on a missing file or on any `#include` left in its output (to
  JNEXT, `#` starts a comment, so an unexpanded include would be silently
  ignored).
- Each game is built **once per test run** and shared by all its scenarios:
  the runner builds it with `make build-<game>` (or, for `RELEASE=1`, from a
  `stage.sh` copy with the `DEBUG_AREA` line removed from `Game.gdata`) and
  keeps the TAP, the map files, `bank_bins.cfg` and `build/generated/`
  in `tests/results/integration/<game>/`, from which `offsets.c` is
  compiled. Tier I does not reuse tier B builds (they run in a separate CI
  job).

**As built (task 8, #131).** `tests/lib/run-integration.sh`; the header of
each file below has the details.

- **Tests**: `tests/integration/<game>-<scenario>/` is test `I-<game>-<scenario>`;
  `ONLY=` takes test IDs. `GAME=games/<name>` (built with `make build-<name>`),
  `FRAMES` is required. A case `<id>.scr` listed in `CASES` is the screen
  comparison of the captures `<id>.scr` / `<id>.<n>.scr` with `ref/` (§3.8):
  the runner calls `scrcmp.pl --case <id>` for it after the run.
  `POSTCHECK` is an executable in the scenario directory, run as
  `<script> <run dir>` with `TEST_DIR`, `SHARED_DIR` and `UPDATE_REFS` in
  the environment (no variant or target arguments); it rewrites its own
  reference when `UPDATE_REFS=1`. A failed build reports `CASE B-01 FAIL`
  for each of the game's scenarios, whose cases are then `MISSING`.
- **Build cache**: `tests/results/integration/<game>[@release]/` holds
  the TAP, `main.map`, `build/generated/`,
  `engine/banked_code/banked_code.{bin,map}` (128K),
  `engine/src/{memory,interrupts}.c.lis`, `offsets.c.lis` and
  `build.log`. Beyond "once per test run", a cache is
  **reused across runs** while its key matches: `src.key`, the SHA-256 of
  every tracked or untracked, not ignored, file the build reads (`engine`,
  `lib`, `tools`, `etc`, `external/jsp`, the top-level Makefiles and `.inc`
  files, the game directory, `tests/lib/offsets.*`) plus the RELEASE flag
  and a cache format number (bumped when the runner's build procedure
  changes), and `toolchain`, the `zcc` version line. The runner's builds
  force `RAGE1_DEBUG` off and drop a calling make's `MAKEFLAGS`, so neither
  the environment nor `make test-integration RAGE1_DEBUG=1` can put a debug
  build in the cache (§7: games as shipped). Checked: an ignored file does not
  invalidate it; a changed tracked file, a new untracked file, a removed one
  and a different `zcc` do. The key is computed before the build, so a
  build that changed its own inputs would never be reused.
- **`RELEASE=1`** is staged by the runner itself (a copy of the game
  without its `DEBUG_AREA` line, as tier B's `tests/build/run.sh` does),
  not by `stage.sh`, which belongs to tier U.
- **Container builds** (§9): `BUILD_ONLY=1` makes (or reuses) the caches of
  the selected tests and stops, for a build inside the pinned container;
  `NOBUILD=1` never builds and uses a cache whose `src.key` matches
  whatever toolchain made it (a host with JNEXT, or a CI JNEXT job without
  z88dk). References are made so:
  ```
  podman run --rm --userns=keep-id --security-opt label=disable \
      -v $PWD:$PWD -v <main repo>/.git:<main repo>/.git:ro -w $PWD <image> \
      bash -c 'BUILD_ONLY=1 ONLY=I-x tests/lib/run-integration.sh'
  NOBUILD=1 LANG=C make test-update-refs ONLY=I-x
  ```
  (the main repository's `.git` is mounted because a worktree's git data
  lives there; `git ls-files` computes the key). `make test-update-refs`
  sends `I-*` names to this runner (§3.3).
  `UPDATE_REFS=1` replaces the case's `ref/<id>.scr` / `<id>.<n>.scr` and
  their `.pos` with the run's, only when JNEXT exited 0.
- **Scripts**: `jdspp.pl --guards i --offsets` with the build's maps
  (`--banked-map`, `--codeset-map`, `--bank-bins` on 128K, `--isr-lis`),
  `-I` the scenario directory, the `SHARED=` directory
  (`tests/integration/shared/<name>/`), `tests/lib` and the run
  directory. Every scenario includes `tests/lib/tier-i.jds`: the seed fix
  (§3.8; constant 0x1234), the `EV` hooks of §3.8 and counters scenarios
  use (`ev_iter`: `check_flow_rules` hits of the current game; `ev_games`).
  It includes `endgame.jds`, generated into the run directory from the game's last
  `GAME_FUNCTION TYPE=GAME_END` / `GAME_OVER` lines: rules on those
  functions (`@@sym@@`, or `@@codeset<N>:sym@@`) that log `EV game_end` /
  `EV game_over` and count `ev_game_end` / `ev_game_over`, the end-of-game
  verdict points. EV lines: `game_start`, `screen N`, `hit lives=L
  health=H`, `item`, `crumb T`, `flow_item`, and, from diffs at each
  `check_flow_rules` hit, `killed N`, `flags 0xNN`, `user_flags 0xNN`,
  `items 0xNNNN` (so they come one iteration late, and a change in the
  iteration that ends a game is not seen). No frame or iteration number
  is logged. The run directory, `tests/results/integration/<test ID>/`,
  also gets `trace.ev` (the run's EV lines, for POSTCHECK) and the
  captures' `.pos` files. Checked with a scratch scenario on `default`
  (128K, not committed) that used `SHARED=` and a POSTCHECK on `trace.ev`:
  `game_start`, `flags`, `crumb`, `killed`, `screen`, `hit` and
  `game_over` (from `endgame.jds`) appeared as expected; `item` and
  `flow_item` were not exercised.
- **I-minimal-boot**: anchors the paused capture at the second
  `check_flow_rules` hit and takes the verdict (`CASE I-minimal-boot PASS`)
  at the first `check_flow_rules` hit after the resume; `CASES="I-minimal-boot
  I-minimal-boot.scr"`, `FRAMES=1500`. Its reference was made from the
  container build (the same 16826-byte tape as the CI spike); the host
  toolchain's tape (16722 bytes) gives a byte-identical capture.
- **Gameplay scenarios (task 40, #163)**: `tests/lib/drive.jds` plays a
  game from the keyboard, by state, never by frame number (#199): it
  answers `in_wait_key` (an `m` pulse) and the menus'
  `input_capture_scancode` loops (a `1` pulse; `in_inkey` until #362), steers the hero to a target pixel position (X first, Y first
  or both; a hero blocked for 25 frames with game-loop iterations swaps the
  axis order) and hunts an enemy of the current screen (lines up, faces
  it, fires when it is in line; optionally from a fixed row), until the
  game's GAME_END / GAME_OVER function. Within 2 px of the enemy's X the
  hero counts as lined up even when it is off the aim point 4 px ahead of
  the enemy (#479): the hero walks no faster than `default`'s Screen01
  Ghost2, and with some interrupt timings it stayed glued to the ghost's X
  chasing that point, never turning to fire: with z88dk's Arkos player
  (#398) `I-default-win` ran out of frames, and 15 more NOPs in main's
  tracker tick delayed the kill by about 1160 frames. `offsets.c` gained
  `OFF_ASSET_STATE_TABLE_PTR`, `OFF_HERO_LAST_DIR`,
  `OFF_HERO_IMMUNITY_TIMER`, `SIZE_ASSET_STATE` and, with crumbs,
  `OFF_CRUMB_COUNTER` and `SIZE_CRUMB_INFO`. Scenarios that cannot end
  (`I-crumbs-all`, `I-get_weapon-knife`, `I-damage_mode-health`,
  `I-mapgen-warps`) take the verdict at their last expected event, and fail
  at once on a wrong one; the frame bound is a watchdog. Expected values
  come from the games' `.gdata` (positions, damage, warp destinations) and,
  for the health display, from the charset file. A case that is XFAIL on
  correct builds but cannot be exercised on builds with the #199 miscompile
  (`I-default-win`, D-101, until #214 fixed it) stays XFAIL-listed in `test.conf`, and the script
  reports it `SKIP #199` when its in-guest probe finds the miscompile: a SKIP
  verdict is never matched against the XFAIL list, so no XPASS. testlib fails
  a run whose cases are all SKIP, so such a scenario keeps one judged case
  (`I-default-win-probe`), which since the engine workaround of #199 FAILs
  on such a build (a D-54 regression). Where whether a correct build shows such a
  defect depends on its layout (D-101 in the task 41 tests), the case is not
  listed: the script reports the in-guest verdict `XFAIL #<issue>` when its
  probe saw the defect (§3.3), and a `<id>.scr` case it reports itself is not
  compared by `scrcmp.pl`.

---

## 4. Tier B — build tests

Run by `tests/build/run.sh` (tasks 12 and 13, as built): it builds every
configuration of §4.1 except the tier U programs, one at a time in the
shared `build/`, each into `tests/results/build/<tag>/build.log` (`<tag>`
is `<game>`, `<game>@<platform>` (a CPC build), `<game>@release`, `<game>@noweapon`, `template` or `maxds`); a build reports `CASE
B-01@<tag> PASS|FAIL` and, if it built, the `buildcheck.pl -t <tag> -l
<log>` checks (if `buildcheck.pl` itself fails, also `CASE B-checks@<tag>
FAIL`); each build is accounted as one run with `tl_account` (jnext
status `-`) against `tests/build/test.conf`, and `tl_summary` gives the
verdict. Release builds are staged in `tests/results/build/<game>@release/game/`
(a copy of `games/<game>` with the `DEBUG_AREA` line removed from
`Game.gdata`; if there is none to remove, `B-01@<game>@release` fails),
the no-weapon builds of `default` (SP1) and `default_jsp` (JSP), both 128K, in
`tests/results/build/<game>@noweapon/game/` (a copy of `games/<game>` with
the hero's `BULLET` line removed; if there is none, `B-01@<game>@noweapon`
fails, and a build whose `features.h` still defines
`BUILD_FEATURE_HERO_HAS_WEAPON` is a runner error; D-52, #193), the template in
`tests/results/build/template/game/` (`make new-game`, offline: `RAGE1REPO`
is a local stand-in, as in B-18). The `mapgen` run
also reports B-15. `maxds` (B-04 and B-08, D-01, fixed by #219; kept in tier B next
to the tier U `banking` variant `maxds`, whose padding is static, because this
one follows datagen's limit, §6.15) is a copy of `sub_bufs_128` in
`tests/results/build/maxds/game/` whose dataset 0 is padded with distinct
btile cells placed in `DATASET 0` (`tests/build/maxds_pad.pl`) up to the
largest size not above datagen's `BUILD_MAX_DATASET_SIZE`: two datagen and
dataset builds (33 and 65 cells) give the growth per cell, and all its
builds use `PERL_HASH_SEED=0`. Since D-01 was fixed (#219) the padding
follows the new limit and `B-04@maxds` and `B-08@maxds` pass. B-14a/b/c are the runs
`minimal@repro` and `default@repro`: four more clean builds of the game
(`PERL_HASH_SEED=0` twice, `PERL_HASH_SEED=1` once, and once with no
`PERL_HASH_SEED` in the environment) whose TAP files
are compared with `cmp`; they run no build checks. Every build except
the B-14 rebuilds also runs `make mem` (B-20: exit 0 and nothing on
stderr, checked by the runner; the report itself by `buildcheck.pl -m`).
The run `invalid` (B-03) stages copies of games under
`tests/results/build/invalid/<case>/game/` with one `Game.gdata` edit each
and runs `make build` on them (`make data` for `B-03-zxtarget`); they stop
in datagen or before it, so no compiler runs. The run `external` (B-18)
makes games with `make new-game` under `tests/results/build/external/`,
with RAGE1 as their `rage1` submodule or clone (#287), runs `make build` in
the game directory, then checks the game schema and the other
`Makefile.game` targets (B-18b to B-18f). Only with `FULL=1` (`make test-full`), the runs
`<game>@build48`/`<game>@build128` make the forced builds of
`tests/build/forced.txt` (B-21); `test-fast` (`make test-build`) prints a
line saying B-21 was not run. In CI the forced builds are made in the
container and booted on the JNEXT host (`BUILD_ONLY`/`NOBUILD`, §9
"`test-full` as built"). Tier U builds report
their own B-01 and build checks (§3.2 step 5). Invariants are checked by
`tests/lib/buildcheck.pl`, which reads the map files,
`build/generated/features.h`, bank/dataset/codeset binaries,
`bank_bins.cfg`, the TAP and `etc/rage1-config.yml`. `buildcheck.pl` also
runs after every tier U build.

CPC builds (#348): the runs `<game>@<platform>` of `CPC_GAMES` in
`tests/build/run.sh` (today `minimal_jsp@cpc464`, the 64K CPC build of
epic #120 phase 2, and `minimal_jsp_cpc_mode1@cpc464`, the same game in
`CPC_MODE 1`, 4 colours, phase 3, #355, `minimal_jsp_cpc_mode2@cpc464`,
the same game in `CPC_MODE 2`, #430, `minimal_jsp_cpc_mode0@cpc464`, the
same game in `CPC_MODE 0` with its own map, #431,
`minimal_jsp_cpc_mode0_imask@cpc464`, that one in `CPC_MODE 0_IMASK`,
#432, and since #426 the CPC 6128 builds
`cpc-banked-test@cpc6128`, `default_jsp@cpc6128` and `sub_bufs_128@cpc6128`,
memory map S) run `make build target_game=games/<game>
PLATFORM=<platform>` (the game with its `<platform>/` overlay), in
`PART=variants` (`PART=native` until #426: with them the `native` job took
37 of its 60 minutes, and the cpc6128 builds take 4-6 min each), then `make mem` and `buildcheck.pl` as every build.
`buildcheck.pl` sees `BUILD_FEATURE_PLATFORM_CPC_FLAT` (cpc464) or
`BUILD_FEATURE_PLATFORM_CPC_BANKED` (cpc6128) in `features.h` and
runs B-02 (the same allowlist), B-20 (the CPC report), B-23 and B-24 only: the
ZX checks (banks, IM2 table, loader, TAP) do not apply. The CPC games of
`games/` (`minimal_audio_cpc` and the others that declare no ZX
platform) stay parked: the native loop skips them (`tb_zx_game`).

`buildcheck.pl [-d build_dir] [-u] [-t tag] [-l build.log] [-i listings_dir]` reads a
finished build laid out like the repository after `make build` (`-d`,
default `.`), prints one `CASE B-nn[@tag] PASS|FAIL <details>` line per
check that applies to the build's target (B-04, B-05, B-08, B-09, B-12,
B-13: 128K; B-06, B-07, B-10, B-11, B-17, B-24: all; B-22: 128K with `-u`; B-02
and B-16b with `-l`, B-16a: 128K with `-l`) and exits 1 if any failed.
B-24 reads the C listings under `-i` (default: the build directory).
B-12 runs `z88dk-dzx0` from `PATH`.
`-t <game>` gives the tier B IDs `B-nn@<game>`. Addresses and limits come
from the map files, `build/generated/`, the TAP and
`etc/rage1-config.yml`; the only constants in the script are the 16K bank
size, the 0xC000 paging window and the 257-byte IM2 vector table. Three values are not stated by any build output and are read from
engine source: the 48K IV table address (`engine/src/interrupts.c`, the
`IV_ADDR` paired with the `ISR_ADDR` that equals the map's `REGISTER_SP`),
the dataset base address (`BANKED_DATASET_BASE_ADDRESS`,
`engine/include/rage1/dataset.h`) and the bank the engine pages each
codeset in from (`codeset_valid_banks[]`, `engine/src/codeset.c`, B-13; since #244 its
initializer is `CODESET_VALID_BANKS`, read from `game_data.h`).

### 4.1 Build matrix

| Configuration | Games |
|---|---|
| native target (`make build-<game>`) | the 14 ZX games in `games/` (those declaring `PLATFORM zx48` or `zx128`, or the legacy `ZX_TARGET`); the CPC games of `games/` are parked and skipped |
| CPC builds (`CPC_GAMES`) | `minimal_jsp` for `cpc464` (#348); `minimal_jsp_cpc_mode1` for `cpc464` (`CPC_MODE 1`, 4 colours, `CPC_PALETTE`, `CPC_PNG_DATA` art, a screen `TITLE`; #355); `minimal_jsp_cpc_mode2` for `cpc464` (`CPC_MODE 2`, 80x25 cells, 2 colours, the ZX art as it is, JSP's tables from `0xA066`, below `load_limit`, so its stack is below the program, at `0x0040-0x00FF`; #430, #456); `minimal_jsp_cpc_mode0` for `cpc464` (`CPC_MODE 0`, 20x25 cells, 16 colours, `CPC_PNG_DATA` art only, its own 18-column map; #431); `minimal_jsp_cpc_mode0_imask` for `cpc464` (the same in `CPC_MODE 0_IMASK`, graph-only sprites, its JSP tables from `0xB7CD`; #432); `cpc-banked-test`, `default_jsp` and `sub_bufs_128` for `cpc6128` (memory map S: banked code, codesets and datasets in banks 4-7, SUBs; #426) |
| forced targets (`build48`/`build128`) | B-21 only, with per-game expected outcomes in `tests/build/forced.txt`. Today: `build128` of the 48K games builds and reaches `main` on the 128K machine (D-31, a 48K loader in the 128K tape, fixed: #246); `build48` of the tracker games compiles and links since #107 (TRACKER on 48K): `default_jsp` fits since #527 and reaches `main` on the 48K machine, but the main binaries of `default`, `get_weapon`, `monochrome` and `vortex2` run into the IM 2 vector table and the sprite data (negative `make mem` FREE), and since #386 the build's `zx-map-check` rejects them; `build48` is rejected by datagen for `sub_bufs_128` (checked on its `COMPRESS=1` SUB, #232, #286; its `LOAD_ADDRESS` rejection is B-03@sub48's); `build48` of `blobs`, `crumbs`, `damage_mode` builds and reaches `main` on the 48K machine (D-32, codeset sources not compiled on 48K, fixed: #247) |
| release configuration | `minimal` and `default` without DEBUG_AREA (the shipping configuration with debug code compiled out; every test game defines a DEBUG_AREA today) |
| no-weapon configuration | `default` (SP1) and `default_jsp` (JSP), 128K, without the hero's `BULLET` line (every test game's hero has a weapon; D-52, #193) |
| new-game template | `make new-game target=<tmp>` (offline, `RAGE1REPO` a local stand-in), then `make build target_game=<tmp>` |
| tier U programs | built by the tier U runner; `buildcheck.pl` applied to each |

### 4.2 Tests

| ID | Pri | Check |
|---|---|---|
| B-01 | P1 | every native, release, no-weapon, template and tier U build exits 0 |
| B-02 | P1 | no compiler/assembler warnings except those in `tests/build/warnings.allow` (initial allowlist: SDCC "warning 110" and `map.c:71` "warning 85", seen today; the latter matched by file, function and variable, not by line number; the CPC build added `audio_cpc_ay.c` "warning 190", an empty file on purpose, #348); new warnings fail. Every log line containing `warning` (any case) must match an allowlist regex. Applies to tier U builds too, test code included |
| B-03 | P2 | invalid configurations fail with a clear message: unknown `SPRITE_ENGINE`, 128K-only directives that cannot be mapped on 48K; a missing target (`PLATFORM`, or the legacy `ZX_TARGET`) is a build error (Q6a), checked as a case of its own, `B-03-zxtarget` (`make build` stops with a clear message; datagen itself rejects it since #177, D-36). As built (run `invalid`): `B-03@engine` (`minimal` with `SPRITE_ENGINE FOO`), `B-03@sub48` (`sub_bufs_128` with `PLATFORM zx48`: SUB `LOAD_ADDRESS` below 0xC000), `B-03@notarget` (`minimal` without `PLATFORM` and `ZX_TARGET`: `make build`'s own check, `tools/detect-platform.sh`: `does not declare a PLATFORM (or legacy ZX_TARGET) directive`), `B-03-zxtarget@notarget` (the same game, `make clean config` then `make data`: datagen itself must reject it, with `Game Config: neither PLATFORM nor ZX_TARGET defined, set PLATFORM to zx48, zx128, cpc464 or cpc6128 (or ZX_TARGET to 48 or 128)`) (`B-03@cpc6128`, `minimal` with `PLATFORM cpc6128`, checked that `make build` stopped on the banked CPC, #403, until `make build` built it, #413). Each passes if make fails, the log has the expected message and neither a TAP nor `build/generated/game_data.c` (both removed first) exists afterwards |
| B-04 | P1 | 128K dataset size: every `dataset_N.bin.save` ≤ `iv_table_addr − BANKED_DATASET_BASE_ADDRESS (0x5B00) − heap size` (heap size as compiled, `memory.c.lis`, as in B-08; 0 with JSP), computed from the build independently of datagen — passes on today's games; was XFAIL D-01 only as `B-04@maxds`, with `B-08@maxds` (the tier B `maxds` build, §4, and the `banking` program's `maxds` variant, §3.2): D-01 fixed (#219), they pass |
| B-05 | P1 | `codeset_N.bin`, `banked_code.bin` and every `bank_N.bin` ≤ 16384 bytes |
| B-06 | P1 | layout from map files: `_all_banked_functions` at 0xC000 (`banked_code.map`), `_all_codeset_assets` at 0xC000 (`codeset_N.map`), every `_all_assets_dataset_N` at 0x5B00 (`dataset_N.map`; the datasets and codesets checked are those listed in `bank_bins.cfg`, at least one dataset on 128K, and a missing map fails), main code (`__CODE_head`) at `base_code_address` (128K) and, on both targets, at the address the generated asm loader jumps to (0x5F00 on 48K) |
| B-07 | P1 | main binary + BSS end below the next fixed structure: 48K SP1 → IV table 0xD000 (and SP1 data 0xD1ED); 48K JSP → IV table 0xE600 (and JSP data start, taken from the JSP build); 128K SP1 → SP1 data 0xD1ED; 128K JSP → JSP data start (0xE840 today). The end is the highest `__<section>_tail` in `main.map`; SP1 data is the lowest `SP1V_*` data address and JSP data the lowest `_jsp_*` constant in `main.map`; the 48K IV table comes from engine source (§4). Since #386 the build checks the same limits itself (`zx-map-check`, `tools/check-zx-map.pl`, T-make-05), so a binary that does not fit no longer builds. |
| B-08 | P1 | 128K heap: `heap_start + heap_size == IV_TABLE_ADDR`; heap does not overlap the largest actual dataset (the same bound as B-04, checked from the heap side). Heap start and size are the `heap_init()` arguments as compiled in `engine/src/memory.c.lis`; the size must also equal `BUILD_MAX_HEAP_SPRITE_USAGE` (`game_data.h`). A dataset ends at its highest section tail in `dataset_N.map` (BSS included), at least at its base plus the size of `dataset_N.bin.save`. A JSP game has no heap: no `heap_init()` call and size 0 in `game_data.h` |
| B-09 | P1 | `etc/rage1-config.yml` interrupt constraints (`interrupts_128`, checked on every 128K build): IV table 256-aligned, `isr_vector_address == isr_vector_byte * 0x101`, `base_code_address == isr_vector_address + 3`, stack region between the IV table end (IV table + 257) and the ISR holds the configured stack size (`CRT_STACK_SIZE` in `main.map`), and the build's stack top (`REGISTER_SP` in `main.map`) is the ISR address |
| B-10 | P1 | loader fits: assembled asm loader size (`asmloader.bin`) ≤ main org (`__CODE_head`) − loader org (`org` in `asmloader.asm`) (48K: 256 bytes; 128K: 388 bytes; sub_bufs_128 uses 271 today) |
| B-11 | P1 | TAP structure: block sequence and sizes in the TAP (`tools/tapdump.pl`) match the load sequence in the generated asm loader (banks, main, SUBs): the blocks fill the file; the first is a PROGRAM header; every header is followed by a data block of its length, and all headers come before the headerless blocks; one CODE header at the loader org, of `asmloader.bin`'s size; the headerless blocks equal the loader's `LD_BYTES` calls in number, order, size and flag; every `bank_N.bin` is loaded once, into bank N, with its size (a load is into bank N when it goes to 0xC000 with bank N ≠ 0 paged in; a load to 0xC000 with bank 0 paged in is a SUB's); main is loaded once at `__CODE_head` (128K: with bank 0 paged in); one other load per `sub_*.bin` |
| B-12 | P1 | `dataset_info` (bank, size and offset of each dataset, `dataset_info.asm` from banktool) has one entry per dataset of `bank_bins.cfg`, in the same bank; each ZX0 blob lies inside its `bank_N.bin` and decompresses (host `z88dk-dzx0`) byte-identical to `dataset_N.bin.save`; with `SCREEN_STORE CELLMAP` the size of a dataset has the grids that are after its blob, so bytes after the blob are accepted there, and only there |
| B-13 | P2 | codeset bank consistency: bank of codeset N in `bank_bins.cfg` == `codeset_valid_banks[N]` in `engine/src/codeset.c` (its initializer, `CODESET_VALID_BANKS`, from `game_data.h`) == `.bank_num` of every `all_codeset_functions` entry (`game_data.c`) whose function (index from `CODESET_FUNCTION_<NAME>` in `game_data.h`) `codeset_N.map` defines. D-29 fixed (#244): all three come from `codeset_valid_banks` in `etc/rage1-config.yml`; `buildcheck.t` passes a consistent second codeset and fails one whose bank is not in `CODESET_VALID_BANKS`; T-config-02 checks the tools follow the config |
| B-14a | P1 | reproducibility: clean builds of `minimal` and of `default` with `PERL_HASH_SEED=0` and with `PERL_HASH_SEED=1` give a byte-identical TAP (two fixed seeds: a hash-order dependence makes the case fail every time, not at random). Was XFAIL D-02 on `default` until #217 |
| B-14b | P1 | the same, both builds with `PERL_HASH_SEED=0` |
| B-14c | P1 | the same, the second build with no `PERL_HASH_SEED` in the environment (the build as users run it; D-02, #217) |
| B-15 | P2 | `make build-mapgen` leaves `games/mapgen/` unchanged: `git status --porcelain --untracked-files=all --ignored games/mapgen` is empty after the build (it must be before it too: a dirty `games/mapgen` fails the case, since the check would prove nothing) |
| B-16a | P2 | the test fails if a 128K build log contains `lowmemsym.pl` warnings (it runs only in 128K builds, `lowmemcheck` target), or does not show it ran (`Checking LOWMEM symbols...`). Since #237 (D-22) a warning also fails the build (`lowmemsym.pl` exits 1; T-make-02) |
| B-16b | P2 | the test fails if a build log contains `check_mmap_sections.sh` findings, or does not show it ran (`Checking all compiler sections in MMAP.INC...`) — was XFAIL D-22 (false positives: it did not follow `include`; every build reported z88dk sections such as `code_alloc_malloc` that `mmap.inc` declares through its `include "../../clib_*.inc"` files); fixed (#237): the script follows `include` as z80asm does (from `<z88dk>/lib`, where z88dk 2.5 has the `crt/newlib/clib_*.inc` files `mmap.inc` includes since #271; before #271, `<z88dk>/libsrc/_DEVELOPMENT/target/zx`; `<z88dk>` from `ZCCCFG`, else `<zcc's directory>/..` or, after `make install`, `<zcc's directory>/../share/z88dk`, whichever has `lib/crt/newlib`; neither is a loud failure), sections match by whole name, and a finding fails the build (exit 1; T-make-02) |
| B-17 | P2 | `check_banked_code_definitions.pl` passes (already fatal; asserted so a removal is noticed): `buildcheck.pl` runs it in the build directory, on every build (both targets generate the files it reads) |
| B-18 | P3 | external game, in the game build schema of #287: RAGE1 is the game's `rage1` directory, a git submodule (a plain clone if the game is not a git repository), and the game's `Makefile` is the two lines `RAGE1DIR ?= rage1` and `include $(RAGE1DIR)/Makefile.game`; builds without network access (D-27, fixed in #242; schema #287). As built (run `external`): games are made by `make new-game` with `RAGE1REPO` set to `upstream.git`, a local bare repository whose `main` is the commit under test (`HEAD`: uncommitted changes are not built); JSP comes from `jsp.git`, a local bare copy of this checkout's `external/jsp` whose `main` is the commit `HEAD` records (the checkout's `external/jsp` must be populated); the staging is `tb_stage_git`, which the template build also uses. Git runs with the test's own config (`GIT_CONFIG_GLOBAL=<run dir>/gitconfig`: `protocol.file.allow=always`, the JSP URL of `.gitmodules` mapped to `jsp.git` with `url.<jsp.git>.insteadOf`), `GIT_CONFIG_NOSYSTEM=1` and `GIT_ALLOW_PROTOCOL=file`: nothing reaches the network, and a user alias such as `co` cannot hide a git command that does not exist; the repository under test itself is only read, with the default config, and its fetches into `upstream.git` and `jsp.git` use `--update-shallow` (CI checks out depth 1, and a fetch from a shallow repository otherwise rejects the ref while exiting 0); the setup checks that `upstream.git`'s `main` is `HEAD` and that `jsp.git` has the recorded commit, so an incomplete staging fails `B-18-setup`. Cases: `B-18@external`, `make build` in the game made in an empty git repository (`git init`) exits 0 and the game directory has its `game-zx48.tap`; `B-18b@external`, that `make new-game` wrote the two-line `Makefile` and added RAGE1 as the submodule `rage1` (`.gitmodules` path and URL, gitlink staged at `HEAD`), with `rage1/external/jsp` at the recorded commit; `B-18c@external`, `make new-game` in a directory that is not a git repository (but inside this checkout's work tree) makes `rage1` a plain clone at `HEAD` with `external/jsp` at the recorded commit, and adds nothing to this checkout's `.gitmodules`; `B-18d@external`, every RAGE1 target that `Makefile.game` runs (`cd ... && make <target>`) exists in the game's `rage1` (`make -n` exits 0); `B-18e@external`, the shared sibling layout: in a game with no `rage1` directory, `make RAGE1DIR=../rage1 info` names `../rage1` and `make -n RAGE1DIR=../rage1 build` builds the game there; `B-18f@external`, `make z88dk-check` (run by `make build`) exits 0 in every case, warns when the z88dk commit in `zcc`'s banner (`v<build>-<commit>-<date>`, the middle field) is not listed in `etc/z88dk-version`, also when the banner has the listed build number (`samebuild`: the commit identifies the version, the build number does not, #271), and when the banner has no commit, and is silent when it is listed, in full or abbreviated to 7 digits (a fake `zcc` first on `PATH`). A failed staging of the repositories or `new-game` reports `B-18-setup@external` (not XFAIL-listed). In `test-fast`; it costs one `minimal` build |
| B-19 | P3 | optional: size baselines per game in `tests/build/sizes.txt`; growth beyond a threshold is reported (warning). Not built (task 14 left it out: a warning-only check with baselines that depend on the toolchain, §9) |
| B-20 | P3 | `make mem` runs for every configuration; the 128K report places the dataset buffer at 0x5B00 (was XFAIL D-28, fixed in #243: PASS). As built: after every tier B build but the B-14 rebuilds, `make mem` must exit 0 with an empty stderr (runner), and `buildcheck.pl -m <mem.log>` checks the report: its header, its `code` row starting at `__code_compiler_head` (`main.map`), and on 128K its `databuf` row starting at `BANKED_DATASET_BASE_ADDRESS` (`dataset.h`). CPC builds (`tools/mem-summary-cpc464.sh`, #348): the header `MEMORY USAGE REPORT (CPC 464)`, its `code` row at `__CODE_head` and its `jspdata` row at the start of JSP's tables, `_jsp_btt` in `main.map` (#456; the stack top, `REGISTER_SP`, from #369, which mode 2's stack below the program no longer is; `memory_map.cpc-flat.jsp_data_start` before), checked in every CPC build: every CPC game has JSP (#405; before it only in a JSP build, and a build without JSP had to have no `jspdata` row, #377). cpc6128 builds (`tools/mem-summary-cpc6128.sh`, #424, #426): the header `MEMORY AND BANK USAGE REPORT (CPC 6128)`, its `code` row at `__CODE_head`, its `databuf` row at `memory_map.cpc-banked.banked_dataset_base` and its `jspdata` row at `_jsp_btt`, the start of JSP's tables (`main.map`). No build of its own |
| B-21 | P2 | forced targets: each `build48`/`build128` entry in `tests/build/forced.txt` gives its expected outcome (a clean build, or a rejection with the expected message: by datagen, or by the build's `zx-map-check`, #386); where it builds, the TAP loads and reaches `main` on the forced machine (uses `jnext.sh`; the whole of B-21 runs only with `FULL=1`, in `test-full`). As built: one run `<game>@build<48\|128>` per entry, each game forced to the target it does not declare (14 entries: 5 `build128` and 4 `build48` that build and must reach `main()` in JNEXT, `tests/build/boot.jds`, 3000 frames, which pulses X every 50 frames from frame 200 until `main()`, as `tests/lib/start-subs.jds` does, because `sub_bufs_48`'s SUB waits for a key while loading: they pass since #246, before it `main()` was never reached, D-31; three `build48` (`blobs`, `crumbs`, `damage_mode`) pass since #247, before it they failed to link, D-32, and `default_jsp` since #527; 5 rejections that pass: the `build48` of the other 4 tracker games by `zx-map-check` (`ERROR: the main binary ends at ... bytes into the IM 2 vector table`; since #107 they compile for 48K, since #386 their overflow is rejected) and `sub_bufs_128@build48`, which expects `SINGLE_USE_BLOB: <file>, line <n>: dsbuf3: COMPRESS=1 can only be used in 128K mode games` (file and line since #536), #232, since #286: its log also has the `LOAD_ADDRESS` rejection, which B-03@sub48 checks, and with that one expected a datagen that dropped the `COMPRESS=1` check still passed). Only a clean JNEXT run decides B-21 (exit 0, or 3 = `main()` not reached, with no `run.log` problem); any other JNEXT outcome (no card or binary, script or load error, timeout) reports `B-21-run@<tag> FAIL`, which is never XFAIL-listed. About 7.5 min locally |
| B-22 | P1 | tier U builds, 128K: all `rt` and top-level test `game_src` code, and its data and BSS (every section of those modules: code that pages a bank in must not lose its own variables either), ends below 0xC000 (§3.5; `game_src/codeset_N/` is at 0xC000 by design). A module's part of a section ends at the next symbol of another module in that section, or at the section tail (and at least one byte past its own last symbol) |
| B-23 | P1 | CPC (cpc-flat) builds: the link map against their memory map (`etc/rage1-config.yml`, `memory_map.cpc-flat`; map F3 since #382, F2 since #367, F1 before), checked by `tools/check-cpc-flat-map.sh` as the build's own `section-check-cpc` does: the program (`__head` .. `__BSS_END_tail`) starts at `crt_org_code`, its loaded image (`__head` .. `__BSS_head`: the bss is not loaded, #457) ends at or below `load_limit`, and its bss, which may go on past `load_limit`, ends at or below JSP's tables; the stack top is at or below `crt_org_code`, the stack below the program (#456, #459), and leaves `low_stack_size` bytes above `0x0040` (#461; before #459 the stack top was JSP's tables' start and the check kept `stack_size` bytes below it, map F3, #382). As built (#348): `buildcheck.pl`, values from the config, not from the Makefile; since JSP v0.4.0 (#369) the stack top is JSP's block start for the game's mode, which the Makefile takes from JSP, and the check reads it as `REGISTER_SP` in `main.map`; every CPC build has JSP (#405): it must have `REGISTER_SP` and all four `_jsp_*` tables, or B-23 fails (#377; from #374 to #405 a build without JSP, the removed no-engine smoke game, kept the firmware's stack and only its start and `load_limit` were checked); fixture cases in T-lib-05. cpc6128 (cpc-banked) builds (#426): the link map against memory map S (`memory_map.cpc-banked`, `banking.cpc-banked`), checked by `tools/check-cpc-banked-map.sh` with the arguments of the build's own `section-check-cpc`: the program at `crt_org_code` and below 0x10000, no address symbol in the bank window, the stack and JSP's tables in their places |
| B-24 | P1 | no compiled C function uses IX or IY before it sets it (#483): z88dk 2.5's code-size peephole rules (`sdcc_peeph_cs.1`-`.3`, used by `-SO1`..`-SO3` with `--opt-code-size`) replace two `ld (ix+n),a` stores with a call to `____sdcc_2_copy_src_mhl_dst_deix` (or `_bcix`), which writes through IX, and then drop the frame setup (`ld ix,0` / `add ix,sp`) as unused: the function runs with the caller's IX and writes into its frame (found in #89, `hero.c`, where U-hero-03-wrap and U-hero-04-wrap failed in the wide config). `tests/lib/ixcheck.pl` walks each function (`; Function <name>` to the next) of every `*.c.lis` under `engine/`, `build/` (but `build/_tests/`, the trees of `all-test-builds`) and `external/` of the listings tree (`-i`, default the build directory): IX (IY) is set by `ld ix,...`, `pop ix` or `call ___sdcc_enter_ix`; any other instruction that names it (`(ix+n)`, `add ix`, `ld sp,ix`, `ixh`/`ixl`...) or a call or jump to a z88dk `____sdcc_*` helper with `ix` (`iy`) in its register part (`deix`, `bcix`, `hlix`, `_iy`...) is a use; `push ix` (saving the caller's) is neither; a use before a set, in listing order, fails the case with `<listing>: <function>: <reg> used before it is set: <instruction>`. No listing at all fails too. Every build, ZX and CPC (since #483 the cpc6128 program and banked code are linked with `--list` too, so they have listings); tier U passes `-i .` (§3.2 step 5). The scan of #483 (z88dk 2.5) found no such function in any build of `all-test-builds-zx` and `all-test-builds-cpc` (ZX 48/128, CPC 464/6128, SP1 and JSP) nor in the 74 builds of the tier U full matrix; fixture cases in T-lib-05 |

---

## 5. Tier T — tool tests

Perl `Test::More` files under `tests/tools/*.t`, and the older unit tests
`tests/datagen/*.t` (#548), run with `prove`. No
emulator; z88dk tools only where noted. Fixtures under
`tests/tools/fixtures/`. Several tools read fixed relative paths
(`banktool.pl`: `engine/banked_code/banked_code.bin`; `loadertool.pl`:
`main_CODE.bin`; `Config.pm` and `BuildFeatures.pm`
resolve `etc/` and `build/` relative to the calling script via `FindBin`),
so their tests run in a temporary directory laid out like the tree. datagen
modifies its input tree (it moves tracker `.asm` files) and needs its output
directories (`banked/128`) to exist, so each datagen test works on a fresh
copy of its fixture. Tools are driven through their command lines; the
`lib/RAGE/*.pm` files have no `package` declaration and can be `require`d
into the test script as they are. A behaviour-preserving `main() unless
caller` guard is added to a script only if a specific test needs to call
its internals.

### 5.1 datagen.pl

| ID | Pri | Test |
|---|---|---|
| T-datagen-01 | P1 | golden: one small fixture game per directive family; generated `features.h`, `game_data.h`, `game_data.c`, `asm_game_data.asm` and dataset/codeset sources equal checked-in goldens (`PERL_HASH_SEED=0`; since #217 fixed D-02 they are the same for any seed). Full games are not golden-tested (too much churn); they are covered by tier B. As built: families `base`, `gfx`, `hero`, `screen`, `flow`, `config`, `banked128`; the `BUILD_MAX_DATASET_SIZE` value was masked in the comparison while D-01 was open (fixed in #219: compared again, goldens updated); the banked128 `game_data.h` had a hash-order dependence even with the seed fixed at 0 (per-dataset section order, D-02): fixed in #217, the sections now come in sorted dataset order and all goldens are the same for seeds 0..9 |
| T-datagen-02 | P1 | feature derivation (table-driven): each keyword/option produces exactly the expected `BUILD_FEATURE_*` set, including dependency rules (CRUMBS removes `BTILE_2BIT_TYPE_MAP`; 48K replaces `CODESETS` with `CODESETS_48` and maps codeset assets to home, with `all_codeset_assets` in `game_data.c` pointing at `game_state` and the home assets, D-119, #289); the hero's `COLOR` and its `BULLET`'s `COLOR` (#510) add `HERO_SPRITE_COLOR` and `HERO_BULLET_COLOR` and their `#define`s in `game_data.h`, none without them, also when a `PATCH_HERO` gives them; a `TRACKER_SONG` with `ADDRESS` (#517, `zx128` and `cpc6128`) adds `TRACKER_PACKED_SONGS`, the ZX0 stream (which unpacks to the song), the songs tables and `TRACKER_PACKED_SONGS_START`/`_END`, none of them without `ADDRESS`; the `#error`s of `audio_zx_ay_vortex2.c` (preprocessed with `zcc -E`) accept a song at both ends of the dataset buffer and refuse it one byte outside; `BULLET INITIALLY_ENABLED=1` without a `WEAPON_ITEM` is the default, and the default `FX_VOLUME` does not depend on where the `TRACKER` line is (#538) |
| T-datagen-03 | P1 | every flow CHECK/ACTION name produces its `FLOW_RULE_CHECK_*`/`ACTION_*` feature and a correct rule table entry (`GAME_EVENT_HAPPENED` in the rule of a screen with an event of the game's own, `0x40`, #539); hexadecimal values of the `LIVES_*`/`ENEMIES_*` checks, `TRACKER_PLAY_FX` and the `WARP_TO_SCREEN` `DEST_HERO_X`/`DEST_HERO_Y` reach the table as written (D-64); `CPC_SET_INK PEN=BORDER` is pen 16 and its `FW=` colour names (any case) become the default firmware colour, or the game's `CPC_COLOR_MAP` one also when the map is in a game_config patch read after the rules (#433; on a `cpc6128` game since #441, with the feature, and out of the all-names rule); its `PEN` is one of the `CPC_MODE`'s pens or `BORDER` (0..1 in `1_MONO` and `2`, 0..3 in `1`, `1_IMASK` and `1_MONO` with a `CPC_PALETTE`, #514): one more fails with file and line, also with `CPC_MODE` in a game_config patch (#441); on ZX it generates nothing: no feature, no table entry, and a rule with only `CPC_SET_INK` gets `.num_actions = 0, .actions = NULL` (#441); an unknown name is rejected by datagen with file and line (was XFAIL D-13, fixed by #228: it passes; an unknown CHECK and an unknown DO name, each in a screen rule and in a game events (`WHEN GAME_EVENT`) rule, give exit non-zero and the message `RULE: <file>, line <n>: unknown CHECK name '<name>'` / `unknown DO name '<name>'`); `CALL_CUSTOM_FUNCTION` without `PARAM`: the functions are declared with their `uint8_t` argument (#538); `TRACKER_SELECT_SONG` with the `NAME` of a song of a game_config patch, read after the rules, and with `TRACKER_IN_GAME_SONG`, `TRACKER_SONG_<NAME>` or a number; without a `TRACKER` it is an error (#537); `WHEN GAME_EVENT` (#543): with one event, several, `ANY`, more checks (also a `GAME_EVENT_HAPPENED`), and the `WHEN` line after them, in `flow/` and in a patch: each rule is in the table of the events, with its events as its first check; a screen can be called `__EVENTS__` |
| T-datagen-04 | P1 | negative tests, one per error class: syntax error, undefined screen/btile/sprite/item reference, duplicate names, out-of-range values, missing mandatory arguments, missing `ZX_TARGET` (D-36, fixed, #177), SUB validation rules (a NAME with a character other than letters, digits and `_`, `NAME=my-sub`, was accepted: D-118, fixed by #291), BINARY_DATA COMPRESS validation, BINARY_DATA invalid CODESET (D-34, fixed, #249: out of range on 128K and 48K and non-numeric rejected; `0` and `home` accepted), more than 16 items (D-26, fixed, #241), `GAME_EVENT_HAPPENED` in a rule of a screen (#539) → non-zero exit and a message naming the offending object; the message also names the file and the line (#536), but for what is missing in the whole game. As built, also undefined sprite/sequence/btile/item/screen/hotzone/enemy names that resolved to index 0 or an undefined C symbol (was TODO D-43, fixed by #184: they pass, the message names the referencing object and the undefined name); duplicate btile, sprite, screen, item, crumb type and tracker song names (was TODO D-44, fixed by #185: they pass, the message names the kind, the duplicate name, and the file and line of the second definition); a block left open at the end of a file, the last one or not (was TODO D-45, fixed by #186: they pass, the message names the block kind, the `BEGIN_` keyword, and the file and line where the block was opened); a `\` continuation left pending at the end of a file, the last one or not (#270, found in #186's review: it was joined to the next file's first line, or dropped at the end of the input; now `Syntax error: <file>, line <n>: '\' line continuation at the end of the file`, with the line of the last `\`; inside a block left open only the block is reported, once); more than 16 items game-wide, 17 on one screen or 16 plus one added by a `PATCH_SCREEN` (was TODO D-26, fixed by #241: they pass, the message is `17 items defined, the maximum is 16`, with the line of the 17th); `CPC_SET_INK` with a `PEN` above 15 or a name other than `BORDER`, a `FW` above 26 or an unknown colour name, or no `FW` (#433); positive controls for the limits (16 items, SUB placement, TRACKER FX; a SUB below 0xC000 on `cpc464` and `cpc6128`, #419; `COMPRESS=1` accepted on `cpc6128` and rejected on `cpc464` with the 128K message, #422; a SUB and a `LOADING_SCREEN PNG=` rejected on `cpc464` with `Game Config: PLATFORM cpc464: a game with SUBs (SINGLE_USE_BLOB) cannot have a LOADING_SCREEN yet...`, accepted on `cpc6128`, #441). An `ENEMY` without `COLOR`, or with an empty one, stops (before 0.7.5 the C compiler stopped at the data of the enemy). Added by #298: the `GAME_FUNCTION` and `CRUMB_TYPE` out-of-range `CODESET` messages show the rejected value (`invalid CODESET '1', it must be 'home' or in range 0..0`, BINARY_DATA's wording), and `-range-game-function-crumb-action` (`GAME_FUNCTION TYPE=CRUMB_ACTION` is rejected with the file and line and points to `CRUMB_TYPE ... ACTION_FUNCTION=`; D-132). Added by #501: the 8-bit indexes into a screen's btile list (`struct animated_btile_s.btile_pos_id` and the `ENABLE_BTILE`/`DISABLE_BTILE` `num_btile` are `uint8_t`, the list has up to 65535 btiles): on a screen with 257 btiles an animated btile that is btile number 256 fails with `Screen 'Main': animated btile 'Anim' is btile number 256 of the screen, but an animated btile must be one of the first 256 (0..255)...`, and an `ENABLE_BTILE` or `DISABLE_BTILE` naming btile number 256 fails with `DO ENABLE_BTILE: btile 'Gate' is btile number 256 of the screen, but ENABLE_BTILE can only reach the first 256 (0..255)...` (`-range-animated-btile-index`, `-range-enable-btile-index`, `-range-disable-btile-index`; before #501 datagen exited 0 and wrote 256 into the 8-bit field); btile number 255 with a btile 256 after it builds, and 255 is the index written (positive controls). Added by #504: the 8-bit asset state index (`state_index` and `num_states` are `uint8_t`, 0xFF is `ASSET_NO_STATE`): a screen with 256 asset states (the screen's own, an `ENEMY`, a `HOTZONE` and `DECORATION`s with `ACTIVE=0`) fails with `Screen 'Main': 256 asset states, the maximum is 255: ...`, also when the 256th comes from a `PATCH_SCREEN` (`-range-asset-states`, `-range-asset-states-patch`; before #504 datagen exited 0, wrote `.num_states = 256` and gave the last state index 255, `ASSET_NO_STATE`); 255 states build, with `num_states = 255` and the last index 254 (positive control). Added by #510: a hero `COLOR` or a `BULLET` `COLOR` that is not one of the 8 `INK_*` colours (empty included) fails with the file and line (`-range-hero-color`, `-range-bullet-color`, `-range-bullet-color-empty`). Added by #517: a `TRACKER_SONG` `ADDRESS` that is not a number in 0-65535, on the first song, on the `IN_GAME_SONG`, on `zx48` or `cpc464`, or with `TYPE=arkos2` (`-packed-song-*`); `TRACKER` without a `TRACKER_SONG`, `FX_CHANNEL` without a `TRACKER_FXTABLE`, and one function in a `CHECK` and in a `DO` (#538). Added by #536, one case for each value or name that datagen did not check, with the forms of the patches and the values just inside each limit as positive controls: the 7 names of a screen in a rule with `WHEN GAME_EVENT` (`-events-*`); what a game needs, `GAME_AREA`, `SCREEN`, `DEFAULT_BG_ATTR` and the hero (`-no-*`); areas, positions out of the screen (an enemy and a hotzone can go past its end, up to what a `pos_int_t` holds), a hero or a `BACKGROUND` out of the `GAME_AREA` (for the rest there is only a warning, and the build goes on: `@warned`), and `XMIN`, `XMAX` (`-area-*`, `-position-*`, `-enemy-*`); frames and sequences that don't exist (`-frames-*`, `-undef-sequence-btile*`); the `DATASET` of a BTILE, and that of a `SCREEN` on `cpc6128`; more than 16 crumb types, 255 screens or 255 hotzones; two elements with the name that a rule uses (`-same-name-*`); images that can't be loaded, regions out of an image, and colours that are not of the ZX (`-png-*`); names of flags, events, items, sounds and songs that don't exist (`-name-*`), and that the engine's are those of `rage1/game_state.h`; colours and lists of words (`-colour-*`, `-word-*`); the length of the lines of `PIXELS` and `MASK` (`-length-*`); another `NAME` in the patch of a BTile or a screen (`-patch-name-*`). Added by #543: `WHEN GAME_EVENT` without an event, with one that doesn't exist, with `ANY` and an event, with other separators than blanks, with a number out of 1-255, twice in a rule or with another `WHEN` (`-when-*`); with a `SCREEN`, in any order (`-when-event-screen*`); and the old `SCREEN __EVENTS__`, whose message has the new form of that rule (`-old-events-*`). No message comes from Perl |
| T-datagen-05 | P2 | parser edge cases: values containing `//`, `=`, spaces; CRLF line endings; comment-only files; rules/patches before the screens they reference give a clear error. As built: `//` always starts a comment (doc/design/DATAGEN.md), so inside a quoted `TITLE` it cuts the line and gives a syntax error with file and line; `=` and spaces inside a quoted `TITLE` are kept; a `KEY=VALUE` value containing `=` must be kept or rejected (was TODO D-46, fixed by #187: the value is split on the first `=` only, so `BTILE=Block=junk` fails naming the btile `Block=junk`, and a `CALL_CUSTOM_FUNCTION` `PARAM=(1==1)` reaches the generated code whole); also `\` line continuation and odd whitespace; variants are compared with a plainly written reference |
| T-datagen-06 | P2 | `PATCH_SCREEN` applies to the right screen; patching an undefined screen fails. Added by #503: an animated `DECORATION` added by a `PATCH_SCREEN` gives the same output as the inline reference, with its `animated_btile_s` record and `ANIMATED_BTILES` (`-anim`; before #503 the patch path never set `is_animated` and wrote it as a static btile); a patched one without all of `SEQUENCE`, `ANIMATION_DELAY` and `SEQUENCE_DELAY` fails as an inline one (`-anim-incomplete`); #501's 8-bit `btile_pos_id` limit covers patched btiles: a patched animated btile that is btile number 256 fails with #501's message, number 255 builds and 255 is written (`-anim-index`). Added by #507: a `HARMFUL` btile added by a `PATCH_SCREEN`, in a game with no other one, gives the same output as the inline reference and enables `HARMFUL_BTILES` and `HERO_CHECK_TILES_BELOW` (`-harmful`, with the unpatched game enabling neither as control; before #507 the patch path enabled neither, so the btile never harmed). Added by #508: a `PATCH_SCREEN`'s `DEFINE` and `SCREEN_DATA` lines give the same output as the inline reference (`-screendata`, Other has 2 btiles; before #508 they were never compiled and their btiles were dropped); on a screen with its own `SCREEN_DATA`, a patch's grid that uses the screen's `DEFINE` gives the output of one grid with both cells and 3 btiles, so the screen's grid is not compiled twice (`-screendata-both`); a `HARMFUL` btile from a patch's `SCREEN_DATA` enables `HARMFUL_BTILES` (`-screendata-harmful`); a patch with 20 `SCREEN_DATA` lines fails with the screen's `there must be exactly 21 SCREEN_DATA lines` (`-screendata-rows`) |
| T-datagen-07 | P2 | computed values: hero diagonal steps (`hstep·cos(atan2(v,h))`), `HERO_MOVE_XMAX/YMAX`, `REAL_PIXEL_WIDTH/HEIGHT` thresholds, heap size, `GAME_NUM_TOTAL_ENEMIES`, item ids/bitmasks, screen→dataset map. As built: three hero step pairs (FFP `int(256·x)`), `XMIN/YMIN` = `LEFT·8`/`TOP·8`; `XMAX/YMAX` is written as `T-datagen-07-xymax`, `(RIGHT+1)·8 − w` and `(BOTTOM+1)·8 − h` (D-07 decided for datagen's value, fixed by #169); bullet thresholds from SP1's definition (`8·cols − w + 1`, 1 without `REAL_PIXEL_*`; `w % 8 == 1`, where datagen emits 0 = "always draw", is not tested); heap `20 + 26·sprites + 30·spritechars` with SP1's extra row and column; screen→dataset map on 128K and 48K (forced); every expected value is computed in the test from the fixture's inputs. Added by task 38 (#161): `-anim` (animated HARMFUL and OBSTACLE btiles get the same `animated_btile_s` record as a DECORATION; since #201 (D-59) the record's `initial_sequence` must equal its `current.sequence`, the index of `SEQUENCE`, which is 1 for the HARMFUL one), `-png` (btile `PNG_HMIRROR`, `PNG_VMIRROR`, `PNG_ROTATE=1`, sprite `PNG_DATA`/`PNG_MASK` `HMIRROR`/`VMIRROR`: same output as a reference that reads a PNG transformed in the test, with controls; shown to fail on mutated `PNGFileUtils.pm`/`datagen.pl`: each mirror a no-op, clockwise rotation, sprite mirror flags dropped, animation only for DECORATION, the sequence delay replaced by the animation delay). Added by #225: `-seqdelay` (enemies with `SEQUENCE_DELAY=5`, `=0` and none get `sequence_delay` 5, 0 and the documented default 1, D-10) |
| T-datagen-08 | P2 | the dataset size limit datagen computes equals the B-04 limit — was XFAIL D-01, fixed (#219), passes. As built (before B-04 exists): the limit is derived as §4 says B-04 will, `interrupts_128.iv_table_addr` (`etc/rage1-config.yml`) − `BANKED_DATASET_BASE_ADDRESS` (`dataset.h`) − the heap size computed from the fixture; `T-datagen-08-heap` also checks `BUILD_MAX_HEAP_SPRITE_USAGE` equals that heap size (B-08) |
| T-datagen-09 | P2 | `CUSTOM_CHARSET` with `RANGE` not starting at 32 emits the right glyphs and the declared array size (was XFAIL D-25, fixed by #240). As built: ranges none, 32-40, 48-57, 65-90 and 127-127 (the file's last glyph); the MIN/MAX defines (`-defines`), the initialiser count (`-size`) and the glyphs of chars MM..NN (`-glyphs`) pass for all. Added by #283 (D-115): `-bounds`, `RANGE` 16-40 (MIN below 32), 50-40 (MIN above MAX) and 32-256 (MAX above 255) are rejected with a message naming the file, line and range; 32-255 with a 1792-byte file is accepted. The fixture font's byte j of char c is `( c * 13 + j * 7 ) & 0xFF`, so no two glyphs are alike (#286: with `( c * 8 + j ) & 0xFF`, chars c and c + 32 had the same glyph, and a seek to `MIN * 8` without the `- 32` passed `-glyphs` for 32-40, 48-57 and 65-90; with the new font that mutant fails those three, and the none and 127-127 cases fail on the short read) |
| T-datagen-10 | P3 | `-c` state dump is stable (sorted keys). As built: the dump is identical for `PERL_HASH_SEED` 0..5 (D-02, fixed in #217 with `Data::Dumper`'s `Sortkeys`); `-loads`: it evals back with the parsed screens, items and sounds |
| T-datagen-11 | P2 | `SOUND <KEY>=<value>` emits `#define SOUND_<KEY>`; a crumb type with `CODESET=0` places its action function in the codeset (D-33, fixed in #248: `'0'` was treated as "home"). As built: `-sound` (the 7 documented events over two lines; in key order since #217 fixed D-02), `-crumb-home` (no CODESET: home), `-crumb-codeset` (128K: in codeset 0's function table, declared there as `void f( struct crumb_info_s *c )`, `CODESETS` enabled, the home `all_crumb_types[]` names a generated home stub `codeset_crumb_action_<fn>` that pages bank 6 in, calls the function with the crumb type pointer and pages the caller's bank back, and `game_data.h` keeps the action's prototype), `-crumb-codeset-48` (48K: `CODESET` ignored, the table names the action, no stub, no `CODESETS`). The stub runs on the engine in U-banking-07. Added by #285 (D-116): `-crumb-macro` (no `CALL_CODESET_FUNCTION_<fn>()` for a crumb action, home or codeset 0 on 128K, and on 48K), `-codeset-zeros` (`GAME_FUNCTION`, `CRUMB_TYPE` and `BINARY_DATA` with `CODESET=00` give the same output as with `CODESET=0`, in a 128K game with another function in codeset 0). Added by #296 (D-122): `-codeset-nonnumeric` (`GAME_FUNCTION` and `CRUMB_TYPE` with `CODESET=foo` are rejected with the file and line; `CODESET=home` is accepted; since #298 the message also shows the value: `invalid CODESET 'foo', it must be 'home' or in range 0..0`); `-codeset-numbers` (a gap in the `CODESET` numbers is an error, and `NUM_CODESETS` counts the codesets with `BINARY_DATA` only) and `-custom-declared` (`game_data.h` declares the `TYPE=CUSTOM` functions of the program) (#538) |
| T-datagen-12 | P2 | 48K SUB with `COMPRESS=1` is rejected by datagen with a clear message (or supported end to end) — was XFAIL D-17, fixed (#232: rejected), passes. As built: the rejection (message naming the SUB and `COMPRESS`); `-controls`: the same SUB without COMPRESS on 48K, and with COMPRESS=1 on 128K, are accepted |
| T-datagen-13 | P2 | a `DATASET home` btile used on a screen of a numbered dataset (D-57, fixed in #203): the dataset source does not define `BTILE_<name>`/`BTILE_ID_<name>` again (`game_data.h` has them, with the home index), a btile only in that dataset keeps its `BTILE_ID_<name>` but gets no `BTILE_<name>` pointer (it pointed into `home_assets` with the dataset's index and nothing used it, #481), and the screen's background with the home btile names it by its dataset index (the one its `DECORATION` has, which differs from the home index in the fixture) |
| T-datagen-14 | P2 | `HOTZONE` state slots (D-63, fixed in #204): a hotzone with `CAN_CHANGE_STATE=1` gets a state slot whose initial state is its `ACTIVE` (`-slot`); one with `ACTIVE=1 CAN_CHANGE_STATE=0`, or with none of them, has `ASSET_NO_STATE` (`-nostate`); one of them without the other, and `ACTIVE=0 CAN_CHANGE_STATE=0`, fail with the file and the line (`-bad`) |
| T-datagen-15 | P2 | hero `LIVES MAX_LIVES` (#175): a value below 255, decimal or hex, gives `#define HERO_MAX_LIVES <n>` in `game_data.h`; none or 255 gives no define, so other games generate the same output (`-define`); `MAX_LIVES` 0, 256, `0x100`, not a number or empty, and `NUM_LIVES` above `MAX_LIVES` (or above the default 255) are rejected with a message naming the argument (`-error`) |
| T-datagen-16 | P2 | btile state slots (#260): an `OBSTACLE`, `HARMFUL` or `DECORATION` with `CAN_CHANGE_STATE=1` gets a state slot whose initial state is its `ACTIVE` (`-slot`); one with `ACTIVE=1 CAN_CHANGE_STATE=0`, or with none of them, has `ASSET_NO_STATE` (`-nostate`); one of them without the other, and `ACTIVE=0 CAN_CHANGE_STATE=0`, fail with the file and the line (`-bad`). The engine already honours the slot: `map_draw_screen()` and `btile_animate_all()` skip an inactive btile, and the tile type map, which collisions read, is written only when a btile is drawn |
| T-datagen-17 | P2 | 128K screen without a numeric `DATASET` (D-127, fixed in #278): a screen with no `DATASET`, or `DATASET home`, in a 128K game stops datagen with a message naming the screen, its file and the line of its `BEGIN_SCREEN`; `-controls`: a 128K screen with `DATASET 0`, a 48K screen without `DATASET` or with `DATASET home`, and a 128K screen without `DATASET` whose `PATCH_SCREEN` sets `DATASET 0`, are accepted (the check runs after the patches) |
| T-datagen-21 | P2 | CPC datagen paths (#342, #343, #346, #348): `CPC_MODE` (`-mode-default`: a game without it gets `CPC_MODE_1`, the output of `CPC_MODE 1`, #403; `-mode-1mono`: `1_MONO` defines `CPC_MODE_1_MONO`; bad value fails with file and line, no effect on ZX; `-mode2` (#430): `CPC_MODE 2` defines `CPC_MODE_2` and no other mode, and gives the output of the `1_MONO` game but for `features.h`; `CPC_MODE 0`, #431: T-datagen-29), the 1_MONO cells equal the ZX ones, `-p cpc464` on a `PLATFORM zx48` game; `-platform`: a CPC 464 game's `features.h` has `PLATFORM_CPC464`, `PLATFORM_CPC_FLAT`, `INPUT_BACKEND_CPC` and no ZX feature; `-audio`: an arkos2 `TRACKER` gives `AUDIO_MUSIC_BACKEND_CPC_AY` (with `FX_CHANNEL` also `AUDIO_SFX_BACKEND_CPC_AY`), the songs table in `game_data_tracker_cpc.c` and the song in `generated/`, and a vortex2 `TRACKER` fails; `-codeset`: a `GAME_FUNCTION` with `CODESET` on a CPC 464 game gives `CODESETS_48` and not `CODESETS`, and the 48K codeset assets structure, as on a 48K ZX (no banks on cpc-flat, #365); its CPC games say `GFX_BACKEND JSP`, and `-mono-cells` compares with the ZX game with `GFX_BACKEND JSP`; `-gfx` (#391, #403, #405): a CPC 464 game with `GFX_BACKEND SP1` or `SPRITE_ENGINE SP1` fails with `Game Config: PLATFORM cpc464: the CPC sprite engine is JSP, not SP1: remove the SP1 setting ...`; a CPC game with screens and no `GFX_BACKEND` gets JSP, the CPC default since #403: `GFX_BACKEND_JSP` and `SPRITE_ENGINE_JSP`, the output of `GFX_BACKEND JSP`; so does one without screens, since #405. Before #391 a CPC game with SP1 passed datagen and failed later in the build; from #391 to #403 one with screens and no `GFX_BACKEND` failed; from #403 to #405 one without screens got no JSP backend; `-loading` (#381; #403 before): `LOADING_SCREEN PNG=` on a CPC game writes `generated/loading_screen.scr` (16384 bytes) and `loadscreen_inks.inc` (the inks by use) and `LOADING_SCREEN` in `features.h`, the rest as without it; `WAIT_ANY_KEY=1` puts `LOADING_SCREEN_WAIT_ANY_KEY` in `features.h`, with no warning (#436; before it, a warning and not in `features.h`); `SCR=` (a ZX screen) is a warning (`LOADING_SCREEN SCR=... ignored, a ZX screen: ...`) and the output is that of the game without it, with `WAIT_ANY_KEY=1` too; a 256x192 PNG fails, saying so; no warning and no CPC screen on ZX. `CPC_MODE=0` and `CPC_MODE=2` (#442): the screen from a 160x200 or 640x200 PNG, not that of mode 1, and `LS_MODE` and the 16 or 2 inks in `loadscreen_inks.inc` (`defc LS_MODE = 1` before the inks of mode 1 too), the rest as without `LOADING_SCREEN`; `CPC_MODE=1` gives the screen without it; a 320x200 PNG in mode 0 fails, saying so; `CPC_MODE=3` fails; `CPC_MODE=0` is ignored on ZX. From #403 to #381 any CPC `LOADING_SCREEN` was a warning that changed nothing but `features.h` |
| T-datagen-22 | P2 | `CPC_SCREEN_POSITION` (#347), where the 32x24 game screen sits on the 40x25 CPC screen (80x25 in `CPC_MODE 2`, #430): a `PLATFORM cpc464` game without it gets row 0, column 0 in `features.h` (`-default`); `TOP` and `LEFT` go to `features.h` as `CPC_SCREEN_POSITION_TOP`/`_LEFT`, and one given alone leaves the other 0 (`-set`); a value out of range (`TOP` 0..1, `LEFT` 0..8), not a number, or an unknown option fails with file and line (`-bad`); in `CPC_MODE 2` (80x25 cells, #430) `LEFT` is 0..48: `TOP=1 LEFT=48` goes to `features.h` and `LEFT=49` fails with file and line, with `CPC_MODE` after the position (`-mode2`); on a ZX game it changes nothing: same output as without it, no position in `features.h` (`-zx`) |
| T-datagen-23 | P2 | PNG assets on a CPC 1_MONO game (`lib/RAGE/Datagen/PngDispatch.pm`, #348): a btile from `PNG_DATA` (with `PNG_HMIRROR=1`, `PNG_ROTATE=2`) and a sprite from `PNG_DATA`/`PNG_MASK` (plain and `HMIRROR=1`) give the ZX game's output but for `features.h`; control: another image gives another CPC output |
| T-datagen-24 | P2 | `CPC_MODE 1` in 4 colours (#352, #353, #354): datagen's palette (`-auto`), the pen of a sprite from its enemies (`-enemy`), `CPC_PALETTE` and the nearest pen (`-palette`), a cell whose ink and paper fall on one pen (`-same-pen`), `CPC_COLOR_MAP` (`-map`), bad values (`-bad`), 16-byte charset glyphs (`-charset`), `CPC_PNG_DATA` art (`-png-btile`, `-png-sprite`, `-png-bad`, `-png-palette`, `-png-level`; `-png-transparent`, #548: transparent pixels are read as black, also with the `MASKCOLOR` under the transparency), a one-colour palette (`-one-colour`), ZX, `1_MONO` and `2` (#430) ignore the settings (`-ignored`; `CPC_PALETTE` ZX only since #441), `CPC_PALETTE` in `2` fails with file and line, also with `CPC_MODE` after it (`-mono-palette`, #441; in `1_MONO` too until #514); `-mono-pens` (#514): in `1_MONO` a `CPC_PALETTE` gives the feature `CPC_MONO_SPRITE_PENS`, the 4 inks, the pen 1 to 3 of each ZX colour (nearest, never pen 0) and the hero's and bullets' `COLOR`, the graphics are those without it, and other than 4 colours fails; `-imask` (#399): `CPC_MODE 1_IMASK` gives the palette and BTiles of `1`, the feature `CPC_MODE_1_IMASK` and graph-only sprite frames; `-imask-pen0` (#441): in `1_IMASK` a CPC art (`CPC_PNG_DATA`) sprite's opaque pixels in pen 0 warn, naming the sprite, the frame, how many and the first (none in `1`; none for ZX art, also with a `MASK` outline in pen 0, #448: before it, the ZX art of the `1_IMASK` games warned too); `-png-only` (#440): a BTile and a sprite with `CPC_PNG_DATA` and no ZX art (`PIXELS`, `ATTR`, `MASK`) give, in `CPC_MODE 1`, `1_IMASK`, `0` and `0_IMASK`, the BTile and sprite bytes and `features.h` of the game with the ZX art too, and BTile attributes 0; ZX, `1_MONO` and `2` fail naming the BTile, the sprite and what they lack; `-hero-color` (#510): the hero's `COLOR` and its bullets' count as one more enemy of their sprite, and add no feature or `#define` on CPC |
| T-datagen-25 | P2 | `*_AREA` fit on the screen (#372, #376): on a ZX game every area must have `TOP`/`BOTTOM` 0..23 and `LEFT`/`RIGHT` 0..31: every area at those limits builds (`-zx-fits`); one off on each edge of each area fails naming the area, file, line and limit, also with a `CPC_SCREEN_POSITION` (ignored on ZX) in the config (`-zx-edge`); a value not given or not a number fails the same way (`-zx-value`). On a `PLATFORM cpc464` game every `GAME_AREA`, `LIVES_AREA`, `INVENTORY_AREA`, `DEBUG_AREA` and `TITLE_AREA` must have `TOP`/`BOTTOM` 0..24-T and `LEFT`/`RIGHT` 0..39-L, T and L those of `CPC_SCREEN_POSITION` (given after the areas): every area at those limits builds, with no position, `TOP=1 LEFT=8` and `LEFT=4` (`-fits`); one off on each edge of each area (`TOP=-1`, `LEFT=-1`, `BOTTOM`/`RIGHT` one past the limit), with no position and `TOP=1 LEFT=8`, fails naming the area, file, line and limit, and only that value (`-edge`); a value not given or not a number fails the same way (`-value`); in `CPC_MODE 2` (#430, given after the areas) `LEFT`/`RIGHT` are 0..79-L: every area at those limits builds with no position, `TOP=1 LEFT=48` and `LEFT=24`, and `GAME_AREA` `RIGHT` one past the limit fails as in `-edge` (`-mode2`) |
| T-datagen-26 | P2 | A sprite pixel set in both `PIXELS` and `MASK` on the CPC (#373; ZX draws it in ink, (background AND mask) OR graphic): a `PLATFORM cpc464` `CPC_MODE 1_MONO` game gives the ZX game's sprite bytes, the pixel's mask and graphic bits both set (`-mono`; JSP's MONO kernels composite like ZX); `CPC_MODE 1` fails naming the sprite, frame, row and column, in frame 0 and in frame 1, and builds without such a pixel (`-mode1`); the ZX game builds (`-zx`) |
| T-datagen-27 | P2 | SOUND events on the CPC (#358): on a `PLATFORM cpc464` game each `SOUND` event is the built-in AY effect of the kind of `BEEPFX_*` it names (`BEEP` for any other value), one `extern` per effect used, `AUDIO_SFX_BACKEND_CPC_SOUND` (`-cpc-default`); `CPC_SOUND_MAP EVENT=EFFECT` changes those events only, also from a `PATCH_GAME_CONFIG` (`-cpc-map`); no feature without `SOUND` (`-cpc-silent`); on a `PLATFORM cpc6128` game (#429: the effects in bank 4) each `SOUND` event is the index of the same effect in datagen's list, no `extern`, `AUDIO_SFX_BACKEND_CPC_SOUND`, `CPC_SOUND_MAP` as on the 464, no feature without `SOUND` (`-cpc6128`); ZX ignores `CPC_SOUND_MAP` (`-zx`); an unknown effect and an event without `SOUND` fail (`-bad-effect`, `-bad-event`); datagen and `engine/src/audio_cpc_ay_sfx.c` know the same effects, and its bank 4 table lists them in datagen's order (`-engine`) |
| T-datagen-28 | P1 | The codeset banks of a CPC 6128 game (#378): with `-p cpc6128` codeset N goes in the Nth bank of `banking.cpc-banked.codeset_valid_banks`, the banks `banktool.pl -p cpc-banked` lays the codesets out in, so `CODESET_VALID_BANKS` (game_data.h) is that list (`-cpc6128`; it was the zx128 list, bank 6, while banktool put codeset 0 in bank 5, and the codeset call ran an empty bank); a ZX 128K game keeps `banking.zx128.codeset_valid_banks` (`-zx128`) |
| T-datagen-29 | P2 | `CPC_MODE 0`, 16 colours (#431), on a `PLATFORM cpc464` game whose BTile and sprite have `CPC_PNG_DATA` art: `-feature`: `features.h` defines `CPC_MODE_0` and no other mode, the 16 colours of `CPC_PALETTE` and their gate array inks; `-btile`: a cell in 16 pens is 32 bytes, 4 byte columns of 8 lines, checked against an independent encoder in the gate array's bit order (left pixel pen bits 0-3 in bits 7, 3, 5, 1, right pixel one lower; JSP's `gfxgen.pl --mode 0` swapped bits 1 and 2 before v0.4.3, jsp#32); `-sprite`: a masked frame, 8 blank (mask, graph) pre-rows, each byte column's 8 lines and 8 blank lines, `MASKCOLOR` transparent; `-auto`: without `CPC_PALETTE` pen 0 and 1 `DEFAULT_BG_ATTR`'s paper and ink, then the art's colours by cells, the rest pen 0's colour; `-png-only`: a BTile or sprite without `CPC_PNG_DATA` fails naming it; `-palette`: 4 colours in `CPC_MODE 0` or 16 in `CPC_MODE 1` (given before `CPC_MODE`) fail with file and line, 5 colours fail where read; `-charset`: `CUSTOM_CHARSET` glyphs are 32 bytes in the text pens; `-geometry`: `CPC_SCREEN_POSITION TOP=1 LEFT=0` goes to `features.h`, `LEFT=1` fails (`0..0`), `GAME_AREA RIGHT=19` builds and `RIGHT=20` fails; `-imask` (#432): `CPC_MODE 0_IMASK` defines `CPC_MODE_0_IMASK` and no other mode, has the palette, BTile and 32-byte glyphs of `0`, graph-only sprite frames (8 blank one-byte pre-rows, each byte column's 8 lines and 8 blank lines; `MASKCOLOR` and pen 0 pixels both 0; the opaque pen 0 pixels warned, #441), and the rules of `0`: a sprite without `CPC_PNG_DATA`, 4 colours, `LEFT=1` and `RIGHT=20` fail |
| T-datagen-30 | P2 | `CPC_ROM_FONT` (#518): on `cpc464` and `cpc6128`, `0` adds `CPC_NO_ROM_FONT` to `features.h` and changes no other file (`-off`), and `1` gives the output of a game without it (`-default`); ZX ignores it (`-zx`); any other value fails with file and line (`-bad`); with `0`, a screen `TITLE` with a character that no `CUSTOM_CHARSET` gives fails, naming the screen and the characters, and one within the charset's `RANGE`, or of spaces, builds (`-title`) |
| T-datagen-31 | P2 | The block of BTile cells shared by the datasets of a CPC 6128 game (#516; `SHARED_BTILE_CELLS` in `GAME_CONFIG`), on a `PLATFORM cpc6128` game with three datasets whose BTiles are made of known cells: `-block`: `shared_btile_cells.bin` holds the cells of two or more datasets, those of the most datasets first; each BTile of each dataset, read through its pointers into the block or the dataset's own cells, has its cells; a dataset stores only its other cells, and none when all are in the block; home, which shares a cell with one dataset, does not point to it; `-mode1`: the same in `CPC_MODE 1`, 16 bytes a cell; `-full`: only the cells that fit whole in the size, the others stay in the datasets; `-overlap`: cells that share bytes overlap in the block, so more of them fit, at any address; the one that does not fit stays in the datasets; the same output for hash seeds 0–3; `-ties`: where the algorithms take the same, the bytes are those of the Greedy in the block and of Iteration 2 in a dataset; `-zx128`: the same in a `PLATFORM zx128` game, with its base (`doc/design/SHARED-BTILE-CELLS.md`, "On the ZX Spectrum 128K"); `-place`: the addresses, in `game_data.h`: the block of the CPC at the stack's top or `0x0100` and the buffer after its whole size, or at a higher `-B`; that of the ZX 128 ends at `0xE840` (JSP) and `0xD1ED` (SP1); `SIZE` 2048 by default, in hexadecimal; `-off` (`ENABLED=0`, also in a `PATCH_GAME_CONFIG` over a line that turns it on; the last line counts whole), `-one` (a game with one dataset) and `-flat` (ZX 48 and CPC 464): the output without the line, no block; `-bad`: other values and options stop datagen, with the file and the line |
| T-datagen-32 | P2 | `CPC_FAST_SPRITES` (#521): on `cpc464` and `cpc6128` in `CPC_MODE 1_MONO`, `1` adds `CPC_FAST_SPRITES` to `features.h` and changes no other file, with and without a `CPC_PALETTE` (`-on`), and `0` gives the output of a game without it (`-default`), as in any other `CPC_MODE`; `1` in each of the others fails with file and line, also with `CPC_MODE` after it (`-mode`); ZX ignores it (`-zx`); any other value fails with file and line (`-bad`) |
| T-datagen-33 | P2 | `ENEMY_FRAME_ON_MOVE` (#524): `1` adds `ENEMY_FRAME_ON_MOVE` to `features.h` and changes no other file (`-on`), `0` gives the output of a game without it (`-default`), any other value fails with file and line (`-bad`) |
| T-datagen-34 | P2 | `CPC_SPRITE_SECOND_PEN`: on `cpc464` and `cpc6128` in `CPC_MODE 1_MONO` with a `CPC_PALETTE`, `1` adds `CPC_SPRITE_SECOND_PEN` to `features.h` and changes no other file (`-on`), and `0` gives the output of a game without it (`-default`), also without a palette; `1` without a palette or in any other `CPC_MODE` fails with file and line (`-mode`); ZX ignores it (`-zx`); any other value fails with file and line (`-bad`) |
| T-datagen-35 | P2 | The cell maps, on a CPC 6128 game but where it says another (`SCREEN_STORE CELLMAP`, #530, `doc/design/CELL-MAPS.md`): the picture and the tile types of each screen, painted from the grid, the table of cells and the BTILEs that stay, are those of the output without it, with the BTILEs with state shown and hidden, in cells of 8 and 16 bytes (`-mono`, `-mode1`; those of 32, in T-datagen-36), with the cells packed with each algorithm (`-packing`, that also checks what the build says of the packing, and `packing.txt`), and on the ZX 128 and the ZX 48, with SP1 and `MODE=FULL`, where the attribute of each cell is compared too, and with JSP and `MODE=MONO`, that has none (`-zx128`, `-zx128-mono`, `-zx48`, `-zx48-mono`), and on the CPC 464 (`-cpc464-mono`, `-cpc464-mode1`); `cell_maps.asm`, of the platforms without banks; more than 255 cells there, and more than 256 in a screen (`-zx48-many`), and just 255 and 256, with numbers of one byte and of two (`-zx48-255`, `-zx48-256`); which BTILEs stay (`-stay`) and their numbers in the rules, also in one that two screens share (`-rules`); more than 255 cells (`-groups`); any hash seed (`-seed`); the sizes in `game_data.h` (`-low`); nothing to store gives the output without it (`-none`), as does `SCREEN_STORE BTILE`, on any platform, and the last `SCREEN_STORE` wins (`-default`); the errors: 257 different cells in a screen, when 256 are drawn (`-big`), `ENABLE_BTILE` in a rule of the game events (`-events`), an attribute that cannot be read (`-attr`), another value (`-bad`) |
| T-datagen-36 | P2 | The packing of the cells of the cell maps (`doc/design/CELL-MAPS.md`), from the subs of `RAGE::Datagen::CellMaps`: with Jigsaw, the Greedy and the Chain each number gives back its cell, in cells of 8, 16 and 32 bytes, with 1, 40 and 300 of them, and one that is another one upside down or mirrored is stored once (`-cells`); each algorithm is the smallest, and selected, in a made case (`-wins`); the Chain is not if it wins less than its code takes (`-code`); a segment has 32 cells at most, and there are more segments when each screen has a few cells (`-segments`); the same bytes with any hash seed (`-seed`) |
| T-datagen-37 | P2 | The settings of the colour themes (`doc/design/COLOUR-THEMES.md`): `-mono`: `COLOR MODE=FULL RUNTIME_MONO=1`, on the four platforms, gives its feature and keeps the attributes of the BTILEs, and 0, or not having it, does not give it; `-mono-bad`: another value, and `RUNTIME_MONO=1` with `MODE=MONO`, are errors; `-cells`: `GAME_FUNCTION TYPE=USER_CELLS_LOADED` with `SCREEN_STORE CELLMAP`, on `zx128` and `cpc6128`, gives its feature and the declaration and call of the function; `-cells-bad`: it is an error with `SCREEN_STORE BTILE`, on `zx48` and `cpc464`, in a CODESET, and in a game with no plain OBSTACLE, each with its message |
| T-datagen-38 | P2 | `BIN_TARGET` (#532): `-valid`: every target of each platform, alone and together, is in `generated/bin_targets`, in lower case, once each, whatever the case and the blanks, and no other file changes; `-none`: a game without it has no such file; `-patch`: the last one wins, in `PATCH_GAME_CONFIG` too, and only that one is checked; `-forced`: it is checked for the platform that is built (`-p`, `-t`), not the one of the game; `-bad`: a target of another platform, or of none, is an error that names it, where it is, the platform and its targets; `-empty`: no targets, or one missing between commas, is an error with file and line |
| T-datagen-39 | P1 | The arguments of the directives (#535), the table of `lib/RAGE/Datagen/Arguments.pm`: for each directive, `CHECK` and `DO`, a line with an unknown argument and none of the needed ones is an error that names them, the directive, the file and the line (`-args`), as one without its value, or with a value that it does not take (`-value`), and every one of the table has its case (`-all`); the arguments that datagen accepted and did not use, and those of another directive, are errors (`-unused`), and so are the blanks around `=` and `\|` (`-blank`), and what is not a number or is out of range (`-number`); a game with its numbers in hexadecimal, as `0xNN` and as `$NN`, gives the output of the same game with them in decimal (`-hex`); expressions, names and hexadecimal numbers in the rules go to the C source as they are (`-accept`); `VAR_ID` from 0 to 254, and the highest one, also in hexadecimal, gives the number of variables (`-var`); `BINARY_DATA` with only `OFFSET` or only `SIZE`, compressed or not (`-binary`) |
| T-datagen-18 | P2 | JSP sprite limit (D-133, #303; #313): the JSP build sizes JSP's sprite registry (`JSP_SPRITE_REGISTRY_SIZE`) to the game's sprite pool (`GFX_JSP_MAX_SPRITES` = most enemies on one screen + hero + `MAX_BULLETS`), and the registry count is 8-bit (`external/jsp/include/jsp.h` accepts 1..255), so a JSP game needing more than 255 sprites stops datagen with a message naming the count, its parts and the limit: 251 enemies + hero + 4 bullets and 254 enemies + hero + 1 bullet (256 each) fail (until #504 the second case was 255 enemies + hero without a weapon; that screen needs 256 asset states, which datagen now rejects first); `-ok`: 12 enemies + hero + 4 bullets (17, more than JSP's default 16) passes with `GFX_JSP_MAX_SPRITES` 17; `-255`: 250 enemies + hero + 4 bullets passes with 255; `-sp1`: 17 sprites with `SPRITE_ENGINE SP1` are accepted, without `GFX_JSP_MAX_SPRITES`. As built for #303 the limit was 16 read from `jsp.h`; that datagen fails `-ok` (exits 1: "the game needs 17 sprites ... at most 16") |
| T-datagen-19 | P2 | `PLATFORM` and `GFX_BACKEND` and their permanent aliases `ZX_TARGET` and `SPRITE_ENGINE` (decision D4 of epic #120; #330): `PLATFORM zx48` (`zx128`) gives the output of `ZX_TARGET 48` (`128`) and defines `PLATFORM_ZX48` (`ZX128`) and `ZX_TARGET_48` (`128`) (`-platform-zx48`, `-platform-zx128`); `PLATFORM zx128` forced to 48 with `-t 48` gives the output of `ZX_TARGET 128` forced to 48 (`-platform-forced`); an unknown `PLATFORM` fails with file and line (`-platform-bad`); `GFX_BACKEND SP1` (`JSP`) gives the output of `SPRITE_ENGINE SP1` (`JSP`) and defines both `GFX_BACKEND_*` and `SPRITE_ENGINE_*`, and JSP's output differs from SP1's (`-gfx-sp1`, `-gfx-jsp`); an unknown `GFX_BACKEND` fails with file and line (`-gfx-bad`) |
| T-datagen-20 | P2 | generalised `PATCH_*` directives (`doc/design/DATAGEN.md`; #330), each patch file in `game_data/patches/<section>/`, read after the regular files: `PATCH_GAME_CONFIG` with a `COLOR MODE=MONO` line gives the output of the same line written in `GAME_CONFIG` (`-game-config`), and one read before any `GAME_CONFIG` fails with file and line (`-game-config-early`); `PATCH_HERO` with `HSTEP` gives the output of the hero written with it (`-hero`); `PATCH_HERO` with `LIVES` (#324: a patched `LIVES` left an empty `HERO_MAX_LIVES` define): `NUM_LIVES=5` gives `HERO_NUM_LIVES 5` and no `HERO_MAX_LIVES`, `MAX_LIVES=9` gives `HERO_MAX_LIVES 9`, both equal to the hero written with that line (`-hero-lives`), and `MAX_LIVES=0` or `NUM_LIVES` above `MAX_LIVES` fail as they do without a patch (`-hero-lives-max`, `-hero-lives-num`); `PATCH_BTILE` and `PATCH_SPRITE` adding a `SEQUENCE`: datagen exits 0 and the sequence is in the output (`-btile`, `-sprite`); that its frame list holds its frame is TODO (#337: `END_BTILE` and `END_SPRITE` skip the compile step in a patch, so the patched sequence has 0 frames); patching a name that does not exist (for `PATCH_HERO`, not the loaded hero's) fails with file and line (`-*-undefined`); #537: `LOADING_SCREEN` replaces the whole line, `WAIT_ANY_KEY` too, and is in `generated/loading_screen` (`-loading-screen*`); `SINGLE_USE_BLOB` adds a SUB after the others, in `generated/single_use_blobs` (`-subs`); `PLATFORM` and `ZX_TARGET` fail with file and line (`-platform`); so does another `NAME` in a `PATCH_SCREEN` (`-screen-name`); `PATCH_HERO` with `BULLET` or `DAMAGE_MODE` gives the output of the hero written with that line (`-hero-bullet*`, `-hero-damage*`) |

**Layout** (task 16, as built). `tests/tools/lib/DatagenTest.pm` holds the
helpers: a fresh temporary game made of `tests/tools/fixtures/datagen/base/`
(a minimal 48K game) plus overlay directories copied on top, datagen run in
it like `make data` (same file order, `PERL_HASH_SEED=0`), and output
comparison. T-datagen-01 keeps one directory per family,
`fixtures/datagen/01/<family>/{overlay,golden}/`; the goldens are in git
through a negation in `.gitignore` (`game_data*.c/.h` are ignored
elsewhere) and are rewritten only by `make test-update-refs
ONLY=T-datagen-01` (a tier T name runs `tests/tools/<ID>.t` with
`UPDATE_REFS=1`). T-datagen-02 … 17 build their cases from the base fixture
with small in-test edits (`run_datagen` also takes `dump => 1`, for `-c`, and
`seed => N`, for `PERL_HASH_SEED`, used by T-datagen-10). The defects these
tests found are D-43 … D-46.

### 5.2 lib/RAGE modules

| ID | Pri | Test |
|---|---|---|
| T-btile-01 | P1 | dedupe property, on `btile_deduplicate_arena_best` (what datagen uses) and on algo2, jigsaw and greedy: for every original cell *i*, `arena[off[i]..off[i]+7]` equals the original bytes; arena never larger than the input; for best, algo2 and greedy at most 8 bytes per distinct cell (jigsaw alone does not promise it); best is the smallest of the three; exact sizes where the input fixes them (identical cells, no possible overlap, a 7-byte-overlap chain, strings cut in cells that also share one byte, which only greedy puts together again); the same with cells of 16 and 32 bytes; same result for hash seeds 0–5 (D-02, fixed in #217). Inputs: synthetic sets and the cells of the `.dmp` dumps from `tests/cbd_compress/` (now `misc/experiments/cbd_compress/`), copied as `tests/tools/fixtures/btile/<game>.cells` |
| T-btile-02 | P2 | tiledef parsing (`games/mapgen` tiledef, synthetic files, every error message with file and line; an invalid type is rejected, naming file, line and type, and each of the five documented types is accepted in any case — was XFAIL D-38, fixed by #179; whitespace-only lines (spaces and tabs, a CRLF blank line, an indented comment with trailing blanks, a CRLF file) are ignored like blank ones: the btiles equal those of the file without them, with no warnings — was XFAIL D-39, fixed by #180; a data line indented with spaces or tabs gives the btiles and tiledef lines of the unindented file — was D-113, fixed by #276); `btile_validate_png_tiledefs`; rotate/mirror identities (mirror∘mirror = id, 4 × rotate = id) and each tiledef transform agrees with the PNG transform mapgen applies with it; `tools/tiledef-mirror.pl` (`-h`, `-v`) and `tools/tiledef-rotate.pl` (`-l`, `-r`) give for data lines indented with spaces or tabs the output of the unindented ones — was D-117, fixed by #290 — and keep the type and metadata after a data line's geometry — was D-120, fixed by #294 |
| T-btile-03 | P2 | datagen's btile arena dedupes cells of the asset backend's cell size (#351): 8 bytes on ZX and CPC mode 1 mono, 16 bytes in CPC mode 1. `generate_btiles` (`lib/RAGE/Datagen/Btiles.pm`, run directly with the backend stubbed in, since a game cannot set `CPC_MODE 1` before #352) on btiles with repeated cells (in one btile, across btiles, across frames, and cells sharing only an 8-byte half): with the ZX backend (`-zx`) and the mode 1 backend (`-mode1`) every cell has the backend's size, the arena is `btile_deduplicate_arena_best`'s for that cell size and smaller than the cells, and every frame's cell pointer points at that cell's bytes, at the offset `best` gives it |
| T-btile-04 | P2 | the BTILEs share their pointers to cells (`doc/design/BTILE-DATA-DEDUPE.md`, "The pointers"). `overlap_lists` (`lib/RAGE/BTileUtils.pm`): `-lists`, made cases (a list inside another, one that starts with the end of another, equal ones, of one value, none that share), the exact pool; `-many`, 150 lists of 1 to 60 values, more than 255 different ones: each list is where its offset says. What datagen writes: `-game`, a CPC 6128 and a ZX 128 game with three datasets, with the block of shared cells and without it: each frame of each BTILE, read through the table of BTILEs, has its cells; how many pointers each dataset has; what the build says; `-cellmap`, a dataset without BTILEs has no array; `-still`, a BTILE with frames that no screen animates: the table has the pointers of its first frame, in colour and in monochrome; `-seed`, the same output with another hash seed |
| T-cpcgfx-01 | P2 | datagen's CPC packer (`lib/RAGE/CPCGfx.pm`, through the mode 1 backend `lib/RAGE/AssetBackend/CPCMode1.pm`) gives the same bytes as JSP's asset tool, `external/jsp/tools/gfxgen.pl --platform cpc`, on the same art (decision D7 of epic #120; #350; format: `external/jsp/doc/CPC-ASSETS-FORMAT.md`): the art goes to RAGE1 as datagen ASCII rows or a pen grid and to `gfxgen.pl` as a PNG, and each piece's bytes are compared with its slice of `gfxgen.pl`'s output. `-btile`: 16-byte column-major tile cells (`-g tile`), several widths and heights, 1-2 frames; `-sprite`: masked sprite frames (`-g sprite_mask --extra-top-rows --extra-bottom-row`), each frame offset past its 8 pre-rows; `-sprite-imask` (#399): the same through the backend in `CPC_MODE 1_IMASK`, graph-only frames (`-g sprite_imask`), each frame offset past its 8 one-byte pre-rows; `-load`: sprites without mask (`-g sprite_load`), with and without each padding option; `-imask`: transparent pixels as pen 0 (`-g sprite_imask`); `-mode0`: 2-colour tiles and masked sprites in mode 0 (32-byte cells); `-mode0-imask` (#432): the backend's graph-only sprites in `CPC_MODE 0_IMASK` against `-g sprite_imask --mode 0`; `-multi`: pens 0-3 (mode 1) and 0-15 (mode 0) against `--multicolor`; `-m0-pens` (#439): a mode 0 tile with pens 1-8 on its first line is `0x84 0x98 0xB4 0xA9` (the gate array's bit order, worked out by hand as in JSP's `tests/cpc/gfxgen_mode0_test.pl`) and the same as `--multicolor`. Art: all clear, all set, all transparent, pixel checkerboard, 2x2 blocks, one set pixel at each position of the first cell's first line, and seeded random art. A missing `gfxgen.pl` is a failure, not a skip |
| T-png-01 | P2 | PNGFileUtils: attribute and bitmap extraction on `tests/test.png` (the call of `tests/test_attr_extract.pl`; both now in `misc/experiments/`; the image copied as `tests/tools/fixtures/png/test.png`) and on a synthetic PNG drawn with GD: mono/colour cells, black preferred as PAPER, BRIGHT, palette mapping, multi-cell regions, sprite data and masks by colour with mirrors, `PNG_HMIRROR/VMIRROR/ROTATE` (by hand and as identities). A cell's attribute + bitmap are checked by rendering them. D-40 (was XFAIL; fixed by #181): with 2 non-black colours of equal count (32 red / 32 blue, 32 cyan / 32 yellow) the bitmap and the attribute agree and are the same in every try for hash seeds 0–3 (tried in child perls with fixed hash seeds; the lower colour value is INK), and with more than 2 colours the 2 most frequent are kept and the warning names the third; D-41 (was XFAIL; fixed by #182): `attr_data_from_png` hmirror, vmirror and both, on a 2x2-cell region of 4 different attributes without a D-40 tie cell, come out in row-major order (hmirror reverses the columns of each row, vmirror the rows, as `png_hmirror`/`png_vmirror` do); palette mapping of colours equidistant from several ZX colours is the same for hash seeds 0–5 (D-02, #217). Added by #547: transparent pixels are read as black, whatever colour they have under the transparency (RGBA, palette, and an RGB image with a transparent colour), and partly transparent ones with their own colour |
| T-file-01 | P2 | `file_to_compressed_bytes`: ZX0 round trip through `z88dk-dzx0`, OFFSET/SIZE slices, a slice past the end and a missing input die; a compressor exiting non-zero (with and without output) or missing from `PATH` makes it die naming the compressor, and no temp files are left — was XFAIL D-14 (the message, the failing compressor that leaves output, and the temp files), fixed (#229), passes. As built: the message names the exit status (or that `z88dk-zx0` could not be executed) and shows the compressor's stderr; the temp directory (`TMPDIR`, private to the test) is empty after the successful calls and after each failure |
| T-config-01 | P2 | `etc/rage1-config.yml` loading (values read by hand from the file, `banked_functions` against its `- name:` lines, caching), `BuildFeatures.pm` parsing of a features.h in a temporary tree (only `#define BUILD_FEATURE_*` lines, missing file dies, caching) |
| T-config-02 | P2 | codeset banks from one source (D-29, #244): datagen and banktool run from a temporary root whose `etc/rage1-config.yml` has `codeset_valid_banks` ( 7, 3 ); codesets 0 and 1 must be in banks 7 and 3 in `.bank_num` (`game_data.c`), `CODESET_VALID_BANKS` (`game_data.h`, the initializer of `codeset_valid_banks[]` in `engine/src/codeset.c`) and `bank_bins.cfg`; fails on the pre-#244 tools (datagen rejects codeset 1). CPC 6128 (#407): with `banking.cpc-banked.codeset_valid_banks` ( 6, 7, 5 ), `datagen -p cpc6128` gives codesets 0 and 2 of a game with codesets 0, 1 and 2 banks 6 and 5 in `.bank_num` and `CODESET_VALID_BANKS`, and `banktool -p cpc-banked` puts codesets 0, 1, 2 in banks 6, 7, 5; fails when datagen reads the zx128 list on cpc6128 (it rejects codeset 2) |
| T-config-03 | P2 | a game's own `rage1-config.yml` over `etc/rage1-config.yml` (#512; `tools/merge-config.pl`, `make config`): `make config` in a temporary tree of links; `-merge` changed values and lists, the rest as in the engine's file, `interrupts_128` still the same as `interrupts.zx128`; `-read` the merged values in the make variables of `Makefile-zx128` and `Makefile-cpc-*` and in datagen's `game_data.h` (`make mem`: T-mem-01-config), also with `config` and the reader in one make; `-shared` the block of shared BTile cells (#516), turned on by the overlays of a game (`make config`, then `make data-cpc6128` and `make data`): the datasets point to it, and `game_data.h` and the make variables have its address and that of the buffer, also with another `stack_top` or `banked_dataset_base` in the game's file; `-none` no merged file without the game's; `-error` unknown keys, another kind of value, an empty value, not a number, `banked_functions` and a file with no keys stop `make config` and leave no merged file, and so do the old keys of the shared cells, with the line to write in the `GAME_CONFIG`; `-int` so does a 128K interrupt map that breaks a rule of B-09, with the right value in the message, and consistent maps pass |
| T-arkos-01 | P3 | Arkos2 helper (`arkos2_count_sound_effects`) on the converted songs in `games/default` and on a synthetic file; `.aks` conversion of the `games/default` songs and effects must equal the converted `.asm` files next to them; it needs Arkos Tracker at `ARKOS_DIR` (default `~/src/spectrum/arkos/Arkos Tracker 2`) and each conversion is SKIPped where its tool is absent. Without `tools.arkos.dir`, or with a directory that has not the tools, the error names the setting and its files (#541). The conversions write into the output directory they are given (a private temporary one here; `build/generated/` in datagen), the returned paths are there, no temporary file is left there after each conversion (also after a failed one), and nothing is written to `/tmp/song-<pid>.asm`, the per-process temporary name they used before (#277, #280; the shared fixed names `/tmp/song_<symbol>.asm` and `/tmp/fxtable_all_sound_effects.asm` are not checked, other processes may write them) |
| T-aytrace-01 | P3 | `tools/aytrace.pl` and `tools/ay-music-check.sh` (#359): the decoder on synthetic `z88dk-ticks -trace` lines (Spectrum ports, CPC PPI as the Arkos2 player drives it, R7 mask, a block OUT is an error); the songs of `games/default` (500 frames): PERIODS OK (each note table equals its PSG clock's) and WRITES IDENTICAL (CPC player against the ZX one, same periods); a different song gives WRITES DIFFERS, the player with the Spectrum periods on the CPC PERIODS WRONG. SKIP without z88dk-z80asm / z88dk-ticks |
| T-aytrace-02 | P3 | The CPC AY effects of the SOUND events (`engine/src/audio_cpc_ay_sfx.c`, #358) under `z88dk-ticks`: each built-in effect's PSG writes, frame by frame, are the ones its 8 bytes describe (noise, period sweep, mixer, volume decay), `R10 = 0` once at its end, and a new effect replaces the one playing. Built with `tests/lib/cpc/ticks_crt0.asm` (z88dk 2.3 and 2.4, #411). SKIP without zcc / z88dk-ticks |
| T-aytrace-03 | P3 | On the CPC, main-context PSG writes run with interrupts disabled (#358: the ISR writes the PSG too): for each CPC music backend, Arkos2 and Vortex2 (#360), a harness calls `init_tracker`, `tracker_stop` and `tracker_rewind` with interrupts enabled, and no PPI write in the `z88dk-ticks` trace comes while they are. Built as T-aytrace-02. SKIP without zcc / z88dk-ticks / JSP's headers |
| T-vortex2-01 | P3 | The Vortex2 player on the CPC plays at the ZX pitch (#385, #513), under `z88dk-ticks`. 500 frames of the song of `games/minimal_vortex2_cpc`, with an envelope slide set by hand: the player's register image is the same on the ZX and the CPC. The CPC output routine alone, on 500 register images: the PSG gets (`tools/aytrace.pl`) tone, noise and envelope periods divided by 1.7734 and rounded, tones by their 12 low bits, and R7-R10 and R13 as they are. SKIP without z88dk-z80asm / z88dk-ticks |

### 5.3 banktool, loadertool, banked function generator

| ID | Pri | Test |
|---|---|---|
| T-banktool-01 | P1 | synthetic datasets/codesets in a temp dir: banks ≤ 16384, no overlapping offsets, offsets match bytes in `bank_N.bin`, codesets in the expected bank, impossible layouts die with a message, that says how many bytes are too many and names the other `SCREEN_STORE`. As built: bank 4 starts with `banked_code.bin`, codeset 0 starts bank 6, only banks 1, 3, 4, 6, 7, no stray bytes, `bank_bins.cfg` lists each dataset/codeset once in its bank; a layout that fits only in a non-input order; codeset over 16 KB, 2 codesets (one bank in `codeset_valid_banks`, #244), datasets over the free space, one dataset over 16 KB, banked code over 16 KB die; `-cpc6128` (#542): with `-p cpc-banked` banks 5, 6 and 7 are filled first, and bank 4 last, after the banked code and up to its last byte; what is free in the messages counts that part of bank 4 |
| T-banktool-02 | P2 | deterministic `bank_bins.cfg`; gaps in dataset numbering handled. As built: `PERL_HASH_SEED` 0–5 give the same bank binaries and `dataset_info.asm`, and the same `bank_bins.cfg` (was XFAIL D-47, fixed in #188: passes); datasets 0, 1, 3 and 1, 2 are handled (was XFAIL D-48, fixed in #189: passes): exit 0, nothing on stderr, correct layout and `dataset_info` entries for the datasets present, `bank_bins.cfg` lists only them, and `dataset_info` keeps one entry per number up to the highest, because the engine indexes it by dataset number; the missing number (2, or 0) has the entry of the lowest dataset present (0, or 1), because `init_datasets()` always activates dataset 0 and must decompress a valid dataset |
| T-banktool-03 | P2 | 12 datasets (sizes from `tests/dataset_bank_optimizer`, now `misc/experiments/dataset_bank_optimizer`, copied to `tests/tools/fixtures/banktool/dataset-sizes.txt`) complete within a time limit (5 s; the run is killed at the limit, so the test takes 5 s while D-15 is open) — XFAIL D-15. As built (#194): the 12 fixture sizes plus 4 datasets of 1000 bytes, limit 3 s: they fit in the input order, so a search that stops at the first valid layout takes about 0.1 s, while the full search is 16! orders (days; 12! takes about 5 s, which made the 12-dataset run race the limit), so the verdict does not depend on machine speed or load; the run is killed at the limit. D-15 fixed in #230: the run passes in about 0.1 s; two sets of 16 datasets with no layout (16 x 5000 bytes, over the 73920 bytes free; one dataset of 16500 bytes, bigger than a bank, and 15 of 1000) must fail with "no dataset layout possible" within the same limit |
| T-banktool-04 | P2 | `banktool.pl -m`, the cell maps of the CPC 6128 and of the ZX 128 in what the datasets and codesets leave free (#530): the table and every cell of the string are whole at the addresses of `_cell_map_table` and `_cell_map_pieces`, with 1, 2 and 4 pieces and cells of 8, 16 and 32 bytes; the rest of each bank and of `bank_bins.cfg` is that without `-m`; a string that takes all that is left fits, and one byte more is an error, that says it; `-chain`: with `-C` (the Chain) the pieces are cut only between two segments, and all of them are found, as the engine looks for them, with 1 and 4 pieces and with all the space used, and one byte more is the error, that says "up to" the bytes of the segments that are over; `-zero`: `-m 0`, a game with `SCREEN_STORE CELLMAP` and nothing for the cell maps, gives the output without `-m`, and its message does not say to try `CELLMAP`; `-bank4` (#542): on the CPC 6128, a dataset in bank 4 and the cell maps after it, up to the last byte of the bank, and one byte more is the error |
| T-loader-01 | P1 | asm loader for synthetic bank/SUB sets: load order matches TAP order, sizes, swap vs compress code paths. As built: the generated asm's main flow is interpreted into a trace (bank switches, `LD_BYTES` loads with size/address/A/carry and the `jp nc,to_basic` check, swaps, decompressions, SUB calls with interrupts disabled, final jump) and compared with the trace expected from the inputs; org 0x8000/0x5E00; helper routines only when needed; the file assembles with `z88dk-z80asm` (SKIP if absent); 128K with every SUB kind (decimal, `0x`, `$` addresses), no SUBs, swap only, compress only; 48K; the target is loadertool's `-t` option, not the gdata's `ZX_TARGET`: forced 128K over a 48K gdata and forced 48K over a 128K gdata (D-31, #246); a missing or invalid `-t` exits with the usage message; a `SINGLE_USE_BLOB` value containing `=` is kept whole (D-111, fixed by #272: a SUB `NAME=a=b` is the one in `sub_a=b.bin`); the loader's first acts after `di` save BASIC's SP in `to_basic_sp` and set SP to the main start, and `to_basic` restores the saved SP before its `ret` (D-112, #275); the loads call the loader's own `LD_BYTES` routine, the ROM prologue (`inc d`, `ex af,af'`, `dec d`, `ld a,0x0f`, `out (0xfe),a`) and `jp 0x0562`, nothing refers to the ROM entry 0x0556, the first instruction is `di` and no load re-enables interrupts, and the border is restored from BORDCR after the last load (D-128, #297); no routine but `to_basic` has an `ei`, the helper routines past the jump to main included (`bswitch`, `memswap`, `dzx0_standard`, `LD_BYTES`; an `ei` added to any of them fails, #300); interrupts are disabled at every swap, decompression and SUB call, checked on its own (D-126, #274) |
| T-loader-02 | P2 | SUB overlap checks: touching ranges accepted, overlapping rejected, SUBs checked against loader/main/banks — was XFAIL D-16, fixed (#231), passes. As built: touching load ranges and a decompressed range touching a later SUB are accepted; a SUB loaded or decompressed over the loader ([loader ORG, main start): 0x8000 on 128K, 0x5E00 on 48K) or over the main binary is rejected, a swapped SUB's ORG range is rejected over the loader and accepted over main (the loader loads main first, then loads and runs the SUBs; the swap back restores main); no bank case (on 128K, banks are loaded into pages 1, 3, 4, 6, 7 and SUBs with page 0 at 0xC000, so they cannot overlap); a compressed SUB whose decompressed range starts below a later SUB and covers it was not rejected (D-49), fixed (#190): it is rejected with a message naming both SUBs, also over a later compressed SUB's load range; decompression over an earlier SUB or over the ORG range of a later swapped SUB is accepted; a SUB whose load range, decompressed range or swapped ORG range ends exactly at the loader ORG (0x8000), and a 48K one loaded up to 0x5E00, is accepted, and the loader sets SP to the main start before its first load: the BASIC stack right below the loader is left behind (D-112, fixed: #275) |
| T-loader-03 | P1 | the asm loader fits below the main binary (D-124, #273): `loadertool.pl -c <asmloader.bin> -t <48\|128>` accepts a loader of main start - loader ORG - stack reserve bytes and rejects one byte more, on 48K (0x5E00, main 0x5F00) and 128K (0x8000, main at `base_code_address` of `interrupts_128` in `etc/rage1-config.yml`), reserve 6 on both (20 and 38 until D-128 was fixed, #297), with a message giving loader size, ORG, reserve, main start, room and bytes over; a missing binary and a missing `-t` are rejected; `Makefile-48` and `Makefile-128` run the check right after assembling the loader; 48K loaders generated for 1 to 14 SUBs and assembled with `z88dk-z80asm` (SKIP if absent) are accepted exactly when they fit, with the size in the message, and enough SUBs do not fit (D-125, #281) |
| T-loader-04 | P1 | SUBs on the CPC 464 (#364): `loadertool.pl --platform cpc-flat` writes, for a game with SUBs, the BASIC loader `loader.bas` (ASCII: lines 10, 20..., CR LF, Ctrl-Z at the end; `MEMORY` one below the lowest SUB, a `LOAD"SUB<n>.BIN",&<LOAD_ADDRESS>` per SUB, then a `CALL &<RUN_ADDRESS>` per SUB, both in GAME_CONFIG order, then `RUN"MAIN.`) and `subs.txt` (`<name> <load address> SUB<n>.BIN` per SUB, for `Makefile-cpc-flat`), and the tape's loader `loader-tape.bas` (#435: the same with `!` before each file name, `LOAD"!SUB<n>.BIN"` and `RUN"!MAIN`), checked byte for byte for one SUB and for three (out of address order, hex `0x`/`$` and decimal addresses, a `RUN_ADDRESS`); no SUBs: none of these files; a SUB must lie in [0x1400, 0xA67C) (the edges accepted, one byte past them rejected, 0x0800 and 0xD1ED rejected; the low end measured on an emulated 464, #364), have `ORG_ADDRESS` equal to `LOAD_ADDRESS` and `RUN_ADDRESS` inside it, and no `COMPRESS=1`; overlapping SUBs rejected, touching accepted; a rejection names the SUB |
| T-loader-05 | P1 | SUBs on the CPC 6128 (#422): `loadertool.pl --platform cpc-banked` writes, for a game with SUBs, the SUB code of the boot stage `boot_subs.inc` (`boot_load_subs`: open, direct read and abandon of `SUB<n>.BIN` at each `LOAD_ADDRESS`, in GAME_CONFIG order; `boot_run_subs`: each SUB run in GAME_CONFIG order with interrupts disabled, swapped in and back or decompressed as on ZX 128, the gate array set to `0x8D` and `0xC0` after each; one `memswap`, no `dzx0_standard`, which is in `boot.asm`, no `ei`) and `subs.txt` (`<name> <load address> SUB<n>.BIN <binary>`, the `.zx0` one for `COMPRESS=1`), checked for one SUB (code compared line by line) and for three (swapped, compressed, plain with a `RUN_ADDRESS`; hex `0x`/`$` and decimal addresses; the run block as a trace); no SUBs: no file, nor the legacy `asmloader.asm`; the code assembles with the real `boot.asm` and `-DBOOT_SUBS` (SKIP without `z88dk-z80asm`), and without it is shorter. Checks: nothing below `boot_org` (0x0200) or past 0xFFFF, nothing loaded over `load_limit`-0xBFFF (edges accepted, one byte over rejected; run or decompressed there accepted), `RUN_ADDRESS` inside the run range, overlapping SUBs and a decompression over a later SUB rejected, touching accepted, `COMPRESS=1` and `ORG_ADDRESS` other than `LOAD_ADDRESS` accepted; `-c <boot.bin>` (`main.bin.zx0`, the packed program, in the input directory): nothing loaded over `GAME` (`boot_org` + boot.bin size), nothing decompressed over it, a swapped SUB run over the payload (the last `main.bin.zx0`-size bytes) accepted and over the boot stage's code rejected (edges both ways); a missing binary and `-c` without `-i` rejected; `Makefile-cpc-banked` runs `-c` after assembling the boot stage with the SUB code. A rejection names the SUB. The boot stage (#515; SKIP without z88dk): run in `z88dk-ticks` with a packed program of 24K, from a stack at 0xC000 as the firmware's, inside the RAM it unpacks to: the program is whole at 0x8000, the screen `0x4000-0x7FFF` clear, `ei; ret` at 0x0038 (a boot stage that keeps that stack fails); run there with stubs of the CAS calls, with two banks and with two banks and two SUBs, and the loading screen stage of both platforms: every file is closed with `CAS IN ABANDON`, which leaves the disc motor on, but `MAIN` on the 464, the last one; `Makefile-cpc-banked`'s `boot` accepts a `GAME` that ends at 0x7FFF, with its size report, and refuses one byte more with a message; it checks `boot_nr.bin` (the boot stage of the tape and of a loading screen) in the same way, against `0x8000` and against a SUB, and prints the end of the longer one (with `WAIT_ANY_KEY`, `boot_nr.bin`: a SUB on its last byte, after the end of `boot.bin`, is refused, right after it accepted); a packer that fails leaves no `main.bin.zx0`. With the block of BTile cells shared by the datasets (#516): run in `z88dk-ticks`, a block of 2K is whole at `0x0100`, over where the boot stage was, and the rest as without it; `boot` counts it in `GAME`, for its end (0x7FFF accepted, one byte more refused) and for a SUB (right after `GAME` accepted, on its last byte refused), and refuses, with a message, a block above `boot_org` (at it, accepted); the largest dataset is what the block leaves of the buffer, and one byte longer is refused, with the size of the block in the message |
| T-loader-06 | P2 | The block of BTile cells shared by the datasets of a ZX 128 game, in its build (`Makefile-zx128`; `doc/design/SHARED-BTILE-CELLS.md`), run in a temporary build tree with datasets 0, 2 and 10: `-dataset`: with a block, it is dataset 11 (after the last one, not in a gap), packed; it unpacks to the block, and its `.bin.save`, which `make mem` and B-12 read, is the block; it is in the list of datasets, and the engine is compiled with its number, address and real size; `-none`: without a block there is no dataset more and no define; `-buffer`: a block as big as the dataset buffer is accepted, one byte more stops the build with a message; `-map`: `zx-map-check` gives `tools/check-zx-map.pl` the address and the size that datagen left in `game_data.h`, and prints the place of the block; without a block, neither; `-cellmaps`, not of the block (#530): with cell maps the largest dataset is `CELL_MAP_LOW_SIZE` smaller (that size is accepted, one byte more stops the build), and banktool gets `-m` with the size of a cell, and `-C` if they are packed with the Chain, or `-m` with 0 when the `SCREEN_STORE` that datagen left in `generated/screen_store` is `CELLMAP` but there are no cell maps |
| T-loader-07 | P1 | The loader of the +3DOS disc, `tools/loadertool.pl --p3dsk` (`doc/design/BIN-TARGETS.md`, #532): for games without banks nor SUBs, with every kind of SUB, with bank 7 in one piece through bank 0 and in three pieces, with a SUB up to `0xFFFF` and one from the screen to the loader, the reads, the moves and the unpacking in place of the generated loader are run on a model of the RAM: nothing is read over bank 7, the system variables, the loader or another file, and the end is the memory that the tape leaves; the loader assembles and `-c` accepts it. A game that does not fit is rejected with the number of bytes too many, which is exact, also when the packed program alone is too big, or, if the room is there but not in one piece, with the size of the piece; a loader that does not fit below the program is rejected; `-t 48` gives the usage message. The calls to +3DOS, in `engine/loader-zx128/p3dsk.asm.in`, need a +3: tried by hand in JNEXT (#532), with a missing file, a bad sector and a truncated file |
| T-plus3disc-01 | P1 | `tools/plus3disc.pl` and `RAGE::DSK`: the image is read back through its sectors and its directory: names, headers of +3DOS, contents, files just below, at and above 16K, no block used twice, no entry without a name, the order of the sectors; a full disc, and one that is too full (how much), a wrong name; `dsk_image` without an order |
| T-loader-08 | P1 | The `.nex` of a game (`BIN_TARGET nex`, #532): `loadertool.pl --nex <file> -t <48\|128> [-s]` on synthetic games. The header (V1.2, the banks, the loading screen, the border, SP and PC) and the size of the file; the memory of the banks in the file, against what the tape loader leaves before the SUBs run: the program, the SUBs at their `LOAD_ADDRESS` (packed ones packed), the banks, the screen or an empty one; the code that runs the SUBs, `memswap` and `dzx0_standard` are the tape loader's; a bank over 16K or that has the program, a program or a SUB past 0xFFFF, a SUB in the ROM and a loader that reaches the program are refused, with a message and no file. SKIP without `z88dk-z80asm` |
| T-loader-09 | P1 | The disc by tracks for the +3 (`BIN_TARGET vtdsk`, #532): `loadertool.pl --vtdsk <file> -t 128 [-s]` on synthetic games. The boot sector (the disc specification, the sum 3); the loads of the generated loader, done by the test on the disc from the first sector of each next track, leave in memory the screen, the banks, the SUBs and the program whole, with blocks of 1, 511, 512, 4608, 4609, 9216 and 16384 bytes; the code of the SUBs is the tape loader's; the start of the program waits in the lowest free place, and no place is an error; a SUB in the loader or in the 96 bytes of its stack is refused, counting the whole sectors of its load, and one that touches them accepted; 40 tracks accepted and 41 refused with the list of blocks; a program shorter than the loader refused. The driver, `engine/loader-zx128/vtdsk.diskapi.asm`, needs a +3: tried by hand in JNEXT (#532), with those sizes, a bad sector, a missing one and a missing track. SKIP without `z88dk-z80asm` |
| T-make-01 | P2 | `Makefile-128` packages each SUB compressed exactly when its own `SINGLE_USE_BLOB` line has `COMPRESS=1`; D-90 fixed (#212). As built (task 38, #161): the `sub_%.tap` rule runs alone in a temporary directory (`Makefile-zx128` and `Makefile.common` linked from the repository, the output of datagen for the game of its tests with the SUB lines, and fake `sub_<name>.bin`/`.bin.zx0`), and each one-block TAP's data is compared with the two files: `abc` (`COMPRESS=1`) and `ef` (plain) pass; `ab` (a prefix of `abc`) and `cd` (plain, with a commented-out `COMPRESS=1` line for the same name) were XFAIL #212 (D-90) and pass since its fix (`grep -hiE '^[[:space:]]*SINGLE_USE_BLOB'`, then `sed 's://.*$$::'`, then `grep -iE 'NAME=$*([[:space:]]\|$$)'`, in both rules); trailing `//` comments, which datagen strips anywhere on a line: `gh` (plain, with a trailing `// COMPRESS=1`) and `yy` (plain, named only in the trailing comment of compressed `ij`) are packaged plain, `ij` (`COMPRESS=1// ...`) compressed; `SUB_BINS` (`Makefile.common`) lists each SUB once, in `Game.gdata` order, without the `NAME=yy` of `ij`'s trailing comment — was D-121 (a second `sub_yy`), fixed by #295; `-lower-key`: `kl`, written with lowercase keys (`name=kl ... compress=1`, which datagen accepts), is packaged compressed and is in `SUB_BINS` — was D-131 (missing), fixed by #298. Since #537 the rules read `generated/single_use_blobs`, which datagen writes, and not `Game.gdata`; `-split`: `mn`, whose line is cut with `\`, is packaged compressed. The `sub_%.bin` rule makes the same decision, with the same grep of that list (an extra `.zx0`, harmless alone) and is not run (it builds the SUB). SKIP without `z88dk-appmake` |
| T-make-02 | P2 | `section-check` (`tools/check_mmap_sections.sh`) and `lowmemcheck` (`tools/lowmemsym.pl`) fail the build on a finding, and `section-check` follows `mmap.inc`'s `include` files; D-22 fixed (#237). As built: the two rules run alone in a temporary directory (`Makefile-128`, `Makefile.common`, `mmap.inc` and `tools/` linked from the repository) on a fake `main.map`: `-include` (sections of `mmap.inc` and of its z88dk `clib_*.inc` files, such as `code_alloc_malloc`, `code_arch`) exits 0 without findings; `-section` (plus an undeclared `code_planted`) exits non-zero and names it; `-prefix` (plus `code_l_s`, a prefix of the declared `code_l_sdcc`) is a finding too (whole-name match); `-install` runs the script with `ZCCCFG` unset and `zcc` in `<prefix>/bin`, z88dk's files in `<prefix>/share/z88dk` (the `make install` layout, fake `clib_*.inc`): exit 0, no finding; `-nolib`, the same without `<prefix>/share/z88dk`, exits 1 naming the missing directory; `-lowmem` (`ALL_LOWMEM_SYMBOLS` below 0xC000) exits 0 with `OK`; `-lowmem-high` (one at 0xC012) exits non-zero, names it and says that it is 19 bytes over the limit (at 0xC000, 1). Before #237 `-include` and both failure cases failed. Added by #259 (JSP's code: T-make-08): `lowmemcheck` also runs `lowmemsym.pl -b` on the maps of the code that runs in a bank (`build/generated/codesets/codeset_*.map`, `engine/banked_code/banked_code.map`), which must hold no SP1 code (SP1's data are at 0xD1ED-0xFFFF in bank 0; doc/design/CODESET-DESIGN.md); fake maps with lines as z88dk writes them (v23854; v22110 writes the same section and module path): `-bank-runtime` (z88dk runtime copies: SDCC helper, beeper fx, `_GLOBAL_ZX_PORT_FE`) exits 0 with `OK`; `-bank-sp1-codeset` (`sp1_UpdateNow`'s symbols, section `code_temp_sp1`, in `codeset_0.map`) and `-bank-sp1-banked` (the same in `banked_code.map`) exit non-zero, naming the map, each public SP1 symbol (not the local labels) and the rule; `-bank-sp1-path` (a module under `temp/sp1/` in another section) is a finding too. Before #259 the three SP1 cases passed the build. Added by #302: `Build completed SUCCESSFULLY` is the last step of `build` (`Makefile-48`, `Makefile-128`), after the checks, no longer printed by the final TAP rule: `make -f Makefile-48 build` and `make -f Makefile-128 build` with their steps stubbed (`MYMAKE` a script that logs its goal and fails the one named in `FAIL_STEP) print the banner last, after `section-check` (`-banner48`) and after `lowmemcheck` and `section-check` (`-banner128`); a failing `section-check` (`-banner48-fail`, `-banner128-section`) or `lowmemcheck` (`-banner128-lowmem`, `section-check` not run) exits non-zero without it; `make final` prints `Building final TAP game-zx128.tap...` and no banner (`-banner-final`). Before #302 `-banner48`, `-banner128` and `-banner-final` failed (the banner came from `final`, before the checks). SKIP without `zcc` |
| T-make-03 | P2 | per-build output directories, `RAGE1_OUT_DIR` (#168, task 45; §3.2). As built: from the repository root, `make config` then `make data` of `minimal` (48K) into `<tmp>/a` and of `sub_bufs_128` (128K) into `<tmp>/b`, the two games at once: both exit 0 (`-parallel`); each directory has the copied tree, its own game's `Game.gdata` in `build/game_data` (kept by the second call, which copies the tree again), and a `features.h` with its own `BUILD_FEATURE_ZX_TARGET_*` and a `game_data.c` (`-own`); each has the marker `.rage1-out-dir`, so the second call into it was taken; an existing empty directory is taken and marked (`-empty`); refused with an error: `make clean` into a directory with a user's `mygame.tap`, `notes.log` and `Makefile` and no marker (`-nonempty`, the files untouched), the tree itself (`-self`), a symlink to the tree and `games/t168` through it (`-symlink`), `tests` (not empty, no marker; `tests/Makefile` untouched) and `engine` (copied) (`-subdir`), `games/t168` (`-inside`, nothing created), `make test-tools RAGE1_OUT_DIR=...` (`-tests`, nothing copied), `make -f Makefile-48 RAGE1_OUT_DIR=...` (`-sub`); `make all-test-builds RAGE1_OUT_DIR=...` with `ALL_TEST_GAMES=t301` (no `build-t301` rule: no zcc) writes its logs in `<dir>/build`, which the copy has as the tree does (`build/README`): the game's `No rule to make target` in `build/build-t301.log`, its `Errors` line in `build/all-test-builds.log`, and the run fails with `Some tests failed` (`-testbuilds`, #301; before it the copy had no `build/`, every log write failed with `No such file or directory`); `Makefile.game` (`make -n` in a game whose `RAGE1DIR` is this tree) passes `RAGE1_OUT_DIR=out` to RAGE1 as `<game>/out` and copies the files that `bin-files` names from there, and without it builds and copies in RAGE1 (`-game`); `make mem RAGE1_OUT_DIR=.` in that game is refused, its `Makefile` untouched (`-gamedir`); last, nothing in the repository but `.git` and `tests/results` is newer than the start of the test (`-tree`). Every make runs in its own process group with a time limit (300 s for the parallel pair, 120 s for the others): one still running at its limit is killed with its whole group and fails its check with a `TIMEOUT` line (in #168's review, a mutant without the `-inside` guard hung the test for 9.5 h in tar copying `games/` into itself; with the limit it fails in 2 min and leaves no process). Shown to fail on mutants of `Makefile`: without the marker check (`-nonempty`, `-subdir`, `-gamedir`, `-tree`), with `abspath` instead of `realpath` (`-symlink`, `-inside`, `-tree`), without the `-inside` guard (`-symlink`, `-subdir`, `-inside`, `-tree`). Whole builds are not run (zcc time); the parallel `make build` demonstration is in §3.2 |
| T-make-04 | P2 | a JSP build checks its JSP sources first (#308), and `make clean` removes what the build leaves in `external/jsp` (#311). `jsp-check` (`Makefile.common`) is the first step of `build` (`Makefile-48`, `Makefile-128`) and checks only when the backend in the game's `features.h` is JSP: in a git checkout `external/jsp` must be at the commit of its gitlink (`git ls-files -s`, the index entry that `git submodule update` checks out, against `git -C external/jsp rev-parse HEAD`), else the build stops with `** Error: external/jsp is at commit <have>, but this RAGE1 records JSP <want>: run 'git submodule update' in <tree>`; where git cannot tell (no git, a release tarball, a tree git refuses) the build only needs `external/jsp/lib/zx/jsp_frame.asm`, else `** Error: no JSP sources in external/jsp ...: run 'git submodule update --init' ...`. A `RAGE1_OUT_DIR` copy has no `.git`: `Makefile` passes `RAGE1_GIT_TREE=<the tree>`, whose gitlink is checked (so this works for games built by `Makefile.game` too, which runs RAGE1's `make build`). Before #308 a checkout whose `external/jsp` was not updated after a gitlink move linked the old JSP silently. As built: a temporary git tree (the Makefiles linked from the repository, a `Game.gdata`, a fake JSP repository with commits A and B cloned into `external/jsp`, the gitlink recording B; no zcc): `-match` (JSP at B) exits 0, silent; `-stale` (JSP at A) exits non-zero with the message naming both commits; `-sp1` (an SP1 game, JSP at A) exits 0; `-build48`, `-build128` (`make -f Makefile-48\|128 build`, JSP at A) stop at `jsp-check` with the message, nothing built; `-outdir` (`make jsp-check RAGE1_OUT_DIR=<dir>`) fails with the message at A though the copy has no `.git`, and passes at B; `-nogit` (a copy without `.git`, JSP at A) exits 0; `-missing` (that copy with an empty `external/jsp`) and `-uninit` (the git tree with an empty `external/jsp`) exit non-zero with the `--init` message. `-clean` (#311): `make clean` removes the `.o`, `.lis` and `.sym` files that the build writes next to the JSP sources in `external/jsp/lib` and `lib/zx` (the generic `%.o` rule builds them there, without header dependencies, so after a gitlink move an unchanged source kept its object built against the old headers; every `make build` starts with `make clean`, so JSP is now rebuilt each time, as the engine is), and keeps the sources. Before #308 every case failed (no `jsp-check`; `-clean` until #311); without the `RAGE1_GIT_TREE` of `Makefile` `-outdir` fails; without the step in `Makefile-48` `-build48` fails |
| T-make-05 | P2 | a ZX build fails when the main binary reaches the memory reserved above it (#386): `zx-map-check` (`Makefile-zx48`, `Makefile-zx128`), right after linking the main binary, runs `tools/check-zx-map.pl main.map <48\|128> <sp1\|jsp> engine/src/interrupts.c`. The end of the binary (the highest public `__*_tail` of `main.map`) must not be above the sprite library's data (SP1: the lowest `SP1V_*` data address; JSP: the lowest of `_jsp_rottbl`, `_jsp_btt`, `_jsp_dtt`, `_jsp_ftt`, `_jsp_bat`) nor, on 48K, above the stack (`CRT_STACK_SIZE` bytes below `REGISTER_SP`) or the IM 2 vector table (the `IV_ADDR` of `engine/src/interrupts.c` whose `ISR_ADDR` is `REGISTER_SP`): the limits of B-07. Before #386 a forced 48K build of a tracker game (with #107) reported a negative `make mem` FREE and still built. As built: fixture maps (`tests/tools/fixtures/make-05/`, the relevant lines of real `main.map`s): `minimal`, `minimal_jsp`, `default`, `default_jsp` fit (exit 0, `OK` naming the lowest limit: IV table 0xD000 / 0xE600 on 48K, SP1 data 0xD1ED / JSP data 0xE840 on 128K); `-48-sp1-over` (`default` forced to 48K) exits 1 naming the IV table and SP1 data; each limit: the end at it passes, one byte past it fails; `-stack` (a stack reaching below the IV table) is the limit; no `SP1V_*` symbols, a JSP check of an SP1 map, a `REGISTER_SP` with no `ISR_ADDR` in `interrupts.c`, and a map without section tails each exit 1. With the block of shared BTile cells of the ZX 128 (`check-zx-map.pl ... <base> <size>`): the block is the limit of the program, for SP1 and for JSP (the end at its base passes, one byte past it fails), and a block that ends one byte into the sprite library's data fails. The message names the other `SCREEN_STORE` (#530): `BTILE` in a game with cell maps, and `CELLMAP` in one without them on 48K; and lowering `SIZE` when the limit is the block. `-64k`: a program that ends past `0xFFFF` has all its bytes in the message |
| T-make-06 | P2 | the cpc-flat code origin has a lower bound (#393): `Makefile-cpc-flat` refuses an origin (`CPC_CRT_ORG_CODE`, else `memory_map.cpc-flat.crt_org_code`) below `0x0100` (`CPC_CRT_ORG_CODE_MIN`, `low_stack_top`, #461; `0x0040` before), the top of the stack at `0x0040-0x00FF` (#459), above the Z80 RST vectors and the jump `init_interrupts()` writes at `0x0038`, or one that is not a number, before any step. As built: `make -n -f Makefile-cpc-flat section-check-cpc` in a temporary directory (`Makefile-cpc-flat`, `Makefile.common`, `etc/` and `external/` linked from the repository, and the `features.h` of a `CPC_MODE 1_MONO` JSP game; no zcc): `-low` (`0x0000`, `0x003F`, `0x00FF`: exits non-zero, the message names the origin, `0x0100` and the stack, no step runs), `-bad` (`foo`: the same), `-ok` (`0x0100`, `0x1200`: exits 0, `check-cpc-flat-map.sh` runs with it), `-default` (no `CPC_CRT_ORG_CODE`: `0x0100`, #456; `0x0200` before), `-stack` (with the `features.h` of a `CPC_MODE 2`, `1_MONO`, `1_IMASK` or `0` game `REGISTER_SP` is `0x0100` and the guard word's address, `CPC_STACK_GUARD_ADDRESS`, `0x003E`: the stack below the program in every mode, #459; from #456 to #459 only in mode 2, and in `1_MONO` and `0` `REGISTER_SP` was JSP's tables' start, `0xB0B3` and `0xB8CD`, with no guard word), `-gfx` (a game without `GFX_BACKEND`: the build's `BUILD_GFX_BACKEND` is `jsp`, the default of every CPC game, #403, #405, whatever `features.h` says; from #403 to #405 it was the backend datagen gave in `features.h`, `sp1` for a game without screens), `-store` (`tools/check-cpc-flat-map.sh` on a map one byte over `load_limit`, or over JSP's tables: the message says it and names the other `SCREEN_STORE`, #530). Before #393 `0x0000` built and hung on the 464 |
| T-make-07 | P2 | `Makefile.game` copies back the outputs of the build (#390, #532): the files of its `BIN_TARGET`s, or of the platform's default, by their names (`game-<platform>[-<subformat>].<ext>`), as `bin-files` (`Makefile.common`) says. As built: a fake RAGE1 (`Makefile.game`, `Makefile.common` and `etc/` linked from the repository, a `Makefile` whose `build` writes the files of all the platforms, each holding its name and the `PLATFORM` it was given; no zcc) and games with the two-line `Makefile`: `-default` (a game of each platform: its TAP, the `.cdt` on `cpc464`, the `.dsk` on `cpc6128`, and nothing else, no `game.cpc` either), `-nocdt` (no `.cdt` made: fails, `2cdt` is required, #443), `-override` (a `zx48` game with a `cpc464/game_data` overlay, `make build PLATFORM=cpc464`: the CPC file, made by a build given `cpc464`), `-outdir` (`RAGE1_OUT_DIR=out`: copied from `<game>/out`), `-debug` (`make build-debug`), `-targets` (on each platform, only the files of the `BIN_TARGET`s). Before #390 every CPC case failed (`cp game.tap` of a build that made none); `-log`: `build.log` has the errors too, and a build that fails is an error in the game (#541) |
| T-make-08 | P2 | a CODESET or the banked code of a ZX 128K game cannot use JSP, whose code and data above 0xC000 are in bank 0 (`doc/design/CODESET-DESIGN.md`). As built: the rules of `Makefile-zx128` run alone in a temporary directory (Makefiles, `etc/`, `tools/` and `external/` linked from the repository): `-call` (a CODESET that calls `jsp_redraw()` does not link, `undefined symbol: _jsp_redraw`; without the call it builds), `-clean` (`lowmemcheck` passes on maps without JSP, one of a game function with `jsp_` inside its name among them), `-codeset` and `-banked` (JSP code in `codeset_0.map`, or in `banked_code.map`: `lowmemcheck` exits non-zero, naming the map, the symbol and the rule). Seen to fail with JSP linked in the CODESETs and with a `lowmemsym.pl -b` that knows only SP1. `-call` SKIP without `zcc` |
| T-make-09 | P2 | JSP's C variables are at the end of a ZX 128K program, not below 0xC000 with the engine's (`doc/design/MEMORY-MAP.md`). As built: a JSP source and an engine one compiled by the Makefiles' own rules: `-128` (`Makefile-zx128`: `bss_user` and `bss_compiler`), `-48` (`Makefile-zx48`: both in `bss_compiler`), `-last` (`bss_user` is the last section of `mmap-zx.inc` with contents). Seen to fail without the `--bssseg` line of `Makefile-zx128`. `-128` and `-48` SKIP without `zcc` |
| T-make-10 | P2 | a program has only the optional engine functions it calls (#527): the sources of `ENGINE_LIB_CSRC` (`Makefile.common`) and JSP's are linked from a library, `$(RAGE1_LIB)`. As built: `-lists` (with the Makefile of each platform: the sources of `ENGINE_LIB_CSRC` exist, none is in `CSRC`, JSP is in the library only, and on the ZX no `engine/src/*.c` is left out of both), `-a16` (the trampoline of `animation_sequence_tick()` is an object in a game with animated BTiles, in the library without them), `-link-<platform>` (the Makefiles' own rules link a program that calls one of those functions, from fake sources of one function each: `main.map` has that one and no other). Seen to fail with the objects given to the linker instead of the library. `-link` SKIPs without `zcc` |
| T-make-11 | P2 | the run goals load the file of the last build (#532). As built: `Makefile.common` in a directory with what a build leaves (`features.h`, `bin_targets`, the files), and emulators that print their command line: `-run` (`make run`, `run-jnext` and `run-fuse` start the first of the `BIN_TARGET`s that the emulator loads, with its machine: 48k or 128k for the TAP, a Next for the `nex`, a +3 for the discs, a CPC 464 without disc ROM for its tape, `\|TAPE` on the 6128; `make run BIN_TARGETS=nex` starts that one), `-none` (a target that the emulator does not load, no build, or no file: a message, and no emulator) |
| T-make-12 | P2 | a build takes the settings from all the `.gdata` files, whatever their names, patches and lines cut with `\` included (#537). As built: `make config`, the datagen goal and the goals that need no compiler, for `zx48`, `zx128` and `cpc6128`, on the game of the datagen tests with `Settings.gdata` in place of `Game.gdata`, and a patch with another `LOADING_SCREEN` and a second SUB: `-name` (no complaint about a missing file), `-screen` (ZX: the screen of the patch is on the tape and in the loader; none without a line), `-subs` (the SUBs of both files are compiled, compressed if they say so, and in the loader, in order), `-platform` (`tools/detect-platform.sh` and the Makefile: `PLATFORM` or `ZX_TARGET` with a comment after it, cut with `\`, in the second file; `PLATFORM=` of the command line), `-backend` (#541: the `GFX_BACKEND` or `SPRITE_ENGINE` and the `SCREEN_STORE` of the Makefiles are those of datagen, also from a patch, and in a cut line; the defaults of the ZX and of the CPC). SKIP without `z88dk-zx0` |
| T-make-13 | P2 | `make` with no goal, `make help`, the order of the `.gdata` files and `make debug` (#541). As built: a temporary RAGE1 (its files linked from the repository) and a game, with stubs for `zcc` and FUSE: `-nogoal` (`make` in RAGE1 is `make help`; with any Makefile that includes `Makefile.common` it compiles nothing; in a game, its directories and goals), `-help` (the goals that a user looks for), `-order` (datagen gets the files of each directory in the order of the codes of their characters, and the link the `.c` and `.asm` sources, with `C` and the locales `en_US` and `es_ES` of the machine; only `C` where there are none), `-debug` (the commands of the script with the addresses of `main.map`; an unknown symbol stops it and FUSE does not start; RAGE1's script in a program without the 128K functions; `RAGE1_OUT_DIR`), `-gamedebug` (the game's `debug_script.cfg`, or RAGE1's) |
| T-r1sym-01 | P3 | `r1sym.pl` (#541): `{symbol}` with and without an offset, decimal or hex; comments; a symbol that is not public in the map is an error that names it, its line and the map; a wrong offset, and no map |
| T-mem-01 | P2 | `make mem` on the CPC 6128 (#424): the `mem` rule (`Makefile.common`) runs `tools/mem-summary-cpc6128.sh` for `BUILD_FEATURE_PLATFORM_CPC_BANKED`, and the script reports map S from `main.map`, `memory_map.cpc-banked` / `banking.cpc-banked` and the files the build leaves (`bank_bins.cfg`, `bank_<n>.bin`, the datasets, codesets and banked code). As built: the script runs in a temporary build tree (its own config, a `main.map` with the symbols it reads, files of known sizes; no build): `-prog` (the program rows `__head` .. `__BSS_END_tail`, `free` up to `0xFFFF`), `-low` (the stack, 256 bytes, just below JSP's tables at `_jsp_btt`: rows in address order with the gaps as `free`, the largest dataset and the largest allowed, up to the stack), `-low415` (the layout of #415: the stack, 192 bytes, at `0x0040-0x00FF`, the largest allowed up to JSP's tables), `-shared` (#516: the block of shared BTile cells between the stack and a buffer at `0x0900`), `-shared-zx` (the block of the ZX 128, in the reports of JSP and SP1: its row, counted in TOTAL; none without a block), `-cellmaps` (#530: the low memory of the cell maps, up to which the largest dataset is allowed, and their bytes in a bank; also in the reports of the ZX 128, with JSP and SP1), `-banks` (the banked code in bank 4, the codeset and datasets of `bank_bins.cfg`, USED the size of `bank_<n>.bin`, an empty bank all free), `-nosym` (no `REGISTER_SP`: exits non-zero, naming it), `-rule` (`make -f Makefile.common mem` with stub scripts: cpc6128, cpc464 and ZX `features.h` pick their script). Before #424 `make mem` failed on the CPC 6128 (`mem-summary-jsp-.sh`) |
| T-mem-02 | P2 | only SP1 games have a heap on the ZX. As built: the same game through datagen with SP1 and with JSP, 48K and 128K, and `engine/src/memory.c` linked with the result: `-datagen` (JSP: `BUILD_MAX_HEAP_SPRITE_USAGE` 0 and `BUILD_MAX_DATASET_SIZE` up to the IV table), `-engine` (JSP: neither `_malloc_heap` nor the 48K's array nor z88dk's heap code; SP1: they are there), `-malloc` (a game that calls `malloc()` links with SP1; with JSP it does not, `undefined symbol: __malloc_heap`), `-report` (`tools/mem-summary-jsp-128.sh`: the dataset buffer up to the IV table, no heap row). Seen to fail with datagen, and with the engine, keeping the heap in JSP games. `-engine` and `-malloc` SKIP without `zcc` |
| T-bfgen-01 | P2 | `generate_banked_function_defs.pl`: table and IDs for `etc/rage1-config.yml`; an unsupported signature in a fixture YAML is rejected at generation time — was XFAIL D-35, fixed (#250), passes (the script takes no arguments and reads its config from a fixed path, so the test runs it in a temporary copy of the tree). As built: three feature sets (none, all build dependencies, `TRACKER` only); externs, table order, IDs, `BANKED_FUNCTION_MAX_ID` and call macros; supported signatures are those with a trampoline in `memory.h`; fixture `tests/tools/fixtures/bfgen/unsupported-signature.yml` (`a16_a16_r8`), accepted with each `memory.h` signature (`a16`, `a16_a8_r8`) with nothing on stderr; rejected (exit non-zero, a message naming the function and the signature, no table or header written) as it is and with `a8`, `a16_r8`, `a16_a8`, `r8`, `A16`, and also when the function has a `build_dependency` not in `features.h` |

### 5.4 mapgen, btilegen, png2scr, tapdump

| ID | Pri | Test |
|---|---|---|
| T-mapgen-01 | P1 | golden: `games/mapgen` inputs → outputs equal the checked-in `.gdata` and check-map PNG. As built: `btilegen.pl` + `mapgen.pl` run with the `build-mapgen` command lines in a temporary `game_data` holding only the inputs (demo map + tileset); the set of written files and their bytes must equal the checked-in ones (the other two check maps in `games/mapgen/game_data/check/` are not what the current mapgen writes for their maps, with or without `--auto-hotzones`, and are not compared). The golden is validated with GD and the documented formats only: each screen rebuilt from its BTILE placements equals the map, the rest is black or the hotzone colour; BTILE definitions match the `.tiledef`; MAPDEF metadata; hotzone pairs across borders with warp rules putting the hero just outside the linked hotzone; the check map recomputed from the gdata. Auto hotzones lie only over holes: 12 border hotzones, one on each side of the 6 holes of the 7 shared borders (the 2 demo borders walled end to end get none since D-51 was fixed (#192), which removed 4 of the former 14); that they cover only background is asserted in T-mapgen-02. Deviation from §3.3: `UPDATE_REFS=1` does not apply; the golden is `games/mapgen/game_data` itself, regenerated in place by `make build-mapgen` (also run by `make all-test-builds`), then reviewed and committed |
| T-mapgen-02 | P2 | option handling and errors (missing tileset, map size not a multiple of the screen size, unknown tile). As built: a small tileset cut from `test-tiles.png` and maps drawn with GD; usage and range errors, `.tiledef` or PNG missing, map size errors, MAPDEF screen outside the map; `--game-area-top/left`, `--generate-check-map`, drawn hotzone split across a border with warp rules, `--hotzone-color`, `--auto-hotzone-width`; an unknown cell is an error naming its cell and pixel position (non-zero exit), a cell half covered by a drawn hotzone is accepted (was XFAIL D-50, fixed (#191), passes); `--auto-hotzones` puts hotzones only over holes: none on a fully walled border, one each side over the gap only on a border with one gap (with its warp rules), none when `--auto-hotzone-bgcolor` is not the gap's colour (was XFAIL D-51, fixed (#192), passes); `KEY=VALUE` values containing `=` are kept whole (D-111, fixed by #272): a MAPDEF `title=a=b` gives `TITLE "a=b"`, and a `GAME_CONFIG` `CRUMB_TYPE NAME=a=b` matches a crumb BTILE of tiledef `type=a=b`; input that was misread or ignored (#540): MAPDEF lines with leading blanks, blank ones, row or column not an integer, two screens with one name; the colour options in lower case and not a ZX colour; no map PNG; a drawn hotzone smaller than 4x4 pixels is an error; the hotzone colour in BTILE graphics is not; the messages about the MAPDEF and `Game.gdata`; a `CRUMB_TYPE` in another file of the configuration or in a patch, in a cut line, is found, and no configuration at all is a warning (#541); hotzones (#544): one that touches BTILE graphics of its colour keeps its size as drawn, one drawn on a screen without BTILEs is left out with a warning (an automatic one without it); one warning for a BTILE with a cell filled with the hotzone colour, none for one with only some pixels of it; a MAPDEF value without `=` is an error; the check map has the border of every screen, also with more screens than cells in a screen; automatic hotzones and obstacles (#550), on maps of two screens of 16x12 cells: an open border, a wall with black lines at one side (no door), a decorated floor, items and crumbs in the hole, a passage at a corner; a wall at one side only, where the rule fires for the positions of the hero that fit in the hole and no other; holes of 2 and 3 cells there, the first with a warning; an obstacle or harmful BTILE where the hero would land (a shorter hotzone, or none with a warning); `--auto-hotzone-width` below 5 or too large for the screen; drawn hotzones with less than 5 pixels at a side, or that send the hero to an obstacle (warnings) |
| T-mapgen-03 | P2 | screens larger than the ZX's 32x24 (#546): maps of 2x2 screens of 40x25, 38x23 (game area at 1,1) and 80x25 cells, drawn with GD, with a hole in each border and a wall, an item, a crumb and a drawn hotzone beyond column 32: the BTILEs (with `--coalesce-tiny-btiles`) cover the cells drawn, the positions of the item and the crumb, the hotzones (`--auto-hotzones` and drawn), the warp rules in the four directions (`DEST_HERO_X` over 255), the check map, the same output from the tileset cache; datagen makes the C data of each map for `cpc464` (`CPC_MODE 1_MONO` and `2`) with those positions, and refuses its `GAME_AREA` for `zx48`; the last position of the game area, 24,79, is accepted. The ranges themselves are in T-mapgen-02 |
| T-mapgen-04 | P2 | maps in the colours of the CPC (#551): `mapgen.pl --cpc-colors`, with a tileset drawn with GD that has all the 27 colours, and tiles that are the same one in ZX colours. The map drawn again from the files written (each BTILE placed, with the piece of the tileset of its `CPC_PNG_DATA`) equals the map, and each tile keeps its type; a rotated or mirrored graphic is an error that names its cell, until the tileset of `tileset-rotate.sh` or `tileset-mirror.sh` is given, also if it has only the hotzone colour and black; a colour that is not exact (one warning); the colour options; `--coalesce-tiny-btiles` (error), `--auto-tileset-btiles`, `--auto-hotzones`; a tileset cache made with the option is not used without it, nor the other way round; datagen builds the game in `CPC_MODE` 0 and 1, and the bytes of the BTILEs have the colours of the pixels |
| T-itemgen-01 | P2 | `itemgen.pl` (#540): the patches, hotzone and rule of an item with and without destination, equal to the ones written by hand; comments, blank lines, leading and trailing blanks; missing fields and values that are not integers stop it with the line number |
| T-btilegen-01 | P2 | golden on `test-tiles.png`. As built: the golden is the checked-in `games/mapgen/game_data/btiles/autobtiles.gdata` (written by `build-mapgen`); each block is checked against the `.tiledef` parsed by the test (cells × 8, region inside the PNG); two PNG arguments, usage and missing `.tiledef` errors; `--cpc-colors` gives the same BTILEs with `CPC_PNG_DATA` (#551). Deviation from §3.3: `UPDATE_REFS=1` does not apply; `make build-mapgen` rewrites the golden in place, then it is reviewed and committed |
| T-png2scr-01 | P2 | output is 6912 bytes with correct pixel/attribute layout for a synthetic image. As built: a sparse image whose whole SCR is computed by hand from the screen address arithmetic, and a dense 768-cell image whose SCR is rendered back pixel by pixel and compared with the image (cells with black have PAPER black); run with hash seeds 0 and 1: every cell, the 8 tie cells included, renders right and the outputs are equal (tie cells were XFAIL D-40; fixed by #181); size and missing-file errors |
| T-png2cpcscr-01 | P2 | `tools/png2cpcscr.pl` (`lib/RAGE/CpcLoadingScreen.pm`, what datagen does for a CPC `LOADING_SCREEN PNG=...`, #381) writes a CPC mode 1 screen of 16384 bytes and the inks of its pens (`tests/tools/T-png2cpcscr-01.t`): `-render` an image of 4 CPC colours of unequal counts, pixels at the corners of the character rows and bytes, rendered back through the inks file from the screen address arithmetic (`(y % 8) * 0x800 + int(y / 8) * 80 + int(x / 4)`, pen bit 0 at bit `7 - x % 4`, bit 1 at `3 - x % 4`) equals the image, the 48-byte gaps are 0, pens by use; `-ties` equal counts in firmware colour order; `-fewer` unused pens get pen 0's colour; `-nearest` an off-level colour reads as the nearest CPC colour; `-transparent` (#548) transparent pixels read as black (RGBA, palette, RGB with a transparent colour); `-colours` 5 colours fail, named; `-size` a 256x192 image fails. With a mode argument (`LOADING_SCREEN CPC_MODE=...`, #442), the inks file starting with `defc LS_MODE = <mode>`: `-render` also in mode 1 given, the same screen and inks; `-mode0` a 160x200 image of 16 colours renders back pixel for pixel through 16 inks (`int(x / 2)`, pen bits 0-3 at bits 7, 3, 5, 1 less `x % 2`), 17 colours or 320x200 fail; `-mode2` a 640x200 image of 2 colours through 2 inks (`int(x / 8)`, bit `7 - x % 8`), 3 colours or 320x200 fail; `-badmode` mode 3 fails |
| T-tileset-01 | P3 | `tools/tileset-mirror.sh` and `tools/tileset-rotate.sh` (#548; `tests/tools/T-tileset-01.t`): a picture in solid RGB, RGBA, palette with alpha, and palette and RGB with a transparent colour; each pixel of the output has the colour and the alpha of the one it comes from, or is transparent as it was. On a tileset of 5x3 cells with a `.tiledef` (#549), each tile is where the new `.tiledef` says, mirrored or turned the way the option says |
| T-tapdump-01 | P3 | parses a checked-in fixture TAP correctly (B-11 depends on it) |
| T-dsk-01 | P1 | `tools/dsk-interleave.pl` (`tests/tools/T-dsk-01.t`): in a disc image written by the test, the sectors of every track are 1 6 2 7 3 8 4 9 5, two places later than in the track before it, each with its own header and data, the disc header as it was, and a second run changes nothing; in a disc made by `z88dk-appmake` as the build does (SKIP without it) the files, read by sector number through the directory, are the same bytes as before, one of them with two directory entries, and the directory has their entries and nothing else, though `z88dk-appmake` adds an empty one after a file of 16 blocks; another file, and an image cut at the end, are refused and left as they were; both CPC Makefiles run it after each command that makes a disc, and remove the disc if it fails |
| T-cpcsync-01 | P2 | `tests/lib/cpcsync.pl`, tier C's `SYNC` (§7a), on snapshots taken inside the CPC interrupt routine (#526; `tests/tools/T-cpcsync-01.t`). The test runs an interrupt with a small Z80 interpreter, on the code of a `cpc6128` build (the ISR, `rage1_50hz_tick()`, `do_timer_tick()`; the periodic tasks only return), and gives `cpcsync.pl` a snapshot before each instruction; run on, each must return to the interrupted program with its registers, the interrupts on, and the clock, the divide-by-six counter and `isr_busy` at zero. `-count` an interrupt that only counts, `-tick` a 50 Hz one, `-tick-hour` one that moves the clock to the next hour, `-count-in-body` and `-tick-in-body` one at each instruction of the 50 Hz body of another. Refused: `-not-run` a clock at zero, `-other-isr` a routine with other code |

### 5.5 Coverage checker

| ID | Pri | Test |
|---|---|---|
| T-cov-01 | P1 | mechanical coverage: (a) the union of `features.h` over all tier U program variants contains every `BUILD_FEATURE_*` referenced in `engine/` (allow-list: `GFX_BACKEND_ALT`, never emitted by datagen; until #426 also `@ALLOW_CPC`, the CPC features no CPC build of tier B made: the AY audio backends and the 6128 platform features, which `default_jsp@cpc6128` and the other cpc6128 builds of `CPC_GAMES` now make; since #348 the union also takes the `features.h` of tier B's CPC builds, `CPC_GAMES` read from `tests/build/run.sh`, each staged as `make config PLATFORM=<platform>` does and datagen run with `-p <platform>`; since #438 "tier U" in (a), (b) and (c) includes the CPC programs of §6a, `tests/cpcunits/*/`, staged for their `VARIANTS` targets and datagen run with `-p cpc464`, so a CPC-only flow action such as `CPC_SET_INK` is covered there, by UC-core-05); (b) **keywords** are extracted from `datagen.pl`'s line regexes (`^KEYWORD`, including alternations such as `^(GAME_AREA\|LIVES_AREA\|...)`) and must all be listed in `tests/coverage/keywords.txt` with an owning test ID; **options** cannot be told apart from internal hash keys in the code (they are parsed generically), so the option list in `keywords.txt` is authoritative and maintained by hand from `doc/design/DATAGEN.md` and the games; every keyword and option entry must appear in a tier U `.gdata` or a tier T fixture; (c) every flow CHECK/ACTION appears in some tier U `.gdata`. Entries in `keywords.txt` are keyed by (block, keyword), since `NAME`, `SCREEN`, `COLOR`... occur in several blocks. Part (a) does not need tier U builds: T-cov-01 runs `stage.sh` and `make config data` (datagen only) for every variant × target itself. Prints the uncovered items. As built (#144, report-only until task 38): `tests/tools/T-cov-01.t`; it fails only on its own errors (a `datagen.pl` line regex with no extractable keyword, a `keywords.txt` line that is not `<block> <keyword> <option\|-> <owner>`, a duplicate, an option entry without its keyword entry, an owner that is not `UNOWNED`, an existing `tests/tools/<owner>.t` or a case listed in a tier U `test.conf`, a staging or datagen failure). (a) stages every program × VARIANTS pair (the full matrix) with `stage.sh` into a temporary directory and runs datagen there with the file order and `-t` of `make data`, instead of `make config data` in the shared `build/` (about 0.1 s per pair; the whole test takes under 1 s with one program); `engine/` references are read from `*.c`, `*.h`, `*.asm`, `*.inc`. (b) the block is datagen's parser state (`NONE`, `BTILE`, `SPRITE`, `SCREEN`, `HERO`, `GAME_CONFIG`, `RULE`); options are keyed (block, keyword, option); entries with no owner yet are marked `UNOWNED` and listed. Option names cannot be extracted, so only keywords are checked for being missing from `keywords.txt` (and keyword entries datagen no longer has are listed). "Appears" means: in a staged tier U `.gdata`, in a `.gdata` under `tests/tools/fixtures/` (both parsed block-aware), or, since the T-datagen tests write most gdata inline (some built from tables), the owning `tests/tools/<owner>.t` holds the keyword and the option as words. (c) names come from `RULE_CHECK_*` / `RULE_ACTION_*` in `engine/include/rage1/flow.h`. As built (task 38, #161): enforcing: every uncovered item of (a), (b) and (c) fails the test (one check per list: features, keywords missing from `keywords.txt`, keyword entries datagen no longer has, `UNOWNED` entries, entries that appear nowhere, flow names). Allow-list: owner `ALLOWED`, which needs a `# <reason>` on the same line, for what datagen stores and no code reads; such entries need not appear anywhere (there is none since #535: `GAME_CONFIG HERO`, `CRUMB_TYPE FILE` and `SPRITE ATTR` are errors). The owner rule no longer reads the owner's `.t` text (a mention in a comment, or a keyword in another block, made a wrong owner look right): the owning tier T test runs with `T_COV_CAPTURE` set, `tests/tools/lib/DatagenTest.pm` copies every `.gdata` it feeds datagen there, and the copies are parsed block-aware like the fixtures (an owner that does not run datagen through `DatagenTest.pm` captures nothing, so its entries fail). Keyword extraction also reads `$line =~ m/.../`, `m{...}`, `m!...!`, and every other `^KEYWORD` anchor in `datagen.pl` (outside comment lines) must be one of those or a match on `$check`/`$action` (flow names, part (c)): a keyword matched in a helper sub, on another variable or outside a parser state fails the test with its line (keywords read without any `^KEYWORD` regex, e.g. through `index` or a hash, would still be missed). Gaps found and closed: `BTILE PNG_DATA PNG_HMIRROR/PNG_VMIRROR/PNG_ROTATE`, `SPRITE PNG_DATA/PNG_MASK HMIRROR/VMIRROR` and `SCREEN HARMFUL/OBSTACLE SEQUENCE/SEQUENCE_DELAY/ANIMATION_DELAY` (T-datagen-07 `-png`, `-anim`), `SCREEN DECORATION ACTIVE/CAN_CHANGE_STATE` (U-btile-04, already used there); (a) and (c) had none. Shown to fail on mutated copies: a new keyword regex, the `m/.../` and `m{...}` forms, a helper sub, an owner set to `UNOWNED`, a removed entry, a wrong owner, an owner whose only mention is a comment, `ALLOWED` without a reason. Takes about 9 s. |

### 5.6 Harness self-tests

The test infrastructure is itself tested, so that a wrong guard range or
an accounting bug cannot turn failures into passes (the failure class of
D-21). Fixture-driven, no emulator:

| ID | Pri | Test |
|---|---|---|
| T-lib-01 | P1 | accounting: fake `run.log` / `magic.out` / build-check output plus a `test.conf` → the expected per-case verdicts: PASS, FAIL, XFAIL, XPASS, MISSING, duplicate case, unlisted case, the exit-3 XFAIL exception and its limits (exit 1, signal, `SCRIPT ERROR`), MUTATE rejection and the SRAND exception, log fail-safes; exit 3 with every case passed → run FAIL; exit 3 with only build-check XFAILs failed → run FAIL; a case that reports FAIL and then hits a guard → run FAIL even when XFAIL-listed if the variant has other runtime cases (every XFAIL case reported, task 7), XFAIL when another XFAIL case is unreported or when the case is alone in its variant; exit 3 with one unreported XFAIL case and one unreported non-XFAIL case → run FAIL; a capture pending at exit 3 → its `.scr` FAIL; an in-guest `XFAIL #<issue>` → XFAIL, unlisted or listed (counted once), and without the key → ERROR (task 41). Grows with tasks 2, 5, 7 and 8 |
| T-lib-02 | P1 | `scrcmp.pl`: identical, mismatching inside and outside a mask, SP1 footprint from `.pos`, union of reference and current positions, animated-btile cells, capture without `.pos` (unmasked), missing capture, capture without reference, case with neither; also (task 5) the JSP footprint, several captures, the reference lookup, malformed inputs, real paused captures of `default` and `default_jsp` (`tests/tools/T-lib-02.t`, fixtures in `tests/tools/fixtures/lib-02/`), and `tl_pos_extract`. Sprite-slot pairing (#306, §3.8): same slots drawn (pass), a sprite drawn in the reference only (masked, fails), in the capture only, a NULL slot in the capture or in the reference, NULL on both sides (pass), different slot counts (fail, reported with the differing cells), a JSP capture against an SP1 reference, a JSP sprite not active, `.pos` on one side only (not paired), `SPR NULL` before `ENGINE`, several captures; the real `default` / `default_jsp` captures now fail the pairing on the two bullets that ended between them (a capture against itself passes); `tl_pos_extract` keeps `SPR NULL` lines |
| T-lib-03 | P1 | `jdspp.pl` on fixture maps (`tests/tools/T-lib-03.t`; trimmed real map/listing files of `minimal`, `minimal_jsp`, `default`, `default_jsp` in `tests/tools/fixtures/lib-03/`): page numbers (2N, 2N+1, P+1 above 0x2000), function address ranges (up to the next `code_compiler` function symbol, skipping `l_` and inline asm labels; the last one up to `__code_compiler_tail`), the ISR `RETI` offset from the listing, the offsets `var`s, `@@banked:`/`@@codeset:` on 48K and 128K, `@@opt:` dropping rules and their `enable`/`disable`, `#include` expansion and failure modes; standard guard rules and ranges per target (`--guards u|i`, SMC holes, 128K page split, failure modes; task 5); aliased `on execute` hooks and `; alias-ok:` (synthetic map, #492) |
| T-lib-04 | P2 | `audiocmp.pl`: anchors, tick delimiting by ISR entries, beeper interval dropping. As built (`tests/tools/T-lib-04.t`, synthetic CSV and log fixtures written by the test, 46 tests): log parsing (fields, 64-bit cycles, malformed lines rejected), CSV columns found by name in any order (dropped and non-beeper/AY rows ignored, a missing column rejected), AY sections and ticks (a frame boundary inside a tick, chip prefix, a section ending at the next `BEGIN`), AY state at a point, tick comparison (equal, a write missing, run or reference too short), beeper edges (MIC and border rows ignored, rows outside the section excluded, an interrupt on an edge), the interval tolerance at its limit and just past it, the ±10 % edge count at 10 % and 11 %, reference write/read round trips and their rejections (interrupt inside a beeper reference, duplicate tag, unknown kind), and the CLI. Each check has a negative case |
| T-lib-05 | P1 | `buildcheck.pl` on hand-made build trees (`tests/tools/buildcheck.t`): each check passes on a consistent 48K/128K, SP1/JSP tree and fails on a doctored one (oversize binary, misplaced section, end above a fixed structure, dataset overlapping the heap, test code crossing 0xC000, unlisted warning, missing inputs; B-09 config and stack, B-10 loader slot, B-11 TAP blocks against the loader, B-17 banked definitions; a cpc-flat tree gets B-02, B-20, B-23 and B-24 only, and B-23 fails on a program not at `crt_org_code`, reaching into JSP's tables, a loaded image past `load_limit` (#457: a bss past it, up to JSP's tables, passes), a stack top above the program or less than 192 bytes above `0x0040` (#461), no `REGISTER_SP` or no `main.map`, #348, #369; a JSP tree missing `REGISTER_SP` and the tables fails B-20 and B-23, one missing a table fails B-23, #377; a tree without JSP fails B-20 and B-23, #405, it passed from #374 to #405; a cpc-banked tree, #426, also gets B-02, B-20, B-23 and B-24 only, and B-23 fails on a program not at `crt_org_code`, a symbol or a JSP table in the bank window, or no `main.map`, B-20 on its `code`, `databuf` or `jspdata` row elsewhere, no `databuf` row or the CPC 464 report; B-24, #483, on every tree: a function that calls a `deix`/`bcix` helper or reads `(ix+n)` with no frame setup fails, one set by `___sdcc_enter_ix` or `pop ix` passes, IY used before `ld iy` fails, no listing fails, `build/_tests/` is not read, `-i` reads another tree) |
| T-lib-06 | P3 | the tier P reports on synthetic inputs (`tests/tools/T-lib-06.t`, task 44): `profile.pl` subtracts the base run per key (a ROM/RAM shared key), sends each key to the map of its bank (home, banked code, codeset), keeps ROM and unlabelled time apart, fails on a base run with more time than the run; `coverage.pl` reports covered and uncovered engine functions, ignores non-engine functions, tells bank 4 from bank 0 at the same address, drops the loader/SUB blocks (a function executed only there is uncovered, so marked), counts tier U and I runs only (perf/ and build/ runs ignored, a run without coverage counted apart) and fails with no run; `check.pl` (#265) FAILs a P-01 figure over the threshold on a build of the budgets' toolchain or of an unnamed one, reports it SKIP on a build of another toolchain, and fails on budgets without a `toolchain` line, and FAILs P-06 on any allocation in a game without a heap. Each check reacts to a mutated copy of its script |
| T-bincmp-01 | P3 | `tools/binary-compare/binary-compare.sh`'s reference-build cache, `BC_REF_CACHE=<dir>` (#384; `tests/tools/T-bincmp-01.t`): the script runs in a temporary git tree with a fake `Makefile` and a stub `zcc` (its banner on stderr, as z88dk's, exit 1) that logs each `build-<game>` (reference or tree) and fails a game that has a `fail` file; the reference commit has `same`, `chg` (other data in the tree) and `bad` (fails at the reference). `-nocache`: without the variable every game is built twice; `-fill`: with an empty cache the stdout, `cmp-*.txt` and `out/ref/` equal the uncached run's, `<dir>/<toolchain>/<sha>/` then holds `same` and `chg` (the whole `out/ref/<game>/`) and neither `bad` nor a temporary directory; `-hit`: a second run with the same reference builds only `bad` at the reference, reports the two hits on stderr, and its stdout, `cmp-*.txt` and `out/ref/` equal the uncached run's; `-toolchain`: the `<toolchain>` level is a hash of the resolved path of `zcc` and its banner line: a changed banner at the same path misses (a new level), the same `zcc` through a symlink elsewhere hits, a copy at another path misses; `-platform` (#389): without game arguments the games declaring no PLATFORM or `PLATFORM zx48` are compared and `mode1` (`PLATFORM CPC464`, no cpc name pattern) is skipped, the rule of the Makefile's test-game lists (#375); `-race`: an entry stored by another run during this run's build (the fake make writes it) is kept, this run's temporary removed. Shown to fail on the script before #384 (`-fill`, `-hit`), with a failed build stored (`-fill`, `-hit`) with an entry overwritten instead of renamed (`-fill`, `-race`), without the toolchain level (`-fill`, `-hit`, `-toolchain`), keyed on the unresolved `zcc` path (`-toolchain`) and without the banner (`-fill`, `-hit`, `-toolchain`); `-platform` fails on the name-pattern selection before #389 |
| T-ci-01 | P2 | the nightly tier C shards (#445; `tests/tools/T-ci-01.t`): `test-full.yaml`'s `cpc` job is a matrix with `fail-fast: false`, its make step is `make test-cpc ${{ matrix.vars }}` and its results artifact is named after `matrix.shard`; for each matrix entry, `tests/cpc/run.sh` with the entry's `vars` and `CPC_LIST=1` lists its scenarios, and every scenario of `tests/cpc/` (a directory with a `test.conf`) is in exactly one list, with no other name in any. A new scenario that no shard selects (a new platform, say) fails it. The `build` and `soak` jobs too: `fail-fast: false`, every tier that builds is in a shard of `build`, tier B with both `PART`s, tier U with `FULL=1`, and all of `SHARD=1/n` to `n/n` once each in each `PART` of tier B, in tier U and in the soak |
| T-bincmp-02 | P3 | `tools/binary-compare/binary-compare.sh` compares the CPC outputs (#410, #428; `tests/tools/T-bincmp-02.t`): in a temporary git tree with a fake `Makefile` that copies each game's files to `build/`, every fake CPC game builds the files of a real CPC build by their real names: the cpc6128 (map S) boot file `GAME` and bank file `GAME.B4` (#408), the cpc464 disc files of a game with SUBs, `generated/cpcdisc/MAIN` and `generated/cpcdisc/SUB1.BIN` (uppercase `.BIN`: `compare.sh` matches `.bin` in any case), and a disc, a `.cpc` and a tape; in the tree one of them changes per game. `-same`: nothing changed, `IDENTICAL`; `-differs`: each of the seven changed alone reads `DIFFERS` with that file, its `cmp-<game>.txt` a `DIFF` line and the other six `SAME`; `-onlytree`: a `GAME.B5` only in the tree reads `DIFFERS` (`ONLY-TREE`); `-zx`: a ZX game's `main.bin` and TAP compared as before (a changed `.tap` `DIFFERS`, `.bin` `SAME`). Shown to fail on `compare.sh` before #410 (lowercase `.bin` and `.tap` only: `-differs`, `-onlytree`) and before #428 (no `GAME`, `MAIN`, `GAME.B<n>`: `-differs`, `-onlytree`) |

Besides these, task 5 shows each standard guard firing once (a throwaway
deliberate code write, IV-table write, jump to 0 and panic) before the
guards are relied on.

---

## 6. Tier U — subsystem test programs

### 6.1 Programs, variants and targets

| Program | Covers | Variants @ targets (full matrix) | Per push |
|---|---|---|---|
| `collision` | `collision_check`, hero/enemy, bullet/enemy | base @ 48:sp1 48:jsp 128:sp1 128:jsp | base@48:sp1 |
| `hero` | movement, steps, clamping, obstacles, animation, steady frame, startup position | int_step @ all four; frac_step @ 48:sp1 | int_step@48:sp1 |
| `damage` | lives, LIVES_AREA, simple and advanced damage, health display, harmful tiles | simple, advanced @ 48:sp1 128:sp1 | both @48:sp1 |
| `enemy` | LINEAR movement, bounce, sequences, active/inactive, colour | base @ all four | base@48:sp1 |
| `bullet` | firing, bullets, weapon gating | always @ 48:sp1 48:jsp 128:sp1; right31, topbot @ 48:sp1 128:sp1; autofire, weapon_item @ 48:sp1; color @ 48:sp1 48:jsp (#510) | all six variants @48:sp1 |
| `map` | screens, hotzones, warps, titles, background, per-screen state, datasets per screen | base @ 48:sp1 128:sp1 128:jsp; lost_warp @ 48:sp1; home_btile @ 128:sp1 (D-57, task 28) | base@128:sp1 |
| `btile` | tile-type map, draw/remove, animated, enable/disable, harmful | map2bit @ 48:sp1 48:jsp 128:sp1; map8bit (with CRUMBS) @ 48:sp1 128:sp1; nostate @ 48:sp1 | map2bit@48:sp1, map8bit@48:sp1 |
| `inventory` | items, inventory area, crumbs | base @ 48:sp1 128:sp1 | base@48:sp1 |
| `flow` | every check/action function (unit), dispatch, rule timing, events | checks, actions @ 48:sp1 128:sp1; scn @ 48:sp1; tracker @ 128:sp1 (as built, §6.11) | checks, actions, scn @48:sp1, tracker@128:sp1 |
| `game_state` | reset, game cycle, pause, user hooks, timer, `CUSTOM_STATE_DATA` | base @ 48:sp1 128:sp1; stale_map @ 48:sp1 | base@48:sp1 |
| `controller` | keyboard, Kempston, Sinclair, redefined keys (one game; rt code sets `controller.type` and the keys between phases) | base @ 48:sp1 | base@48:sp1 |
| `sound` | beeper FX, trackers | beeper @ 48:sp1 128:sp1; arkos2, vortex2 @ 48:sp1 (an AY add-on, #107) 128:sp1; vortex2_packed @ 128:sp1 (#517) | beeper@48:sp1, arkos2@128:sp1 |
| `banking` | bank switching, datasets, codesets, banked functions, game functions in codesets | base @ 128:sp1 128:jsp; maxds @ 128:sp1 | base@128:sp1 |
| `loading` | SUBs (incl. `RUN_ADDRESS`, compressed), loading screen, BINARY_DATA | sub48 @ 48:sp1 (uncompressed; datagen requires `LOAD_ADDRESS` ≥ 0xC000 on 48K, e.g. the SP1 data area as in `sub_bufs_48`); sub128 @ 128:sp1; scr @ 128:sp1; png @ 48:sp1 128:sp1; bindata @ 48:sp1 128:sp1 | sub128@128:sp1 |
| `gfx` | backend parity, clipping, charset, mono | full @ 48:sp1 48:jsp 128:jsp; mono @ 48:sp1 48:jsp; charset, charset255 @ 48:sp1 | full@48:sp1, full@48:jsp |
| `themes` | the one attribute of `COLOR RUNTIME_MONO`, and the function `USER_CELLS_LOADED` | btile, cellmap @ all four; cells @ 128:sp1 128:jsp | btile@48:sp1, cellmap@48:jsp, cellmap@128:sp1, cells@128:jsp |

That is 16 programs: 32 builds per push and 89 for the full matrix.
Variants named after a defect (`maxds`, `lost_warp`, `nostate`,
`stale_map`, `charset255`) isolate a case whose defect can hang, crash or
corrupt memory, or (`lost_warp`) leave the game on the wrong screen
(§3.3); they run nightly.
Feature × backend combinations not built in tier U: charset and Arkos2 on
JSP are exercised only by `default_jsp` in tier I; Vortex2 on JSP is built
nowhere. The `flow` base variant did not fit in memory, so it is split
into variants of the same program (`checks`, `actions`, `scn`; §6.11 as
built).
Interrupt integrity, stack depth and code writes are not a separate program:
the standard guards (§3.7) check them in **every** run, and P-05 runs them
long.

### 6.2 Case kinds and rules

- **rt** — in-guest unit cases (§3.5).
- **scn** — scripted scenario: injected input, state-driven (§3.8), checked
  by in-guest oracles and/or script assertions at `rt_mark` points or
  `on execute @<function>` events.
- **scr** — screen comparison on the host at a paused, event-anchored point
  (§3.6, §3.8).

Each behaviour has one owning test; other programs may exercise it but do
not assert it again. Which variants (and, with an `@target` suffix, which
targets) a case runs in is declared in the program's `CASES_<variant>` lists
(§3.2); the tables below name the variant where it matters. Flow actions are owned by `flow` as unit cases; the
subsystem programs own the end-to-end effect (for example `map` owns
"WARP_TO_SCREEN moves the hero to the right screen and position").

### 6.3 `collision`

| ID | Pri | Kind | Test |
|---|---|---|---|
| U-collision-01 | P1 | rt | `collision_check` truth table on crafted boxes: separated, touching, overlap of 1..6 px on each side — checks the `COLLISION_TOLERANCE` (2 px per side) boundary exactly; `collision_check_hero()` (#523) gives the same with the hero in the place of the first box |
| U-collision-02 | P1 | scn | hero walks into an active enemy → `hero_handle_hit` reached exactly once per collision |
| U-collision-03 | P1 | scn | a bullet overlapping two enemies kills one enemy and `active_bullets` decrements once (D-04); the killed enemy stays dead through `ENABLE_ENEMY` (#174) |
| U-collision-04 | P2 | scn | inactive enemies never collide |
| U-collision-05 | P2 | rt | pure helpers: `pixel_to_cell_coord` / `cell_to_pixel_coord` over their whole range (including cell 32, the D-12 oracle) and `hotzone_is_inside`. This is the home copy; on 128K the bullet code uses the banked copy in `engine/banked_code/128/util.c`, covered by U-bullet-03 @128:sp1 |
| U-collision-05-cell32 | P2 | rt | the D-12 oracle of U-collision-05 as a case of its own (§3.3): `cell_to_pixel_coord(32)` is 256; was XFAIL D-12 (fixed by #227: PASS) |

As built (task 7): U-collision-01 and U-collision-05 (with -cell32) are `rt`
cases run in `USER_INIT` (they need no game state); the program ends at the
first `USER_GAME_LOOP` call (`rt_done`), so every run also boots, passes
the menu and draws the first screen under the standard guards. U-collision-01
puts a box against each side of a 16x16 box (8 px apart, touching, 1..6 px
overlap; both argument orders), plus diagonal, nested, mixed-size and
screen-edge boxes: two boxes collide only with at least 5 px of overlap on
both axes.

As built (task 26): U-collision-02..04 are scenarios in the game loop,
driven by the guest as in `hero` (§6.4): the `USER_GAME_LOOP` hook writes
the keys it wants held into `coll_keys` and `test.jds` presses them (Q, A,
O, P and SPACE for fire), on an arena of static `Enemy01` enemies
(`game_data/map/Screen01.gdata`); a phase may first put the hero at a
start position (`hero_set_position_x/y`). U-collision-04 runs first: the
hero walks up through an inactive enemy to the top of the game area (no
life lost, no `E_HERO_DIED`), then takes one step right and fires through a
second inactive enemy (the bullet is seen past the enemy's right edge
before it leaves at the border; nothing killed, the enemy stays inactive).
U-collision-02: the hero walks right into an enemy, then down into two
enemies at the same place. Each collision costs exactly one life (simple
damage: each `hero_handle_hit()` takes one, so lives count the calls),
raises `E_HERO_DIED`, puts the hero back at the start, and comes at the
first position where the overlap reaches 5 px by the U-collision-01 rule
(x 86, from 84; y 126, from 124); no life is lost in the 100 iterations
after. U-collision-03 runs last (§3.3): a bullet fired at two enemies at the
same place must kill one, `enemies_killed` +1 and `active_bullets` 1 → 0;
before #221 both died and `active_bullets` wrapped to 255 (`got=2`), XFAIL
D-04 on all four targets; it passes on all four since the fix. Since #174
it also checks that the killed enemy's state is `F_ENEMY_KILLED` and that
`ENABLE_ENEMY` on it (called directly; a rule that never fires,
`game_data/flow/Rules.gdata`, makes datagen compile it) leaves it dead and
`enemies_alive` unchanged. Each case
was shown to fail on a mutated scratch copy of the engine (a double
`hero_handle_hit()` call, `COLLISION_TOLERANCE` 1, no hero collision check,
the active-enemy test removed from the hero and from the bullet loop), and a
`break` after the kill (the fix of D-04) turns U-collision-03 into XPASS.

As built (#207): the `USER_GAME_LOOP` hook ends with a `HALT`, in the
lockstep model of `damage` (§6.5), so one iteration is one movement tick on
both toolchains. Before, U-collision-02 took "the hero's position did not
change in one iteration" as "walked past the enemy without a hit" once the
position passed 120. With the CI container's z88dk (v22110, before #417; correct
`RUN_ONLY_ONCE_PER_FRAME`) the base@48:sp1 and base@128:sp1 loops run about
13 iterations per hero step, so the walk down stopped at y 122, before the
hit at 126 (`check=20 got=0 want=1`); the host z88dk (v23854) moved the
hero in nearly every iteration only because of its miscompiled guard (#199,
D-54), and JSP's slower loop ran about one iteration per frame. The no-hit
condition is now 25 ticks without a move (the hero blocked at the edge of
the game area), with no position threshold. A mutant that skips the hero
hit on enemies below y 100 fails check 20.

### 6.4 `hero`

| ID | Pri | Kind | Test |
|---|---|---|---|
| U-hero-01 | P1 | scn | each direction: every position change equals the configured step (integer, and 8.8 fixed point for `frac_step`, e.g. 1.5 px), or a shorter step ending exactly at the game-area limit — in-guest per-iteration oracle |
| U-hero-02 | P1 | scn | diagonal moves use the diagonal steps (`HSTEP_DIAG/VSTEP_DIAG`); over a long run the speed magnitude equals the single-axis speed within 1 px |
| U-hero-03 | P1 | scn | game-area clamping: the hero reaches exactly `LEFT*8` and `TOP*8`, and exactly datagen's `HERO_MOVE_XMAX/YMAX` on the right and bottom, the hero flush with the area's last pixel (D-07, fixed by #169; case `U-hero-03-rb`, Q6d); `U-hero-03-wrap` (`wide`: `GAME_AREA TOP=0 LEFT=0 RIGHT=31`, steps wider than the hero): a step that would take the hero past a screen edge stops it at the limit instead of wrapping it around to the other side (D-110) |
| U-hero-04 | P1 | scn | obstacles block movement on each side and diagonally into corners; `U-hero-04-wrap` (`wide`): a diagonal move is checked for obstacles where its diagonal step takes the hero, not one straight step away, past the screen edge at the other side of the row (D-123) |
| U-hero-05 | P2 | scn | animation: the visible frame (`last_frame_ptr`) advances every `delay` moves and does not change while blocked (the internal `current_frame` keeps counting with input, by design); sequence restarts on direction change; steady frame set once when input stops |
| U-hero-06 | P2 | scn | a warp before the hero's first move still draws a valid hero frame (D-08) |
| U-hero-07 | P2 | scn | tile checks (item pickup) happen at the hero's current cell, not one iteration late (D-09, fixed by #170; Q6e) |
| U-hero-08 | P2 | scn | per-screen `HERO STARTUP_XPOS/YPOS` used on game start and after a death |
| U-hero-09 | P2 | scn | tile checks (item pickup) cover every cell the hero overlaps: an item first overlapped by 1 px of the hero's right side, and one by its bottom side, off the cell grid, is picked up in that iteration (D-109, fixed by #264) |

As built (task 24): every case is a scenario driven by the guest
(`tests/units/hero/game_src/hero_tests.c`): the `USER_GAME_LOOP` hook runs
a list of phases and writes the keys it wants held into `hero_keys`, which
`test.jds` presses (Q, A, O, P; armed at `hero_user_game_init`, since the
ROM RAM test writes the variable before). A phase optionally releases every
key (and waits for the steady frame), puts the hero at a start position
with `hero_set_position_x/y` (as the warp code does), holds its keys until
the hero has not moved for 7 engine moves (the item phase: until the
pickup), then checks where it stopped. An engine move is detected as an
iteration with movement input in which the animation delay counter changed
(`ANIMATION_DELAY` 3, so it changes on every call); every iteration is
checked against the previous one, so several cases are checked at once:
the checks go to per-case accumulators reported through `rt` at the end.
`Screen01` warps to `Screen02` (the arena) from an `ENTER_SCREEN` rule in
the first iteration. Variants: `int_step` (the common hero, HSTEP = VSTEP =
2; all cases) and `frac_step` (`HSTEP 1.5`, `VSTEP 1`, different so a
swapped axis shows; U-hero-01 … -04). Expected values come from the game
data and arithmetic: steps in 8.8 (0x200; 0x180 and 0x100), diagonal steps
from datagen's documented formula `H²/√(H²+V²)`, `V²/√(H²+V²)` truncated
(362/362; 319/142), limits from `GAME_AREA`, obstacle and item boxes from
the screen cells. Details:
U-hero-01: per move, each axis with input changes by exactly the step, or
by less only when it ends at the limit (left/top `LEFT*8`/`TOP*8`;
right/bottom 232 and 160, D-07 fixed by #169), and nothing moves
without an engine move; `xmax`/`ymax` follow the position; the four
single-axis phases stop at their limits. U-hero-02: the same per move with
the diagonal steps (up+right, down+left); each diagonal phase has at least
50 full diagonal moves and, when HSTEP = VSTEP, their distance is within
1 px of as many single-axis steps (the criterion is not defined for HSTEP ≠
VSTEP, where datagen's diagonal speed equals neither step, so `frac_step`
checks the steps only). U-hero-03: x = 8 and y = 8 exactly after the left,
up and diagonal phases. `U-hero-03-rb`: the stop positions of the right and
down phases equal 232 and 160, computed from `GAME_AREA`, and datagen's
`HERO_MOVE_XMAX/YMAX` equal them too (D-07, fixed by #169; before the fix
the engine stopped at `got=59295` = 231 << 8 | 159).
U-hero-04: a 2×2-cell block approached from each side and a concave
corner (the block and a second one) entered diagonally; the hero never
overlaps an obstacle, and stops with a gap of 0 px or more and less than
one step. U-hero-05 (`int_step`): over the single-axis phases the visible
frame belongs to the direction's sequence, is the sequence's first frame
after a direction change (also a direct right → left switch), changes
every 3 moves (the first change after a restart within 3), does not change
while blocked; at each release the steady frame of the last direction
(`STEADY_FRAMES` set to frames outside each walk sequence) is set with a
redraw, once. U-hero-06 (`int_step`): at the warp, `last_frame_ptr` (what
`hero_draw()` drew) is one of the hero's frames: before #224 it was NULL,
XFAIL D-08 on all four targets; it passes on all four since the fix. U-hero-07 (`int_step`): the iterations between the first
overlap of the item cell (approached from below, so the extra SP1 row and
column of D-19, fixed by #234, never mattered) and the pickup, which must
be 0: before #170 it was 1 (`SKIP #170` with the measurement), since #170
it PASSes on all four targets. U-hero-08 (`int_step`): the hero starts at
`Screen01`'s position, and after `hero_handle_hit()` on `Screen02` it is at
`Screen02`'s (both differ from the warp destination). U-hero-09
(`int_step`, #264): as U-hero-07, with two more items on `Screen02`: GemR
(row 2, col 14) approached from the left from x 81, y 12, and GemD (row 10,
col 4) from above from x 28, y 49; the odd starts make the first overlap
1 px of the hero's right (x 97) and bottom (y 65) side, a cell the old
`HEIGHT >> 3` × `WIDTH >> 3` footprint from the top left cell did not
reach. Both delays must be 0; on the engine before #264 the case failed
on both checks, `check=2 got=4` (48:sp1, host build: the pickup came 8 px
later, when the hero's top left cell moved on). Every
other path of the program, on both variants, stays clear of the three
items. Each case family was shown to fail on a mutated scratch copy of the
engine.
`U-hero-03-wrap` (`wide`, @48:sp1 and @128:sp1; D-110): `GAME_AREA TOP=0
LEFT=0 BOTTOM=21 RIGHT=31` and `HSTEP 24`, `VSTEP 24` (wider than the
16 px hero; diagonal 16.97 px, 4344 in 8.8), its own four phases only:
right from x 237 (237 + 24 is past x 255), left from x 3, up from (60, 3),
up+left from (3, 3). Every move is checked as in U-hero-01/-02 (a full
step, or a shorter one ending at the limit; `xmax`/`ymax` follow the
position). Those checks miss a right or down wrap (the old position plus
the step wraps in 16 bits as the engine's does), so a move the wrong way
on an axis with input also fails (checks 40, 41), and the hero is put
back before it is drawn past the screen edge. Each phase must stop at the
limit (x 240, x 0, y 0, (0, 0)) after one move (each starts one step or
less short of it); a hero that wraps keeps moving, so a phase also ends
after 40 moves. Before #267's fix (wide@48:sp1, host build) the case
failed, `check=1 got=1 want=257` (255 failures; the first one reported:
up+left from x 3 the hero wrapped to x 242, its `xmax` to 1). Each of the
three wrap checks disabled alone in a scratch copy of the fixed engine
fails the case too: right `check=40 got=1280 want=60672` (a step from
x 237 to x 5), left `check=1 got=1 want=257` (as above), up `check=2
got=1 want=257` (the same on y).
`U-hero-04-wrap` (`wide`, @48:sp1 and @128:sp1; D-123): a fifth phase,
down+left from (20, 156), x between the diagonal step (16.97 px) and the
straight one (24 px), its rows (20-21 after the first move) next to wall
W31 (row 20, column 31, inside `wide`'s game area only): the hero must
reach (0, 160) in two moves (3.03, then 0); the hero never overlaps an
obstacle (as U-hero-04). Before #292's fix (wide@48:sp1, host build)
the case failed, `check=30 got=5120` (2 checks failed): the hero did not
leave x 20, the straight step's check having read W31 at column 31.

### 6.5 `damage`

| ID | Pri | Kind | Test |
|---|---|---|---|
| U-damage-01 | P1 | scn | `simple`: a hit decrements lives by 1, resets hero/enemy/bullet positions, raises `E_HERO_DIED`, updates the LIVES_AREA display; at 0 lives sets `F_GAME_OVER` and the loop exits |
| U-damage-02 | P1 | scn | `simple`: with 1 life, standing on several HARMFUL cells ends the game with lives at 0, never wrapping to 255; with more lives and a start position that is also harmful, one life is lost per hit event (D-05) |
| U-damage-03 | P1 | scn | `advanced`: health −`ENEMY_DAMAGE` per hit, `E_HERO_WAS_HIT`, no further enemy hits for `IMMUNITY_PERIOD` immunity ticks (counted in game-loop movement ticks), health display function called |
| U-damage-04 | P1 | scn | `advanced`: HARMFUL tiles respect immunity (D-06) |
| U-damage-05 | P2 | rt | health arithmetic in `hero_handle_hit` (home code) at the boundaries (max health, health ≤ 0) |
| U-damage-06 | P1 | scn | `simple` and `advanced`: with 1 life, a HARMFUL-tile hit and an enemy hit in the same tick end the game with lives at 0, never wrapping to 255, and the hero and the enemy are not reset (D-103) |
| U-damage-07 | P1 | scn | `simple` and `advanced`: with 1 life, an `END_OF_GAME` action and a HARMFUL-tile hit in the same tick, in both orders (a `GAME_LOOP` rule before the hit, a `WHEN GAME_EVENT` rule on its `E_HERO_DIED` after it), end the game through the `GAME_END` function, never the `GAME_OVER` one, with lives at 0 (D-107) |
| U-damage-08 | P2 | scn | `simple`: the LIVES_AREA display draws only the lives btiles that start inside the area, the last one clipped at the area's right edge; the screen shows what it showed before the fix (#266) |

As built (task 25): `tests/units/damage/game_src/damage_tests.c`. The
`USER_GAME_LOOP` hook runs a list of phases, puts the hero where a phase
needs it with `hero_set_position_x/y` and a redraw (as `hero` does), and
asks `test.jds` for the fire key through `dmg_keys` (armed at
`dmg_user_game_init`). It ends with a `HALT`, so every iteration starts in
a new frame and runs the once-per-frame steps exactly once: one iteration
is one movement tick, and immunity is counted in hook calls. Checks go to
per-case accumulators reported through `rt` at the end. Expected values
come from the game data and the documented semantics (DATAGEN.md `LIVES`,
`DAMAGE_MODE`, `LIVES_AREA`; GAME-EVENTS.md): lives 3; `ENEMY_DAMAGE=2
HEALTH_MAX=5 IMMUNITY_PERIOD=20` (`variants/advanced/hero.extra`, values
that differ so a swap shows); start, enemy and harmful-block positions from
the screens. The LIVES_AREA is read from screen memory: one `Live` btile
(attribute `INK_RED|PAPER_BLACK|BRIGHT`, pixel row 1 `0xFE`) per life from
column 1, the rest of the area blank in `DEFAULT_BG_ATTR`.
Variant `simple` (U-damage-01, -02; `Screen02` and a `GAME_LOOP` rule that
warps there on user flag 0x01 are in `variants/simple/`; a warp asked from
the hook was lost before #220, D-03): U-damage-02 first sets lives to 1 and puts
the hero on a 2×2 HARMFUL block (lives must end at 0 with `F_GAME_OVER`;
255 before #222), then on `Screen02`, whose start position is on another 2×2
HARMFUL block, puts the hero (3 lives) on a third one: each hit tick must
cost exactly one life, with the hero at the start after the hits it
survives, and the game must end after 3 hit ticks (before #222 all three lives went
in the first tick: after a hit `hero_reset_position()` moves the sprite and
the cell loop goes on reading the cells under the new position). Each part
ends in a game over, after which the hook calls `rt_reset_game()` (it
clears `F_GAME_OVER`, so the loop goes on). U-damage-01 then fires a bullet,
puts the hero on the enemy once it has left its start position, and checks
each of the three hits in its iteration: one life less, `E_HERO_DIED` (never
`E_HERO_WAS_HIT` in simple mode), no `F_GAME_OVER` while lives are left,
hero at the screen's start, enemy at `INITX/INITY`, no bullet active (one
was before the first hit), the LIVES_AREA redrawn with the new count in the
next iteration; at the last life `F_GAME_OVER`, and the `GAME_OVER` hook
runs with no game-loop iteration after that one; that hook reports and calls
`rt_done`. Variant `advanced` (U-damage-03..05): U-damage-05 is an `rt` case
in `USER_GAME_INIT` (then `rt_reset_game()`): `hero_handle_hit()` from health
5, 255, 3, 2, 1 (3 lives) and 1 (1 life): health, lives, event
(`E_HERO_WAS_HIT` alive, `E_HERO_DIED` at health ≤ 0, health back to
`HEALTH_MAX`), `F_GAME_OVER` only with the last life, one health-display
call per survived hit (`HEALTH_DISPLAY_FUNCTION=dmg_health_display` counts
them). U-damage-03 keeps the hero on the moving enemy: 5 → 3 → 1 with
`E_HERO_WAS_HIT`, then a death (`E_HERO_DIED`, 2 lives, health 5); one
display call per hit and none in between; the hits are exactly
`IMMUNITY_PERIOD` ticks apart (the doc: immune for that many frames from
the impact). U-damage-04 (last; D-06): after an enemy hit the hero is put
on the 2×2 HARMFUL block; no damage may come before `IMMUNITY_PERIOD` ticks
from the hit, and the first must come at `IMMUNITY_PERIOD` or one tick later
(the order of the tile check and the countdown within a tick is not
specified); before #223 it came one tick after the hit. XFAIL `U-damage-04:D-06`
and `U-damage-02:D-05` on both targets until #223 and #222, now PASS. No case touches `INC_LIVES` (#175).
U-damage-06 (#256, D-103) runs first in both variants: lives 1 (in
`advanced` also health `ENEMY_DAMAGE − 1`, so each hit is a death), the hero
put on the 2×2 HARMFUL block and the enemy put on the hero (the hook moves
its position, `xmax`/`ymax` with it). In the next iteration the tile check
(hero actions) ends the game and the collision check then finds the enemy
on the hero. The iteration must end with lives 0, `F_GAME_OVER`, only
`E_HERO_DIED`, the hero still on the block and the enemy still on the
block's row (a second hit would take the "lives left" branch: hero and
enemy back at their start). An event bit cannot count the hits, so the
"one `E_HERO_DIED`" of the issue is checked by what a second hit does.
Then `rt_reset_game()`, and the next case starts in the iteration after
(the reset's `F_GAME_START` redraws the screen and resets the enemy at the
end of the hook's own iteration).
U-damage-07 (#262, D-107) runs last in both variants, after the others
have been reported; it ends the game it starts in (`F_GAME_OVER`) and runs
each order in a new game (third iteration). Lives 1 (in `advanced` also
health `ENEMY_DAMAGE − 1`), the hero put on the HARMFUL block and a user
flag set; in the next iteration a rule of `game_data/flow/Ends.gdata` sets
`F_GAME_END`: order A (flag 0x02), a `Screen01` `GAME_LOOP` rule, before
the tile check; order B (flag 0x04), a `WHEN GAME_EVENT` rule on
`E_HERO_DIED`, after it. The loop must end to the `GAME_END` hook
(`dmg_game_end`), never the `GAME_OVER` one, with lives 0, `F_GAME_OVER`
and `F_GAME_END` both set (the hit and the `END_OF_GAME` in one
iteration). Reported from the hook of order B's game (or at a timeout).
U-damage-08 (#266) runs first in `simple`, before U-damage-06, in the hook
of the third iteration: `hero_update_lives_display()` with 3, 10 and 255
lives with the 1×1 `Live` btile, then with 3 and 255 lives with a 3-column
btile the hook puts in the `Live` slot of the home assets (the `Live` cell
three times; the game's btile and 3 lives put back after). `test.jds`
counts the `btile_draw()` calls between `rt_mark( 0x40 )` and
`rt_mark( 0x41 )`: 3, 10, 10, 3 and 4 (3 whole 3-column btiles and one
clipped to its first column fill the 10 cells; before #266, 255 for each
255-lives display). After `gfx_update()` the area must show 3, 10, 10, 9
and 10 `Live` cells, the rest blank. The script reports the case at
`rt_mark( 0x42 )`, with the guest's display checks (`dmg08_fails`).
Each case was shown to fail on a mutated scratch copy of the engine, and a
fix of D-05 / D-06 there turns its XFAIL into XPASS.

### 6.6 `enemy`

| ID | Pri | Kind | Test |
|---|---|---|---|
| U-enemy-01 | P1 | scn | LINEAR movement: the sequence of positions (one per enemy move, sampled in-guest) equals the analytic sequence from `xmin/xmax/ymin/ymax/dx/dy`, including the behaviour at the bounds; `SPEED_DELAY` and `ANIMATION_DELAY` respected (moves and frame changes counted per frame) |
| U-enemy-02 | P1 | scn | `BOUNCE` reverses at obstacles |
| U-enemy-03 | P1 | scn | `CHANGE_SEQUENCE_HORIZ/VERT` switch sequences on reversal; `INITIAL_SEQUENCE` used at start; `SEQUENCE_DELAY` respected; omitted `SEQUENCE_DELAY` behaves as the documented default 1 (D-10, fixed #225), and `0` as the documented 256 (D-104, fixed #261) |
| U-enemy-04 | P2 | scn | `ACTIVE=0` enemies are not drawn, moved or collidable; enabling them later (owner of the end-to-end effect of `ENABLE_ENEMY`) |
| U-enemy-05 | P2 | scn | after a hero death enemies are back at their start positions with the right first frame; sprite `COLOR` applied |
| U-enemy-06 | P2 | scn | more sprites on one screen than JSP's default registry of 16 (#313): the hero and 17 enemies, 18 sprites, are all drawn; with JSP all are in its sprite registry, which the build sizes to `GFX_JSP_MAX_SPRITES` |
| U-enemy-07 | P2 | scn | `ENEMY_FRAME_ON_MOVE 1` (#524, variant `onmove`): a moving enemy, also one that moves on one axis only, shows on the screen the frame that it had at its last move; every other case of `enemy` passes as without the option |

As built (task 26): one variant, `base`, on all four targets; every case is
a guest-side scenario without input (`tests/units/enemy/game_src/enemy_tests.c`).
The arena (`game_data/map/Screen01.gdata`) has 17 enemies of an 8x8 sprite
(`Blob`: four frames, each a different byte on all its rows, so a frame can
be recognised on the screen; sequences of 4 and 2 frames), each on a path
of its own. The `USER_GAME_LOOP` hook runs after `move_enemies()`, which
runs the enemy code at most once per iteration and per frame (an enemy
"tick"); the ticks are counted with an enemy whose `SPEED_DELAY` is 0 (256):
its movement delay counter goes up by one per tick. **Delays are checked in
ticks, not frames**: with 14 enemies an iteration of `48:sp1` takes about
three frames, so `SPEED_DELAY=1` moves once per tick and not every 1/50 s
(the documented unit holds only while the loop keeps up, §3.8); the run
checks that there is at most one tick per iteration and per frame. Each
enemy is checked on every tick against a model built from its `ENEMY` line
and `doc/design/DATAGEN.md`: the position runs between the bounds in steps of
`DX`/`DY` and reverses on reaching one (`XMIN..YMAX` bound the sprite's top
left corner, as the games use them, e.g. `XMAX=232` for a 16 px sprite in a
game area ending at 247); a move every `SPEED_DELAY` ticks, never one
without a tick, `xmax`/`ymax` following; the animation shows frame 0, 1, …
of its sequence for `ANIMATION_DELAY` ticks each, then pauses
`SEQUENCE_DELAY` ticks (the engine's sequence delay counter is non-zero)
and restarts at frame 0. Phases: 400 ticks of observation; then user flag
0x01 makes a `GAME_LOOP` rule run `ENABLE_ENEMY`; after 40 more ticks,
`hero_handle_hit()` (a death, as in U-hero-08); then 100 ticks with the
models restarted from the start positions.
U-enemy-01: a horizontal (`DX=2`), a vertical (`DY=-3`, starting
upwards) and a diagonal enemy (`DX=-1 DY=2`), all `SPEED_DELAY=3`, whose bounds
are reached exactly; each reaches both bounds of each axis and shows whole
frames and pauses (`ANIMATION_DELAY` 3, 5, 2). `U-enemy-01-bounds` (a case
of its own, §3.3): an enemy with `XMIN=16 XMAX=60 INITX=17 DX=4` and
`YMIN=24 YMAX=46 INITY=32 DY=3`, so no move from the start lands on a bound,
must stay inside the rectangle (the documented "the sprite will never move
outside this rectangle"): the step that would cross a bound stops at it, so
the model (shared with U-enemy-01) checks every position and that both
bounds of each axis are reached exactly. Before #197 it reached 61 and 13
(x only then), XFAIL D-55; it passes on all four targets since the fix
(the engine clamps the position to the bound it crosses, then reverses).
U-enemy-02: `BOUNCE=1` enemies between two obstacles in a row and in a
column reverse when they touch them (x 32..72, y 48..104) and never reach
their own far bounds; a `BOUNCE=0` enemy goes through an obstacle to both of
its bounds. U-enemy-03: `CHANGE_SEQUENCE_HORIZ` and `_VERT` enemies use
`INITIAL_SEQUENCE` (`Idle`) until their first bound, then `SEQUENCE_A`
(`Right`) when the new direction increments the coordinate and `SEQUENCE_B`
(`Left`) when it decrements it, switching at every bound (sequences are
compared by their frame lists); `SEQUENCE_DELAY=20` (a static enemy) and
the movers' explicit delays give pauses of exactly that many ticks.
`U-enemy-03-default` (no `SEQUENCE_DELAY`, documented default 1) and
`U-enemy-03-zero` (`SEQUENCE_DELAY=0`, documented 256) are cases of their
own: before #225 both passed from the last frame straight to frame 0 for
256 ticks without a pause (`check=22 got=0 want=255`), XFAIL D-10. Since
#225 (datagen writes the default 1) `U-enemy-03-default` passes on all four
targets; `U-enemy-03-zero` still failed that way, XFAIL D-104 (the engine
never entered the pause state for a delay of 0), until #261 (the pause
counts down in `frame_delay_counter`, decremented before it is tested); it
passes on all four targets since. U-enemy-04: an
`ACTIVE=0` enemy keeps its start position and frame and its row band of
the screen stays empty for 400 ticks; after `ENABLE_ENEMY` it moves as its
line says and is on the screen. That inactive enemies never collide is
owned by U-collision-04 (§6.2: one owning test). U-enemy-05: right after
the death every enemy is at `INITX`/`INITY` with `xmax`/`ymax`, its initial
`DX`/`DY` and `INITIAL_SEQUENCE` at its first frame; in the next iteration
the attribute INK of three static enemies' cells is their `COLOR` (yellow,
green, magenta; cyan around). `U-enemy-05-frame` (a case of its own): the
static enemy with `INITIAL_SEQUENCE=Left` (frames 2, 3) shows frame 2 on the
screen after the death; before #198 the reset drew sprite frame 0
(`got=129`, 0x81), XFAIL D-56; it passes on all four targets since the
fix. Each case family was shown to fail on a mutated scratch copy of
the engine, and a fix of D-10 (datagen default; the 256-tick pause is now D-104), of
D-55 (clamping at the bound; fixed, #197) and of D-56 (drawing the initial sequence's
first frame) turns its case into XPASS.
U-enemy-06 (#313): three static enemies (`Extra1..3`, col 19, rows 3, 5, 7)
make 16 active enemies, so the hero and the enemies are 17 sprites on the
screen, 18 once `ENABLE_ENEMY` has enabled the inactive one. At the end of
the 40 ticks after it, each of the three is on the screen (its cell is not
blank) and, on the JSP targets, every enemy sprite and the hero sprite have
`flags.registered` set and `jsp_sprite_registry_count` is 18. The JSP
builds have `GFX_JSP_MAX_SPRITES` 19 (17 enemies, the hero, one bullet).
Before #313 datagen stopped this game on the JSP targets (19 > 16, D-133);
built with JSP's default registry of 16 (`-DJSP_SPRITE_REGISTRY_SIZE=16`
forced), U-enemy-06 fails on 48:jsp and 128:jsp (`check=10 got=0
want=1 fails=3`: two enemies, Clock and the enabled Sleeper, are not in
the registry, and the count is 16), and so does U-enemy-04 (check 42: the
enabled enemy is not drawn).
U-enemy-07 (#524): the variant `onmove` (48:sp1, 48:jsp) runs every case of `base`
with `ENEMY_FRAME_ON_MOVE 1`; during phase A the 8 rows of the diagonal, the
horizontal and the vertical enemy (`SPEED_DELAY=3`, `ANIMATION_DELAY` 2, 3
and 5) are read from the screen on every iteration and must be the frame of
the enemy's last move, shifted to its column. An engine that looks only at
`DX`, or only at `DY`, to know if an enemy moves fails it.

### 6.7 `bullet`

| ID | Pri | Kind | Test |
|---|---|---|---|
| U-bullet-01 | P1 | scn | fire in each direction: bullet spawns at the documented offset, moves `dx/dy` every `delay` ticks, disappears at the game-area border and on obstacles, `active_bullets` back to 0 |
| U-bullet-02 | P1 | scn | max simultaneous bullets and reload delay; edge-triggered fire (`always`) vs `AUTOFIRE=1` (`autofire`) |
| U-bullet-03 | P1 | scn | `right31` (`GAME_AREA LEFT=0 RIGHT=31`): bullets in every direction travel until the border (D-12); `U-bullet-03-edge`: a bullet flush with the left or right screen edge is not stopped by a wall at the other end of its row (D-105); `U-bullet-03-wrap`: a bullet whose step reaches past the screen edge vanishes instead of wrapping around to the other side (D-106); `U-bullet-03-topbot` (`topbot`, `GAME_AREA TOP=0 BOTTOM=23`): a bullet flush with the top or bottom screen edge is not stopped by an obstacle read past the tile type map (D-108); `U-bullet-03-start` (`right31` and `topbot`): a shot from the hero at the right, left, top or bottom limit, whose bullet would start past the screen edge, shoots no bullet but is fired (D-110) |
| U-bullet-04 | P2 | scn | per-direction bullet sprites; firing while moving diagonally shoots horizontally, as a left or right shot (intended, documented in DATAGEN.md `BULLET`; case `U-bullet-04-diag`, #173, Q6h) |
| U-bullet-05 | P1 | scn | `weapon_item`: cannot shoot until `WEAPON_ITEM` is grabbed, can afterwards |
| U-bullet-06 | P2 | scn | bullet hits enemy: enemy removed, `enemies_killed` +1, `enemies_alive` −1, `E_ENEMY_WAS_HIT`; `F_GAME_ALL_ENEMIES_KILLED` after the last one |
| U-bullet-07 | P2 | scn | `color` (`COLOR INK_WHITE` for the hero, `COLOR=INK_BLACK` for the bullets, #510, #511): the cells under the hero and under a bullet take that ink and keep the paper of the background |
| U-bullet-08 | P2 | rt | `color` (the variant with room for it): `bullet_redraw_all()` with a bullet that has both `F_BULLET_MOVE_OFFSCREEN` and `F_BULLET_NEEDS_REDRAW` removes it and does not draw it again (#528) |

As built (task 27): every case is a scenario driven by the guest
(`tests/units/bullet/game_src/bullet_tests.c`), as in `hero`: the
`USER_GAME_LOOP` hook runs a list of steps (put the hero somewhere, turn
it, fire, hold fire, wait until no bullet is left…) and writes the keys it
wants held into `bullet_keys`, which `test.jds` presses (Q, A, O, P,
SPACE). The hook ends every iteration with a `HALT`, so every iteration
spans a frame boundary. Every iteration is checked against the previous
one: each bullet slot (appearance, position, disappearance), each shot
(against the fire input, the reload counter and the bullet limit), the
enemies and the kill counters; the checks go to per-case accumulators
reported through `rt`. The program's own `BULLET` line (`hero.extra`):
`BulletDir` (1×1, one frame per direction), `DX=3 DY=2 DELAY=1
MAX_BULLETS=3 RELOAD_DELAY=12`; variants `always` (the plan's base),
`right31` (`LEFT=0 RIGHT=31`), `topbot` (`TOP=0 BOTTOM=23`), `autofire`
(`AUTOFIRE=1`), `weapon_item`
(`INITIALLY_ENABLED=0 WEAPON_ITEM=Knife`) and `color` (`COLOR`, #510). The arena (`Screen01`) has
one-cell walls for each direction, two still enemies and the knife.
Expected values come from the game data and the docs, never from the
engine's bullet code: the bullet box is the sprite's cell size (8×8,
DATAGEN.md: "a 1x1 cell sprite"); the spawn offset is not documented, and
is taken as adjacent to the 16×16 hero box on the firing side, centred on
the other axis (4 px); `DELAY` d and `RELOAD_DELAY` r are read as d and r
idle ticks (a new position every d + 1 ticks; the next shot r + 1 ticks
after the previous one at the earliest, and exactly then with `AUTOFIRE`
held), the only reading under which the documented `DELAY=0` of every game
moves; a bullet must vanish when its next box would leave the `GAME_AREA`
pixel span or overlap an obstacle cell, and nowhere else (a box that
only touches an obstacle on its leading side is not reached by these
shots, and is not checked). Ticks are read
from the engine's own counters (a bullet's delay counter, the reload
counter), not from iterations, because of D-54. Details:
U-bullet-01: from each direction, a shot at the border and one at a wall:
spawn position, hero not moved by the shot, one step of `DX`/`DY` every
second tick and none in between, vanishing only at the border or wall
(and the reason matches the shot), `active_bullets` equal to the active
slots and back to 0. `U-bullet-01-frame` (`always`, `autofire`): the
rates in real time, one tick per iteration: a bullet tick in every
iteration; the reload counter down by exactly one in every iteration in
which it can count down (a reload pending, the gun armed, a free slot);
a due shot never late (a mutant that moves the bullets every other
frame, or one that counts the reload down every other frame, makes it
FAIL). D-54 depended on the toolchain (the host's z88dk v23854
miscompiled the original `RUN_ONLY_ONCE_PER_FRAME`, the CI container's
v22110 did not), so the case was first gated by an in-guest probe of the
compiler (`SKIP #199` on the host); #199 rewrote the macro so that both
compile it right, and removed the probe: the case is judged on every
build. `U-bullet-01-blank`: the hero pushed against a one-cell wall
fires into it: the shot counts and the bullet vanishes at its first move,
never drawn over the wall or past it (was XFAIL D-58; fixed by #200: PASS). U-bullet-02 (`always`, `autofire`): a shot only with the reload
counter at 0, which is then set to `RELOAD_DELAY` and counts down one per
tick; never more than 3 bullets, and a press while 3 fly does not shoot;
in `always` a shot needs fire released since the last one (holding fire
for 3 reload periods gives one shot; a second press within the reload
delay gives none); in `autofire` fire held for 5 reload periods gives 3
shots, and none while they fly. U-bullet-02 counts in ticks of the
reload counter, which may pause, and lets a due shot come one iteration
late, so that its verdict does not depend on D-54: the rate in real time
(one shot every `RELOAD_DELAY` + 1 iterations) is `U-bullet-01-frame`'s. U-bullet-03 (`right31`): the four border shots
of U-bullet-01 with `GAME_AREA RIGHT=31` (was XFAIL D-12 on both targets; D-12 fixed by #227: PASS).
`right31` has `LEFT=0` too (since #254), the full screen width: the arena's
walls EL (column 0, row 20) and ER (column 31, row 18) are of this variant only
(`game_data/patches/map/Edges.gdata`), as they are out of the game area of the
others. `U-bullet-03-edge`
(D-105): a shot to the right on row 20 whose last position, x 248, is flush
with the right edge, and one to the left on row 18 that ends at x 0: each
must be drawn there and vanish at the border on its next move, not one move
early on the wall at the other end of its row (was FAIL on both targets
before #254's fix). `U-bullet-03-wrap` (D-106): the guest sets the bullet
steps to DX 10 and DY 100 (`game_state.bullet.movement`, what a `BULLET`
line with those values gives; no game in `games/` has a step larger than
the bullet) and fires in each direction so that the last position is
close enough to the edge for the next step to wrap around in a byte back
into the game area: right to x 248 (next 258 = 2), left to x 0 (next
−10 = 246), up to y 10 (next −90 = 166), down to y 166 (next 266 = 10);
each must vanish at the border (was FAIL on both targets before #255's
fix: `check=21 got=540`, the right shot drawn at x 2, y 28).
`U-bullet-03-topbot` (`topbot`, `GAME_AREA TOP=0 LEFT=1 BOTTOM=23
RIGHT=30`; D-108): a shot up from y 8 whose last position, y 0, is flush
with the top edge, and one down from y 176 that ends at y 184, flush with
the bottom edge, both in column 15; each must be drawn there and vanish
at the border on its next move. The cell above the first (row 31, as
y − 1 wraps) and below the second (row 24) lie past the 24-row tile type
map: before each shot the guest makes that cell an obstacle with the
engine's own `SET_TILE_TYPE_AT()` (in the memory after the map) and puts
the old bits back after it, so that a check of that cell removes the
bullet one move early; before putting them back it checks that the
obstacle is still there (check 34, #286: memory past the map that the
engine rewrote during the flight would make the shot prove nothing) (was FAIL before #263's fix on both targets: `check=31 got=30722`,
the up shot gone at x 120, y 2, one move before y 0; the down shot, with
only the up check fixed: `got=30902`, gone at y 182).
`U-bullet-03-start` (`right31` and `topbot`; D-110): shots from the hero
at a limit, whose bullet would start past the screen edge: right from x
240 (the bullet at x 256) and left from x 0 (x −8) in `right31`, up from
y 0 (y −8) and down from y 176 (y 192) in `topbot`. Each press must fire
(`E_BULLET_WAS_SHOT` seen once, check 51) and shoot no bullet (check 50).
Before #267's fix the bullet was shot at its byte position: in `right31`
at x 0 or x 248, from where it flies across the screen; in `topbot` at y
248 or y 192, its spawn obstacle check reading rows past the tile type
map (row 31, row 24), removed at its first move. Was FAIL before the fix
(right31@48:sp1 and topbot@48:sp1, host build): `check=50 got=1`, a
bullet from each of the four shots.
U-bullet-04: each new bullet shows the `BulletDir` frame of its
direction. `U-bullet-04-diag` (#173: intended, Q6h): fire while moving
in each diagonal (up+right, down+right, up+left, down+left, from x 40
y 100, after 3 diagonal moves); each shot must start where a right or
left shot starts (check 1), show the right or left frame (check 2), and
move first by DX horizontally and 0 vertically (check 3: `got=dx<<8|dy`,
768 for the right shots); 4 shots (check 4) and 4 first moves (check 5).
It reported `SKIP #173` with `got=768` (up+right only) before #173.
U-bullet-06: a bullet into each enemy: the enemy is removed from the
screen (SP1: its sprite moved below the game area; JSP: parked, no longer
drawn), `enemies_killed` and `enemies_alive` follow, `E_ENEMY_WAS_HIT` in
the kill iterations only, `F_GAME_ALL_ENEMIES_KILLED` only after the
second. U-bullet-05 (`weapon_item`): three presses without the knife shoot
nothing; after walking onto it, a press shoots. U-bullet-07 (`color`,
@48:sp1 48:jsp, #510): the hero on whole cells (x 64, y 104) shoots once to
the right. From the fourth iteration in a row that it stands there, the
attributes of its 4 cells must be INK_WHITE (checks 1 to 4). In every
iteration in which the bullet has not moved, that of its top left cell must
be INK_BLACK (check 5; INK_RED until #511, when JSP took INK_BLACK, 0, as
no colour); not at its first position, where it is not drawn yet
(it is from its first move on). The paper is the background's PAPER_BLACK;
checks 6 and 7 count the looks. Without the engine's `gfx_sprite_set_color()`
call of the hero, or of the bullets, it fails. U-bullet-08 (`color`, #528),
after the last step, when no bullet flies: the guest makes a bullet active,
has it drawn (check 1), then sets both flags; after `bullet_redraw_all()` its
sprite is off the screen (check 2), the bullet not active (check 3) and
`active_bullets` 0 (check 4). Deviations: the extra
cases `-frame` and `-blank`; `RELOAD_DELAY` 12 (not a value from
`games/`) so that 3 bullets are in flight at once with this `DELAY`; the
plan matrix is kept (`always` @48:sp1 48:jsp 128:sp1, `right31` and
`topbot` (#263) @48:sp1 128:sp1, `autofire` and `weapon_item` @48:sp1; `color` came with #510). Each case family was shown
to fail on a mutated scratch copy of the engine, and fixing D-12 and D-58
on a scratch copy turns their XFAILs into XPASS (and the D-54 fix
removes the `-frame` measurement's failures). The program's
code (about 5 KB) is close to the 128K limit: the home code must keep
the engine's low-memory symbols below 0xC000 (B-16a), which is why the
oracle's self-checks are a table and the fire steps share one press
routine. `always@128:sp1` puts `sprite_free` at 0xBE39 with the host's
z88dk (v23854) and at 0xBEF9 with the CI container's (v22110, before #417), 263 bytes
below the limit; the verdicts are the same with both toolchains (before
#199, `U-bullet-01-frame` was SKIP #199 on the host).

### 6.8 `map`

| ID | Pri | Kind | Test |
|---|---|---|---|
| U-map-01 | P1 | scn | hotzone → `WARP_TO_SCREEN`: destination screen and hero position for explicit X/Y, keep X, keep Y, keep both |
| U-map-02 | P1 | scn | rule order on a screen change: EXIT_SCREEN of the old screen, then ENTER_SCREEN of the new one, then GAME_LOOP — recorded in a trace buffer by a custom action |
| U-map-03 | P1 | scn | `lost_warp`: `WARP_TO_SCREEN` from a `WHEN GAME_EVENT` rule and from an ENTER_SCREEN rule after a screen switch takes effect (D-03, fixed by #220); from an EXIT_SCREEN rule it redirects the warp in progress, a feature (case `U-map-03-exit`, #171, Q6f) |
| U-map-04 | P1 | scn | 1000 ping-pong screen switches, crossing datasets on 128K: heap usage (free heap measured by an rt probe through z88dk's heap API, exact call chosen when implementing; JSP has no heap: free pool slots) returns to the same value every time, no panic, the right dataset is active on each screen |
| U-map-05 | P2 | scr | screen drawing: btiles in definition order (later-defined btiles drawn over earlier ones; no sorting), items, crumbs, title in TITLE_AREA, random `BACKGROUND` with a constant seed, `DEFAULT_BG_ATTR` |
| U-map-06 | P2 | scn | pixel-positioned hotzones; disabled hotzones do not trigger; hotzone `CAN_CHANGE_STATE` + enable/disable |
| U-map-07 | P2 | scn | per-screen state (screen flags, btile/item/crumb/enemy state) persists when leaving and re-entering a screen |
| U-map-08 | P2 | scn | `SCREEN INITIAL` is the first screen; BTILEs declared with `DATASET home` are usable from every dataset on 128K |

As built (task 28): `tests/units/map/game_src/map_tests.c`. As in `damage`,
the `USER_GAME_LOOP` hook runs a list of phases, places the hero with
`hero_set_position_x/y` and a redraw, ends with a `HALT` (one iteration per
frame) and reports per-case accumulators at the end. Screen changes and
state changes are asked through user flags that `GAME_LOOP` rules of
`game_data/flow/Map.gdata` react to (a warp asked from the hook was lost
before #220, D-03). Every rule of interest calls the custom action `map_trace(code)`
(`CALL_CUSTOM_FUNCTION`); the hook takes the codes of its iteration, so it
sees which rules ran and in which order, and recognises a screen by the
code of its ENTER_SCREEN rule. Screen contents are read from screen memory
an iteration after the redraw. Expected values come from the game data and
DATAGEN.md (`SCREEN`, `HOTZONE`, `BACKGROUND`, `TITLE`, `WARP_TO_SCREEN`
with an omitted `DEST_HERO_X/Y` keeping that coordinate): btile pixels and
attributes from the `.gdata`, ROM glyphs for the title (SP1 maps character
codes to the ROM font), hotzone and warp coordinates from the screens and
rules. The hero never moves by input, so before #224 its frame pointer
stayed NULL (D-08) and JSP would park its sprite and pick up nothing; the
program gives it the frame `hero_reset_position()` draws before placing it
(a no-op since the fix). Variant
`base` (48:sp1, 128:sp1, 128:jsp): U-map-08 at game start (initial screen
`Screen01`, not `Screen00`, the first defined one: hero position and
markers); U-map-02 (switch iteration: Screen01's GAME_LOOP rule that asked
for it, EXIT_SCREEN of Screen01, ENTER_SCREEN of Screen02; next iteration
Screen02's GAME_LOOP); U-map-01 (four warp hotzones: explicit X/Y, keep X,
keep Y, keep both); U-map-06 (a 6×6 pixel hotzone at a non-cell position:
the hero over it triggers, 1 px off on each side does not, though it
overlaps the same cells; an `ACTIVE=0 CAN_CHANGE_STATE=1` hotzone does not
trigger until `ENABLE_HOTZONE`, and not after `DISABLE_HOTZONE`; the case
U-map-06-static, an `ACTIVE=0` hotzone without `CAN_CHANGE_STATE`, D-63, is
gone: datagen rejects it, T-datagen-14); U-map-05 (`Screen03` with `srand(5)`
before the switch: overlapping btiles in definition order, item, crumb,
title in TITLE_AREA, every background cell a `Dot` or empty with both
present, the row below the background box empty; then a paused capture,
**U-map-05.scr**, compared with `ref/U-map-05.scr`; both were XFAIL #183 on
128:jsp, where JSP printed the title at row 0, until #183 fixed D-42); U-map-07 (screen flag,
`DISABLE_BTILE`, `DISABLE_ENEMY`, item and crumb grabbed, then out to
`Screen01` and back: the ENTER_SCREEN rule checking the screen flag runs,
door, item and crumb not drawn, item still owned, enemy inactive and still);
U-map-04 last (1000 switches between `Screen01`, dataset 0, and `Screen02`,
dataset 1: alternation, `current_screen_ptr->global_screen_num`,
`active_dataset` on 128K, and at every arrival the free heap, the sum of
the free blocks `heap_info(_malloc_heap, …)` reports, or on JSP the free
pool slots, counted by allocating with `jsp_sprite_alloc` until it fails and
freeing them, equal to those at the first arrival on that screen; each
screen has an enemy, so every switch frees and allocates a sprite; the
never-visited `Screen00` has two, which sizes the JSP pool, hero and
bullets included, one slot above what `Screen01` and `Screen02` use, so
the pool probe sees a free slot and a leaked one is measured rather than a
failed allocation). The
`HomeTile` btile (`DATASET home`) is drawn from home code with `btile_draw`
on a screen of each dataset (U-map-08). Used as a `DECORATION` of a screen
of dataset 1 the game did not build on 128K (D-57, "macro 'BTILE_HOMETILE'
redefined unidentically"), which variant `home_btile` (128:sp1)
reproduces: fixed in #203, `B-01@home_btile` passes and the guest reports
`U-map-08-home` (the btile drawn there, from dataset 1's copy). Variant `lost_warp` (48:sp1; `Screen04`-`06` and the rules in
`variants/lost_warp/`): U-map-03 fires (the script presses SPACE when the
guest asks) so that a `WHEN GAME_EVENT` rule on `E_BULLET_WAS_SHOT` warps to
`Screen04`, then, after `rt_reset_game()`, goes to `Screen05`, whose
ENTER_SCREEN rule warps to `Screen04`; each must end on `Screen04` at
(120,120), in the same iteration or a later one (within 50); both were
lost before #220 (D-03): the loop flags were reset at the start of the
next iteration, before `check_flow_rules()` consumed the warp. Since #220
the reset keeps `F_LOOP_WARP_TO_SCREEN` and `check_flow_rules()` clears it
right after the switch, before the new screen's ENTER_SCREEN rules run (an
EXIT_SCREEN warp still redirects the warp in progress). `rt_reset_game()` sets
`F_GAME_START` from the hook, which is cleared at the end of that
iteration, so `Screen01`'s ENTER_SCREEN rule does not run after it (the
reset is checked by the hero position instead). U-map-03-exit (#171: the
redirect is a feature, documented in DATAGEN.md): `Screen01` warps to
`Screen06` (100,120); leaving `Screen06` for `Screen02` (64,64), its
EXIT_SCREEN rule (trace code 0x61) asks for `Screen04` with only
`DEST_HERO_Y=100`; over the next 50 iterations `Screen02`'s ENTER_SCREEN
rule never runs, `Screen04`'s runs once, the EXIT_SCREEN rule runs once (no
second switch), and the hero ends at (100,100): X kept from `Screen06`, Y
from the EXIT_SCREEN rule.
The test code is kept small (helpers with `__z88dk_callee`): on 128:jsp a
larger program pushed `_sprite_free` over 0xC000, which B-02 and B-16a
reported until #258; `_sprite_free` is an alias of the JSP library's
`_jsp_sprite_free`, linked after the home code (§6.10, D-102), so the home
code itself ends below it. From a clean checkout built in the container
`_sprite_free` was at 0xBF39 (199 bytes below 0xC000 when this was
written); the host's z88dk links it lower. `make clean` does not remove
`external/jsp/lib/*.o`, so a checkout that has built JSP with one
toolchain links those objects into builds made with the other: measure in
a clean copy. Each case was shown to fail on a mutated scratch copy of the engine
or datagen, and fixes of D-03, D-57 and D-63 there turn their XFAILs into
XPASS.

### 6.9 `btile`

| ID | Pri | Kind | Test |
|---|---|---|---|
| U-btile-01 | P1 | rt | tile-type map get/set over all 768 cells: `btile_get_tile_type`/`btile_set_tile_type` (`map2bit`) and the `GET_TILE_TYPE_AT`/`SET_TILE_TYPE_AT` macros (`map8bit`). On 128K, banked hero/enemy code uses its own copy in `engine/banked_code/128/btile.c`, covered by the movement and obstacle scenarios only |
| U-btile-02 | P1 | scr | `btile_draw` clipping at each game-area edge; `btile_remove` restores the background (colour; mono in `gfx`) |
| U-btile-03 | P2 | scn | animated btiles: frame sequence over time; inactive ones do not animate; animation restarts on screen redraw |
| U-btile-04 | P1 | scn | `ENABLE_BTILE`/`DISABLE_BTILE` on stateful btiles and OBSTACLE `CAN_CHANGE_STATE` |
| U-btile-05 | P2 | scn | HARMFUL via the `HARMFUL` screen directive and via `DEFINE … TYPE=HARMFUL`, with both map variants (harmful + 2-bit map is never built by any game today) |
| U-btile-06 | P1 | scn | `nostate`: `ENABLE_BTILE`/`DISABLE_BTILE` on a stateless btile makes no out-of-bounds write: a one-byte `on write` at `@screen_<name>_asset_state + 0x1FE` (index 0xFF × 2-byte entries; the table is a global data symbol in `main.map`) with `when` PC inside `do_rule_action_enable_btile` / `do_rule_action_disable_btile` (z88dk maps give no sizes: `jdspp.pl` ends each range at the next function symbol of `code_compiler`, skipping local `l_` labels) (other code writes that byte legitimately: SP1, the game reset), `once`, that logs the case's FAIL and sets a script variable (the `rt_done` rule logs PASS only if it is unset; conditions are written with `and`, not `&&`); the address may be in a guarded code section, so the run may also stop, which is why the case runs alone (D-11; fixed by #226: the actions ignore a btile without state, PASS) |

As built (task 29, #152): `tests/units/btile/game_src/btile_tests.c`, in
the lockstep model of `damage` (§6.5): the `USER_GAME_LOOP` hook ends with
a `HALT`, so one iteration is one tick; it sees the screen of the previous
iteration, asks `test.jds` for the right key through `btile_keys` and the
flow rules of `Screen01` for `ENABLE_BTILE`, `DISABLE_BTILE` and a redraw
(`WARP_TO_SCREEN` to the same screen) through user flags; checks go to
per-case accumulators reported through `rt` at the end. Variant `map2bit`
has the default 2-bit tile-type map; `map8bit` gets the 8-bit map from a
`CRUMB` on a `Screen02` that is never visited; a `#error` checks that each
variant builds the map it is named for. Expected values come from the game
data: each btile of the program has pixel rows given by a formula of cell
(or frame) and row and a different attribute per cell (or frame), so the
guest tells exactly which cell or frame a screen cell shows; positions from
`Screen01.gdata`, game area and `DEFAULT_BG_ATTR` from the common
`Game.gdata`, animation timing from DATAGEN.md.

- U-btile-01 (`rt`, in `USER_INIT`, before the first screen draw): all 768
  cells set forward to a pattern that uses every type value (all four on the
  2-bit map, 0..255 on the 8-bit one) and read back, then backward with the
  complement, then `btile_clear_type_all_screen()`; through the functions
  and the macros on `map2bit`, the macros on `map8bit`.
- U-btile-02 is checked in the guest, not with a `scr` capture (deviation):
  a capture reference would come from the engine under test, while the
  guest compares every byte with the btile definition. `Clip3` (3×3, its
  pointer from the screen's inactive `ClipRef` entry) is drawn with
  `btile_draw` across the top, bottom, left and right edges and the
  bottom-right corner of the game area, and once inside it: cells inside
  get `TT_OBSTACLE` at once and show their `Clip3` cell after the next
  update; cells outside stay `TT_DECORATION` and do not show it.
  `btile_remove` of the inside copy: `TT_DECORATION` at once, blank cells in
  `DEFAULT_BG_ATTR` after the update. Not built: the mono side (`gfx`) and
  the BTILE masking of §3.8, which only a `scr` comparison would need.
- U-btile-03: A1 (`Anim`, sequence `First` = frames 0, 1, 2,
  `ANIMATION_DELAY=4 SEQUENCE_DELAY=7`) follows the documented schedule:
  frame 0 for 4 animation ticks from the draw, 1 for 4, 2 for 4 + 7, then
  again from 0. The schedule is counted in animation ticks (runs of
  `animate_btiles()`), not in loop iterations, as `enemy` does (§6.6): the
  clock is a btile `Clk` animated with `ANIMATION_DELAY=250`, whose frame
  delay counter starts at 250 at each screen draw and goes down by one per
  animation tick, so the verdict does not depend on how often the
  once-per-frame steps really run (#199); at most one animation tick per
  iteration is checked too. A3 (the same, with state, active) shows the frames of A1 until
  `DISABLE_BTILE` makes it inactive, then stays blank for more than a
  period; A4 (inactive) is never drawn; a redraw just after A1 changes to
  frame 1 must show frame 0 and restart the clock (at most one tick since
  the draw) and the schedule. Two cases of their
  own: `U-btile-03-seq`, A2 with `Anim`'s second sequence `Second` = 0, 3
  must show only 0 and 3, alternating (D-59, fixed in #201: it ran `First`);
  `U-btile-03-first`, A5 with `Anim2`'s only sequence `Late` = 2, 3 must
  show 2 first, and A6 (the same, stateful, inactive at start: blank)
  must show 2 when `ENABLE_BTILE` (U-btile-04's rule for D1) draws it
  (D-60, fixed in #202: frame 0 was shown until the first change).
- U-btile-04: D1 (`ACTIVE=0 CAN_CHANGE_STATE=1`) starts inactive and blank;
  `ENABLE_BTILE` makes it active, then drawn. O1 (a 2×2 OBSTACLE, active,
  `CAN_CHANGE_STATE=1`) starts drawn and `TT_OBSTACLE`; `DISABLE_BTILE`:
  inactive and `TT_DECORATION` at once, blank after the update, and the
  hero walking right from 32 pixels left of it passes it; `ENABLE_BTILE`:
  active and `TT_OBSTACLE` at once, drawn after the update, and the same
  walk stops left of it, less than a step (`HSTEP` 2) from it, never on it.
- U-btile-05: the `HARMFUL` directive btile and a `DEFINE … TYPE=HARMFUL`
  `SCREEN_DATA` btile are `TT_HARMFUL` in the map at the start; the hero put
  on each loses one life (3, then 2), `E_HERO_DIED` is raised and the hero
  is back at the start position. D-09 does not apply: the hit is awaited
  with a time limit, not expected in a given tick. `DEFINE TYPE=HARMFUL`
  works, though DATAGEN.md names only OBSTACLE and DECORATION for `DEFINE`.
- U-btile-06 as specified, in variant `nostate` (`N1`, a `DECORATION`
  without state; the hook asks for `ENABLE_BTILE`, then `DISABLE_BTILE`,
  then ends) — was XFAIL D-11 (fixed by #226: PASS).

The 128K builds have little room left: the home code of the program must
stay below 0xC000 (B-16a), so `btile_tests.c` is kept small (no screen
snapshots; one generic cell comparison).

Toolchain note: the host z88dk v23854 miscompiled the original
`RUN_ONLY_ONCE_PER_FRAME`, so a once-per-frame step was sometimes skipped
(D-54, fixed by #199); the CI container's v22110 compiled it right.
Counting the animation schedule in animation ticks makes U-btile-03 give
the same verdict on both regardless.

### 6.10 `inventory`

| ID | Pri | Kind | Test |
|---|---|---|---|
| U-inventory-01 | P1 | scn | grabbing an item: owned mask bit set, item gone from all screens, inventory area shows exactly the owned items (scr at a stable point), `E_ITEM_WAS_GRABBED`; all items → `F_GAME_GOT_ALL_ITEMS` |
| U-inventory-02 | P2 | scn | 16 items: all can be grabbed and the owned mask and inventory area are right (17 items are rejected by datagen since #241, T-datagen-04: this 16-item program is the largest game that builds, the boundary on target) |
| U-inventory-03 | P1 | scn | crumb grab: counter +1, `ACTION_FUNCTION` called, `E_CRUMB_WAS_GRABBED`, crumb not drawn again after re-entering the screen (crumb action in a codeset: T-datagen-11 and U-banking-07, D-33, fixed in #248) |
| U-inventory-04 | P2 | scn | crumb `REQUIRED_ITEMS`: cannot be grabbed until the items are owned |

As built (task 30): one variant, `base`, on 48:sp1 and 128:sp1; every case
is a guest-side scenario without input
(`tests/units/inventory/game_src/inventory_tests.c`). The game has 16
items, each drawn with a 1x1 btile of its own whose 8 pixel rows are all
the byte 0x81 + n (so each can be recognised on the screen and in the
`INVENTORY_AREA`, 20 cells of row 22): I00..I13 on `Screen01`, I14 and I15
on `Screen02`; three crumb types (`game_config.extra`): `Pill` (with an
`ACTION_FUNCTION`), `Ctl` (plain) and `Locked` (`ACTION_FUNCTION`,
`REQUIRED_ITEMS=INVENTORY_ITEM_I00|INVENTORY_ITEM_I01`). Assets are 4 cells
apart, so the hero put on one touches no other. The `USER_GAME_LOOP` hook
runs a list of steps: put the hero on an asset (`hero_set_position_x/y`, as
in `damage`), wait for the grab, park the hero on a clear spot, check the
screen 3 iterations later; GAME_LOOP rules on user flags warp between the
screens. Waits count events, not ticks (D-54, #199; pickup timing is not
asserted, D-09, #170); the hook ends with a `HALT`, so the iteration bounds
(100 for a grab) are bounds in time too; no verdict depends on how many
times a per-frame step runs in a frame, so it was the same with the host's
z88dk (which miscompiled D-54 before #199) and the CI container's. Every iteration is checked against
a model: the owned mask changes only in an item step, by exactly the item's
`INVENTORY_ITEM_<NAME>` bit (the documented way to name an item; the
program checks that the 16 are different single bits covering 0xFFFF), with
`E_ITEM_WAS_GRABBED`, which never comes without a grab; a crumb type's
counter changes only in its step, by one, with `E_CRUMB_WAS_GRABBED` and one
`ACTION_FUNCTION` call. U-inventory-01: per grab the mask and event; the
screen's items drawn if not grabbed and blank if grabbed; the
`INVENTORY_AREA` shows exactly the owned items, each once, the rest blank
(the order is not documented, so any; checked from screen memory in the
guest, as `damage` checks the LIVES_AREA, not with an `.scr` capture); after
leaving and re-entering `Screen01` and then `Screen02`, every grabbed item
stays blank and the hero kept on its cell grabs nothing; and the all-items
flag on the grab path: `F_GAME_GOT_ALL_ITEMS` clear at the start, equal to
"the owned mask is complete" in every iteration while items are only
grabbed, and set by the grab of the last item (I15). U-inventory-01-all
has only what depends on `ADD_TO_INVENTORY`: after the test
drops I15 from the mask and clears the flag, an `ADD_TO_INVENTORY` rule
completes the inventory, and the flag must again equal "complete" in every
iteration from that step on, and be set at the end (Q6g, decided; it
reported `SKIP #172` with `check=2 got=0 want=1` until #172 made
`ADD_TO_INVENTORY` set the flag). U-inventory-02: all
16 grabs happen, the final mask is 0xFFFF and the area shows all 16.
U-inventory-03: two `Pill` crumbs: counter 1 then 2, the action called once
per grab, the event, the crumb blank after the grab and after re-entering
the screen, not grabbed again (every crumb's cell, drawn or blank as the
model says, is checked after each crumb step and on re-entry). U-inventory-04: the hero is put over
`Locked` and a `Ctl` crumb together, first with nothing owned, then with
I00 only; the `Ctl` grab shows that the tile check ran over `Locked`, which
then must stay (counter 0, no action call, still drawn) for 50 more
iterations; with I00 and I01 owned it is grabbed. The `ACTION_FUNCTION`s
are declared with datagen's prototype (`struct crumb_info_s *`), which
`doc/design/DATAGEN.md` documents since D-61 was fixed (docs, #205); no case
checks the pointer's value. Each case was shown to
fail on a mutated scratch copy of the engine (U-inventory-01 also with the
flag never set by a grab); U-inventory-01-all fails with the #172 fix
reverted. On 128K
(`128:sp1`) all the test code is home code, and the engine's LOWMEM symbols
must stay below 0xC000 (`lowmemsym.pl`, B-16a). With the first version (4 KB
of test code) B-16a reported `_sprite_free` at 0xC007 with the CI
container's z88dk (0xBFD3 on the host). `_sprite_free` is a tail-call alias
on every build with both toolchains (`defc _sprite_free =
_sp1_DeleteSpr_fastcall` on SP1, `= _jsp_sprite_free` on JSP), so these are
addresses of the SP1 library function, which is linked after the home code
and may sit above 0xC000, not of home code crossing 0xC000; B-16a counted
the alias until #258 (D-102). The program was made table-driven anyway: its
checks take one id byte (case × 50 + check) through a callee-cleaned
function (3.1 KB), and the container's `_sprite_free` (the SP1 library
function) is now at 0xBCCF.

### 6.11 `flow`

Unit part (rt, in `USER_GAME_INIT`): every `do_rule_check_*` and
`do_rule_action_*` function in `engine/src/flow.c` is a global
`__z88dk_fastcall` function taking a `struct flow_rule_check_s *` /
`struct flow_rule_action_s *` (no prototypes in `flow.h`; the test declares
them). Each is compiled only when its feature is enabled, so the program's
`.gdata` uses every check and action in rules: the `base` variant uses all 28
checks and the 24 non-tracker actions; the `tracker` variant (128K, Arkos2,
because `TRACKER_PLAY_FX` needs an FX channel) adds the 4 tracker actions.
Rules carrying `END_OF_GAME`, `WARP_TO_SCREEN` or `INC_LIVES` exist only to
enable those functions and never fire during the scenario part; their
effect is owned by U-flow-02, and end to end by I-default-win
(`END_OF_GAME`) and the `map` warp cases (`WARP_TO_SCREEN`); `INC_LIVES`
has no end-to-end owner. Each
function is called directly with crafted structures, table-driven:

| ID | Pri | Kind | Test |
|---|---|---|---|
| U-flow-01 | P1 | rt | each of the 28 checks returns true/false correctly, including boundary values for every comparison (value−1, value, value+1, u16 values above 255) and flags set/reset — one case per check, ID `U-flow-01-<check name>` |
| U-flow-02 | P1 | rt | each of the 28 actions has its documented effect on state (flags, lives (`INC_LIVES` saturates at the hero's `MAX_LIVES`, default 255, never wrapping (#175, Q6j): case `U-flow-02-INC_LIVES-max` at the default, `U-flow-02-INC_LIVES-maxcfg` with `MAX_LIVES=9` in the `tracker` variant), inventory (ADD completing the inventory sets `F_GAME_GOT_ALL_ITEMS`: case `U-flow-02-ADD_TO_INVENTORY-all`, Q6g, fixed by #172), hotzone/btile/enemy state (`enemies_alive` follows `ENABLE_ENEMY`/`DISABLE_ENEMY` since #174, Q6i: cases `U-flow-02-ENABLE_ENEMY-alive` and `U-flow-02-DISABLE_ENEMY-alive`), flow vars incl. 8-bit limits, weapon flag, warp request, `END_OF_GAME`, custom function with its parameter; tracker actions in the `tracker` variant) — ID `U-flow-02-<action name>` |

Scenario part (scn), for what needs the real game loop:

| ID | Pri | Kind | Test |
|---|---|---|---|
| U-flow-03 | P1 | scn | dispatch: a rule using each check/action (except `END_OF_GAME`, `WARP_TO_SCREEN`, `INC_LIVES`) through the real tables reaches the right function (no NULL slots for the used features) |
| U-flow-04 | P1 | scn | `WHEN=ENTER_SCREEN`, `EXIT_SCREEN` (unused by every game today) and `GAME_LOOP` run at the right moments; first-frame order: on game start the first screen's ENTER_SCREEN rules run before its first GAME_LOOP rules (case `U-flow-04-order`; Q6k, fixed by #176) |
| U-flow-05 | P1 | scn | each game event (`E_HERO_WAS_HIT`, `E_ENEMY_WAS_HIT`, `E_ITEM_WAS_GRABBED`, `E_CRUMB_WAS_GRABBED`, `E_HERO_DIED`, `E_BULLET_WAS_SHOT`) triggers its `WHEN GAME_EVENT` rule once per occurrence; events are cleared every iteration; event rules not run when no event happened |
| U-flow-06 | P1 | scn | `LOOP_FLAG_IS_SET/RESET` and `GAME_EVENT_HAPPENED` evaluated where they can be true: in `WHEN GAME_EVENT` rules and after an earlier action in the same table (e.g. `PLAY_SOUND` sets `F_LOOP_PLAY_BEEPER_FX`) — loop flags and events are cleared before `check_flow_rules`, so they cannot be set up from the `USER_GAME_LOOP` hook |
| U-flow-07 | P2 | scn | several checks in a rule are ANDed with short-circuit (a custom check counts its calls); several actions run in order; rules run in file order; datagen's rule deduplication does not change behaviour |

As built (task 31): four variants of one program
(`tests/units/flow/game_src/flow_tests.c`, one part per variant), because
the base variant did not fit: on 48K its 7.8 KB of test code ended the main
binary at 0xD898, above the IV table (0xD000), and on 128K all test code is
home code that must end below 0xC000 (B-22; B-16a for the engine's LOWMEM
symbols after it): the unit part alone (4.5 KB) put `_sprite_free` at
0xC5A6 (an alias of the SP1 library function linked after the home code,
§6.10, D-102: the home code ends below it). `checks` (U-flow-01) and `actions` (U-flow-02) run @ 48:sp1 and
128:sp1; `scn` (U-flow-03..07, 4.3 KB) runs @ 48:sp1 only, as it does not
fit in 128K home memory; `tracker` (128:sp1, Arkos2) holds only the 4
tracker actions: U-flow-02-`TRACKER_*` by direct calls and U-flow-03-tracker
through their rules (`variants/tracker/game_data/flow/Tracker.gdata`, the
dispatch slots checked too), plus U-flow-02-INC_LIVES-maxcfg (#175): its
hero sets `MAX_LIVES=9` (`variants/tracker/hero.extra`), the cheapest
build with a hero other than the default, and `INC_LIVES` called directly
takes the lives 7→8→9→9 and 8+255→9. The effect of `TRACKER_MUSIC_STOP`, `_START`
and `TRACKER_SELECT_SONG` is in banked memory (`muted`, `current_song`,
`engine/banked_code/128/tracker.c`): the guest calls `rt_mark( n )` around
each call and `variants/tracker/test.jds` reads them with `phys[]` at the
banked address (jdspp `@@banked:` placeholders) and reports those cases.
The game (`game_data/`, used by every variant so that every check and
action function is compiled): `Screen01` with a btile with state (`Deco`),
a hotzone with a state (`HzS`) and one without (`HzN`), item `I0`, crumb
`C0` (type `Dot`), two static enemies (`E1`, `E2`); an empty `Screen02`;
advanced damage mode (`ENEMY_DAMAGE=1 HEALTH_MAX=2`), so that one hit gives
`E_HERO_WAS_HIT` and the next `E_HERO_DIED`. The unit cases call each
function with a crafted structure, table-driven, and expected values come
from the data and `doc/design/DATAGEN.md`. Checks: flags with masks 0x01 and 0x80,
true with the target holding the mask and false with every other bit set
(and the reverse for `_RESET`); `GAME_EVENT_HAPPENED` with three bits;
items 0x0001, 0x0100, 0x8000; comparisons at value−1, value, value+1 for
1, 5, 254 (lives), 1, 256, 300, 0xFFFE (enemies, game time) and 1, 100, 254
(flow vars); the custom check with parameters 2 and 3, its result and one
call per evaluation; `HERO_OVER_HOTZONE` over `HzS` active and inactive,
away from it, and over `HzN` (always active). Actions: the target before
and after each row, and a byte sum of everything else an action may change
(`game_state`, the flow vars, both screens' asset states) that must change
by exactly the target's change; flow var arithmetic is asserted modulo 256
(255+1=0, 250+10=4, 0−1=255, 5−10=251: an assumption, the docs only say
values are 0-255); `WARP_TO_SCREEN` with the 4 `KEEP_HERO_X/Y`
combinations; `END_OF_GAME` sets `F_GAME_END` only; the custom action gets
its parameter; `U-flow-02-ENABLE_ENEMY-alive` and `-DISABLE_ENEMY-alive`
(#174) run each action on `E1` active, inactive and killed
(`F_ENEMY_KILLED`) with `enemies_alive` 0, 1 or 2: the count moves only when
the enemy changes state, a killed one stays dead, and
`F_GAME_ALL_ENEMIES_KILLED` is set when the count reaches 0 and reset when
it leaves it; U-flow-02-INC_LIVES-max (#175): with the default
`MAX_LIVES` the lives saturate at 255 (254+3, then +255, and 250+5).
U-flow-04-order asserts that the first log entry of a game is the
ENTER_SCREEN rule's (`0x01`); it reported `SKIP #176` with `got=3 want=1`
(the GAME_LOOP rule's entry first) until #176 fixed the order. The
scenario uses a selector (flow var 0) that the hook sets to
the rule it wants to run in the next iteration; check rules store their
number in a marker; ENTER/EXIT and the order rules log through a custom
action (`fl_log`). Every iteration is checked against a model: the
GAME_LOOP table of exactly one screen ran (the one the iteration started
on), the log grew only as the current step expects, the loop flag and
event counters, the custom check calls, the marker. U-flow-04 switches
screens with two GAME_LOOP rules on user flags carrying `WARP_TO_SCREEN`
(unlike the design above, these warp rules fire; the warp's effect stays
owned by U-flow-02 and the `map` program): the old screen's EXIT_SCREEN and
the new one's ENTER_SCREEN run in the warp iteration, in that order, and
the first iteration runs ENTER_SCREEN and GAME_LOOP once each. U-flow-05:
grabbing `I0` and `C0`, shooting `E2`, the hero put on `E1` until hit and
dead, and every event bit set at the end of an iteration (all cleared in
the next). U-flow-06: `PLAY_SOUND` and then the loop flag rules, in the
GAME_LOOP table and in a `WHEN GAME_EVENT` rule (on `E_ITEM_WAS_GRABBED`). U-flow-07:
short-circuit with call counts (rule 200), three actions and three rules in
order (201, 202), and two identical rules (deduplicated by datagen) that
run twice on `Screen01` and once on `Screen02` (203). U-flow-03-hex
(D-64, fixed in #206): `LIVES_EQUAL 0x03` fires with 3 lives. Waits count
iterations and events; the hook ends with a `HALT`. Before #199 the
host's z88dk miscompiled `timer_update_all_timers()` (`engine/src/timer.c`)
the way #199 describes (`last_sec` got `sec − last_sec`), so with it
`game_time` grew in every iteration, not every second: the GAME_TIME rows
of U-flow-03 set the value again less what it changed by between the hook
and the rules, so no verdict depends on it. Each case was shown to fail on
a mutated scratch copy of the engine (one mutation per check and action
function; for the scenarios, the dispatch tables, the EXIT_SCREEN call,
the event reset, the loop flags seen by later rules and the AND of the
checks), and a datagen using `%s` for `LIVES_EQUAL` makes U-flow-03-hex
XPASS (the #206 fix). 128K address of `_sprite_free` (an alias of the SP1 library
function linked after the home code, §6.10, D-102: the top of home code is
below it), host / CI container z88dk: `checks` 0xBCE5 / 0xBDB2, `actions`
0xBDEE / 0xBEBB (325 bytes below 0xC000), `tracker` 0xB60D / 0xB69D.

### 6.12 `game_state`

| ID | Pri | Kind | Test |
|---|---|---|---|
| U-game_state-01 | P1 | rt | after `game_state_reset_initial()`: current screen, lives, `enemies_alive`, `enemies_killed`, flags, user flags, flow vars, every asset state equal to its initial value |
| U-game_state-02 | P1 | scn | two full cycles: menu → intro → game → game over → menu → game → game end → menu; the second game starts from the same state as the first |
| U-game_state-03 | P1 | scn | `stale_map`: the first iteration of the second game does not use the previous game's tile-type map: game 2 starts with the hero on cells that were ITEM in game 1's last screen, and its first iteration grabs no item (no `E_ITEM_WAS_GRABBED`, inventory unchanged). Precondition, else the case FAILs as inconclusive: `@hero_check_tiles_below` runs in game 2 before the first `@map_draw_screen` (`do_hero_actions` is once-per-frame and could skip that iteration). The stray writes (`all_items[mem[0]]`, an out-of-range `btile_remove`) may land anywhere, code included, so the run may also stop on a guard; the case runs alone and the event is the oracle (D-30) |
| U-game_state-04 | P2 | scn | pause key (Y) freezes the loop, Y again resumes; `game_time` does not count the pause (intended, Q6b), asserted within a tolerance |
| U-game_state-05 | P2 | scn | hooks: `user_init` once, `user_game_init` once per game, `user_game_loop` once per iteration; `GAME_FUNCTION TYPE=CUSTOM`; `CUSTOM_STATE_DATA` preserved across iterations |
| U-game_state-06 | P1 | scn | `current_time` advances one frame per interrupt and one second every 50 frames; `game_time` +1 per second of play, 0 at game start, first increment at the first change of `current_time.sec` after game start (D-18, fixed by #233) |
| U-game_state-07 | P2 | scn | `interrupt_nesting_level` is 0 at every iteration start |
| U-game_state-08 | P1 | scn | no sprite is moved after it was deleted: every sprite is moved off-screen before `sp1_DeleteSpr()` (screen switch, game over, game end) (D-37) |
| U-game_state-09 | P1 | scn | the second game starts with every life: game 1 leaves the initial screen when its enemy is over the hero's start, and game 2 loses no life there (#545). Only 48K keeps the screen data between games; on 128K each game loads the dataset again |

As built (task 32): variants `base` on 48:sp1 and 128:sp1 and `stale_map`
on 48:sp1. Every game function is a hook of the test
(`tests/units/game_state/game_src/game_state_tests.c`, game functions in
`game_config.extra`) that appends a letter to a trace. Two screens: the
initial `Screen01` (hero start (24,24), two obstacles with state, one
active and one not, an enemy that goes up and down over the hero's start) and `Screen02` (two static enemies);
both screens have a GAME_LOOP rule without checks whose
`CALL_CUSTOM_FUNCTION` counts iterations. `base` plays two games and stops
at the third menu; no input except the pause key. U-game_state-01: in
game 1's `USER_GAME_INIT`, the state as the engine reset it, then every
listed part changed (screen, hero position, lives, enemy tallies, flags,
loop flags, user flags, the 3 flow vars, every asset state inverted) and
reset again by `rt_reset_game()`; expected: `MAP_INITIAL_SCREEN` and
Screen01's hero start, 3 lives, 3 enemies alive, 0 killed, flags exactly
`F_GAME_START`, loop and user flags 0, flow vars 0, every asset state equal
to its `asset_initial_state`. U-game_state-02: the trace is exactly
`UMIGOMIGEM` (user_init, menu, intro, game, game over, menu, intro, game,
game end, menu: the intro runs on every cycle, as `main()` and
DATAGEN.md's INTRO say), `F_GAME_OVER` / `F_GAME_END` in the matching
hooks, and game 2's state at its `USER_GAME_INIT` equals game 1's byte for
byte (screen, hero position, lives, flags, loop and user flags, enemy
tallies, `game_time`, flow vars, every asset state) after game 1 changed
them all (a warp rule that also stores flow var 2, user flag, tallies and
Screen01's asset states set by hand, lives lost on enemy E2 until game
over). Game 1 ends with a game over with two enemies on the screen, through
the D-37 cleanup (#178): no guard fired and game 2 started right on 48:sp1
and 128:sp1 even before the fix, so this case does not reproduce D-37 (the
freed sprites are not reused before they are moved); U-game_state-08
does. U-game_state-09 (#545): on Screen01 the hook keeps the hero out of the
way of the enemy in game 1, and asks for the warp when the enemy is over the
hero's start; the 10 iterations of game 2 have 3 lives. Before #545 the first
one had 2 on 48:sp1. U-game_state-04: the guest sets
`gs_pause`; the script presses Y, releases it at the first
`in_wait_nokey`, and presses it for 3 frames 150 frames later; the guest
sees one iteration spanning at least 150 ticks (the loop froze and
resumed) and `game_time` moving by at most 1 across it (Q6b). Without
the freeze it fails after 250 iterations. U-game_state-05: the rule's
counter equals the `USER_GAME_LOOP` calls at every iteration;
`user_init` once, `user_game_init` once per game (trace and count); a
`GAME_FUNCTION TYPE=CUSTOM` (home) called through its
`CALL_CODESET_FUNCTION_<NAME>()` macro runs once per call;
`sizeof( game_state.custom_data )` is `SIZE=8`, and what the hook wrote is
there at the next iteration. U-game_state-06: `game_time` 0 at every
game's start, moving only by +1; 60 HALTs move `current_time.ticks` by 60
and `(min, sec, frame)` by 60 frames (the frame count wraps at 50).
U-game_state-06-first: `game_time` is still 0 after the first
iteration of each game; game 2 starts more than a second after game 1's
last timer update (the GAME_OVER and GAME_END hooks wait 60 frames), and
got 1 there until D-18 was fixed (#233: `timer_reset_all_timers()` sets
`last_sec` to the current second; was XFAIL D-18, now PASS). U-game_state-06-rate: over the first 300 ticks of game 1,
`game_time` minus its value at the first iteration is within 1 of
ticks / 50. The z88dk of the development host miscompiled
`timer_update_all_timers()` (`engine/src/timer.c`) the way it miscompiled
`RUN_ONLY_ONCE_PER_FRAME` (D-54: it stored `sec - last_sec`), so on host
builds `game_time` counted iterations from the second second on; the CI
container's z88dk compiled it right. The case was first gated by a guest
probe of the compiler (`SKIP #199 probe: stored diff` on the host); #199
rewrote both engine functions to store the value before comparing, which
both toolchains compile right, and removed the probe: the case is judged
on every build. The pause, the 60 HALTs and the 300-tick window must all have
taken place in game 1 (a game cut short fails U-game_state-04, -06 and
-06-rate instead of passing them). U-game_state-07 is checked by the script at every
`check_game_pause` entry and reported at `rt_done` (at least 100
iterations seen). U-game_state-08 (D-37, fixed by #178) is checked by the
script: it keeps the sprites passed to `asm_sp1_DeleteSpr` since the last
`asm_sp1_CreateSpr` and fails on a `sprite_move_offscreen()` of one of them
(HL at both entries); reported at `rt_done`, with at least the 5 deletes of
the program seen (`rt_reset_game()`, the warp, two at the game over, one
at the game end). Before #178 it fails on 48:sp1 and 128:sp1 with 3 moves
of deleted sprites (the two enemies of game 1's game over, the one of game
2's game end) and every other case passing; the run shows no other symptom, because
the newlib heap's `free()` writes only block headers and nothing allocates
between the delete and the move. Waits count iterations or events; times are engine
ticks with a tolerance; the hook ends with a HALT. `stale_map`
(U-game_state-03, D-30, fixed by #245): `Screen02` also has item `Stale` at (4,4),
under the hero at Screen01's start; game 1 warps to Screen02 (hero at
(216,144)) and ends there with an END_OF_GAME rule; the script reports the
case at the first `USER_GAME_LOOP` of game 2 (no `E_ITEM_WAS_GRABBED`, no
item owned), or FAIL inconclusive without a `hero_check_tiles_below` before
game 2's first `map_draw_screen`. The precondition holds (frame 231,
both toolchains). Before #245 the stray writes stopped the run on
`guard_code` (an SP1 print routine writing into `code_compiler`) and the
case was XFAIL D-30; `game_state_reset_initial()` now clears the tile-type
map and the case PASSes. It still runs alone in its variant (§3.3). Each reported case was shown
to fail on a mutated scratch copy of the engine or datagen.

### 6.13 `controller`

| ID | Pri | Kind | Test |
|---|---|---|---|
| U-controller-01 | P1 | scn | keyboard default keys Q/A/O/P/SPACE map to UP/DOWN/LEFT/RIGHT/FIRE; combinations |
| U-controller-02 | P1 | scn | Kempston via JNEXT `joystick 1` |
| U-controller-03 | P2 | scn | Sinclair 1 (keys 6–0) via key presses |
| U-controller-04 | P2 | scn | redefined keys (`controller.keys` set by the test's menu code) |
| U-controller-05 | P2 | scn | controller type UNDEFINED returns no input |

As built (task 33): one variant, `base`, on 48:sp1, on the base game of
`common/` with only the two hooks added (`game_config.extra`); every case
is a scenario driven by the guest
(`tests/units/controller/game_src/controller_tests.c`). Its
`USER_GAME_LOOP` hook, which runs after `check_controller()` in the same
iteration, walks a table of steps: each sets `game_state.controller.type`
(UNDEFINED through `controller_reset_all()`) and, for U-controller-04,
`controller.keys`, and writes the input it wants held into `ctl_kb1`,
`ctl_kb2` (15 keys) and `ctl_joy` (joystick 1 bits), which `test.jds`
presses with `press`/`release` and `joystick 1` at the next frame edge.
A positive step waits until `controller.state` is non-zero in two
consecutive iterations (a keyboard change lands at an interrupt, which can
split one `in_stick_keyboard()` read), checks it against the expected
`IN_STICK_*` value, then releases everything and waits for a zero state;
a negative step checks for a zero state in every iteration for 10
interrupts and holds its input into the next step, which reads it with a
working controller (so the input is shown to be there). Waits count
interrupts (`current_time.ticks`, at most 25) and iterations, never a
once-per-frame engine path: the verdicts are the same with the host's
z88dk (D-54, #199) and the CI container's. Expected values: QAOP-SP
(`doc/design/DATAGEN.md`), Sinclair 1 = keys 6 left, 7 right, 8 down, 9 up,
0 fire, Kempston = bits 0 right, 1 left, 2 down, 3 up, 4 fire (also the
bit order of JNEXT's `joystick` action; connector 1 is in Kempston 1 mode
after reset: NextREG 0x05 reads 0x41, which the script logs).
U-controller-01: Q, A, O, P, SPACE one by one, Q+P, A+O+SPACE, all five.
U-controller-02 and -03: the five directions one by one, up+right,
down+left+fire. U-controller-04: the keys are redefined to W, S, K, L,
ENTER from the test's game-loop code (not from the menu, as the table
says: the menu runs before any input can be checked), each one and all
five; then QAOP-SP held gives no input, and with the keys
`init_controllers()` set (saved at `USER_GAME_INIT`) the same held keys
give all five. U-controller-05: QAOP-SP, 6-0 and the joystick (all five
bits) held with the type UNDEFINED give no input; then, still held, the
keyboard, Kempston and Sinclair 1 types each read all five. Each case was
shown to fail on a mutated scratch copy of the engine (`KBD_UP` changed;
Kempston read as Sinclair 1; Sinclair 1 read as Sinclair 2; the keyboard
read with the default keys instead of `controller.keys`; UNDEFINED read as
the keyboard).

### 6.14 `sound`

| ID | Pri | Kind | Test |
|---|---|---|---|
| U-sound-01 | P1 | scn | `beeper`: `PLAY_SOUND` (→ `beeper_request_fx`, then `beeper_play_pending_fx` from `check_loop_flags`) reaches `bit_beepfx_fastcall` (`bit_beepfx` is a z88dk macro; hook `_bit_beepfx_fastcall`) with the bound effect in `game_state.beeper_fx` (on 128K in banked code: `@@banked:`), and the EAR edge count of the effect is within ±10 % of the reference |
| U-sound-02 | P2 | scn | game code calling `beeper_play_fx(SOUND_X)` and a `PLAY_SOUND SOUND_X` rule both play the effect bound by `SOUND X=...` (the engine has no fixed sound events; `SOUND` only defines names) |
| U-sound-03 | P3 | scn | `game_time` drift while beeper effects play (intended, Q6c) matches today's behaviour within a tolerance |
| U-sound-04 | P1 | scn | `arkos2` (128K): song start/stop/select, `IN_GAME_SONG`, FX on `FX_CHANNEL` at `FX_VOLUME`; AY write sequence matches reference |
| U-sound-05 | P1 | scn | `vortex2` (128K): same; `TRACKER_PLAY_FX` is a no-op (a code comment in `flow.c`; not in `doc/design/DATAGEN.md`) |
| U-sound-06 | P1 | scn | ISR duration with a tracker playing stays below one frame (worst case over a song; span from ISR entry to its `RETI`, today at `@service_interrupt + 10`; `jdspp.pl` takes the offset from the ISR's listing, not a constant). Owner of the ISR budget; P-02 only records the figures |
| U-sound-07 | P3 | scn | `beeper`: edge-interval sequence matches the reference, intervals containing an interrupt dropped (§3.8) |
| U-sound-08 | P1 | rt | `vortex2_packed` (128K, #517): `vortex2` with `menu_song` packed (`ADDRESS`): with its memory overwritten each time, selecting the current song again and `tracker_rewind()` unpack it again. Then section 3 plays it, and U-sound-05 compares its AY writes with those of the song not packed (`ref/vortex2.ref`) |
| U-sound-09 | P1 | scn | `vortex2_packed` (#517): a game that starts with a packed song playing (left so by the intro) unpacks its first dataset with the player stopped |

**As built (task 34, #157).** Variants `beeper` (48:sp1, 128:sp1; cases
01, 02, 03, 07), `arkos2` (128:sp1; 04, 04-fx, 06) and `vortex2` (128:sp1;
05, 06); `AUDIO_LOG=1`, `FRAMES=7000`; the comparisons are made by
`postcheck.pl` with `audiocmp.pl` (§3.8). *Oracle.* The references in
`ref/<variant>.ref` are captured from reference generators
(`refgen/refgen.sh <variant>`, run by `make test-update-refs`): small
z88dk programs, without any RAGE1 code, that play the same effects (z88dk's
`bit_beepfx_di` with the `BEEPFX_*` of the common `Game.gdata`) or the same
songs and effect table through the players' own register interface
(Arkos2 `PLY_AKG_INIT`/`PLAY`/`STOP`/`PLAYSOUNDEFFECT`, z88dk's
`asm_smc_PLY_AKG_*` since #398, with A, C, B as the
player documents them, `C = FX_CHANNEL`, `B = 16 - FX_VOLUME` taken from
the variant's `TRACKER` line; Vortex2 `ay_vt2_*`), in the same order and
for the same number of ticks as the guest, under JNEXT with the same
`--audio-log`. So a reference is what the player produces for the game
data, and an engine bug in how RAGE1 drives the player shows as a
difference; the first version called RAGE1's Arkos2 stub and reproduced
D-81 (fixed, #210). The player keeps state across a song change (the envelope period),
so guest and generator play each section for the same number of ticks
(the compared ticks plus `SECT_GAP`, `game_src/sound_ref.h`). *Beeper.*
The guest (from `USER_GAME_LOOP`) makes a rule play `SOUND_ITEM_GRABBED`
(section 1), then plays `SOUND_GAME_WON` from code (2) and from a rule (3),
then `SOUND_GAME_OVER` back to back for at least 150 ticks within one
iteration (4); the script logs a section at each `_bit_beepfx_fastcall`
entry with HL and `game_state.beeper_fx`, ends it at `asm_bit_close`, and
logs the interrupts in between. U-sound-01/02 check the path
(`beeper_request_fx`, then `beeper_play_pending_fx`, for the rules), that
HL is the effect bound by `SOUND` (address of `_bfx_<n>` for the
`BEEPFX_*` name, from `main.map` and the dataset maps: on 128K a dataset
links its own copy of an effect named by its rules), `beeper_fx` equal to
HL, and the edge count within ±10 % of the reference. U-sound-07 compares
the intervals of every section. U-sound-03: the effects take at least 150
ticks while `game_time` moves by 1 or 2 across that iteration, the
intended drift (Q6c). `game_time` is updated once per iteration, so the
check holds on both toolchains (with the D-54 miscompile, before #199, it
counted iterations; the step across one iteration is still 1) and needs no
probe. *Trackers.* From
`USER_GAME_INIT` (every HALT is one interrupt and one player tick; the
script logs a `TICK` at each `service_interrupt`): section 1 is
`IN_GAME_SONG` from the engine's own `tracker_start` for the whole song
(`SONG_TICKS`: 2497 ticks for Arkos2 `game_song`, 5383 for Vortex2
`music1.pt3`, both measured from the generators' output); section 2 is
`tracker_stop()`: at its first tick the mixer is 0x3F and volumes 0 (both
players' documented stop state), then no AY writes for 50 ticks; section 3
is `tracker_select_song(menu_song)` while stopped plus `tracker_start()`,
100 ticks; Arkos2 section 4 is `tracker_select_song(game_song)` while
playing, with `tracker_play_fx(2)` after 10 ticks, 100 ticks. Then a
`TRACKER_PLAY_FX 3` rule. U-sound-04/05 compare the AY writes tick by tick.
The Arkos2 effect checks are case U-sound-04-fx (D-81, fixed in #210): the player
entry must get A = 2 then 3, C = `FX_CHANNEL`, B = `16 - FX_VOLUME` (the
variant uses `FX_CHANNEL=2 FX_VOLUME=10`), and the ticks after the effect
must match. For Vortex2 the rule must fire once inside section 3's
compared ticks without changing them (the no-op). U-sound-06 is decided by
the script: at least `SONG_TICKS` ISRs with the tracker playing, and the
longest ISR span (entry to `RETI`) under one 128K frame (70908 T-states);
measured 8436 T (Arkos2) and 9140 T (Vortex2). The ISR runs with interrupts
enabled after its first banked call (`memory_switch_bank` executes `EI`
when its nesting count returns to 0; doc/design/BANKED-FUNCTIONS.md
"Interrupts", case a), so an ISR longer than a frame is re-entered: the
script measures from the outermost entry to its `RETI` and fails the case
on any nested entry (a first version reset its start time at every entry
and passed a mutated ISR of about 513000 T, reporting 16582 T). D-22 (B-16b) as in the
other programs (fixed, #237). Address of `_sprite_free` (an alias of the SP1 library
function linked after the home code, §6.10, D-102: the top of home code is
below it), host / CI container:
beeper@128 0xA77A / 0xA7E3, arkos2@128 0xA74D / 0xA7B9, vortex2@128 0xA6FD /
0xA769. Each reported case was shown to fail on a mutated scratch copy of
the engine (U-sound-03 and U-sound-06 on container builds).

### 6.15 `banking` (128K)

| ID | Pri | Kind | Test |
|---|---|---|---|
| U-banking-01 | P1 | rt+scn | `memory_switch_bank(n)`: port 0x7FFD written with `0x10 \| n` (`io_write` watch with `mask 0x8002 value 0`, which also catches writes through 0x7FFD's decode aliases; enabled only around the call under test, from `rt_mark`, because the engine writes 0x7FFD all the time, ISR included (banked tracker calls); the rt case executes `halt` just before the opening `rt_mark`, so no interrupt falls in the window), returns the previous bank, `memory_current_memory_bank` updated, interrupts re-enabled only when nesting returns to 0 |
| U-banking-02 | P1 | rt+scn | for every dataset: test code calls `dataset_activate(d)` then `rt_mark(d)`; the script dumps 0x5B00..+len with `dump_mem` (immediate, ≤ 4096 bytes per call) and the runner compares it with `dataset_d.bin.save`; bank restored; re-activating the active dataset does nothing; `dataset_activate_force` reloads |
| U-banking-03 | P1 | scn | `maxds` (own variant, so the base run is not corrupted): a dataset at the maximum size datagen allows does not overwrite the heap (canary at the heap start) (D-01 runtime effect; fixed, #219) |
| U-banking-04 | P1 | rt | codesets: `codeset_call_function(n)` runs function *n* (each writes a distinct marker into `game_state`, since codeset code cannot call `rt`), the bank is restored; MENU/INTRO/GAME_END/GAME_OVER game functions placed in a codeset run |
| U-banking-05 | P1 | rt | every banked-function trampoline generated in this build (tracker trampolines exist only with a tracker and are owned by `sound`) is reached and returns with the bank restored; functions with side effects (e.g. `init_*`) are only called where that is safe |
| U-banking-06 | P2 | scn | interrupts during dataset decompression and banked calls with a tracker running: no corruption over a long run — standard guards clean, a `save_snapshot "end.szx"` at `rt_done` (§3.5), in which the POSTCHECK compares each dataset's byte range in its bank (bank, offset and size from `build/generated/dataset_info.asm`) with the loaded `bank_N.bin` (`dump_mem` sees only the paged-in bank; bank 4's banked code, with its bss and the self-modifying tracker player, and codeset regions are excluded), and the AY write sequence matches the reference (§3.8) |
| U-banking-07 | P1 | rt | a crumb action function in codeset 0 (`CRUMB_TYPE ... CODESET=0`, D-33, fixed in #248): `crumb_was_grabbed()` called with bank 1 paged in runs it (through datagen's home stub) with `&all_crumb_types[ type ]` as its argument, which it stores in `game_state.custom_data[6..7]` since codeset code cannot call `rt`, the crumb type's counter is 1, and bank 1 is paged in again on return |

As built (task 35): `tests/units/banking/` (`game_src/banking_tests.c`,
`game_src/codeset_0/bk_codeset.c`, `test.jds`, `postcheck.pl`). The base
game adds two never-visited screens, `Screen02` (dataset 1) and `Screen03`
(dataset 2), an Arkos2 tracker (the menu song of `games/default`),
`CUSTOM_STATE_DATA` and six codeset 0 functions (MENU, INTRO, GAME_END,
GAME_OVER and two CUSTOM, each leaving a marker in `custom_data`); the
three datasets (66, 99 and 132 bytes) are in bank 1 at offsets 0, 41 and
115, the codeset in bank 6 (`bank_bins.cfg`). Port 0x7FFD, the paged bank
and IFF1 are seen only by the script: the guest frames each call under
test with `rt_mark(2)` / `rt_mark(3)` after a `halt` and writes into
`bk_want`, `bk_nwr` and `bk_iff` what the script must find at the closing
mark: the number of 0x7FFD writes (`on io_write mask 0x8002 value 0`), the
last value `0x10 | bank`, the bank paged in (`mmu[6]` = page 2·bank) and
IFF1. The script reports U-banking-01; `postcheck.pl` reports U-banking-02,
-02-init, -05 and -06 from the script's `BKnn` log lines and `dump_mem`
dumps, the build and the snapshot; the guest reports -03 and -04 through
`rt`. USER_INIT runs U-banking-01 (banks 1–7 then 0, each switched to from
the previous one: one write of `0x10 | n`, bank n paged, IFF1 set, the
previous bank returned, `memory_current_memory_bank`, nesting level 0; then
one switch under `di` with `interrupt_nesting_level` 1: IFF1 stays 0 and
the level is 1 afterwards), U-banking-02 (datasets 1, 2, 0, each after
clearing 256 bytes at 0x5B00: two 0x7FFD writes ending with bank 0,
`active_dataset`, and a 4096-byte dump that `postcheck.pl` compares with
`dataset_N.bin.save` for every dataset of `bank_bins.cfg`; with dataset 0
active, a byte changed at 0x5B00 survives `dataset_activate(0)`, which
writes 0x7FFD zero times, and `dataset_activate_force(0)` restores it), and
U-banking-06. New case **U-banking-02-init**: at USER_INIT entry 0x5B00
must hold dataset 0, which `init_datasets()` says it activates; it holds
what the ROM left there (D-85, new; fixed by #209: `init_datasets()` now calls
`dataset_activate_force( 0 )`, and the case passes). The USER_GAME_INIT hook of game 1
runs U-banking-05 and starts U-banking-04, which goes on over three games:
game 1 sets `F_GAME_END` before its first iteration, game 2 `F_GAME_OVER`,
game 3 reports and calls `rt_done`. U-banking-04: the two CUSTOM functions
through `CALL_CODESET_FUNCTION_*` (`codeset_call_function()`) from bank 0
and from bank 1 set only their own marker and leave the caller's bank paged
in; by game 3 the codeset MENU, INTRO, GAME_END and GAME_OVER functions ran
3, 3, 1 and 1 times. Game 3 then runs U-banking-07 (#248) before
`rt_done`: crumb type `CsPill` (`game_config.extra`, its crumb on
`Screen03`, never visited) has its action `bk_cs_crumb` in codeset 0; with
bank 1 paged in, the guest calls `crumb_was_grabbed( CRUMB_TYPE_CSPILL )`
and checks that bank 1 is paged in again, that the action stored the
address of `all_crumb_types[ CRUMB_TYPE_CSPILL ]` in `custom_data[6..7]`
(0 before) and that the counter is 1. U-banking-05: the 11 trampolines of the build but the
tracker's (`init_main_shared_data`, through `init_banked_code()` with the
data of `init_program()`, the four beeper ones, `animation_reset_state`,
`animation_sequence_tick`, hero, enemy and bullet movement, `bullet_add`);
call *i* is made with bank 1 (*i* even) or 3 (*i* odd) paged in, never 0
(a trampoline restoring bank 0 would pass) nor 4 (the banked code's),
which must be paged in again on return, and is followed by `rt_mark(0x50 + i)`, at which the script checks
that banked function *i* was entered (an execute rule with its page filter)
since the previous mark; the a16 argument (`beeper_request_fx` sets
`beeper_fx`) and the a16_a8_r8 arguments and result (`animation.h`
semantics) arrive; `postcheck.pl` checks that the 11 are exactly the
non-tracker functions of `banked_function_defs.h`. U-banking-06: the AY
sequence is compared within the run instead of with a checked-in reference
(`audiocmp.pl`, task 34, does not exist yet, and a reference would be
recorded engine output): the AY register writes (count and a running hash)
of the first 100 tracker ticks, a tick being an ISR call of the banked
`tracker_do_periodic_tasks`, after a `tracker_rewind()` with the main
program halted (window A) equal those after a second rewind (window B)
taken during 200 ticks in which the main program reloads the three
datasets in a loop (each after clearing the 256 bytes, whose sum must be
the one of U-banking-02), calls `animation_reset_state()` and, every 16
rounds, `beeper_play_fx()` (bank 4 paged in, interrupts enabled); the
script counts the interrupts taken with a dataset bank paged in (`mmu[6]`
neither 0 nor 8) and with bank 4 paged in by the main program, each at
least 10 (27 and 36 on the host builds, 31 and 38 on the container builds,
both targets); and in the `save_snapshot "end.szx"` taken at `rt_done`
each dataset's compressed bytes in its bank (bank, size and offset from
`dataset_info.asm`) equal `bank_N.bin`. Every wait and bound counts ISR
ticks or events, never loop iterations (#199). Variant `maxds` (128:sp1):
`Screen02` is replaced by one with 24 enemies, which raise the heap
(`BUILD_MAX_HEAP_SPRITE_USAGE`) from 900 to 8004 bytes so that the largest
dataset datagen allows is small, and dataset 1 is padded with distinct
cells (`MaxdsPad.gdata`, output of `tests/build/maxds_pad.pl` as its header
says). U-banking-03: the sum
of the heap (`BUILD_MAX_HEAP_SPRITE_USAGE` bytes from `_malloc_heap`, which
must end at the IV table) must not change when dataset 1 is activated.
Until D-01 was fixed (#219) the padding was 63 cells: `dataset_1.bin` was
1853 bytes, 3 below datagen's limit then (1856, up to `base_code_address`)
and 385 above the true one (1468), with both toolchains; the sum changed
(XFAIL D-01), and the corrupted heap later hit `guard_iv`, so the run
ended with exit 3; `B-04@maxds` and `B-08@maxds` were XFAIL D-01. The
padding is static (staging has no generation step), so with the fix
`maxds` stopped building (the `Makefile-128` size check) and
`MaxdsPad.gdata` was cut to 24 cells: `dataset_1.bin` is 1418 bytes with
both toolchains, 50 below datagen's limit, now the true one (1468), to leave
room for engine growth (28 cells left 6), and U-banking-03,
`B-04@maxds` and `B-08@maxds` pass. The adaptive tier B `maxds` build (§4)
is kept, as it follows any later change of the limit. Address of `_sprite_free` (an alias of the sprite library's
free function, SP1 or JSP, linked after the home code, §6.10, D-102: the
top of home code is below it), container / host z88dk: base@128:sp1 0xB3E5 / 0xB39A, base@128:jsp 0xB67F / 0xB648
(JSP's library code continues above 0xC000, as in every JSP build),
maxds@128:sp1 0xAD39 / 0xAD13 (since #248: the crumb of U-banking-07 brings in the crumb code; before, 0xAE69 / 0xADDC, 0xB077 / 0xAFC1, 0xA84B / 0xA7D8). Mutants (scratch copies, `ONLY=banking`; each case fails under the mutant aimed at it): `memory_switch_bank` writing `0x18|bank`, U-banking-01 and -02 FAIL (windows); its `ei` made unconditional, U-banking-01 FAIL (the window under `di`); `dataset_activate` decompressing to 0x5B01, U-banking-02 FAIL; its early return removed, U-banking-02 FAIL (the re-activation window) and -02-init XPASS; `NO_DATASET` set before activating (a fix of D-85, #209), only -02-init XPASS; `codeset_call_function` restoring bank 0, U-banking-04 FAIL; the `_a16` or the `_a16_a8_r8` trampoline restoring bank 0, U-banking-05 FAIL; the ISR paging in bank 0 after its tasks, U-banking-01 FAIL (the guest's checks) and the run crashes before -04, -05 and -06 report; `dataset_activate` flipping a byte of the dataset in its bank, U-banking-06 FAIL (guest checks and `end.szx`) and -02 FAIL, also in a container build; `MaxdsPad.gdata` emptied, U-banking-03, `B-04` and `B-08` XPASS (while D-01 was open). #248: datagen's crumb stub passing `c + 1` and restoring bank 0, U-banking-07 FAIL (checks 2 and 3).

### 6.16 `loading`

| ID | Pri | Kind | Test |
|---|---|---|---|
| U-loading-01 | P1 | scn | `sub48`, `sub128`: every SUB runs once at its ORG (or at `RUN_ADDRESS`), with its "press any key" (key injected); compressed SUB decompressed correctly (`sub128` only: 48K rejects `COMPRESS=1`, D-17, #232); memory at LOAD_ADDRESS/ORG after loading equals the expected bytes (`dump_mem`); the loader's stack stays between the loader's end and the main start (D-112, #275) |
| U-loading-02 | P2 | scn | `sub128`: a SUB loaded at 0x5B00 does not break the ROM loader on 128K (datagen rejects it on 48K) |
| U-loading-03 | P2 | scr | `scr`/`png`: `LOADING_SCREEN` (`SCR=` and `PNG=`) shown while loading; `WAIT_ANY_KEY` waits |
| U-loading-04 | P2 | rt | `bindata`: `BINARY_DATA` (compressed and uncompressed, `OFFSET`/`SIZE`, home and codeset): bytes at the symbol equal the source file slice, or its ZX0-compressed form when `COMPRESS=1` (read through the codeset page when in a codeset) |
| U-loading-05 | P2 | rt | `bindata`: codeset code reaches home data through its assets structure with the same source on 48K and 128K (D-119, #289): through `all_codeset_assets` it reads home data and writes it back, and through `codeset_assets` home code sees `game_state` and the current home and banked assets |

As built (task 36): variants `sub48` (48:sp1), `sub128` (128:sp1), `scr`
(128:sp1), `png` (48:sp1 and 128:sp1; on 48:sp1 the BASIC loader stopped
before the screen loaded until D-89 was fixed, #211) and `bindata`
(48:sp1, 128:sp1). Every run loads the tape in
real time: a
new tier U `test.conf` key, `JNEXT_ARGS="--tape-realtime"`, adds JNEXT
options to every run of a program (`tests/lib/run-units.sh`,
`tests/lib/testlib.sh`); with JNEXT's default fast loading the ROM's
`LD_BYTES` never runs, so U-loading-02 could not fail, and the loading
screen would be up for no time. The runs take about 6300 to 8950 frames
(the program never asserts a frame number). The SUBs are assembler
programs of the test (`variants/<variant>/game_src/sub_<name>/`), each
waiting for a key press and release (the script presses SPACE 10 frames
after the SUB's entry): `sub48` has `ld48a` (LOAD_ADDRESS 0xD1ED) and
`ld48b` (LOAD 0xE000, ORG 0xF000, RUN_ADDRESS 0xF008: swapped, with 8 data
bytes before the entry); `sub128` has `ld5b00` (0x5B00, loaded and run
first), `ldswap` (LOAD 0x6000, ORG 0xD200, RUN 0xD208) and `ldzx0` (LOAD
0x6800, ORG 0xE000, `COMPRESS=1`). The variant's script enables its rules
at the asm loader's entry (0x5E00 / 0x8000: 0x5B00 holds the 128K ROM's
paging routines until then) and logs every SUB entry (PC, IFF1, whether
the previous SUB's key was pressed), any execution of a swapped SUB's ORG
bytes, and `dump_mem` dumps: at the first SUB entry every LOAD_ADDRESS and
the swapped SUB's ORG, at each entry its ORG, at `main` the swapped SUB's
LOAD and ORG. `postcheck.pl` (POSTCHECK) reports U-loading-01 and
U-loading-02 from them, with expected values from the SUB lines of the
staged `Game.gdata` (DATAGEN.md defaults) and the SUB binaries assembled
from the test's sources (`build/generated/sub_<name>.bin`; for
`COMPRESS=1` the `.zx0` block the build puts on the tape is what must be at
LOAD_ADDRESS, and the uncompressed binary what must be at ORG). U-loading-01:
every SUB entered once, in GAME_CONFIG order, at its RUN_ADDRESS, with
interrupts disabled, after the previous SUB's key; no ORG bytes executed;
the bytes at every LOAD_ADDRESS, then at each ORG at its entry, as
expected; a swapped SUB swapped back (LOAD holds it again, ORG what it held
before); the loader's stack in [loader ORG + `asmloader.bin` size, main
start) (check 10, D-112, #275): SP at each `LD_BYTES` entry after the
loader's (at least one per SUB and one for main) and at each SUB entry,
and the lowest byte written in [loader ORG, main start) from the loader's
first load to the main start (a write data rule, `stk`). U-loading-02: the first SUB is the one at 0x5B00, the loads after
it are right (the ROM loader ran with 0x5B00 overwritten), it ran at
0x5B00 with its bytes there, and the game starts (`main`, `rt_done`).
U-loading-03 (`scr`, `png`, `WAIT_ANY_KEY=1`): two captures,
`U-loading-03.1.scr` at the asm loader's `LD_BYTES` call for the main
binary (IX = `__CODE_head`) and `U-loading-03.2.scr` 50 frames after
`main`'s entry, both compared with `game_data/loading/loading.scr` itself
(`ref/U-loading-03.{1,2}.scr`; `tests/units/loading/mkdata.pl` writes the
SCR, the PNG drawn from it, with black PAPER and one INK per cell so that
`png2scr.pl` converts it back exactly (black is always PAPER), and the
references); the script's U-loading-03: `init_program()` runs only after
SPACE, pressed 55 frames after `main`'s entry, and the game then reaches
`rt_done`. U-loading-04 (`bindata`): six items of `bindata.dat` (256
bytes, byte i = ((i >> 2) · 13 + 7) & 0xFF): the whole file, OFFSET 37
SIZE 50, OFFSET 100 SIZE 64 compressed, the whole file compressed, and in
codeset 0 OFFSET 11 SIZE 40 and OFFSET 150 SIZE 48 compressed. The guest
compares each uncompressed item with the slice and its length with the
distance to the next item (datagen defines the items in order in one
source file), and decompresses each compressed one with `dzx0_standard()`
into a buffer that must then hold the slice and nothing more (guard bytes
after it). On 128K a codeset function (`TYPE=CUSTOM`, codeset 0) writes
the addresses of the codeset items into `game_state.custom_data`
(`CUSTOM_STATE_DATA SIZE=4`), and the home code checks them at or above
0xC000 and reads them with the codeset's bank paged in; on 48K, where
CODESET is ignored and `game_src/codeset_0/` is compiled into the main
program (#247; before it, D-32, the test defined the function in home
code), the same function, with the same source, reaches `game_state`
through the codeset assets structure datagen generates in home memory
(#289; before it, D-119, it reached `game_state` directly in a 48K-only
branch). U-loading-05 (`bindata`, D-119): home code writes a marker into
`game_state.custom_data` and calls a second codeset function
(`ld_cs_assets`, codeset 0), which reads through `all_codeset_assets` the
marker and the `num_btiles` of the home and banked assets and writes the
marker's complement and both counts back (checks 1-3, against
`home_assets` and `banked_assets`); then home code, with the codeset's
bank paged in on 128K, checks that `codeset_assets` points at a structure
whose `game_state`, `home_assets` and `banked_assets` are the engine's
(checks 4-6). Before #289 `bindata@48:sp1` failed to link
(`_all_codeset_assets` undefined: B-01 FAIL, U-loading-04 and -05
MISSING); with the structure generated but the startup assignment of
`codeset_assets` removed, checks 4-6 fail. The 128K variants are not listed
by address: the rule is that home code ends below 0xC000, which every
128K build checks: B-22 for the test code, `lowmemcheck` (B-16a) for the
engine and game data symbols, aliases of library code excluded since #258 (`_sprite_free`
is one: an alias of the SP1 library function linked after the home code,
§6.10, D-102; #300). Each case was shown
to fail under a mutated scratch copy aimed at it: loadertool not calling
the SUB, calling ORG instead of RUN_ADDRESS, loading at LOAD_ADDRESS + 1,
not decompressing, not swapping back (also built in the CI container), the
asm loader's stack inside the 0x5B00 SUB's area (U-loading-02), a `CLS`
after `LOAD "" SCREEN$` in the 128K BASIC loader (`U-loading-03.scr`),
`main()` not waiting for the key (U-loading-03), and datagen ignoring
`OFFSET`, ignoring `COMPRESS` or altering a byte (U-loading-04).

### 6.17 `gfx`

| ID | Pri | Kind | Test |
|---|---|---|---|
| U-gfx-01 | P1 | scn | the same scripted scenario on SP1 and JSP produces the same game-event sequence (§3.8) — detects backend differences such as D-19 (fixed by #234): the scenario walks the hero with an item and a harmful tile one cell to its right and one cell below it (where SP1's extra column and row are), without touching them |
| U-gfx-02 | P2 | scr | partly clipped sprites at the game-area edges, cell-aligned and at a pixel offset: the cells inside the clip rect are drawn and those outside are not, the same on SP1 and JSP (#303; JSP used to cull a sprite not wholly inside); the row under each aligned sprite stays blank in `DEFAULT_BG_ATTR` on both (#309; JSP inked it before v0.2.0, D-134) |
| U-gfx-03 | P2 | scr | `charset`: custom charset glyphs MIN..MAX render |
| U-gfx-04 | P2 | scr | `mono`: `COLOR MODE=MONO` attributes for the game area, btile removal and sprites |
| U-gfx-05 | P2 | scr | a sprite-free scene (btiles drawn, removed, clipped; text printed) gives an identical `.scr` on SP1 and JSP |
| U-gfx-06 | P2 | scn | `charset255`: `CUSTOM_CHARSET` with `RANGE` up to 255 does not hang in `init_program()` (D-20) |
| U-gfx-07 | P2 | scn | size queries (contract, `gfx.h`): `gfx_sprite_get_width/height` of the `Box` enemies, the hero and a bullet sprite give each backend's documented value, an allowed difference (#303): SP1 the graphic's cells plus its extra column and row, JSP the graphic's cells |
| U-gfx-08 | P2 | scn | position queries: after a move with a frame, `gfx_sprite_get_row/col` give y/8 and x/8, for the `Box` enemies (those partly outside the clip rect too) and the hero |
| U-gfx-09 | P2 | scr | `gfx_sprite_move_cell` with a frame draws the sprite at that cell and its position queries give the cell; a move off the screen with a NULL frame (`sprite_move_offscreen`) leaves the cell blank |
| U-gfx-10 | P2 | scr | print control codes 13 (CR), 16 (ink), 19 (bright) and 22 (AT) in a print context over a rect away from the origin: AT relative to the rect, ink and bright kept for later characters, CR to column 0 of the next row, a character past the rect's right edge not drawn |

As built (task 37, #160): `tests/units/gfx/game_src/gfx_tests.c`, in the
lockstep model of `map` (§6.8): the `USER_GAME_LOOP` hook runs a list of
phases and ends with a `HALT`, screen contents are read from screen memory
an iteration after they were drawn, checks go to per-case accumulators
reported through `rt` at the end. Screens are switched by the guest itself
(`game_state.warp_next_screen`, then `game_state_switch_to_next_screen()`,
which draws the new screen as a warp does), not by flow rules. Expected
values come from the game data and the docs: the 2x2 btile `Pat` (used by
`Screen01`), `PatH` (the same in the home dataset, drawn by the guest: a
home btile could not be a decoration of a dataset screen on 128K before D-57 was fixed in #203) and
the 16x16 sprite `Box` have pixel row k of cell n equal to
`0x81 | n << 5 | k << 1`, `Pat` a different attribute per cell; game area
and `DEFAULT_BG_ATTR` from the common `Game.gdata`; text in the ROM font
(SP1 and JSP map characters 32-127 to it); custom glyphs from the formula
the `.ch8` files were made with. Variants as in §6.1: `full` (48:sp1,
48:jsp, 128:jsp), `mono` (48:sp1, 48:jsp), `charset` and `charset255`
(48:sp1).

- U-gfx-05 (`full`): `Screen01` with `Pat` drawn by the map, a second
  `Pat` removed with `btile_remove`, `PatH` drawn with `btile_draw` across
  the top, left, right and bottom game-area edges, and a text printed with
  a print context over `full_screen` on row 22; every cell of these (and
  an empty spot) is checked in the guest: drawn cells inside the game area,
  blank `DEFAULT_BG_ATTR` cells for the removed btile and the clipped-off
  parts, ROM glyph and attribute for each character. Then a paused capture
  (`capture.jds`), **U-gfx-05.scr**, compared with `ref/U-gfx-05.scr`, one
  file for all three targets. The hero is on the screen (placed at
  (120,96) with a frame, D-08) and masked by its `.pos`, so the scene is
  free of sprites only in what is compared. The reference was made with
  `make test-update-refs` from the 48:sp1 run of builds in the CI
  container, in which the guest checks of U-gfx-05 passed; the cells the
  guest does not check (lives area, item, HARMFUL tile, the rest blank)
  were checked by eye on its PNG against the game data. A JSP capture that
  equals it is therefore right where the guest checks and equal to SP1
  elsewhere; both backends being wrong the same way is left possible only
  outside the checked cells, where it would have to be wrong in the
  reference too. The three captures (host and container builds) are
  byte-identical even unmasked. The print context is at the screen origin,
  so D-42 (JSP printed at absolute coordinates, fixed by #183), owned by
  U-map-05, is not exercised here.
- U-gfx-02 (`full`) is checked in the guest, not with per-backend `scr`
  captures (deviation, as U-btile-02): `Screen02` has six still `Box`
  enemies (one frame, DX=DY=0, `INK_YELLOW`) at aligned positions, four
  across the top, bottom, left and right game-area edges and two wholly
  inside in opposite corners; each enemy's 2x2 cells are compared with the
  sprite definition. Two more (#304 review), `ERS` at (236,108) and `EBS`
  at (196,164), cross the right and the bottom edge at a pixel offset of
  (4,4), so each covers 3x3 cells; each cell is compared with `Box`'s
  pixel rows shifted by 4 and 4 (`cells_shifted()`). Both backends show the cells inside the game area
  (pixel rows of `Box`, attribute `DEFAULT_BG_ATTR` with the ink replaced)
  and leave those outside blank in `DEFAULT_BG_ATTR` (contract, `gfx.h`).
  Until #303 JSP culled a sprite that was not wholly inside the clip
  rectangle (option B of doc/obsolete/ADDING-JSP-SPRITES.md 3.7) and the case
  expected that on JSP; since #303 `gfx_jsp_move_sprite_clipped()` gives
  the sprite its clip rect (`jsp_sprite_set_clip`) and JSP clips per cell,
  and the same expectation holds for both. With the #303 change reverted on
  a scratch copy, U-gfx-02 fails on 48:jsp (14 checks, the first 73: the
  cell of the enemy across the top edge inside the game area, not drawn;
  6 of them are `ERS` and `EBS`, which the old bounding-box test, blind to
  the pixel offset, took as inside: drawn unclipped, their third column or
  row shows outside the game area) and so does U-gfx-08 (6 checks: a culled sprite keeps the position it
  had, here the pool's 0,0). The extra column and row of SP1 sprites (§3.8) were
  not checked: their attributes differed between backends until JSP
  v0.2.0 (#307), which no longer inks the row under a vertically aligned
  sprite (D-134). Since #309 the cells of the row under each aligned
  enemy that are inside the game area (`ET`, `EL`, `ER`, `EI1`: 6 cells;
  `EB` and `EI2` have it outside) are checked blank in `DEFAULT_BG_ATTR`
  on both backends (checks 120-131), so a return of D-134 fails U-gfx-02
  (and U-gfx-04, which runs the same checks); the column right of an
  aligned enemy is still not checked. With `external/jsp` at the
  pre-v0.2.0 gitlink 2b2b047 on a scratch copy, U-gfx-02 fails on 48:jsp
  (6 checks, the first 120: `ET`'s row under, inked) and passes on
  48:sp1; at JSP v0.2.0 it passes on both.
- U-gfx-07 to U-gfx-10 (`full`, #304) test the contract written in
  `engine/include/rage1/gfx.h`, one clause each, on `Screen02` after
  U-gfx-02. U-gfx-07: `gfx_sprite_get_width/height` of the six `Box`
  enemies (2x2), the hero (2x2) and bullet 0 (1x1) are the graphic's
  cells plus 1 on SP1 (its extra column and row) and plus 0 on JSP: the
  owner's decision in #303 keeps this backend difference, so the case
  checks each backend's documented value, not equal values; a scratch
  copy whose SP1 macros return the graphic size fails it on 48:sp1 (all
  16 checks).
  U-gfx-08: `gfx_sprite_get_row/col` of the enemies (in `.gdata` order)
  and the hero are y/8 and x/8 of their positions. U-gfx-09: bullet 0
  (no bullet is active) is moved with `gfx_sprite_move_cell(..., 10, 5)`
  and the frame of `Bullet01`: in the next iteration cell (10,5) shows
  `Bullet01`'s pixel rows in `DEFAULT_BG_ATTR` (the bullet has no colour)
  and the position queries give (10,5); then `sprite_move_offscreen()`
  (NULL frame) and in the next iteration the cell is blank again.
  U-gfx-10: a context over the 3x2 rect at (22,16) with `TEXT_ATTR`,
  positioned with `gfx_print_set_pos` (SP1 needs it: the contract),
  prints `16 2`, `A`, `13`, `19 1`, `B`, `22 1 2`, `CD`: `A` at (22,16) in
  ink 2, `B` at (23,16) and `C` at (23,18) in ink 2 and bright, and (23,19)
  blank (`D` is past the right edge). Without the `gfx_print_set_pos` call
  the case failed on 48:sp1 (`GFX_PRINT_CTX_INIT` leaves SP1's cell
  pointer unset), which is why the contract requires it.
  Clauses not tested in tier U, with the reason: a sprite that cannot be
  created (a debug build stops at `PANIC_SPRITE_IS_NULL`, and the guard
  ends the run; the JSP limit of 16 is T-datagen-18); a NULL frame at a
  visible position and the position queries after a NULL-frame move (an
  allowed difference, the engine passes a NULL frame only to move off the
  screen, which U-gfx-09 tests); `gfx_sprite_set_threshold`,
  `GFX_PSS_INVALIDATE` and `gfx_init`'s `bg_char` (SP1 mechanisms JSP
  ignores; the engine passes `' '`, blank on both); printing without
  `gfx_print_set_pos`, a NULL clip rect and other print control codes (not
  part of the contract); `gfx_clear_rect` with a tile other than `' '`
  (an allowed difference in indexes never registered, `gfx.h`: until JSP
  v0.2.0 (#307) JSP drew the ROM glyph and ignored registered tiles;
  since then both take the tile from the tile table. The contract
  requires `' '` or a registered index; RAGE1 always passes `' '`). `gfx_clear_rect` with `' '`,
  `gfx_invalidate`, `gfx_update` and `gfx_tile_put` are used by every
  screen draw and checked through U-gfx-05 (with the ROM font);
  `gfx_tile_register` by U-gfx-03 and U-gfx-06.
- U-gfx-01 (`full`, run last): after U-gfx-02 the guest goes back to
  `Screen01` and walks the hero with keys (test.jds presses those the guest
  writes into `gfx_keys`): down at x 64 past the item one column to its
  right, right at y 136 past the `HARMFUL` cell one row below it, then onto
  the item and onto the `HARMFUL` cell; each walk ends at a coordinate 15 px
  past the first touch. The guest writes the game-event trace with
  `rt_event` (`EV 0 <step>` at each walk, `EV <game_events> <lives>` in
  every iteration with events) and `postcheck.sh` compares it with
  `ref/U-gfx-01.ev`, written by hand from the data (no event while walking
  past; `E_ITEM_WAS_GRABBED` with 3 lives on the item, `E_HERO_DIED` with 2
  on the tile). JSP gives it on 48:jsp and 128:jsp; SP1 grabs the item and
  dies while walking past (`EV 0 1, EV 4 3, EV 0 2, EV 16 2, ...`):
  XFAIL D-19 on 48:sp1 (reproduced) until #234, which takes the hero's
  tile-check footprint from its pixel size (`HERO_SPRITE_HEIGHT >> 3` ×
  `HERO_SPRITE_WIDTH >> 3` cells) instead of the backend's sprite size;
  since then it passes on all three targets. No verdict counts iterations or
  frames: walks end on positions, and the trace has no timing.
- U-gfx-04 (`mono`, `COLOR MODE=MONO GAMEAREA_ATTR=INK_WHITE|PAPER_BLUE`):
  the same scene and enemy checks, with `GAMEAREA_ATTR` expected for the
  cells of map and guest-drawn btiles, `DEFAULT_BG_ATTR` for removed and
  empty cells (the background the map draw clears to) and the sprite
  colour unchanged by mono (DATAGEN.md gives `COLOR` for map btiles only).
- U-gfx-03 (`charset`, `CUSTOM_CHARSET` `RANGE=32-90`; a later start
  read the wrong glyphs, D-25, fixed by #240, owned by T-datagen-09): characters 32-127
  printed through a print context, 32 per row; 32-90 show their custom
  glyph (32 blank), 91-127 the ROM font.
- U-gfx-06 (`charset255`, alone in its variant): `RANGE=32-255` needs a
  1792-byte font file, not a 768-byte CH8 one (datagen reads
  `(MAX - MIN + 1) * 8` bytes from the start of the file); the guest puts
  characters 33, 127, 128, 200, 254 and 255 with `gfx_tile_put` and checks
  their glyphs. `init_custom_charset()` never returns (the script logs
  "init_custom_charset entered" and never "game started"), so the run ends
  at the frame bound with the case unreported: XFAIL D-20 by the §3.3 rule
  for a case alone in its variant, and `B-02@charset255` XFAIL D-20 (SDCC:
  "comparison is always true due to limited range of data type"). With the
  loop counter made 16-bit on a scratch copy both turn XPASS. Fixed by
  #235 (the loop counter is now 16-bit): both XFAILs removed, both cases
  pass.

Each case was shown to fail on a mutated scratch copy of the engine
(U-gfx-05 and U-gfx-05.scr in a CI-container build). On 128:jsp the
program leaves plenty of room: `_sprite_free` (an alias of the JSP
library's `_jsp_sprite_free`, linked after the home code, §6.10, D-102: the
top of home code is below it) at 0xB33D in the container build, 0xB25F with
the host's z88dk; with U-gfx-07 to U-gfx-10 and the offset sprites of
U-gfx-02 (#304) at 0xB806 with the host's z88dk (container build not
measured).

### 6.18 `themes`

What a game needs for colour themes chosen while it runs (`doc/design/COLOUR-THEMES.md`).

| ID | Pri | Kind | Test |
|---|---|---|---|
| U-themes-01 | P1 | rt | with `COLOR MODE=FULL RUNTIME_MONO=1`, `game_state.default_mono_attr` is 0 at the start and all that a screen draws has its own attributes: obstacles, a decoration, an item, a crumb and the lives |
| U-themes-02 | P1 | rt | with an attribute in the variable, all of them, and the inventory, are drawn again in that one, with the same pixels; an empty cell keeps `DEFAULT_BG_ATTR` |
| U-themes-03 | P1 | rt | with 0 again, their own attributes |
| U-themes-04 | P1 | rt | a second game keeps the attribute that the first one left |
| U-themes-05 | P1 | rt | an animated BTILE has the one attribute in its two frames, for 60 iterations |
| U-themes-06 | P1 | rt | `USER_CELLS_LOADED`: called once for the first draw of the first screen, with the number of the screen and of its cells, and the cells as they are in the game; the cells of the same drawing are the same one, and there is none where nothing is drawn nor where a BTILE is. When it runs nothing is drawn yet, and bank 0 is paged in. The function inverts all of them but one, which is in two places: so is the screen, and the BTILEs are as always |
| U-themes-07 | P1 | rt | another draw of the screen, with nothing changed: the cells are again as in the game |
| U-themes-08 | P1 | rt | a screen with 256 different cells, the most: there are 256, not 0, and all are changed |

As built: `tests/units/themes/game_src/themes_tests.c`. The guest reads the pixels and the
attributes from the screen memory, an iteration after they were drawn, and compares them with a
table made from the game data. Variants `btile` (`SCREEN_STORE BTILE`, no animated BTILE in the
game, so `btile_draw()` is the short one) and `cellmap` (`CELLMAP`, and an animated BTILE, so
`btile_draw_frame()` is used) have cases 01 to 05; `cells`, only on the ZX 128, 06 to 08.
On the CPC 6128 the function is tested by C-colour_themes-cpc6128-dark (§7a).

Each case was shown to fail on a copy with a fault: the attribute of the cell in place of
`GAMEAREA_CELL_ATTR()` in `btile_draw()` (02, 04), in `btile_draw_frame()` (02, 04, 05) and in
`cell_map_draw()`, on the ZX 48 and on the ZX 128 (02, 04); the variable set to 0 by
`game_state_reset_initial()` (04); the number of cells from the 8-bit counter of the loader (08);
`cell_map_loaded_cell_at()` without the high byte of the number (06, 07); the function not
called, or called before the cells are loaded (06, 07, 08); and the function called after the
cells are drawn, or with the bank of the cells still paged in (06, 07). C-colour_themes-cpc6128-dark fails if
the function is not called and if it does not leave the picture out, and
C-colour_themes-cpc6128-again if a game does not load its dataset again. With 0 taken as an attribute
and not as "each its own", 01 and 03 fail.

---

## 6a. Tier U on the CPC — programs under z88dk-ticks

Epic #120 decision D8 (#366): the CPC side of tier U. Caprice32 has no
scripted debugger and only typed keys (§7a), so a CPC program is not driven
by a script: it runs in `z88dk-ticks` (z88dk's Z80 simulator: exact
T-states, no display, no CPC hardware), computes its verdicts itself and
reports them as `rt` lines (§3.5), as JSP's own CPC tests do. Run by
`tests/lib/run-cpc-units.sh` (`make test-cpc-units [ONLY=prog,...]
[FULL=1]`, part of `make test`); IDs `UC-<program>-nn`.

### 6a.1 Harness

- **Programs.** `tests/cpcunits/<program>/` has the layout of a tier U
  program (§3.1): `game_config.extra`, `game_src/`, `variants/<v>/`,
  `test.conf` and `ref/`, and no script. `tests/lib/stage.sh` stages it on
  the tier U base game (`tests/units/common/`, whose menu needs no input)
  for the targets `cpc464:mono` and `cpc464:m1`: the `ZX_TARGET` line
  becomes `PLATFORM cpc464`, with `SPRITE_ENGINE JSP` and `CPC_MODE 1_MONO`
  or `1`. `test.conf` as in tier U (`VARIANTS`, `PRIMARY`, `CASES_<v>`,
  `XFAIL`; `FRAMES` is the bound in CPC frames).
- **Build.** `make build-cpc464-ticks target_game=<staged game>
  RAGE1_DEBUG=1` (CASE `B-01`) builds the game as `build-cpc464` does
  (same sources, flags and memory map) and links it with
  `tests/lib/cpc/ticks_crt0.asm` instead of z88dk's CPC startup
  (`Makefile-cpc-flat` target `ticks`: `ticks.bin`, `ticks.map`, no disc).
  That startup calls no firmware (there is none): it sets the stack, runs
  the C init and calls `main()`; a call to the clib's firmware interposer
  sets `ticks_fw_called` and stops the program.
- **Run.** `z88dk-ticks -l <origin> -int 13312 -end ticks_exit -counter
  FRAMES*79872 -output ram.bin ticks.bin`: the whole engine runs (init,
  menu, first screen, game loop) with an IM 1 interrupt every 13312
  T-states, 6 per CPC frame of 79872 T-states (the Z80 at 4 MHz; the CPC's
  wait states are not modelled, so code runs faster than on a CPC). IN
  returns 0xFF (no key pressed), OUT reaches nothing (mode, palette and
  border are not kept), the lower ROM is RAM (the font the engine copies
  from 0x3800 is what the binary holds there), the screen at 0xC000 is
  plain RAM.
- **Output.** On the CPC the `rt` library (§3.5) writes its lines into
  the 2 KB buffer `rt_out` instead of a port; `rt_done()` writes `END` and
  jumps to `ticks_exit`, where z88dk-ticks stops and dumps the RAM and
  the registers. `tests/lib/cpc/ticksout.pl` takes the lines from the dump
  (`magic.out`) and reports the run case `UC-<program>-00`: PASS if the
  program stopped at `ticks_exit` after `END`, called no firmware entry
  and its output fit the buffer; otherwise FAIL with the reasons (the PC
  where it stopped: the `FRAMES` bound was reached).
- **Screen hashes.** `rt_hash(id, h)` (CPC only) writes `HASH <id> <8 hex
  digits>`: the guest's 32-bit FNV-1a of the 16K of screen memory at a
  point it chooses. The runner compares it with
  `ref/<id>@<variant>@<target>.hash` (target written `cpc464-mono`) and
  reports `CASE <id>`; `make test-update-refs ONLY=<id>` writes the
  references (review them: a hash shows nothing, so check the case's
  pixel cases pass first). A hash must not cover text: the font depends on
  the code layout under z88dk-ticks. The references were made with the
  development host's z88dk (#366); whether the pinned container's z88dk
  gives the same hashes is not known yet (it must first build the CPC
  side, #383).
- Every run's files are in
  `tests/results/cpcunits/<program>/<variant>@<target>/` (`build.log`,
  `ticks.bin`, `ticks.map`, `features.h`, `ticks.out`, `ram.bin`,
  `magic.out`, `*.cases`), and the accounting is tier U's (§3.3,
  `tl_account`).
- **Feasibility** (checked for #366): z88dk-ticks runs a whole RAGE1 game,
  with its interrupts, through its first game-loop iterations, which read
  no key. It cannot play one (no CPC keyboard to press, D18), and it sees
  no OUT: no AY writes (so task 4.4's register check needs the guest to
  record them itself), no mode, palette or CRTC (§7a covers those).

| Program | Variants @ targets | Primary |
|---|---|---|
| `gfx` | `base`@cpc464:mono, `pens`@cpc464:mono, `pensnofont`@cpc464:mono, `fast`@cpc464:mono, `fastpens`@cpc464:mono, `second`@cpc464:mono, `fastsecond`@cpc464:mono, `moved`@cpc464:m1, `nofont`@cpc464:m1 | all |
| `core` | `base`@cpc464:mono | `base`@cpc464:mono |
| `tracker` | `arkos2`@cpc464:mono, `vortex2`@cpc464:mono | both |

### 6a.2 `gfx`

The JSP gfx backend on the CPC (`engine/src/gfx_jsp.c`, `rage1/gfx_jsp.h`),
checked in the guest from the screen memory: the expected pixels come from
the tile, sprite or glyph data and the CPC mode 1 layout (80 bytes per cell
row, pixel lines 0x800 apart, 4 pixels per byte), not from the backend's
code. `base` is `CPC_MODE 1_MONO` with the game at the CPC screen's cell
0,0; `pens` is `base` with a `CPC_PALETTE` (#514); `fast` and `fastpens` are
`base` and `pens` with `CPC_FAST_SPRITES 1` (#521); `second` and `fastsecond` are
`pens` and `fastpens` with `CPC_SPRITE_SECOND_PEN 1`; `moved` is `CPC_MODE 1` (4 colours) with `CPC_SCREEN_POSITION TOP=1
LEFT=4` (#347), so the game's cell (r, c) is the CPC cell (r + 1, c + 4);
`nofont` is `moved`, and `pensnofont` is `pens`, with `CPC_ROM_FONT 0` (#518).
UC-gfx-01..03, 05 and 06 run in `USER_INIT` on the blank screen `gfx_init()` leaves,
UC-gfx-04 in the second game-loop iteration (`USER_GAME_LOOP`): the first
one draws the screen at its end (`check_loop_flags()`).

| ID | Pri | Test |
|---|---|---|
| UC-gfx-00 | P1 | the run: from `start` to `rt_done()` (in the second game-loop iteration) within `FRAMES`, no firmware call, output fits |
| UC-gfx-01 | P1 | cell mapping: `gfx_tile_put()` of a tile (a graphic pointer) at the game's 4 corner cells and one in the middle draws it at its CPC cell, pixel by pixel, and leaves the 4 cells around blank (also the ones outside the game's 32x24); a blank tile clears them again |
| UC-gfx-02 | P1 | pixel mapping: the bullet sprite moved by `gfx_sprite_move_pixel()` from a base position by every x offset 0..8, with y offsets 0, 3 and 7, shows the base position's pens moved by the offset in a 24x24 window; at a base by the right edge of a 32x24 clip rect, the pixels at game x >= 256 stay blank (clipped cells); a NULL frame hides it; `fast` and `fastpens`: a moved sprite waits, marked as moved, for the redraw (JSP has the option), and is drawn without the redraw of cells |
| UC-gfx-03 | P1 | font and text: the glyph `gfx_init()` registers for each character 33..127 has the pixels of the 8 bytes at 0x3800 + 8 ch in the text pens (ink where set, paper where clear: #344, #353's mode 1 expansion); `gfx_print_string()` in a 10x3 rect draws each character's glyph at its cell, with 22 r c (AT), 13 (next row), 16 n (read, ignored on CPC) and a character past the rect's edge not drawn; `nofont` and `pensnofont`: every glyph is blank |
| UC-gfx-04 | P2 | screen hash of the first screen (the `Wall1x1` obstacle, the hero, the 3 lives), against `ref/UC-gfx-04@<variant>@<target>.hash`; `nofont`'s is that of `moved`, `pensnofont`'s that of `pens`, `fast`'s, `fastpens`'s, `second`'s and `fastsecond`'s that of `base` |
| UC-gfx-05 | P1 | `pens`, `pensnofont`, `fastpens`, `second` and `fastsecond` only (#514): `gfx_sprite_set_color()` draws the bullet sprite in the pen of a colour of `CPC_PALETTE`, in the nearest one, never pen 0, for others, with the same pixels, a tile in its cells staying in pen 1; a sprite whose colour was never set is in pen 1 |
| UC-gfx-06 | P1 | `second` and `fastsecond` only: a sprite with the four kinds of pixel (mask and graphic set or clear) over a tile of pen 1 shows the tile, pen 0, the pen of its colour and `jsp_mono_second_pen`, for its pens 1 to 3, the second pens 0 to 3 and four places to the pixel; the second pen is 1 at the start |

### 6a.3 `core`

The 50 Hz timer and the CPC interrupt handler (`engine/src/interrupts.c`,
`engine/src/cpc/rage1_cpc_isr_body.inc`), and the collision and coordinate
helpers at the CPC's 16-bit pixel coordinates (decision D3; on the ZX they
are 8-bit), and the flow action `CPC_SET_INK` (#438). All in `USER_INIT`
but UC-core-05 to UC-core-07, in the first game-loop iteration; the run ends in the second game-loop
iteration, after the first one has waited for its next frame (HALTs until
the interrupt handler advances it).

| ID | Pri | Test |
|---|---|---|
| UC-core-00 | P1 | the run, as UC-gfx-00 |
| UC-core-01 | P1 | `do_timer_tick()`: +1 frame and tick per call; frame 50, second 60 and minute 60 roll over; the 32-bit tick count carries across its bytes |
| UC-core-02 | P1 | the IM 1 handler under real interrupts (one per HALT): 60 interrupts are 10 frame ticks; one at a time the divide-by-six counter advances mod 6 and the tick comes when it wraps; with `isr_busy` set the frame ticks are dropped and the counter still turns; then ticks come again |
| UC-core-03 | P1 | `collision_check()` truth table (as U-collision-01: at least 5 px of overlap on both axes, both argument orders) at x 100, 248 (across 255/256) and 303 (the screen's right edge); an 8x8 box 5 and 4 px into a 16x16 one across x 256, and at x 0 (where an 8-bit x would wrap to) no collision; `collision_check_hero()` (#523) gives the same with the hero in the place of the first box, and both give no collision with boxes 1 and 2 px wide or high at x 0 or y 0 far from the other box (#519; `xmax` or `ymax` 0 and 1, where a subtraction of the tolerance would wrap) |
| UC-core-04 | P1 | `pixel_to_cell_coord()` over x 0..319, `cell_to_pixel_coord()` over cells 0..39 and their round trip; `hotzone_is_inside()` on a hotzone across x 255/256 and one at the right edge (319), not at the 8-bit wrapped x |
| UC-core-05 | P2 | the flow action `CPC_SET_INK` (#433) through a `GAME_LOOP` rule of Screen01 (`game_data/flow/Ink.gdata`: `PEN=1 FW=1`, `PEN=BORDER FW=BRIGHT_GREEN`, then `SET_USER_FLAG 0x01`; pen 3 until #441, which made a pen the `CPC_MODE` does not have, here `1_MONO`'s 0 and 1, a datagen error), checked in the first game-loop iteration, after the rules: the action table's `CPC_SET_INK` entry is `do_rule_action_cpc_set_ink()`, the rule's actions hold gate array pen 1 with ink 0x04 (firmware colour 1) and pen 16 (the border) with ink 0x12 (firmware colour 18, `BRIGHT_GREEN` in the default `CPC_COLOR_MAP`), and user flag 0x01 is set (the rule ran to its end). The inks on the gate array are not checked: z88dk-ticks keeps no OUT; tier C does (`C-palette_cpc-*`). Added for T-cov-01 (#438) |
| UC-core-06 | P1 | an active enemy of the initial screen (`game_data/map/Screen01.gdata`), whose `x`, `y`, `xmax` and `ymax` are still 0 in the first game-loop iteration, does not hit the hero, far from it: 3 lives after `check_collisions()` and after one more `collision_check_hero_with_sprites()` (#519; fails with the engine of `RELEASE_0_7_0`) |
| UC-core-07 | P1 | an active enemy of the initial screen that is over the hero's start when the game starts, as the last game can leave it (`USER_INIT` puts it there), does not hit the hero in the first game-loop iteration: 3 lives after `check_collisions()` (#545) |

### 6a.4 `tracker`

The music tick of the CPC AY backend (`tracker_do_periodic_tasks()`,
`engine/src/audio_cpc_ay_arkos2.c`, `engine/banked_code/audio/audio_zx_ay_vortex2.c`)
with the Arkos2 player (`arkos2`, the song of `games/minimal_audio_cpc`) and
the Vortex2 one (`vortex2`, the song of `games/minimal_vortex2_cpc`). Both
players use SP as a data pointer (`ld sp,hl` / `pop`) while they read the
song; the CPC's 50 Hz tick runs with interrupts enabled, so the tick keeps
them off around the player call (#421). The cases call the tick from
`USER_INIT` with interrupts on (the 50 Hz tick of the handler does not play
meanwhile), so most of the z88dk-ticks interrupts land in the player: without
the guard they push their return address into the song. The cpc-banked
(6128) path, the same source in bank 4 with a plain `di`/`ei`, is not
covered: z88dk-ticks runs cpc-flat builds only.

| ID | Pri | Test |
|---|---|---|
| UC-tracker-00 | P1 | the run, as UC-gfx-00 |
| UC-tracker-01 | P1 | 3000 music ticks with interrupts on: the 50 Hz timer advances meanwhile (interrupts taken between the ticks; z88dk-ticks drops an interrupt raised while they are off, so with the guard 3 or 4 frame ticks pass, without it 18 to 65), the song (all its bytes) is unchanged, interrupts are on and the nesting level 0 afterwards |
| UC-tracker-02 | P1 | a music tick called with interrupts off (`intrinsic_di_if_needed()`) leaves them off and the nesting level at 1; called with them on, leaves them on and the level at 0 |

---

## 7. Tier I — integration tests

Each game in `games/` is run as shipped: no `RAGE1_DEBUG` (so the panic
guard is inactive; the other standard guards apply) and no test code linked
in. Scripts read game state through the generated offsets and take
verdicts and `EV` traces at home-memory engine functions (§3.8). Each
scenario's verdict rule is an `on execute` of the point that ends it,
defined per scenario (§3.8): the game's own GAME_END/GAME_OVER function for
win/lose scenarios, otherwise the scenario's last expected event. The harness is described in §3.10. Start sequences are in
Appendix B. Gameplay captures are taken while paused (§3.6). One game
per directory; parity scenarios compare each game's trace with the shared
checked-in reference.

| ID | Pri | Test |
|---|---|---|
| I-&lt;game&gt;-boot | P1 | every game boots to gameplay: `run_main_game_loop` reached within its frame bound, guards clean, `.scr` of the first gameplay screen (§3.8) (replaces `tests/00regression/minimal`; `tests/00regression/` removed by task 10, #133); `sub_bufs_*` with their loading key presses |
| I-&lt;game&gt;-menu | P2 | `default`, `default_jsp`, `monochrome`, `vortex2`: `.scr` of loading screen, menu, intro; menu options 2 (Kempston), 3 (Sinclair) and 4 (redefine, default/default_jsp only) lead to a playable game: `run_main_game_loop` reached and the hero moves under the selected controller |
| I-minimal-release | P2 | the release build of `minimal` (no DEBUG_AREA, §4.1) boots to gameplay |
| I-tutorial-boot, I-tutorial-zx128-boot | P1 | `games/tutorial`, the tutorial's example game (#462), boots to gameplay through its menu and intro (`tests/integration/shared/tutorial/tutorial-start.jds`: X at each `in_wait_key`), as I-&lt;game&gt;-boot: as built for 48K (its declared platform), and for the 128K through its `zx128/` overlay (`PLATFORM=zx128` in `test.conf`, #462: datasets, AY music, codeset 0); the first gameplay screen is the same on both |
| I-tutorial-floor | P1 | `games/tutorial` (#510): Marcos, whose `COLOR` is `INK_WHITE`, walks from his start in the Bedroom to (88,88), over a `Floor` BTile whose empty cells are `INK_BLACK \| PAPER_BLACK`; 20 frames after he stops, those two cells under him are white on black (`0x07`; black on black, so Marcos vanished in them, before #510), and the screen equals the reference compared unmasked (no `.pos`), the hero's cells included |
| I-default-win | P1 | scripted play-through of `default` to the end: all items, all enemies, END_OF_GAME hotzone → game end → back to menu; flags and counters asserted along the way. Uses state-driven waits to route around enemies; if that proves fragile, it may declare `MUTATES=1` and keep the hero immune. As built (#163): `MUTATES=1`, `hero_handle_hit` returns at once (the diagonal ghosts cover the whole game area, no route avoids them); the hero hunts the 6 enemies and walks a fixed route of waypoints. Cases `I-default-win` (end through `my_game_end_screen` with `F_GAME_END`, all items, all enemies, then the menu), `-kills` (killed + alive = 6, kills grow by 1, the flag iff 6), `-items` (the flag iff items 0x0003; `ExitGame` active, `Wall1`/`Wall2` gone and user flag 0x02 one iteration later), `-exit` (with all items and 2 enemies alive, 20 iterations over `ExitGame` do not end the game), `-screens` (5 warps land on their `DEST_*`; leaving Screen03 enables `HiddenTree` and adds 3 to flow var 0 on entering Screen01). Lives are not asserted: Screen03 is entered only once `game_time` ≥ 10, so its `GAME_TIME_LESS_THAN 10` rule, the only one that gives lives (since #539), never fires on either toolchain (#199). Found D-101 (#214): on the pinned container build the game freezes on the way (route step 15). Case `I-default-win-isr` is the freeze probe (no ISR entry for 100 frames while the loop runs); on a correct build it and the five cases it blocks fail and are listed XFAIL #214 (they XPASS once D-101 is fixed). A #199 probe in the guest (`hero_animate_and_move`, called only after `do_hero_actions`' per-frame guard, running again in an already handled `current_time.frame` in more than 1 of 20 calls: 334 of 1945 on the host, at most 1 of ~2000 on correct builds) marks builds with the miscompile, which never freeze: there the script reports those six cases SKIP #199, which overrides the XFAIL listing (§3.10). `I-default-win-probe` reports the probe itself and is always judged (a run whose cases are all SKIP fails). Since #214 (the game loop halts until the next frame when an iteration did not cross one) the six cases PASS on container builds and the XFAIL entries are gone; the loop runs about one iteration per frame, so the host's miscompiled guard rarely repeats a frame either (host: 2 of 1948 calls), the probe judges host builds correct, and their six cases PASS too. The repeat probes of `I-default-trace`, `I-default_jsp-trace` and `I-monochrome-screens` behave the same. Since #199 (the engine workaround of D-54) the host's guard is compiled right as well, and a probe that finds more than 1 repeat in 20 FAILs as a D-54 regression; with one iteration per frame these repeat probes would hardly catch one, so the regression check that counts is P-01's D-54 probe (§8), which checks the value the guard stores. Since #197 (LINEAR enemies stop at their bounds, D-55) Screen01's Ghost3 never leaves the area under the trees and rocks of rows 10-11: the hunt from the lane y=46 (bullets reach that area only through the gap between Tree2 and Rock1) never ended on the host build; the route hunts it from the bottom lane y=160, down and back up the free column x=70 |
| I-default-lose | P1 | lose all lives → game over → menu → start again; second game state equals the first. As built (#163): game 1 walks over the 4 crumbs (state to reset), then chases Screen02's ghost until 3 deaths; after each death lives − 1, hero at (20,20), ghost at (50,108); the 3rd sets `F_GAME_OVER` and ends through `my_game_over_screen`; the second `run_main_game_loop` entry still sees `F_GAME_OVER`; at the second `check_flow_rules` hit of each game 17 values must be equal (lives, game and user flags, items, killed, alive, screen, hero position and flags, bullets, first enemy's position, crumb counter, flow var 0, two sums over 36 bytes of asset states); `game_time` is not compared (#199). D-37 not reproduced (no hang, correct second game) |
| I-default_jsp-win, I-default_jsp-lose | P1 | `I-default-win` and `I-default-lose` on JSP: the same scripts and cases on `default_jsp` (`default` with `SPRITE_ENGINE JSP`), so a play-through to the end and a lost game run on JSP too. As built (#305): `tests/integration/default_jsp-win` and `default_jsp-lose` hold copies of the `default` scripts with the case IDs renamed (tier I has no way to share a scenario but `SHARED=`, which would move the `default` scripts); the frame bounds are unchanged: the pinned container build ends the win at frame 4315 of 12000 and the lose verdict at 2629 of 6000 (host build: 4393, 2639), the #199 probe finds 0 repeats in about 2120 calls. Both PASS on host and container builds. Screen captures added by #306 (the `default` pair has none): case `I-default_jsp-win.scr`, three paused captures (`capture.jds`) — `.1` right after the first warp (Screen01 as first drawn, the hero and three ghosts), `.2` on Screen03 at the first iteration of the Ghost2 hunt with 3 bullets in flight (on Screen01 every bullet hits its ghost within the iteration it is fired in, so none is ever in flight there; Screen03's animated Fire and Clock masked by `.pos` `BTILE` lines), `.3` the win screen, frozen in `my_game_end_screen`'s `in_wait_nokey`; and `I-default_jsp-lose.scr`, the lose screen, the same way. At each pause the drive keys are released and steering and hunting stopped, restored once `cap_count` moves (the route waits meanwhile); `drive.jds`'s `in_wait_key` key is held back (`drv_wk`) so that the end screens stay up until the capture resumes them. The references are JSP's own (pinned container build). As made by #306, each was compared with the same capture of `default` (a scratch copy of these scripts, not committed): `.3` and the lose screen were identical; `.1` differed only in r3c9..r3c10, the row under a vertically aligned ghost, which JSP inked (D-134, masked: the JSP mask then always took `rows+1` rows); `.2` differed only inside the masks (the hero and bullets at other positions: the backends' timing differs) and in the animated Clock. #307 (JSP v0.2.0, D-134 fixed, the JSP mask narrowed to the rows drawn, §3.8) regenerated the `I-default_jsp-win` references from the container build: against the #306 ones `.1` differs only in r3c9..r3c10, attribute 0x02 → 0x07 (SP1's), pixels identical, which the new mask makes `I-default_jsp-win.scr` fail with the old reference ("capture 1: 2 cells differ, first r3c9"); `.3` is identical; `.2` differs only inside both masks (the hero, a ghost and the three bullets at other positions, and the animated btiles: JSP v0.2.0 is faster, P-01 −14 %); the `.pos` of `.1` and `.3` differ only in parked bullets. The lose reference is unchanged (it passes with the new mask). With the pairing of sprite slots (§3.8) a sprite left undrawn fails them: the JSP pool one short (`jsp_sprite_pool_init( _sprite_pool, GFX_JSP_MAX_SPRITES - 1 )`), which leaves Screen01's Ghost1 without a sprite, passed every case before (#305's review, and the three captures with the old `scrcmp.pl`) and fails `I-default_jsp-win.scr` (captures 1 and 3: "sprite 1 NULL in the capture only"); the lose screen cannot see it (Screen02 has one enemy, the pool is not exhausted there) |
| I-get_weapon-knife | P1 | cannot shoot before the Knife is grabbed, can afterwards. As built (#163): SPACE pulsed (4 frames down, 6 up) all along; at least 6 pulses before the grab give no shot (an increase of `active_bullets` between `check_flow_rules` hits) with `F_HERO_CAN_SHOOT` clear; `F_HERO_CAN_SHOOT` is set at the iteration after `inventory_add_item`, and a shot follows |
| I-damage_mode-health | P1 | health display updates, immunity, death at 0 health. As built (#163): the hero chases the ghost (also while immune) until it dies: hits 1-4 take health 10 → 2 by 2 with `F_HERO_IMMUNE` set and `immunity_timer` 100; at every iteration `F_HERO_IMMUNE` iff the timer is not 0; no hit while immune although the hero overlaps the ghost then; hit 5 takes a life and resets health to 10, hero and ghost; `my_hero_display_health` runs at the start and after each hit with the new health, and character cells 3-5 of row 0 show its 3 digits (pixel bytes against `cinema.ch8`, in the guest) |
| I-crumbs-all | P2 | all crumbs collected, counter matches. As built (#163): each `crumb_was_grabbed` is for type 0 with the hero over a different one of the 4 crumbs; the RedPill counter equals the grabs at every iteration; after a walk back over the emptied row (redone if a hit cuts it short; it starts when the ghost is low and going down) there were 4 grabs and the counter is 4 |
| I-mapgen-warps | P2 | every auto-hotzone warp arrives on the expected screen. As built (#163), deviation: 10 of the 12 warp rules taken along one route (an Euler path); the `Corridor` ↔ `Stairs` border has two holes and the route crosses it through the right one, so the 2 rules over the left hole are not taken (until the D-51 fix, #192, there were 14 rules, 4 of them on the `StartScreen` ↔ `AutoScreen_001_000` and `AutoScreen_001_002` ↔ `Dungeon` borders, which are walled). Each landing is checked before the hero moves: the screen, the `DEST_HERO_X`/`Y` given, and the kept coordinate equal to the hero's at the iteration that warped |
| I-default-audio, I-vortex2-audio | P2 | menu song: AY writes of a fixed number of player ticks after song start match the reference (§3.8) |
| I-default-trace, I-default_jsp-trace | P1 | one shared input script (`SHARED=`, §3.10); each run's game-event sequence equals the pair's checked-in reference trace (SP1/JSP parity) |
| I-default_jsp-tileblock, I-default-tileblock | P1 | the game built with the block of BTile cells shared by the datasets (`doc/design/SHARED-BTILE-CELLS.md`; `SHARED_BTILE_CELLS` in the case's `SharedCells.gdata`, added by `MAKEVARS`, §3.10: 2048 bytes, at `0xE040`, with JSP, 512, at `0xCFED`, with SP1), through a screen of each of its three datasets (`SHARED=tileblock`): the three screens equal the captures of the game without the block; the block is written once, at the start, and never after; its cells are read; nothing outside a bank reads its addresses with another bank paged in, but the unpacking of a dataset |
| I-default-cellmaps, I-default_jsp-cellmaps | P1 | the walk of the row above on a ZX 128 build with cell maps (#530, `doc/design/CELL-MAPS.md`; `SCREEN_STORE CELLMAP`, in `shared/cellmaps/CellMap.gdata`), with SP1 and with JSP, both with `MODE=FULL`: three screens, one of each dataset, equal the captures of the game without them; four grids are drawn, that of the first screen and one for each switch |
| I-default-manycells, I-default_jsp-manycells | P1 | cell maps on the ZX 128 with more cells than fit in a bank, so their string is in two pieces: `shared/cellmaps/Cells.gdata` adds nine screens of 252 different cells in two colours each. The first screen has its cells across the two pieces (SP1) or all in the second one (JSP), with numbers over 255; it equals the capture of the same game without the `SCREEN_STORE` line. The first game packs the cells with Jigsaw (`RAGE1_TEST_PACKING=Jigsaw`) and the second with the Greedy, that is selected. `cell_map_draw` pages 5 banks: the dataset's, the table's, one for each piece, and the one before |
| I-default-chain, I-default_jsp-chain | P1 | the games and the captures of the row above, with the cells packed with the Chain (`RAGE1_TEST_PACKING=Chain`, as the cells are random and it would not win), in two pieces too. Each cell is stored in the form most like the one before, so most of them are drawn mirrored, upside down or both |
| I-mapgen-cellmaps, I-tutorial-cellmaps, I-monochrome-cellmaps | P1 | every screen of a game with cell maps, asked for one after another by writing the next screen (`shared/cellmaps/screens.jds`, `MUTATES=1`), equals the capture of the same game without them: `mapgen`, 7 screens, on the ZX 48 with SP1; `tutorial`, 4, on the ZX 48 with JSP; `monochrome`, 3, on the ZX 128 with `MODE=MONO`, with two of them put in one dataset (`Dataset.gdata`), so that it has two grids. The grids drawn are counted: one for the first screen and one for each switch |
| I-minimal_jsp-cellmaps | P1 | the same on the ZX 48 with more than 255 cells, so the numbers in the grids have two bytes: `Cells.gdata`, in the scenario, adds two screens of 252 different cells and one of 342, more than a screen can have on the platforms with banks |
| I-monochrome-screens | P2 | every screen of `monochrome`, reached along the route of a scripted walk and captured paused right after each `game_state_switch_to_next_screen`, matches its reference (§3.8) |
| I-blobs-bindata | P2 | `binary_stored_screen` (`COMPRESS=1 CODESET=0`) holds the ZX0-compressed source, read through `@@codeset0:binary_stored_screen@@` and its page |

**As built (task 39, #162): boot, release and menu.** One directory per
run under `tests/integration/`; all use the boot capture and verdict of
`I-minimal-boot` (§3.8, §3.10).

- **I-&lt;game&gt;-boot** for the 12 other games (`<game>-boot`, cases
  `I-<game>-boot` and `I-<game>-boot.scr`). The start sequences of Appendix B
  are driven by game state, never by frame numbers, in two includes of
  `tests/lib`: `start-menu.jds` (the 8 games with a loading screen, a menu and
  an intro: X at `main`'s key wait, the option key at the menu's first
  `input_capture_scancode` (`in_inkey` until #362), released once `game_state.controller.type` is set so the intro
  is not skipped, X at the intro's `in_wait_key`; a game that starts before the
  intro waited stops the run) and `start-subs.jds` (`sub_bufs_*`: the SUBs have
  no symbols, so X is pulsed for 5 frames every 50 from frame 200 until
  `main`; `sub_bufs_48` took 2 pulses, `sub_bufs_128` 8). Both set `st_ready`
  when the game runs with every key up; the capture is anchored at the first
  `check_flow_rules` hit with `ev_iter >= 2` and `st_ready`. Offsets
  `OFF_CONTROLLER_TYPE` and `OFF_CONTROLLER_KEYS_*` were added to
  `tests/lib/offsets.c`.
- **I-minimal-release** (`minimal-release`, `RELEASE=1`): same script as
  `I-minimal-boot`; its capture is byte-identical to `I-minimal-boot`'s
  reference (the debug area is blank in a build without `RAGE1_DEBUG`).
- **I-&lt;game&gt;-menu**, three runs per game instead of one test (JNEXT
  cannot restore the machine to the menu, and a second game would need a game
  over): `<game>-menu` (`default`, `default_jsp`, `monochrome`, `vortex2`)
  captures the loading screen, the menu and the intro while the game waits
  for a key at each (`I-<game>-menu.scr`, captures 1-3, unmasked: no sprite
  is drawn yet) and selects option 2, case `I-<game>-menu-kempston`;
  `<game>-menu-sinclair` selects option 3, case `I-<game>-menu-sinclair`;
  `<game>-menu-redefine` (`default`, `default_jsp`) selects option 4 and
  answers the game's own key reader with W, S, K, L, ENTER, case
  `I-<game>-menu-redefine`, which first checks that the stored scancodes
  are those of the keyboard matrix (W 0x02FB, S 0x02FD, K 0x04BF, L 0x02BF,
  ENTER 0x01BF), then selects 1. "Playable" is checked in each: at the game
  loop `controller.type` is the selected one, and holding RIGHT through that
  controller only (`joystick 1` bit 0; key 7; key L, which the default keys
  do not use) changes the hero's x within 150 frames (it took 1-3 frames).
  Keys 1-5 were not used for the redefinition: the game's
  `capture_key_scancode()` (`games/default*/game_src/kbd.c`, game code, not
  engine) indexed its row table with 0 for that row and its `djnz` then looped
  256 times (fixed by #362: `input_capture_scancode()` reads the row's port
  where its scan stopped). Each key is held until the menu waits for its
  release: the `in_wait_nokey()` that follows its `beeper_play_fx()` (#357;
  before it, the key was released at `beeper_play_fx()`, ahead of an
  `in_pause()` that would return at once with a key still down). A menu
  without that wait reads the held key again and fails the scancode check.
- **References**: made from container builds (§3.10). `default_jsp` uses the
  captures of `default` (the two games differ only in `SPRITE_ENGINE`), as
  U-gfx-05 does for SP1 and JSP: `I-default_jsp-boot.scr` and
  `I-default_jsp-menu.scr` were XFAIL #183 (D-42: title, menu and intro text
  at row 0; the loading screen matched) until #183 fixed it; they now match. `monochrome` drew its menu border and
  intro boxes black on black (D-97, found here, fixed by #213): its references
  were made as the container captures with those cells given the game's
  GAMEAREA_ATTR by a one-off script (run after `make test-update-refs`,
  removed after #213; not on the loading screen, capture 1, which is a
  picture with black-on-black cells of its own), and `I-monochrome-boot.scr`
  and `I-monochrome-menu.scr` were XFAIL #213. Since #213 both PASS on host
  and container builds with those references unchanged: the menu and intro
  captures are byte-identical to them, the boot capture differs only under
  masked sprites. The other
  references are the container captures, each looked at as a PNG; as a
  cross-check, the references of `minimal_jsp`, `sub_bufs_48` and
  `sub_bufs_128` match `I-minimal-boot`'s with sprites masked, and
  `I-minimal-release`'s is byte-identical to it.
- **Host and container**: a clean copy of the branch (`git archive` of HEAD
  and of `external/jsp`) built in the pinned container, then run on the host
  with `NOBUILD=1`, gives the same verdicts as the host's own builds (38 PASS,
  4 XFAIL). The captures are byte-identical except `I-vortex2-boot`, where an
  enemy is one sprite row lower in the container build (masked; its `.pos`
  differs). No verdict depends on #199: every wait is on game state, and the
  hero's move is checked as "x changed", not by a step count or rate.
- **Times** (development host, shared with other jobs, load about 17):
  the 14 tier I builds (13 games and `minimal@release`) took 35 min with the
  host z88dk (93-233 s each) and 40 min in the container, about twice the
  §9 estimate of 18 min for 13 games; a `make test-integration` with every
  cache up to date ran the 24 scenarios in 60 s. Verdict frames (host
  builds, bound 1500 or 3000): 161-185 for the 48K games without SUBs,
  240-334 for the menu games, 407 and 492 for the `-menu-redefine` runs, 287
  and 586 for `sub_bufs_48` and `sub_bufs_128`.
- **Mutants** (each in a clean scratch copy, host build, one change):
  `main.c` loading-screen wait made `in_wait_nokey(); in_wait_nokey();`:
  `I-default-boot` and `I-crumbs-boot` MISSING (exit 3); `btile_draw()` row
  clip one short (`brmax = brmin + box->height - 2`): `I-mapgen-boot.scr` and
  `I-default-boot.scr` FAIL (lives row); column clip one short:
  `I-default-menu.scr` FAIL (captures 2 and 3); Kempston read as Sinclair 1:
  `I-default-menu-kempston` FAIL (`I-default-boot` PASS); Sinclair 1 read as
  Sinclair 2: `I-default-menu-sinclair` FAIL; the keyboard read with the
  default keys instead of `controller.keys`: `I-default-menu-redefine` FAIL
  (`I-default-boot` PASS); `debug.c` compiled without its
  `BUILD_FEATURE_SCREEN_AREA_DEBUG_AREA` guard: `B-01` FAIL for
  `I-minimal-release` (the release build does not compile), `I-minimal-boot`
  PASS.

**As built (task 41, #164): audio, SP1/JSP trace parity, screens, binary
data.** Seven runs under `tests/integration/`; shared files in
`tests/integration/shared/audio/` and `shared/default-trace/`. The runner
gained the `test.conf` key `AUDIO_LOG=1` (as in tier U, §3.8): JNEXT also
writes `audio.csv` in the run directory. A `POSTCHECK` may name a file of a
`SHARED=` directory as `../shared/<name>/<file>` (the path is taken relative
to the scenario directory); the case ID of a shared POSTCHECK is the run
directory's name.

- **I-default-audio, I-vortex2-audio** (`shared/audio/audio.jds`,
  `postcheck.pl`): `start-menu.jds` passes the loading screen and the game
  waits at its menu, where no option is pressed. The section starts at the
  first `tracker_start` (banked), which must come from `my_menu_screen`;
  each ISR entry after it is one tick; the run ends after the compared ticks
  plus 2. The AY writes of ticks 1..N are compared with `audiocmp.pl`
  against the **sound program's references** (`tests/units/sound/ref/`,
  made by its reference generators from the same player and song without
  RAGE1, §6.14) instead of tier I references of their own: `default` plays
  `game_song` (music1.asm, Arkos2) at its menu, section 1 of `arkos2.ref`,
  N = 2497 (`SONG_TICKS`); `vortex2` plays `menu_song` (music2.pt3,
  Vortex2), section 3 of `vortex2.ref`, N = 100 (`SECT_TICKS`, all that
  reference holds of that song; the generator plays it after `game_song`
  and a stop, and the game's fresh start matched it tick for tick).
  The POSTCHECK fails if the game's song file is not byte-identical to the
  one the generator played. Ticks are counted, never frames (#199).
- **I-default-trace, I-default_jsp-trace** (`shared/default-trace/`:
  `trace.jds`, `trace.ref`, `postcheck.sh`): one walk through `default` and
  `default_jsp` (`drive.jds`, waits on game state only): Screen02's four
  crumbs, Screen02's ghost shot, the Stairs warp to Screen01, MagicKey and
  Heart (all items, then user flag 0x02 from Screen01's rule), the Stairs
  warp back. Deviation: the enemies are **frozen** (`MUTATES=1`: the banked
  `enemy_animate_and_move_all` returns at once): `default`'s ghosts cover
  the whole game area (as in `I-default-win`), and with moving enemies
  contact, and so the kill, depend on timing that legitimately differs
  between backends and toolchains; frozen, the walk never touches one and
  the kill is a matter of aim. Both warps are entered from above, so the
  hero lands moving away from the destination's own Stairs. `trace.ref` is
  written from the game data, not copied from a run (15 events: `game_start`,
  `flags 0x00` — F_GAME_START cleared after the first iteration —, 4 ×
  `crumb 0`, `killed 1`, `screen 0`, `item`, `items 0x0002`, `item`,
  `flags 0x04`, `items 0x0003`, `user_flags 0x02`, `screen 1`); both runs must
  equal it line by line. Screen03 is not entered (its `GAME_TIME_LESS_THAN 10`
  rule depends on the build's timer, #199). D-42 (#183) does not touch the
  trace (game events do not depend on where text is printed): no XFAIL, and
  I-default_jsp-trace was taken off D-42's test list (§10). D-101 (#214)
  does: some correct builds of `default` freeze on the way back (route step
  9), which ones depending on the code layout (table below). The pair
  carries `I-default-win`'s two probes, and `postcheck.sh` reports three
  cases per game: `<id>-probe` (the #199 probe, always judged; since #199
  it FAILs when it finds the miscompile, a D-54 regression), `<id>-isr`
  (the freeze probe) and `<id>` (the trace). A frozen walk reports `-isr`
  and the trace as the in-guest verdict `XFAIL #214` (§3.3; a truncated
  trace is not compared), an unfrozen one judges both; on a build the #199
  probe judges miscompiled `-isr` is `SKIP #199` and the trace is judged.
  SP1/JSP parity is thus judged wherever both halves run to the end.
- **I-monochrome-screens**: the same frozen enemies; a walk Screen02 →
  Screen01 → Screen02 → Screen03 (entered once `game_time` ≥ 10, for the
  same rule), each warp entered from above. Every
  `game_state_switch_to_next_screen` anchors a paused capture
  (`capture.jds`): `I-monochrome-screens.1.scr` (Screen01), `.2.scr`
  (Screen02 drawn again, new random backgrounds), `.3.scr` (Screen03); the
  initial screen as first drawn is `I-monochrome-boot`'s. Case
  `I-monochrome-screens`: the three switches go to screens 0, 1, 2 and
  `hero_handle_hit` never runs. Masks: the sprites (`capture.jds`) and,
  on `.3`, through `BTILE` lines the script adds to its `.pos` block,
  Screen03's animated Fire and Clock btiles (`monochrome`
  builds with `BUILD_FEATURE_ANIMATED_BTILES`, contrary to §3.8's note that
  no game has animated btiles). References: the container captures (§3.10),
  each looked at as a PNG. Until #213 the menu border (rows 0 and 22,
  columns 0 and 31) was masked too, black on black under D-97; #213
  re-recorded the three references, which changed only in those 106
  attribute bytes (0x00 to 0x07) and in the four border `BTILE` lines of
  each `.pos`. The same two probes as the trace pair
  (`monochrome` is 128K and uses `memory_switch_bank`): cases
  `I-monochrome-screens-probe` and `-isr`; a frozen walk reports `-isr`,
  `I-monochrome-screens` and `I-monochrome-screens.scr` `XFAIL #214` from the
  script (the runner then does not run `scrcmp.pl` for that `.scr` case). No
  build measured froze here; the frozen path was checked with a scratch
  script whose probe fires after the first capture (three XFAIL #214, no
  comparison).
- **I-blobs-bindata** (`postcheck.pl`): at the first entry of
  `@@codeset0:my_user_init@@` (codeset 0 is paged in; called before the
  menu) the script checks that the 0xC000 slot maps the page of
  `@@codeset0:binary_stored_screen@@` and dumps 8 KB from that address
  (`dump_mem`, two blocks of 4096). The POSTCHECK decodes the dump as ZX0
  (a Perl decoder of the format of z88dk's `z88dk-zx0`/`z88dk-dzx0`
  v1.5, checked against `z88dk-dzx0` on several files) and requires the
  source `loading_screen.scr` exactly, from a stream as long as the array
  datagen declared (4147 bytes). Deviation: the oracle is the decompressed
  source, not datagen's own bytes (which would only compare datagen with
  itself), and no z88dk tool is needed on the JNEXT host (CI's JNEXT job has
  none).
- **Host and container**: clean copies of the branch (`git archive` of HEAD
  and of `external/jsp`) built in the pinned container at different paths
  (the builds differ, so does the layout), then run on the host with
  `NOBUILD=1`. The audio, bindata and screens verdicts equal the host's;
  the three `I-monochrome-screens` captures are byte-identical everywhere,
  and every trace that ran to the end is identical. The verdicts differ only
  by the probes: SKIP #199 on the host, PASS or XFAIL #214 on correct builds
  (measured before #199; since its engine workaround host builds are correct
  builds too). Freeze probe (`-isr`) per build:

  | build | `I-default-trace` | `I-default_jsp-trace` | `I-monochrome-screens` |
  |---|---|---|---|
  | host z88dk v23854 | #199 build (≈250 of 883 repeats): SKIP #199, trace PASS | correct (≈10 of 867): PASS, trace PASS | #199 build (80 of 208): SKIP #199, PASS |
  | container, copy 1 | correct, no freeze: PASS, trace PASS | PASS | PASS |
  | container, copy 2 | correct, frozen at step 9 (frame 957): XFAIL #214 | PASS | PASS |
  | container, copy 3 (longer path) | frozen at step 9 (frame 959): XFAIL #214 | not built | not built |
  | container, copy 4 | frozen at step 9 (frame 970): XFAIL #214 | PASS | PASS |
  | container, copy 5 (longer path) | frozen at step 9 (frame 959): XFAIL #214 | PASS | PASS |

  Copies 4 and 5 also ran `I-default-win`: frozen at step 10 (frames 1190
  and 1285), its six cases XFAIL #214 as listed. Summaries of copies 4 and 5
  (the six tests plus `I-default-win`): 12 PASS, 8 XFAIL each. A static
  `XFAIL=` listing would XPASS on copy 1 and on every `default_jsp` build,
  hence the in-guest XFAIL (§3.3).
  Since the fix (#214) the four tests (`I-default-win`, the trace pair,
  `I-monochrome-screens`) pass on 11 independent container builds and on
  the host build: the freeze probe never fired (no in-guest XFAIL #214), and
  with one iteration per frame the repeat probes judge the host build
  correct too (0–3 repeats), so its cases are judged and PASS instead of
  SKIP #199.
- **Times**: no new game build (the five games already had tier I runs); the
  six runs take about 25 s of JNEXT in all. Verdict frames (container
  builds): 141 (`bindata`), 259 (`vortex2-audio`), 738 (`monochrome-screens`),
  1183 and 1592 (the SP1 and JSP traces), 2654 (`default-audio`, 2497 ticks).
  §9 unchanged.
- **Mutants** (each in a clean scratch copy, host build, one change): the
  periodic ISR tasks run twice per interrupt (`interrupts.c`):
  `I-default-audio` FAIL at tick 1; the Vortex2 rewind restarts the other
  song: `I-vortex2-audio` FAIL at tick 1; `inventory_add_item()` given
  `item ^ 1` (`hero.c`): both traces FAIL at `EV items 0x0002`; the random
  background test `rand() <= probability` made `<` (`map.c`):
  `I-monochrome-screens.scr` FAIL (captures 1 and 2); one byte of the
  compressed blob flipped after compression (`datagen.pl`):
  `I-blobs-bindata` FAIL (6912 bytes that are not the source). The trace and
  screens mutants were run again with the probes in place: same FAILs (the
  traces and the `.scr` are judged on host builds; `-isr` SKIP #199 there).
  In `I-blobs-bindata` a wrong page now logs no dump (the dump is in the
  `else` branch of the page check; with the page off by one: FAIL, no
  dump).

---

## 7a. Tier C — CPC games in Caprice32

Epic #120 decision D8 (a thinner CPC tier, #348): games built for the
Amstrad CPC are booted in Caprice32 and their screen is compared with a
reference. Caprice32 has no scripted debugger, no scripted held keys and
no AY log, so the tier I scenarios with input (menu, win, lose) and the
audio comparisons do not port: a tier C case boots the game, lets it run a
fixed number of frames and checks the screen. A case may type keys on the
way (`KEYS`, #365): Caprice32's command queue types text, each key down
for about 2 frames and up for about 2, enough for a menu choice, a
"press any key" or short steps of the hero, not for a held key.

Tape (`.cdt`) scenarios (owner, 2026-12-19, #437): the `.cdt` is only a
container, and the game's behaviour is tested from disc. Tape scenarios
cover only the tape loading paths, one scenario per path (cpc464 flat,
cpc464 with a loading screen, cpc464 with SUBs, cpc6128 with a loading
screen, cpc6128 with banks and SUBs), and take about 2.5 minutes each
(a disc scenario about 25 s). `make test-cpc` skips them unless
`CPC_TAPE=1`; the nightly `test-full` (its `cpc` job's `tape` shard) sets it, and a
local run sets it only when a change touches the tape path (the CPC
loaders, `loadertool.pl`'s tape output, the `cdt` Makefile rules).

Run by `tests/cpc/run.sh` (`make test-cpc`, part of `make test`;
`ONLY=C-...`; `CPC_TAPE=1`; `CPC_PLATFORM=cpc464|cpc6128` and
`CPC_MEDIA=disc|tape`, filters that pick the scenarios of one platform or
one medium, as the nightly shards do, #445; `CPC_LIST=1` only lists the
IDs of the scenarios that would run, with no build and no Caprice32). Each scenario is a directory
`tests/cpc/<game>-<platform>-<scenario>/` (ID `C-<directory>`) with a
`test.conf` (`GAME`, `PLATFORM`, `FRAMES`, `CASES`, `XFAIL`, and
optionally `MAKEVARS`, more make variables for the build, `LOG`, a regular
expression that a line of the build's log must match, or `<ID>` fails (#516),
`TARGET`, the make target that builds it instead of `build`, `KEYS`, scripted input,
`FIRMWARE`, `PSG_FRAMES`, `PSG_REGS`, `TEXT`, `MEDIA`, `SYNC` and
`NOSPRITES`) and `ref/`.
For each:

1. the game is built as shipped (`RAGE1_DEBUG` forced off) in the shared
   `build/`: `make build target_game=<GAME> PLATFORM=<PLATFORM> [MAKEVARS]`
   (`make <TARGET> ...` with `TARGET`, e.g. `build-cpc-banked-test`);
2. `tests/lib/cap32.sh` boots its disc in Caprice32 (a CPC 464, or a
   CPC 6128 with 128K for `PLATFORM=cpc6128`, #408),
   types `RUN"GAME.`, lets `FRAMES` emulated frames pass (a multiple of
   50, at least 100), typing the text of each `KEYS` step `F:TEXT` at
   frame `F` (a multiple of 50; lower-case letters and digits; each key
   typed delays the rest of the run by about 4 frames), and saves a
   machine snapshot (`run.sna`), with a
   screenshot 50 frames before it (`shot.png`: Caprice32 writes a message
   on its screen after each, which a later screenshot would show).
   With `MEDIA=tape` (#380) it boots the build's tape instead
   (`cap32.sh --cdt`): a CPC 464 without a disc drive (no AMSDOS ROM), or
   a 6128 where `|TAPE` is typed first; then `RUN"`, Return, Caprice32's
   PLAY (`CAP32_TAPEPLAY`) and Return for the firmware's "Press PLAY then
   any key:". The tape plays at its own speed in emulated time (2000
   baud, about 250 frames a KB), so `FRAMES` must cover the whole load.
   A tape scenario runs only with `CPC_TAPE=1` (#437); without it
   each of its cases is a SKIP, with no build and no Caprice32 run;
3. `tests/lib/cpcscr.pl` takes the screen state from the snapshot: the
   screen mode, the 17 gate array inks (16 pens and the border), the 18
   CRTC registers and the 16K of RAM the CRTC shows. The case `<ID>.scr`
   passes if it equals `ref/<ID>.cpcscr` byte for byte, but for the inks
   of the pens the screen mode does not show (#482: pens 4-15 in mode 1,
   2-15 in mode 2; the firmware flashes pens 14 and 15, and a game that
   leaves them alone keeps the inks of the frame in which it switched the
   firmware off, which moves with its load time); a failure lists
   what differs (mode, inks, registers, how many screen bytes and the
   first). The case `<ID>` passes if the build, the run and the snapshot
   worked and both ROMs are off in the snapshot (the game owns the
   machine; a game that fell back to BASIC has the upper ROM on) and, in a
   disc scenario, the motor of the drive is off (SNA offset `0x9C`).
   `FIRMWARE=1` skips both checks, for a snapshot taken while code the
   BASIC loader runs still runs with the firmware, a SUB (#364).
4. with `PSG_FRAMES=N` (above `FRAMES`, #427), a second run of the same
   disc with the same `KEYS` takes its snapshot at frame `N` (in `psg/`);
   the case `<ID>.psg` passes if the PSG's tone, noise, volume and
   envelope registers (R0-R6 and R8-R13, SNA offset 0x5B; not the mixer
   R7 nor the I/O ports R14-R15, which the keyboard scan uses) differ
   between the two snapshots: the music plays.
5. with `PSG_REGS` (#429), the case `<ID>.psgregs` passes if each PSG
   register it names is in its range in the snapshot (entries
   `R<n>[&<mask>]=<min>[-<max>]`, decimal): a sound effect has played and
   left its last values (no second run; on a game without music, where
   nothing else writes the PSG).
6. with `TEXT="R C I P T"` (#447), the case `<ID>.text` passes if the
   text `T` is on the screen from character cell `R`, `C` (cells of the
   screen mode, from the CRTC start address) in the font of the run's
   lower ROM (`CAP32DIR/rom/cpc464.rom` or `cpc6128.rom`, at `0x3800`):
   one font pixel per screen pixel, the set ones in pen `I`, the clear
   ones in pen `P` (`tests/lib/cpcscr.pl -t`; a failure shows the first
   wrong cell's pens and the expected ones). The mode 0 and 0_IMASK
   scenarios check their title with it.
7. with `SYNC=F` (#482; a multiple of 50, at least 100, at most
   `FRAMES` - 100, not with `MEDIA=tape`), the run is cut at frame `F`: a
   first run stops there (in `sync/`, with the `KEYS` steps before `F`),
   `tests/lib/cpcsync.pl` sets the engine's clock in its snapshot to zero
   (`current_time` and the ISR's divide-by-six counter, at the addresses
   of the build's `main.map`), and the rest of the run, with the steps
   from `F` + 50 on (none from `F` to `F` + 49), starts from that snapshot
   (`tests/lib/cap32.sh --sna`, whose first 50 frames are Caprice32's
   boot wait). `F` is after the load, before the game starts: the run
   fails if a ROM is still on or the clock has not run (the game has not
   set up its interrupts). `PSG_FRAMES` runs from the same snapshot. A
   snapshot can be inside the ISR, and then so are nearly all those of
   that build, whatever `F` is: they are taken at nearly the same point of
   the 50 Hz cycle, which the length of the load sets (#526).
   `cpcsync.pl` then leaves the snapshot so that the clock is zero when the
   ISR ends: it ends the ISR in the snapshot if only its count to six or
   its exit was running, and sets the clock one tick back if its 50 Hz
   body has not counted the tick yet.
8. with `NOSPRITES=1` (#482), the screen state of `<ID>.scr` (and of
   `<ID>.text`) is taken without the sprites (`tests/lib/cpcscr.pl -b`):
   each cell of JSP's grid shows the tile its background tile table (BTT)
   holds, read through the snapshot's RAM configuration at the addresses
   of the build's `main.map` (`_jsp_btt`, `_jsp_ftt`), in the tile layout
   of JSP's modes 0, 1 and 2 (8 bytes a byte column; a `1_MONO` build is
   refused). The extraction fails if fewer than 9 in 10 of the cells whose
   tile is not blank already show it on the screen (another layout, or a
   snapshot taken while JSP draws). The screenshot (`shot.png`,
   `ref/<ID>.png`) still shows the sprites.

Why the snapshot and not the screenshot (#348): the screen state is what
the emulated machine holds, so it does not depend on how Caprice32 draws
it (scale, filters, its video code, the X server), and the screenshot
does. The capture point is a frame count, not wall-clock time: the whole
run is driven by Caprice32's own command queue (`-a`; its `CAP32_DELAY`
waits count emulated frames, and the snapshot and exit commands are queued
after them), with the emulator at unlimited speed and sound off, so the
result does not depend on the host's speed or load. Checked on
`minimal_jsp`: two runs at 500 frames give the same state, and so do 300
and 1000 frames (nothing on its screen moves); and on `minimal_audio_cpc`,
whose enemy moves on its own: two runs at 500 and two at 1000 frames give
the same state each (#366). The screenshot is kept in
the run directory and beside the reference (`ref/<ID>.png`) for people
reviewing them: nothing compares it.

Load time and frame timing (#482): a fixed frame count is not enough for a
game whose screen depends on time. `default_jsp` seeds its PRNG at the start
of the game from its clock, which counts from the end of its load, and
draws Screen02's grass with it; its game loop's frame boundary is every 6th
gate array interrupt from the moment it set up its interrupts; and its
ghosts move on their own. So a change of code size alone (a longer load:
main + 700 bytes of constant data) moved the grass, the hero's steps per
tap and the ghosts in five scenarios, and a slower hero movement path
(main + a busy-wait) moved the ghosts that the stairs scenarios capture.
The `cpc6128` boot scenarios of the games whose Screen02 has the same
random grass (`blobs`, `crumbs`, `damage_mode`, `default`, `get_weapon`,
`monochrome`, `vortex2`) are as exposed: all but `blobs` failed after #89.
`SYNC` takes the load time out (the clock is set to zero at a frame after
the load; the menu then waits for its key): all these scenarios have it.
`NOSPRITES` takes out the positions of the sprites, for scenarios whose
point is the screen the hero reaches, not where the enemies are on it: the
two stairs scenarios. `minimal_audio_cpc` had no menu, and its enemy moved
from the end of its load: there was no frame at which it waited, so `SYNC`
could not take its load time out, and its three scenarios failed after
code changes (#502). Its menu function now waits for a key (and its
release) before the game starts, and the three scenarios have `SYNC` in
that wait.

With typed keys (#365), `default_jsp` on `cpc464` is driven through its
menu and intro into the game, and its hero walked to the stairs and on to
another screen; `minimal_jsp_cpc_mode2`'s hero walks right past a cell of
the tile type map past its 256th byte (#430), and `minimal_jsp_cpc_mode0`'s
hero walks right into an obstacle (#431), as does `minimal_jsp_cpc_mode0_imask`'s,
off the BTile it starts on (#432). Beyond a boot, a game whose screen changes on its own
is captured at later frames (#366): `minimal_audio_cpc`'s enemy moves
(LINEAR), so its screen 450 frames later differs from the boot one and
shows the game loop still running. The other CPC test games show nothing
that moves (`minimal_jsp`, `minimal_jsp_cpc_mode1`, `minimal_jsp_cpc_mode2`, `minimal_jsp_cpc_mode0`, `minimal_jsp_cpc_mode0_imask`, `minimal`, `mapgen`,
`sub_bufs_cpc`). The `cpc6128` test games are the banked test game,
`cpc-banked-test`, run on a CPC 6128 (#408, #412), the cpc6128 builds of
`default_jsp` (#413) and of the other 128K test games (#414), and
`00cpc-banked-compile-test`, which only compiles. A game with SUBs also has a scenario at the
frame where its SUB shows its screen (#364). Scenarios of one
game, platform and `MAKEVARS` that follow each other (in directory order)
share one build (C-minimal_jsp-cpc464-f1, with its own `MAKEVARS`, builds
again, #367).

Caprice32 runs in a private Xvfb, display `:94` by default
(`CAP32_DISPLAY`), with `WAYLAND_DISPLAY` removed from its environment and
SDL forced onto X11, so it never opens a window on the user's screen; a
display in use makes the run fail (it is never taken over). `CAP32DIR` is
the Caprice32 install (default `~/src/cpc/caprice32`): its `cap32.cfg`
gives the ROM and resource paths, and every setting the run depends on is
overridden with `-O`. In CI tier C runs nightly, in `test-full`'s own
`cpc` job (#426; §9 "`test-full` as built"), in the pinned `:test` image,
which has Caprice32 and Xvfb since #417: the job installs xdotool and points
`CAP32DIR` at the image's Caprice32 with its `/etc/cap32.cfg`. A run takes
one CPC build and about 7 s of emulation.

References: `make test-update-refs ONLY=C-<...>` reruns the case and copies
its screen state and screenshot into `ref/`; look at the screenshot before
committing. Text on the CPC (#344) did not change the reference of
`C-minimal_jsp-cpc464-boot`: the game prints no text in a build without
`RAGE1_DEBUG` (its lives are btiles and it has no items), so its screen is
the same with and without the font.

| ID | Pri | Test |
|---|---|---|
| C-minimal_audio_cpc-cpc464-boot | P1 | `games/minimal_audio_cpc` (the engine's game loop with Arkos 2 music and a tracker effect on the CPC 464; #366) boots from its disc, its menu function waits for a key, s typed at frame 350 starts the game (`SYNC=300`, in that wait: where the enemy is does not depend on the load time, #502); 700 frames after `RUN"GAME.` both ROMs are off and the screen state equals the reference (the bottom wall, the two `Live` decorations, the hero and the Blob enemy; the game's first `BACKGROUND`, the top wall, is replaced by its second, as `BACKGROUND` is one per screen) |
| C-minimal_audio_cpc-cpc464-later | P2 | the same game, run as C-minimal_audio_cpc-cpc464-boot (its build, the same s key and `SYNC`), 450 frames later, 1150 after `RUN"GAME.`: the enemy has moved on, the rest is as at 700 frames, and the screen state equals its own reference (#366, #502) |
| C-minimal_audio_cpc-cpc464-pause | P2 | the same build with `KEYS="350:s 750:y"` (and the same `SYNC`): y, the pause key on the CPC as on the ZX (#395), stops the game loop; 1150 frames after `RUN"GAME.` the enemy is where it was at about frame 750, not where C-minimal_audio_cpc-cpc464-later has it, and the screen state equals its own reference (with any other pause key the enemy moves on and the case fails; #502) |
| C-minimal_audio_cpc-cpc464-resume | P2 | the same build with `KEYS="350:s 750:y 850:y"` (and the same `SYNC`): y a second time ends the pause (#520); 1100 frames after `RUN"GAME.` (at 1150 the game is drawing the enemy, and the screen depends on JSP's speed) the enemy has moved on from where C-minimal_audio_cpc-cpc464-pause has it, and the screen state equals its own reference (in a game that does not resume, the screen is the one of the pause and the case fails) |
| C-minimal_jsp-cpc464-boot | P1 | `games/minimal_jsp` built for `cpc464` (its `cpc464/` overlay: `CPC_MODE 1_MONO`; memory map F3, the default: F2 since #367, with JSP's packed tables, #382) boots from its disc to gameplay: 500 frames after `RUN"GAME.` both ROMs are off and the screen state equals the reference (the hero, the `Live` decoration and the lives; the game prints no text, so #344 did not change it) |
| C-minimal_jsp-cpc464-walk | P1 | the build of C-minimal_jsp-cpc464-boot with `KEYS="500:p..."` (25 taps of P, right, as in the walk cases of the other modes; #434): 800 frames after `RUN"GAME.` the hero has walked right along rows 2-4 (no obstacle there) and stopped when the keys ended, and the screen state equals the reference |
| C-minimal_jsp-cpc6128-boot | P1 | `games/minimal_jsp` built for `cpc6128` through its `cpc6128/` overlay (`CPC_MODE 1_MONO`, `CPC_SCREEN_POSITION LEFT=4`, as its `cpc464/` one; memory map S, #434), on a CPC 6128: 500 frames after `RUN"GAME.` both ROMs are off and the screen state equals the reference: the screen RAM, mode and inks of C-minimal_jsp-cpc464-boot, at `0x4000` (CRTC R12 differs; checked byte for byte when it was made) |
| C-minimal_jsp-cpc6128-walk | P1 | the keys of C-minimal_jsp-cpc464-walk on the build of C-minimal_jsp-cpc6128-boot (#434): the screen RAM, mode and inks of C-minimal_jsp-cpc464-walk, at `0x4000` |
| C-minimal-cpc464-boot | P1 | `games/minimal` built for `cpc464` through its `cpc464/` overlay (a `PATCH_GAME_CONFIG` with `GFX_BACKEND JSP` and `CPC_MODE 1_MONO`, #364) boots from its disc to gameplay: 500 frames after `RUN"GAME.` both ROMs are off and the screen state equals the reference (the hero, the `Live` decoration and the lives, as in C-minimal_jsp-cpc464-boot) |
| C-tutorial-cpc464-boot | P1 | `games/tutorial`, the tutorial's example game (#462), built for `cpc464` through its `cpc464/` overlay (a `PATCH_GAME_CONFIG`: `CPC_MODE 1`, `CPC_SCREEN_POSITION LEFT=4`, `CPC_PALETTE 0,3,13,24`) boots from its disc to gameplay with typed keys (`KEYS="400:x 700:x"`: any key at its menu and at its intro; `SYNC=350` sets the clock that seeds the random floor): 1000 frames after `RUN"GAME.` both ROMs are off and the screen state equals the reference (its first screen, `Bedroom`, the hero, the lives and the title) |
| C-mapgen-cpc464-boot | P1 | `games/mapgen` (screens, btiles and hotzones made by `mapgen.pl` and `btilegen.pl`) built for `cpc464` through its `cpc464/` overlay (as `minimal`'s, #364) boots from its disc to gameplay: 600 frames after `RUN"GAME.` both ROMs are off and the screen state equals the reference (its first screen, `StartScreen`, with its generated btiles, and the hero) |
| C-mapgen-cpc464-cellmaps | P1 | C-mapgen-cpc464-boot (`1_MONO`, cells of 8 bytes) on a build with cell maps (#530, `SCREEN_STORE CELLMAP`), that on the CPC 464 are in the program: the screen state equals the reference, that of C-mapgen-cpc464-boot. `LOG`: the build says how much they take |
| C-sub_bufs_cpc-cpc464-sub | P1 | `games/sub_bufs_cpc` built for `cpc464` (#364: the game of `sub_bufs_48` with its own `Game.gdata`, with the SUB at 0x4000, and a CPC SUB; `sub_bufs_48`'s `cpc464/` overlay until #427): the disc boots the BASIC loader `GAME`, which loads the SUB and CALLs it; 500 frames after `RUN"GAME.` the SUB, `codebuf`, still runs (it shows its screen from about frame 160 and waits for a key, #396; no key is typed) and the screen state equals the reference ("This is CODEBUF SUB" in white on blue, "** Press any key **" in white on black); `FIRMWARE=1`, the ROMs are not checked |
| C-sub_bufs_cpc-cpc464-boot | P1 | the same game (the build of C-sub_bufs_cpc-cpc464-sub) with `KEYS="300:x"`: x ends the SUB's wait for a key (#396); 1000 frames after `RUN"GAME.` the SUB has returned, the loader has RUN the main binary `MAIN`, both ROMs are off and the screen state equals the reference (`minimal`'s gameplay screen) (#364) |
| C-minimal_jsp_cpc_mode1-cpc464-boot | P1 | `games/minimal_jsp_cpc_mode1` (`games/minimal_jsp` as a `cpc464` game in `CPC_MODE 1`: 4 colours, `CPC_PALETTE 0,20,6,24`, `CPC_PNG_DATA` art for the hero, its bullet and `Live`, and a screen `TITLE` in row 22; #355) boots from its disc to gameplay: 500 frames after `RUN"GAME.` both ROMs are off and the screen state equals the reference (the palette's 4 inks, the hero and the `Live` decoration and lives in their 4-colour art, and the title in the 16-byte mode 1 font, #353, in `DEFAULT_BG_ATTR`'s pens) |
| C-minimal_jsp_cpc_mode1-cpc464-walk | P1 | the build of C-minimal_jsp_cpc_mode1-cpc464-boot with `KEYS="500:p..."` (25 taps of P, right; #434): 800 frames after `RUN"GAME.` the hero, in its 4-colour art, has walked right along rows 2-4 (no obstacle there) and stopped when the keys ended, and the screen state equals the reference |
| C-minimal_jsp_cpc_mode1-cpc6128-boot | P1 | the same game built for `cpc6128` through its `cpc6128/` overlay (memory map S: JSP's mode 1 tables at `0x30B3-0x3FFF`; #434), on a CPC 6128: 500 frames after `RUN"GAME.` both ROMs are off and the screen state equals the reference: the screen RAM, mode and inks of C-minimal_jsp_cpc_mode1-cpc464-boot, at `0x4000` (checked byte for byte when it was made) |
| C-minimal_jsp_cpc_mode1-cpc6128-walk | P1 | the keys of C-minimal_jsp_cpc_mode1-cpc464-walk on the build of C-minimal_jsp_cpc_mode1-cpc6128-boot (#434): the screen RAM, mode and inks of C-minimal_jsp_cpc_mode1-cpc464-walk, at `0x4000` |
| C-minimal_jsp_cpc_mode2-cpc464-boot | P1 | `games/minimal_jsp_cpc_mode2` (`games/minimal_jsp` as a `cpc464` game in `CPC_MODE 2`: 80x25 cells, 2 colours, the ZX 1 bpp art as it is, `CPC_SCREEN_POSITION LEFT=24`, and a screen `TITLE` in row 22; #430) boots from its disc to gameplay: 500 frames after `RUN"GAME.` both ROMs are off and the screen state equals the reference (mode 2; pens 0 and 1 in `DEFAULT_BG_ATTR`'s paper and ink; the hero, the `Live` decoration and lives half as wide as on a ZX, in screen columns 24-55; the title in the 8-byte ROM font) |
| C-minimal_jsp_cpc_mode2-cpc6128-boot | P1 | the same game built for `cpc6128` through its `cpc6128/` overlay (memory map S: JSP's mode 2 tables at `0x2066-0x3FFF`; #430), on a CPC 6128: 500 frames after `RUN"GAME.` both ROMs are off and the screen state equals the reference, the same gameplay screen as C-minimal_jsp_cpc_mode2-cpc464-boot's at `0x4000` |
| C-minimal_jsp_cpc_mode2-cpc464-walk | P1 | the build of C-minimal_jsp_cpc_mode2-cpc464-boot with `KEYS="500:p..."` (25 taps of P, right): 800 frames after `RUN"GAME.` the hero has walked right along rows 2-4 through column 10, and the screen state equals the reference. The screen's obstacle at row 21, column 26 is byte 300 of the packed tile type map (25 x 56 / 4 = 350 bytes in mode 2 with `LEFT=24`); with an 8-bit byte index (before the fix in #430) it aliased row 3, column 10, and the hero stopped there |
| C-minimal_jsp_cpc_mode2-cpc6128-walk | P1 | the same keys on the build of C-minimal_jsp_cpc_mode2-cpc6128-boot (#430): on the CPC 6128 the tile type map's get and set run from bank 4 (`engine/banked_code/128/btile.c`); the hero walks through column 10 as on the 464 |
| C-minimal_jsp_cpc_mode0-cpc464-boot | P1 | `games/minimal_jsp_cpc_mode0` (`games/minimal_jsp` as a `cpc464` game in `CPC_MODE 0`: 20x25 cells, 16 colours, `CPC_PALETTE` of 16, `CPC_PNG_DATA` art only, its own 18-column map, and a screen `TITLE` in row 22; #431) boots from its disc to gameplay: 500 frames after `RUN"GAME.` both ROMs are off and the screen state equals the reference (mode 0; the 16 inks of the palette; the `Pens` BTile shows pens 0-15 left to right in the palette's colours, which checks the gate array's bit order of a mode 0 pixel; the hero, the `Wall` obstacle, the `Live` decoration and lives in their CPC art; the title in the 32-byte mode 0 font in `DEFAULT_BG_ATTR`'s pens) |
| C-minimal_jsp_cpc_mode0-cpc6128-boot | P1 | the same game built for `cpc6128` through its `cpc6128/` overlay (memory map S: JSP's mode 0 tables at `0x38CD-0x3FFF`; #431), on a CPC 6128: 500 frames after `RUN"GAME.` both ROMs are off and the screen state equals the reference, the same gameplay screen as C-minimal_jsp_cpc_mode0-cpc464-boot's at `0x4000` |
| C-minimal_jsp_cpc_mode0-cpc464-walk | P1 | the build of C-minimal_jsp_cpc_mode0-cpc464-boot with `KEYS="500:p..."` (25 taps of P, right): 800 frames after `RUN"GAME.` the hero has walked right along rows 2-4 and stopped at the `Wall` obstacle (row 3, column 10), and the screen state equals the reference |
| C-minimal_jsp_cpc_mode0-cpc6128-walk | P1 | the same keys on the build of C-minimal_jsp_cpc_mode0-cpc6128-boot (#431): on the CPC 6128 the tile type map's get and set run from bank 4 (`engine/banked_code/128/btile.c`); the hero stops at the `Wall` as on the 464 |
| C-minimal_jsp_cpc_mode0-cpc6128-cellmaps | P1 | cell maps (#530) with numbers over 255 and the cells in two banks: `Cells.gdata`, in the case (`MAKEVARS`: `GDATA_PATCHES`), adds three screens of 252 different cells of 32 bytes to the same game, with `SCREEN_STORE CELLMAP`, and starts in the last one, which has cells of the two pieces, packed with the Chain, that the build selects; the screen state equals the reference, made without the cell maps. `LOG`: the build put a piece in bank 7 |
| C-minimal_jsp_cpc_mode1-cpc6128-chain | P1 | cell maps (#530) packed with the Chain (`RAGE1_TEST_PACKING=Chain`, as the cells are random and it would not win), in two banks: `Cells.gdata`, in the case, adds four screens of 252 different cells of 16 bytes, most of them drawn mirrored, upside down or both, and starts in the last one; the screen state equals the reference, made without the cell maps. `LOG`: the build put a piece in a second bank |
| C-minimal_jsp_cpc_mode0-cpc464-cellmaps | P1 | cell maps on the CPC 464 with more than 255 cells of 32 bytes, in the program: `Cells.gdata`, in the case, adds two screens of 252 different cells and starts in the second one, whose numbers are over 255 but for three; the screen state equals the reference, made without the `SCREEN_STORE` line. `LOG`: the build says how much they take |
| C-minimal_jsp_cpc_mode0_imask-cpc464-boot | P1 | `games/minimal_jsp_cpc_mode0_imask` (`games/minimal_jsp_cpc_mode0` in `CPC_MODE 0_IMASK`: graph-only sprites, pen 0 transparent, JSP's mask table, its tables from `0xB7CD`; and a second `Pens` BTile, row 3, columns 2-5, under the hero's start; #432) boots from its disc to gameplay: 500 frames after `RUN"GAME.` both ROMs are off and the screen state equals the reference (mode 0, the 16 inks of the palette; the hero's transparent pixels show the pens of the `Pens` BTile under it, its other pixels in their pens, which checks JSP's mode 0 mask table; the rest as in C-minimal_jsp_cpc_mode0-cpc464-boot but for the title) |
| C-minimal_jsp_cpc_mode0_imask-cpc6128-boot | P1 | the same game built for `cpc6128` through its `cpc6128/` overlay (memory map S: JSP's tables at `0x37CD-0x3FFF`; #432), on a CPC 6128: 500 frames after `RUN"GAME.` both ROMs are off and the screen state equals the reference, the gameplay screen of C-minimal_jsp_cpc_mode0_imask-cpc464-boot at `0x4000` |
| C-minimal_jsp_cpc_mode0_imask-cpc464-walk | P1 | the build of C-minimal_jsp_cpc_mode0_imask-cpc464-boot with `KEYS="500:p..."` (25 taps of P, right): 800 frames after `RUN"GAME.` the hero has walked right off the `Pens` BTile, which is whole again, along rows 2-4, and stopped at the `Wall` obstacle (row 3, column 10), and the screen state equals the reference (the hero and the `Wall` as in C-minimal_jsp_cpc_mode0-cpc464-walk) |
| C-minimal_jsp_cpc_mode0_imask-cpc6128-walk | P1 | the same keys on the build of C-minimal_jsp_cpc_mode0_imask-cpc6128-boot (#432): the hero stops at the `Wall` as on the 464 |
| C-cpc-banked-test-cpc6128-boot | P1 | `games/cpc-banked-test`, the banked test game of the CPC 6128 build (memory map S, #408, #378, #412; `TARGET=build-cpc-banked-test`), on a CPC 6128 with 128K: the boot stage loads its bank files `GAME.B4` (the engine's banked code, #413, with the tracker and its song since #418), `GAME.B5` (codeset 0, datasets 0 and 1), `GAME.B6` and `GAME.B7` (codesets 1 and 2, #418) into banks 4 to 7, switches the firmware off, moves the program to `0x8000` and puts the screen at `0x4000`; the engine's main loop starts. 650 frames after `RUN"GAME.` both ROMs are off and the screen state equals the reference: the game's menu, drawn by JSP on the `0x4000` screen |
| C-cpc-banked-test-cpc6128-move | P1 | the same build, 1 typed at frame 650, then 4 taps of P (right) at frame 850 (#412, plan task 5.7; 100 frames later since #413, which loads bank 4 too, and 150 more since #418): 950 frames after `RUN"GAME.` the screen state equals the reference: the hero has walked right on Screen01 with the keyboard |
| C-cpc-banked-test-cpc6128-screen2 | P1 | the same build, 1 typed at frame 650, then 30 taps of P at frame 850 (#412, #413, #418): the hero walks into Screen01's exit hotzone, which warps it to Screen02 (dataset 1, decompressed from bank 5), and on; 1150 frames after `RUN"GAME.` the screen state equals the reference: Screen02, the hero right of its start, the lives, and `BANKS OK CS OK NEST OK ISR OK`. `SYNC=600` (#482): the hero's steps a tap do not depend on the load time |
| C-cpc-banked-test-cpc6128-start | P1 | the same build, 1 typed at frame 650 in the menu (#412; it shows between frames 550 and 600 since #413, #418): 850 frames after `RUN"GAME.` the screen state equals the reference: the game loop on Screen01 (dataset 0, decompressed from bank 5): the hero at its start, the two Live decorations, the three lives, and on the top row `BANKS OK CS OK NEST OK ISR OK` from `smoke_checks()`: banks 4-7 separate at the window with interrupts while one is paged in; CS, the codeset 0 function, run from bank 5, calling home code that changes home data; NEST (#418), the codeset 1 function, run from bank 6, calling a bank-4 engine function through its trampoline; ISR (#418), the codeset 2 function (the `USER_GAME_INIT` one), run from bank 7, waiting with its bank paged in while the interrupt's music tick pages bank 4 in and out |
| C-minimal_jsp-cpc464-boottape | P1 | `games/minimal_jsp` built for `cpc464` (map F3, the code from `0x0100` since #456, `0x0200` before), `MEDIA=tape` (#380): `RUN"` on a CPC 464 without a disc drive loads its `game-cpc464.cdt`; 8000 frames after the PLAY both ROMs are off and the screen state equals the reference, the same as `C-minimal_jsp-cpc464-boot`'s (checked byte for byte when it was made) |
| C-sub_bufs_cpc-cpc6128-boottape | P1 | the build of C-sub_bufs_cpc-cpc6128-boot, `MEDIA=tape` (#380): the tape's boot stage loads the bank files and the three SUB files from the tape and runs the SUBs; with `KEYS="10000:x 10300:x 10600:x"` the three SUBs, at the edges, ran whole from the tape; 11100 frames after the PLAY both ROMs are off and the screen state equals the reference, the screen of `C-sub_bufs_cpc-cpc6128-boot` but for pens 14 and 15, the firmware's flashing inks that mode 1 does not show, stopped at another point |
| C-sub_bufs_cpc-cpc464-boottape | P1 | the build of C-sub_bufs_cpc-cpc464-boot, `MEDIA=tape` (#435): `RUN"` on a CPC 464 without a disc drive loads its `game-cpc464.cdt`, whose `GAME` (the BASIC loader with `!` before each file name: no cassette messages) loads the SUB file from the tape and CALLs the SUB; with `KEYS="4000:x"` the SUB returns, the loader loads `MAIN` from the tape with no "Press PLAY then any key:" and RUNs it; 14000 frames after the PLAY both ROMs are off and the screen state equals the reference, the same as `C-sub_bufs_cpc-cpc464-boot`'s (checked byte for byte when it was made) |
| C-loadscreen_cpc-cpc464-screen | P1 | `games/loadscreen_cpc` (`minimal_jsp_cpc_mode1` with `LOADING_SCREEN PNG=`, a 320x200 4-colour PNG) built for `cpc464` (#381): `RUN"GAME.` runs the loading screen stage, which sets mode 1 and the inks, loads `SCREEN` into the screen and then `MAIN`, the program; at frame 300 `MAIN` is loading, and the screen state (`FIRMWARE=1`) equals the reference: the loading screen, its screen RAM the build's `generated/loading_screen.scr` (checked when it was made) |
| C-loadscreen_cpc-cpc464-boot | P1 | the same build: 800 frames after `RUN"GAME.` both ROMs are off and the screen state equals the reference, the gameplay screen of `C-minimal_jsp_cpc_mode1-cpc464-boot` (#381) |
| C-loadscreen_cpc-cpc464-tapeboot | P1 | the same build, `MEDIA=tape` (#380, #381): 14000 frames after the PLAY the game runs: the screen state of C-loadscreen_cpc-cpc464-boot |
| C-loadscreen_cpc-cpc6128-screen | P1 | `games/loadscreen_cpc` built for `cpc6128` (its `cpc6128/` overlay, map S, #381): the loading screen stage shows the screen at `0xC000` and loads `MAIN`, the boot stage built without its firmware restart, which loads the bank files; at frame 350 they are loading, and the screen state (`FIRMWARE=1`) is the loading screen |
| C-loadscreen_cpc-cpc6128-boot | P1 | the same build: 1000 frames after `RUN"GAME.` both ROMs are off and the game runs on the screen at `0x4000`: the screen RAM of C-loadscreen_cpc-cpc464-boot (#381) |
| C-loadscreen_cpc-cpc6128-tapeboot | P1 | the same build, `MEDIA=tape` (`|TAPE`, #380, #381): 15000 frames after the PLAY the game runs: the screen state of C-loadscreen_cpc-cpc6128-boot, but for pens 14 and 15 (the firmware's flashing inks, not shown in mode 1, stopped at another point) |
| C-loadscreen_wait_cpc-cpc464-held | P1 | `games/loadscreen_wait_cpc` (`loadscreen_cpc` with `LOADING_SCREEN ... WAIT_ANY_KEY=1`) built for `cpc464` (#436): the loading screen stage loads `SCREEN` and `MAIN`, then waits for a key; at frame 1200, no key pressed (without `WAIT_ANY_KEY` the game runs by frame 800), the screen state (`FIRMWARE=1`) is still the loading screen, that of C-loadscreen_cpc-cpc464-screen but for pens 14 and 15, which the firmware flashes |
| C-loadscreen_wait_cpc-cpc464-key | P1 | the same build, `x` typed at frame 1200 (#436): at frame 2000 both ROMs are off and the game runs: the screen state of C-loadscreen_cpc-cpc464-boot |
| C-loadscreen_wait_cpc-cpc6128-held | P1 | `games/loadscreen_wait_cpc` built for `cpc6128` (#436): `MAIN`, the boot stage built with `BOOT_WAIT_KEY`, loads the bank files, then waits for a key; at frame 1400, no key pressed (without `WAIT_ANY_KEY` the game runs by frame 1000), the screen state (`FIRMWARE=1`) is still the loading screen, that of C-loadscreen_cpc-cpc6128-screen |
| C-loadscreen_wait_cpc-cpc6128-key | P1 | the same build, `x` typed at frame 1400 (#436): at frame 2400 both ROMs are off and the game runs on the screen at `0x4000`: the screen state of C-loadscreen_cpc-cpc6128-boot but for pens 14 and 15 (the firmware's flashing inks, stopped at another point) |
| C-loadscreen_mode0_cpc-cpc464-screen | P1 | `games/loadscreen_mode0_cpc` (`loadscreen_cpc`, a `CPC_MODE 1` game, with `LOADING_SCREEN ... CPC_MODE=0`, a 160x200 16-colour PNG) built for `cpc464` (#442): the loading screen stage sets mode 0 and the 16 inks of the screen, loads `SCREEN` and then `MAIN`; at frame 800, with `MAIN` loaded, it waits for a key (`WAIT_ANY_KEY`), and the screen state (`FIRMWARE=1`) is the loading screen in mode 0: its mode, inks and screen RAM render the PNG back pixel for pixel (checked when the reference was made) |
| C-loadscreen_mode0_cpc-cpc6128-screen | P1 | `games/loadscreen_mode0_cpc` built for `cpc6128` (its `cpc6128/` overlay, #442): at frame 350 the boot stage is loading the bank files, and the screen state (`FIRMWARE=1`) is the loading screen in mode 0, as in C-loadscreen_mode0_cpc-cpc464-screen |
| C-loadscreen_mode0_cpc-cpc6128-boot | P1 | the same build (#442): the boot stage, built with `BOOT_LS_MODE=0`, keeps mode 0 until it shows the screen at `0x4000`; 1000 frames after `RUN"GAME.` both ROMs are off and the game runs in its own mode 1: the screen state of C-loadscreen_cpc-cpc6128-boot but for the inks of pens 4-15 (the loading screen's, not shown in mode 1) |
| C-loadscreen_mode2_cpc-cpc464-screen | P1 | `games/loadscreen_mode2_cpc` (`loadscreen_cpc` with `LOADING_SCREEN ... CPC_MODE=2`, a 640x200 2-colour PNG) built for `cpc464` (#442): at frame 800, waiting for a key (`WAIT_ANY_KEY`), the screen state (`FIRMWARE=1`) is the loading screen in mode 2, its mode, 2 inks and screen RAM rendering the PNG back pixel for pixel |
| C-loadscreen_mode2_cpc-cpc6128-screen | P1 | `games/loadscreen_mode2_cpc` built for `cpc6128` (#442): at frame 350 the screen state (`FIRMWARE=1`) is the loading screen in mode 2, as in C-loadscreen_mode2_cpc-cpc464-screen |
| C-loadscreen_mode2_cpc-cpc6128-boot | P1 | the same build (#442): the boot stage, built with `BOOT_LS_MODE=2`, keeps mode 2 until it shows the screen at `0x4000`; at frame 1000 the game runs in its own mode 1: the screen state of C-loadscreen_cpc-cpc6128-boot |
| C-palette_cpc-cpc464-boot | P1 | `games/palette_cpc` (`minimal_jsp_cpc_mode1` with `CPC_SET_INK` flow rules on `Screen01`, #433: from second 3 of each game `PEN=0 FW=1`, `PEN=2 FW=BRIGHT_GREEN` and `PEN=BORDER FW=BRIGHT_RED`; `END_OF_GAME` at second 10) built for `cpc464`: 500 frames after `RUN"GAME.`, in the first game after its second 3, both ROMs are off and the screen state equals the reference: the screen RAM of `C-minimal_jsp_cpc_mode1-cpc464-boot`, with pen 0 in blue (hardware ink 0x04), pen 2 in bright green (0x12) and the border bright red (0x0c), instead of `CPC_PALETTE`'s black and bright red and the black border |
| C-palette_cpc-cpc464-reset | P1 | the same build at frame 750, in the second game before its second 3: the engine set the start inks and border back when the first game ended (#433): the screen state of `C-minimal_jsp_cpc_mode1-cpc464-boot` |
| C-palette_cpc-cpc6128-boot | P1 | `games/palette_cpc` built for `cpc6128` (its `cpc6128/` overlay, map S, the flow code at 0x8000 and above, #433): at frame 700, in the first game after its second 3, both ROMs are off and the screen state is that of C-palette_cpc-cpc464-boot, on the screen at `0x4000` |
| C-palette_cpc-cpc6128-reset | P1 | the same build at frame 950, in the second game before its second 3: the start inks and border are back, the screen state of C-palette_cpc-cpc464-reset on the screen at `0x4000` (#433) |
| C-palette_mono_cpc-cpc464-boot | P1 | `games/palette_mono_cpc` (`palette_cpc` in `CPC_MODE 1_MONO` with `CPC_PALETTE 0,20,26,6`, #514: nine still enemies that share the hero's sprite, in pens 1, 2 and 3 by their `COLOR`, some over each other and one over a BTile; from second 3 of each game `CPC_SET_INK` makes pen 2 bright yellow and pen 3 bright green; `END_OF_GAME` at second 10) built for `cpc464`: at frame 500, in the first game after its second 3, both ROMs are off and the screen state equals the reference |
| C-palette_mono_cpc-cpc464-reset | P1 | the same build at frame 750, in the second game before its second 3: the same screen RAM, with the inks of `CPC_PALETTE` back (#514) |
| C-palette_mono_cpc-cpc6128-boot | P1 | `games/palette_mono_cpc` built for `cpc6128` (its `cpc6128/` overlay, map S, #514): at frame 700, in the first game after its second 3: the screen state of C-palette_mono_cpc-cpc464-boot on the screen at `0x4000` |
| C-palette_mono_cpc-cpc6128-reset | P1 | the same build at frame 900, in the second game before its second 3: the inks of `CPC_PALETTE` are back (#514) |
| C-minimal_jsp-cpc464-f1 | P1 | `games/minimal_jsp` built for `cpc464` with memory map F1 (`MAKEVARS="CPC_CRT_ORG_CODE=0x1200"`: the program from `0x1200` instead of the default `0x0100`, map F3, #367, #382, #456; the build's map check fails if it does not start there) loads with `RUN"GAME.` on a CPC 464 and boots to gameplay: 500 frames later both ROMs are off and the screen state equals the reference, the same as `C-minimal_jsp-cpc464-boot`'s |
| C-default_jsp-cpc464-menu | P1 | `games/default_jsp` built for `cpc464` through its `cpc464/` overlay (the 48K-style variant, #365, D14: its own `Game.gdata`, the shared one with `PLATFORM cpc464`, `CPC_MODE 1_IMASK` (4 colours, graph-only sprites, #399), a `CPC_PALETTE` and a `CPC_COLOR_MAP`, and no `LOADING_SCREEN`; no banking: every screen in the one resident dataset, the `CODESET` functions and both songs in the main program) boots from its disc to its menu: 500 frames after `RUN"GAME.` both ROMs are off and the screen state equals the reference (the border, the title and the four options, joysticks 1 and 2 for the CPC, #357) |
| C-default_jsp-cpc464-intro | P1 | the same build with `KEYS="400:1"` (the menu shows between frames 300 and 350, #399): 1 picks the keyboard in the menu; 500 frames after `RUN"GAME.` the intro shows its last, biggest text box ("Get all items and kill all enemies!") and the screen state equals the reference: the intro's two `input_pause( 100 )` between the growing boxes take 0.1 s each, timed by the 300 Hz interrupt (#400; the old uncalibrated spin took 2 s each, and the first, smallest box was still on the screen) |
| C-default_jsp-cpc464-start | P1 | the same build with `KEYS="400:1 700:x"` (the menu shows between frames 300 and 350, #399): 1 picks the keyboard in the menu, x ends the intro's wait for a key; 1000 frames after `RUN"GAME.` the game is on its first screen, Screen02, and the screen state equals the reference (the hero at its start, the trees, the two stairs, the four crumbs, the ghost, three lives and the title) (#365). `SYNC=350` (#482): the grass (random) and the ghost do not depend on the load time |
| C-default_jsp-cpc464-stairs | P1 | the same build and keys, then 33 taps of P (right) at frame 800 and 100 taps of A (down) at frame 1350 (the 4-colour build moves the hero less a tap, #399; JSP v0.4.4 more, #450, and the cheaper collision checks too, #523): the hero walks to Screen02's left stairs, whose hotzone warps it to Screen01 (`WARP_TO_SCREEN`); a ghost takes one life, and the hero starts again at the top left. 1700 frames after `RUN"GAME.` the screen state equals the reference: Screen01 (its obstacles, decorations, the heart and key items), two lives, the title (#365). `SYNC=350` and `NOSPRITES=1` (#482): the walk does not depend on the load time, and the hero and the ghosts are not compared |
| C-default_jsp-cpc464-cellmaps | P1 | C-default_jsp-cpc464-stairs (4 colours, cells of 16 bytes) on a build with cell maps (#530): Screen02 and Screen01, whose BTILEs with state, decorations and items are drawn over the grid; the screen state equals the reference, that of C-default_jsp-cpc464-stairs. `LOG`: the build says how much they take |
| C-default_jsp-cpc6128-menu | P1 | `games/default_jsp` built for `cpc6128` through its `cpc6128/` overlay (#413: the shared `Game.gdata` with the CPC settings of the `cpc464` one and `PLATFORM cpc6128`; memory map S: datasets 0-2 and codeset 0 in bank 5, the engine's banked code, the Arkos2 player and both songs in bank 4) boots on a CPC 6128 with 128K to its menu: 700 frames after `RUN"GAME.` both ROMs are off and the screen state equals the reference (the border, the title and the four options; the menu shows between frames 450 and 550: the boot stage loads two bank files) |
| C-default_jsp-cpc6128-intro | P1 | the same build with `KEYS="650:1"`: 1 picks the keyboard in the menu; 750 frames after `RUN"GAME.` the intro shows its last, biggest text box and the screen state equals the reference |
| C-default_jsp-cpc6128-start | P1 | the same build with `KEYS="650:1 950:x"`: 1250 frames after `RUN"GAME.` the game is on Screen02 (dataset 1, decompressed from bank 5) and the screen state equals the reference (the hero at its start, the trees, the two stairs, the four crumbs, the ghost moved by the banked enemy code, three lives and the title). `SYNC=600` (#482), as C-default_jsp-cpc464-start |
| C-default_jsp-cpc6128-stairs | P1 | the same build and keys, then 42 taps of P (right) at frame 1050 and 100 taps of A (down) at frame 1550: the hero walks to Screen02's left stairs, whose hotzone warps it to Screen01 (dataset 0 from bank 5); a ghost takes one life, and the hero starts again at the top left. 1950 frames after `RUN"GAME.` the screen state equals the reference: Screen01, two lives, the title (#413). `SYNC=600` and `NOSPRITES=1` (#482), as C-default_jsp-cpc464-stairs |
| C-default_jsp-cpc6128-tileblock | P1 | C-default_jsp-cpc6128-stairs on a build with the block of BTile cells shared by the datasets (#516; `SHARED_BTILE_CELLS ENABLED=1` in the case's `SharedCells.gdata`, added by `MAKEVARS`: up to 2048 bytes at `0x0100`, the dataset buffer from `0x0900`): the cells that Screen02 (dataset 1), Screen01 (dataset 0) and Screen03 share are in the block, 404 bytes that the boot stage copies over its own code; the screen state equals the reference, that of C-default_jsp-cpc6128-stairs. `LOG`: the build says it made the block, as the screen is the same without one. `SYNC` (500), keys and frames are all 100 frames earlier than in C-default_jsp-cpc6128-stairs: at 600 the snapshot falls inside the interrupt routine |
| C-default_jsp-cpc6128-cellmaps | P1 | C-default_jsp-cpc6128-stairs on a build with cell maps (#530; `MAKEVARS`: `GDATA_PATCHES`, with a patch that has `SCREEN_STORE CELLMAP`): the plain obstacles of Screen02 and Screen01 come from their grids, and the BTILEs with state, the decorations, the items and the background are drawn as always; the screen state equals the reference, that of C-default_jsp-cpc6128-stairs. `LOG`: the build says it made the cell maps |
| C-blobs-cpc6128-boot | P1 | `games/blobs` built for `cpc6128` through its `cpc6128/` overlay (#414: the shared `Game.gdata` with the CPC settings of `default_jsp`'s `cpc6128` one, `GFX_BACKEND JSP` among them, and no `LOADING_SCREEN`; memory map S: the datasets and codeset 0 in bank 5, the engine's banked code in bank 4) boots on a CPC 6128 with 128K to gameplay, with `KEYS="650:1 950:x"` as C-default_jsp-cpc6128-start (1 picks the keyboard in the menu, x ends the intro's wait for a key): 1250 frames after `RUN"GAME.` both ROMs are off and the screen state equals the reference, the game on its first screen, Screen02; and (`.psgregs`, `PSG_REGS`, #429) the PSG holds what the menu's `SOUND_CONTROLLER_SELECTED` effect (ITEM, played from bank 4) wrote last, with no music to write over it: R4 = 74 (its tenth frame's period), R5 = 0, R7 = 59 (only tone C on), R10 = 0 (its end). `SYNC=600` (#482): Screen02's random grass does not depend on the load time. The same case (the screen), on the same frames, keys and `SYNC`, for each of the other 128K test games with a `cpc6128/` overlay: |
| C-crumbs-cpc6128-boot | P1 | `crumbs`, the same case (#414) |
| C-damage_mode-cpc6128-boot | P1 | `damage_mode`, the same case (#414) |
| C-default-cpc6128-boot | P1 | `default`, the same case (#414) |
| C-get_weapon-cpc6128-boot | P1 | `get_weapon`, the same case (#414), 150 frames earlier (`SYNC=450`, 1100 frames): at 600 the snapshot fell inside the interrupt routine (#522), and at 500 with JSP v0.6.1 (#526) |
| C-monochrome-cpc6128-boot | P1 | `monochrome`, the same case (#414), 50 frames earlier (`KEYS="600:1 900:x"`, `SYNC=550`, 1200 frames): with the smaller program of #527 the snapshot at 600 fell inside the interrupt routine (#526) |
| C-vortex2-cpc6128-boot | P1 | `vortex2`, the same case (#414): its Vortex2 player and both songs are in bank 4, with the engine's banked code; the music plays in the menu and in the game (checked by hand from the snapshots' PSG registers, #414). `PSG_FRAMES=1250` (#427): `C-vortex2-cpc6128-boot.psg` passes if the PSG registers of a second run at frame 1250, in the game, differ from those at 1200: the in-game song plays |
| C-vortex2-cpc6128-bank4 | P1 | `vortex2` with its datasets in bank 4 (#542; `MAKEVARS`: `GDATA_PATCHES`, with a patch whose `BINARY_DATA` fills the banks 5, 6 and 7 through codesets 0, 1 and 2), after the engine's banked code, the Vortex2 player and both songs: Screen02 (dataset 1) and then Screen01 (dataset 0), where a hotzone of the patch warps the hero after a few steps, are unpacked from there with the music tick paging the same bank; the screen state, Screen01, equals the reference, made without the `BINARY_DATA` (the datasets in bank 5). `LOG`: banktool put both datasets in bank 4. `.psg`: the music plays, 50 frames later in a second run the PSG registers differ |
| C-colour_themes-cpc6128-dark | P1 | `games/colour_themes` built for `cpc6128` through its `cpc6128/` overlay (`doc/design/COLOUR-THEMES.md`: `CPC_MODE 1`, `SCREEN_STORE CELLMAP`, a `GAME_FUNCTION TYPE=USER_CELLS_LOADED`), `KEYS="500:cc 700:1"`: the third theme of the menu, Dark, and the game; 1000 frames after `RUN"GAME.` the screen state equals the reference: the inks of the theme, and pen 3 only in the picture, that the function leaves out, and in the lives, that are not in the screen; the walls and the rug (cell map) and the door (a BTILE of the dataset) have pen 2 in its place |
| C-colour_themes-cpc6128-again | P1 | the same build and start, then 20 taps of P (right) at frame 1000: at the door the game ends; C at 1400 (the theme Colourful) and 1 at 1600: 1900 frames after `RUN"GAME.` the second game is in the colours of the graphics, the door too: what the first one changed in the dataset is not there, as each game loads it again at its start (`game_state_reset_initial()`) |
| C-sub_bufs_128-cpc6128-sub | P1 | `games/sub_bufs_128` built for `cpc6128` through its `cpc6128/` overlay (#419, #422: its own `Game.gdata`, three CPC SUBs run by the boot stage with the firmware off, as on ZX 128: `lowmem` loaded at 0x9000 and swapped to 0x1400, over the boot stage's payload; `codebuf` loaded compressed at 0xA000 and decompressed to 0x8000; `window` loaded and run at 0x6000, in the bank window); each sets the screen at 0xC000 itself, copies the ROM font, shows its name and waits for a key read from the keyboard matrix: the boot stage loads the bank files and the SUBs, then runs `lowmem` (from about frame 650); 800 frames after `RUN"GAME.` it still waits (no key is typed), both ROMs are off and the screen state equals the reference ("THIS IS LOWMEM SUB" in white on red, "** PRESS ANY KEY **") |
| C-sub_bufs_128-cpc6128-sub2 | P1 | the same build with `KEYS="800:x"`: x ends `lowmem`'s wait, it is swapped back, and the boot stage decompresses and runs `codebuf`; 1100 frames after `RUN"GAME.` it still waits for a key and the screen state equals the reference ("THIS IS CODEBUF SUB" in white on blue) (#422) |
| C-sub_bufs_128-cpc6128-sub3 | P1 | the same build with `KEYS="800:x 1100:x"`: the boot stage runs the third SUB, `window`; 1400 frames after `RUN"GAME.` it still waits for a key and the screen state equals the reference ("THIS IS WINDOW SUB" in white on green): with sub and sub2, the SUBs run in GAME_CONFIG order (#422) |
| C-sub_bufs_128-cpc6128-boot | P1 | the same build with `KEYS="800:x 1100:x 1400:x"`: the three SUBs return, the boot stage unpacks the program to 0x8000 (over `codebuf`) and starts it; 1900 frames after `RUN"GAME.` both ROMs are off and the screen state equals the reference (Screen01: the hero, the Live decoration, three lives; the screen RAM is the one of the #419 reference, pen 2, unused in mono, keeps `window`'s green) (#422) |
| C-sub_bufs_cpc-cpc6128-sub | P1 | `games/sub_bufs_cpc` built for `cpc6128` through its `cpc6128/` overlay (#427: its own `Game.gdata`, three CPC SUBs at the edges of what a 6128 SUB may use, each padded to its size): `top`, 0x60 bytes loaded and run at 0xFFA0, its last byte at 0xFFFF, in the firmware's screen; `edge`, 0x400 bytes at 0xA2FC, its last byte at 0xA6FB (`load_limit` - 1); `below`, 0x60 bytes (shorter than an AMSDOS record) at 0xA29C, right below `edge` and loaded after it. The boot stage gives AMSDOS each SUB's `LOAD_ADDRESS` as its 2K buffer: a buffer write past a short SUB would break `edge` (from `below`) or wrap onto the boot stage at 0x0000 (from `top`). The boot stage runs `top` first: it turns pen 0 and the border bright red, the colour its last byte (0xFFFF) holds, and waits for a key; 800 frames after `RUN"GAME.` it still waits (no key is typed), both ROMs are off and the screen state equals the reference (red, `top`'s code on the bottom row) |
| C-sub_bufs_cpc-cpc6128-sub2 | P1 | the same build with `KEYS="800:x"`: the boot stage runs `edge`; 1100 frames after `RUN"GAME.` it still waits for a key and the screen state equals the reference ("THIS IS EDGE SUB" in white on magenta, pen 2's colour from `edge`'s last byte, 0xA6FB): `edge` was loaded whole up to `load_limit` - 1 and the load of `below` after it broke none of its code, which comes first, right above `below` (#427) |
| C-sub_bufs_cpc-cpc6128-sub3 | P1 | the same build with `KEYS="800:x 1100:x"`: the boot stage runs `below`, which turns pen 2 and the border orange; 1400 frames after `RUN"GAME.` it still waits for a key and the screen state equals the reference (`edge`'s message on orange) (#427) |
| C-sub_bufs_cpc-cpc6128-boot | P1 | the same build with `KEYS="800:x 1100:x 1400:x"`: the three SUBs return, the boot stage unpacks the program to 0x8000 and starts it; 1900 frames after `RUN"GAME.` both ROMs are off and the screen state equals the reference (Screen01; pen 2, unused in mono, keeps `below`'s orange) (#427) |

---

## 8. Tier P — performance, coverage and soak

| ID | Pri | Test |
|---|---|---|
| P-01 | P2 | game-loop iteration cost: T-states between consecutive `check_flow_rules` calls (span check, each difference `/ 8`; since #214 minus the time the loop spends halted waiting for the next frame), after a warm-up, worst and average per game over a scripted run; the script logs partial sums every N iterations and the runner adds them up (32-bit script integers overflow on long runs); recorded in `tests/perf/budgets.txt`, regressions beyond a threshold reported. As built: below |
| P-02 | P2 | ISR cost per game with and without tracker: recorded (the budget itself is owned by U-sound-06). As built: below |
| P-03 | P3 | optional: per-function profile (`--profile`), joined with the bank table and per-bank maps; ROM time shares page keys with RAM, so the profile of an identical run that exits at `@main` is subtracted |
| P-04 | P3 | optional: engine code coverage (`--coverage --export-skoolkit`; block starts are marked `c`): functions with no executed block over all U and I runs. Coverage counts from power-on, so loader/SUB code that ran at addresses later used by the engine is excluded by address range |
| P-05 | P2 | soak: 30 000+ frames of deterministic pseudo-random input (fixed-seed generated script; the alphabet excludes `Y` (pause) and, in menus, the redefine-keys option) on every ZX game in `games/` (the CPC games are skipped until epic #120 phase 2), with the standard guards and script assertions each iteration through the offsets (lives ≤ max, `active_bullets` ≤ max, hero inside the game area, `enemies_alive + enemies_killed` ≤ total, where the total is `GAME_NUM_TOTAL_ENEMIES`, the enemies active at game start since #174: the bound assumes no `ACTIVE=0` enemy gets enabled, true for every game in `games/`). As built: below |
| P-06 | P3 | heap high-water mark per game against `BUILD_MAX_HEAP_SPRITE_USAGE`. As built: below |

**As built (task 42, #165): P-01, P-02, P-06.** `make test-perf [ONLY=game,...]`
runs `tests/perf/run.sh`: for every ZX game of `games/` (14; the CPC games are skipped until epic #120 phase 2), built as shipped
through tier I's build cache (`run-integration.sh` stops after its
functions when sourced, so the two tiers share
`tests/results/integration/<game>/`, `BUILD_ONLY`/`NOBUILD` included), one
JNEXT run of `tests/perf/perf.jds` (`jdspp.pl --guards i`, 6000-frame bound)
in `tests/results/perf/<game>/`, judged by `tests/perf/check.pl` against
`tests/perf/budgets.txt`; cases `P-01-<game>`, `P-02-<game>`,
`P-06-<game>`, accounted with `tests/perf/test.conf`. The figures of every
game go to `tests/results/perf/report.txt` and the run's budget lines to
`tests/results/perf/budgets.measured` (to update the budgets, review and
copy them). The run, with no wait on game state:
- Input: `1` held 4 of every 64 frames from frame 200 (menu keyboard
  option, the "any key" of loading screens and SUBs); after the first game
  start one of P, A, O, Q held 50 of each 64 frames in turn, SPACE 4 in the
  middle; never Y, 2, 3, 4. Press/release, not pulses: pulses queue behind
  each other. Games that end restart through the menu.
- **Deviation, screen tour**: a scripted walk would see one or two screens,
  so every 150 frames of the window the next `check_flow_rules` call is made
  to warp to the next screen (0, 1, …, `MAP_NUM_SCREENS` − 1), as a
  `WARP_TO_SCREEN` action does, keeping the hero's position: every game
  crosses all its screens and datasets, which P-01's worst case and P-06's
  high-water mark need. It writes `game_state` (`MUTATES=1`). The first
  iteration of a game never warps, since it already draws a screen.
- Window: 3000 frames from 100 frames after the first game start (the
  warm-up); then the PERF lines, exit 0.
- P-01: the engine work of one game-loop iteration: `(CYCLE` difference`)
  / 8` between consecutive `check_flow_rules` calls of one game (the span
  that ends a game is not one), minus the time the CPU spent halted in it.
  Since #214 the loop executes `halt` when an iteration did not cross a
  frame, so a span is about one frame or more; the script times each halt
  from its execution (an `on execute` over `run_main_game_loop`'s range,
  opcode 0x76 at `PC`) to the `on interrupt` that ends it. The time of a
  beeper effect, which stops the loop, is not counted either (from
  `beeper_play_pending_fx` to the return to `check_loop_flags`, or to the
  loop where the call is a jump, on 48K). Worst, and the average from partial
  sums logged every 1000 iterations and added up by `check.pl`. FAIL when the worst or the average is more than the threshold
  (15 %) above the budget, or the game has no budget; a figure more than
  15 % below its budget passes with "under budget". **Busy-loop check**
  (#214): every iteration either halts until an interrupt or crosses a
  frame, so a game runs at most one iteration per frame; P-01 FAILs when
  the window (3000 frames) had more iterations than frames (`PERF P01 LOOP
  <frames> <halts>`), as a loop without the halt would on every game whose
  iteration takes less than a frame. Before #214 the loop did not `HALT`,
  so the average mixed iterations that ran the per-frame steps with idle
  ones (about 4 per frame); it now counts only iterations that run them, so
  the averages are 1.02 (`default_jsp`, whose iterations already took
  about 3 frames) to 13 times the old ones while the worst is
  unchanged. The figures depended on D-54: **the budgets come from the CI
  container's builds** (z88dk v22110, JNEXT 1.5.1 and 1.5.0 giving the same
  figures; since #417 z88dk v23854, run in JNEXT 1.5.0), and a build whose **D-54 probe** shows the miscompile reports
  `P-01 FAIL` (a regression of the #199 engine workaround; before #199 the
  host's builds reported `P-01 SKIP #199`) with its figures. The probe, on the
  game's own code (no guest code can be added to a shipped game): at every
  entry of `hero_animate_and_move`, which only `do_hero_actions` calls past
  its `RUN_ONLY_ONCE_PER_FRAME` guard, the guard's static
  (`_do_hero_actions___last_frame_<n>`, from `main.map`) must equal
  `current_time.frame`; more than half mismatched means D-54 (host before
  #199: all, or all but one, of 980–15 000 checks; container: 0–7 of
  980–2900, an ISR between the store and the call).
- **P-01 budgets re-recorded, no figure kept (2026-12-29).** The nightly run
  failed `default_jsp` (worst 4.20 M, budget 2.22 M) with no change of the
  engine's speed: the hero died, with its blocking beeper effect (2.1 M), in
  the pass that drew a screen (2.1 M). That is the event behind the "two
  values by the code layout" of the paragraphs below, with another: a warp
  of the screen tour in the first pass of a game, that drew two screens
  (traced on `default` and `default_jsp`).
  Both are left out now, and all the budgets come from one container build of
  d85f38af (JNEXT 1.5.19). `blobs`, `crumbs`, `default`, `get_weapon`,
  `monochrome` and `vortex2` go down from 3.8–4.8 M to 2.4–2.7 M. Builds of
  06eef876 and b19d224a, whose layouts differ, agree within 2.3 % in the worst
  figures and 8 % in the averages.
- **History: P-01 budgets from one build (#257).** Since #217 fixed D-02
  every clean build of a commit gives the same TAP (two container builds
  of 4b345ca, 2026-12-08: all 13 identical; their `main.map` symbols too),
  and two JNEXT runs of one build gave the same figures, so the budgets
  are the `budgets.measured` of one container build (4b345ca, JNEXT 1.5.1),
  threshold 15 %, except the jumpy figures below. The worst loop pass of
  some games still took one of two values depending on the code layout,
  which changed between commits and between toolchains: on the host's
  z88dk v23854 `default` (4.80 M) and `monochrome` (4.12 M) hit the upper
  value, 79 % and 48 % above this build's 2.68 M and 2.78 M. Those figures
  kept the previous upper value (the maximum over the #216 and #214
  builds) until the event behind it was identified: `blobs` worst and
  average (its average varied 26 % over layouts), `crumbs`, `default`,
  `monochrome` and `vortex2` worst. Against the old budgets the
  other averages moved by −10.7 % (`default`) to +0.3 %, the other worst
  figures by at most 0.2 %.
- **JSP budgets re-recorded (#310).** After JSP v0.2.0/v0.2.1 (#307, #314)
  `default_jsp` and `minimal_jsp` come from one container build of
  b569c16a (JNEXT 1.5.1, 2026-12-13), the other games' are unchanged:
  `default_jsp` worst 5.82 → 5.73 M, average 215 k → 195 k (−9.4 %);
  `minimal_jsp` 1.79 → 1.72 M, 85.7 k → 75.5 k (−11.9 %). `default_jsp`'s
  worst is the upper of its two layout values (the hero hit twice on
  Screen02, each hit a blocking beeper effect, as found in #314's review;
  ~4.57 M without), so no
  figure is kept. Host build (v23854) of the same commit: `default_jsp`
  5.65 M / 194 k, `minimal_jsp` 1.65 M / 75.1 k.
- **Installed JNEXT 1.5.0 (#316).** The budgets were run in the 1.5.1
  source build; the installed 1.5.0, then the suite's JNEXT, gave the
  same figures to the T-state on container builds (2026-12-13):
  `default_jsp` and `minimal_jsp` of d9dd57e5 (same sources as b569c16a),
  and `minimal`, `mapgen`, `damage_mode` and `sub_bufs_48` of 4b345ca.
- **JSP budgets re-recorded for JSP v0.3.0 (#320).** After the move to
  JSP v0.3.0 (redraw optimizations) `default_jsp` and `minimal_jsp` come
  from one container build of c7f9a45b (JNEXT 1.5.0, 2026-12-15), the
  other games' are unchanged: `default_jsp` worst 5.73 → 5.28 M (−7.8 %),
  average 195 k → 111 k (−42.9 %); `minimal_jsp` 1.72 → 1.37 M
  (−20.6 %), 75.5 k → 40.8 k (−45.9 %). `default_jsp`'s worst is still
  the upper of its two layout values: the pass (frames 807–881) holds a
  hero hit (frame 847) and its blocking beeper effect, so no figure is
  kept. Host build (v23854): `default_jsp` 5.65 M / 194 k → 5.20 M /
  110 k, `minimal_jsp` 1.65 M / 75.1 k → 1.30 M / 41.7 k.
- **Host builds: P-01 over budget is SKIP (#265).** The budgets come from
  the pinned container's toolchain; on a host build (z88dk 2.4, v23854)
  code layout alone puts `default`'s figures 8–14 % over its budget
  (container: +6.6 %), close enough to the threshold that a host run could
  fail with no engine change. The build's toolchain is the zcc version line
  that tier I's build cache records (`tests/results/integration/<game>/toolchain`,
  passed to `check.pl --toolchain`); `budgets.txt` names the budgets' own
  (`toolchain v26997-37960a1a59-20261221` since #506, the z88dk 2.5 CI
  image, the line's last word; the hosts' z88dk 2.5 prints
  `v26997-37960a1a59-20261210`, so it is not the budgets' toolchain). When the two differ, a figure over the threshold reports `P-01 SKIP not judged,
  toolchain <v> is not the budgets' <v> (#265): over 15 %: …` with the
  figures, and does not fail the run; every other P-01 FAIL (busy loop,
  D-54 probe, no budget) still fails. Builds of the budgets' toolchain (CI,
  and `NOBUILD=1` runs of container `BUILD_ONLY` caches) are judged as
  before. P-02 and P-06 are not affected: P-02 has no budget, and P-06
  compares the heap's high-water mark with the same build's
  `BUILD_MAX_HEAP_SPRITE_USAGE`. T-lib-06 checks both sides.
- **History: P-01 budgets were maxima over builds (#216).** Until #217
  fixed D-02, container builds of one commit differed in data layout
  (datagen's output order). The layout
  changes the run's timing and, it seems, the run's events (`srand` is
  seeded from `current_time` at game start; the event behind the worst's
  upper values was not identified). Over 12 independent container builds
  of the same commit (2026-12-06) the worst iteration spread
  (max − min) / min was 55–80 % on `blobs` (2.77–4.52 M), `crumbs`,
  `default` (2.68–4.82 M), `monochrome` and `vortex2`, 0–3 % on the others;
  the average 85 % on `blobs` (21.9–40.5 k), 34–62 % on `crumbs`,
  `damage_mode`, `default`, `monochrome`, 10–16 % on `get_weapon` and
  `vortex2`, ≤ 1 % on the rest. The worst takes a few discrete values per
  game, so a single build was not a budget then (the first budgets were,
  and the nightly failed `blobs` +63 %, `monochrome` +58 %). Each budget
  was the maximum of each column over those 12 builds' `budgets.measured`,
  the threshold 15 %. Checked on 4
  further container builds: P-01 passed on all 13 games each time, the
  highest figure +1.1 % over its budget (`default` average). Fixing the
  seed and anchoring the input to the game start (as tier I does) was tried
  and rejected: on 4 builds the worst still spread 38–55 % (`monochrome`,
  `vortex2`, `default_jsp`) and the average 16–25 % (`blobs`,
  `damage_mode`, `get_weapon`, `monochrome`, `vortex2`). Cost: on a game
  with a spread, a regression is caught only when it lifts that build's
  figure 15 % above the largest layout's (task 42's +100-step loop mutant
  added about 26 k T-states to `minimal`'s average: by arithmetic, not
  re-run, that is over 15 % of every average budget but `default_jsp`'s,
  even on the lowest `blobs` layout); on the games without a spread the
  rule was as tight as before. On the games with a spread a figure more
  than 15 % under budget was normal, so it passes with "under budget", not
  a request to lower the budget.
- **History: P-01 budgets re-recorded for #214.** With the halt an iteration's
  average counts only the per-frame work, so the averages changed: they were
  the maxima over 8 fresh container builds of one commit (2026-12-08), and
  their spread shrank, since the idle iterations whose number depended on
  the layout are gone: 26 % on `blobs` (81.9–103.5 k), 3–4 % on `default`
  and `vortex2`, at most 1 % on the rest (it was up to 85 %). The worst
  iteration is unchanged by the halt (a screen switch, which never halts):
  where the 8 builds saw the same discrete value as #216's 12, they agree
  within 0.25 %, but none of the 8 hit the upper values of `crumbs`
  (3.83 M) or `monochrome` (4.14 M), so each worst budget was the maximum
  over both sets (20 builds): #216's figure where it is higher (those two,
  and by at most 0.25 % `damage_mode`, `default`, `minimal`,
  `minimal_jsp`, `sub_bufs_48`, `vortex2`). New averages: 30 k (`mapgen`), 35–36 k
  (`minimal`, `sub_bufs_*`), 82–108 k (the SP1 games with enemies), 86 k
  (`minimal_jsp`), 215 k (`default_jsp`). Validated on 3 further container
  builds: P-01 passed on all 13 games each time (39 PASS per build), the
  highest figure +0.23 % over its budget (`vortex2` average). Busy-loop check: a mutant without the halt fails
  `P-01-minimal` (14 843 iterations in 3000 frames, 0 halts; host build,
  the check comes before the D-54 check); on a correct container build
  every game runs fewer iterations than frames (`default_jsp` 988 with 24
  halts, `minimal` 2883 with 2851). On a game whose iterations take more
  than a frame anyway (the host's `default`) a missing halt is not seen,
  and does not matter there.
- P-02: every ISR from the first `interrupt_enable_periodic_isr_tasks` to
  the end of the window, `service_interrupt` to `@@isr_reti@@`, in two
  classes: with the tracker (`tracker_specific_do_periodic_tasks` ran in it)
  and without (48K and tracker-less games; the menus of tracker games).
  Recorded only: PASS when ISRs were measured.
- P-06: every block the z88dk allocator creates (`__heap_allocate_block`,
  DE + BC = its end) moves the high-water mark; every allocation failure
  (`error_enomem_zc`) is counted; FAIL on a failure or a mark past the
  heap's end marker (`BUILD_MAX_HEAP_SPRITE_USAGE` − 2 bytes from the heap
  start, `_malloc_heap`). On every SP1 game the mark is exactly the size
  minus 14 (the 6-byte mutex is inside the size, datagen's 20-byte margin
  is not used): datagen's formula is exact for the largest screen. JSP
  games have no heap (their sprites come from a static pool): FAIL on any
  allocation.
- Figures (container builds of the first budgets, task 42; host v23854 in
  brackets where it differs by more than 2 %): worst iteration 0.55 M
  (`minimal`, `sub_bufs_*`) to 5.8 M T-states (`default_jsp`; a screen
  switch with a dataset change), average
  2.7 k–210 k (host 14 k–216 k: D-54 runs the steps in most iterations;
  since #214 30 k–215 k, see above);
  ISR 547 T-states average (648 worst) in games without a tracker, 1190 in
  the menus of tracker games, 4334–4968 average and 7622–8942 worst with
  the tracker (host: 534, 1195, and within 1 % with the tracker).
- Wall time: see §9 "`test-full` as built".

**As built (task 43, #166): P-05.** `make test-soak [ONLY=game,...]` runs
`tests/soak/run.sh`; `make test-full` runs it last, after `test-perf` and
`test-coverage`, with `JNEXT_COVERAGE=0` (no coverage export). In the
nightly CI its games build in the `build` job (`BUILD_ONLY=1`) and it runs
in its own `soak` job (`NOBUILD=1`, two shards, 120-minute limit each), in parallel with
`emu` (§9 "`test-full` as built"). Files: `tests/soak/run.sh`, `soak.jds`,
`gen-input.pl` and `test.conf` (`SEED=1`, `START=1`, `FRAMES=30000`,
`XFAIL`). The runner sources `tests/lib/run-integration.sh` and reuses the
tier I build cache (same key, same `BUILD_ONLY`/`NOBUILD`); the script
includes `tests/lib/tier-i.jds` (seed fix, `EV` trace) and gets the tier I
guards (`jdspp.pl --guards i`). The limits come from each game's generated
`game_data.h`. Results go to `tests/results/soak/<game>/` (`run.log`,
`trace.ev`, the generated includes, `time`). Cases per game, with the game
as the variant (XFAIL keys `<case>@<game>`): `P-05` (the last input frame
reached with no guard hit; its line gives games played, game ends and game
overs), `P-05-lives`, `P-05-bullets`, `P-05-area` and `P-05-enemies`. The
four invariants are checked at every `check_flow_rules` hit, in one combined
`on execute` rule. Each one FAILs once, at its first violation, with the
seed and the frame. Frames count from power-on, so `SOAK_SEED=` and
`SOAK_FRAMES=` reproduce a failure. No case passes unless it was
evaluated: if no game started or the invariants were checked fewer than
100 times in all, all five cases report FAIL ("not evaluated", with the
counts). That is a few seconds of gameplay at P-01's slowest average
iteration; 3000 frames give 20 491 checks on `minimal` and 1230 on
`blobs`; on `minimal` 100 frames give none and 150 frames 5, and both
fail.

- **Input held back until the program runs**: input starts at the first
  instruction run in RAM at or above `0x5D00`, the loaded program (frames
  77-125). Before that, JNEXT types `LOAD ""` through the keyboard, and
  random keys garble it.
- **One stream drives every controller**: QAOP/SPACE, Sinclair 1 (`6`-`0`)
  and Kempston at once, so the controller chosen in the menu does not matter.
- **Menu keys pressed alone**: `1`, `2` and `3` come one step in 16, with
  every other key up, because the menus read `input_capture_scancode()`,
  which returns the first keyboard row with a key down (`in_inkey()`, which
  reports no key while several are down, until #362). Since 2026-12-30 every
  key is up for some frames before a menu key (4, or less after a short step
  with no keys): the menu of `colour_themes`
  waits for that (`input_wait_nokey()`), and with seed 1 no `1` came after a
  free keyboard, so no game started. That moved the input of every seed: the
  counts and the frames given above and below are older. `4` (redefine) and `Y` (pause) never occur:
  `gen-input.pl` dies if they would.
- **Lives**: the bound is `HERO_NUM_LIVES` plus, for each `INC_LIVES` action
  run in the current game, the largest `INC_LIVES` value in the game's flow
  rules. It does not read the hero's `MAX_LIVES`, at which `INC_LIVES`
  saturates (#175): the cap only lowers the count, so the bound holds.
- **Hero area**: the limits are datagen's `HERO_MOVE_XMIN..XMAX` and
  `YMIN..YMAX`. Since D-07 was fixed (#169) the engine stops the hero
  exactly at them.
- **No #199 gate**: the invariants do not depend on loop timing. The
  counts (games, game overs) differ between toolchains; the verdicts do
  not (below).

Seed 1, 30 000 frames, on 2026-12-06: every game passes all five cases on
the host toolchain (z88dk v23854: 65 PASS, 12 688 s wall) and on the CI
container's builds run with `NOBUILD=1` (v22110, before #417: 65 PASS, 12 029 s), with
identical verdicts. No defect found. `blobs`, `crumbs`, `default`,
`default_jsp`, `get_weapon`, `monochrome` and `vortex2` played 2 to 11
games each, ended by game over; `damage_mode`, `mapgen`, `minimal`,
`minimal_jsp` and `sub_bufs_*` played one game for the whole run; no game
reached its end. Wall time per game was 487 to 1734 s on a host shared
with other test runs, and about 700 s once the load dropped: the soak runs
slightly slower than real time (30 000 frames = 600 s), so the 13 games
take 3.3 to 3.5 h in sequence. That fits a nightly job but not a pull
request job; per-game parallel runs would cut it. Its own CI job keeps it
out of `emu`'s 6 h budget; on a runner the 16 games take 455 to 988 s
each, with JNEXT 1.5.0 (§9 "`test-full` as built"). With JNEXT 1.5.52,
where the script rules that do not fire cost nothing, they take 49 to 76 s
each, 16 min in all, with the same verdicts (run 53186775820).

Mutants, each in a scratch copy, seed 1: `active_bullets += 3` in
`bullet_add()` (banked `bullet.c`) fails `P-05-bullets` on `minimal` at
frame 267 (`active_bullets=5`). The hero's top and left clamps moved 2
pixels out (`hero_animate_and_move()`, banked `hero.c`) fail `P-05-area`
on `minimal` at frame 357 (`x=6`). `num_lives += 2` instead of
`--num_lives` (`src/hero.c:382`) fails `P-05-lives` on `blobs` at frame
1870 (`lives=5 max=3`).
`enemies_killed += 2` (`collision.c:84`) fails `P-05-enemies` on `blobs` at
frame 3657 (`alive=5 killed=2 total=6`).

Cost: every persistent `on execute` rule makes JNEXT check each emulated
instruction, which dominates the run. On `minimal`, 3000 frames take 117G
host instructions with the script and 57.7G without one.

**As built (task 44, #167): P-03, P-04.** Reports, not verdicts: neither
adds a case. Both are opt-in modes of the existing runners, which
`make test-full` and the nightly turn on.
- **P-03**: `PROFILE=1 make test-perf` gives tier P's run of every game
  (`perf.jds`, above) `--profile`, then runs the same script once more with
  one rule added, `on execute @main do exit 0 end`, also profiled
  (`<game>/base/`). `tests/perf/profile.pl` subtracts the base profile key
  by key (a key is the 8K page and the PC's offset in it): that removes the
  loader, the SUBs and the ROM time before `main`; a key with less time in
  the run than in the base run is an error (the two runs were not
  identical). The rest goes by page to a map: RAM below 0xC000 and bank 0
  to `main.map`, the engine's code bank (`ENGINE_CODE_MEMORY_BANK`) to the
  banked code map, a codeset's bank (`bank_bins.cfg`) to its map, a key
  whose last PC is below 0x4000 to ROM; in a map, to the closest code label
  at or below the address (type `addr`, a code section, public or with a
  leading underscore: C functions and the SP1/z88dk library entries), time
  below the first label in one entry (the code SP1 keeps in its sprite
  structures on the heap). Per game `tests/results/perf/<game>/profile.txt`
  (every function), and the top 10 of every game in
  `tests/results/perf/profile.txt`, each headed with the toolchain of the
  build. A failure to profile is a runner error (the run fails), not a case.
  The subtraction matters on the 128K games: ROM 0 and RAM bank 0 share
  pages 0–1 (ROM 1 and bank 1 pages 2–3), and SP1 lives in bank 0 at
  0xD1ED and above, so 64–160 keys per 128K game hold both ROM time
  before `main` and SP1 time after it (none on the 48K games, whose code
  at 0xC000 and above never shares a key with ROM time).
- **P-04**: `JNEXT_COVERAGE=1` makes `tests/lib/jnext.sh` add `--coverage
  --export-skoolkit <run dir>/coverage` to every JNEXT run, so tiers U and I
  record coverage in their normal runs (no run is repeated). `make
  test-coverage` (`tests/perf/coverage.pl`) then finds the runs in the
  result trees, whatever their number: tier U
  `tests/results/<program>/<variant>@<target>/`, tier I
  `tests/results/integration/I-*/` (not `perf/`, `build/` nor the tier I
  caches); each run's build is the directory of the tape it loaded
  (`jnext.out`). Engine functions are the `code_compiler` symbols with a
  leading underscore whose source is under `engine/`, up to the next
  function; one is covered in a run when a `c` block of the control file of
  its page overlaps it (home 0x4000–0x7FFF pages 10–11, 0x8000–0xBFFF pages
  4–5, 0xC000–0xFFFF pages 0–1; banked code pages 2N, 2N+1 of its bank).
  Exclusion: the loader (`asmloader.map`, `__head`..`__tail`) and every SUB
  (from its `ORG_ADDRESS`, else `LOAD_ADDRESS`, for the size of
  `build/generated/sub_<name>.bin`; SUBs are built without a map, so both
  addresses are read from the `Load SUB`/`Run SUB` blocks of the generated
  `asmloader.asm`) are address ranges at home addresses; their executed
  blocks do not count, and a function executed only inside
  one is listed as not covered, marked "loader/SUB range only". The report,
  `tests/results/coverage/report.txt`, gives the runs counted (and those
  without coverage), the toolchains (tier I caches record theirs; tier U
  builds record none, `unknown`), each run's count, the blocks dropped by
  the exclusion, and the engine functions not covered in any run, with the
  number of runs whose build has them. Unexecuted code is not a defect by
  itself: the list is where tests are missing, or where code is dead in
  the games and programs as built.
- **Deviation**: the exclusion only drops blocks, it cannot restore
  coverage hidden under them: coverage is a set of bytes, not a time
  series, so engine code that later runs at an address where the loader or
  a SUB ran is not seen. In today's builds no engine function overlaps
  those ranges (the loaders end below the code, the SUBs run in the SP1
  and dataset buffers), so no function is affected; T-lib-06 shows the
  marking on a synthetic one. SUBs are assumed to run with the home banks
  paged (the loader runs them so).
- **Measured** (development host, z88dk v23854, JNEXT 1.5.1; the reports
  of the CI container's builds differ, see D-54): `PROFILE=1` adds one
  run of about 1 s per game and no measurable time to the 13-game tier P
  run (134–175 s with or without it, the spread being the host's load);
  `JNEXT_COVERAGE=1` adds 4 % to the 25 primary tier U runs (127 → 131 s)
  and nothing measurable to tier I; `make test-coverage` takes 1 s; the
  exports are about 150 KB per run (60 KB of control files; the nightly
  does not upload the `.bin` images). Over the 25 primary tier U runs and
  `I-minimal-boot`: 206 engine functions in the builds, 13 never executed
  (the banked copies of `btile_get/set_tile_type`,
  `dataset_get_banked_btile_ptr`, `cell_to_pixel_coord`,
  `pixel_to_cell_coord`, `arkos2_wrapper`; `debug.c`'s six functions and
  `show_heartbeat`). Each report reacts to a mutant: a 300-step busy loop
  in `check_game_pause` moves it from 40th (0.42 %) to 1st (56.6 %) in
  `minimal`'s profile; with its call removed from the game loop,
  `check_game_pause` and `controller_pause_key_pressed`, covered in
  `controller` `base@48:sp1`, are listed as not covered.

---

## 9. CI

Before task 15, CI (`.github/workflows/build-test-games.yaml`) only built
the 13 games on pushes to `main`, in the unpinned
`zxjogv/rage1-z88dk:latest` image. Task 15 replaced it with `test-fast`
(`.github/workflows/test-fast.yaml`) and task 22 added `test-emu`
(`.github/workflows/test-emu.yaml`), which replaced the phase 0 spike,
and task 23 added `test-full` (`.github/workflows/test-full.yaml`).

| Job | Trigger | Runs | Budget |
|---|---|---|---|
| `test-fast` | every push and PR, all branches | tier B (native targets) + tier T (in two parallel jobs, #251); replaces today's `build-test-games` job (`make all-test-builds` stays as a make target); a third job, `cpc-units`, runs tier U on the CPC (§6a, #366: it needs the pinned image's z88dk to build the CPC side, #383) | ≤ 35 min (estimate from the spike: about 30) |
| `test-emu` | every push and PR | tier U primary targets + tier I (built in two parallel jobs, #215) | ≤ 45 min (estimate from the spike: about 40) |
| `test-full` | nightly + manual | `make test-full`: tiers B (with B-21), T, U full matrix, I, P; tier C in its own job, `cpc` (#426) | no limit; reports as artifacts |

- **Phase 0 spike** (task 3, done): a throw-away boot test of `minimal`
  (the later `I-minimal-boot`) in GitHub Actions with a pinned JNEXT and the
  reference SD image, `.github/workflows/ci-spike.yaml` with
  `.github/ci-spike/minimal-boot.jds`, run through `tests/lib/jnext.sh`
  (both deleted by task 22, #145). It answered Q1 and recorded the Q2 card. Run
  47503876542 (2026-12-05), cold and warm cache, both PASS:

  | Step | Time |
  |---|---|
  | start the `rage1-z88dk` container (image pull) | 30–63 s per job |
  | build `minimal` in the container | 61 s cold, 37 s on the re-run |
  | build the 13 games (`build-test-games` run 47499082117) | 17 min 55 s, about 83 s per game |
  | install JNEXT (`.deb` download, `apt-get update`, install) | 13–30 s |
  | SD card, cold: download + patch by JNEXT / save to cache | 6 s / 3 s |
  | SD card, warm: restore from cache (78 MB compressed) | 3 s |
  | SD card SHA-256 check (1 GB) | ≤ 1 s |
  | boot run (`run_main_game_loop` reached at frame 141, bound 1000) | 1 s |
  | whole boot job (setup, install, card, run, artifact upload) | 30 s cold, 47 s warm |

  So builds dominate and emulation is negligible: per-job JNEXT setup is
  under 1 min and a run is seconds. **Budgets**: `test-fast` builds about
  20 games (20 × 37–83 s, about 28 min at the 13-game average) plus tier T
  and the container start: ≤ 35 min (the spike-time estimate; tier B is 23
  builds since task 13, see "`test-fast` as built"). `test-emu` makes 23
  tier U builds (small, like `minimal`: about 50 s each, about 19 min) and
  the 13 games of
  tier I (about 18 min; measured on CI, #162's 14 tier I builds took about
  9 min, see "`test-emu` as built"), plus JNEXT setup and runs (a few minutes): about
  40 min, ≤ 45 min. If task 22 measures more, tier U and tier I go in two
  parallel jobs (each job has its own checkout and `build/`, so this needs
  no task 45); only if that is not enough is task 45 brought forward or the
  per-push set reduced.
- **Tier I times** (task 8, development host, one build at a time): `minimal`
  built in 73–90 s with the host z88dk and 69 s in the pinned container
  (podman), `default` in 149 s; the I-minimal-boot JNEXT run (verdict at
  frame 161, bound 1500) about 1.5 s; a whole `make test-integration` with
  the cache up to date 2–3 s. So tier I time is its builds, about one per
  game, and the cache (§3.10) removes them when nothing the build reads has
  changed.
- **Toolchain pinning matters for references**: the container's z88dk and
  the development host's (v23854-20251005) build different `minimal`
  tapes (16826 vs 16722 bytes). Both JNEXT versions reach the verdict at
  frame 141 on each tape, but the cycle differs by one T-state between
  the two builds, while it is identical across JNEXT 1.5.0/1.5.1 and
  hosts for the same tape. Reference files (§3.8) must therefore be made
  from builds of the pinned container (`make test-update-refs` run in it),
  not from the host toolchain.
- **Container**: pin the image (built from `docker/`) by digest; Perl test
  dependencies (`Test::More` is core). The spike's run 47503876542 used
  `zxjogv/rage1-z88dk:latest` with digest
  `sha256:6b03e294dbc622c25325c576e84c11be87bf57f7c3b0476eca3fef77de57a027`,
  and `test-fast` pins that digest (Fedora 40, perl 5.38.2, prove, git
  2.44). It has every Perl module that `tests/` and the tools under test
  use (only `Modern::Perl` is missing, used by `tools/dsopt.pl`,
  `xorenc.pl` and `xordec.pl`, which no test runs), but no
  `rsync`, which `make new-game` (the B-01@template build) needs: the job
  installs it with `dnf install -y -q rsync` (34 s on CI, 14 s locally;
  Fedora 40 is past its end of life, so this step breaks when its
  repositories are archived: then rsync goes into `docker/Dockerfile`
  with the next image).
  `docker/Dockerfile` starts `FROM fedora:latest` and
  `build-z88dk-docker.yaml` pushes `:latest` on every Dockerfile change, so
  a rebuilt image is a new toolchain: moving the pin is a deliberate change
  made together with the reference files.
  Moved 2026-12-18 (#416, #417): `docker/Dockerfile` now starts
  `FROM fedora:45` with z88dk 2.4 (v23854, as on the hosts), the workflow
  pushes `:build` and `:test`, and `test-fast`, `test-emu` and `test-full`
  pin `:test` at
  `sha256:1dacbd28659e66e0ff8bf0d7be55387c172bf9e29a9d4ff1649d34505a34df07`.
  #271: RAGE1 requires z88dk 2.5 (commit `37960a1a59`, v26997); 2.4 no
  longer builds it. `docker/Dockerfile` builds 2.5, runs as uid 1000, and
  its images are versioned with RAGE1 (`:<version>-build`,
  `:<version>-test`, built by hand by `build-z88dk-docker.yaml`). The jobs
  pin the 0.7.0 images by tag and digest: `test-full`'s tier C job, `cpc`,
  `zxjogv/rage1-z88dk:0.7.0-test@sha256:0f9fd0907b9c814f5c17805cbb77a52ec7547f21675f48960cb628fb7642c7e7`
  (Caprice32, Xvfb, xdotool), every other job
  `zxjogv/rage1-z88dk:0.7.0-build@sha256:21d6398912f653ebd3851dad09d8717824b40dac4f8f2a73ee97d171db0c1f56`;
  a reference made in the 2.4 image is re-recorded in them when a 2.5
  build changes it.
- **`test-fast` as built** (task 15): one job in the pinned container,
  triggered by `push` and `pull_request` on all branches (a PR from a branch
  of the repository therefore runs it twice) and `workflow_dispatch`; steps
  `make test-build` then `make test-tools` (tier T runs even when tier B
  failed, but never at the same time), each failing the job on any failed
  case (`tl_summary` / `prove` exit status); `tests/results/` (build logs,
  `build.cases`, `tools.log`) is uploaded as the `test-fast-results`
  artifact on every run; `timeout-minutes: 60` guards against a hang (the
  35-minute budget is a target, not the limit); `permissions: contents:
  read`, since the job builds pushed and PR code. Before the builds the
  checkout is marked `safe.directory` (#196): B-15 runs `git status` as
  the container's root on a checkout owned by the runner user, which git
  otherwise refuses as "dubious ownership". First CI run 47523394433:
  26 min 33 s (tier B 24 min 19 s, tier T 39 s, artifact 620 KB); run
  47526001155: 22 min 03 s (tier B 20 min 22 s), both with 16 builds.
  Measured locally in the pinned image (podman, development host): tier B
  16 builds (13 games, 2 release, template; 142 PASS) in 26 min, tier T 29
  files in 1 min. These measurements predate task 13 (#136), which brought
  tier B to the 23 builds below; the first CI run with them gives the
  current time.
  - **Split in two parallel jobs** (#251), each in the pinned container
    with its own checkout and `build/`, `timeout-minutes: 60` (`variants` 90,
    since run 51929032388 did not finish in 60), and the
    trigger and permissions above. `native`: `PART=native make
    test-build` (the 13 native-target builds of `games/`, with B-15),
    then `make test-tools` as above; it uploads `test-fast-results-native`.
    `variants`: installs rsync, then `PART=variants make test-build` (every
    other tier B run: the CPC builds of `CPC_GAMES` (since #426; in
    `native` before), `@release`, `@noweapon`, `template`, `maxds`,
    `invalid`, `external`, `@repro`); it uploads
    `test-fast-results-variants`. Both mark the checkout `safe.directory`
    (B-15 and B-18 run git as the container's root). Each job fails on
    any failed case, so the workflow fails if either does. `PART` is read
    by `tests/build/run.sh` (unset: every run, as `make test-build` and
    `test-full` use it; with `FULL=1`, B-21 belongs to `variants`; any
    other value is an error; `SHARD=i/n` runs one in n of its runs, for the
    nightly). Until #251 one job ran everything: 23-37
    min over the 8 runs before #251 was filed, and later (runs
    48574450173, 48596198312, 48600367454, 48601031789: job 38 min 16 s, 46 min 38 s, 41 min 20 s,
    35 min 51 s; tier B 36 min 11 s, 44 min 10 s, 39 min 06 s, 34 min
    01 s; tier T 48-74 s). The split follows those runs' per-build times:
    the native builds took 966-1314 s and the other runs 1075-1336 s
    (`default@repro` 396-497 s and `minimal@repro` 231-277 s are the
    largest), so with tier T on the `native` side each job carries
    about 17-23 min. Measured on CI, first run of the split jobs (run
    48627960863, commit 7448379e, 2026-12-10; job wall times, setup
    included): `native` 19 min 29 s, `variants` 23 min 58 s.
- **`test-emu` as built** (task 22, #145): `.github/workflows/test-emu.yaml`,
  triggered like `test-fast` (`push` and `pull_request` on all branches,
  `workflow_dispatch`), `permissions: contents: read`. Two jobs, as in
  the spike, because the builds and JNEXT cannot share an environment: the
  pinned container is Fedora 40 (Fedora 45 since #417), for which JNEXT has no package, and the
  `ubuntu-24.04` host where the pinned `.deb` installs has no z88dk (and
  references need container builds anyway).
  - `build-units` and `build-integration` (#215), two parallel jobs, each
    on `ubuntu-latest` in the container pinned by the same digest as
    `test-fast`, with `timeout-minutes: 90` (runs 51929032392 and
    52585644585 did not finish in 60): `BUILD_ONLY=1 make
    test-units` (primary targets) and `BUILD_ONLY=1 make
    test-integration`. Each uploads its own `tests/results/` (staged
    games, builds, build checks; tier I caches) as `test-emu-builds-units`
    and `test-emu-builds-integration` (kept 1 day). Until #215 one `build`
    job ran both tiers one after the other, and it neared its 60-minute
    limit: 35 min 39 s with the tier U primaries and I-minimal-boot (run
    47627857627), 44 min 41 s with 14 more tier I builds (run
    47637535985). The two trees cannot collide: tier U writes
    `tests/results/<program>/`, tier I `tests/results/integration/`, and
    no tier U program is called `integration`. Both checkouts are marked
    `safe.directory`, because tier I's cache key runs `git ls-files` as
    the container's root on a checkout owned by the runner user.
    Measured on CI, run 47646260720 (fb0e8fd, with #157 and #158): tier U
    builds 31 min 31 s, tier I builds 1 min 57 s (I-minimal-boot only),
    `emu` 2 min 14 s, whole workflow 33 min 51 s (tier U 340 PASS, 45
    XFAIL, 8 SKIP over 24 runs; tier I 2 PASS). The wall time is now
    bounded by the tier U job. The tier I job grows with #162 and #163:
    #162's 14 builds took about 9 min of the old single job (44 min 41 s
    minus 35 min 39 s).
  - `emu` (`ubuntu-24.04`, `needs` both build jobs, runs unless cancelled,
    so a failed build is accounted as `CASE B-01 FAIL` by the JNEXT runs):
    downloads both artifacts into `tests/results/` (each download with
    `continue-on-error`, so that a missing artifact leaves its builds
    missing, which the NOBUILD=1 runs account as `CASE B-01 FAIL`, instead
    of skipping both tiers), installs the pinned
    JNEXT 1.5.52 `.deb` (SHA-256 checked), restores the SD card from
    `actions/cache` (key `jnext-sdcard-<SHA-256>`) or fetches it with
    `jnext --sdcard-download-confirm`, checks its SHA-256 before it is
    saved to the cache, then runs `NOBUILD=1 make test-units` and, even if
    that failed, `NOBUILD=1 make test-integration` with `JNEXT_SD_CARD`
    and `JNEXT_SD_SHA256` set. `tests/results/` minus every `jnext/`
    directory (the per-run `JNEXT_CONFIG_DIR`, where the card's hard link
    lives during a run) is uploaded as `test-emu-results` on every run.
    1.5.52 is the pinned `JNEXT_VERSION`, so jnext.sh prints no
    version `WARNING:` (see **JNEXT** below).
  - Either tier failing fails its step and the workflow.
  Today's sets: tier U `collision` `base@48:sp1`, tier I `I-minimal-boot`
  (2 builds). Measured locally (podman, pinned image; host JNEXT 1.5.1 and
  1.5.0): builds 92 s for both, JNEXT runs 3 s for both; so the CI time
  is about 4–6 min (two container/runner starts, JNEXT install and card,
  artifacts). It grows by about 50–90 s per tier U program on its primary
  targets and per tier I game, in line with the estimate above (about
  40 min at 23 tier U and 13 tier I builds); not yet measured on CI.
  The container's z88dk before #417 (v22110) miscompiles `U-collision-05`'s
  expected-value expression `( p << 8 ) | ( p / 8 )` (the shifted byte is
  overwritten before it is stored); the host's v23854 does not. Fixed in
  the test with a `(uint8_t)` cast on `p / 8` (#145).
- **`test-full` as built** (task 23, #146): `.github/workflows/test-full.yaml`,
  triggered by `schedule` (daily at 03:17 UTC) and `workflow_dispatch`,
  `permissions: contents: read`, no `timeout-minutes` except on `soak` and
  `cpc` (GitHub's 6 h job limit applies). It runs the tiers of `make test-full`
  split into the two jobs of `test-emu`, plus a third for P-05, with the same container digest, JNEXT `.deb`, SD-card
  cache key and SHA-256 pins. Since 2026-12-30 `build`, `soak` and `cpc` are
  matrices of jobs (`fail-fast: false`): with one `build` and one `soak` job
  the run took 7 to 9 h, 4 to 6 h of it some 150 builds in a row, and
  3 h the soak, which waits for them. `SHARD=i/n` (`tl_shard` of
  `tests/lib/testlib.sh`, for `test-build`, `test-units`, `test-soak` and `test-cpc`) runs
  one build in n, so a new test goes to a shard by itself; T-ci-01 (tier T)
  checks that no shard is missing. Times of the first two runs, 52721658198
  (it failed in one soak game) and 52740071946 (all passed): `build` 31 to
  71 min and 31 to 83, `cpc` 20 to 53 and 23 to 53, `emu` 18 and 21, `soak`
  25 to 44 and 33 to 47. In all 1 h 54 min and 2 h 52 min, 43 min of the
  second waiting for a free runner (GitHub gives an account 20 at a time).
  With `variants` in two jobs (run 53157325399, one failed check, the message
  of B-21 before #536): they took 38 and 41 min, `build` 29 to 66, `cpc` 24
  to 56, `emu` 10, `soak` 29 to 47, and the whole run 1 h 55 min.
  With JNEXT 1.5.52 (run 53186775820, all passed): `build` 33 to 61 min,
  `cpc` 17 to 50, `emu` 11, `soak` 3 to 4, and the whole run 1 h 19 min:
  - `build` (container), seven shards: `native` (`PART=native make test-build`,
    `make test-tools`), `variants-1` and `-2` (`PART=variants BUILD_ONLY=1
    FULL=1 SHARD=i/2 make test-build`; one job until 2027-01-01, 57 to
    95 min), `units-1` to `units-3` (`BUILD_ONLY=1 FULL=1 SHARD=i/3
    make test-units`, the full matrix) and `games` (`BUILD_ONLY=1` with
    `test-integration`, `test-perf` (task 42) and `test-soak` (task 43),
    which share the build cache, so one job builds their games), each tier
    even if the one before failed; each uploads `tests/results/`
    (tier B and T results included) as `test-full-builds-<shard>` (kept 1
    day). `emu` downloads them all into one `tests/results/`, `soak` only
    `games`.
  - `emu` (host, runs unless cancelled): card as in `test-emu`, the
    distribution's `libyaml-perl` (`jdspp.pl` reads `etc/rage1-config.yml`
    for 128K targets; YAML is the only non-core Perl module the host side
    uses; `test-emu`, 48K primary targets only, does not need it yet), then
    `NOBUILD=1 FULL=1 make test-build` (B-21's boots), `NOBUILD=1 FULL=1
    make test-units`, `NOBUILD=1 make test-integration` and `NOBUILD=1
    make test-perf` (task 42), each even if
    the previous one failed; uploads `tests/results/` minus every `jnext/`
    as `test-full-results`.
  - `soak` (host, task 43, #166; runs unless cancelled, in parallel with
    `emu`, two shards (five until 2027-01-01), `timeout-minutes: 120` each): the same setup as `emu` except that it
    does not save the card to the cache (`emu` does; two saves of one key
    would race), then `NOBUILD=1 make test-soak SHARD=i/2`; uploads
    `tests/results/soak/` minus every `jnext/` as `test-full-soak-results-<i>`.
    In one job the soak took about 3 h with JNEXT 1.5.0, too long to add to `emu`.
  - `cpc` (container, #426; in parallel with the others, needs none,
    `timeout-minutes: 180` per job): tier C (§7a), all the cpc464 and
    cpc6128 scenarios, the tape ones included (#437), in a matrix of
    jobs since #445, one per shard, `fail-fast: false` (each shard runs
    even if another fails; any failure fails the workflow): `cpc464-disc-1`
    and `-2` (`make test-cpc CPC_PLATFORM=cpc464 CPC_MEDIA=disc SHARD=i/2`),
    `cpc6128-disc-1` to `-3` (`CPC_PLATFORM=cpc6128 CPC_MEDIA=disc
    SHARD=i/3`) and `tape` (`CPC_MEDIA=tape CPC_TAPE=1`); until 2026-12-30
    the two platforms had one job each. T-ci-01 (tier T) checks that the shards run every
    scenario once. All in the same pinned image (`:test`, with Caprice32 and Xvfb since #417;
    the job installs xdotool, which
    `tests/lib/cap32.sh` needs and the image lacks, and sets `CAP32DIR` to a
    directory linking the image's `/opt/caprice32/cap32` and
    `/etc/cap32.cfg`, the config with the image's ROM paths); each job
    uploads its `tests/results/cpc/` as `test-full-cpc-results-<shard>`.
    One job ran all of them until #445: 37 scenarios (19 builds) took
    1 h 40 min on `main` (2026-12-19), almost all of it the builds (4-6.5
    min each; a scenario that reuses the build before it, about 5 s), and
    the 72 of epic #420 would have passed the 180 minutes. Estimated from
    those figures (about 5.8 min a cpc6128 build, 4.3 min a cpc464 one,
    2.5 min a tape load): `cpc464-disc` 28 scenarios, 15 builds, about
    65 min; `cpc6128-disc` 39 scenarios, 19 builds, about 110 min;
    `tape` 5 scenarios, 5 builds, about 40 min. Not in `test-fast`:
    measured locally in the pinned image (podman, development host, the
    build slots shared with other runs; #426 after #415), the 33 scenarios
    took 88 min (5297 s; 66 PASS, 19 builds of 3-6 min each, about 7 s of
    emulation per scenario), well over `test-fast`'s 35-minute budget.
    Until #426 no workflow ran tier C, and plan decision D26 (the
    CI image cannot build `cpc-banked-test`) kept the cpc6128 builds out
    of CI; since #417 the image builds them.
  - B-21 is split like tiers U and I, because its "build" entries boot in
    JNEXT (`tests/build/run.sh`, `BUILD_ONLY`/`NOBUILD` added by #146).
    With `BUILD_ONLY=1 FULL=1` tier B runs as usual, except that a forced
    build that built keeps its TAP and `main.map` in its run
    directory and is neither booted nor accounted (no `build.cases`);
    rejections and failed forced builds are accounted there. `NOBUILD=1
    FULL=1` builds nothing: it boots and accounts only those left
    unaccounted, with the same boot code (`tb_forced_boot`) and verdicts
    as a plain run (only exit 0 is `B-21` PASS, exit 3 with a clean
    `run.log` is `B-21` FAIL, anything else `B-21-run` FAIL), and reports a
    missing build as `B-21-run@<tag> FAIL` (never XFAIL). `NOBUILD=1`
    without `FULL=1` is an error. Plain runs are unchanged.
  - Any failed tier fails its step and the workflow. `make test-full` itself
    is not called (it would build and run in one environment); the steps
    are its tiers in the same order.
  - Tier P (task 42, #165): its 13 games share tier I's build cache, so
    `BUILD_ONLY=1 make test-perf` builds the games tier I did not; the
    figures are in `tests/results/perf/report.txt` in `test-full-results`.
    Measured locally: the 13 container builds 2041 s (88–250 s each), then
    the JNEXT runs on the host 382 s (17–60 s each, JNEXT 1.5.0; 1.5.1
    gives the same figures); host builds and runs (z88dk v23854, the
    container building alongside) 3438 s, the runs alone 337 s (12–62 s).
  - P-03 and P-04 (task 44, #167): the `emu` job's tier U and tier I steps
    run with `JNEXT_COVERAGE=1` and its tier P step with `PROFILE=1`; a
    last step, `make test-coverage`, writes the P-04 report. Both reports
    (`tests/results/perf/profile.txt`, `tests/results/coverage/report.txt`)
    are in `test-full-results`, without the coverage `.bin` images. `make
    test-full` does the same.
  - A `schedule` runs only on the default branch, so the nightly starts
    when the epic reaches `main`; it also shares `main`'s SD-card cache.
    Measured locally (podman, pinned image, then host JNEXT 1.5.0), the
    `build` job's steps: `BUILD_ONLY=1 FULL=1` tier B 41 min 43 s (30 runs,
    215 PASS, 36 XFAIL; 4 forced builds left to boot), tier T 64 s, the 4
    `collision` builds 339 s, the `minimal` tier I build 67 s; the `emu`
    job's steps: B-21 boots 20 s (4 runs, 4 PASS, 4 XFAIL D-31), tier U
    11 s (52 PASS, 8 XFAIL over 4 runs), tier I 3 s (2 PASS). With `hero`
    (#147) the full matrix is 9 tier U builds (about 13 min), so about 1 h
    today plus container, runner and JNEXT setup; it grows by about
    50–90 s per tier U variant@target and per tier I game. Verified on CI
    (#146, a temporary `push` trigger since reverted): run 47557455355
    green in 51 min 13 s (tier B 215 PASS, 36 XFAIL; B-21 boots 4 PASS,
    4 XFAIL D-31; tier U full matrix 131 PASS, 17 XFAIL, 9 SKIP over 9
    runs; tier I 2 PASS). The run before it, 47550295966, failed every
    128K tier U run for lack of the Perl YAML module on the host, now
    installed.
- **Tier B per push**: the 13 games, the 2 release builds, the template,
  `maxds` (with two short datagen and dataset builds) and the B-14
  rebuilds of `minimal` and `default` (4 each): 25 builds. Task 14 adds
  no compiling build: B-20 is a `make mem` after each build (seconds),
  B-03's five cases stop in datagen or before it, and B-18 is one more
  `minimal` build (it stopped at `Makefile.game`'s parse until D-27 was
  fixed, #242); B-21's forced builds run only in `test-full`. Tier T's
  T-cov-01 was planned to run datagen in the shared `build/`; as built
  (#144) it stages and runs datagen in a temporary directory, so it does
  not keep tier T from running concurrently with a build.
- **JNEXT** (Q1): the releases of `jorgegv/jnext` have Ubuntu 24.04
  and 26.04 `.deb`s, Fedora 44/45 `.rpm`s, a flatpak, and macOS, Windows,
  source and web builds. CI installs `jnext_1.5.52_ubuntu24.04_amd64.deb`,
  pinned by version and SHA-256
  (`88912fccb107aebb202954ae5675cf68836c8b432c713bfd283d8b4201333cc1`; 1.5.0
  until 2027-01-01, whose debugger script rules that did not fire slowed the
  emulation down),
  with `apt-get install` on the `ubuntu-24.04` runner host (named, not
  `ubuntu-latest`, so the package keeps matching the OS). The game is built
  in the RAGE1 container (`fedora:latest`, no Fedora release guaranteed) by
  a separate job, and the TAP and the map files reach the JNEXT job as
  an artifact. The plan's [V] facts were verified with 1.5.1 (a local
  source build, unreleased), and `JNEXT_VERSION` in `tests/Makefile` was
  1.5.1 until #316 pinned it to 1.5.0, then the installed `jnext` and the
  version CI installed, so neither the host nor CI printed the
  version-mismatch `WARNING:`.
  The boot of `minimal` is identical on both (same frame and cycle for
  the same tape), and every tier passes with 1.5.0 against the references
  and budgets made with 1.5.1 (#316). To move to another release, change
  `JNEXT_VERSION` in `tests/Makefile`, the four `JNEXT_*` pins of
  `test-emu.yaml` and of `test-full.yaml`, and check that
  `--sdcard-download-confirm` still makes the same card.
- **SD card** (Q2): the reference is the image `jnext
  --sdcard-download-confirm` makes: JNEXT 1.5.0, 1.5.1 and 1.5.52 download
  `https://www.specnext.com/distro/26.11a/sn-emulator-26.11a.zip` and patch
  it into `jnext-sdcard.img` (1 GB), SHA-256
  `5a787d8be10453f3b142c8afe8c4f99041a953fae6f9eb7465b97e9857154c3c`
  (identical on the development host and on the runner). CI fetches it on
  a cache miss into a temporary `JNEXT_CONFIG_DIR`, keeps only
  `jnext-sdcard.img` in `~/jnext-card/`, checks the SHA-256 and only then
  saves it with `actions/cache` (key `jnext-sdcard-<SHA-256>`; a cache made
  on a branch is visible only to that branch and its children, so task 22
  should let `main` create it). `JNEXT_SD_CARD` points at it and
  `JNEXT_SD_SHA256` holds the pin, which `jnext.sh` checks before every run.
  The NextZXOS image is never committed or uploaded as an artifact
  (copyright); the results upload excludes `jnext/`. A newer JNEXT may
  fetch a newer distribution: then the pin and the references are updated
  together.
- **Artifacts** on failure: run logs, magic-port output, screenshots, audio
  CSVs.

---

## 10. Known defects found while writing this plan

Found by reading the code and, where marked, by running tools. Status
**code** = found by reading the code and checked by an independent reviewer;
**run** = reproduced by running a tool. None has been reproduced in the
emulator yet. Each gets a test (§3.9 decides when it becomes an XFAIL with an
issue). None is fixed as part of this plan, except D-21, D-23, D-24 and
D-53 (§1).

| ID | Area | Defect | Status | Test |
|---|---|---|---|---|
| D-01 | datagen / 128K memory | Max dataset size uses `base_code_address` (0x8184) instead of the IV table (0x8000) as the top of the free area: a dataset may be 388 bytes too large and overlap the heap (since a863ab1); the `Makefile-128` size check uses the same value | code; run (`B-04@maxds`: a dataset of 8955 bytes passes datagen and the Makefile with a true limit of 8572); fixed (#219: datagen's `BUILD_MAX_DATASET_SIZE`, which the `Makefile-128` size check reads from `game_data.h`, now stops at `interrupts_128.iv_table_addr`, where the heap ends) | T-datagen-08, B-04, B-08, U-banking-03 |
| D-02 | datagen | Output depends on Perl hash order: dedupe arena size, arena layout and btile indexes (and so what lands in each bank; the screen→dataset mapping itself comes from the `.gdata`), `SOUND_*` define order, state dump (verified with several `PERL_HASH_SEED` values). A fixed `PERL_HASH_SEED` did not pin it: with a seed, Perl's key order still follows every earlier hash insert, and `Data::Compare` (rule dedupe) and `Data::Dumper` key their tables by reference addresses, which change from run to run (two datagen runs of `blobs` with seed 1 differed; with `PERL_PERTURB_KEYS=0`, or with an address-free `Data::Compare`, the C sources did not). Also `zx_colors_best_fit` (`PNGFileUtils.pm`) broke distance ties in hash order. Fixed in #217: sorted keys in `jigsaw_dedupe`, the `SOUND_*` defines and the per-dataset generation, `Sortkeys` in the dump, a tie-break by colour in the best fit | fixed (#217) | B-14a, B-14c, T-datagen-01, T-btile-01, T-datagen-10, T-datagen-11, T-png-01 |
| D-03 | flow | `WARP_TO_SCREEN` requested from a `WHEN GAME_EVENT` rule, or from an ENTER_SCREEN rule after a screen switch, is lost (loop flags are reset before it is consumed). From EXIT_SCREEN it redirects the warp in progress (a feature, documented in DATAGEN.md, #171); at game start it works. **Fixed (#220)**: the loop-flag reset keeps a pending warp, `check_flow_rules()` clears it after the switch; the EXIT_SCREEN redirect is unchanged | code; run (U-map-03 on 48:sp1: both warps lost; U-map-03-exit: the EXIT_SCREEN warp redirects); fixed (#220) | U-map-03 |
| D-04 | collision | One bullet can kill several enemies in one frame; `active_bullets` (u8) underflows until the next reset (screen change, death or new game) | code; run (U-collision-03: two enemies killed, `active_bullets` 255, all four targets); fixed (#221: `collision_check_bullets_with_sprites()` stops the enemy loop after the bullet's first kill) | U-collision-03 |
| D-05 | hero | `hero_check_tiles_below` keeps calling `hero_handle_hit` for every HARMFUL cell under the hero. With 1 life, the first hit sets `F_GAME_OVER` without moving the hero; the second harmful cell decrements again, wrapping lives from 0 to 255, and then takes the "lives left" branch, which moves the hero to the start position. With more lives the hero is moved to the start position after the first hit, so more lives are lost only if that position is harmful too (and then in the same tick: the cell loop reads the cells under the hero's new position) | code; run (U-damage-02 on 48:sp1 and 128:sp1: with 1 life lives end at 255; with 3 lives and a harmful start all three are lost in one tick); fixed (#222: the cell loop only notes a HARMFUL cell, one `hero_handle_hit()` after the loop) | U-damage-02 |
| D-06 | hero | HARMFUL tiles ignore advanced-mode immunity | code; run (U-damage-04 on 48:sp1 and 128:sp1: harmful damage one tick after an enemy hit, with `IMMUNITY_PERIOD=20`); fixed (#223: in advanced mode `hero_check_tiles_below` makes no hit while the hero is immune) | U-damage-04 |
| D-07 | hero | Right/bottom movement limits (`(R+1)*8-1-w`) differ by one pixel from datagen's `HERO_MOVE_XMAX/YMAX` (`(R+1)*8-w`). Owner decision (2026-12-07): the hero may touch the last pixel of the game area | code; run (`U-hero-03-rb`: 231/159 against 232/160); fixed (#169: `hero_animate_and_move()` clamps at `(R+1)*8-w`, datagen's `HERO_MOVE_XMAX/YMAX`) | U-hero-03, T-datagen-07-xymax |
| D-08 | hero | `hero_reset_position` does not set the animation frame pointer; a warp before the first move draws a NULL frame (hero invisible on JSP) | code; fixed (#224: `hero_reset_position()` sets `last_frame_ptr` to the steady down frame it draws) | U-hero-06 |
| D-09 | hero | Tile checks use the sprite cell from the previous iteration | code; run (U-hero-07: the pickup one iteration after the first overlap); fixed (#170: `hero_check_tiles_below()` takes the hero's cell from its position, set by `hero_animate_and_move()` in this iteration, not from the sprite, which `hero_draw()` moves there at the end of the loop) | U-hero-07 |
| D-10 | datagen / animation | Enemies without `SEQUENCE_DELAY` get 0 instead of the documented default 1 (`datagen.pl` applies the default only to sprites), and 0 means a ~256-tick pause between sequence repeats (documented for an explicit 0); the restart also skips frame 0. Affects 40 of the 48 enemies in `games/` | code; run (U-enemy-03-default, U-enemy-03-zero: last frame to frame 0 without a pause, all four targets); fixed (#225: `datagen.pl` writes 1 for an enemy without `SEQUENCE_DELAY`; U-enemy-03-default passes; the pause and the skipped frame 0 remain for an explicit 0: D-104) | U-enemy-03, T-datagen-07-seqdelay |
| D-11 | flow | `ENABLE_BTILE`/`DISABLE_BTILE` on a btile without state write at index 0xFF of the state table | code; run (U-btile-06 on 48:sp1: `do_rule_action_enable_btile` writes 01 at `screen_Screen01_asset_state + 0x1FE`); fixed (#226: `do_rule_action_enable_btile()` / `do_rule_action_disable_btile()` ignore a btile whose `state_index` is `ASSET_NO_STATE`, as the hotzone actions do) | U-btile-06 |
| D-12 | bullet | `GAME_AREA RIGHT=31`: `cell_to_pixel_coord` returns `uint8_t`, 32·8 wraps to 0 and every bullet vanishes on its first move | code; the wrap (home copy) run in U-collision-05-cell32 on all four targets; fixed (#227: `cell_to_pixel_coord` returns `int16_t`, home and banked copies) | U-bullet-03 (48K and 128K copies), U-collision-05-cell32 |
| D-13 | datagen | Unknown flow CHECK/ACTION names are not rejected by datagen; the error surfaces as a C compile error | code; fixed (#228: while parsing, each `CHECK` and `DO` name not in datagen's own check/action output format tables (`$check_data_output_format`, `$action_data_output_format` in `tools/datagen.pl`, the same 28 + 28 names as `RULE_CHECK_*`/`RULE_ACTION_*` in `engine/include/rage1/flow.h`; no name in them depends on a target or a build feature) is counted as a configuration error, reported by `run_consistency_checks` with the others; the message names the keyword, the name, and the file and line: `RULE: <file>, line <n>: unknown CHECK name '<name>'`) | T-datagen-03 |
| D-14 | tools | `file_to_compressed_bytes` runs the compressor through a shell and ignores its non-zero exit status: a missing compressor dies later with a misleading "Could not open ….zx0", and a compressor that fails but leaves an output file goes unnoticed; it also leaves temp files | code; fixed (#229: the compressor runs without a shell, a non-zero exit dies naming `z88dk-zx0`, the exit status and its stderr, a missing one dies with "could not execute z88dk-zx0", and the temp files live in a `File::Temp->newdir` removed on every return or die) | T-file-01 |
| D-15 | banktool | The permutation search has no early exit (n! for n datasets) | code; fixed (#230: the search stops at the first permutation that fits, the one it already selected, so every layout is unchanged (old and new outputs byte-identical on the 9 128K games of `games/`, on every T-banktool-01/02 tree and on 500 random trees of up to 8 datasets, 61 of them laid out in an order other than the input order); and it is skipped when the datasets cannot fit: their total size is over the free space of the 5 banks, or one of them is bigger than the largest free space. Still n! when no layout is possible and neither check sees it, or when the first permutation that fits comes late in the order) | T-banktool-03 |
| D-16 | loadertool | SUB overlap check treats touching ranges as overlapping; SUBs not checked against loader, main binary or banks | code; fixed (#231: ranges are half-open in both SUB checks; every SUB's load range, and a compressed SUB's decompressed range, must miss the loader [loader ORG, main start) and the main binary, which the loader loads before any SUB; a swapped SUB's ORG range must miss the loader only, the swap back restores main; banks need no check: they are loaded into pages 1, 3, 4, 6, 7, SUBs with page 0 at 0xC000) | T-loader-02 |
| D-17 | build | 48K SUB with `COMPRESS=1` is accepted by datagen; loadertool then emits an empty `ld de,` operand and the asm loader fails to assemble with a cryptic error | run; fixed (#232: datagen rejects `COMPRESS=1` on a 48K game, `SINGLE_USE_BLOB: <name>: COMPRESS=1 can only be used in 128K mode games`; `Makefile-48` never compresses SUBs) | T-datagen-12 |
| D-18 | timer | `last_sec` is never reset: the first `game_time` increment can happen on the first frame of a game | code; run (`U-game_state-06-first` on 48:sp1 and 128:sp1: `game_time` is 1 after the first iteration of a game started more than a second after the previous one's last timer update); fixed (#233: `timer_reset_all_timers()` sets `last_sec` to `current_time.sec`) | U-game_state-06 |
| D-19 | gfx | SP1 sprites report one extra row and column (`rows+1`, `cols+1`) compared to JSP, so tile checks may differ between backends | code; run (U-gfx-01 on 48:sp1: the hero at x 64 grabs an item at column 10 and at y 136 dies on a HARMFUL cell at row 19, one cell beyond its 16x16 sprite; JSP does not); fixed (#234: `hero_check_tiles_below()` takes the hero's footprint from `HERO_SPRITE_HEIGHT`/`WIDTH`, not from the SP1 sprite's drawn size, which keeps its extra row and column) | U-gfx-01 |
| D-20 | charset | `CUSTOM_CHARSET` with max char 255 loops forever (`uint8_t i <= 255`) | code; run (U-gfx-06 on 48:sp1: `init_custom_charset()` never returns, the run ends at the frame bound; B-02@charset255: "comparison is always true"); fixed (#235: 16-bit loop counter) | U-gfx-06, B-02 |
| D-21 | tests | `tests/00regression/regression.sh` can report PASS on a compare error, passes a suite where every test is skipped, ignores JNEXT's exit status, uses seconds for the exit bound, and points at an SD image that does not exist | code | replaced in phase 0; the old runner removed with `tests/00regression/` (task 10, #133) |
| D-22 | build | `lowmemsym.pl` and `check_mmap_sections.sh` never fail the build; the latter reports false positives (does not follow `include`) | run (B-16b: six z88dk sections on every build); fixed (#237: `check_mmap_sections.sh` follows `include` from z80asm's include directory for the zx target, and both tools exit 1 on a finding, which fails `make build`) | B-16b, B-16a, T-make-02 |
| D-23 | docs | `doc/design/GAME-EVENTS.md` names the check `EVENT_HAS_HAPPENED`; the engine uses `GAME_EVENT_HAPPENED`, which `doc/design/DATAGEN.md` does not document; `DATAGEN.md` also omits `SPRITE_ENGINE` and `REAL_PIXEL_WIDTH/HEIGHT` | code; fixed (doc, task 10, #133) | task 10 |
| D-24 | build | The `tests` targets in `Makefile.common` reference objects that no longer exist | code; fixed (targets removed, task 10, #133) | removed in phase 0 |
| D-25 | datagen | `CUSTOM_CHARSET`: `read()`'s 4th argument is used as a file offset but is a buffer offset; with `RANGE` starting above 32 the wrong glyphs are read and too many initialisers emitted | code; fixed (#240: datagen seeks to `( MIN - 32 ) * 8` in the file, whose first glyph is char 32 (CH8, doc/design/DATAGEN.md), and reads exactly `( MAX - MIN + 1 ) * 8` bytes, the size the engine registers from char MIN on (`init_custom_charset`). Every game and tier U variant uses a range from 32: generated output unchanged) | T-datagen-09 |
| D-26 | datagen | More than 16 items is not rejected (`owned_items` is `uint16_t`) | code; fixed (#241: `check_screen_items_are_valid` counts every `ITEM` of the game, screens and `PATCH_SCREEN`s alike (all go into the one global items table), and more than 16 is a configuration error reported by `run_consistency_checks` with the others: `Items: <n> items defined, the maximum is 16`; 16 are accepted. U-inventory-02 already covered 16 items on target and is unchanged) | T-datagen-04, U-inventory-02 |
| D-27 | build | `Makefile.game`: stray `]`, `git co` alias, failed checkout ignored, targets that do not exist, non-optional `include Makefile.custom` (which `new-game` does not create), `git checkout main && git pull` in `../rage1` on every build | code; fixed (#242: the stray `]` is gone from `rage1-clone`; `rage1-checkout` runs `git checkout`, not the `co` alias, and a failed checkout stops the build with `Git: error checking out <tag>`; `build-debug` runs RAGE1's `make build RAGE1_DEBUG=1` (RAGE1 has no `build-debug`); `mem-128` is removed (RAGE1's `mem-128` became `mem` in 31434d30, which `Makefile.game`'s `mem` already runs); `-include Makefile.custom`; owner decision 2026-12-10: builds no longer run `git checkout main && git pull`, which moved to an explicit `make rage1-update` (it also updates the submodules); `rage1-clone` clones with `--recurse-submodules` and `rage1-checkout` runs `git submodule update --init --recursive` after the checkout of `RAGE1_TAG`, so JSP is populated in a new clone and follows a tag switch; a failure stops the build; superseded by #287: `RAGE1_TAG`, `rage1-clone`, `rage1-checkout` and `rage1-update` are gone, the game's `rage1` submodule is the pin) | B-18, B-18b to B-18f |
| D-28 | tools | `mem-summary-*-128.sh` place the dataset buffer at 0x5830 instead of 0x5B00 | code; fixed (#243: the 128K scripts read the address from `BANKED_DATASET_BASE_ADDRESS` in `engine/include/rage1/dataset.h`, where the engine decompresses datasets, instead of a hard-coded 0x5830 (22576); the `databuf` and `heap` rows move by 0x2D0; the 48K scripts have no dataset buffer) | B-20 |
| D-29 | banking | Valid codeset banks are defined in three places that disagree (datagen `(6)` and `codeset.c` `{6}` agree; banktool has `(6,1,3,7)`); latent today because datagen allows only codeset 0. banktool's list was the order it would fill banks with codesets 0, 1, 2, 3; datagen's one-entry list is the limit in force (one codeset, bank 6, doc/design/MEMORY-MAP.md) | code, latent; fixed (#244: the one list is `codeset_valid_banks` in `etc/rage1-config.yml`, ( 6 ), the value in force; datagen reads it for `.bank_num` and the CODESET range check and writes it to `game_data.h` as `CODESET_VALID_BANKS`, the initializer of `codeset_valid_banks[]` in `engine/src/codeset.c`; banktool puts codeset N in its Nth bank and dies if there is none or it is not a free bank; every 128K game's `game.tap`, bank binaries and `bank_bins.cfg` unchanged) | B-13, T-config-02 |
| D-30 | game loop | The first iteration of the second and later games reads the previous game's tile-type map; a stale ITEM cell leads to a NULL dereference | code; run (U-game_state-03, `stale_map@48:sp1`: the hero's tile check runs before game 2's first screen draw and the stray writes of the NULL item location stop the run on `guard_code`); fixed (#245) | U-game_state-03 |
| D-31 | build | Forced builds use the wrong loader: `loadertool.pl` reads `ZX_TARGET` from `Game.gdata` and ignores the forced target, so `build128` of a 48K game puts a 48K loader (org 0x5E00, main at 0x5F00, no bank loads) into a 128K tape while make exits 0 (the reverse case is not reachable with the current games, which all stop earlier) | code; fixed (#246: `loadertool.pl` takes the target from a required `-t <48\|128>` option, passed as a literal by `Makefile-48` and `Makefile-128`, the Makefile that builds the binaries, not from `Game.gdata`) | B-21, T-loader-01 |
| D-32 | build | Forced 48K of a game with codeset functions that passes datagen (`blobs`, `crumbs`, `damage_mode`) fails to link: the codeset sources stay in `game_src/codeset_0/`, which the 48K build does not compile, while the generated code calls them directly | run (datagen) + code; fixed (#247: on 48K datagen moves the sources of each codeset with functions or data from `game_src/codeset_N/` into `game_src/`, where the main program build compiles them, as `doc/design/CODESET-DESIGN.md` says; it stops if a file of that name is already there; 128K output and 48K output of games without codesets unchanged) | B-21, U-loading-04 |
| D-33 | datagen | `CRUMB_TYPE ... CODESET=0` is treated as "home" (`'0'` is false in Perl), so a crumb action cannot be placed in codeset 0. Widened (#248, from the #205 review): once `CODESET` is honoured, a codeset crumb action still cannot work: no `CODESETS` feature, no home prototype, the home `all_crumb_types[]` names a symbol of the codeset binary, `crumb.c` calls `do_action()` with no bank switch, and the codeset declares it `void f( void )`. Fixed in #248: `CODESET` is read with `//`; a crumb action outside home enables `CODESETS`, is declared in its codeset with its `struct crumb_info_s *` argument (its table entry cast to `codeset_function_t`) and keeps its `game_data.h` prototype; on 128K the home table points to a generated home stub that pages the codeset's bank in, calls the function with the crumb type pointer and restores the caller's bank (engine unchanged; on 48K `CODESET` is ignored, as documented). Games without a codeset crumb action generate the same output | fixed (#248) | T-datagen-11, U-banking-07 |
| D-34 | datagen | `BINARY_DATA` accepts any `CODESET` value without validation | code; fixed (#249: `CODESET` must be `home` or a number in the configured codeset range, 0..0 today, the range `GAME_FUNCTION` and `CRUMB_TYPE` check, on 48K as on 128K; anything else is a configuration error with file and line, the `SYMBOL` and the bad value) | T-datagen-04 |
| D-35 | tools | `generate_banked_function_defs.pl` does not validate signatures; an unsupported one fails only at compile time | code; fixed (#250: the script checks every `banked_functions` entry of the config, whether or not its `build_dependency` is met, before writing anything; a signature other than `a16` and `a16_a8_r8`, the ones with a trampoline in `memory.h`, stops it with `Banked function '<name>': unsupported signature '<signature>' (supported: a16, a16_a8_r8, or no signature)`; the generated table and header are unchanged for every set of build dependencies) | T-bfgen-01 |
| D-36 | datagen | A game without `ZX_TARGET` is accepted: datagen warns and defaults to 48K (exit 0, no `BUILD_FEATURE_ZX_TARGET_*` emitted); only the top-level `make build` check rejects it. Intended: a build error (Q6a) | run; fixed (#177: datagen counts a missing `ZX_TARGET` as a configuration error, naming it and the values 48 and 128) | B-03-zxtarget, T-datagen-04 |
| D-37 | game loop / SP1 | Game-over cleanup (`engine/src/game_loop.c:285-292`) calls `map_exit_screen()`, which frees the enemy sprites, before moving hero, enemies and bullets off-screen: the same SP1 contract violation (`sp1_DeleteSpr()` on displayed sprites) that hung `default` when `rt_reset_game()` did it (task 4 review); #178. U-game_state-02 goes through this cleanup after a game over with two enemies on the screen, on 48:sp1 and 128:sp1, with no guard hit and a correct second game: not reproduced there (the freed sprites are not reused before they are moved) | code; run (U-game_state-08 on 48:sp1 and 128:sp1: the two enemies of the game over and the one of the game end are moved off-screen after `sp1_DeleteSpr()`; no other symptom); fixed (#178: off-screen moves before `map_exit_screen()`, as in the screen switch) | U-game_state-08, U-game_state-02, I-default-lose |
| D-38 | tools | `btile_read_png_tiledefs` (`lib/RAGE/BTileUtils.pm:66`) accepts any BTILE type: `grep { $default_type } qw(...)` is always true; #179 | code; fixed (#179: the type must be one of `obstacle`, `item`, `decoration`, `crumb`, `harmful`, any case, as `doc/design/MAPGEN.md` lists them; `harmful` added by owner decision, mapgen writes it as a screen `HARMFUL` line, which datagen accepts; the `games/mapgen` tiledef uses only the first four) | T-btile-02 |
| D-39 | tools | A whitespace-only (or CRLF blank) line in a TILEDEF file is not skipped (`lib/RAGE/BTileUtils.pm:44`) and dies with "row must be an integer value"; the docs say blank lines are ignored; #180 | code; fixed (#180: a line that is empty or only blanks after the comment is stripped is skipped; CRLF data lines already parsed, the `\r` is a blank to the field split; the `games/mapgen` btilegen and mapgen output is unchanged) | T-btile-02 |
| D-40 | tools | `extract_colors_from_cell` (`lib/RAGE/PNGFileUtils.pm:161`) sorts with `>` instead of `<=>` and no tie-break: with 2 non-black colours of equal count, `png_to_pixels_and_attrs` picks bitmap and attribute in two calls that may disagree, so the cell renders with INK and PAPER swapped at random per build (one such cell in the `loading_screen.png` of 8 games); with more than 2 colours the 2 most frequent are not the ones kept; #181 | code; fixed (#181: colours sorted by count, then by colour value; one colour pair per cell feeds both the bitmap and the attribute; no build output changes: the 8 games load the checked-in `loading_screen.scr`, not the PNG, and no btile or map cell has a tie or more than 2 colours; that `.scr` had its cell 21,23 inverted against the PNG until #269 regenerated it with `png2scr.pl` (the only visible change; the other 57 cells that changed differ only in invisible PAPER or black-on-black bitmap bytes) and re-baselined the tier I `*-menu.1.scr` references from container builds) | T-png-01, T-png2scr-01 |
| D-41 | tools | `attr_data_from_png` hmirror/vmirror (`lib/RAGE/PNGFileUtils.pm:219`, `:229`) use descending ranges, which are empty, and also loop columns outside rows: no attributes for regions over 1 cell; no caller passes the flags today; #182 | code; fixed (#182: hmirror reverses the columns within each row, vmirror the order of the rows, both flags apply both; the result stays row-major; no build output changes: no caller passes the flags) | T-png-01 |
| D-42 | gfx/JSP | JSP print backend uses absolute screen coordinates and drops control codes (<32): titles/menus print at row 0 (`engine/include/rage1/gfx_jsp.h:58-59`, `external/jsp/lib/jsp_print.c:16,26,31,38`); #183 | code; run (U-map-05 on 128:jsp: a screen title at row 0 instead of in TITLE_AREA); fixed (#183: RAGE1's JSP backend prints through `gfx_jsp_print_string()` in `engine/src/gfx_jsp.c` (inline asm, 157 bytes: in C, 403 bytes with the container's z88dk, it pushed `sprite_free` of U-map's base@128:jsp over 0xC000, B-16a), as SP1: position relative to the context's rect, clipped to it, codes 13, 16 INK, 19 BRIGHT, 22 AT; `external/jsp` unchanged, its now unused `lib/jsp_print.c` left out of the build in `Makefile.common`) | U-map-05 and U-map-05.scr on 128:jsp, I-default_jsp-boot.scr, I-default_jsp-menu.scr (I-default_jsp-trace, task 41: not exercised, game events do not depend on where text is printed) |
| D-43 | datagen | Undefined name references are accepted and resolve to index 0 or to an undefined C symbol: hero, enemy and bullet `SPRITE`, hero `SEQUENCE_*`, `LIVES BTILE`, `WEAPON_ITEM`, `SCREEN INITIAL`, `WARP_TO_SCREEN DEST_SCREEN`, `HERO_OVER_HOTZONE` (`check_screen_sprites_are_valid`, `tools/datagen.pl:2604`, walks `$screen->{sprites}`, which is never filled; `generate_hero`, `:1857`; `MAP_INITIAL_SCREEN`, `:3308`); #184 | code; fixed (#184: datagen exits non-zero naming the referencing object and the undefined name: the hero, enemy and `CRUMB_TYPE` references and `INITIAL` and `BACKGROUND` in `run_consistency_checks` (`check_hero_is_valid`; `check_screen_sprites_are_valid` now walks the screen's enemies), the rule references (also `ENABLE/DISABLE_HOTZONE`, `_BTILE`, `_ENEMY`, `SET/RESET_SCREEN_FLAG SCREEN`) in `validate_and_compile_rule`; no file/line: datagen keeps none for these references) | T-datagen-04 |
| D-44 | datagen | Duplicate btile, sprite, screen and item names are accepted: the name-to-index maps are overwritten (`tools/datagen.pl:362`, `:455`, `:585`, `:661`); #185 | code; fixed (#185: while parsing, datagen counts a name already defined as a configuration error, reported by `run_consistency_checks` with the others; the message names the kind, the name, and the file and line of the second `NAME`, `ITEM`, `CRUMB_TYPE` or `TRACKER_SONG` line. `CRUMB_TYPE` and `TRACKER_SONG` names had the same overwrite and are checked too. Not covered: names inside one screen (decorations/obstacles/harmful, enemies, hotzones), sequence names inside a btile or sprite, and screen `DEFINE` digraphs, which are overwritten the same way in their own scope) | T-datagen-04 |
| D-45 | datagen | A block left open at the end of a file is not reported: the parser state carries into the next file, so the error appears at that file's line 1, and at the end of the input the open block is dropped with exit 0 (`read_input_data`, `tools/datagen.pl:1173`, no state check after each file); #186 | code; fixed (#186: at the end of each file, a block still open is counted as a configuration error, reported by `run_consistency_checks` with the others; the message names the kind, the `BEGIN_` (or `PATCH_SCREEN`) keyword and the file and line where it was opened, e.g. `RULE: <file>, line <n>: BEGIN_RULE without END_RULE`; the parser then starts the next file in the global section, so the next file is parsed normally. No block spans files in any game or fixture). The same held for a `\` continuation left pending at the end of a file (joined to the next file's first line, or dropped at the end of the input with exit 0): fixed by #270, it is reported the same way, as `Syntax error: <file>, line <n>: '\' line continuation at the end of the file`, and dropped (inside a block left open only the block is reported) | T-datagen-04 |
| D-46 | datagen | A `KEY=VALUE` value containing `=` is cut at the second `=` without a message: every `KEY=VALUE` parser uses `split( /=/ )` (e.g. `tools/datagen.pl:316`), so `BTILE=Block=junk` is read as `BTILE=Block`; #187 | code; fixed (#187: every `KEY=VALUE` parser of datagen (40 sites) splits on the first `=` only, `split( /=/, $_, 2 )`, so the whole value is kept and a wrong one fails where it is validated, e.g. `undefined btile 'Block=junk'`. No game or fixture has a value with `=`; generated output of the 13 test games and the tier U variants is unchanged) | T-datagen-05 |
| D-47 | banktool | `bank_bins.cfg` is written in Perl hash order (`tools/banktool.pl:311`, `keys %$bank_layout`): its line order changes with `PERL_HASH_SEED`, while the bank binaries and `dataset_info.asm` do not; #188 | run; fixed (#188: banktool writes `bank_bins.cfg` in sorted bank order) | T-banktool-02 |
| D-48 | banktool | A gap in the dataset numbering (datagen names datasets after the `DATASET=` values, e.g. 0, 1, 3) is neither handled nor rejected (`tools/banktool.pl:65`, `:156`): exit 0 with "Use of uninitialized value" warnings, the missing dataset listed in `bank_bins.cfg` and given a 0-byte `dataset_info` entry; #189 | run; fixed (#189: banktool lays out only the datasets present; a missing number gets the `dataset_info` entry of the lowest dataset present, so the table stays indexable by dataset number and activating the missing number decompresses a valid dataset: datagen does not require dataset 0, and `init_datasets()` always activates it, `engine/src/dataset.c:69`) | T-banktool-02 |
| D-49 | loadertool | The decompression overlap check (`tools/loadertool.pl:151-153`) only tests whether a compressed SUB's ORG start lies inside another SUB: a decompressed range that starts below a later in-place SUB and covers it is accepted; #190 | run; fixed (#190: every compressed SUB's decompressed range [ORG, ORG + size) is intersected with the load range of each SUB that runs after it, compressed or not, as loaded; the ORG range of a later swapped SUB does not count, it is moved there only while it runs; the end of the other range was inclusive until D-16 was fixed, #231) | T-loader-02 |
| D-50 | tools | `mapgen.pl` silently drops map cells that match no BTILE: the cell is marked checked (`tools/mapgen.pl:802`) before the BTILE index lookup (`:814`), so the unchecked-cells error (`:1206`) never fires and mapgen exits 0; MAPGEN-DESIGN.md says unidentified cells are reported (a fix must still accept hotzone-colour cells); #191 | run; fixed (#191: a cell is marked checked only when a BTILE matches it, or when it is background or drawn only in the hotzone colour and black; an unmatched cell is an error naming its cell and pixel position, exit non-zero) | T-mapgen-02 |
| D-51 | tools | `mapgen.pl --auto-hotzones` puts hotzones and warp rules on every shared screen border, also where it is walled top to bottom: it never looks for background holes, and `--auto-hotzone-bgcolor` is parsed but unused (`tools/mapgen.pl:1389-1424`); MAPGEN.md and MAPGEN-DESIGN.md say it matches holes of background colour; #192 | run; fixed (#192: hotzones and warp rules only over runs of `--auto-hotzone-bgcolor` pixels across the border strip, `--auto-hotzone-width` each side, at least 4 pixels long, `--auto-hotzone-width` left out at each end; `games/mapgen` lost the 4 hotzones and 4 rules of its 2 walled borders) | T-mapgen-02 |
| D-52 | build / 128K | A 128K game whose hero has no `BULLET` does not link: `init_banked_code()` (`engine/src/banked.c:19`) takes the address of `bullet_state_data`, which datagen defines only for a hero with a weapon (`undefined symbol: _bullet_state_data`); 48K builds link. No game in `games/` is 128K without a weapon; the tier U base game has one for this reason (§3.2); #193 | run (`B-01@default@noweapon`, `B-01@default_jsp@noweapon`); fixed (#193: the `.bullet_state_data` initializer in `init_banked_code()` is guarded by `BUILD_FEATURE_HERO_HAS_WEAPON`, as the banked bullet code that reads it already is) | B-01 (`<game>@noweapon`, §4) |
| D-53 | docs | `doc/design/DATAGEN.md` documents `DEFINE` with `GRAPH=`, but datagen reads `DIGRAPH=` (`tools/datagen.pl:650`), and omits its `NAME=` argument, which names the btiles generated from `SCREEN_DATA` (`:1576`); it lists a `SPRITE` attribute `COLOR` that datagen does not parse (`COLOR` is an `ENEMY` argument, which was undocumented); #195 | code; fixed (doc, task 10, #133) | none (docs) |
| D-54 | game loop | `RUN_ONLY_ONCE_PER_FRAME` (`engine/include/rage1/game_loop.h:37`) is compiled by the host's z88dk (v23854, SDCC 4.5.0 #15242, with and without `-SO3`) as `ld a,(_current_time+3); ld hl,_last; sub a,(hl); ret z; ld (_last),a`: it stores frame − last instead of the frame, so `move_enemies`, `move_bullets`, `do_hero_actions`, `check_collisions` and `animate_btiles` (`engine/src/game_loop.c`) run twice in one frame or skip one; written as `(uint8_t)(last ^ frame) == 0` it compiles correctly. The CI container's z88dk (v22110) compiles the macro correctly. The host's v23854 also miscompiles the "read into a local first" form, `volatile`, and `timer_update_all_timers()` (`engine/src/timer.c`, same shape: it stores `sec - last_sec`). Found by task 27. **Fixed (#199)**: the macro and `timer_update_all_timers()` store the value before comparing (`prev = last; last = frame; if ( prev == last ) return;`), which both toolchains compile right (checked in the generated asm); the compiler probes of `bullet` and `game_state` removed, and the tier I and P-01 probes FAIL on a regression (since #214's halt the loop runs about one iteration per frame, so the tier I repeat probes hardly see a miscompiled guard; P-01's D-54 probe, which checks the stored value, is the one that catches it) | run; fixed (#199) | U-bullet-01-frame, U-game_state-06-rate, P-01 (D-54 probe), the tier I `-probe` cases |
| D-55 | enemy | A LINEAR enemy moves up to \|DX\|−1 (\|DY\|−1) px past `XMAX`/`XMIN` (`YMAX`/`YMIN`) when its steps from `INITX` (`INITY`) do not land on the bound: the bound check (`engine/banked_code/common/enemy.c:70-71`, `:98-99`) reverses the direction after the move and does not clamp, while `doc/design/DATAGEN.md` says the sprite never moves outside the rectangle. In free space every `ENEMY` line of `games/` leaves its box by 1 px (e.g. `crumbs` Ghost1, `INITX=70 XMAX=233 DX=2`, reaches 234); found by task 26; #197. **Fixed (#197)**: when a step would reach or cross a bound, the position is set to that bound (`XMAX` moving right, `XMIN` moving left, and the same for y) and the existing check reverses the direction (one helper for both axes, `linear_step()` in `engine/banked_code/common/enemy.c`: +106 bytes on 128K `default_jsp`, +122 on 48K `minimal`, `game.tap` in the pinned container); the clamp compares the distance to the bound with \|DX\| before the move, so a bound near 0 or 255 no longer wraps the uint8 position (before, e.g. `XMIN=2`, x 3, `DX=-4` gave x 255 for one move); an enemy outside its box (e.g. `INITX` > `XMAX`) moves as before; the `BOUNCE` obstacle reversal is unchanged (it does not clamp). Enemy paths of `games/` whose steps did not land on their bounds now stop 1 px earlier | run (`U-enemy-01-bounds`: 61 with `XMAX=60`, all four targets); fixed (#197) | U-enemy-01-bounds |
| D-56 | enemy | `enemy_reset_position_all()` (`engine/src/enemy.c:56`) draws sprite frame 0, not the first frame of the enemy's `INITIAL_SEQUENCE`, at game start and after a hero death: an enemy whose initial sequence does not start at frame 0 shows the wrong frame until its first redraw (a static one for `ANIMATION_DELAY` ticks); found by task 26; #198 | run (`U-enemy-05-frame`, all four targets); fixed (#198: the reset draws `frames[]` of the current sequence's first frame number) | U-enemy-05-frame |
| D-57 | datagen / 128K | A btile declared `DATASET home` and used (e.g. as a `DECORATION`) on a screen of a numbered dataset does not build on 128K: `generate_btiles` generates it again for that dataset and writes `BTILE_<name>`/`BTILE_ID_<name>` with the dataset's index into the dataset source (`tools/datagen.pl:3068-3075`), which includes `game_data.h`, where the same macros are defined for home (`:3059-3066`): "macro 'BTILE_HOMETILE' redefined unidentically". DATAGEN.md (`BTILE` `DATASET`) says a btile is copied into every dataset with screens that use it and also into the one named. Reproducer: `make test-units ONLY=map FULL=1`, variant `home_btile`. Fixed in #203: a dataset source no longer defines the macros of a btile that is also in the home dataset (they stay in `game_data.h`), and a screen background with such a btile is written as its dataset index, since `map.c` draws backgrounds and screen btiles from the active dataset's table (`dataset_get_banked_btile_ptr`), which holds the dataset's own copy; the home `BTILE_<name>`/`BTILE_ID_<name>` keep naming the home table, as home code (items, crumbs, lives, `btile_draw` from game code) uses them | fixed (#203) | B-01@home_btile, U-map-08-home, T-datagen-13, T-datagen-01 (banked128) |
| D-58 | bullet | A bullet that starts over an obstacle passes through it: `move_bullets()` (`engine/banked_code/common/bullet.c:66-77`) checks only the cells beyond the new box's leading edge, never the cells under it, and `bullet_add()` places the bullet next to the hero without a check, so a hero standing against a one-cell wall shoots through it; found by task 27; #200 | run; fixed (#200: `bullet_add()` flags a bullet whose spawn box overlaps an obstacle cell (`F_BULLET_BLOCKED`), and the move removes it at its first move, as one that moves into an obstacle) | U-bullet-01-blank |
| D-59 | datagen / btile | An animated btile whose `SEQUENCE` is not its btile's first sequence is animated with sequence 0: datagen emits `.anim.current.sequence` but not `.anim.sequence_data.initial_sequence` (`tools/datagen.pl:1662`), and `map_draw_screen()` calls `animation_reset_state()` on every draw, the first included (`engine/src/map.c:83`), which sets the sequence to `initial_sequence`, 0 (`engine/banked_code/common/animation.c:66`). DATAGEN.md: `SEQUENCE` is the sequence to use for animation. Fixed in #201: datagen emits `.anim.sequence_data.initial_sequence` with the same value as `.anim.current.sequence` (the only place datagen writes `animated_btile_s` records; codesets hold none) | run (U-btile-03-seq on all five map pairs: sequence `Second` = 0, 3 shows 0, 1, 2); fixed (#201) | U-btile-03-seq, T-datagen-07-anim, T-datagen-01 (gfx) |
| D-60 | btile | A screen draw shows an animated btile with frame 0 of the btile, not the first frame of its sequence: `map_draw_screen()` draws it with `btile_draw()` (`engine/src/map.c:76`), which draws frame 0 (`engine/src/btile.c:73-74`); the sequence's own frames appear only from the first frame change, `ANIMATION_DELAY` frames later. `ENABLE_BTILE` (`engine/src/flow.c`) drew an animated btile with frame 0 too. Fixed in #202: after the animation reset `map_draw_screen()` calls `btile_animate_all( 1 )` (`engine/src/btile.c`), which draws each active animated btile with the current frame of its animation without advancing it (the first of its sequence after the reset), and `ENABLE_BTILE` calls it after drawing the btile; the redraw skips a btile waiting for its next sequence run (`SEQUENCE_DELAY`), which still shows its last frame, so a btile disabled during that wait and enabled again shows frame 0 until the wait ends | run (U-btile-03-first on all five map pairs: sequence `Late` = 2, 3 shows 0 first); fixed (#202) | U-btile-03-first |
| D-61 | docs / crumbs | `doc/design/DATAGEN.md` (`CRUMB_TYPE ACTION_FUNCTION`, lines 711-714) says the function receives a pointer to the `struct crumb_location_s` the hero walked over; datagen declares it `void f( struct crumb_info_s *c )` (`tools/datagen.pl:3759`) and the engine passes the crumb type's entry, `&all_crumb_types[ type ]` (`engine/src/crumb.c:29`), so the function cannot tell which crumb was grabbed; a function written as documented does not compile against the generated prototype; found by task 30 | code; fixed (docs, #205: `doc/design/DATAGEN.md` now says the function receives a `struct crumb_info_s *` to the crumb type's entry, gives datagen's prototype and its useful fields, and says it cannot tell which crumb was grabbed; engine and datagen unchanged) | none (U-inventory-03 declares the generated prototype) |
| D-63 | datagen / flow | A hotzone with `ACTIVE=0` and no `CAN_CHANGE_STATE` always triggers: datagen gives it a state slot only when `CAN_CHANGE_STATE` is set (`tools/datagen.pl:620-626`), otherwise `ASSET_NO_STATE`, which the engine treats as always active, so `ACTIVE=0` is dropped without a message; DATAGEN.md: `ACTIVE` is the initial state and without `CAN_CHANGE_STATE` the state does not change. Fixed in #204: a hotzone with `ACTIVE=0` gets a state slot (initial state 0) even without `CAN_CHANGE_STATE`, as one with `CAN_CHANGE_STATE=1` does; the engine already honours the slot (`do_rule_check_hero_over_hotzone`), and hotzones with `ACTIVE=1` or without `ACTIVE` keep `ASSET_NO_STATE`, so other games generate the same output. Since 0.8.0 such a hotzone is an error of datagen: `ACTIVE` and `CAN_CHANGE_STATE` go together | fixed (#204) | T-datagen-14 |
| D-64 | datagen / flow | A hexadecimal value of a `LIVES_*` or `ENEMIES_*` check, or of `TRACKER_PLAY_FX`, is compiled as 0: their output formats use `%d` (`tools/datagen.pl:2447-2455`, `:2495`; applied at `:2515` and `:2532`), and Perl converts the string `0x03` to 0 with only an "isn't numeric" warning in the build log, which B-02 (compiler warnings) does not read. `doc/design/DATAGEN.md` FLOWGEN writes values in hex (`SET_USER_FLAG 0x0001`, `INC_LIVES 0x0001`, lines 936-937), and the other numeric formats (`%s`) pass hex through. Reproducer: `CHECK LIVES_EQUAL 0x03` generates `.data.lives.count = 0` (the rule then fires with 0 lives, never with 3); found by task 31; #206 | run (`U-flow-03-hex`, 48:sp1: `got=0 want=60`, the rule's marker); fixed (#206: the nine `LIVES_*`/`ENEMIES_*` check formats, `TRACKER_PLAY_FX` and the `.hero_x`/`.hero_y` of `WARP_TO_SCREEN` (whose `DEST_HERO_X=0x40` was compiled as 0 too) use `%s`, so the value reaches the C source as written, like the other numeric formats; the remaining `%d` formats take an index datagen computes (hotzone, btile, enemy) or a constant 0 (`.data.unused`)) | U-flow-03-hex, T-datagen-03 |
| D-81 | tracker / arkos2 | `TRACKER_PLAY_FX` and `tracker_play_fx()` play an Arkos2 effect on the wrong channel: the stub `_ply_akg_playsoundeffect` (`engine/banked_code/128/arkos2-stubs_asm.inc:61-66`) loads the channel into C (`pop de` / `ld c,e`) and then overwrites it with the inverted volume (`pop bc` / `ld b,c`), so the player gets channel `16 - FX_VOLUME` instead of `FX_CHANNEL` (`tracker_arkos2.c:69`). With the default `FX_VOLUME=16` of every game that uses Arkos2 (`default`, `default_jsp`, `get_weapon`, `monochrome`) the effect plays on channel 0 instead of `FX_CHANNEL=1`; with `FX_VOLUME` below 14 the channel number is above 2 and `PLY_AKG_PLAYSOUNDEFFECT` writes its 5 bytes at `PLY_AKG_CHANNEL1_SOUNDEFFECTDATA + 8 * channel`, past the three 8-byte channel blocks over the player code that follows them (`PLY_AKG_INIT` starts right after the third block, `arkos2-player_asm.inc:224-252`), and no effect is heard; what the overwritten code then does was not tested (the run selects no song after its effects). Found by task 34; #210 | run (`U-sound-04-fx`, arkos2@128:sp1, `FX_CHANNEL=2 FX_VOLUME=10`: `effect 0: A=2 C=6 B=6, want A=2 C=2 B=6`; the reference generator, which calls the player directly, plays the effect on channel 2); fixed (#210: the stub loads the volume with `pop de` / `ld b,e`, C keeps the channel) | U-sound-04-fx |
| D-85 | datasets / 128K | `init_datasets()` does not load dataset 0, although it calls `dataset_activate( 0 )` ("activate dataset", `engine/src/dataset.c:68-69`): `game_state.active_dataset` is 0 then (bss), so `dataset_activate()` takes it for the active dataset and returns at once (`engine/src/dataset.c:32-33`). Until the first game loads its initial screen's dataset (`game_state_reset_initial()` sets `NO_DATASET` first), 0x5B00 holds what the 128K ROM left there and `banked_assets` points at it, while `active_dataset` says 0: a USER_INIT, MENU or INTRO function using dataset assets reads garbage, and `dataset_activate( 0 )` there does nothing; found by task 35; #209 | run (`U-banking-02-init` on 128:sp1 and 128:jsp: 0x5B00 at USER_INIT entry starts F5 C5 01 FD 7F, the ROM's paging routine, not `dataset_0.bin.save`'s 01 00 18 5B); fixed (#209: `init_datasets()` calls `dataset_activate_force( 0 )`) | U-banking-02-init |
| D-89 | loader / 48K | The 48K BASIC loader for a game with `LOADING_SCREEN` (`engine/loader48/loader-with-screen.bas`) stops with `4 Out of memory, 30:2` before loading the screen: after `CLEAR VAL "24063"` (RAMTOP 0x5DFF, just below the asm loader at 0x5E00) the 137-byte program leaves too little free memory for line 30's `FOR` loop (added in dbfd2df), so a 48K game with a loading screen never loads (no game in `games/` has one); #211 | run (U-loading-03, `png@48:sp1`: same with JNEXT's fast and real-time tape loading); fixed (#211: line 30 removed; line 20 sets BORDCR (23624) to 0 before `CLS`, which clears the bottom two lines with it, and `BORDER VAL "0"` after `CLS` sets it back to 7) | U-loading-03 |
| D-90 | build / 128K SUBs | `Makefile-128:112` (`sub_%.bin`) and `:120` (`sub_%.tap`) decide whether a SUB is compressed with `grep -i 'SINGLE_USE_BLOB' .../game_config/*.gdata \| grep -i 'NAME=$*' \| grep -qi 'COMPRESS=1'`: `NAME=ab` also matches `NAME=abc`, and commented-out lines match too, so a SUB whose name is a prefix of a compressed SUB's name, or that has a commented-out `COMPRESS=1` line, is packaged as its `.zx0` while the asm loader (loadertool, from the parsed gdata) loads it uncompressed; #212 | code; run (T-make-01: `ab` and `cd` packaged from `.bin.zx0`); fixed (#212: both rules grep only lines that start with `SINGLE_USE_BLOB` after optional whitespace, strip a trailing `//` comment as datagen and loadertool do (so a trailing `// COMPRESS=1` or `// ... NAME=<name>` no longer counts), and match `NAME=<name>` followed by whitespace or the end of the line) | T-make-01 |
| D-97 | game state / btile (MONO colour mode) | `game_state.default_mono_attr`, the attribute every btile gets in `COLOR MODE=MONO` (`engine/src/btile.c:66`, `:138`), is set only by `game_state_reset_initial()` (`engine/src/game_state.c:97-99`), which `run_main_game_loop()` calls: the btiles a game draws before its first game (menu border, intro boxes) get attribute 0x00, black on black. Reproducer: `games/monochrome`, `ONLY=I-monochrome-menu make test-integration`: in capture 2 (menu) the 106 border cells have pixels and attribute 0x00 (GAMEAREA_ATTR is 0x07); the border stays invisible through the first game (I-monochrome-boot); found by task 39; #213 | run (I-monochrome-menu.scr, I-monochrome-boot.scr, 128:sp1); fixed (#213: `init_program()` sets `default_mono_attr` too) | I-monochrome-boot.scr, I-monochrome-menu.scr, I-monochrome-screens.scr |
| D-101 | interrupts / game loop (128K) | One lost interrupt freezes the game: an interrupt that falls into `memory_switch_bank`'s DI window (`engine/src/00bswitch.c:86-99`) is lost, `current_time.frame` stays still, every `RUN_ONLY_ONCE_PER_FRAME` step (`engine/include/rage1/game_loop.h:37`) returns at once, and the idle loop settles into a period of exactly one frame (4 iterations = 70908 T-states in `default`), so every later interrupt falls into the same window and the ISR never runs again although IFF1 = 1 and IM 2; the hero stops while the loop runs. Hidden on builds with the #199 miscompile, which run those steps every iteration; real hardware not checked; #214. Fixed (#214): `run_main_game_loop` executes `halt` when `current_time.frame` has not changed during an iteration, so a lost interrupt costs one frame and the loop no longer locks to the frame; the steps without a per-frame guard (`check_flow_rules`, `check_controller`, `gfx_update`, ...) now run once per frame instead of about 4 times | fixed (#214); run (`I-default-win-isr` on the pinned container build: no ISR entry while the loop runs from a frame that varies by build (e.g. step 15, frame 1536, hero frozen at (72,8); another build froze at step 10, frame 1190), IFF1 = 1; a scratch mutant that executes `halt` in the game loop when `current_time.frame` has not changed cures it: the play-through then ends and the six cases XPASS; with the fix they PASS on host and container builds and their XFAIL entries are gone) | I-default-win; `I-default-trace-isr` and `I-default-trace` (task 41: some container builds freeze at route step 9, in-guest XFAIL #214 there, §3.3); probes without a freeze seen so far in `I-default_jsp-trace-isr`, `I-monochrome-screens-isr` |
| D-102 | build / 128K lowmemcheck | `lowmemcheck` (`Makefile-128`, `tools/lowmemsym.pl`) checks every symbol of `engine/src/*.o` against 0xC000, tail-call aliases included: SDCC compiles `sprite_free()` to a tail-call alias, `defc _sprite_free = _jsp_sprite_free` on JSP and `defc _sprite_free = _sp1_DeleteSpr_fastcall` on SP1 (both toolchains; `z88dk-z80nm` type `=`, not `A`), so the check reports the sprite library's address, and library code (JSP, SP1, z88dk) is linked above 0xC000 in bank 0 by design. Growth of the engine since #222 moved `_jsp_sprite_free` to 0xC003-0xC079 in container builds of `default_jsp` (CI, 0ccce7d to c17c289), while its own home code still ends at 0xBCDB (805 bytes to spare at 7e8c66c); #258 | run (container `make test-build` at 7e8c66c: `B-02@default_jsp` and `B-16a@default_jsp` fail, `** Warning: symbol '_sprite_free' linked at address $C022`); fixed (#258: `CODE_LOWMEM_SYMBOLS` keeps address symbols only, `awk '$$2 == "A"'`; the targets of engine aliases are checked in their own modules) | B-02@default_jsp, B-16a@default_jsp |
| D-103 | hero / game loop | With 1 life, a HARMFUL-tile hit and an enemy hit in the same game-loop pass both call `hero_handle_hit()`: `do_hero_actions()` (`hero_check_tiles_below`) takes lives to 0 and sets `F_GAME_OVER` without moving the hero, then `check_collisions()` finds the enemy still on the hero and decrements again (`F_GAME_OVER` is tested only at the loop head): lives wrap from 0 to 255 and the "lives left" branch resets hero, enemies and bullets, draws the lives display and raises `E_HERO_DIED` again (the game still ends). Advanced mode the same (the death branch sets no immunity and keeps the health). Found in the review of #222 | code; run (U-damage-06 on simple and advanced, 48:sp1 and 128:sp1: lives 255, hero and enemy back at their start); fixed (#256: `hero_handle_hit()` returns at once when `F_GAME_OVER` is already set) | U-damage-06 |
| D-104 | animation | An explicit `SEQUENCE_DELAY=0` (enemy, or animated btile: both use `animation_sequence_tick()`, `engine/banked_code/common/animation.c`) never enters the pause state: at the end of the last frame the tick sets `sequence_counter` to 0 and `sequence_delay_counter` to 0 and reports no frame change, then `frame_delay_counter`, already 0, wraps, so the pause of ~256 ticks is counted as frame 0's delay, and the sequence goes on to frame 1. Frame 0 is never drawn by the animation (a moving enemy is redrawn with it, a static one keeps its last frame for the pause). The pause state's exit, which draws frame 0, is only reached with a delay of 1..255. Split from D-10 (#225), which made 0 the result of an explicit 0 only | code; run (U-enemy-03-zero: last frame to `sequence_counter` 0 without the pause state, `check=22 got=0 want=255`, all four targets); fixed (#261: the pause counts down in `frame_delay_counter`, decremented before it is tested, so 0 lasts 256 ticks; `sequence_delay_counter` is only the pause flag; U-enemy-03-zero passes) | U-enemy-03 |
| D-105 | bullet | With a game area as wide as the screen (`GAME_AREA LEFT=0 RIGHT=31`), a bullet flush with a screen edge checks the cell at the other end of its row for an obstacle: `bullet_animate_and_move_all()` (`engine/banked_code/common/bullet.c`) passes x + width = 256 (moving right) or x − 1 = −1 (moving left) to `pixel_to_cell_coord()`, whose `uint8_t` argument wraps them to column 0 and column 31, so a wall there removes the bullet one move early, before it is drawn at the edge. With `LEFT` ≥ 1 or `RIGHT` ≤ 30 the cell read is outside the game area, where `btile_draw()` never puts an obstacle; reachable since D-12 was fixed (#227). The vertical analogues (`TOP=0`: y − 1 wraps to row 31; `BOTTOM=23`: row 24) read past the 24-row tile type map instead, and are not fixed here (D-108, fixed by #263); #254 | run (`U-bullet-03-edge`, right31@48:sp1: `check=31 got=62880`, the right shot gone at x 245, y 160, one move before x 248, and the left one gone one move before x 0); fixed (#254: no obstacle check to the right when x + width is 256, nor to the left when x is 0, each compiled only with `RIGHT=31` or `LEFT=0` (#299); the border check removes the bullet at its next move) | U-bullet-03-edge |
| D-106 | bullet | A bullet step that reaches past a screen edge wraps the position around: `bullet_animate_and_move_all()` (`engine/banked_code/common/bullet.c`) added `dx`/`dy` to the `uint8_t` position before the border check, so with `GAME_AREA LEFT=0 RIGHT=31` a bullet moving right from x ≥ 256 − DX (possible when DX ≥ its width) came back at a small x, one moving left from x ≤ DX − width came back at the right, and the border check passed; vertically the same with a step that takes y past 255 or below 0 back into the area (DY ≥ 64 + the bullet height). No game in `games/` has a step as large as its bullet; #255 | run (`U-bullet-03-wrap`, right31@48:sp1 and @128:sp1: `check=21 got=540`, the right shot drawn at x 2); fixed (#255: the new position is computed and checked against the game area in 16 bits) | U-bullet-03-wrap |
| D-107 | game loop / main | A last-life hit and an `END_OF_GAME` action in the same game-loop pass set both `F_GAME_OVER` and `F_GAME_END`, and `main()` (`engine/src/main.c`) tested `F_GAME_OVER` first: the game-over function ran instead of the game-end one. Both orders happen: `check_flow_rules()` (`GAME_LOOP` rules, `END_OF_GAME` hotzones) runs before the hits of `do_hero_actions()` (HARMFUL tiles) and `check_collisions()`, `check_game_event_rules()` and the `USER_GAME_LOOP` function after them, so a `hero_handle_hit()` guard on `F_GAME_END` alone (the issue's proposal) would cover only the first. Found in the review of #256; #262 | run (U-damage-07 on simple and advanced, 48:sp1 and 128:sp1: both orders end through `GAME_OVER`); fixed (#262: `main()` tests `F_GAME_END` first, the game end wins) | U-damage-07 |
| D-108 | bullet | With `GAME_AREA TOP=0` or `BOTTOM=23`, a bullet flush with the top or bottom screen edge checks a cell past the 24-row tile type map for an obstacle: `bullet_animate_and_move_all()` (`engine/banked_code/common/bullet.c`) passes y − 1 = −1 (moving up at y 0) or y + height = 192 (moving down at the bottom edge) to `pixel_to_cell_coord()`, which gives row 31 (its `uint8_t` argument wraps) or row 24, and reads whatever memory follows the map (in topbot@48:sp1, host build: `btile_draw()`'s static locals for row 24 and `game_state` for row 31); if the bits read look like `TT_OBSTACLE`, the bullet is removed one move early, before it is drawn at the edge. No game in `games/` has `TOP=0` or `BOTTOM=23`; datagen accepts them; found while fixing D-105; #263 | run (`U-bullet-03-topbot`, topbot@48:sp1, with the obstacle planted past the map, host and container builds, @48:sp1 and @128:sp1: `check=31 got=30722`, the up shot gone at x 120, y 2, one move before y 0; with only the up check fixed, `check=31 got=30902`, the down shot gone at y 182, one move before y 184); fixed (#263: no obstacle check up when y is 0, nor down when y + height is 192, each compiled only with `TOP=0` or `BOTTOM=23` (#284); the border check removes the bullet at its next move) | U-bullet-03-topbot |
| D-109 | hero | The tile checks (items, crumbs, HARMFUL cells) miss a partial overlap on the hero's right and bottom sides: `hero_check_tiles_below()` checks `HERO_SPRITE_HEIGHT >> 3` × `HERO_SPRITE_WIDTH >> 3` cells from the hero's top left cell (2×2 for a 16×16 hero), while a hero off the cell grid overlaps one more column and row, so it can move up to 7 px into an item or HARMFUL cell with no contact; SP1 and JSP the same since #234 | code; run (U-hero-09 on 48:sp1, host build: the right-side pickup 4 iterations after the first 1 px overlap, `check=2 got=4`, and the bottom-side check failed too); fixed (#264: the cell range is the hero's pixel extent, first cell `x >> 3`, last `(x + w - 1) >> 3`, up to 3×3 cells for a 16×16 hero) | U-hero-09 |
| D-110 | bullet / hero | With a game area that reaches a screen edge, two positions wrap around in a byte or in 8.8 fixed point. (1) `bullet_add()` (`engine/banked_code/common/bullet.c`) stored the start of a bullet in the `uint8_t` position: fired right from the hero at the right limit with `RIGHT=31` it started at x 256 = 0 and flew from the left edge; fired left at `LEFT=0` or up at `TOP=0` (hero at x or y below the bullet size) it started at 256 − 8 or so, at the other side (up: y 248, its spawn obstacle check reading row 31, past the 24-row tile type map); fired down at `BOTTOM=23` its spawn check read row 24. (2) `hero_animate_and_move()` (`engine/banked_code/common/hero.c`) computes the new position in 8.8 in `uint16_t`: with `RIGHT=31` and a step wider than the hero, a step from just short of the limit passed 0xFFFF, wrapped to a small x and passed the `>= 256 * allowed` check; with `LEFT=0` or `TOP=0` any step larger than the hero's x or y went below 0 and landed near 255. No game in `games/` has such an area (or such steps); datagen accepts them; found in the #169 review; #267 | run (`U-bullet-03-start`, right31@48:sp1 and topbot@48:sp1, host build: `check=50 got=1`, a bullet from each of the four shots; `U-hero-03-wrap`, wide@48:sp1: `check=1 got=1 want=257`, up+left from x 3 the hero wrapped to x 242, its `xmax` to 1; with only the right clamp's wrap check disabled, `check=40 got=1280 want=60672`, a step right from x 237 to x 5); fixed (#267: a bullet whose start box is outside the game area is not shot, the shot is still fired (`E_BULLET_WAS_SHOT`); the hero's new position is checked for a wrap (a right/down step that ends below the old position, a left/up one above it) and clamped at the limit. Both only when the game area and the steps make the wrap possible (`#if` on `GAME_AREA_*`, `BULLET_SPRITE_*`, `HERO_MOVE_*`), no code otherwise) | U-bullet-03-start, U-hero-03-wrap |
| D-111 | loadertool / mapgen | A `KEY=VALUE` value containing `=` is cut at the second `=` without a message, as in datagen before #187 (D-46): `tools/loadertool.pl:106` (`SINGLE_USE_BLOB`), `tools/mapgen.pl:648` (MAPDEF screen metadata, e.g. `title=`) and `:2184` (`GAME_CONFIG` `CRUMB_TYPE`) use `split( /=/ )`, so `NAME=a=b` is read as `NAME=a`; loadertool and datagen read the same `SINGLE_USE_BLOB` line, so for such a value they disagreed; found reviewing #187; #272 | code; fixed (#272: the three sites split on the first `=` only, `split( /=/, $_, 2 )`, as datagen does. No game or fixture has a value with `=`; the 13 test games build to the same output) | T-loader-01, T-mapgen-02 |
| D-112 | loader | The BASIC loaders' `CLEAR` (24063 on 48K, 32768 on 128K) leaves the machine stack right below the asm loader (0x5E00, 0x8000), and the asm loader ran on it: a SUB whose load, decompressed or swapped ORG range ends at the loader ORG (e.g. a DSBUF SUB filling 0x5B00-0x7FFF on 128K) overwrites the stack, including the return address of the `LD_BYTES` call that loads it; the D-16 check (#231) accepts it, as it only touches the loader; found reviewing #231; #275 (D-110 and D-111 are allocated to #267 and #272) | code; fixed (#275: the loader saves BASIC's SP, used only by `to_basic` after a tape error, and sets SP to the main start at its entry: its stack, and the stack of the SUBs it calls, lives in [loader end, main start), which the D-16 check keeps free of SUBs; doc/design/SINGLE-USE-BLOBS.md gives the stack room left to a SUB) | T-loader-01, T-loader-02, U-loading-01 |
| D-113 | tools | A TILEDEF data line indented with spaces or tabs (e.g. `  a 0 0 1 1`) dies with "row must be an integer value": `btile_read_png_tiledefs` (`lib/RAGE/BTileUtils.pm:45-48`) collapsed blanks to one space and split on `/\s+/`, so the leading blank gave an empty first field, the name was empty and every field moved one place; found while fixing #180; #276 | code; fixed (#276: leading blanks are stripped before the split, so the line gives the btiles and tiledef line of the unindented one; the `games/mapgen` btilegen and mapgen output is unchanged) | T-btile-02 |
| D-115 | datagen | `CUSTOM_CHARSET` `RANGE` bounds were not checked, only the `MM-NN` pattern: MIN below 32 died reading the file at a negative offset, MIN above MAX with Perl's `Negative length`, and MAX above 255 was accepted, though the engine registers chars as 8-bit tile codes (`init_custom_charset`; JSP's `jsp_tile_register` takes a `uint8_t`); found reviewing #240; #283 | code; fixed (#283: at parse time a `RANGE` must be MIN-MAX with 32 <= MIN <= MAX <= 255, otherwise datagen stops with the file, line and range; `doc/design/DATAGEN.md` says the file's first glyph is char 32 and a MAX above 127 needs 8 bytes per char from 32 to MAX. Every game uses a valid range: generated output unchanged) | T-datagen-09 |
| D-116 | datagen | A numeric `CODESET` with leading zeros (`CODESET=00`) passed the range checks but was kept as a string, so `00` and `0` were different codesets (hash keys, `codesets/codeset_00.src`) for `GAME_FUNCTION`, `CRUMB_TYPE` and `BINARY_DATA`; and a `CALL_CODESET_FUNCTION_<fn>()` macro was emitted for a crumb action, which calls it without its `struct crumb_info_s *` argument (`codeset_call_function(N)` in a codeset since #248, `fn()` at home before); nothing used it; found fixing and reviewing #249 and #248; #285 | code; fixed (#285: after validation a numeric `CODESET` is kept as its integer's decimal string, in one helper (`normalise_codeset`) for the three directives; no call macro for crumb actions (T-datagen-01's `config` golden loses its `CALL_CODESET_FUNCTION_PILL_EATEN()` line). No game uses a leading-zero `CODESET` or a crumb action: generated output of the 13 test games unchanged) | T-datagen-11, T-datagen-01 |
| D-117 | tools | `tools/tiledef-mirror.pl:16` and `tools/tiledef-rotate.pl:16` match data lines with `^([\w_]+)\s+…`: a data line indented with spaces or tabs does not match and is printed unchanged, so its btile comes out neither mirrored nor rotated, with no error, while `btile_read_png_tiledefs` accepts the line since #276 (D-113); found while fixing #276; #290 | code; run (T-btile-02 before the fix: the indented lines of `-h`, `-v`, `-l` and `-r` came out as input); fixed (#290: leading blanks allowed before the name, as the parser does) | T-btile-02 |
| D-118 | datagen | A `SINGLE_USE_BLOB` NAME with any character other than a letter, digit or `_` (e.g. `NAME=my-sub`) is accepted by datagen (`tools/datagen.pl:1159-1176`) and loadertool, while `Makefile.common:79-80` collects SUB names with `grep -Po 'NAME=\w+'` and cuts the name at that character (`my`): the build then looks for files and targets of a SUB that does not exist and fails with a confusing error; found in the review of #272; #291 | code; run (T-datagen-04 before the fix: `NAME=my-sub` gave no datagen error); fixed (#291: datagen dies with `SINGLE_USE_BLOB: <file>, line <n>: invalid NAME 'my-sub', only letters, digits and '_' are allowed`; every SUB name in `games/` and `tests/` already fits) | T-datagen-04 |
| D-119 | datagen / codesets | On 48K, codeset code cannot reach home data as `doc/design/CODESET-DESIGN.md` describes: `all_codeset_assets` is not generated, so codeset code that uses it fails to link, and `codeset_assets` stays 0 (`init_codesets()` does not run: `fix_feature_dependencies` drops `CODESETS`), so code that reads through it reads ROM; codeset code that builds for both targets needed a 48K-only branch (U-loading-04's `ld_cs_addrs.c`, #247); found while fixing #247; #289 | code; fixed (#289: on 48K, a game with codeset functions gets the build feature `CODESETS_48` instead of `CODESETS`; datagen defines `all_codeset_assets` in `game_data.c`, with `game_state` and `home_assets` pointing at the home data, `banked_assets` at the home assets as the engine's `banked_assets` on 48K, and an empty function table (the functions are called directly); `init_program()` points `codeset_assets` at it. 128K builds and 48K builds without codeset functions are byte-identical; 48K builds with them grow by 15 bytes) | T-datagen-02, U-loading-04, U-loading-05 |
| D-120 | tools | `tools/tiledef-mirror.pl:17-27` and `tools/tiledef-rotate.pl:17-27` print only `name row col width height` for a data line: its type and `key=value` metadata are dropped, so a mirrored or rotated tiledef loses e.g. its decoration or item type (every btile becomes an obstacle) and its metadata; found while fixing #290; #294 | code; run (T-btile-02 before the fix: `a 0 0 1 1 decoration` and `b 0 1 3 2<TAB>item k=v` came out without type and metadata for `-h`, `-v`, `-l` and `-r`); fixed (#294: the rest of the line after the geometry is printed unchanged after the transformed geometry) | T-btile-02 |
| D-121 | build | `SUB_DIRS` and `SUB_BINS` (`Makefile.common:79-80`) take SUB names with `grep -Po 'NAME=\w+'` over the raw `SINGLE_USE_BLOB` lines without stripping `//` comments, which datagen, loadertool and the `sub_%` rules of `Makefile-128` strip: a `NAME=` in a trailing comment (`... COMPRESS=1// was NAME=yy`) adds a `sub_yy` that datagen never generates, or a second one if `yy` is a SUB too (then `cat $(TAPS)` puts its TAP twice in `game.tap`); no game in `games/` or tier U variant has a trailing comment on a `SINGLE_USE_BLOB` line; found while fixing #291; #295 | code; run (T-make-01 before the fix: `SUB_DIRS` and `SUB_BINS` of its `Game.gdata` ended with `sub_yy sub_yy`); fixed (#295: `sed 's://.*$$::'` before the name grep, as in `Makefile-128`) | T-make-01 |
| D-122 | datagen | `GAME_FUNCTION` and `CRUMB_TYPE` checked `CODESET` only with a numeric `>` comparison, so a non-numeric value such as `CODESET=foo` compared as 0, was accepted and reached the generated code as `foo`; `BINARY_DATA` already rejected it (D-34, #249); found in the #285 fix; #296 | code; fixed (#296: both accept only `home` or digits in the configured codeset range, as `BINARY_DATA` does; anything else stops datagen with the file and line. No game uses a non-numeric `CODESET`: generated output of the 13 test games unchanged) | T-datagen-11 |
| D-123 | hero | `hero_can_move_in_direction()` (`engine/banked_code/common/hero.c`) checked a move for obstacles one straight step (`dx`/`dy`) away, also for a diagonal move, whose step (`dx_diag`/`dy_diag`) is shorter: a diagonal move next to an obstacle was refused although the diagonal step does not reach it. With `GAME_AREA LEFT=0` and the hero's x between the two steps, the straight step went below x 0 and the check read column 31, at the other side of the screen (`TOP=0` with an up diagonal: rows 29-31, past the tile type map). No game in `games/` has `LEFT=0` or `TOP=0`; found while fixing #267; #292 | run (`U-hero-04-wrap`, wide@48:sp1, host build: `check=30 got=5120`, the hero stayed at x 20); fixed (#292: `hero_can_move_in_direction()` checks the new position `hero_animate_and_move()` computed, with the step it applies) | U-hero-04-wrap |
| D-124 | loadertool | Nothing checks that the asm loader, plus the stack it keeps below the main start (D-112, #275), fits between its ORG and the main start (256 bytes on 48K, 388 on 128K): the loader grows with each bank and SUB, and one that runs past the main start is overwritten by the main binary it loads right after itself, with no build error; on 128K the ROM 1 ISR pushes IX and scans the keypad (with FLAGS bit 4 set), up to 32 bytes of stack, so the #275 figure of at most 20 bytes holds only on 48K; found reviewing #231; #273 | code; fixed (#273: `Makefile-48`/`-128` run `loadertool.pl -c asmloader.bin -t <48\|128>` right after assembling the loader, which fails the build with the sizes when loader size + 20 bytes (48K) or + 38 bytes (128K) (6 since D-128) exceeds main start - loader ORG; the reserve's derivation from the ROM is in `tools/loadertool.pl`; doc/design/SINGLE-USE-BLOBS.md corrected) | T-loader-03 |
| D-125 | loadertool | The 48K side of D-124: the 48K loader at 0x5E00 has 256 bytes below main (0x5F00), each SUB adds a load and a call (20 bytes for a plain SUB), and nothing fails the build when enough SUBs take it past main: a scratch copy of `sub_bufs_48` with 12 one-byte SUBs built with exit 0 and a 276-byte loader (0x5E00-0x5F13), so the main binary load overwrites the loader's own code; found fixing #232; #281 | code; fixed by the D-124 check (#273): the same build now fails with "276 bytes of loader at 0x5E00 plus 20 bytes of stack need 296 bytes, but the main binary starts at 0x5F00, 256 bytes after the loader ORG (40 bytes over)" (6 since D-128); #281 adds the many-SUBs 48K case to T-loader-03 | T-loader-03 |
| D-126 | loader | The asm loader ran with interrupts enabled after each tape load: the ROM's `LD_BYTES` returns through SA/LD-RET, which executes `EI` (0x054F), and the loader's first `di` came only before the first SUB call, so the gaps between loads and the whole swap or decompression of the first SUB (in `GAME_CONFIG` order) ran with the ROM ISR active; on 128K it writes FRAMES (0x5C78-79) on every interrupt, and depending on the data KSTATE (0x5C00+) and the keypad variables (0x5B86-0x5B8A), into a SUB loaded over them. Confirmed in JNEXT with a scratch copy of `sub_bufs_128` whose SUBs are `big` (4 KB, swapped from 0x6000 to 0xD200) then `dsbuf1` (0x5B00-0x5F0A): 4 ISRs ran during `big`'s swap, `dsbuf1`'s byte at 0x5C78 went from 0xC1 (`pop bc`) to 0xC5 (`push bc`), and `dsbuf1` crashed when it ran; 48K is not affected (SUBs load at 0xC000 or above); found reviewing #231; #274 | code; fixed by D-128 (#297): the loader runs under `di` from its first instruction to its jump to main; with the fix the same probe ran no ISR before main and `dsbuf1` held its bytes; #274 adds the T-loader-01 check that interrupts are off at every swap, decompression and SUB call | T-loader-01 |
| D-127 | datagen / 128K | A screen with no `DATASET`, or `DATASET home` (the default documented in `doc/design/DATAGEN.md`), in a 128K game was written to `screen_dataset_map` with `%d`, so `home` became dataset 0 (Perl's `Argument "home" isn't numeric` warning), with its index in the home dataset's screen table as local index: `map_enter_screen()` then activated dataset 0 and read that dataset's screen at the index, another screen (out of bounds if the dataset has fewer). The engine has no home path for screens on 128K: `banked_assets` is fixed at 0x5B00, as `doc/design/BANKING-DESIGN.md` says ("Each screen is defined inside a DATASET"); found reviewing #189; #278 | run (a copy of `games/default` with Screen02, the start screen, without `DATASET`: JNEXT shows Screen01 at start, `screen_dataset_map[1]` = 0,0); fixed (#278, owner's choice: on 128K every `SCREEN` needs a numeric `DATASET`, checked after all files are read, so a `PATCH_SCREEN` may set it; otherwise datagen stops with the screen, file and line. `doc/design/DATAGEN.md` says the `home` default is 48K only. Every 128K test game sets a numeric `DATASET` on every screen: generated output unchanged) | T-datagen-17 |
| D-128 | loader | Every tape load of the asm loader returned through the ROM's SA/LD-RET (0x053F), which enables interrupts (`EI` at 0x054F): on 128K the ROM 1 ISR (FRAMES at 0x5C78, and depending on the data KSTATE at 0x5C00 and the keypad variables at 0x5B86-0x5B8A) could run between two loads, after a SUB had been loaded over the system variables; a `di` right after each load (the fix first proposed for #274) would still leave the window of `JR C`, `POP AF`, `RET` after the `EI`, about 20 T plus the INT pulse; it also made the loader's stack reserve 20 bytes (48K) and 38 (128K, ROM 1's ISR with the keypad scan); 48K is not affected (SUBs load at 0xC000 or above); found fixing #274; #297 | code; fixed (#297, owner's option 2: the loader calls its own `LD_BYTES` routine, which runs the ROM prologue 0x0556-0x055C without its `DI` and jumps to 0x0562, past the push of SA/LD-RET, so the ROM returns to the loader with interrupts still disabled from the loader's first `di` to its jump to main; the border is restored from BORDCR once, after the last load; BREAK still aborts a load, to `to_basic`, without the "D BREAK" report; the stack reserve is 6 bytes on both targets) | T-loader-01, T-loader-03, U-loading-01 |
| D-131 | build | `SUB_DIRS` and `SUB_BINS` (`Makefile.common:84-85`) took SUB names with a case-sensitive `grep -Po 'NAME=\w+'`, while datagen and loadertool lower-case argument keys and the `sub_%` rules of `Makefile-128` match `NAME=` with `grep -i`: a SUB written `SINGLE_USE_BLOB name=foo ...` passed datagen but was left out of `SUB_DIRS`, `SUB_BINS` and `SUB_TAPS`, so it was never built nor put in `game.tap` while the asm loader loads it; no game in `games/` uses lowercase keys; noted in the #283/#285/#291 reviews; #298 | code; run (T-make-01 before the fix: `SUB_DIRS` and `SUB_BINS` had no `sub_kl`); fixed (#298: `grep -Poi`, as `Makefile-128`. Rejecting lowercase keys in datagen instead was not chosen: datagen accepts lowercase keys everywhere, e.g. `load_address=`, and games using them would break) | T-make-01 |
| D-132 | datagen | `GAME_FUNCTION TYPE=crumb_action` was accepted (`crumb_action` is in `@valid_game_functions`, the type datagen gives `CRUMB_TYPE ... ACTION_FUNCTION=` functions): in the home codeset, or on 48K, `game_data.h` got both `void f( void );` and `extern void f( struct crumb_info_s *c );`, which SDCC rejects (error 91); with `CODESET=N` on 128K the function was put in the codeset table and never called (nothing calls `run_game_function_crumb_action()`, and no crumb type names it); no game in the repository uses it; #298 | code; run (T-datagen-04 before the fix: datagen exited 0); fixed (#298: `GAME_FUNCTION` dies with `GAME_FUNCTION: <file>, line <n>: TYPE=<type> is not a game function type, declare a crumb action with CRUMB_TYPE ... ACTION_FUNCTION=<name>`; `crumb_action` stays in `@valid_game_functions`, which also makes the empty `run_game_function_crumb_action()` macro, so generated output is unchanged) | T-datagen-04 |
| D-133 | datagen / JSP | JSP composites at most `JSP_SPRITE_REGISTRY_SIZE` (16) sprites: `jsp_register_sprite()` (`external/jsp/lib/jsp_sprite_c.c`) silently drops a sprite past it ("registry full — sprite will not be composited"), and the per-row set of `jsp_covered.asm` (`cc_row_active`, `ds 32`) has room for 16, so the define cannot simply be raised. datagen sized the pool `GFX_JSP_MAX_SPRITES` (most enemies on one screen + hero + `MAX_BULLETS`) without checking it against 16: a JSP game needing 17 built and one of its sprites was never drawn, with no panic even in a debug build. Tier U `enemy` (14 enemies + hero + 4 bullets = 19, on 48:jsp and 128:jsp) was such a game; it passed only because no bullet was ever moved, so at most 15 sprites were registered; found working on #303 | code; fixed (#303: for `SPRITE_ENGINE JSP` datagen reads `JSP_SPRITE_REGISTRY_SIZE` from `external/jsp/include/jsp.h` and stops with "SPRITE_ENGINE JSP: the game needs N sprites (GFX_JSP_MAX_SPRITES: E enemies on screen 'S', 1 hero, B bullets) but JSP draws at most 16 (JSP_SPRITE_REGISTRY_SIZE)"; tier U `enemy` gets one bullet (`hero.extra`, no case fires), 16 sprites; no game in `games/` is near the limit; JSP unchanged). Since JSP v0.2.0 (#307) the per-row set is sized from `JSP_SPRITE_REGISTRY_SIZE` (jorgegv/jsp#1), so the define can be raised (`-DJSP_SPRITE_REGISTRY_SIZE=N`, which datagen's check, reading `jsp.h`, would not see), and draw/move return 0 for a sprite left out of the registry (jorgegv/jsp#2; RAGE1 does not check it: its pool never exceeds the registry). Since #313 the JSP build sets `JSP_SPRITE_REGISTRY_SIZE` to `GFX_JSP_MAX_SPRITES` (`-DJSP_SPRITE_REGISTRY_SIZE` in `CFLAGS`, `Makefile.common`, read from `game_data.h`; every build recompiles JSP with it, since `make clean` removes JSP's objects, #311), so the registry and its tables are the game's pool, and datagen's check is the registry's 8-bit limit, 255, instead of 16 read from `jsp.h`; tier U `enemy` has 17 enemies, 18 sprites on the screen (U-enemy-06) | T-datagen-18, U-enemy-06 |
| D-134 | JSP | A JSP sprite whose `ypos` is a multiple of 8 still covers and colours `rows + 1` rows (`jsp_redraw_begin()`, `external/jsp/lib/jsp_frame.asm`: `r1 = r0 + rows`; columns are trimmed to `cols` when `xpos` is aligned, rows are not), so the cells of the row under its graphic take its ink: background pixels there change colour. SP1 draws and colours its extra row only when the sprite is shifted, and `gfx.h` (`gfx_sprite_set_color()`) says JSP colours only the cells its graphic is drawn in. Seen in `I-default_jsp-win.1` (#306): Screen01's red Ghost1 at (72,8) inks r3c9..r3c10 red (attribute 0x02, SP1 0x07), and the background dot in r3c10 shows red on JSP, white on SP1; #307 (JSP jorgegv/jsp#5) | run (`I-default_jsp-win` capture 1 against the same capture of `default`). Not XFAIL: the cells are inside both sides' footprints, so the capture masks them and passes. (The same comparison shows `gfx.h`'s "SP1 also colours the extra column and row it allocates" holds only for a shifted sprite); fixed (#307: `external/jsp` moved to JSP v0.2.0, whose `jsp_redraw_begin()` (`external/jsp/lib/zx/jsp_frame.asm`) trims the row as it trims the column, JSP 0b8d461; `gfx.h` `gfx_sprite_set_color()` corrected: both backends colour the extra column and row only when the sprite is shifted that way. Host builds of `default_jsp`, `I-default_jsp-win` capture 1, old gitlink 2b2b047 against v0.2.0: the only difference on the whole screen is r3c9..r3c10, attribute 0x02 → 0x07 (SP1's value), pixels identical; capture 3 identical; capture 2 differs only inside the masks (sprite positions and an animated btile: timing, which also differs between the old-gitlink host run and the container reference). The JSP footprint of `scrcmp.pl` (§3.8) took `rows+1` rows for every sprite, so the cells were masked; #307 narrows it to `rows` when `ypos` is a multiple of 8 (T-lib-02), with which the old `I-default_jsp-win` reference fails on those two cells, and regenerates that reference from the container build: the same two cells are its only screen difference in `.1`) | T-lib-02, I-default_jsp-win, U-gfx-02 (#309) |
| D-135 | tools | `mem-summary-jsp-48.sh` and `mem-summary-jsp-128.sh` leave out the `smc_*` sections, which the linker places after the code: with JSP v0.3.0 (#320) `smc_user` holds 692 bytes ($D19D-$D451 in `default_jsp`), so `make mem` reports that much more FREE than there is | code; fixed (#321: both scripts read `__smc_jump_vectors_head` .. `__smc_user_tail` and report an `smc` row, counted in TOTAL; `default_jsp` FREE 5795 → 5102, now the gap between the end of the binary and `jspdata`; `minimal_jsp` 16325 → 15633; `mem-compare.sh` lists the row; the SP1 builds' `smc_*` sections are empty). Since then all four scripts count TOTAL to the end of the main binary (`__BSS_END_tail`) and the 48K `intstk` inclusively, so FREE is exact: `minimal_jsp` 15633 → 15630, `minimal` 12006 → 12003, `default` 1608 → 1607 (the 1-byte `rodata_error_string_end` and `data_threads` after the code, and the last `intstk` byte, were left out) | B-20 |

Other notes, not defects by themselves: `F_HERO_ALIVE` is never cleared (so
`IS_HERO_ALIVE` is dead code); the background seed depends on menu timing (§3.8).

---

## 11. Existing tests: reuse and retirement

| Item | Decision |
|---|---|
| `tests/00regression/` | Runner replaced by `tests/lib/jnext.sh` (fixes D-21); the `minimal` test becomes `I-minimal-boot` with a `.scr` reference. Directory removed once migrated. Done: removed (task 10, #133). |
| `tests/cbd_compress/` | Cells of the `.dmp` fixtures (as `tests/tools/fixtures/btile/<game>.cells`) and the "original vs reconstructed" check reused in T-btile-01 (task 18). Prototype scripts retired: moved to `misc/experiments/cbd_compress/` (task 10, #133). |
| `tests/dataset_bank_optimizer/` | Dataset sizes reused as a T-banktool fixture. Moved to `misc/experiments/` (task 10, #133). |
| `tests/test_attr_extract.pl`, `tests/test.png` | Become T-png-01 (task 18: its call repeated, the image copied to `tests/tools/fixtures/png/`); the originals move with the experiments in task 10. Done: `misc/experiments/` (#133). |
| `layout/` (+ `szxdata/`) | Earlier tool that prints `game_state` field offsets through the ZX Printer; superseded by `tests/lib/offsets.c` (compile-time, no emulator). Retired with task 10: moved to `misc/experiments/layout/` and `misc/experiments/szxdata/` (#133; moved rather than deleted, as Q5 decides for the experiments). |
| `tests/arkos/` | Not reused (hard-coded host paths); the idea of byte-identical player assembly is noted. Moved to `misc/experiments/` with the experiments in task 10 (Q5). Done (#133). |
| `banked_data`, `banked_engine_migration`, `code_size_opt`, `dataset_optimizer`, `easy-banking`, `forced_org_data`, `local_var_unoptimization`, `test1.c`, `test2.c`, `beeptest.c`, `textbox.c`, `fx.*` | Historical experiments and reports, not tests. Move to `misc/experiments/` (Q5) in phase 0, after confirming nothing references them. Done (#133): moved with `git mv`, `misc/experiments/README.md` lists them; their dead make targets (`tests`, `test1`, `test2`, `beeptest`, `textbox`) removed (D-24). |

---

## 12. Implementation phases and task list

Each task is one reviewable change. Effort: S < ½ day, M ½–2 days, L > 2
days. Definition of done for every task that adds tests: the tests run in
`make test` (nightly-only and tier P tests: in `make test-full`), and any defect they reproduce has an issue and an XFAIL entry
(§3.9).

**Phase 0 — infrastructure**

1. (M) `tests/` layout, `tests/Makefile`, top-level `make test*` targets, `testlib.sh` with per-case accounting (and T-lib-01) (PASS/FAIL/XFAIL/XPASS/MISSING/SKIP), `test.conf` parsing (variants, targets, cases with `@target`, PRIMARY, XFAIL keys, FRAMES, MUTATES, POSTCHECK), `tests/README.md`. `testlib.sh` also extracts the `CASE` lines from `run.log`/`magic.out` and applies the `run.log` checks (fail-safes, missing-card lines, MUTATE); see §3.3, "Where the accounting runs".
2. (M) `tests/lib/jnext.sh`: binary and SD-card discovery and validation (SHA-256 pin), per-run `JNEXT_CONFIG_DIR` and card hard link, frame bound, wall-clock timeout, magic port check, artifacts, JNEXT's exit status; self-check `tests/tools/lib-jnext.t` (fake jnext). The log fail-safes, CASE/EV line parsing and the MUTATE check are in `testlib.sh` (task 1).
3. (M) CI spike: a throw-away boot test of `minimal` in GitHub Actions with pinned JNEXT and SD card; measure build/run times; answer Q1 and record the Q2 card; set the §9 budgets. *Done* (#126): results, Q1/Q2 answers and budgets in §9.
4. (M) `tests/lib/rt/` (incl. `rt_reset_game`), `tests/lib/offsets.c` + offset extraction, `tests/lib/jdspp.pl` (symbols, banked pages, `@@opt:`, `#include`) with T-lib-03.
5. (L) Standard guards (§3.7) generated by `jdspp.pl` and validated on all four targets (no false positives over a long run of `minimal`, `minimal_jsp`, `default` and `default_jsp`); the pause-freeze capture (§3.6) on all four targets, each guard shown to fire once; the JSP sprite footprint, `tests/lib/scrcmp.pl` with masks and `.pos` files, T-lib-02. *Done* (#128): validation in §3.7, capture in §3.6, footprints and `.pos` in §3.8; no reference files committed yet.
6. (M) `tests/lib/buildcheck.pl` with the layout checks needed by staging (B-05, B-06, B-07, B-08, B-22) and the B-02 warnings allowlist (and T-lib-05).
7. (L) `tests/lib/stage.sh`, `tests/lib/run-units.sh`, `make test-update-refs` and `tests/units/common/`: staging, variants, `game_config.extra`/`hero.extra` fragments, target rewriting, `rt` injection; first program `collision` end to end on all four targets as the template. As built (#130): §3.2 "As built", the reference update in §3.3, `collision` in §6.3 (U-collision-01, -05, -05-cell32 XFAIL D-12); found D-52 (#193).
8. (M) Tier I harness (§3.10, `tests/lib/run-integration.sh`): per-game build cache, `RELEASE=1` staging, offsets per game, end-of-game verdict points, `SHARED=`, the `EV` trace hooks (§3.8); `tests/00regression/minimal` migrated to `I-minimal-boot` with a `.scr` reference. *Done* (#131): `tests/lib/run-integration.sh`, `tests/lib/tier-i.jds`, `tests/integration/minimal-boot/`; as built in §3.10 (cache reused across runs by key, `BUILD_ONLY`/`NOBUILD` for container builds, generated `endgame.jds`); `tests/00regression/` stays until task 10 (removed there, #133).
9. (S) Settle Q6 (intended behaviours) and record the answers in this document, before the tests that depend on them are written. Done: §13 (owner, 2026-12-05).
10. (S) Remove the dead `tests` make targets (D-24) and `tests/00regression/`; update or retire what points to it (`.claude/skills/jnext-regression`, `doc/obsolete/ADDING-JSP-SPRITES.md`); move historical experiments (Q5); retire `layout/` and `szxdata/` (§11); fix the doc mismatches in D-23. *Done* (#133): dead `tests` targets removed from `Makefile.common`; `tests/00regression/` removed; the `jnext-regression` project skill rewritten for the tier I workflow (`make test-integration`, `make test-update-refs ONLY=I-...`) rather than retired, because a screen-regression workflow still exists and the skill now points at it; `doc/obsolete/ADDING-JSP-SPRITES.md` notes the old framework is gone; the experiments, `layout/` and `szxdata/` moved to `misc/experiments/` (§11; relative paths inside them adjusted to the new depth; `make linecount` excludes `misc/experiments/` as it excluded `tests/`); D-23 and D-53 (#195) fixed in `doc/design/DATAGEN.md` and `doc/design/GAME-EVENTS.md`.

**Phase 1 — build tests (tier B) and fast CI**

11. (S) `tools/tapdump.pl` test (T-tapdump-01), needed by B-11.
12. (M) B-01, B-02, B-09, B-10, B-11, B-17; release configuration builds. Done: `tests/build/run.sh` (§4), B-09/B-10/B-11/B-17 in `buildcheck.pl` with fixture cases in `tests/tools/buildcheck.t` (T-lib-05).
13. (M) B-04, B-12, B-13, B-14a/b, B-15, B-16a/b. Done: B-04, B-12, B-13, B-16a/b in `buildcheck.pl` with fixture cases in `tests/tools/buildcheck.t`; B-15, B-14a/b (`<game>@repro` runs) and the `maxds` build (`tests/build/maxds_pad.pl`) in `tests/build/run.sh` (§4).
14. (M) B-03, B-18, B-20, B-21 (+ B-19 optional). As built (#137): runs `invalid` (B-03), `external` (B-18) and `<game>@build48|128` (B-21, `FULL=1` only, `tests/build/forced.txt`, `tests/build/boot.jds`) in `tests/build/run.sh`; B-20 by the runner (`make mem`) and `buildcheck.pl -m` with fixture cases in `tests/tools/buildcheck.t`; B-19 not built (§4.2). In CI, B-21 is split between the container and the JNEXT host with `BUILD_ONLY`/`NOBUILD` (#146, §9 "`test-full` as built").
15. (M) CI `test-fast` job (B + T as they exist) on all pushes and PRs, pinned container; replaces `build-test-games`. As built (#138): `.github/workflows/test-fast.yaml`, §9 "`test-fast` as built".

**Phase 2 — tool tests (tier T)**

16. (M) T-datagen-01 … 06 (fixtures per directive family; as built: base fixture plus overlays, `tests/tools/lib/DatagenTest.pm`, §5.1).
17. (M) T-datagen-07 … 12 (as built: same base fixture and `DatagenTest.pm`, §5.1; expected values computed in the tests; XFAILs D-01 (fixed, #219), D-02, D-25 (fixed, #240), D-33 (fixed, #248), D-17 (fixed, #232); `T-datagen-07-xymax` SKIP #169, a real check since #169).
18. (M) T-btile, T-png, T-file, T-config, T-arkos. As built (#141): `tests/tools/T-btile-01.t`, `T-btile-02.t`, `T-png-01.t`, `T-file-01.t`, `T-config-01.t`, `T-arkos-01.t`; each property shown to catch a mutated copy of its module; defects found: D-38 … D-41 (§10).
19. (M) T-banktool, T-loader, T-bfgen. As built (#142): `tests/tools/T-banktool-01.t` … `-03.t`, `T-loader-01.t`, `T-loader-02.t`, `T-bfgen-01.t`, shared helpers in `tests/tools/lib/BankTest.pm` (temporary trees laid out as the tools read them, tool runs with a time limit); each property shown to catch a mutated copy of its tool; XFAIL D-15 (fixed, #230), D-16 (fixed, #231), D-35 (fixed, #250); defects found: D-47 … D-49 (§10; D-47 fixed in #188; D-48 fixed, #189; D-49 fixed, #190). banktool's header lists the dataset bank preference as (1, 3, 7, 6, 4), but it fills banks in sorted order (1, 3, 4, 6, 7); the tests do not depend on either order.
20. (S) T-mapgen, T-btilegen, T-png2scr. As built (#143): `tests/tools/T-mapgen-01.t`, `T-mapgen-02.t`, `T-btilegen-01.t`, `T-png2scr-01.t` (§5.4); each property shown to catch a mutated copy of its tool; XFAIL D-40 (fixed by #181: PASS); defects found: D-50 (fixed, #191), D-51 (fixed, #192).
21. (M) T-cov-01 and `tests/coverage/keywords.txt` (report-only until phase 3 is complete). As built (#144): `tests/tools/T-cov-01.t` and `tests/coverage/keywords.txt` (§5.5); each part and each own-error check shown to react to a mutated copy (fake keyword regexes and alternation in `datagen.pl`, fake `BUILD_FEATURE_` in `engine/`, fake flow check/action, malformed and unknown owners, staging and datagen failures).

**Phase 3 — subsystem programs (tier U) and emulator CI**

22. (M) CI `test-emu` job (U primary targets + I as they exist) with pinned JNEXT and cached SD card. As built (#145): `.github/workflows/test-emu.yaml`, §9 "`test-emu` as built"; `BUILD_ONLY`/`NOBUILD` in `tests/lib/run-units.sh` (§3.2); the CI spike (`ci-spike.yaml`, `.github/ci-spike/`) removed.
23. (S) CI `test-full` nightly job (grows as the full-matrix variants, B-21 and tier P arrive). As built (#146): `.github/workflows/test-full.yaml`, §9 "`test-full` as built"; `BUILD_ONLY`/`NOBUILD` for B-21 in `tests/build/run.sh`; tier P left to tasks 42–44.
24. (M) `hero`. As built (#147): §6.4 "As built"; `rt_case_skip()` added to `rt` (§3.5); U-hero-06 XFAIL D-08; `U-hero-03-rb` and U-hero-07 SKIP #169/#170 with their measurements (`U-hero-03-rb` a real check since #169).
25. (M) `damage`. As built (#148): §6.5 "As built"; U-damage-02 XFAIL D-05 (PASS since #222) and U-damage-04 XFAIL D-06 (PASS since #223) (both reproduced on 48:sp1 and 128:sp1); U-damage-05 runs in `advanced` only (health exists only in advanced mode). U-damage-06 (#256, D-103) added later, in both variants; reproduced on all four targets before the fix. U-damage-07 (#262, D-107) the same. U-damage-08 (#266) added later, in `simple`; it failed on both targets before the fix.
26. (M) `enemy` + remaining `collision` cases. As built: §6.6 and §6.3 "As built"; XFAIL D-10 (`U-enemy-03-default`, `-zero`), D-04 (U-collision-03); found D-55 (`U-enemy-01-bounds`; fixed, #197) and D-56 (`U-enemy-05-frame`); `CHANGE_SEQUENCE_VERT` owned by U-enemy-03 in `tests/coverage/keywords.txt`; `buildcheck.pl` (B-04, B-08) follows HL through `ld h`/`ld l` when it reads the `heap_init()` arguments: the 128K `enemy` builds (heap 0x7480, size 0x0B80) load the start with `ld h,0x74` only, which the parser read as a heap of 0x7480 bytes at 0x0B80 (fixture cases in T-lib-05).
27. (M) `bullet`. As built (#150): §6.7 "As built"; U-bullet-03 was XFAIL D-12 (fixed by #227: PASS); `U-bullet-04-diag` was SKIP #173 with its measurement (#173: horizontal shot intended, documented; PASS, all four diagonals); extra cases `U-bullet-01-frame` (gated by a compiler probe: SKIP #199 with the host's z88dk, run with the container's; D-54; the probe removed by #199) and `U-bullet-01-blank` (was XFAIL #200, D-58; fixed by #200: PASS); defects found: D-54, D-58 (§10).
28. (M) `map`. As built (#151): §6.8 "As built"; U-map-03 XFAIL D-03 (variant `lost_warp`, 48:sp1; PASS since #220); `U-map-03-exit` SKIP #171 with its checks (PASS since #171: the redirect is a feature); new case `U-map-06-static` XFAIL D-63 (#204); U-map-05 also as `U-map-05.scr` (paused capture); new variant `home_btile` (128:sp1), `B-01@home_btile` XFAIL D-57 (#203); U-map-05 and `U-map-05.scr` XFAIL #183 (D-42) on 128:jsp (until #183 fixed it); defects found: D-57 (#203), D-63 (#204) (§10).
29. (M) `btile`. As built (#152): §6.9 "As built"; U-btile-03 split into `U-btile-03`, `-seq` (XFAIL #201, D-59, new) and `-first` (XFAIL #202, D-60, new; fixed by #202: PASS, and A6 added for `ENABLE_BTILE`); its schedule counted in animation ticks (#199); U-btile-06 was XFAIL D-11 (reproduced on 48:sp1; fixed by #226: PASS); U-btile-02 checked in the guest instead of a `scr` capture.
30. (S) `inventory`. As built: §6.10 "As built"; U-inventory-01-all SKIP #172 with its measurement (`ADD_TO_INVENTORY` completing the inventory does not set `F_GAME_GOT_ALL_ITEMS`; a PASS since #172 fixed it); the grab path of the all-items flag is checked in U-inventory-01; the inventory area is checked from screen memory in the guest instead of an `.scr` capture; the test code is kept small for the 128K home limit (LOWMEM symbols below 0xC000 with the CI container's z88dk); found D-61 (docs: crumb `ACTION_FUNCTION` argument; fixed (docs, #205)).
31. (L) `flow` (unit tables for 28 checks and 28 actions, scenarios). As built: §6.11 "As built"; variants `checks`, `actions` (48:sp1, 128:sp1), `scn` (48:sp1 only: it does not fit in 128K home memory) and `tracker` (128:sp1, the 4 tracker actions only) instead of `base` + `tracker`; the tracker actions whose effect is in banked memory are checked and reported by the variant's script; the `WARP_TO_SCREEN` rules fire in U-flow-04 to switch screens; flow var limits asserted as modulo 256; U-flow-02-INC_LIVES-max, -ADD_TO_INVENTORY-all, -DISABLE_ENEMY-alive and U-flow-04-order SKIP #175, #172, #174, #176 with their measurements (-ADD_TO_INVENTORY-all a PASS since #172 fixed it; -DISABLE_ENEMY-alive and the new -ENABLE_ENEMY-alive PASS since #174; -INC_LIVES-max a PASS since #175; U-flow-04-order a PASS since #176); found D-64 (datagen: hex values of `LIVES_*`/`ENEMIES_*` checks and `TRACKER_PLAY_FX` compiled as 0; U-flow-03-hex XFAIL #206); #199 also miscompiles `timer_update_all_timers()` with the host's z88dk (game time counted per iteration), which U-flow-03 compensates.
32. (M) `game_state`. As built: §6.12 "As built"; the `game_time` rate is case U-game_state-06-rate, which a guest probe of the compiler turned into SKIP #199 on builds whose z88dk miscompiled `timer_update_all_timers()` (the host's; PASS in the CI container; the probe removed by #199); U-game_state-06-first was XFAIL D-18 (fixed by #233: PASS) and U-game_state-03 (`stale_map`) was XFAIL D-30, both reproduced (D-30 fixed by #245: PASS); D-37 not reproduced by U-game_state-02; U-game_state-08 (#178) does, fixed by #178.
33. (S) `controller`. As built (#156): §6.13 "As built"; all five cases pass (no defect found); U-controller-04 redefines the keys from the game-loop code, not the menu.
34. (M) `sound`, including `tests/lib/audiocmp.pl` and T-lib-04. As built: §6.14 "As built", §3.8 (audio anchors by the 64-bit master cycle of the log prefix instead of frame and T-state), §5.6 T-lib-04; new `test.conf` key `AUDIO_LOG`; references from reference generators that drive the same players without RAGE1 (`tests/units/sound/refgen/`); the Arkos2 effect checks split into U-sound-04-fx, XFAIL D-81, #210 (found: the Arkos2 stub passes `16 - FX_VOLUME` as the effect channel; fixed in #210, the XFAIL removed); U-sound-03 is toolchain-independent (no #199 probe).
35. (M) `banking`. As built (#158): §6.15 "As built"; the script reports U-banking-01 (0x7FFD writes, paged bank, IFF1) and `postcheck.pl` U-banking-02, -05 and -06 (dataset dumps, banked function list, snapshot); U-banking-06 compares the AY writes of two windows of the same run instead of a reference; new case `U-banking-02-init` XFAIL D-85, #209 (new: `init_datasets()` does not load dataset 0); U-banking-03 (`maxds`, a static padding of dataset 1 under a heap enlarged by 24 enemies) XFAIL D-01 with `B-04@maxds`, `B-08@maxds` (D-01 fixed in #219: the padding cut to the new limit, they pass); the tier B `maxds` build is kept (§4).
36. (M) `loading`. As built (#159): §6.16 "As built"; the tape loads in real time, through a new tier U `test.conf` key `JNEXT_ARGS`; U-loading-01/02 reported by `tests/units/loading/postcheck.pl` from the script's logs and memory dumps; variant `png` also on 128:sp1; defect found: D-89, #211 (the 48K BASIC loader with a loading screen runs out of memory; `U-loading-03` and `U-loading-03.scr` were XFAIL on `png@48:sp1` until #211 fixed it).
37. (M) `gfx`. As built (#160): §6.17 "As built"; U-gfx-01 compared with a hand-written event trace by `postcheck.sh`, XFAIL D-19 on 48:sp1 (reproduced); U-gfx-02, -03 and -04 checked in the guest instead of `scr` captures; U-gfx-05 checked in the guest and as `U-gfx-05.scr` against one reference for SP1 and JSP; U-gfx-06 and `B-02@charset255` XFAIL D-20 (reproduced); U-gfx-01 no longer listed for D-42 (gfx prints at the screen origin).
38. (S) T-cov-01 switched to enforcing; fill remaining gaps. As built (#161): §5.5 T-cov-01 "As built (task 38)": enforcing; allow-list `ALLOWED` with a reason (3 entries datagen stores and never reads); the owner rule parses the `.gdata` the owning test feeds datagen (`T_COV_CAPTURE` in `DatagenTest.pm`) instead of its text; the keyword extractor reads `m/.../` forms and fails on any `^KEYWORD` match it cannot classify; gaps closed by T-datagen-07 `-anim` and `-png` and by naming U-btile-04; new T-make-01 for D-90 (XFAIL until #212 fixed it).

**Phase 4 — integration (tier I)**

39. (M) `I-<game>-boot` for the remaining 12 games, `I-minimal-release`, `I-<game>-menu`. As built (#162): §7 "As built (task 39)"; `tests/lib/start-menu.jds` and `start-subs.jds` drive the start sequences; I-&lt;game&gt;-menu is three runs per game (`-menu`: screens and Kempston; `-menu-sinclair`; `-menu-redefine`, default/default_jsp); `I-default_jsp-boot.scr` and `I-default_jsp-menu.scr` XFAIL #183 (D-42) until #183 fixed it; found D-97, #213 (`I-monochrome-boot.scr`, `I-monochrome-menu.scr` XFAIL #213 until #213 fixed it).
40. (L) `I-default-win`, `I-default-lose`, `I-get_weapon-knife`, `I-damage_mode-health`, `I-crumbs-all`, `I-mapgen-warps`. As built (#163): §7 rows and §3.10 "As built"; shared helper `tests/lib/drive.jds`; `I-default-win` keeps the hero immune (`MUTATES=1`); `I-mapgen-warps` takes 10 warps of 12 (14 before the D-51 fix, #192); found D-101 (#214: `I-default-win` freezes on correct builds, XFAIL #214 there, SKIP #199 by an in-guest probe on builds with the #199 miscompile; checked: host SKIP, container XFAIL, container with a curing `halt` mutant XPASS); D-37 not reproduced by `I-default-lose`.
41. (M) `I-*-audio`, `I-*-trace`, `I-monochrome-screens`, `I-blobs-bindata`. As built (#164): §7 "As built (task 41)"; new tier I `test.conf` key `AUDIO_LOG`; the audio runs compare against the sound program's generator references (`tests/units/sound/ref/`); the trace pair and `I-monochrome-screens` freeze the enemies (`MUTATES=1`); `I-monochrome-screens` masks the D-97 menu border (judged since #213); `I-blobs-bindata` decompresses the dump in its POSTCHECK; no new defect; D-42 no longer lists `I-default_jsp-trace`; D-101 (#214) freezes some container builds of `default` in the trace walk, depending on the layout: testlib accepts an in-guest `XFAIL #<issue>` (§3.3, T-lib-01 s39–s41), which the trace pair and `I-monochrome-screens` report when their freeze probe fires (cases `-probe`, `-isr`; SKIP #199 for `-isr` on builds with the miscompile).

**Phase 5 — nightly, performance, soak (tier P)**

42. (M) P-01, P-02, P-06. As built (#165): §8 "As built (task 42)"; `tests/perf/` (`run.sh`, `perf.jds`, `check.pl`, `budgets.txt`, `test.conf`), `make test-perf`, tier P steps in `test-full` (§9); deviation: a screen tour (forced warps, `MUTATES=1`) instead of a walk; P-01 budgets from the CI container, `SKIP #199` on builds whose D-54 probe shows the miscompile (every host build today); each check shown to react to a mutant (P-01: +100-step busy loop per iteration in `game_loop.c`, container build of `minimal`, FAIL avg +829.8 %; P-06: datagen's heap 40 bytes short, FAIL on an allocation failure; P-02: a 20-step loop in `do_timer_tick`, recorded 534 → 2083 T-states); no new defect.
43. (M) P-05 soak. As built (#166): §8 "As built (task 43)"; `make test-soak`, in `make test-full` and its own CI job (§9); 65 PASS on both toolchains, about 3.5 h for the 13 games.
44. (M) Optional: P-03, P-04 reports. As built (#167): §8 "As built (task 44)"; `PROFILE=1 make test-perf` (`tests/perf/profile.pl`), `JNEXT_COVERAGE=1` in `tests/lib/jnext.sh` and `make test-coverage` (`tests/perf/coverage.pl`), both turned on in `make test-full` and the nightly (§9); T-lib-06 (§5.6).

**Optional**

45. (L) Per-build output directories so builds run in parallel (§3.2); brought forward if the §9 budgets cannot be met. As built (#168): `make <goals> RAGE1_OUT_DIR=<dir>` builds in a copy of the tree in `<dir>` (§3.2; `Makefile`, guard in `Makefile.common`, passed on by `Makefile.game`); default unchanged; no engine or tool change; T-make-03 (§5.3); the runners still build in the tree, one at a time.

---

## 13. Open questions

Answers from the owner, 2026-12-05 (task 9) unless noted.

| # | Question | Answer | Status |
|---|---|---|---|
| Q1 | Which JNEXT package/version does CI install and pin (Linux `.deb`/`.rpm`/flatpak exist)? | Answered by the phase 0 spike (task 3, §9): JNEXT 1.5.0, `jnext_1.5.0_ubuntu24.04_amd64.deb` from the GitHub release, pinned by version and SHA-256, installed with `apt-get` on the `ubuntu-24.04` runner host; from #316 until 2027-01-01 the suite pinned the installed 1.5.0, with which every tier passed as with 1.5.1; since then 1.5.52 (§9). | Settled |
| Q2 | Which SD-card image is the reference (it supplies the 48K/128K ROMs that the screen references depend on), and can CI provision exactly that image? | The image `jnext --sdcard-download-confirm` fetches, pinned by SHA-256 (`JNEXT_SD_SHA256`, §3.4), downloaded and cached in CI (§9); never committed. The spike (task 3) measured it: NextZXOS distribution 26.11a, `jnext-sdcard.img` with SHA-256 `5a787d8b…4c3c`, cached with `actions/cache` (§9). | Settled |
| Q3 | Are small **test-only engine hooks** acceptable later (e.g. a `RAGE1_TEST` flag adding a non-inlined end-of-iteration marker)? The plan assumes **no engine changes** and works through user hooks, `rt` and symbols. | No engine changes in the test epic: no test hooks, no fixes; tests only. A confirmed engine defect gets a GitHub issue (sub-issue of #123) and its test is XFAIL with that issue number (`D-nn` until it exists). | Settled |
| Q4 | JNEXT page size and bank mapping. | JNEXT pages are 8K; 128K bank *N* at 0xC000 is page 2N (0xC000–0xDFFF) and 2N+1 (0xE000–0xFFFF) (§3.6). | Settled |
| Q5 | Historical experiments in `tests/` (§11): move to `misc/experiments/`, or delete? | Move to `misc/experiments/` (task 10). | Settled |
| Q6 | Intended behaviour where the code is ambiguous rather than clearly wrong (items Q6a–Q6k). | Tests assert the decided behaviour. An undecided item is an investigation issue: its case is written but reports `CASE <id> SKIP #<issue>` until it is decided (§3.3); where only part of a case is undecided, that part is a case of its own, `<id>-<aspect>` (plan convention, §3.3), so the rest keeps running. | Per item |
| Q6a | Missing `ZX_TARGET` (B-03). | A build error with a clear message. `make build` stops with one; datagen rejects it too since #177 (D-36), checked by `B-03-zxtarget` and T-datagen-04. | Settled |
| Q6b | `game_time` across pauses (U-game_state-04). | Pause time is not counted: intended. The test asserts today's behaviour within a tolerance. | Settled |
| Q6c | `game_time` drift while beeper effects play (U-sound-03). | Intended. The test asserts today's behaviour within a tolerance. | Settled |
| Q6d | D-07: hero right/bottom limit one pixel short of `HERO_MOVE_XMAX/YMAX`. | The hero may touch the last pixel of the game area: it stops at datagen's `HERO_MOVE_XMAX/YMAX` (owner, 2026-12-07); the engine is fixed (#169) and `U-hero-03-rb` asserts it. | Settled (#169) |
| Q6e | D-09: tile checks use the hero cell from the previous iteration. | The checks must use the current cell (owner, 2026-12-07); the engine is fixed and U-hero-07 asserts it. | Settled: fixed by #170 |
| Q6f | D-03: `WARP_TO_SCREEN` from an EXIT_SCREEN rule redirects the warp in progress. | A feature (owner, 2026-12-07), no engine change: the EXIT_SCREEN rule's destination and hero position replace the warp in progress, documented in DATAGEN.md; `U-map-03-exit` asserts it (was `SKIP #171`). | Settled: feature, documented (#171) |
| Q6g | `ADD_TO_INVENTORY` does not set `F_GAME_GOT_ALL_ITEMS`. | Completing the inventory by any means sets the flag (owner, 2026-12-07). Fixed by #172: `ADD_TO_INVENTORY` calls `inventory_add_item()`, the grab path's helper, which sets the flag when the owned mask is complete; `U-flow-02-ADD_TO_INVENTORY-all` and `U-inventory-01-all` assert it. Removing an item does not clear the flag (undocumented; unchanged). | Settled, fixed by #172 |
| Q6h | Firing while moving diagonally shoots horizontally. | Intended (owner, 2026-12-07): a diagonal shot is the left or right shot of its horizontal part (`bullet_add()`: the right and left tests come after the up and down ones and overwrite them), documented in DATAGEN.md `BULLET`; no engine change. `U-bullet-04-diag` asserts it in all four diagonals (was `SKIP #173`). | Settled: intended, documented (#173) |
| Q6i | `DISABLE_ENEMY` does not change `enemies_alive`. | Owner (2026-12-07): `DISABLE_ENEMY` decrements `enemies_alive` and `ENABLE_ENEMY` adds the enemy back. Choices of the fix (#174), not the owner's: the count moves only when the enemy changes state (an enemy already enabled or disabled is not counted again); `DISABLE_ENEMY` on the last alive enemy sets `F_GAME_ALL_ENEMIES_KILLED`, as a kill does, and `ENABLE_ENEMY` resets it; a killed enemy is marked `F_ENEMY_KILLED` and stays dead through `ENABLE_ENEMY`; `ACTIVE=0` enemies are not alive at game start (`GAME_NUM_TOTAL_ENEMIES` counts the active ones). `U-flow-02-ENABLE_ENEMY-alive` and `U-flow-02-DISABLE_ENEMY-alive` PASS (was `SKIP #174`); U-collision-03 checks the killed enemy. | Settled: fixed by #174 |
| Q6j | `INC_LIVES` has no upper limit. | Lives saturate at a configurable maximum: hero `LIVES MAX_LIVES=<n>` (1-255, default 255; `NUM_LIVES` must not exceed it); `INC_LIVES` never takes them above it nor wraps them. `U-flow-02-INC_LIVES-max` (default) and `-maxcfg` (`MAX_LIVES=9`) assert it, T-datagen-15 the setting. | Settled: fixed by #175 |
| Q6k | On game start, GAME_LOOP rules run before the first screen's ENTER_SCREEN rules (U-flow-04). | The first screen's ENTER_SCREEN rules run before the first GAME_LOOP pass (owner, 2026-12-07), as after a screen switch. Fixed by #176: `check_flow_rules()` runs the game-start ENTER_SCREEN table before the GAME_LOOP table; `U-flow-04-order` PASS (was `SKIP #176`). | Settled: fixed by #176 |
| Q7 | Should the suite later extend to the multiplatform branch (`cpc_banked_bringup`, #120), or stay ZX-only? | ZX Spectrum only; the harness stays target-agnostic where that costs nothing (a CPC port may come later). | Settled |

---

## Appendix A. JNEXT facts the design relies on

JNEXT 1.5.1 (user guide sources under `jnext/src/doc/user-guide/`,
`jnext --help`); [V] = verified by running it headless during the analysis
and review of this plan.

- **Deterministic** [V]: identical runs give byte-identical screenshots,
  logs (every cycle number), WAV and audio CSV.
- **Timing**: frame options and `FRAME` count emulated frames since
  power-on. A `.tap` is auto-loaded; on the 128K RAGE1 `_main` was reached at
  frame 119 [V]. `CYCLE` is the 28 MHz master clock (÷8 = T-states); interpolated as
  `${CYCLE}` it is a signed 32-bit value that goes negative after about 77
  emulated seconds and wraps after about 153 — use differences only. The
  `[jds F:… C:…]` log prefix carries the full 64-bit cycle, equal to the
  audio CSV's `cycle` column.
- **Exit codes**: 0 pass; 3 `stop`, failed `assert`/`compare_scr`, or a
  declared verdict never reached; 1 script/load/capture error; N for
  `exit N`; 128+N on a signal. A failed `assert` in the same rule as `exit 0`
  gives 3 [V]. `on stop` does not run at the automatic exit, and an assert
  there after `exit 0` does not change the status [V].
- **Scripts**: events `execute`, `read`, `write`, `io_read`, `io_write`,
  `frame`, `interrupt`, `audio_write`, `ay_write`, `stop`; reads of
  registers, `mem[]`, `mem16[]`, `phys[]`, `stack[]`, `CYCLE`, `FRAME`;
  actions `assert`, `stop`, `exit`, `log` (with `${expr}` interpolation [V]),
  `dump_mem` (immediate, ≤ 4096 bytes), `screenshot`, `save_snapshot`,
  `compare_scr` (all three at the next frame edge), `press`/`release`,
  `joystick`, `enable`/`disable`, `snap`/`unsnap`; `set`, `out`, key and
  joystick input log `MUTATE` lines [V].
- **Pages** [V]: 8K pages; 128K bank N at 0xC000 → pages 2N/2N+1; ROM pages
  reuse 0–7.
- **Missing symbols** [V]: a `@sym` not in the loaded map is a load error;
  the whole script is rejected and JNEXT exits 1.
- **Units** [V]: `TFRAME` is in master cycles (8 per T-state); the
  `--audio-log` `tstate` column is in T-states. `MUTATE` lines carry no
  frame, PC or rule tag.
- **Symbols**: one `--map` (a second one replaces the first [V]); C names
  without underscore, asm-defined names with it [V]; `cvar()` needs a
  `-debug` map. A map named like the tape is auto-attached as a source map.
- **Input**: `--delayed-keypress-frames` or script `press`; Kempston via
  `joystick 1` on 48K/128K [V]; Sinclair by pressing keys 6–0; one-frame
  resolution.
- **Audio**: `--audio-log` CSV with header
  `frame,line,hc,tstate,cycle,pc,source,target,chip,reg,value,prev,flags,reason,port` [V].
- **Profiling/coverage**: `--profile --profile-output F` (key = 8K page and
  PC, with logical PC and T-states; ROM shares page numbers 0–7 with RAM);
  `--coverage` plus `--export-skoolkit DIR` (code/data/unused maps per page;
  coverage separates ROM from RAM) [V]. Both are written at exit even when the
  run fails [V].
- **Magic port**: `--magic-port 0xPORT --magic-port-mode line` writes guest
  output to raw stderr, not the log file; matching writes are swallowed (not
  passed to the ULA/beeper) and decoding uses all 16 bits [V].
- **Guard arming point** [V]: `on execute @interrupt_enable_periodic_isr_tasks
  once`; 16 code-section write guards, the IV guard and `execute 0x0000`
  gave no false positives over 30 000 frames on 128K; the `--guards u` set
  none over 200 000 frames on each of the four targets (task 5, §3.7).
  A `write A..B page P` filter fires only for that page [V].
- **ISR exit** [V]: `@service_interrupt + 10` is the `RETI`.
- **Locks** [V]: the SD-card lock lives in `JNEXT_CONFIG_DIR`; two runs with
  the same config dir and card fail, with different config dirs they work
  (undocumented).
- **Traps** handled by the runner: a missing SD image only logs a warning
  and exits 0 [V]; a magic breakpoint never fails a headless run [V] (not
  used); rules that only `assert`/`stop` and never fire pass (every test
  declares a verdict); memory guards must be armed after loading [V]; a
  `screenshot` requested from a frame rule at edge F is written after the
  rules of edge F+1, so an `exit` at F or F+1 loses it, with exit 1 ("never
  taken") [V]; only a `save_snapshot` requested from a frame rule is
  written before the next edge's rules, and a capture requested from an
  `execute` rule is lost by an `exit` at the next edge [V]: exit at least
  two edges after any capture request; `on frame when` rules chained through a variable cascade within one
  frame pass, in declaration order [V]; a non-zero
  `exit N` is kept even if a guard fails at the same event (the log
  fail-safes catch it).
- **Speed** [V]: about 800–1300 emulated frames per second headless.

## Appendix B. Feature coverage of the existing games

From running datagen on every game (`features.h`):

- 48K games (minimal, minimal_jsp, mapgen, sub_bufs_48) use only the bare
  minimum: no inventory, crumbs, tracker, charset, loading screen,
  harmful/animated btiles or damage mode.
- Every harmful/animated-btile game also uses crumbs, so the 2-bit tile-type
  map is never combined with them.
- JSP is only built for minimal and default.
- Flow: 6 of 28 CHECK types and 14 of 28 ACTION types are used by any game;
  `WHEN=EXIT_SCREEN` is never used.
- Never produced by any game: `CUSTOM_STATE_DATA`, `GFX_BACKEND_ALT`.
- Options never used: `HARMFUL` screen directive, enemy
  `CHANGE_SEQUENCE_VERT`/`INITIAL_SEQUENCE`/`ACTIVE=0`, crumb
  `REQUIRED_ITEMS`/`ACTION_FUNCTION`/`CODESET`, `GAME_FUNCTION TYPE=CUSTOM`,
  `LOADING_SCREEN PNG=`, `BINARY_DATA OFFSET/SIZE`, uncompressed or on 48K,
  SUB `RUN_ADDRESS`, `PNG_HMIRROR/VMIRROR/ROTATE`.
- No game is built without a DEBUG_AREA.

Start sequences:

- **minimal family** (minimal, minimal_jsp, mapgen, sub_bufs_*): the menu only
  selects the keyboard; gameplay starts without input. `sub_bufs_48` needs 1
  key during loading, `sub_bufs_128` needs 4.
- **default family** (blobs, crumbs, damage_mode, get_weapon, default,
  default_jsp, monochrome, vortex2): loading screen waits for any key (and
  release) → menu (`1` keyboard, `2` Kempston, `3` Sinclair, `4` redefine in
  default/default_jsp) → intro waits for a key without waiting for release
  first (holding `1` for more than about 0.6 s skips it) → gameplay on
  Screen02.

The tier U programs fill every gap listed here; coverage is guaranteed by
them and checked by T-cov-01, not by the games.

## Appendix C. Out of scope

Not tested by this plan (debug aids, reports or unused tools); each can be
added later with one fixture if it becomes part of the build:

- Report/debug tools used by make targets: `memmap.pl`, `r1size.sh`,
  `mem-compare.sh`, `disasm.sh`, `map.sh` (`make mem` is covered
  by B-20).
- Tools not used by the build: `dsopt.pl`, `dsinfo.sh`,
  `map2cdef.pl`, `xorenc.pl`/`xordec.pl`, `inverse.pl`, `vmirror.pl`,
  `pasmo-to-z88dk.pl`, `tileset-*.sh`, `tiledef-mirror.pl`,
  `tiledef-rotate.pl` (except what T-btile-02 checks: indented data lines, #290;
  type and metadata kept, #294),
  `r1datalink`.
- Make targets `run`, `run-fuse`, `runz`, `run-jnext`, `lis-link`, `mem-compare`,
  `mem-old`, `linecount`, `show` and the SP1/JSP memory comparison
  (interactive or reporting only); `section-check` is covered by B-16b.
- `debug_out` (DEBUG_AREA text output, a debugging aid).

## Appendix D. Test checklist

Every test in this plan, one per line, in plan order. Details are in the
sections named in each heading.

### Tier B — build tests (§4)

- [ ] B-01 All builds exit 0
- [ ] B-02 No unexpected compiler warnings
- [ ] B-03 Invalid configurations fail cleanly (`B-03-zxtarget`: missing `ZX_TARGET` in datagen, D-36 fixed, #177)
- [ ] B-04 128K dataset size limit (D-01 fixed, #219)
- [ ] B-05 Codeset, banked-code and bank binaries ≤ 16K
- [ ] B-06 Section addresses from the map files
- [ ] B-07 Main binary + BSS below the next fixed structure
- [ ] B-08 128K heap placement, no dataset overlap
- [ ] B-09 Interrupt config constraints
- [ ] B-10 Asm loader fits its slot
- [ ] B-11 TAP blocks match the loader sequence
- [ ] B-12 `dataset_info` offsets; ZX0 blobs decompress correctly
- [ ] B-13 Codeset bank numbers agree (D-29 fixed, #244)
- [ ] B-14a Byte-reproducible builds (D-02 fixed, #217)
- [ ] B-14b Reproducible with `PERL_HASH_SEED=0`
- [ ] B-14c Reproducible with no `PERL_HASH_SEED`
- [ ] B-15 `build-mapgen` leaves `games/mapgen` unchanged
- [ ] B-16a No `lowmemsym.pl` warnings
- [ ] B-16b No `check_mmap_sections.sh` findings (D-22 fixed, #237)
- [ ] B-17 Banked-code definitions check passes
- [ ] B-18 External game build via `Makefile.game` (RAGE1 as the game's submodule)
- [ ] B-18b `new-game`: two-line `Makefile`, RAGE1 as the submodule `rage1`, with JSP
- [ ] B-18c `new-game`: `rage1` a plain clone when the game is not a git repository
- [ ] B-18d `Makefile.game`: every RAGE1 target it runs exists
- [ ] B-18e `Makefile.game`: `RAGE1DIR=../rage1` sibling layout
- [ ] B-18f `Makefile.game`: z88dk version check warns, never fails
- [ ] B-19 Size baselines (optional, warning only)
- [ ] B-20 `make mem` runs; dataset buffer at 0x5B00 (was XFAIL D-28, fixed in #243)
- [ ] B-21 Forced `build48`/`build128` outcomes
- [ ] B-22 128K test code ends below 0xC000
- [ ] B-23 CPC link map against the cpc-flat memory map (#348; F2 since #367, F3 since #382), and cpc6128 against map S (#426)
- [ ] B-24 No compiled C function uses IX or IY before it sets it (#483)

### Tier T — tool tests (§5)

#### datagen.pl

- [ ] T-datagen-01 Golden output per directive family
- [ ] T-datagen-02 Feature derivation
- [ ] T-datagen-03 Flow check/action names; unknown name rejected (D-13, fixed by #228)
- [ ] T-datagen-04 Negative tests, one per error class
- [ ] T-datagen-05 Parser edge cases
- [ ] T-datagen-06 `PATCH_SCREEN`
- [ ] T-datagen-07 Computed values
- [ ] T-datagen-08 Dataset limit equals B-04's (D-01 fixed, #219)
- [ ] T-datagen-09 `CUSTOM_CHARSET` range not starting at 32 (D-25, fixed by #240)
- [ ] T-datagen-10 Stable `-c` state dump
- [ ] T-datagen-11 `SOUND` defines; crumb action with `CODESET=0` (D-33 fixed, #248)
- [ ] T-datagen-12 48K compressed SUB rejected (D-17 fixed, #232)
- [ ] T-datagen-13 Home btile on a numbered-dataset screen (D-57, #203)
- [ ] T-datagen-14 Hotzone state slots; `ACTIVE` and `CAN_CHANGE_STATE` go together (D-63, #204)
- [ ] T-datagen-15 Hero `LIVES MAX_LIVES`: define and validation (#175)
- [ ] T-datagen-16 Btile state slots; `ACTIVE` and `CAN_CHANGE_STATE` go together (#260)
- [ ] T-datagen-17 128K screen without a numeric `DATASET` rejected (D-127, #278)
- [ ] T-datagen-18 JSP game needing more than 255 sprites rejected; 17 accepted (D-133, #303, #313)
- [ ] T-datagen-19 `PLATFORM` and `GFX_BACKEND`, same output as their aliases (#330)
- [ ] T-datagen-20 `PATCH_GAME_CONFIG`, `PATCH_HERO`, `PATCH_BTILE`, `PATCH_SPRITE` (#330; patched `SEQUENCE` TODO #337)
- [ ] T-datagen-21 CPC datagen paths: `CPC_MODE`, platform, input and audio features (#342, #346, #348)
- [ ] T-datagen-22 `CPC_SCREEN_POSITION` (#347)
- [ ] T-datagen-23 PNG assets on a CPC 1_MONO game (#348)
- [ ] T-datagen-25 `*_AREA` fit on the ZX and CPC screens (#372, #376)
- [ ] T-datagen-26 sprite pixel in both PIXELS and MASK on the CPC (#373)
- [ ] T-datagen-27 SOUND events on the CPC, CPC_SOUND_MAP (#358)
- [ ] T-datagen-28 The codeset banks of a CPC 6128 game (#378)
- [ ] T-datagen-29 `CPC_MODE 0`: 16-colour palette, 4 bpp cells, CPC art only, 20x25 geometry (#431)
- [ ] T-datagen-30 `CPC_ROM_FONT` (#518)
- [ ] T-datagen-31 The block of BTile cells shared by the datasets of a CPC 6128 game (#516)
- [ ] T-datagen-32 `CPC_FAST_SPRITES` (#521)
- [ ] T-datagen-33 `ENEMY_FRAME_ON_MOVE` (#524)
- [ ] T-datagen-34 `CPC_SPRITE_SECOND_PEN`
- [ ] T-datagen-35 The cell maps, on every platform (#530)
- [ ] T-datagen-36 The packing of the cells of the cell maps: Jigsaw, Greedy and Chain (#530)
- [ ] T-datagen-37 The settings of the colour themes: `COLOR RUNTIME_MONO` and `USER_CELLS_LOADED`
- [ ] T-datagen-38 `BIN_TARGET` (#532)
- [ ] T-datagen-39 The arguments of the directives (#535)

#### lib/RAGE modules

- [ ] T-btile-01 Btile dedupe correctness
- [ ] T-btile-02 Tiledef parsing; rotate/mirror identities
- [ ] T-btile-03 Btile arena dedupe on the backend's cell size (#351)
- [ ] T-btile-04 The BTILEs share their pointers to cells
- [ ] T-cpcgfx-01 CPC packer byte for byte against JSP `gfxgen.pl` (#350)
- [ ] T-png-01 PNG attribute extraction and transforms
- [ ] T-file-01 `file_to_compressed_bytes` (D-14 fixed, #229)
- [ ] T-config-01 Config and features parsing
- [ ] T-config-02 Codeset banks from one config list (D-29 fixed, #244)
- [ ] T-config-03 A game's own `rage1-config.yml` (#512)
- [ ] T-arkos-01 Arkos2 helper (SKIP without Arkos Tracker)
- [ ] T-aytrace-01 AY register-write decoder, ay-music-check (#359)
- [ ] T-aytrace-02 CPC AY effects under z88dk-ticks (#358)
- [ ] T-aytrace-03 CPC main-context PSG writes with interrupts disabled (#358)
- [ ] T-vortex2-01 Vortex2 on the CPC at the ZX pitch: tones, noise, envelope (#385, #513)

#### banktool, loadertool, banked function generator

- [ ] T-banktool-01 Bank layout of synthetic datasets/codesets
- [ ] T-banktool-02 Deterministic `bank_bins.cfg`; dataset gaps
- [ ] T-banktool-03 16-dataset run completes in time (D-15 fixed, #230)
- [ ] T-banktool-04 The cell maps in what is left of the banks (#530)
- [ ] T-loader-01 Asm loader order, sizes, code paths
- [ ] T-loader-02 SUB overlap checks (D-16 fixed, #231)
- [ ] T-loader-03 Asm loader fits below main (D-124 fixed, #273; D-125, #281)
- [ ] T-loader-04 cpc-flat BASIC loader and SUB checks (#364)
- [ ] T-loader-05 cpc-banked boot stage SUB code and checks (#422)
- [ ] T-loader-06 The block of shared BTile cells in the build of a ZX 128 game
- [ ] T-loader-07 Memory plan of the loader of the +3DOS disc
- [ ] T-plus3disc-01 The +3DOS disc and its image
- [ ] T-loader-08 The `.nex` of a game (#532)
- [ ] T-loader-09 The disc by tracks for the +3 (#532)
- [ ] T-make-01 SUB compression packaging (D-90 fixed, #212)
- [ ] T-make-02 `section-check` and `lowmemcheck` fail the build on a finding (D-22 fixed, #237)
- [ ] T-make-03 Per-build output directories, `RAGE1_OUT_DIR` (#168)
- [ ] T-make-04 A JSP build checks that external/jsp is at the recorded gitlink (#308); make clean removes the JSP objects (#311)
- [ ] T-make-05 A ZX build fails when the main binary reaches the IV table, the stack or the sprite data (#386)
- [ ] T-make-06 The cpc-flat code origin is refused below 0x0100, low_stack_top (#393, #461)
- [ ] T-make-07 `Makefile.game` copies back the outputs of the build (#390, #532)
- [ ] T-make-08 A CODESET or the banked code cannot use JSP
- [ ] T-make-09 JSP's variables at the end of the ZX 128K program
- [ ] T-make-10 A program has only the optional engine functions it calls (#527)
- [ ] T-make-11 The run goals load the file of the last build (#532)
- [ ] T-make-12 A build takes the settings from all the .gdata files (#537)
- [ ] T-make-13 `make` with no goal, `make help`, the order of the .gdata files, `make debug` (#541)
- [ ] T-r1sym-01 The symbols of a debug script (#541)
- [ ] T-mem-01 `make mem` on the CPC 6128: the rule picks `mem-summary-cpc6128.sh`, its report on both stack layouts (#424)
- [ ] T-mem-02 Only SP1 games have a heap on the ZX
- [ ] T-bfgen-01 Banked function table generation (D-35 fixed, #250)

#### mapgen, btilegen, png2scr, tapdump

- [ ] T-mapgen-01 Golden on `games/mapgen`
- [ ] T-mapgen-02 Options and errors
- [ ] T-mapgen-03 Screens larger than the ZX's (#546)
- [ ] T-mapgen-04 Maps in the colours of the CPC (#551)
- [ ] T-itemgen-01 Patches of the items, and errors (#540)
- [ ] T-btilegen-01 Golden on `test-tiles.png`
- [ ] T-png2scr-01 6912-byte SCR layout
- [ ] T-png2cpcscr-01 CPC mode 1 loading screen layout and inks (#381)
- [ ] T-tileset-01 The mirrored and rotated tilesets keep the transparency and match their `.tiledef` (#548, #549)
- [ ] T-tapdump-01 Fixture TAP parsing
- [ ] T-dsk-01 Order of the sectors of a CPC disc, and no empty entries in its directory
- [ ] T-cpcsync-01 Tier C's `SYNC` on a snapshot inside the interrupt routine (#526)

#### Coverage and harness self-tests

- [ ] T-cov-01 Every feature and keyword owned by a test
- [ ] T-lib-01 Result accounting verdicts
- [ ] T-lib-02 `scrcmp.pl` masking and pairing
- [ ] T-lib-03 `jdspp.pl` symbol, page and range resolution
- [ ] T-lib-04 `audiocmp.pl`
- [ ] T-lib-05 `buildcheck.pl` checks fail on doctored builds
- [ ] T-lib-06 P-03/P-04 report scripts on synthetic inputs
- [ ] T-bincmp-01 binary-compare reference-build cache, `BC_REF_CACHE` (#384)
- [ ] T-bincmp-02 binary-compare compares the CPC outputs (#410, #428)
- [ ] T-ci-01 The nightly tier C shards run every scenario once (#445)

### Tier U — subsystem test programs (§6)

#### collision

- [ ] U-collision-01 `collision_check` truth table at the tolerance boundary
- [ ] U-collision-02 Hero–enemy hit handled once
- [ ] U-collision-03 Bullet over two enemies kills one (D-04)
- [ ] U-collision-04 Inactive enemies never collide
- [ ] U-collision-05 Coordinate and hotzone helpers (`-cell32` D-12, fixed by #227)

#### hero

- [ ] U-hero-01 Step per direction, integer and fixed point
- [ ] U-hero-02 Diagonal steps and speed
- [ ] U-hero-03 Game-area clamping (D-07, fixed by #169); `-wrap` (D-110, fixed by #267)
- [ ] U-hero-04 Obstacles block movement; `-wrap` (D-123, fixed by #292)
- [ ] U-hero-05 Animation frames and sequences
- [ ] U-hero-06 Warp before first move draws a frame (D-08)
- [ ] U-hero-07 Tile checks at the current cell (D-09, fixed by #170)
- [ ] U-hero-08 Per-screen start position
- [ ] U-hero-09 Tile checks cover the right and bottom partial overlap (D-109, fixed by #264)

#### damage

- [ ] U-damage-01 `simple`: lose a life, reset, game over
- [ ] U-damage-02 `simple`: harmful cells never wrap lives (D-05)
- [ ] U-damage-03 `advanced`: health, hit event, immunity
- [ ] U-damage-04 `advanced`: harmful tiles respect immunity (D-06)
- [ ] U-damage-05 Health arithmetic at the boundaries
- [ ] U-damage-06 `simple`, `advanced`: tile hit + enemy hit in one tick never wrap lives (D-103)
- [ ] U-damage-07 `simple`, `advanced`: GAME_END + last-life hit in one tick end through GAME_END, both orders (D-107)
- [ ] U-damage-08 `simple`: lives display draws only the btiles that start in the area (#266)

#### enemy

- [ ] U-enemy-01 LINEAR movement sequence and delays
- [ ] U-enemy-02 BOUNCE at obstacles
- [ ] U-enemy-03 Sequence changes and delays (D-10, fixed #225; D-104, fixed #261)
- [ ] U-enemy-04 Inactive enemies; enabling later
- [ ] U-enemy-05 Enemy reset after hero death; colour
- [ ] U-enemy-06 More than 16 sprites on one screen drawn (#313)
- [ ] U-enemy-07 `ENEMY_FRAME_ON_MOVE`: the frame of the last move on the screen (#524)

#### bullet

- [ ] U-bullet-01 Fire in each direction; border and obstacles
- [ ] U-bullet-02 Max bullets, reload, autofire
- [ ] U-bullet-03 `right31`: bullets reach the border (D-12, fixed by #227); `-edge` (D-105, fixed by #254); `-topbot` (D-108, fixed by #263); `-start` (D-110, fixed by #267)
- [ ] U-bullet-04 Per-direction sprites; diagonal fire shoots horizontally (`-diag`, intended, #173)
- [ ] U-bullet-05 Weapon item required
- [ ] U-bullet-06 Bullet kills enemy; counters, events, flag
- [ ] U-bullet-07 `COLOR` of the hero and of the bullets on the screen (#510); `INK_BLACK` (#511)
- [ ] U-bullet-08 A bullet removed with its redraw flag set is not drawn again (#528)

#### map

- [ ] U-map-01 Hotzone warp destinations and positions
- [ ] U-map-02 Rule order on screen change
- [ ] U-map-03 `lost_warp`: warp from event/enter rules (D-03; EXIT_SCREEN redirect `-exit`, a feature, #171)
- [ ] U-map-04 1000 screen switches without heap leaks
- [ ] U-map-05 Screen drawing contents
- [ ] U-map-06 Pixel hotzones; enable/disable
- [ ] U-map-07 Per-screen state persists
- [ ] U-map-08 Initial screen; home btiles on 128K

#### btile

- [ ] U-btile-01 Tile-type map get/set, all cells
- [ ] U-btile-02 Draw clipping; removal restores background
- [ ] U-btile-03 Animated btiles (`-seq` D-59 fixed in #201, `-first` D-60 fixed in #202)
- [ ] U-btile-04 Enable/disable stateful btiles
- [ ] U-btile-05 HARMFUL btiles, both map variants
- [ ] U-btile-06 `nostate`: no out-of-bounds write (D-11, fixed by #226)

#### inventory

- [ ] U-inventory-01 Item grab: mask, display, event, all-items flag
- [ ] U-inventory-02 16 items
- [ ] U-inventory-03 Crumb grab
- [ ] U-inventory-04 Crumb required items

#### flow

- [ ] U-flow-01 Every check, boundary values (one case per check)
- [ ] U-flow-02 Every action's effect
- [ ] U-flow-03 Dispatch through the real tables
- [ ] U-flow-04 ENTER/EXIT_SCREEN and GAME_LOOP timing (`-order` fixed by #176)
- [ ] U-flow-05 Event rules fire once per event
- [ ] U-flow-06 Loop flags and events within a table
- [ ] U-flow-07 AND short-circuit; action and rule order

#### game_state

- [ ] U-game_state-01 Initial state after reset
- [ ] U-game_state-02 Two full game cycles
- [ ] U-game_state-03 `stale_map`: no stale tile map in game 2 (D-30)
- [ ] U-game_state-04 Pause and resume
- [ ] U-game_state-05 User hooks; custom state data
- [ ] U-game_state-06 Timers (D-18)
- [ ] U-game_state-07 Interrupt nesting level 0
- [ ] U-game_state-08 No sprite moved after it was deleted (D-37)
- [ ] U-game_state-09 The second game starts with every life (#545)

#### controller

- [ ] U-controller-01 Default keyboard keys
- [ ] U-controller-02 Kempston
- [ ] U-controller-03 Sinclair 1
- [ ] U-controller-04 Redefined keys
- [ ] U-controller-05 Undefined controller gives no input

#### sound

- [ ] U-sound-01 `PLAY_SOUND` reaches the beeper player
- [ ] U-sound-02 Code and rule play the bound effect
- [ ] U-sound-03 `game_time` drift during beeper effects
- [ ] U-sound-04 `arkos2`: songs, FX, AY writes
- [ ] U-sound-05 `vortex2`: same
- [ ] U-sound-06 ISR under one frame with a tracker
- [ ] U-sound-07 Beeper edge sequence
- [ ] U-sound-08 Packed song unpacked again (#517)
- [ ] U-sound-09 New game with a packed song playing (#517)

#### banking (128K)

- [ ] U-banking-01 `memory_switch_bank`
- [ ] U-banking-02 Every dataset activates correctly
- [ ] U-banking-03 `maxds`: max dataset spares the heap (D-01 fixed, #219)
- [ ] U-banking-04 Codeset calls; game functions in codesets
- [ ] U-banking-05 Every banked trampoline
- [ ] U-banking-06 No corruption under interrupts
- [ ] U-banking-07 Crumb action in codeset 0 (D-33 fixed, #248)

#### loading

- [ ] U-loading-01 SUBs run; compressed SUB (128K only, D-17 fixed, #232)
- [ ] U-loading-02 SUB at 0x5B00 on 128K
- [ ] U-loading-03 Loading screen; wait for key
- [ ] U-loading-04 `BINARY_DATA` contents
- [ ] U-loading-05 Codeset assets structure on 48K and 128K (D-119 fixed, #289)

#### gfx

- [ ] U-gfx-01 SP1/JSP event parity (D-19)
- [ ] U-gfx-02 Clipped sprites, the same on SP1 and JSP
- [ ] U-gfx-03 Custom charset
- [ ] U-gfx-04 Monochrome mode
- [ ] U-gfx-05 Sprite-free scene identical on SP1/JSP
- [ ] U-gfx-06 `charset255`: no hang (D-20)
- [ ] U-gfx-07 Size queries: each backend's documented value (#304)
- [ ] U-gfx-08 Position queries after a move (#304)
- [ ] U-gfx-09 Move by cell; off the screen with a NULL frame (#304)
- [ ] U-gfx-10 Print control codes 13, 16, 19, 22 (#304)

#### themes

- [ ] U-themes-01 All in its own attributes at the start
- [ ] U-themes-02 All in one attribute
- [ ] U-themes-03 Its own attributes again
- [ ] U-themes-04 A second game keeps the one attribute
- [ ] U-themes-05 An animated BTILE in one attribute
- [ ] U-themes-06 `USER_CELLS_LOADED` on the first draw, with a cell left out
- [ ] U-themes-07 The cells are fresh in each draw
- [ ] U-themes-08 A screen with 256 cells

### Tier U on the CPC (§6a)

- [ ] UC-gfx-00 / UC-core-00 / UC-tracker-00 The program runs to `rt_done()` under z88dk-ticks
- [ ] UC-gfx-01 Cell mapping, with and without `CPC_SCREEN_POSITION`
- [ ] UC-gfx-02 Pixel mapping: sub-byte shifts, pixel lines, clipping
- [ ] UC-gfx-03 Font copy and mode 1 expansion; text output and control codes
- [ ] UC-gfx-04 Screen hash of the first screen, mono (with and without `CPC_PALETTE` and `CPC_FAST_SPRITES`) and mode 1
- [ ] UC-gfx-05 Sprites in the pen of their colour, mono with `CPC_PALETTE` (#514)
- [ ] UC-gfx-06 Sprites with a second pen, mono with `CPC_SPRITE_SECOND_PEN`
- [ ] UC-core-01 50 Hz timer rollovers
- [ ] UC-core-02 CPC IM 1 handler: divide by six, busy guard
- [ ] UC-core-03 Collision truth table at 16-bit x
- [ ] UC-core-04 Coordinate helpers and hotzones at 16-bit x
- [ ] UC-core-05 Flow action `CPC_SET_INK` through a rule (#438)
- [ ] UC-core-06 An enemy without a position yet does not hit the hero (#519)
- [ ] UC-core-07 An enemy left over the hero's start does not hit him (#545)
- [ ] UC-tracker-01 Music tick under interrupts: the song is not overwritten (#421)
- [ ] UC-tracker-02 Music tick keeps the caller's interrupt state (#421)

### Tier I — integration tests (§7)

- [ ] I-&lt;game&gt;-boot Every game boots to gameplay
- [ ] I-&lt;game&gt;-menu Menu screens and controller options
- [ ] I-minimal-release Release build boots to gameplay
- [ ] I-default-win Play-through to game end
- [ ] I-default-lose Game over and restart
- [ ] I-default_jsp-win Play-through to game end on JSP
- [ ] I-default_jsp-lose Game over and restart on JSP
- [ ] I-get_weapon-knife Shooting needs the Knife
- [ ] I-damage_mode-health Health, immunity, death
- [ ] I-crumbs-all All crumbs collected
- [ ] I-mapgen-warps Every auto-hotzone warp
- [ ] I-default-audio Menu song AY writes
- [ ] I-vortex2-audio Menu song AY writes
- [ ] I-default-trace SP1 event trace
- [ ] I-default_jsp-trace JSP event trace (parity)
- [ ] I-default_jsp-tileblock Three screens with the block of shared BTile cells, JSP
- [ ] I-default-tileblock Three screens with the block of shared BTile cells, SP1
- [ ] I-default-cellmaps, I-default_jsp-cellmaps Three screens with cell maps on the ZX 128, SP1 and JSP (#530)
- [ ] I-default-manycells, I-default_jsp-manycells Cell maps in two pieces, numbers over 255 (#530)
- [ ] I-default-chain, I-default_jsp-chain The same, packed with the Chain (#530)
- [ ] I-mapgen-cellmaps, I-tutorial-cellmaps, I-monochrome-cellmaps Every screen with cell maps: ZX 48 with SP1 and JSP, `MODE=MONO` (#530)
- [ ] I-minimal_jsp-cellmaps Cell maps on the ZX 48 with more than 255 cells (#530)
- [ ] I-monochrome-screens Every screen matches its reference
- [ ] I-blobs-bindata Compressed codeset binary data

### Tier C — CPC games in Caprice32 (§7a)

- [ ] C-minimal_jsp-cpc464-boot `minimal_jsp` on the CPC 464 boots to gameplay; screen state (#348)
- [ ] C-minimal_jsp-cpc464-walk `minimal_jsp` (1_MONO) on the CPC 464: the hero walks right; screen state (#434)
- [ ] C-minimal_jsp-cpc6128-boot `minimal_jsp` (1_MONO) on the CPC 6128 (map S) boots to gameplay; screen state (#434)
- [ ] C-minimal_jsp-cpc6128-walk the same on the CPC 6128: the hero walks right; screen state (#434)
- [ ] C-minimal_jsp_cpc_mode1-cpc464-boot `minimal_jsp` in 4 colours (mode 1) on the CPC 464 boots to gameplay; screen state (#355)
- [ ] C-minimal_jsp_cpc_mode1-cpc464-walk `minimal_jsp` in 4 colours on the CPC 464: the hero walks right; screen state (#434)
- [ ] C-minimal_jsp_cpc_mode1-cpc6128-boot `minimal_jsp` in 4 colours on the CPC 6128 (map S) boots to gameplay; screen state (#434)
- [ ] C-minimal_jsp_cpc_mode1-cpc6128-walk the same on the CPC 6128: the hero walks right; screen state (#434)
- [ ] C-minimal_jsp_cpc_mode2-cpc464-boot `minimal_jsp` in mode 2 (80x25, 2 colours) on the CPC 464 boots to gameplay; screen state (#430)
- [ ] C-minimal_jsp_cpc_mode2-cpc6128-boot `minimal_jsp` in mode 2 on the CPC 6128 (map S) boots to gameplay; screen state (#430)
- [ ] C-minimal_jsp_cpc_mode2-cpc464-walk `minimal_jsp` in mode 2 on the CPC 464: the hero walks past the cell a low obstacle aliased with an 8-bit tile type map index; screen state (#430)
- [ ] C-minimal_jsp_cpc_mode2-cpc6128-walk the same on the CPC 6128 (bank 4 code); screen state (#430)
- [ ] C-minimal_jsp_cpc_mode0-cpc464-boot `minimal_jsp` in mode 0 (20x25, 16 colours, its own map) on the CPC 464 boots to gameplay; screen state (#431)
- [ ] C-minimal_jsp_cpc_mode0-cpc6128-boot `minimal_jsp` in mode 0 on the CPC 6128 (map S) boots to gameplay; screen state (#431)
- [ ] C-minimal_jsp_cpc_mode0-cpc464-walk `minimal_jsp` in mode 0 on the CPC 464: the hero walks right and stops at an obstacle; screen state (#431)
- [ ] C-minimal_jsp_cpc_mode0-cpc6128-walk the same on the CPC 6128 (bank 4 code); screen state (#431)
- [ ] C-minimal_jsp_cpc_mode0-cpc6128-cellmaps cell maps with more than 255 cells, in two banks; screen state (#530)
- [ ] C-minimal_jsp_cpc_mode1-cpc6128-chain cell maps packed with the Chain, in two banks; screen state (#530)
- [ ] C-minimal_jsp_cpc_mode0-cpc464-cellmaps cell maps with more than 255 cells on the CPC 464; screen state (#530)
- [ ] C-minimal_jsp_cpc_mode0_imask-cpc464-boot `minimal_jsp_cpc_mode0` in mode 0 imask (graph-only sprites, pen 0 transparent) on the CPC 464 boots to gameplay, the hero over pens; screen state (#432)
- [ ] C-minimal_jsp_cpc_mode0_imask-cpc6128-boot the same on the CPC 6128 (map S); screen state (#432)
- [ ] C-minimal_jsp_cpc_mode0_imask-cpc464-walk mode 0 imask on the CPC 464: the hero walks right off the pens and stops at an obstacle; screen state (#432)
- [ ] C-minimal_jsp_cpc_mode0_imask-cpc6128-walk the same on the CPC 6128; screen state (#432)
- [ ] C-minimal-cpc464-boot `minimal` on the CPC 464 (its `cpc464/` overlay) boots to gameplay; screen state (#364)
- [ ] C-mapgen-cpc464-boot `mapgen` on the CPC 464 (its `cpc464/` overlay) boots to gameplay; screen state (#364)
- [ ] C-mapgen-cpc464-cellmaps `mapgen` on the CPC 464 with cell maps; screen state (#530)
- [ ] C-sub_bufs_cpc-cpc464-sub `sub_bufs_cpc` on the CPC 464: its SUB runs from the BASIC loader and waits for a key; screen state (#364, #396)
- [ ] C-sub_bufs_cpc-cpc464-boot `sub_bufs_cpc` on the CPC 464, a key typed: boots to gameplay after its SUB; screen state (#364, #396)
- [ ] C-minimal_audio_cpc-cpc464-boot `minimal_audio_cpc` boots, a key typed: gameplay; screen state (#366, #502)
- [ ] C-minimal_audio_cpc-cpc464-later `minimal_audio_cpc` 500 frames later: its enemy has moved (#366, #502)
- [ ] C-minimal_audio_cpc-cpc464-pause `minimal_audio_cpc`, y typed: the pause key stops the game loop; screen state (#395)
- [ ] C-minimal_audio_cpc-cpc464-resume `minimal_audio_cpc`, y typed twice: the game goes on after a pause; screen state (#520)
- [ ] C-cpc-banked-test-cpc6128-boot the banked test game on the CPC 6128 (map S): boot with bank files, the engine's menu drawn by JSP at 0x4000; screen state (#408, #378, #412)
- [ ] C-cpc-banked-test-cpc6128-move the banked test game: the hero moves with the keyboard; screen state (#412)
- [ ] C-cpc-banked-test-cpc6128-screen2 the banked test game: exit hotzone to Screen02, dataset 1 from its bank; screen state (#412)
- [ ] C-cpc-banked-test-cpc6128-start the banked test game: game loop on Screen01, banks and codeset checks (CS, NEST, ISR); screen state (#412, #418)
- [ ] C-minimal_jsp-cpc464-f1 `minimal_jsp` with memory map F1 (code from `0x1200`, not the default) loads and boots to gameplay on the CPC 464; screen state (#367)
- [ ] C-minimal_jsp-cpc464-boottape `minimal_jsp` loads from tape on a CPC 464 without a disc drive and boots to gameplay; screen state (#380)
- [ ] C-sub_bufs_cpc-cpc6128-boottape `sub_bufs_cpc` on the CPC 6128 from tape, three keys typed: boots to gameplay after its SUBs; screen state (#380)
- [ ] C-sub_bufs_cpc-cpc464-boottape `sub_bufs_cpc` on a CPC 464 from tape, a key typed: MAIN loads after the SUB and boots to gameplay; screen state (#435)
- [ ] C-loadscreen_cpc-cpc464-screen the CPC loading screen shows while the program loads from disc, CPC 464; screen state (#381)
- [ ] C-loadscreen_cpc-cpc464-boot the loading screen game boots to gameplay, CPC 464; screen state (#381)
- [ ] C-loadscreen_cpc-cpc464-tapeboot the loading screen game boots from tape, CPC 464; screen state (#381)
- [ ] C-loadscreen_cpc-cpc6128-screen the loading screen shows while the boot stage and bank files load from disc, CPC 6128; screen state (#381)
- [ ] C-loadscreen_cpc-cpc6128-boot the loading screen game boots to gameplay, CPC 6128; screen state (#381)
- [ ] C-loadscreen_cpc-cpc6128-tapeboot the loading screen game boots from tape, CPC 6128; screen state (#381)
- [ ] C-loadscreen_wait_cpc-cpc464-held with `WAIT_ANY_KEY`, the loading screen stays after loading until a key, CPC 464; screen state (#436)
- [ ] C-loadscreen_wait_cpc-cpc464-key with `WAIT_ANY_KEY`, a key starts the game, CPC 464; screen state (#436)
- [ ] C-loadscreen_wait_cpc-cpc6128-held with `WAIT_ANY_KEY`, the loading screen stays after the bank files until a key, CPC 6128; screen state (#436)
- [ ] C-loadscreen_wait_cpc-cpc6128-key with `WAIT_ANY_KEY`, a key starts the game, CPC 6128; screen state (#436)
- [ ] C-palette_cpc-cpc464-boot CPC_SET_INK flow rules change two inks and the border, CPC 464; screen state (#433)
- [ ] C-palette_cpc-cpc464-reset the next game starts in the start inks and border, CPC 464; screen state (#433)
- [ ] C-palette_cpc-cpc6128-boot CPC_SET_INK flow rules change two inks and the border, CPC 6128; screen state (#433)
- [ ] C-palette_cpc-cpc6128-reset the next game starts in the start inks and border, CPC 6128; screen state (#433)
- [ ] C-palette_mono_cpc-cpc464-boot 1_MONO sprites in the pens of their COLOR, CPC 464; screen state (#514)
- [ ] C-palette_mono_cpc-cpc464-reset the inks of CPC_PALETTE are back in the next game, CPC 464; screen state (#514)
- [ ] C-palette_mono_cpc-cpc6128-boot 1_MONO sprites in the pens of their COLOR, CPC 6128; screen state (#514)
- [ ] C-palette_mono_cpc-cpc6128-reset the inks of CPC_PALETTE are back in the next game, CPC 6128; screen state (#514)
- [ ] C-default_jsp-cpc464-menu `default_jsp`, the 48K-style variant on the CPC 464, boots to its menu; screen state (#365)
- [ ] C-default_jsp-cpc464-intro `default_jsp` on the CPC 464, keys typed: menu, then the intro's last text box at frame 500; screen state (#400)
- [ ] C-default_jsp-cpc464-start `default_jsp` on the CPC 464, keys typed: menu, intro, first game screen; screen state (#365)
- [ ] C-default_jsp-cpc464-stairs `default_jsp` on the CPC 464, keys typed: the hero walks to the stairs and changes screen; screen state (#365)
- [ ] C-default_jsp-cpc464-cellmaps `default_jsp` on the CPC 464 with cell maps; screen state (#530)
- [ ] C-default_jsp-cpc6128-menu `default_jsp` on the CPC 6128 (map S, banked code and music in bank 4) boots to its menu; screen state (#413)
- [ ] C-default_jsp-cpc6128-intro `default_jsp` on the CPC 6128, keys typed: menu, then the intro's last text box; screen state (#413)
- [ ] C-default_jsp-cpc6128-start `default_jsp` on the CPC 6128, keys typed: menu, intro, first game screen; screen state (#413)
- [ ] C-default_jsp-cpc6128-stairs `default_jsp` on the CPC 6128, keys typed: the hero walks to the stairs and changes screen; screen state (#413)
- [ ] C-default_jsp-cpc6128-tileblock `default_jsp` with the BTile cells of its datasets in the shared block; screen state (#516)
- [ ] C-default_jsp-cpc6128-cellmaps `default_jsp` with cell maps; screen state (#530)
- [ ] C-blobs-cpc6128-boot `blobs` on the CPC 6128 (its `cpc6128/` overlay, map S), keys typed: boots to gameplay; screen state (#414); the menu's SOUND effect played from bank 4, PSG registers (#429)
- [ ] C-crumbs-cpc6128-boot `crumbs` on the CPC 6128 (its `cpc6128/` overlay, map S), keys typed: boots to gameplay; screen state (#414)
- [ ] C-damage_mode-cpc6128-boot `damage_mode` on the CPC 6128 (its `cpc6128/` overlay, map S), keys typed: boots to gameplay; screen state (#414)
- [ ] C-default-cpc6128-boot `default` on the CPC 6128 (its `cpc6128/` overlay, map S), keys typed: boots to gameplay; screen state (#414)
- [ ] C-get_weapon-cpc6128-boot `get_weapon` on the CPC 6128 (its `cpc6128/` overlay, map S), keys typed: boots to gameplay; screen state (#414)
- [ ] C-monochrome-cpc6128-boot `monochrome` on the CPC 6128 (its `cpc6128/` overlay, map S), keys typed: boots to gameplay; screen state (#414)
- [ ] C-vortex2-cpc6128-boot `vortex2` on the CPC 6128 (its `cpc6128/` overlay, map S) (Vortex2 music in bank 4), keys typed: boots to gameplay; screen state (#414); the PSG registers change in the game (#427)
- [ ] C-vortex2-cpc6128-bank4 `vortex2` with its datasets in bank 4, with the music; screen state, PSG registers (#542)
- [ ] C-colour_themes-cpc6128-dark `colour_themes` on the CPC 6128, a theme with cells changed and a picture left out; screen state
- [ ] C-colour_themes-cpc6128-again a second game in another theme; screen state
- [ ] C-sub_bufs_128-cpc6128-sub `sub_bufs_128` on the CPC 6128: the boot stage runs its first SUB (swapped) with the firmware off; it waits for a key; screen state (#419, #422)
- [ ] C-sub_bufs_128-cpc6128-sub2 `sub_bufs_128` on the CPC 6128, a key typed: its second SUB (compressed) runs; screen state (#419, #422)
- [ ] C-sub_bufs_128-cpc6128-sub3 `sub_bufs_128` on the CPC 6128, two keys typed: its third SUB (in the bank window) runs; screen state (#422)
- [ ] C-sub_bufs_128-cpc6128-boot `sub_bufs_128` on the CPC 6128, three keys typed: boots to gameplay after its SUBs; screen state (#419, #422)
- [ ] C-sub_bufs_cpc-cpc6128-sub `sub_bufs_cpc` on the CPC 6128: its first SUB, ending at 0xFFFF, runs; screen state (#427)
- [ ] C-sub_bufs_cpc-cpc6128-sub2 `sub_bufs_cpc` on the CPC 6128, a key typed: its second SUB, loaded up to `load_limit` - 1 before a short SUB right below it, runs whole; screen state (#427)
- [ ] C-sub_bufs_cpc-cpc6128-sub3 `sub_bufs_cpc` on the CPC 6128, two keys typed: its third SUB, shorter than 128 bytes, runs; screen state (#427)
- [ ] C-sub_bufs_cpc-cpc6128-boot `sub_bufs_cpc` on the CPC 6128, three keys typed: boots to gameplay after its SUBs; screen state (#427)

### Tier P — performance, coverage and soak (§8)

- [ ] P-01 Game-loop iteration cost
- [ ] P-02 ISR cost
- [ ] P-03 Per-function profile (optional)
- [ ] P-04 Engine code coverage (optional)
- [ ] P-05 Random-input soak on every game
- [ ] P-06 Heap high-water mark
