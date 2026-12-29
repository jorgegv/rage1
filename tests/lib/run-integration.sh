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

# tests/lib/run-integration.sh - tier I runner (doc/testing/TEST-PLAN.md §3.10, §7)
#
# Runs the scenarios under tests/integration/<game>-<scenario>/ (test ID
# I-<game>-<scenario>), each against a game of games/ built as shipped (no
# RAGE1_DEBUG: the runner's builds force it off, whatever the environment or
# the calling make's command line say). test.conf keys (tests/lib/testlib.sh, tl_conf_load):
#
#   GAME=games/<name>   the game; built with "make build-<name>"
#   PLATFORM=zx48|zx128 optional (#462): the game built for this platform with
#                       "make build target_game=games/<name> PLATFORM=<p>",
#                       through its <p>/ overlay when it is not the platform
#                       the game declares; not with RELEASE=1
#   MAKEVARS="..."      optional: more make variables for the build ("make build
#                       target_game=games/<name> <MAKEVARS>"), without spaces
#                       in their values; not with RELEASE=1
#   RELEASE=0|1         1: built from a copy without its DEBUG_AREA line
#   FRAMES=N            JNEXT exit bound
#   CASES="..."         cases the run must report; a case <id>.scr is the
#                       screen comparison of the captures <id>.scr / <id>.<n>.scr
#                       with ref/, made by tests/lib/scrcmp.pl after the run,
#                       unless the script reported it itself (an in-guest
#                       XFAIL or SKIP, when a probe saw the run blocked, §3.3)
#   XFAIL, MUTATES      as in tier U (§3.2, §3.3)
#   POSTCHECK=script    optional, in the scenario directory; run after the run
#                       as "script <run-dir>" from the repository root, with
#                       TEST_DIR, SHARED_DIR and UPDATE_REFS in the environment;
#                       prints CASE lines (e.g. trace.ev against a reference)
#   SHARED=<name>       optional: tests/integration/shared/<name>/, searched for
#                       #include after the scenario directory (parity pairs)
#   AUDIO_LOG=0|1       1: JNEXT also writes the run's audio writes to
#                       audio.csv in the run directory (--audio-log), for a
#                       POSTCHECK with tests/lib/audiocmp.pl (§3.8)
#
# Build cache (§3.10): each game (and each release copy) is built at most once
# per run, into tests/results/integration/<game>[@release|@<platform>][@<MAKEVARS>]/: the TAP,
# main.map, build/generated/, engine/banked_code/banked_code.{bin,map},
# engine/src/{memory,interrupts}.c.lis (paths relative to the repository root),
# offsets.c.lis (tests/lib/offsets.sh) and build.log. A cache is
# reused across runs while its key matches: src.key, the SHA-256 of every
# tracked or untracked, not ignored, file the build reads (engine, lib, tools,
# etc, external/jsp, top-level Makefiles and .inc files, the game directory,
# tests/lib/offsets.*) plus the RELEASE flag and TI_CACHE_FORMAT; and
# toolchain, the zcc version line.
#
# The script is preprocessed by tests/lib/jdspp.pl (--guards i, --offsets, the
# build's maps; -I scenario dir, SHARED dir, tests/lib, run dir) and run by
# tests/lib/jnext.sh in tests/results/integration/<test ID>/, which also gets
# endgame.jds (generated: the game's GAME_END / GAME_OVER functions, included
# by tests/lib/tier-i.jds), trace.ev (the run's EV lines) and the <name>.pos
# files of the captures.
#
# Environment:
#   ONLY=I-x,I-y   run only these tests
#   UPDATE_REFS=1  copy each run's captures (and .pos) of the <id>.scr cases
#                  into ref/, replacing the old ones, when JNEXT exited 0
#                  (make test-update-refs ONLY=...); review before committing
#   BUILD_ONLY=1   build (or reuse) the caches of the selected tests and stop:
#                  for a build in the pinned container (§9)
#   NOBUILD=1      never build: use the caches as they are if their src.key
#                  matches, whatever toolchain made them (a cache made in the
#                  container, used on a host with JNEXT); fail otherwise
#   JNEXT, JNEXT_SD_CARD, JNEXT_SD_SHA256, JNEXT_VERSION: see tests/lib/jnext.sh
#
# Usage (from the repository root): tests/lib/run-integration.sh  (or make test-integration)

set -euo pipefail

cd "$(dirname "$0")/../.."
. tests/lib/testlib.sh

