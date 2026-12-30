#!/usr/bin/env bash
################################################################################
##
## RAGE1 - Retro Adventure Game Engine, release 1
## (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
##
## This code is published under a GNU GPL license version 3 or later.  See
## LICENSE file in the distribution for details.
##
################################################################################

# tests/perf/run.sh - tier P runner, P-01, P-02 and P-06 (doc/testing/TEST-PLAN.md 8)
#
# For every ZX game of games/ (the CPC games are skipped until epic #120
# phase 2; built as shipped, through the tier I build cache
# of tests/lib/run-integration.sh, tests/results/integration/<game>/), one
# JNEXT run of tests/perf/perf.jds (jdspp.pl --guards i) in
# tests/results/perf/<game>/, judged by tests/perf/check.pl against
# tests/perf/budgets.txt: cases P-01-<game>, P-02-<game>, P-06-<game>,
# accounted with tests/perf/test.conf (FRAMES, MUTATES, XFAIL). Also writes
# tests/results/perf/report.txt (the figures of every game) and
# tests/results/perf/budgets.measured (budgets.txt lines of this run).
#
# Environment:
#   ONLY=game,...  only these games
#   BUILD_ONLY=1   build (or reuse) the caches and stop: for the pinned container (9)
#   NOBUILD=1      never build: use the caches if their source key matches
#   PROFILE=1      also P-03 (report only): the run gets JNEXT --profile, plus
#                  a second run of the same script that exits at @main; their
#                  difference is joined with the maps by tests/perf/profile.pl
#                  into <game>/profile.txt, and the top 10 of every game go to
#                  tests/results/perf/profile.txt
#   JNEXT, JNEXT_SD_CARD, JNEXT_SD_SHA256, JNEXT_VERSION: see tests/lib/jnext.sh
#
# Usage (from the repository root): tests/perf/run.sh  (or make test-perf)

set -euo pipefail

cd "$(dirname "$0")/../.."
# ti_build, the tier I build cache (also sources tests/lib/testlib.sh)
. tests/lib/run-integration.sh

PERF=tests/perf
PRESULTS=tests/results/perf

# tp_profile <game> <run dir> <cache> <target>: P-03, after the run made
# <run dir>/profile.dat: the base run (the same script, exit at @main) and the
# report; a failure is a runner error (rc=1), not a case
tp_profile() {
    local game="$1" run="$2" cache="$3" target="$4" base="$2/base" status=0
    local -a maps=(--map "$cache/main.map")
    mkdir -p "$base"
    { cat "$run/perf.jds.out"; printf '\n; P-03 base run (tests/perf/run.sh)\non execute @main do\n    exit 0\nend\n'; } >"$base/base.jds"
    tests/lib/jnext.sh --out "$base" --machine "${target}k" --tap "$cache/game-zx$target.tap" --map "$cache/main.map" \
        --script "$base/base.jds" --frames "$FRAMES" \
        -- --profile --profile-output "$(realpath "$base")/profile.dat" >"$base/jnext.log" 2>&1 || status=$?
    if [ "$status" != 0 ] || [ ! -f "$run/profile.dat" ] || [ ! -f "$base/profile.dat" ]; then
        tl_err "P-03 $game: no profile (base run exit $status, see $base/)"; rc=1; return
    fi
    if [ "$target" = 128 ]; then
        maps+=(--banked-map "$cache/engine/banked_code/banked_code.map")
        [ -f "$cache/build/generated/bank_bins.cfg" ] && maps+=(--bank-bins "$cache/build/generated/bank_bins.cfg")
    fi
    if ! perl "$PERF/profile.pl" --game "$game" --target "$target" --profile "$run/profile.dat" \
            --base "$base/profile.dat" "${maps[@]}" "${cs_maps[@]}" --toolchain "$(cat "$cache/toolchain")" \
            --out "$run/profile.txt"; then
        tl_err "P-03 $game: profile.pl failed"; rc=1; return
    fi
    { echo; head -n 14 "$run/profile.txt"; } >>"$PRESULTS/profile.txt"
}

