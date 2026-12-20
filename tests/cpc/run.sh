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

# tests/cpc/run.sh - tier C runner: CPC games in Caprice32
# (doc/testing/TEST-PLAN.md §7a)
#
# Runs the scenarios under tests/cpc/<game>-<platform>-<scenario>/ (test ID
# C-<game>-<platform>-<scenario>).  Each is built as shipped (RAGE1_DEBUG
# forced off) in the shared build/ with "make build target_game=<GAME>
# PLATFORM=<PLATFORM> [MAKEVARS]" (or TARGET instead of build), booted from
# its game.dsk in Caprice32 (tests/lib/cap32.sh: RUN"GAME., then FRAMES
# emulated frames, on a CPC 464, or a 6128 for cpc6128) and its
# screen compared with the reference (tests/lib/cpcscr.pl).  test.conf keys
# (tests/lib/testlib.sh, tl_conf_load):
#
#   GAME=games/<name>   the game
#   PLATFORM=<name>     the CPC platform it is built for: cpc464 (run on a
#                       CPC 464) or cpc6128 (run on a CPC 6128, #408)
#   TARGET=<target>     optional: the make target that builds it (default
#                       build)
#   MAKEVARS="..."      optional: more make variables for the build, e.g.
#                       CPC_CRT_ORG_CODE=0x1200 (memory map F1, #367)
#   FRAMES=N            emulated frames after RUN"GAME. (a multiple of 50,
#                       at least 100)
#   MEDIA=tape          optional (#380): boot from the build's game.cdt
#                       instead of its game.dsk (tests/lib/cap32.sh --cdt:
#                       RUN" from the tape, on a CPC 464 without a disc
#                       drive, or a 6128 after |TAPE); FRAMES counts from
#                       the PLAY and must cover the whole load.  Run only
#                       with CPC_TAPE=1 (#437), else each of its CASES is
#                       a SKIP, with no build and no Caprice32 run
#   KEYS="F:TEXT ..."   optional: scripted input, TEXT typed at frame F
#                       (tests/lib/cap32.sh --keys; #365)
#   CASES="..."         <ID> (built, booted and both ROMs off in the
#                       snapshot: the game owns the machine, it did not
#                       fall back to BASIC) and <ID>.scr (the screen state,
#                       mode, inks, CRTC registers and screen RAM, equal to
#                       ref/<ID>.cpcscr)
#   XFAIL               as in tier I
#   FIRMWARE=1          the snapshot is taken while code run by the BASIC
#                       loader still runs, with the firmware (a SUB, #364):
#                       <ID> does not check that both ROMs are off
#   PSG_FRAMES=N        optional (#427): a second run of the same disc with
#                       the same KEYS, its snapshot N frames after RUN"GAME.
#                       (N > FRAMES), in <out>/psg/; the case <ID>.psg (list
#                       it in CASES) passes if the PSG's tone, noise, volume
#                       and envelope registers (R0-R6, R8-R13: not the mixer
#                       R7 nor the I/O ports R14-R15, SNA offset 0x5B) differ
#                       between the two snapshots: the music plays
#   PSG_REGS="..."      optional (#429): the case <ID>.psgregs (list it in
#                       CASES) passes if each PSG register in the snapshot
#                       (SNA offset 0x5B: R0-R15) is in its range; entries
#                       R<n>[&<mask>]=<min>[-<max>], decimal, e.g. R10=1-15
#                       or R7&4=0 (a sound effect playing, on a game without
#                       music)
#   TEXT="R C I P T"    optional (#447): the case <ID>.text (list it in
#                       CASES) passes if the text T is on the screen from
#                       character cell R, C (screen cells of the mode, from
#                       the CRTC start) in the ROM font, one font pixel per
#                       screen pixel, set ones in pen I, clear ones in pen P
#                       (tests/lib/cpcscr.pl -t; the font of the run's ROM,
#                       CAP32DIR/rom/cpc464.rom or cpc6128.rom)
#
# ref/<ID>.png is cap32's screenshot of the reference run (50 frames before
# the snapshot), for people reviewing a reference: nothing compares it.
# Scenarios run in directory order; one with the GAME, PLATFORM and
# MAKEVARS of the one before it reuses that one's disc and tape images
# instead of building again.
# Each run leaves its files in tests/results/cpc/<ID>/ (build.log, game.dsk,
# game.cdt, run.sna, got.cpcscr, shot.png, cap32.log;
# psg/ for PSG_FRAMES).
#
# Environment:
#   ONLY=C-x,C-y   run only these tests
#   CPC_TAPE=1     also run the MEDIA=tape scenarios (#437): about 2.5 min
#                  each.  The .cdt is only a container, the game is tested
#                  from disc: they cover the tape loading paths only, and
#                  run nightly (test-full) or when a change touches the tape
#                  path (CPC loaders, loadertool.pl's tape output, the
#                  game.cdt Makefile rules)
#   CPC_PLATFORM=cpc464|cpc6128  run only the scenarios of this PLATFORM
#   CPC_MEDIA=disc|tape          run only the disc (no MEDIA) or only the
#                  tape (MEDIA=tape) scenarios; the nightly tier C jobs
#                  (test-full.yaml, #445) are one shard each: CPC_PLATFORM=
#                  cpc464 CPC_MEDIA=disc, CPC_PLATFORM=cpc6128 CPC_MEDIA=disc
#                  and CPC_MEDIA=tape CPC_TAPE=1 (tests/tools/T-ci-01.t
#                  checks that they run every scenario once)
#   CPC_LIST=1     only print the ID of each scenario that would run (after
#                  ONLY, CPC_PLATFORM, CPC_MEDIA and CPC_TAPE), one a line:
#                  no build, no Caprice32
#   UPDATE_REFS=1  copy each run's screen state and screenshot into ref/,
#                  replacing the old ones, when the run got that far
#                  (make test-update-refs ONLY=...); review before committing
#   CAP32DIR, CAP32_DISPLAY, CAP32_TIMEOUT: see tests/lib/cap32.sh
#
# Usage (from the repository root): tests/cpc/run.sh  (or make test-cpc)

