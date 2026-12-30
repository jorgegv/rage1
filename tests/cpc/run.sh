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
# its game-<platform>.dsk in Caprice32 (tests/lib/cap32.sh: RUN"GAME., then FRAMES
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
#   LOG='<regexp>'      optional (#516): the build's log must have a line
#                       that matches it (grep -E), or <ID> fails: something
#                       the build says it did and the screen does not show
#   FRAMES=N            emulated frames after RUN"GAME. (a multiple of 50,
#                       at least 100)
#   MEDIA=tape          optional (#380): boot from the build's .cdt instead
#                       of its .dsk (tests/lib/cap32.sh --cdt:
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
#                       <ID> does not check that both ROMs are off, nor, on a
#                       disc, that the motor of the drive is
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
#   SYNC=F              optional (#482): cut the run at frame F (a multiple
#                       of 50, at least 100 and at most FRAMES - 100): a
#                       first run stops there (in <out>/sync/), the engine's
#                       clock in its snapshot is set to zero
#                       (tests/lib/cpcsync.pl, with the build's main.map)
#                       and the rest of the run starts from that snapshot
#                       (tests/lib/cap32.sh --sna), so what the game does
#                       from F on does not depend on how long its load took.
#                       F is after the load and before the game starts (its
#                       PRNG seed is the clock); no KEYS step from F to
#                       F + 49.  Not with MEDIA=tape
#   NOSPRITES=1         optional (#482): the screen state of <ID>.scr (and
#                       of <ID>.text) is taken without the sprites: each
#                       cell of JSP's grid shows the tile of its background
#                       tile table (tests/lib/cpcscr.pl -b, with the build's
#                       main.map), so where enemies that move on their own
#                       are at the capture does not count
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
# Each run leaves its files in tests/results/cpc/<ID>/ (build.log, the disc
# and the tape, main.map, run.sna, got.cpcscr, shot.png, cap32.log;
# psg/ for PSG_FRAMES, sync/ for SYNC).
#
# Environment:
#   ONLY=C-x,C-y   run only these tests
#   CPC_TAPE=1     also run the MEDIA=tape scenarios (#437): about 2.5 min
#                  each.  The .cdt is only a container, the game is tested
#                  from disc: they cover the tape loading paths only, and
#                  run nightly (test-full) or when a change touches the tape
#                  path (CPC loaders, loadertool.pl's tape output, the
#                  cdt Makefile rules)
#   CPC_PLATFORM=cpc464|cpc6128  run only the scenarios of this PLATFORM
#   CPC_MEDIA=disc|tape          run only the disc (no MEDIA) or only the
#                  tape (MEDIA=tape) scenarios
#   SHARD=i/n      only one build in n of the selected ones, with all its
#                  scenarios (testlib.sh, tl_shard). The nightly tier C jobs
#                  (test-full.yaml, #445) use CPC_PLATFORM, CPC_MEDIA and
#                  SHARD (tests/tools/T-ci-01.t checks that they run every
#                  scenario once)
#   CPC_LIST=1     only print the ID of each scenario that would run (after
#                  ONLY, CPC_PLATFORM, CPC_MEDIA, CPC_TAPE and SHARD), one a line:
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

