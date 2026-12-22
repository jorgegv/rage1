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

# tests/lib/cap32.sh - Caprice32 runner for tier C (doc/testing/TEST-PLAN.md §7a)
#
# Boots a CPC disc (or tape, --cdt) in Caprice32 (cap32), headless, runs a
# program from it and saves the machine state a fixed number of emulated
# frames later:
#
#   cap32.sh --dsk <file.dsk> --out <dir> --frames <N> [--run <NAME>] [--model <n>]
#            [--keys "<frame>:<text> ..."]
#   cap32.sh --cdt <file.cdt> --out <dir> --frames <N> [--model <n>]
#            [--keys "<frame>:<text> ..."]
#   cap32.sh --sna <file.sna> --out <dir> --frames <N> [--model <n>]
#            [--keys "<frame>:<text> ..."]
#
#   --cdt FILE  boot from this tape instead of a disc (#380): the machine has
#               no disc ROM on the 464 (a 464 without a disc drive) and its
#               own AMSDOS on the 664 and 6128, where |TAPE is typed first;
#               then RUN" (the first file on the tape), Return, cap32's PLAY
#               (CAP32_TAPEPLAY) and Return for the firmware's "Press PLAY
#               then any key:".  --frames counts from that Return; it must
#               cover the whole load (the tape plays at 2000 baud in emulated
#               time: about 250 frames per KB); --run does not apply
#   --sna FILE  start from this snapshot instead of booting (#482: tier C's
#               SYNC): nothing is typed before the keys; --frames and the
#               --keys frames count from the start, whose first 50 frames
#               are cap32's boot wait, so a key is at frame 50 or later;
#               --run does not apply
#   --frames N  frames after the RUN command is typed; a multiple of 50, at
#               least 100
#   --run NAME  the AMSDOS file to RUN (default GAME; z88dk writes it with
#               an empty extension, so the command is RUN"NAME.)
#   --model n   cap32's system.model: 0 = CPC 464 (default), 1 = 664, 2 = 6128;
#               the RAM size is 64K on the 464 and 664, 128K on the 6128
#   --keys "F:TEXT ..."  scripted input (#365): TEXT typed at frame F after
#               the RUN command, each step in turn; F a multiple of 50, in
#               increasing order, at most N - 50; TEXT lower-case letters
#               and digits.  cap32 holds each key down for about 2 frames
#               and up for about 2, so a step of k keys delays the rest of
#               the run (and the snapshot) by about 4*k frames
#
# Writes <dir>/run.sna (the machine snapshot: registers, gate array, CRTC and
# RAM), <dir>/shot.png (cap32's screenshot 50 frames before the snapshot,
# for people: nothing compares it) and <dir>/cap32.log.  Exit status: 0 both
# files written, 1 any failure (message on stderr).
#
# Everything is driven by cap32's own command queue (-a, its "autocmd"): it
# types RUN"NAME. after cap32's boot delay, waits with CAP32_DELAY (one
# boot_time, 50 frames, each) up to 50 frames before the end, then
# CAP32_SCRNSHOT, one more CAP32_DELAY, the snapshot command and CAP32_EXIT
# (the screenshot comes first: cap32 writes a message on its screen after
# each of the two, which would show in a later screenshot).  The queue is consumed in emulated frames, and
# cap32 runs at unlimited speed (system.limit_speed=0, sound off), so the
# point of the snapshot does not depend on the host's speed or load.
#
# cap32 runs in a private Xvfb, never on the user's screen: WAYLAND_DISPLAY
# is removed from its environment and SDL is forced onto X11.  The display
# is CAP32_DISPLAY (default :94); if it is in use the run fails (it is never
# taken over).  CAP32DIR is the Caprice32 install (default
# ~/src/cpc/caprice32: cap32 and cap32.cfg, whose rom and resource paths are
# used; every setting the run depends on is overridden with -O, and so is
# video.scr_fps: the template config of the CI image shows the FPS on the
# screenshot, #271).
# CAP32_TIMEOUT (default 120, 600 with --cdt) bounds the run in seconds.

set -euo pipefail

