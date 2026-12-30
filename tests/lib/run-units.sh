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

# tests/lib/run-units.sh - tier U runner (doc/testing/TEST-PLAN.md 3.2, 3.3)
#
# For every program under tests/units/ (except common/) and every
# variant@target pair of its test.conf (PRIMARY, or all of VARIANTS with
# FULL=1), one at a time in the shared build/ directory:
#
#   1. stages the game (tests/lib/stage.sh) into
#      tests/results/<program>/<variant>@<target>/game/ (target written 48-sp1)
#   2. builds it with "make clean build target_game=... RAGE1_DEBUG=1"
#      (CASE B-01), copies the TAP, main.map, build/generated/,
#      engine/banked_code/banked_code.{bin,map} and engine/src/{memory,interrupts}.c.lis
#      into the run directory with their repository-relative paths, compiles
#      tests/lib/offsets.c (offsets.sh) and runs tests/lib/buildcheck.pl -u -l
#      (and -i ., B-24: the build's C listings in the repository tree)
#   3. preprocesses test.jds (variants/<variant>/test.jds if it exists) with
#      jdspp.pl --guards u (-I <program dir> -I tests/lib)
#   4. runs it in JNEXT (tests/lib/jnext.sh, FRAMES frames; with AUDIO_LOG=1
#      in test.conf, JNEXT also writes the run's audio writes to audio.csv;
#      plus the test.conf's JNEXT_ARGS options, e.g. --tape-realtime)
#   5. extracts the .pos blocks, compares the captures of every <id>.scr case
#      (scrcmp.pl), runs POSTCHECK (<program dir>/<POSTCHECK> <variant>
#      <target> <run dir>, printing CASE lines), and accounts the run
#      (testlib.sh tl_account)
#
# Environment:
#   ONLY=prog,...     only these programs (with UPDATE_REFS=1: case IDs)
#   FULL=1            the full matrix (every pair of VARIANTS)
#   SHARD=i/n         only one pair in n (testlib.sh, tl_shard)
#   UPDATE_REFS=1     reference update (make test-update-refs ONLY=<id>,...):
#                     runs every pair of VARIANTS that lists one of the named
#                     cases (U-x-nn or U-x-nn.scr) and, before scrcmp.pl,
#                     writes each capture <name>.scr (and its .pos) of those
#                     cases to the reference the 3.2 lookup resolves; a shared
#                     reference (<name>.scr, or none yet) only from the first
#                     pair that runs the case. POSTCHECK sees UPDATE_REFS and
#                     updates its own references.
#   BUILD_ONLY=1      steps 1-2 only (stage, build, build checks), leaving each
#                     run directory for a later NOBUILD=1 run: for the builds
#                     in the pinned container (TEST-PLAN.md 9); exits non-zero
#                     if a build failed (unless B-01 is XFAIL-listed for that
#                     pair), no accounting
#   NOBUILD=1         steps 3-5 only, on the run directories of an earlier
#                     BUILD_ONLY=1 run as they are (no source check, unlike
#                     tier I); a failed or missing build is CASE B-01 FAIL
#   JNEXT, JNEXT_SD_CARD, JNEXT_SD_SHA256, JNEXT_VERSION, JNEXT_TIMEOUT:
#                     see tests/lib/jnext.sh
#
# Usage (from anywhere): tests/lib/run-units.sh  (or make test-units)

set -euo pipefail

cd "$(dirname "$0")/../.."
. tests/lib/testlib.sh

UNITS=tests/units
RESULTS=tests/results
FULL=${FULL:-0}
ONLY=${ONLY:-}
UPDATE_REFS=${UPDATE_REFS:-0}
BUILD_ONLY=${BUILD_ONLY:-0}
NOBUILD=${NOBUILD:-0}

rc=0
n_built=0
n_build_failed=0