set -euo pipefail

cd "$(dirname "$0")/../.."
. tests/lib/testlib.sh

TESTS=tests/cpc
RESULTS=tests/results/cpc
ONLY=${ONLY:-}
UPDATE_REFS=${UPDATE_REFS:-0}
CPC_TAPE=${CPC_TAPE:-0}
CPC_PLATFORM=${CPC_PLATFORM:-}
CPC_MEDIA=${CPC_MEDIA:-}
CPC_LIST=${CPC_LIST:-0}
case "$CPC_MEDIA" in
    ""|disc|tape) ;;
    *) tl_err "CPC_MEDIA must be disc or tape: '$CPC_MEDIA'"; exit 1 ;;
esac

# the PSG registers R0-R6 and R8-R13 of a snapshot (SNA offset 0x5B: R0-R15),
# for PSG_FRAMES
psg_regs() { od -An -tu1 -j91 -N14 "$1" | awk '{ $8 = ""; print }'; }

# psg_check <sna> <entry>...: the PSG_REGS check of a snapshot; prints what
# is wrong and fails
psg_check() {
    local sna=$1 e n mask lo hi v bad=""
    shift
    for e in "$@"; do
        if ! [[ "$e" =~ ^R([0-9]+)(\&([0-9]+))?=([0-9]+)(-([0-9]+))?$ ]] || [ "${BASH_REMATCH[1]}" -gt 15 ]; then
            echo "bad PSG_REGS entry '$e'"; return 1
        fi
        n=${BASH_REMATCH[1]}; mask=${BASH_REMATCH[3]:-255}; lo=${BASH_REMATCH[4]}; hi=${BASH_REMATCH[6]:-$lo}
        v=$(od -An -tu1 -j$((91 + n)) -N1 "$sna" | tr -d ' ')
        [ -n "$v" ] || { echo "cannot read R$n from $sna"; return 1; }
        v=$(( v & mask ))
        [ "$v" -ge "$lo" ] && [ "$v" -le "$hi" ] || bad="$bad R$n${BASH_REMATCH[2]}=$v (expected $lo-$hi)"
    done
    [ -z "$bad" ] || { echo "PSG registers out of range:$bad"; return 1; }
}

rc=0
n=0
built=""
built_dir=""
# what tests/lib/cap32.sh needs, checked before any build: a host without
# Caprice32 or Xvfb fails now, not after a CPC build
CAP32DIR="${CAP32DIR:-$HOME/src/cpc/caprice32}"
if [ "$CPC_LIST" != 1 ]; then
    for f in "$CAP32DIR/cap32" "$CAP32DIR/cap32.cfg"; do
        if [ ! -e "$f" ]; then tl_err "missing $f (set CAP32DIR to the Caprice32 install)"; exit 1; fi
    done
    for bin in Xvfb xdotool; do
        if ! command -v "$bin" >/dev/null; then tl_err "missing tool: $bin"; exit 1; fi
    done