TESTS=tests/integration
TI_CACHE=
TI_BUILD_ERR=
# part of every cache key: bump it when the way the runner builds changes, so
# that older caches are rebuilt (2: RAGE1_DEBUG forced off)
TI_CACHE_FORMAT=2
RESULTS=tests/results/integration
ONLY=${ONLY-}
UPDATE_REFS=${UPDATE_REFS:-0}
BUILD_ONLY=${BUILD_ONLY:-0}
NOBUILD=${NOBUILD:-0}

rc=0
declare -A ti_built=()      # cache tag -> ok | fail, for this run

# ti_make <args...>: make for the runner's builds, games as shipped: RAGE1_DEBUG
# (Makefile.common) forced off, and no MAKEFLAGS from a calling make, which
# would carry its command-line variables (e.g. "make test-integration
# RAGE1_DEBUG=1") into this one
ti_make() {
    env -u RAGE1_DEBUG -u MAKEFLAGS -u MFLAGS -u MAKELEVEL LANG=C make RAGE1_DEBUG= "$@"
}

# ti_fail <message>: a build error of ti_build; kept for the B-01 line
ti_fail() {
    TI_BUILD_ERR="$*"
    tl_err "$*"
    return 1
}

# ti_toolchain: the zcc version line (empty without zcc)
ti_toolchain() {
    { zcc 2>&1 || true; } | grep -m1 -E '^zcc ' || true
}

# ti_src_key <game> <release> [<platform> [<makevars>]]: SHA-256 of the build's inputs (a
# symlink to a directory, e.g. engine/loader48 -> loader-zx48, is left out: its
# target is listed itself); returns 1 if
# git cannot list them or a listed file cannot be read (e.g. a tracked file
# deleted from disk)
ti_src_key() {
    local game="$1" release="$2" platform="${3-}" makevars="${4-}" a b
    a=$(git ls-files -z -co --exclude-standard -- engine lib tools etc Makefile Makefile.common \
            Makefile-48 Makefile-128 Makefile-zx48 Makefile-zx128 'zpragma*.inc' mmap-zx.inc "$game" tests/lib/offsets.c tests/lib/offsets.sh |
        sort -z | perl -0 -ne 'chomp; print "$_\0" unless -l && -d' | xargs -0 -r sha256sum) || return 1
    b=$(git -C external/jsp ls-files -z -co --exclude-standard |
        sort -z | (cd external/jsp && xargs -0 -r sha256sum)) || return 1
    printf 'format=%s game=%s release=%s%s\n%s\n%s\n' "$TI_CACHE_FORMAT" "$game" "$release" \
            "${platform:+ platform=$platform}${makevars:+ makevars=$makevars}" "$a" "$b" |
        sha256sum | cut -d' ' -f1
}