# programs to run, and with UPDATE_REFS the case IDs to update
declare -A update_ids=()
programs=()
if [ "$UPDATE_REFS" = 1 ]; then
    [ -n "$ONLY" ] || { tl_err "UPDATE_REFS=1 needs ONLY=<case-id>,..."; exit 1; }
    for id in ${ONLY//,/ }; do
        id=${id%.scr}
        if ! [[ "$id" =~ ^U-(.+)-[0-9]+ ]]; then
            tl_err "not a tier U case ID: '$id'"; exit 1
        fi
        p=${BASH_REMATCH[1]}
        [ -f "$UNITS/$p/test.conf" ] || { tl_err "no program '$p' for case '$id'"; exit 1; }
        update_ids[$id]=1
        [[ " ${programs[*]} " == *" $p "* ]] || programs+=("$p")
    done
elif [ -n "$ONLY" ]; then
    for p in ${ONLY//,/ }; do
        [ -f "$UNITS/$p/test.conf" ] || { tl_err "no program '$p' (tests/units/$p/test.conf)"; exit 1; }
        programs+=("$p")
    done
else
    for d in "$UNITS"/*/; do
        p=$(basename "$d")
        [ "$p" = common ] && continue
        [ -f "$d/test.conf" ] || { tl_err "$d has no test.conf"; rc=1; continue; }
        programs+=("$p")
    done
fi
[ ${#programs[@]} -gt 0 ] || { tl_err "no tier U programs to run"; exit 1; }

# tu_ref_base <ref dir> <name> <variant> <target-dashed>
# The reference the 3.2 lookup resolves for capture <name>, without the .scr
# extension; empty if none exists.
tu_ref_base() {
    local b
    for b in "$2@$3@$4" "$2@$3" "$2@$4" "$2"; do
        if [ -f "$1/$b.scr" ]; then echo "$1/$b"; return; fi
    done
}

# tu_update_refs <program dir> <variant> <target-dashed> <run dir> <case>
# Writes the captures of one .scr case to their references (UPDATE_REFS=1).
declare -A shared_written=()
tu_update_refs() {
    local pdir="$1" v="$2" td="$3" dir="$4" id="$5" f name base
    mkdir -p "$pdir/ref"
    for f in "$dir/$id.scr" "$dir/$id".[0-9]*.scr; do
        [ -f "$f" ] || continue
        name=$(basename "$f" .scr)
        base=$(tu_ref_base "$pdir/ref" "$name" "$v" "$td")
        if [ -z "$base" ] || [ "$base" = "$pdir/ref/$name" ]; then
            # shared reference: written by the first pair that runs the case
            [ -z "${shared_written[$pdir/$name]-}" ] || continue
            shared_written[$pdir/$name]=1
            base="$pdir/ref/$name"
        fi
        cp "$f" "$base.scr"
        if [ -f "$dir/$name.pos" ]; then cp "$dir/$name.pos" "$base.pos"; else rm -f "$base.pos"; fi
        echo "UPDATED $base.scr (from $v@$td)"
    done
}

# tu_build <program> <variant> <target> <run dir>: steps 1-2 into the (empty)
# run directory; B-01 in build.cases says whether the build failed (called
# outside any condition, so that set -e still applies in it)
tu_build() {
    local prog="$1" v="$2" t="$3" dir="$4"
    local zx="${t%%:*}" status=0 b_status=0 f id t0 t_build

    # stage and build (B-01)
    t0=$SECONDS
    if ! tests/lib/stage.sh "$prog" "$v" "$t" "$dir/game" >"$dir/build.log" 2>&1; then
        echo "CASE B-01 FAIL staging failed, see $dir/build.log" >"$dir/build.cases"
        return
    fi
    LANG=C make clean build target_game="$dir/game" RAGE1_DEBUG=1 >>"$dir/build.log" 2>&1 || b_status=$?
    t_build=$((SECONDS - t0))
    if [ "$b_status" -ne 0 ]; then
        echo "CASE B-01 FAIL make exit $b_status, see $dir/build.log" >"$dir/build.cases"
    else
        # the build must be for the requested target: a staging error must not
        # turn four targets into four runs of the same build
        id=""
        for f in "ZX_TARGET_$zx" "SPRITE_ENGINE_${t#*:}"; do
            grep -qx "#define BUILD_FEATURE_${f^^}" build/generated/features.h || id="$id BUILD_FEATURE_${f^^}"
        done
        if [ -n "$id" ]; then
            echo "CASE B-01 FAIL not defined:$id: not a $t build" >"$dir/build.cases"
        fi
    fi
    if [ -s "$dir/build.cases" ]; then
        echo "build ${t_build}s (failed)"
        return
    fi
    echo "CASE B-01 PASS" >"$dir/build.cases"

    # build artifacts, laid out as buildcheck.pl -d reads them
    mkdir -p "$dir/engine/src" "$dir/build"
    cp "game-zx$zx.tap" main.map "$dir/"
    cp -r build/generated "$dir/build/"
    cp engine/src/memory.c.lis engine/src/interrupts.c.lis "$dir/engine/src/"
    if [ -f engine/banked_code/banked_code.map ]; then
        mkdir -p "$dir/engine/banked_code"
        cp engine/banked_code/banked_code.bin engine/banked_code/banked_code.map "$dir/engine/banked_code/"
    fi
    if ! tests/lib/offsets.sh "$zx" "$dir" >"$dir/offsets.log" 2>&1; then
        tl_err "$prog $v@$t: offsets.sh failed, see $dir/offsets.log"
        rc=1
    fi
    # B-24 reads the build's C listings where the build left them (-i .)
    perl tests/lib/buildcheck.pl -d "$dir" -i . -u -l "$dir/build.log" >>"$dir/build.cases" 2>&1 || status=$?
    if [ "$status" -gt 1 ]; then
        tl_err "$prog $v@$t: buildcheck.pl exit $status (see $dir/build.cases)"
        rc=1
    fi
    echo "build ${t_build}s"
}

# tu_run <program> <variant> <target>: one variant@target, accounted
tu_run() {
    local prog="$1" v="$2" t="$3"
    local pdir="$UNITS/$prog" td="${t/:/-}" zx="${t%%:*}"
    local dir="$RESULTS/$prog/$v@$td" status=0 jds f id
    local t0 t_run
    local -a jdspp_args=() extra=()

    echo "===== $prog $v@$t"
    if [ "$NOBUILD" = 1 ]; then
        # the run directory as an earlier BUILD_ONLY=1 run left it
        if [ ! -s "$dir/build.cases" ]; then
            mkdir -p "$dir"
            echo "CASE B-01 FAIL NOBUILD=1: no build in $dir (run BUILD_ONLY=1 first)" >"$dir/build.cases"
        fi
        dir=$(realpath "$dir")
        if grep -q '^CASE B-01 FAIL' "$dir/build.cases"; then
            tl_account "$v" "$t" - "$dir" "$dir/build.cases"
            return
        fi
    else
        rm -rf "$dir"
        mkdir -p "$dir"
        dir=$(realpath "$dir")
        tu_build "$prog" "$v" "$t" "$dir"
        if grep -q '^CASE B-01 FAIL' "$dir/build.cases"; then
            if [ "$BUILD_ONLY" = 1 ]; then
                n_build_failed=$((n_build_failed + 1))
                # a build failure XFAIL-listed for this pair is accounted by
                # the NOBUILD=1 run (XFAIL, or XPASS once it builds)
                tl_xfail_issue B-01 "$v" "$t" >/dev/null || rc=1
            else
                tl_account "$v" "$t" - "$dir" "$dir/build.cases"
            fi
            return
        fi
        n_built=$((n_built + 1))
        [ "$BUILD_ONLY" = 1 ] && return
    fi

    # script
    jds="$pdir/test.jds"
    if [ -f "$pdir/variants/$v/test.jds" ]; then jds="$pdir/variants/$v/test.jds"; fi
    jdspp_args=(--target "$zx" --map "$dir/main.map" --offsets "$dir/offsets.c.lis"
                --isr-lis "$dir/engine/src/interrupts.c.lis" --guards u
                -I "$pdir" -I tests/lib -o "$dir/test.jds.out")
    if [ "$zx" = 128 ]; then
        jdspp_args+=(--banked-map "$dir/engine/banked_code/banked_code.map"
                     --bank-bins "$dir/build/generated/bank_bins.cfg")
        for f in "$dir"/build/generated/codesets/codeset_*.map; do
            [ -f "$f" ] || continue
            f=$(basename "$f" .map)
            jdspp_args+=(--codeset-map "${f#codeset_}=$dir/build/generated/codesets/$f.map")
        done
    fi

    # run
    t0=$SECONDS
    status=0
    jnext_extra=()
    if [ "$AUDIO_LOG" = 1 ]; then
        rm -f "$dir/audio.csv"
        jnext_extra=(--audio-log "$dir/audio.csv")
    fi
    if perl tests/lib/jdspp.pl "${jdspp_args[@]}" "$jds" >"$dir/jdspp.log" 2>&1; then
        # harness options first: a JNEXT_ARGS option cannot take one as its value
        # shellcheck disable=SC2086  # JNEXT_ARGS is a list of options
        tests/lib/jnext.sh --out "$dir" --machine "${zx}k" --tap "$dir/game-zx$zx.tap" \
            --map "$dir/main.map" --script "$dir/test.jds.out" --frames "$FRAMES" \
            -- "${jnext_extra[@]}" $JNEXT_ARGS >>"$dir/jnext.log" 2>&1 || status=$?
    else
        cat "$dir/jdspp.log" >&2
        tl_err "$prog $v@$t: jdspp.pl failed, the program was not run"
        status=-
    fi
    t_run=$((SECONDS - t0))
    echo "run ${t_run}s, jnext exit $status"

    # host-side cases
    extra=("$dir/build.cases")
    if [ "$status" != - ]; then
        tl_pos_extract "$dir/run.log" "$dir" || { tl_err "$prog $v@$t: bad POS blocks in run.log"; rc=1; }
        : >"$dir/scr.cases"
        for id in $(tl_conf_cases "$v" "$t"); do
            [[ "$id" == *.scr ]] || continue
            id=${id%.scr}
            if [ "$UPDATE_REFS" = 1 ] && [ -n "${update_ids[$id]-}" ]; then
                tu_update_refs "$pdir" "$v" "$td" "$dir" "$id"
            fi
            perl tests/lib/scrcmp.pl --case "$id" --run-dir "$dir" --ref-dir "$pdir/ref" \
                --variant "$v" --target "$t" >>"$dir/scr.cases" 2>&1 || {
                tl_err "$prog $v@$t: scrcmp.pl failed for $id"; rc=1; }
        done
        extra+=("$dir/scr.cases")
        if [ -n "${POSTCHECK:-}" ]; then
            UPDATE_REFS=$UPDATE_REFS "$pdir/$POSTCHECK" "$v" "$t" "$dir" >"$dir/postcheck.cases" 2>&1 || {
                tl_err "$prog $v@$t: POSTCHECK $POSTCHECK exit $?"; rc=1; }
            extra+=("$dir/postcheck.cases")
        fi
    fi
    tl_account "$v" "$t" "$status" "$dir" "${extra[@]}"
}

# tu_lists_update_case <variant> <target>: the pair runs a case to update
tu_lists_update_case() {
    local id
    for id in $(tl_conf_cases "$1" "$2"); do
        [ -n "${update_ids[${id%.scr}]-}" ] && return 0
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
        if [ "$UPDATE_REFS" = 1 ] && ! tu_lists_update_case "$v" "$t"; then continue; fi
        tl_shard || continue
        tu_run "$prog" "$v" "$t" </dev/null
    done < <(tl_conf_pairs "$pairs_full")
done

if [ "$BUILD_ONLY" = 1 ]; then
    echo "BUILD_ONLY: $n_built build(s) ok, $n_build_failed failed"
    exit $rc
fi

tl_summary || rc=1
exit $rc