# sync_start <out>: the first run of a SYNC scenario (#482), up to frame
# SYNC with the KEYS steps before it, and its snapshot with the clock set
# to zero (<out>/sync/sync.sna); sets start_arg, run_keys (the steps from
# SYNC + 50 on, SYNC frames earlier) and sync_off.  On failure sets
# sync_err and returns 1
sync_start() {
    local o=$1 s pre=""
    run_keys=""
    sync_err=""
    if ! [[ "$SYNC" =~ ^[0-9]+$ ]] || ! [[ "$FRAMES" =~ ^[0-9]+$ ]] || [ $(( SYNC % 50 )) -ne 0 ] || [ "$SYNC" -lt 100 ] || [ $(( FRAMES - SYNC )) -lt 100 ]; then
        sync_err="SYNC must be a multiple of 50, at least 100 and at most FRAMES - 100: '$SYNC'"
    elif [ "${MEDIA-}" = tape ]; then
        sync_err="SYNC does not apply to MEDIA=tape"
    fi
    for s in ${KEYS-}; do
        [ -z "$sync_err" ] || break
        if ! [[ "$s" =~ ^([0-9]+): ]]; then
            sync_err="bad KEYS step '$s'"
        elif [ "${BASH_REMATCH[1]}" -lt "$SYNC" ]; then
            pre+=" $s"
        elif [ "${BASH_REMATCH[1]}" -ge $(( SYNC + 50 )) ]; then
            run_keys+=" $(( BASH_REMATCH[1] - SYNC )):${s#*:}"
        else
            sync_err="KEYS step '$s' is from SYNC ($SYNC) to SYNC + 49"
        fi
    done
    [ -z "$sync_err" ] || return 1
    if ! tests/lib/cap32.sh "${media_arg[@]}" --out "$o/sync" --frames "$SYNC" --model "$model" ${pre:+--keys "$pre"} >"$o/sync.err" 2>&1; then
        sync_err="the Caprice32 run up to SYNC failed: $(tr '\n' ' ' <"$o/sync.err")"
    elif ! perl tests/lib/cpcsync.pl "$o/sync/run.sna" "$o/main.map" "$o/sync/sync.sna" 2>"$o/sync.err"; then
        sync_err="cannot set the clock at SYNC: $(tr '\n' ' ' <"$o/sync.err")"
    fi
    [ -z "$sync_err" ] || return 1
    start_arg=(--sna "$o/sync/sync.sna")
    sync_off=$SYNC
}