DSK= CDT= SNA= OUT= FRAMES= RUN=GAME MODEL=0 KEYS=
while [ $# -gt 0 ]; do
    case "$1" in
        --dsk) DSK="$2"; shift 2 ;;
        --cdt) CDT="$2"; shift 2 ;;
        --sna) SNA="$2"; shift 2 ;;
        --out) OUT="$2"; shift 2 ;;
        --frames) FRAMES="$2"; shift 2 ;;
        --run) RUN="$2"; shift 2 ;;
        --model) MODEL="$2"; shift 2 ;;
        --keys) KEYS="$2"; shift 2 ;;
        *) echo "cap32.sh: unknown argument '$1'" >&2; exit 1 ;;
    esac
done

die() { echo "cap32.sh: $*" >&2; exit 1; }

[ -n "$DSK$CDT$SNA" ] && [ -n "$OUT" ] && [ -n "$FRAMES" ] || die "usage: cap32.sh --dsk <file.dsk>|--cdt <file.cdt>|--sna <file.sna> --out <dir> --frames <N> [--run <NAME>] [--model <n>]"
n=0
for m in "$DSK" "$CDT" "$SNA"; do [ -z "$m" ] || n=$(( n + 1 )); done
[ "$n" -eq 1 ] || die "give only one of --dsk, --cdt and --sna"
[[ "$FRAMES" =~ ^[0-9]+$ ]] && [ "$FRAMES" -ge 100 ] && [ $(( FRAMES % 50 )) -eq 0 ] || die "--frames must be a multiple of 50, at least 100: '$FRAMES'"
case "$MODEL" in 0|1) RAM=64 ;; 2) RAM=128 ;; *) die "--model must be 0, 1 or 2: '$MODEL'" ;; esac
if [ -n "$CDT" ]; then
    [ -f "$CDT" ] || die "no tape image $CDT"
    MEDIA=$CDT
    # no disc ROM on the 464 (cap32's DEFAULT slot 7 is empty there); the
    # 664 and 6128 have AMSDOS built in, and are switched to the tape
    ROM7=DEFAULT
    TAPE_CMD=
    [ "$MODEL" = 0 ] || TAPE_CMD=$'|tape\n'
elif [ -n "$SNA" ]; then
    [ -f "$SNA" ] || die "no snapshot $SNA"
    MEDIA=$SNA
    ROM7=amsdos.rom
else
    [ -f "$DSK" ] || die "no disc image $DSK"
    MEDIA=$DSK
    ROM7=amsdos.rom
fi

CAP32DIR="${CAP32DIR:-$HOME/src/cpc/caprice32}"
DISP="${CAP32_DISPLAY:-:94}"
# a tape load takes minutes of emulated time (#380)
TIMEOUT="${CAP32_TIMEOUT:-$( [ -n "$CDT" ] && echo 600 || echo 120 )}"
for f in "$CAP32DIR/cap32" "$CAP32DIR/cap32.cfg"; do
    [ -e "$f" ] || die "missing $f (set CAP32DIR to the Caprice32 install)"
done
for bin in Xvfb xdotool timeout; do
    command -v "$bin" >/dev/null || die "missing tool: $bin"
done

mkdir -p "$OUT"
OUT=$(realpath "$OUT")
rm -rf "$OUT/snap" "$OUT/sdump" "$OUT/run.sna" "$OUT/shot.png"
mkdir -p "$OUT/snap" "$OUT/sdump"

# a display in use (its lock file exists) is never taken over
[ ! -e "/tmp/.X${DISP#:}-lock" ] || die "display $DISP is in use (/tmp/.X${DISP#:}-lock): set CAP32_DISPLAY to a free one"

XVFB_PID= CAP_PID=
# waits for both to end, so that the display is free when this script ends
cleanup() {
    [ -z "$CAP_PID" ] || { kill "$CAP_PID" 2>/dev/null; wait "$CAP_PID" 2>/dev/null; } || true
    [ -z "$XVFB_PID" ] || { kill "$XVFB_PID" 2>/dev/null; wait "$XVFB_PID" 2>/dev/null; } || true
}
trap cleanup EXIT