fi
for id in ${ONLY//,/ }; do
    if [ ! -f "$TESTS/${id#C-}/test.conf" ]; then tl_err "ONLY: no tier C test $id"; rc=1; fi
done
for dir in "$TESTS"/*/; do
    dir=${dir%/}
    [ -f "$dir/test.conf" ] || continue
    id="C-$(basename "$dir")"
    if [ -n "$ONLY" ] && [[ ",$ONLY," != *",$id,"* ]]; then continue; fi

    unset PLATFORM MAKEVARS KEYS FIRMWARE TARGET PSG_FRAMES PSG_REGS MEDIA TEXT
    conf_ok=1
    tl_conf_load "$dir/test.conf" && [ -n "${GAME-}" ] && [ -n "${PLATFORM-}" ] && [ -n "$FRAMES" ] || conf_ok=0
    # the CPC_PLATFORM and CPC_MEDIA filters (#445); a bad test.conf is in
    # every selection, and fails there
    if [ "$conf_ok" = 1 ]; then
        [ -z "$CPC_PLATFORM" ] || [ "$PLATFORM" = "$CPC_PLATFORM" ] || continue
        if [ "${MEDIA-}" = tape ]; then [ "$CPC_MEDIA" != disc ] || continue; else [ "$CPC_MEDIA" != tape ] || continue; fi
    fi
    if [ "$CPC_LIST" = 1 ]; then
        if [ "$conf_ok" = 0 ] || [ "${MEDIA-}" != tape ] || [ "$CPC_TAPE" = 1 ]; then echo "$id"; n=$((n + 1)); fi
        continue
    fi

    n=$((n + 1))
    out="$RESULTS/$id"
    rm -rf "$out"
    mkdir -p "$out"
    cases="$out/run.cases"
    : >"$cases"
    echo "===== $id"

    if [ "$conf_ok" = 0 ]; then
        tl_err "$dir/test.conf: GAME, PLATFORM and FRAMES are required"
        echo "CASE $id FAIL bad test.conf" >"$cases"
        tl_account "" "" - "$out" "$cases"
        continue
    fi

    # a tape scenario runs only with CPC_TAPE=1 (#437): its cases are SKIP
    if [ "${MEDIA-}" = tape ] && [ "$CPC_TAPE" != 1 ]; then
        for c in $(tl_conf_cases "" ""); do
            tl_verdict SKIP "$c" "$(basename "$out")" "MEDIA=tape: set CPC_TAPE=1 to run it"
        done
        continue
    fi

    # consecutive scenarios of one game, platform and MAKEVARS share its
    # build: the disc and tape images of the first are reused
    key="$GAME|$PLATFORM|${MAKEVARS-}|${TARGET-}"
    model=0
    [ "$PLATFORM" != cpc6128 ] || model=2
    # the medium booted: the disc, or the tape (MEDIA=tape, #380)
    if [ "${MEDIA-}" = tape ]; then media=game.cdt; else media=game.dsk; fi
    built_ok=0
    if [ "$key" = "$built" ] && cp "$built_dir/game.dsk" "$out/" &&
            { [ ! -e "$built_dir/game.cdt" ] || cp "$built_dir/game.cdt" "$out/"; }; then
        echo "the build of $GAME for $PLATFORM${MAKEVARS:+ with $MAKEVARS} reused: $built_dir" >"$out/build.log"
        built_ok=1
    # a game.cdt of an earlier build (make clean leaves it) must not pass
    # for this one's
    elif ! rm -f game.cdt || ! env -u RAGE1_DEBUG -u MAKEFLAGS -u MFLAGS -u MAKELEVEL LANG=C \
            make -s RAGE1_DEBUG= "${TARGET:-build}" target_game="$GAME" PLATFORM="$PLATFORM" ${MAKEVARS-} >"$out/build.log" 2>&1; then
        echo "CASE $id FAIL make build failed, see $out/build.log" >>"$cases"
    elif ! cp game.dsk "$out/game.dsk"; then
        echo "CASE $id FAIL the build left no game.dsk" >>"$cases"
    else
        [ ! -e game.cdt ] || cp game.cdt "$out/game.cdt"
        built_ok=1
    fi
    if [ "$built_ok" = 1 ]; then built="$key"; built_dir="$out"; else built=""; fi
    if [ "$built_ok" = 1 ] && [ ! -e "$out/$media" ]; then
        echo "CASE $id FAIL the build left no $media" >>"$cases"
        built_ok=0
    fi
    if [ "$media" = game.cdt ]; then media_arg=(--cdt "$out/game.cdt"); else media_arg=(--dsk "$out/game.dsk"); fi

    if [ "$built_ok" = 0 ]; then
        :
    elif ! tests/lib/cap32.sh "${media_arg[@]}" --out "$out" --frames "$FRAMES" --model "$model" ${KEYS:+--keys "$KEYS"} >"$out/cap32.err" 2>&1; then
        echo "CASE $id FAIL Caprice32 run failed: $(tr '\n' ' ' <"$out/cap32.err")" >>"$cases"
    elif ! perl tests/lib/cpcscr.pl "$out/run.sna" "$out/got.cpcscr" 2>"$out/cpcscr.err"; then
        echo "CASE $id FAIL cannot read the snapshot: $(tr '\n' ' ' <"$out/cpcscr.err")" >>"$cases"
    else
        # gate array ROM/mode register, SNA offset 0x40: bit 2 set = lower
        # ROM off, bit 3 set = upper ROM off
        rom=$(od -An -tu1 -j64 -N1 "$out/run.sna" | tr -d ' ')
        if [ "${FIRMWARE-}" = 1 ]; then
            echo "CASE $id PASS" >>"$cases"
        elif [ $(( rom & 12 )) -ne 12 ]; then
            echo "CASE $id FAIL a ROM is enabled in the snapshot (gate array ROM/mode register $rom): the game does not own the machine" >>"$cases"
        else
            echo "CASE $id PASS" >>"$cases"
        fi
        ref="$dir/ref/$id.cpcscr"
        if [ "$UPDATE_REFS" = 1 ]; then
            mkdir -p "$dir/ref"
            cp "$out/got.cpcscr" "$ref"
            cp "$out/shot.png" "$dir/ref/$id.png"
            echo "updated $ref and $dir/ref/$id.png: review before committing"
        fi
        status=0
        diff=$(perl tests/lib/cpcscr.pl -c "$ref" "$out/got.cpcscr" 2>&1) || status=$?
        if [ "$status" -eq 0 ]; then
            echo "CASE $id.scr PASS"
        elif [ "$status" -eq 1 ]; then
            echo "CASE $id.scr FAIL $(printf '%s' "$diff" | tr '\n' ';') see $out/shot.png and $dir/ref/$id.png"
        else
            echo "CASE $id.scr FAIL $(printf '%s' "$diff" | tr '\n' ' ')"
        fi >>"$cases"
        if [ -n "${PSG_FRAMES-}" ]; then
            if ! [[ "$PSG_FRAMES" =~ ^[0-9]+$ ]] || [ "$PSG_FRAMES" -le "$FRAMES" ]; then
                echo "CASE $id.psg FAIL PSG_FRAMES must be a number above FRAMES ($FRAMES): '$PSG_FRAMES'"
            elif ! tests/lib/cap32.sh "${media_arg[@]}" --out "$out/psg" --frames "$PSG_FRAMES" --model "$model" ${KEYS:+--keys "$KEYS"} >"$out/psg.err" 2>&1; then
                echo "CASE $id.psg FAIL the second Caprice32 run failed: $(tr '\n' ' ' <"$out/psg.err")"
            else
                regs=$(psg_regs "$out/run.sna")
                regs2=$(psg_regs "$out/psg/run.sna")
                if [ -n "$regs" ] && [ "$regs" != "$regs2" ]; then
                    echo "CASE $id.psg PASS"
                else
                    echo "CASE $id.psg FAIL the PSG registers R0-R6, R8-R13 are the same at frames $FRAMES and $PSG_FRAMES ($regs): no music"
                fi
            fi >>"$cases"
        fi
        if [ -n "${PSG_REGS-}" ]; then
            # shellcheck disable=SC2086 # the entries, one word each
            if msg=$(psg_check "$out/run.sna" $PSG_REGS); then
                echo "CASE $id.psgregs PASS"
            else
                echo "CASE $id.psgregs FAIL $msg"
            fi >>"$cases"
        fi
        if [ -n "${TEXT-}" ]; then
            if [ "$model" = 2 ]; then font_rom=cpc6128.rom; else font_rom=cpc464.rom; fi
            read -r t_row t_col t_ink t_paper t_text <<<"$TEXT"
            status=0
            msg=$(perl tests/lib/cpcscr.pl -t "$out/got.cpcscr" "$CAP32DIR/rom/$font_rom" "$t_row" "$t_col" "$t_ink" "$t_paper" "$t_text" 2>&1) || status=$?
            if [ "$status" -eq 0 ]; then
                echo "CASE $id.text PASS"
            else
                echo "CASE $id.text FAIL $(printf '%s' "$msg" | tr '\n' ' ')"
            fi >>"$cases"
        fi
    fi
    tl_account "" "" - "$out" "$cases"
done

if [ "$n" -eq 0 ]; then
    tl_err "no tier C test selected${ONLY:+ by ONLY=$ONLY}${CPC_PLATFORM:+ CPC_PLATFORM=$CPC_PLATFORM}${CPC_MEDIA:+ CPC_MEDIA=$CPC_MEDIA}"
    exit 1
fi
[ "$CPC_LIST" != 1 ] || exit $rc
tl_summary || rc=1
exit $rc
