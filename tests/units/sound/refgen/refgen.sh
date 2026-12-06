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

# tests/units/sound/refgen/refgen.sh <beeper|arkos2|vortex2> <outdir>
#
# Builds the reference generator of a sound variant (refgen/<kind>.c: the
# player RAGE1 uses and the variant's songs or effects, without any RAGE1
# code) and runs it headless in JNEXT (tests/lib/jnext.sh) with an audio log.
# Leaves refgen.tap, refgen.map, run.log (AUD lines) and audio.csv in
# <outdir>; ../postcheck.pl turns them into ref/<kind>.ref with
# tests/lib/audiocmp.pl (make test-update-refs ONLY=U-sound-...).

set -euo pipefail

die() { echo "refgen.sh: $*" >&2; exit 1; }

[ $# -eq 2 ] || die "usage: $0 <beeper|arkos2|vortex2> <outdir>"
kind=$1
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../../.." && pwd)
mkdir -p "$2"
out=$(cd "$2" && pwd)
music="$here/../variants/$kind/game_data/music"

srcs=("$here/$kind.c" "$here/rg.c")
defs=(-DTEST_VARIANT_"$kind")
case "$kind" in
    beeper)  machine=48k; frames=600 ;;
    arkos2)  machine=128k; frames=6000
             srcs+=("$music/music1.asm" "$music/music2.asm" "$music/soundfx.asm")
             # FX_CHANNEL and FX_VOLUME of the variant's TRACKER line
             conf="$here/../variants/arkos2/game_config.extra"
             ch=$(sed -n 's/^\s*TRACKER\s.*FX_CHANNEL=\([0-9]*\).*/\1/p' "$conf")
             vol=$(sed -n 's/^\s*TRACKER\s.*FX_VOLUME=\([0-9]*\).*/\1/p' "$conf")
             [ -n "$ch" ] && [ -n "$vol" ] || die "no FX_CHANNEL/FX_VOLUME in $conf"
             defs+=(-DFX_CHANNEL="$ch" -DFX_VOLUME="$vol") ;;
    vortex2) machine=128k; frames=8000
             sed -e 's/^\(\s*SECTION\s\+\)code_psg/\1code_compiler/I' \
                 -e 's/^\(\s*SECTION\s\+\)data_psg/\1data_compiler/I' \
                 "$root/engine/banked_code/128/vortex2-player_asm.inc" >"$out/vortex2_player.asm"
             srcs+=("$out/vortex2_player.asm")
             # the shim datagen writes for a PT3 song (tools/datagen.pl)
             for s in game_song:music1 menu_song:music2; do
                 printf 'SECTION data_compiler\nPUBLIC _tracker_song_%s\n_tracker_song_%s:\nBINARY "%s"\n' \
                     "${s%%:*}" "${s%%:*}" "$music/${s#*:}.pt3" >"$out/${s%%:*}.asm"
                 srcs+=("$out/${s%%:*}.asm")
             done ;;
    *)       die "unknown kind: $kind" ;;
esac

# the player includes are relative to the repository root, as in the engine
cd "$root"
zcc +zx -vn -SO3 -compiler=sdcc -clib=sdcc_iy -startup=31 -I"$here" -I"$here/../game_src" "${defs[@]}" \
    "${srcs[@]}" -o "$out/refgen" -create-app -m >"$out/build.log" 2>&1 \
    || { cat "$out/build.log" >&2; die "build failed"; }

tests/lib/jnext.sh --out "$out" --machine "$machine" --tap "$out/refgen.tap" \
    --map "$out/refgen.map" --script "$here/refgen.jds" --frames "$frames" \
    -- --audio-log "$out/audio.csv" >"$out/jnext.log" 2>&1 \
    || { cat "$out/jnext.log" >&2; die "JNEXT run failed"; }
grep -q 'AUD BEGIN' "$out/run.log" || die "no AUD lines in $out/run.log"
