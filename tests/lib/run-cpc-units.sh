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

# tests/lib/run-cpc-units.sh - CPC tier U runner: programs under z88dk-ticks
# (doc/testing/TEST-PLAN.md §6a)
#
# For every program under tests/cpcunits/ and every variant@target pair of
# its test.conf (PRIMARY, or all of VARIANTS with FULL=1; targets
# cpc464:mono and cpc464:m1), one at a time in the shared build/ directory:
#
#   1. stages the game (tests/lib/stage.sh: tests/units/common/, the
#      program, the variant; PLATFORM cpc464, SPRITE_ENGINE JSP, CPC_MODE
#      1_MONO or 1) into tests/results/cpcunits/<program>/<variant>@<target>/game/
#      (target written cpc464-mono)
#   2. builds it with "make build-cpc464-ticks target_game=... RAGE1_DEBUG=1"
#      (CASE B-01): the game's sources and flags, linked with the z88dk-ticks
#      startup tests/lib/cpc/ticks_crt0.asm into ticks.bin and ticks.map
#   3. runs ticks.bin in z88dk-ticks: loaded at its origin, an IM 1
#      interrupt every 13312 T-states (6 per CPC frame), stopped at
#      ticks_exit (rt_done) or after FRAMES CPC frames of 79872 T-states,
#      the RAM written to ram.bin
#   4. takes the program's output lines from ram.bin (tests/lib/cpc/ticksout.pl:
#      magic.out, and the run case UC-<program>-00), compares each
#      "HASH <id> <hash>" line with ref/<id>@<variant>@<target>.hash (CASE
#      <id>), and accounts the run (testlib.sh tl_account)
#
# Environment:
#   ONLY=prog,...     only these programs (with UPDATE_REFS=1: case IDs)
#   FULL=1            the full matrix (every pair of VARIANTS)
#   UPDATE_REFS=1     writes the hash of each named case (ONLY=UC-x-nn,...)
#                     to its reference, in every pair that runs it
#   TICKS             the z88dk-ticks binary (default z88dk-ticks)
#
# Usage (from anywhere): tests/lib/run-cpc-units.sh  (or make test-cpc-units)

set -euo pipefail

cd "$(dirname "$0")/../.."
. tests/lib/testlib.sh
TL_TARGETS="cpc464:mono cpc464:m1"

UNITS=tests/cpcunits
RESULTS=tests/results/cpcunits
FULL=${FULL:-0}
ONLY=${ONLY:-}
UPDATE_REFS=${UPDATE_REFS:-0}
TICKS=${TICKS:-z88dk-ticks}

# CPC timing in Z80 T-states at 4 MHz: a frame of 19968 us, an interrupt
# every 52 lines of 64 us
T_FRAME=79872
T_INT=13312

rc=0

command -v "$TICKS" >/dev/null || { tl_err "missing tool: $TICKS (z88dk)"; exit 1; }