env -u WAYLAND_DISPLAY Xvfb "$DISP" -screen 0 1024x768x24 -nolisten tcp >"$OUT/xvfb.log" 2>&1 &
XVFB_PID=$!
up=
for _ in $(seq 1 50); do
    if env -u WAYLAND_DISPLAY DISPLAY="$DISP" xdotool getdisplaygeometry >/dev/null 2>&1; then up=1; break; fi
    kill -0 "$XVFB_PID" 2>/dev/null || break
    sleep 0.1
done
[ -n "$up" ] || die "Xvfb did not start on $DISP, see $OUT/xvfb.log"

# the command queue: RUN"NAME. and Return, then the delays (50 frames each).
# cap32 has no CAP32_SNAPSHOT keyword for -a, so the snapshot command is
# written as cap32 encodes its commands: \f and the command's number in
# CAP32_KEYS (src/keyboard.h; CAP32_SNAPSHOT is 13, a carriage return)
# --keys: each step's delays up to its frame, then its text
delay() { [ "$1" -le 0 ] || printf 'CAP32_DELAY%.0s' $(seq 1 "$1"); }
# --sna: the boot wait is the first 50 frames
at=0 steps=
[ -z "$SNA" ] || at=50
for step in $KEYS; do
    [[ "$step" =~ ^([0-9]+):([a-z0-9]+)$ ]] || die "--keys: bad step '$step' (F:TEXT, TEXT lower-case letters and digits)"
    f=${BASH_REMATCH[1]}
    { [ $(( f % 50 )) -eq 0 ] && [ "$f" -ge "$at" ] && [ "$f" -le $(( FRAMES - 50 )) ]; } \
        || die "--keys: frame $f must be a multiple of 50, in increasing order, at most $(( FRAMES - 50 ))"
    steps+="$(delay $(( (f - at) / 50 )))${BASH_REMATCH[2]}"
    at=$f
done
delays="$steps$(delay $(( (FRAMES - 50 - at) / 50 )))"
if [ -n "$CDT" ]; then
    cmd=$(printf '%srun"\nCAP32_TAPEPLAY\n%sCAP32_SCRNSHOTCAP32_DELAY\f\rCAP32_EXIT' "$TAPE_CMD" "$delays")
elif [ -n "$SNA" ]; then
    cmd=$(printf '%sCAP32_SCRNSHOTCAP32_DELAY\f\rCAP32_EXIT' "$delays")
else
    cmd=$(printf 'run"%s.\n%sCAP32_SCRNSHOTCAP32_DELAY\f\rCAP32_EXIT' "$RUN" "$delays")
fi

status=0
env -u WAYLAND_DISPLAY DISPLAY="$DISP" SDL_VIDEODRIVER=x11 SDL_AUDIODRIVER=dummy \
    timeout "$TIMEOUT" "$CAP32DIR/cap32" -c "$CAP32DIR/cap32.cfg" \
    -O system.model="$MODEL" -O system.ram_size="$RAM" -O rom.slot07="$ROM7" \
    -O system.limit_speed=0 -O system.boot_time=50 -O system.auto_pause=0 \
    -O sound.enabled=0 -O video.scr_fps=0 -O file.snap_path="$OUT/snap" -O file.sdump_dir="$OUT/sdump" \
    -a "$cmd" "$(realpath "$MEDIA")" >"$OUT/cap32.log" 2>&1 &
CAP_PID=$!
wait "$CAP_PID" || status=$?
CAP_PID=
[ "$status" -ne 124 ] || die "cap32 did not finish in ${TIMEOUT}s, see $OUT/cap32.log"
[ "$status" -eq 0 ] || die "cap32 exit $status, see $OUT/cap32.log"

shopt -s nullglob
sna=( "$OUT"/snap/*.sna )
png=( "$OUT"/sdump/*.png )
shopt -u nullglob
[ "${#sna[@]}" -eq 1 ] || die "expected one snapshot in $OUT/snap, found ${#sna[@]}; see $OUT/cap32.log"
[ "${#png[@]}" -eq 1 ] || die "expected one screenshot in $OUT/sdump, found ${#png[@]}; see $OUT/cap32.log"
mv "${sna[0]}" "$OUT/run.sna"
mv "${png[0]}" "$OUT/shot.png"
rmdir "$OUT/snap" "$OUT/sdump"