# ti_target <game dir>: 48 or 128, as the Makefiles read it: the first
# PLATFORM line (zx48 or zx128; nothing for another platform), else the first
# ZX_TARGET line (the legacy alias)
ti_target() {
    local p
    p=$(grep -hE '^[[:space:]]*PLATFORM[[:space:]]+[A-Za-z0-9_]+[[:space:]]*$' "$1"/game_data/game_config/*.gdata 2>/dev/null |
        head -1 | awk '{print tolower($2)}') || true
    if [ -n "$p" ]; then
        case "$p" in zx48) echo 48 ;; zx128) echo 128 ;; esac
        return 0
    fi
    grep -hE 'ZX_TARGET.+(48|128)$' "$1"/game_data/game_config/*.gdata 2>/dev/null | head -1 | awk '{print $2}' || true
}

# ti_endgame <game dir> <out>: endgame.jds, the verdict points of the game's
# own GAME_END / GAME_OVER functions (§3.8): counters ev_game_end/ev_game_over
# and an EV line at each call. The function is hooked through @@sym@@ (so a
# 128K home function at 0xC000 or above gets its page filter), or
# @@codeset<N>:sym@@ when it is in a codeset. The last GAME_FUNCTION line of
# each type wins; keys are matched in any case, as datagen does.
ti_endgame() {
    local dir="$1" out="$2" type ev line name cs sym
    {
        echo "; generated by tests/lib/run-integration.sh for $dir: end-of-game verdict points"
        echo "var ev_game_end = 0"
        echo "var ev_game_over = 0"
        for type in GAME_END GAME_OVER; do
            ev=${type,,}
            line=$(grep -hiE "^[[:space:]]*GAME_FUNCTION[[:space:]].*TYPE=$type([[:space:]]|\$)" \
                       "$dir"/game_data/game_config/*.gdata | tail -1 || true)
            [ -n "$line" ] || continue
            name=$(echo "$line" | grep -oiE 'NAME=[A-Za-z0-9_]+' | cut -d= -f2)
            cs=$(echo "$line" | grep -oiE 'CODESET=[0-9]+' | cut -d= -f2 || true)
            if [ -n "$cs" ]; then sym="@@codeset$cs:$name@@"; else sym="@@$name@@"; fi
            echo "on execute $sym do set ev_$ev = ev_$ev + 1 log \"EV $ev\" end"
        done
    } > "$out"
}

# ti_build <game> <release> [<platform> [<makevars>]]: makes or reuses the cache
# and sets TI_CACHE to its directory. With <platform> (zx48 or zx128, #462) the
# game is built for it (cache <game>@<platform>), and with <makevars> with those
# make variables. Returns 1 if the build failed.
ti_build() {
    local game="$1" release="$2" platform="${3-}" makevars="${4-}" tag cache key tc gdir target status=0 t0
    tag=$game
    [ "$release" = 1 ] && tag="$game@release"
    [ -n "$platform" ] && tag="$game@$platform"
    [ -n "$makevars" ] && tag="$tag@${makevars//[^A-Za-z0-9_=]/,}"
    cache="$RESULTS/$tag"
    TI_CACHE=$cache
    if [ -n "${ti_built[$tag]-}" ]; then
        [ "${ti_built[$tag]}" = ok ]; return
    fi
    ti_built[$tag]=fail
    TI_BUILD_ERR=''

    if ! key=$(ti_src_key "games/$game" "$release" "$platform" "$makevars"); then
        ti_fail "cannot compute the source key of $tag: git ls-files failed, or a listed file is missing or unreadable"; return
    fi
    tc=$(ti_toolchain)
    if [ -f "$cache/ok" ] && [ "$(cat "$cache/src.key")" = "$key" ] &&
       { [ "$NOBUILD" = 1 ] || [ "$(cat "$cache/toolchain")" = "$tc" ]; }; then
        echo "===== build $tag: cached ($(cat "$cache/toolchain"))" >&2
        ti_built[$tag]=ok
        return 0
    fi
    if [ "$NOBUILD" = 1 ]; then
        ti_fail "NOBUILD=1: no up-to-date build of $tag in $cache"; return
    fi
    [ -n "$tc" ] || { ti_fail "zcc not found: cannot build $tag"; return; }

    echo "===== build $tag ($tc)" >&2
    t0=$(date +%s)
    rm -rf "$cache"
    mkdir -p "$cache"
    if [ "$release" = 1 ]; then
        gdir="$cache/game"
        mkdir -p "$gdir"
        cp -r "games/$game/game_data" "games/$game/game_src" "$gdir/"
        if ! grep -qE '^[[:space:]]*DEBUG_AREA[[:space:]]' "$gdir/game_data/game_config/Game.gdata"; then
            ti_fail "games/$game has no DEBUG_AREA line: the release build would equal the native one"
            return
        fi
        sed -i -E '/^[[:space:]]*DEBUG_AREA[[:space:]]/d' "$gdir/game_data/game_config/Game.gdata"
        ti_make -s build target_game="$gdir" >"$cache/build.log" 2>&1 || status=$?
    elif [ -n "$platform$makevars" ]; then
        gdir="games/$game"
        # shellcheck disable=SC2086 # MAKEVARS is a list
        ti_make -s build target_game="$gdir" ${platform:+PLATFORM="$platform"} $makevars >"$cache/build.log" 2>&1 || status=$?
    else
        gdir="games/$game"
        ti_make -s "build-$game" >"$cache/build.log" 2>&1 || status=$?
    fi
    if [ "$status" -ne 0 ]; then
        ti_fail "build of $tag failed (make exit $status), see $cache/build.log"; return
    fi
    if [ -n "$platform" ]; then target=${platform#zx}; else target=$(ti_target "$gdir"); fi
    if [ "$target" != 48 ] && [ "$target" != 128 ]; then
        ti_fail "$gdir: no PLATFORM zx48|zx128 (or ZX_TARGET 48|128) line"; return
    fi
    if ! env -u RAGE1_DEBUG -u MAKEFLAGS -u MFLAGS -u MAKELEVEL \
            tests/lib/offsets.sh "$target" "$cache" >>"$cache/build.log" 2>&1; then
        ti_fail "offsets.sh failed for $tag, see $cache/build.log"; return
    fi
    if ! { mkdir -p "$cache/build" "$cache/engine/src" "$cache/engine/banked_code" &&
           cp "game-zx$target.tap" main.map "$cache/" &&
           cp -r build/generated "$cache/build/" &&
           cp engine/src/memory.c.lis engine/src/interrupts.c.lis "$cache/engine/src/" &&
           { [ "$target" = 48 ] ||
             cp engine/banked_code/banked_code.bin engine/banked_code/banked_code.map "$cache/engine/banked_code/"; }; }; then
        ti_fail "could not copy the build of $tag into $cache"; return
    fi
    echo "$target" > "$cache/target"
    echo "$tc" > "$cache/toolchain"
    echo "$key" > "$cache/src.key"
    touch "$cache/ok"
    echo "===== build $tag: $(( $(date +%s) - t0 )) s" >&2
    ti_built[$tag]=ok
}

# ti_update_refs <test dir> <run dir> <case>: replaces the case's references
ti_update_refs() {
    local tdir="$1" run="$2" id="$3" f n=0
    mkdir -p "$tdir/ref"
    rm -f "$tdir/ref/$id.scr" "$tdir/ref/$id.pos" "$tdir/ref/$id".[0-9]*.scr "$tdir/ref/$id".[0-9]*.pos
    for f in "$run/$id.scr" "$run/$id".[0-9]*.scr; do
        [ -f "$f" ] || continue
        cp "$f" "$tdir/ref/"
        [ -f "${f%.scr}.pos" ] && cp "${f%.scr}.pos" "$tdir/ref/"
        echo "UPDATED $tdir/ref/$(basename "$f")"
        n=$((n + 1))
    done
    [ "$n" -gt 0 ] || tl_err "UPDATE_REFS: $id: no capture in $run"
}

# ti_run <test dir>: one scenario
ti_run() {
    local tdir="$1" id cache game release platform makevars target shared='' run status=0 machine c
    local -a cs_maps=() extra=() incs=()
    id="I-$(basename "$tdir")"
    run="$RESULTS/$id"
    rm -rf "$run"
    mkdir -p "$run"
    echo "===== $id"

    unset PLATFORM MAKEVARS
    if ! tl_conf_load "$tdir/test.conf"; then rc=1; return; fi
    platform=${PLATFORM-}
    makevars=${MAKEVARS-}
    unset PLATFORM MAKEVARS
    if [ -n "$platform" ] && [ "$platform" != zx48 ] && [ "$platform" != zx128 ]; then
        tl_err "$tdir/test.conf: PLATFORM must be zx48 or zx128: '$platform'"; rc=1; return
    fi
    if ! [[ "${GAME-}" =~ ^games/[A-Za-z0-9_]+$ ]] || [ ! -d "$GAME" ]; then
        tl_err "$tdir/test.conf: GAME must name a directory games/<name>: '${GAME-}'"; rc=1; return
    fi
    release=${RELEASE:-0}
    if [ "$release" != 0 ] && [ "$release" != 1 ]; then
        tl_err "$tdir/test.conf: RELEASE must be 0 or 1: '$release'"; rc=1; return
    fi
    if [ "$release" = 1 ] && [ -n "$platform$makevars" ]; then
        tl_err "$tdir/test.conf: PLATFORM and MAKEVARS cannot be used with RELEASE=1"; rc=1; return
    fi
    if [ -z "$FRAMES" ]; then tl_err "$tdir/test.conf: FRAMES is required"; rc=1; return; fi
    if [ -n "${SHARED-}" ]; then
        shared="$TESTS/shared/$SHARED"
        [ -d "$shared" ] || { tl_err "$tdir/test.conf: SHARED: no directory $shared"; rc=1; return; }
    fi
    if [ -n "$POSTCHECK" ] && [ ! -x "$tdir/$POSTCHECK" ]; then
        tl_err "$tdir/test.conf: POSTCHECK: no executable $tdir/$POSTCHECK"; rc=1; return
    fi
    game=${GAME#games/}

    if ! ti_build "$game" "$release" "$platform" "$makevars"; then
        cache=$TI_CACHE
        echo "CASE B-01 FAIL $GAME (RELEASE=$release${platform:+ PLATFORM=$platform}${makevars:+ $makevars}): $TI_BUILD_ERR" >"$run/build.cases"
        tl_account "" "" - "$run" "$run/build.cases"
        return
    fi
    cache=$TI_CACHE
    [ "$BUILD_ONLY" = 1 ] && return

    target=$(cat "$cache/target")
    machine="${target}k"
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
    if [ "$release" = 1 ]; then ti_endgame "$cache/game" "$run/endgame.jds"; else ti_endgame "$GAME" "$run/endgame.jds"; fi
    incs=(-I "$tdir")
    [ -n "$shared" ] && incs+=(-I "$shared")
    incs+=(-I tests/lib -I "$run")

    if ! perl tests/lib/jdspp.pl --target "$target" --map "$cache/main.map" --offsets "$cache/offsets.c.lis" \
            "${extra[@]}" "${cs_maps[@]}" --guards i "${incs[@]}" -o "$run/test.jds.out" "$tdir/test.jds" \
            2>"$run/jdspp.err"; then
        cat "$run/jdspp.err" >&2
        echo "CASE $id FAIL jdspp.pl: $(head -1 "$run/jdspp.err")" >"$run/jdspp.cases"
        tl_account "" "" - "$run" "$run/jdspp.cases"
        return
    fi

    local -a aud=()
    [ "$AUDIO_LOG" = 1 ] && aud=(--audio-log "$PWD/$run/audio.csv")
    tests/lib/jnext.sh --out "$run" --machine "$machine" --tap "$cache/game-zx$target.tap" --map "$cache/main.map" \
        --script "$run/test.jds.out" --frames "$FRAMES" -- "${aud[@]}" || status=$?

    tl_ev_lines "$run/run.log" "$run/magic.out" >"$run/trace.ev"
    if ! tl_pos_extract "$run/run.log" "$run"; then
        tl_err "$id: bad POS blocks in $run/run.log"; rc=1
    fi

    : >"$run/scr.cases"
    for c in $(tl_conf_cases "" ""); do
        [[ "$c" == *.scr ]] || continue
        # (grep without -q reads all its input: no SIGPIPE under pipefail)
        tl_case_lines "$run/run.log" "$run/magic.out" | cut -d' ' -f2 | grep -xF "$c" >/dev/null && continue
        if [ "$UPDATE_REFS" = 1 ]; then
            if [ "$status" = 0 ]; then
                ti_update_refs "$tdir" "$run" "${c%.scr}"
            else
                tl_err "UPDATE_REFS: $id: jnext exit $status, references of ${c%.scr} not updated"; rc=1
            fi
        fi
        perl tests/lib/scrcmp.pl --case "${c%.scr}" --run-dir "$run" --ref-dir "$tdir/ref" >>"$run/scr.cases"
    done

    : >"$run/postcheck.cases"
    if [ -n "$POSTCHECK" ]; then
        TEST_DIR="$tdir" SHARED_DIR="$shared" UPDATE_REFS="$UPDATE_REFS" \
            "$tdir/$POSTCHECK" "$run" >"$run/postcheck.cases" 2>&1 ||
            echo "CASE $id-postcheck FAIL $POSTCHECK exit $?" >>"$run/postcheck.cases"
    fi

    tl_account "" "" "$status" "$run" "$run/scr.cases" "$run/postcheck.cases"
}

# tests/perf/run.sh and tests/soak/run.sh (tier P) source this file for the build cache (ti_build): stop here
[ "${BASH_SOURCE[0]}" = "$0" ] || return 0

# the selected tests
declare -a sel=()
for d in "$TESTS"/*/; do
    d=${d%/}
    [ "$(basename "$d")" = shared ] && continue
    [ -f "$d/test.conf" ] || continue
    sel+=("$d")
done
if [ -n "$ONLY" ]; then
    declare -a want=()
    for n in ${ONLY//,/ }; do
        if [ -f "$TESTS/${n#I-}/test.conf" ] && [ "${n#I-}" != "$n" ]; then
            want+=("$TESTS/${n#I-}")
        else
            tl_err "ONLY: no tier I test $n"; rc=1
        fi
    done
    sel=("${want[@]}")
fi

for d in "${sel[@]}"; do
    ti_run "$d"
done

if [ "$BUILD_ONLY" = 1 ]; then
    for t in "${!ti_built[@]}"; do
        [ "${ti_built[$t]}" = ok ] || rc=1
    done
    echo "BUILD_ONLY: ${#ti_built[@]} build(s), $([ "$rc" = 0 ] && echo ok || echo FAILED)"
    exit $rc
fi

tl_summary || rc=1
exit $rc