rc=0
n=0
built=""
built_dir=""
shard_key=""
in_shard=1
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

    unset PLATFORM MAKEVARS LOG KEYS FIRMWARE TARGET PSG_FRAMES PSG_REGS MEDIA TEXT SYNC NOSPRITES
    conf_ok=1
    tl_conf_load "$dir/test.conf" && [ -n "${GAME-}" ] && [ -n "${PLATFORM-}" ] && [ -n "$FRAMES" ] || conf_ok=0
    # the CPC_PLATFORM and CPC_MEDIA filters (#445); a bad test.conf is in
    # every selection, and fails there
    if [ "$conf_ok" = 1 ]; then
        [ -z "$CPC_PLATFORM" ] || [ "$PLATFORM" = "$CPC_PLATFORM" ] || continue
        if [ "${MEDIA-}" = tape ]; then [ "$CPC_MEDIA" != disc ] || continue; else [ "$CPC_MEDIA" != tape ] || continue; fi
        # SHARD shares out the builds: scenarios that reuse one stay together
        if [ "$GAME|$PLATFORM|${MAKEVARS-}|${TARGET-}" != "$shard_key" ]; then
            shard_key="$GAME|$PLATFORM|${MAKEVARS-}|${TARGET-}"
            if tl_shard; then in_shard=1; else in_shard=0; fi
        fi
        [ "$in_shard" = 1 ] || continue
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
    # the medium booted: the disc, or the tape (MEDIA=tape, #380); the
    # build makes both, whatever the game's BIN_TARGET is (#532)
    dsk="game-$PLATFORM.dsk" cdt="game-$PLATFORM.cdt"
    if [ "${MEDIA-}" = tape ]; then media=$cdt; else media=$dsk; fi
    built_ok=0
    if [ "$key" = "$built" ] && cp "$built_dir/$media" "$out/" &&
            { [ ! -e "$built_dir/main.map" ] || cp "$built_dir/main.map" "$out/"; }; then
        echo "the build of $GAME for $PLATFORM${MAKEVARS:+ with $MAKEVARS} reused: $built_dir" >"$out/build.log"
        built_ok=1
    elif ! rm -f "$dsk" "$cdt" main.map || ! env -u RAGE1_DEBUG -u MAKEFLAGS -u MFLAGS -u MAKELEVEL LANG=C \
            make -s RAGE1_DEBUG= "${TARGET:-build}" target_game="$GAME" PLATFORM="$PLATFORM" BIN_TARGETS="dsk cdt" ${MAKEVARS-} >"$out/build.log" 2>&1; then
        echo "CASE $id FAIL make build failed, see $out/build.log" >>"$cases"
    else
        [ ! -e "$dsk" ] || cp "$dsk" "$out/"
        [ ! -e "$cdt" ] || cp "$cdt" "$out/"
        [ ! -e main.map ] || cp main.map "$out/main.map"
        built_ok=1
        built_log="$out/build.log"
    fi
    if [ "$built_ok" = 1 ]; then built="$key"; built_dir="$out"; else built=""; fi
    if [ "$built_ok" = 1 ] && [ ! -e "$out/$media" ]; then
        echo "CASE $id FAIL the build left no $media" >>"$cases"
        built_ok=0
    fi
    if [ "$built_ok" = 1 ] && [ -n "${LOG-}" ] && ! grep -Eq -- "$LOG" "$built_log"; then
        echo "CASE $id FAIL no line of $built_log matches $LOG" >>"$cases"
        built_ok=0
    fi
    if [ "$media" = "$cdt" ]; then media_arg=(--cdt "$out/$cdt"); else media_arg=(--dsk "$out/$dsk"); fi
    # the run starts from the medium, or from the snapshot at SYNC
    start_arg=("${media_arg[@]}") run_keys=${KEYS-} sync_off=0
    # the screen state, or without the sprites (NOSPRITES)
    scr_arg=()
    [ "${NOSPRITES-}" != 1 ] || scr_arg=(-b "$out/main.map")

    if [ "$built_ok" = 0 ]; then
        :
    elif [ -n "${SYNC-}" ] && ! sync_start "$out"; then
        echo "CASE $id FAIL $sync_err" >>"$cases"
    elif ! tests/lib/cap32.sh "${start_arg[@]}" --out "$out" --frames $(( FRAMES - sync_off )) --model "$model" ${run_keys:+--keys "$run_keys"} >"$out/cap32.err" 2>&1; then
        echo "CASE $id FAIL Caprice32 run failed: $(tr '\n' ' ' <"$out/cap32.err")" >>"$cases"
    elif ! perl tests/lib/cpcscr.pl "${scr_arg[@]}" "$out/run.sna" "$out/got.cpcscr" 2>"$out/cpcscr.err"; then
        echo "CASE $id FAIL cannot read the snapshot: $(tr '\n' ' ' <"$out/cpcscr.err")" >>"$cases"
    else
        # gate array ROM/mode register, SNA offset 0x40: bit 2 set = lower
        # ROM off, bit 3 set = upper ROM off
        rom=$(od -An -tu1 -j64 -N1 "$out/run.sna" | tr -d ' ')
        # the motor of the disc drive, SNA offset 0x9C: 0 = off
        motor=$(od -An -tu1 -j156 -N1 "$out/run.sna" | tr -d ' ')
        if [ "${FIRMWARE-}" = 1 ]; then
            echo "CASE $id PASS" >>"$cases"
        elif [ $(( rom & 12 )) -ne 12 ]; then
            echo "CASE $id FAIL a ROM is enabled in the snapshot (gate array ROM/mode register $rom): the game does not own the machine" >>"$cases"
        elif [ "$media" = "$dsk" ] && [ "$motor" != 0 ]; then
            echo "CASE $id FAIL the motor of the disc drive is on in the snapshot ($motor): the loader did not turn it off" >>"$cases"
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
            elif ! tests/lib/cap32.sh "${start_arg[@]}" --out "$out/psg" --frames $(( PSG_FRAMES - sync_off )) --model "$model" ${run_keys:+--keys "$run_keys"} >"$out/psg.err" 2>&1; then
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