declare -A update_ids=()
programs=()
if [ "$UPDATE_REFS" = 1 ]; then
    [ -n "$ONLY" ] || { tl_err "UPDATE_REFS=1 needs ONLY=<case-id>,..."; exit 1; }
    for id in ${ONLY//,/ }; do
        if ! [[ "$id" =~ ^UC-(.+)-[0-9]+$ ]]; then
            tl_err "not a CPC tier U case ID: '$id'"; exit 1
        fi
        p=${BASH_REMATCH[1]}
        [ -f "$UNITS/$p/test.conf" ] || { tl_err "no program '$p' for case '$id'"; exit 1; }
        update_ids[$id]=1
        [[ " ${programs[*]} " == *" $p "* ]] || programs+=("$p")
    done
elif [ -n "$ONLY" ]; then
    for p in ${ONLY//,/ }; do
        [ -f "$UNITS/$p/test.conf" ] || { tl_err "no program '$p' ($UNITS/$p/test.conf)"; exit 1; }
        programs+=("$p")
    done
else
    for d in "$UNITS"/*/; do
        p=$(basename "$d")
        [ -f "$d/test.conf" ] || { tl_err "$d has no test.conf"; rc=1; continue; }
        programs+=("$p")
    done
fi
[ ${#programs[@]} -gt 0 ] || { tl_err "no CPC tier U programs to run"; exit 1; }

# cu_run <program> <variant> <target>: one variant@target, accounted
cu_run() {
    local prog="$1" v="$2" t="$3"
    local pdir="$UNITS/$prog" td="${t/:/-}" mode
    local dir="$RESULTS/$prog/$v@$td" b_status=0 status=0 id hash ref t0 f org
    local -a extra=()

    echo "===== $prog $v@$t"
    rm -rf "$dir"
    mkdir -p "$dir"
    dir=$(realpath "$dir")
    extra=("$dir/build.cases")

    # stage and build (B-01)
    t0=$SECONDS
    if ! tests/lib/stage.sh "$prog" "$v" "$t" "$dir/game" >"$dir/build.log" 2>&1; then
        echo "CASE B-01 FAIL staging failed, see $dir/build.log" >"$dir/build.cases"
    else
        env -u MAKEFLAGS -u MFLAGS -u MAKELEVEL LANG=C \
            make build-cpc464-ticks target_game="$dir/game" RAGE1_DEBUG=1 >>"$dir/build.log" 2>&1 || b_status=$?
        if [ "$b_status" -ne 0 ]; then
            echo "CASE B-01 FAIL make exit $b_status, see $dir/build.log" >"$dir/build.cases"
        else
            # a build for the requested target, not a stale one
            if [ "$t" = cpc464:mono ]; then mode=1_MONO; else mode=1; fi
            id=""
            for f in PLATFORM_CPC464 "CPC_MODE_$mode"; do
                grep -qx "#define BUILD_FEATURE_$f" build/generated/features.h || id="$id BUILD_FEATURE_$f"
            done
            if [ -n "$id" ]; then
                echo "CASE B-01 FAIL not defined:$id: not a $t build" >"$dir/build.cases"
            elif ! cp ticks.bin ticks.map "$dir/"; then
                echo "CASE B-01 FAIL the build left no ticks.bin and ticks.map" >"$dir/build.cases"
            else
                cp build/generated/features.h "$dir/"
                echo "CASE B-01 PASS" >"$dir/build.cases"
            fi
        fi
    fi
    echo "build $((SECONDS - t0))s"
    if grep -q '^CASE B-01 FAIL' "$dir/build.cases"; then
        tl_account "$v" "$t" - "$dir" "${extra[@]}"
        return
    fi

    # run: loaded at the program's origin, the start of its code
    t0=$SECONDS
    org=$(sed -n 's/^__head[[:space:]]*=[[:space:]]*\$\([0-9A-Fa-f]*\).*/0x\1/p' "$dir/ticks.map" | head -1)
    timeout 300 "$TICKS" -x "$dir/ticks.map" -l "${org:-0x1200}" -int "$T_INT" -end ticks_exit \
        -counter $((FRAMES * T_FRAME)) -output "$dir/ram.bin" "$dir/ticks.bin" >"$dir/ticks.out" 2>&1 </dev/null || status=$?
    echo "run $((SECONDS - t0))s, z88dk-ticks exit $status"
    if [ "$status" -ne 0 ] || [ ! -f "$dir/ram.bin" ]; then
        echo "CASE UC-$prog-00 FAIL z88dk-ticks exit $status, see $dir/ticks.out" >"$dir/run.cases"
    elif ! perl tests/lib/cpc/ticksout.pl --case "UC-$prog-00" --out "$dir/magic.out" \
            "$dir/ticks.map" "$dir/ram.bin" >"$dir/run.cases" 2>"$dir/ticksout.err"; then
        echo "CASE UC-$prog-00 FAIL ticksout.pl: $(tr '\n' ' ' <"$dir/ticksout.err")" >"$dir/run.cases"
    fi
    extra+=("$dir/run.cases" "$dir/magic.out")

    # screen hashes
    : >"$dir/hash.cases"
    if [ -f "$dir/magic.out" ]; then
        while read -r _ id hash; do
            ref="$pdir/ref/$id@$v@$td.hash"
            if [ "$UPDATE_REFS" = 1 ] && [ -n "${update_ids[$id]-}" ]; then
                mkdir -p "$pdir/ref"
                echo "$hash" >"$ref"
                echo "UPDATED $ref (from $v@$t)"
            fi
            if [ ! -f "$ref" ]; then
                echo "CASE $id FAIL no reference $ref (make test-update-refs ONLY=$id)"
            elif [ "$(cat "$ref")" = "$hash" ]; then
                echo "CASE $id PASS"
            else
                echo "CASE $id FAIL screen hash $hash, reference $(cat "$ref")"
            fi >>"$dir/hash.cases"
        done < <(grep -E '^HASH [^ ]+ [0-9a-f]{8}$' "$dir/magic.out" || true)
    fi
    extra+=("$dir/hash.cases")

    tl_account "$v" "$t" - "$dir" "${extra[@]}"
}

# cu_lists_update_case <variant> <target>: the pair runs a case to update
cu_lists_update_case() {
    local id
    for id in $(tl_conf_cases "$1" "$2"); do
        [ -n "${update_ids[$id]-}" ] && return 0
    done
    return 1
}

for prog in "${programs[@]}"; do
    if ! tl_conf_load "$UNITS/$prog/test.conf"; then
        echo "RUN     [$prog] FAIL (bad test.conf)"
        rc=1
        continue
    fi
    if [ -z "$FRAMES" ]; then
        tl_err "$UNITS/$prog/test.conf: FRAMES is required"
        echo "RUN     [$prog] FAIL (bad test.conf)"
        rc=1
        continue
    fi
    pairs_full=$FULL
    [ "$UPDATE_REFS" = 1 ] && pairs_full=1
    while read -r v t; do
        if [ "$UPDATE_REFS" = 1 ] && ! cu_lists_update_case "$v" "$t"; then continue; fi
        cu_run "$prog" "$v" "$t" </dev/null
    done < <(tl_conf_pairs "$pairs_full")
done

tl_summary || rc=1
exit $rc