# tp_run <game>: one game
tp_run() {
    local game="$1" run="$PRESULTS/$1" cache target status=0 t0 t1 t2 d54 nscr hsize c
    local -a cs_maps=() extra=() prof=()
    t0=$(date +%s)
    rm -rf "$run"
    mkdir -p "$run"
    echo "===== $game"
    CASES="P-01-$game P-02-$game P-06-$game"

    if ! ti_build "$game" 0; then
        echo "CASE B-01 FAIL games/$game: $TI_BUILD_ERR" >"$run/build.cases"
        tl_account "" "" - "$run" "$run/build.cases"
        return
    fi
    cache=$TI_CACHE
    [ "$BUILD_ONLY" = 1 ] && return
    t1=$(date +%s)

    target=$(cat "$cache/target")
    for c in "$cache"/build/generated/codesets/codeset_*.map; do
        [ -f "$c" ] || continue
        c=${c##*/codeset_}
        cs_maps+=(--codeset-map "${c%.map}=$cache/build/generated/codesets/codeset_${c}")
    done
    extra=(--isr-lis "$cache/engine/src/interrupts.c.lis")
    if [ "$target" = 128 ]; then
        extra+=(--banked-map "$cache/engine/banked_code/banked_code.map")
        [ -f "$cache/build/generated/bank_bins.cfg" ] && extra+=(--bank-bins "$cache/build/generated/bank_bins.cfg")
    fi

    # per-game values: the D-54 probe's static (SDCC adds a numeric suffix),
    # the number of screens, the heap size
    d54=$(grep -m1 -oE '^_do_hero_actions___last_frame_[0-9_]+' "$cache/main.map" || true)
    nscr=$(sed -nE 's/^#define[[:space:]]+MAP_NUM_SCREENS[[:space:]]+([0-9]+).*/\1/p' "$cache/build/generated/game_data.h")
    hsize=$(sed -nE 's/^#define[[:space:]]+BUILD_MAX_HEAP_SPRITE_USAGE[[:space:]]+([0-9]+).*/\1/p' "$cache/build/generated/game_data.h")
    if [ -z "$d54" ] || [ -z "$nscr" ] || [ -z "$hsize" ]; then
        echo "CASE P-01-$game FAIL runner: no do_hero_actions guard static in main.map, or no MAP_NUM_SCREENS / BUILD_MAX_HEAP_SPRITE_USAGE in game_data.h" >"$run/perf.cases"
        tl_account "" "" - "$run" "$run/perf.cases"
        return
    fi
    {
        echo "; generated by tests/perf/run.sh for games/$game"
        echo "var D54_LAST = @@$d54:addr@@"
        echo "var MAP_NUM_SCREENS = $nscr"
        # where the heap's start is kept; a JSP game has no heap (P-06)
        if [ "$hsize" = 0 ]; then echo "var HEAP_PTR = 0"; else echo "var HEAP_PTR = @@_malloc_heap:addr@@"; fi
    } >"$run/perfgame.jds"

    if ! perl tests/lib/jdspp.pl --target "$target" --map "$cache/main.map" --offsets "$cache/offsets.c.lis" \
            "${extra[@]}" "${cs_maps[@]}" --guards i -I "$PERF" -I "$run" -o "$run/perf.jds.out" "$PERF/perf.jds" \
            2>"$run/jdspp.err"; then
        cat "$run/jdspp.err" >&2
        echo "CASE P-01-$game FAIL jdspp.pl: $(head -1 "$run/jdspp.err")" >"$run/perf.cases"
        tl_account "" "" - "$run" "$run/perf.cases"
        return
    fi

    prof=()
    [ "$PROFILE" = 1 ] && prof=(-- --profile --profile-output "$(realpath "$run")/profile.dat")
    tests/lib/jnext.sh --out "$run" --machine "${target}k" --tap "$cache/game-zx$target.tap" --map "$cache/main.map" \
        --script "$run/perf.jds.out" --frames "$FRAMES" "${prof[@]}" || status=$?
    [ "$PROFILE" = 1 ] && tp_profile "$game" "$run" "$cache" "$target"

    perl "$PERF/check.pl" --game "$game" --log "$run/run.log" --budgets "$PERF/budgets.txt" \
        --heap-size "$hsize" --toolchain "$(cat "$cache/toolchain")" \
        --report "$PRESULTS/report.txt" --measured "$PRESULTS/budgets.measured" >"$run/perf.cases" 2>&1 ||
        echo "CASE P-01-$game FAIL check.pl exit $?" >>"$run/perf.cases"

    tl_account "" "" "$status" "$run" "$run/perf.cases"
    t2=$(date +%s)
    echo "TIME    [$game] build $((t1 - t0)) s, run $((t2 - t1)) s"
}

if ! tl_conf_load "$PERF/test.conf"; then exit 1; fi
[ -n "$FRAMES" ] || { tl_err "$PERF/test.conf: FRAMES is required"; exit 1; }

declare -a games=()
if [ -n "$ONLY" ]; then
    for g in ${ONLY//,/ }; do
        if [ -d "games/$g" ]; then games+=("$g"); else tl_err "ONLY: no game games/$g"; rc=1; fi
    done
else
    for g in games/*/; do
        g=${g%/}
        if [ -z "$(ti_target "$g")" ]; then
            echo "===== skip ${g#games/}: not a ZX game (CPC builds are parked until epic #120 phase 2)"
            continue
        fi
        games+=("${g#games/}")
    done
fi

T0=$(date +%s)
mkdir -p "$PRESULTS"
rm -f "$PRESULTS/report.txt" "$PRESULTS/budgets.measured" "$PRESULTS/profile.txt"
PROFILE=${PROFILE:-0}
for g in "${games[@]}"; do
    tp_run "$g"
done

if [ "$BUILD_ONLY" = 1 ]; then
    for t in "${!ti_built[@]}"; do
        [ "${ti_built[$t]}" = ok ] || rc=1
    done
    echo "BUILD_ONLY: ${#ti_built[@]} build(s), $([ "$rc" = 0 ] && echo ok || echo FAILED)"
    exit $rc
fi

[ -f "$PRESULTS/report.txt" ] && cat "$PRESULTS/report.txt"
[ -f "$PRESULTS/profile.txt" ] && cat "$PRESULTS/profile.txt"
echo "TIME    total $(( $(date +%s) - T0 )) s"
tl_summary || rc=1
exit $rc
