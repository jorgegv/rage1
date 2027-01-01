# RAGE1 test suite

The design is `doc/testing/TEST-PLAN.md`. This file explains how to run the
tests, how to add one, and what the results mean.

The historical experiments that used to live in `tests/` are in
`misc/experiments/` (task 10 of the plan); the old `tests/00regression/`
framework was replaced by tier I (its `minimal` test is `I-minimal-boot`).

## Running

Run these from the repository root, always with `LANG=C`:

| Command | Runs |
|---|---|
| `make test` | tiers B (native targets) + T + U (primary targets, ZX and CPC) + I + C |
| `make test-full` | `make test` with `FULL=1` everywhere, plus tier P (nightly), with the P-03 and P-04 reports |
| `make test-build [FULL=1]` | tier B, build tests (`tests/build/run.sh`) |
| `make test-tools` | tier T, tool tests (`prove -r tests/tools tests/datagen`) |
| `make test-units [ONLY=prog,...] [FULL=1]` | tier U, subsystem programs (`tests/lib/run-units.sh`) |
| `make test-cpc-units [ONLY=prog,...] [FULL=1]` | tier U on the CPC, programs under `z88dk-ticks` (`tests/lib/run-cpc-units.sh`, TEST-PLAN.md §6a) |
| `make test-integration [ONLY=...]` | tier I, the games in `games/` (`tests/lib/run-integration.sh`) |
| `make test-cpc [ONLY=...]` | tier C, CPC games in Caprice32 (`tests/cpc/run.sh`, TEST-PLAN.md §7a) |
| `make test-perf [ONLY=game,...]` | tier P, performance (`tests/perf/run.sh`: P-01, P-02, P-06; budgets in `tests/perf/budgets.txt`, made with the pinned container's toolchain: on a build of another toolchain, such as the host's, a P-01 figure over budget is `SKIP`, not `FAIL` (#265); figures in `tests/results/perf/report.txt`; with `PROFILE=1` also the P-03 per-function profile, `tests/results/perf/profile.txt`) |
| `make test-coverage` | P-04 report (`tests/perf/coverage.pl`): engine functions never executed in the tier U and I runs made with `JNEXT_COVERAGE=1`, in `tests/results/coverage/report.txt` |
| `make test-soak [ONLY=game,...]` | tier P, P-05 random-input soak on every game (`tests/soak/run.sh`) |
| `make test-update-refs ONLY=...` | regenerates the reference files of the named tests |

Tier B also builds the CPC games listed in `CPC_GAMES` of
`tests/build/run.sh` (rows `<game>@<platform>`, no emulator). Every CPC
game of `games/` is built by `make all-test-builds-cpc`, which `make test`
does not run.

A tier whose runner does not exist yet prints `NOT IMPLEMENTED` and fails.
`make test` runs every tier even when one fails, then lists the tiers that
failed. Run output goes to `tests/results/`, which is gitignored.

Tiers U, I and P need JNEXT and an SD-card image (`$JNEXT`, `$JNEXT_SD_CARD`;
see TEST-PLAN.md §3.4); tier U on the CPC needs only z88dk's `z88dk-ticks`
(`$TICKS`). Tier C needs Caprice32 (`$CAP32DIR`, default
`~/src/cpc/caprice32`), Xvfb and xdotool; it runs Caprice32 on its own display
(`$CAP32_DISPLAY`, default `:94`), never on the user's screen.
`BUILD_ONLY=1 make test-units|test-integration|test-perf` only builds (for the pinned
container) and `NOBUILD=1` then runs those builds in JNEXT without building;
the CI job `test-emu` (`.github/workflows/test-emu.yaml`) works so, and
so does the nightly `test-full` (`.github/workflows/test-full.yaml`), which
runs the tiers of `make test-full` with `FULL=1`.
B-21 splits the same way: `BUILD_ONLY=1 FULL=1 make test-build` leaves the
forced builds unbooted and `NOBUILD=1 FULL=1 make test-build` boots them.

- JNEXT version the suite runs with: **1.5.52**, the installed `jnext`
  and the release CI installs (`JNEXT_VERSION` in `tests/Makefile`; 1.5.0
  until 2027-01-01). Before 1.5.51, debugger script rules that do not fire
  slow the emulation down, the soak above all.
- Reference SD card: the image that `jnext --sdcard-download-confirm`
  makes from the NextZXOS distribution `sn-emulator-26.11a.zip`,
  `jnext-sdcard.img` with SHA-256
  `5a787d8be10453f3b142c8afe8c4f99041a953fae6f9eb7465b97e9857154c3c`
  (set `JNEXT_SD_SHA256` to it). The image is never committed.
- Build container the references are made with: the RAGE1 0.7.0 images
  (#271: Fedora 45, z88dk 2.5, commit `37960a1a59`), pinned by tag and
  digest as in `.github/workflows/`:
  `zxjogv/rage1-z88dk:0.7.0-build@sha256:21d6398912f653ebd3851dad09d8717824b40dac4f8f2a73ee97d171db0c1f56`
  (builds and tools) and
  `zxjogv/rage1-z88dk:0.7.0-test@sha256:0f9fd0907b9c814f5c17805cbb77a52ec7547f21675f48960cb628fb7642c7e7`
  (plus Caprice32, Xvfb and xdotool, for tier C). References are made in
  them; one made in the z88dk 2.4 image before #271 is re-recorded in them
  when a 2.5 build changes it. The host's z88dk
  builds different tapes (TEST-PLAN.md §9). To run the CI commands locally
  in them (docker/README.md): they have rsync, which `make new-game`
  needs, and run as uid 1000, so with rootless podman map your own user to
  it with `--userns=keep-id` (the tree must be writable by uid 1000):
  `podman run --rm --userns=keep-id -e LANG=C -v "$PWD:/src/rage1:Z" -w /src/rage1 docker.io/zxjogv/rage1-z88dk:0.7.0-build@sha256:<digest> make test-build`

Every reference change made by `make test-update-refs` must be reviewed
before it is committed.

## Verdicts

A run reports one line per test case: `CASE <id> PASS`, `CASE <id> FAIL
<details>` or `CASE <id> SKIP <reason>`. The runner checks these lines
against the test's `test.conf`:

| Verdict | Meaning | Fails the run |
|---|---|---|
| `PASS` | the case passed | no |
| `FAIL` | the case failed, and is not listed in `XFAIL` | yes |
| `XFAIL` | the case failed, and is listed in `XFAIL` for this variant and target (known defect, names an issue) | no |
| `XPASS` | the case is listed in `XFAIL` but passed: the defect is fixed, so remove the `XFAIL` entry | yes |
| `MISSING` | the case is listed in `CASES_<variant>` but never reported | yes |
| `SKIP` | a missing optional prerequisite, or a behaviour under investigation (`CASE <id> SKIP #171`); always has a reason | no, unless every runtime case (not `B-nn`) of the run is skipped |
| `ERROR` | runner error: the case was reported twice, was reported but is not listed for that variant/target (build checks `B-nn` excepted), or its CASE line is malformed | yes |

The run also fails, with a `PROBLEM` line, on any of these:

- JNEXT exit status other than 0 or 3: 1 (load, script or capture error),
  2 (runner setup error), 124 (wall-clock timeout), or 128+N (signal N).
- A `SCRIPT ERROR` or missing-card line (`will not boot`, `could not extract`)
  in `run.log`.
- An `ASSERT FAILED` or `SCRIPT STOP` line with exit status 0.
- A `MUTATE` line in `run.log` other than input (`key matrix`, `key pulse`,
  `joystick`), or a `MUTATE reg HL` that does not come right after a
  `SRAND` log line. `MUTATES=1` in `test.conf` turns this check off.

**Exit status 3** (a guard `stop`, a failed assert, or the frame bound
reached) is accounted as `RUN ... XFAIL` only when the runtime cases that did
not pass are at least one and are all `XFAIL`-listed, and either at least
one of them was never reported (the case whose defect plausibly stopped the
run) or every runtime case of the variant is `XFAIL`-listed (a case run
alone in its variant). Runtime cases are all cases except the build checks
`B-nn`, and "did not pass" means reported `FAIL` or never reported. When
that holds, the unreported cases become `XFAIL`. Otherwise the run fails and
the unreported cases are `MISSING`. Exit 3 with every case passed is a
failure, and so is exit 3 in a variant with other cases after every `XFAIL`
case has reported (a late guard hit).

Tier T uses Perl `TODO` blocks for known failures. `make test-tools` fails
when `prove` reports a passing TODO test (the XPASS rule).

## test.conf

Tier U example (`tests/units/<program>/test.conf`, sourced by bash):

```bash
VARIANTS="always@48:sp1,48:jsp,128:sp1 right31@48:sp1"   # every variant with its targets (full matrix)
PRIMARY="always@48:sp1 right31@48:sp1"                    # variant@target pairs run on every push
FRAMES=3000                                               # JNEXT exit bound, in frames
MUTATES=0                                                 # 1 = the script changes machine state on purpose (say why)
AUDIO_LOG=0                                               # 1 = JNEXT writes the run's audio.csv (--audio-log)
CASES_always="U-bullet-01 U-bullet-02 U-bullet-04@128:sp1" # @target[,target]: only on those targets
CASES_right31="U-bullet-03"
XFAIL="U-bullet-03@right31:#123"                          # <case>[@<variant>][@<target>]:#<issue> (or :D-nn)
POSTCHECK="postcheck.sh"                                  # optional host-side checks, print CASE lines
JNEXT_ARGS="--tape-realtime"                              # optional extra JNEXT options for every run
```

Targets are `48:sp1`, `48:jsp`, `128:sp1` and `128:jsp` (written `48-sp1`
in file and directory names). Tier I `test.conf` files have no variants:
`GAME`, `RELEASE`, `FRAMES`, `CASES`, `XFAIL`, `MUTATES`, `POSTCHECK`,
`SHARED`. A `test.conf` with invalid values is rejected with an `ERROR:`
line (a bash syntax error in it stops the runner with bash's own message).

## Adding a test

- Find the test's ID and tier in TEST-PLAN.md. Every test there has an ID,
  and Appendix D is the checklist.
- **Tier T:** add `tests/tools/<ID>.t` (Perl `Test::More`), with its
  fixtures under `tests/tools/fixtures/<name>/`. Mark a known defect with a
  `TODO` block that names the issue. A test with golden files rewrites them
  when run with `UPDATE_REFS=1`, which is what `make test-update-refs
  ONLY=<ID>` does for a tier T name. datagen tests use the helpers in
  `tests/tools/lib/DatagenTest.pm` (fixture copy, datagen run, comparison).
- **Tier U:** add the case to the program under `tests/units/<program>/`,
  then list it in `CASES_<variant>` for every variant that runs it. A known
  defect goes into `XFAIL` with its issue number, or `D-nn` until the issue
  is filed. `tests/units/collision/` is the template of a program:
  `game_config.extra` (its `GAME_FUNCTION` hooks), `game_src/` (the `rt`
  cases, `#ifdef TEST_VARIANT_<variant>`), `test.jds` (the verdict at
  `rt_done`) and `test.conf`. `tests/lib/stage.sh` builds the game from
  `tests/units/common/` (one screen, a hero with a weapon, an enemy sprite,
  a menu that selects the keyboard), the program's and the variant's
  `game_data/` and `game_src/`, the `game_config.extra` / `hero.extra`
  fragments (inserted before `END_GAME_CONFIG` / `END_HERO`), the target's
  `ZX_TARGET` / `SPRITE_ENGINE` lines and the `rt` library.
  `tests/lib/run-units.sh` stages, builds (`RAGE1_DEBUG=1`), runs and
  accounts each variant@target; everything of a run is in
  `tests/results/<program>/<variant>@<target>/` (`build.log`, `build.cases`,
  `test.jds.out`, `run.log`, `magic.out`, `jnext.out`, captures).
- **Tier U on the CPC:** add the case to the program under
  `tests/cpcunits/<program>/` (test IDs `UC-<program>-nn`) and list it in
  `CASES_<variant>`; `tests/cpcunits/gfx/` is the example. The layout is a
  tier U program's without `test.jds`: the guest decides every verdict,
  and the program ends at `rt_done()`. Targets are `cpc464:mono` and
  `cpc464:m1` (CPC_MODE `1_MONO` and `1`), staged by `tests/lib/stage.sh`
  on `tests/units/common/`. Each program lists its run case
  `UC-<program>-00`. A screen hash case (`rt_hash()`) has its reference in
  `ref/<id>@<variant>@<target>.hash`, written by `LANG=C make
  test-update-refs ONLY=<id>`. Everything of a run is in
  `tests/results/cpcunits/<program>/<variant>@<target>/` (`build.log`,
  `ticks.bin`, `ticks.map`, `ram.bin`, `magic.out`, `*.cases`).
- **Tier I:** add `tests/integration/<game>-<scenario>/` (test ID
  `I-<game>-<scenario>`) with `test.conf`, `test.jds` and `ref/`; start
  `test.jds` with `#include "tier-i.jds"` (fixed rand seed, `EV` event
  trace, end-of-game counters; see `tests/lib/tier-i.jds`) and list a case
  `<id>.scr` for each case that captures screens (`I-minimal-boot` is the
  example). `tests/lib/run-integration.sh` builds each game once and keeps
  the build in `tests/results/integration/<game>/`, reused while the
  sources and the toolchain are unchanged. Make tier I references from a
  build in the pinned container, never from the host toolchain:
  ```
  podman run --rm --userns=keep-id --security-opt label=disable \
      -v $PWD:$PWD -v <main repo>/.git:<main repo>/.git:ro -w $PWD \
      docker.io/zxjogv/rage1-z88dk:0.7.0-build@sha256:21d6398912f653ebd3851dad09d8717824b40dac4f8f2a73ee97d171db0c1f56 \
      bash -c 'BUILD_ONLY=1 ONLY=I-<game>-<scenario> tests/lib/run-integration.sh'
  NOBUILD=1 LANG=C make test-update-refs ONLY=I-<game>-<scenario>
  ```
  (`<main repo>/.git` only when `$PWD` is a git worktree; checked with
  podman, docker untested.) Then look at the run's PNG next to the `.scr`
  before committing.
  A scenario on a build with other settings gives them in `MAKEVARS` (make
  variables, as in tier C; `I-default_jsp-tileblock` is the example).
- **Tier C:** add `tests/cpc/<game>-<platform>-<scenario>/` (test ID
  `C-<game>-<platform>-<scenario>`) with a `test.conf` (`GAME`, `PLATFORM`,
  `FRAMES`, a multiple of 50 and at least 100, `CASES="<ID> <ID>.scr"`, and
  optionally `MAKEVARS`, more make variables for its build, and `KEYS`,
  keys typed at given frames, `"F:TEXT ..."` with `F` a multiple of 50,
  increasing from step to step and at most `FRAMES` - 50, and `TEXT`
  lower-case letters and digits; `C-minimal_jsp-cpc464-boot` is the
  example, `C-default_jsp-cpc464-start` one with `KEYS`; consecutive scenarios of one
  game, platform and `MAKEVARS` share one build), then make its reference with
  `LANG=C make test-update-refs ONLY=<ID>` (a host build; the :test image
  has Caprice32 too since #417, and CI runs tier C there, #426) and look at
  `ref/<ID>.png` before committing. The
  reference is the screen state of a Caprice32 snapshot (`.cpcscr`,
  `tests/lib/cpcscr.pl`); the PNG is only for people.
- Shell runners source `tests/lib/testlib.sh` and use its functions:
  `tl_conf_load`, `tl_conf_pairs`, `tl_conf_cases`, `tl_xfail_issue`,
  `tl_account <variant> <target> <jnext-exit|-> <run-dir> [extra CASE files...]`,
  `tl_summary`, `tl_ev_lines` (the `EV` event trace, for POSTCHECK) and
  `tl_pos_extract` (the sprite positions of paused captures, `<name>.pos`,
  for `scrcmp.pl`). The comments in that file describe each function.
  `tl_account` reads `<run-dir>/run.log` and `<run-dir>/magic.out`, which
  `tests/lib/jnext.sh` writes. Build checks, `scrcmp.pl` and POSTCHECK output
  are passed in as extra files.
- JNEXT scripts are preprocessed by `tests/lib/jdspp.pl` (symbols, banked
  pages, `#include`, struct offsets with `--offsets`); `--guards u` (tier U)
  or `--guards i` (tier I) prepends the standard guards (TEST-PLAN.md §3.7):
  any panic, write into code or into the IM2 vector table (which also
  catches a stack overflow) or jump to 0x0000 stops the run with a `GUARD`
  line in `run.log`.
- Gameplay screens are captured while the game is paused, with
  `#include "capture.jds"` (`jdspp.pl -I tests/lib`; usage in the file),
  and compared by `tests/lib/scrcmp.pl`, which masks the sprites logged at
  the capture (TEST-PLAN.md §3.6, §3.8).
- Tier I start sequences: `#include "start-menu.jds"` drives a game with a
  loading screen, a menu and an intro (declare `var st_option = N` first),
  and `#include "start-subs.jds"` sends the loading key presses of a game
  with SUBs; both set `st_ready` when the game runs with every key up
  (usage in the files; the `I-<game>-boot` scripts are the examples).
- T-lib-01 (`tests/tools/T-lib-01.t`) tests the accounting. When you change
  `testlib.sh`, add a fixture scenario under
  `tests/tools/fixtures/lib-01/sNN-<name>/`: `args`, `run.log` /
  `magic.out` / other CASE output, optionally `test.conf`, and the exact
  `expected` output.
