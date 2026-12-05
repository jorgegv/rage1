---
name: jnext-regression
description: Activates the RAGE1 screen-regression workflow driven by the JNEXT emulator (tier I integration tests). Use when running, updating, or adding screen-comparison tests of RAGE1 games under tests/integration/ (make test-integration, make test-update-refs ONLY=I-...).
---

You are now working with the **RAGE1 tier I (integration) tests**: each test builds a game of `games/` as shipped, runs it headless in the JNEXT emulator under a JNEXT script, captures screens while the game is paused and compares them with checked-in references. (This replaces the old `tests/00regression/` PNG framework, removed in #133; its `minimal` test is now `I-minimal-boot`.)

Read before acting: `tests/README.md` (how to run, verdicts, adding a test, making references) and `doc/testing/TEST-PLAN.md` §3.8 (references), §3.10 (tier I harness) and §7 (tier I tests). They are the source of truth; this skill only summarises the workflow.

## The contract

- The references in `tests/integration/<game>-<scenario>/ref/` (`<id>.scr`, 6912-byte SCREEN$ dumps, with `<id>.pos` sprite positions for masking) are the expected output. A run passes only if `tests/lib/scrcmp.pl` finds no difference outside the masked sprites.
- References change only by deliberate action (`make test-update-refs ONLY=...`), never to bring a failing test in line with the current output. Every reference change is reviewed before it is committed.
- Tier I references are made from a build in the pinned container, never from the host toolchain (the host's z88dk builds different tapes; `tests/README.md`, "Tier I").

## Workflows

All commands from the repository root, always with `LANG=C`. JNEXT and the reference SD card come from `$JNEXT`, `$JNEXT_SD_CARD`, `$JNEXT_SD_SHA256` (`tests/lib/jnext.sh`, TEST-PLAN.md §3.4).

- **Run all tier I tests:** `LANG=C make test-integration` (runner: `tests/lib/run-integration.sh`).
- **Run some:** `LANG=C make test-integration ONLY=I-minimal-boot,I-...`.
- **Add a test:** `tests/integration/<game>-<scenario>/` with `test.conf` (`GAME`, `RELEASE`, `FRAMES`, `CASES`, optional `XFAIL`, `MUTATES`, `POSTCHECK`, `SHARED`) and `test.jds` starting with `#include "tier-i.jds"`; screens captured with `#include "capture.jds"`; a case `<id>.scr` for each capture. `tests/integration/minimal-boot/` is the example.
- **Make or update references:** build in the container with `BUILD_ONLY=1 ONLY=I-... tests/lib/run-integration.sh`, then on the host `NOBUILD=1 LANG=C make test-update-refs ONLY=I-...` (exact `podman` command in `tests/README.md`). Look at the run's PNG next to the new `.scr` before committing, and say in the commit message why the screen changed.
- **Investigate a FAIL:** everything of a run is in `tests/results/integration/<test ID>/` (`run.log`, `jnext.out`, the captures as `.scr` and `.png`, `trace.ev`); the game's build is cached in `tests/results/integration/<game>/`. Decide: real regression, fix the code; intended change, update the reference as above. A known engine defect is an `XFAIL` entry with its issue number, never a changed reference.

## When asked to…

- **"Run the regression tests"** → `LANG=C make test-integration`; report the per-case verdicts (`PASS`, `FAIL`, `XFAIL`, `XPASS`, `MISSING`, `SKIP`, `ERROR`) and, for each failure, the run directory.
- **"The regression failed"** → read the run's `run.log` and compare the captured PNG with the reference; then ask whether to fix the code or update the reference. Never update a reference silently.
- **"Update all references"** → flag it as unusual and ask why: a blanket update removes the suite's safety net.
