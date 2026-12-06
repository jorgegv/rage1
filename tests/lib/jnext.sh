#!/usr/bin/env bash
#
# JNEXT runner: runs one test program headless in JNEXT and leaves its
# artifacts in a run directory. It does not judge the run: its exit status is
# JNEXT's own (124 if the wall-clock timeout fired), and the CASE lines, log
# fail-safes, MUTATE check and missing-card lines are evaluated by testlib.sh
# from run.log and magic.out.
#
# Exit status 2 means JNEXT was not started (bad usage, no binary, no SD card,
# card checksum mismatch, missing input file); the JNEXT command run here only
# exits 2 if the script does `exit 2`, which tests never use.
#
# Environment:
#   JNEXT            JNEXT binary, a path or a command on PATH (default: jnext)
#   JNEXT_SD_CARD    SD-card image (default: ~/.jnext/sdcard/jnext-sdcard.img,
#                    then ~/.jnext/sdcard/cspect-next-1gb-fixed.img)
#   JNEXT_SD_SHA256  if set, the card's SHA-256 must match it
#   JNEXT_VERSION    pinned version; a different one gives a WARNING line
#   JNEXT_TIMEOUT    wall-clock guard in seconds (default 60 + frames/100)
#   JNEXT_COVERAGE   1: also record memory coverage from power-on and export it
#                    at exit as skoolkit control files into DIR/coverage/ (the
#                    P-04 report, tests/perf/coverage.pl, reads them)

set -euo pipefail

MAGIC_PORT=0xCAFF

usage() {
    cat <<EOF
usage: $0 --out DIR --machine 48k|128k --tap FILE --map FILE --script FILE
          --frames N [-- EXTRA_JNEXT_ARGS...]

Runs FILE.tap headless in JNEXT with the given map and script, stopping after
N frames at most. DIR receives run.log, magic.out (magic port 0xCAFF, line
mode), jnext.out (runner report), test-main.map, jnext/ (the run's
JNEXT_CONFIG_DIR) and whatever the script captures. Exits with JNEXT's status
(124 on wall-clock timeout, 2 if JNEXT could not be started).
EOF
}

die() { echo "jnext.sh: $*" >&2; exit 2; }

OUT='' MACHINE='' TAP='' MAP='' SCRIPT='' FRAMES=''
EXTRA=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help) usage; exit 0 ;;
        --out)     OUT="${2:-}"; shift 2 || die "--out needs a value" ;;
        --machine) MACHINE="${2:-}"; shift 2 || die "--machine needs a value" ;;
        --tap)     TAP="${2:-}"; shift 2 || die "--tap needs a value" ;;
        --map)     MAP="${2:-}"; shift 2 || die "--map needs a value" ;;
        --script)  SCRIPT="${2:-}"; shift 2 || die "--script needs a value" ;;
        --frames)  FRAMES="${2:-}"; shift 2 || die "--frames needs a value" ;;
        --)        shift; EXTRA=("$@"); break ;;
        *)         usage >&2; die "unknown argument: $1" ;;
    esac
done

[[ -n "$OUT" && -n "$MACHINE" && -n "$TAP" && -n "$MAP" && -n "$SCRIPT" && -n "$FRAMES" ]] \
    || { usage >&2; die "missing arguments"; }
[[ "$MACHINE" == 48k || "$MACHINE" == 128k ]] || die "--machine must be 48k or 128k: $MACHINE"
[[ "$FRAMES" =~ ^[1-9][0-9]*$ ]] || die "--frames must be a positive integer: $FRAMES"
TIMEOUT="${JNEXT_TIMEOUT:-$((60 + FRAMES / 100))}"
[[ "$TIMEOUT" =~ ^[1-9][0-9]*$ ]] || die "JNEXT_TIMEOUT must be a positive integer: $TIMEOUT"
for f in "$TAP" "$MAP" "$SCRIPT"; do
    [[ -f "$f" && -r "$f" ]] || die "cannot read $f"
done
TAP=$(realpath "$TAP")
MAP=$(realpath "$MAP")
SCRIPT=$(realpath "$SCRIPT")

# Binary
BIN=$(command -v "${JNEXT:-jnext}") || die "JNEXT binary not found: ${JNEXT:-jnext} (set JNEXT or put jnext on PATH)"
[[ -f "$BIN" && -x "$BIN" ]] || die "JNEXT binary is not an executable file: $BIN"
BIN=$(realpath "$BIN")

# SD card, resolved from the real ~/.jnext before JNEXT_CONFIG_DIR is relocated
if [[ -n "${JNEXT_SD_CARD:-}" ]]; then
    CARD="$JNEXT_SD_CARD"
else
    CARD=''
    for c in "$HOME/.jnext/sdcard/jnext-sdcard.img" "$HOME/.jnext/sdcard/cspect-next-1gb-fixed.img"; do
        if [[ -f "$c" ]]; then CARD="$c"; break; fi
    done
    [[ -n "$CARD" ]] || die "no SD-card image: set JNEXT_SD_CARD or provision ~/.jnext/sdcard/"
fi
[[ -f "$CARD" && -r "$CARD" && -s "$CARD" ]] || die "SD-card image missing, unreadable or empty: $CARD"
CARD=$(realpath "$CARD")
if [[ -n "${JNEXT_SD_SHA256:-}" ]]; then
    sum=$(sha256sum "$CARD" | cut -d' ' -f1)
    [[ "${sum,,}" == "${JNEXT_SD_SHA256,,}" ]] \
        || die "SD-card image $CARD has SHA-256 $sum, expected $JNEXT_SD_SHA256"
fi

# Run directory and per-run JNEXT state
mkdir -p "$OUT"
OUT=$(realpath "$OUT")
CFG="$OUT/jnext"
rm -rf "$CFG"
rm -f "$OUT/run.log" "$OUT/magic.out" "$OUT/jnext.out" "$OUT/test-main.map"
rm -rf "$OUT/coverage"
mkdir "$CFG"
echo '*' > "$CFG/.gitignore"    # never commit the card link a killed run may leave
cp "$MAP" "$OUT/test-main.map"

# Each run mounts its own hard link of the card; across filesystems the card
# itself is used (the lock lives in the per-run JNEXT_CONFIG_DIR).
CARD_LINK="$CFG/sdcard.img"
# shellcheck disable=SC2329  # invoked by the EXIT trap
cleanup() { rm -f "$CARD_LINK"; }
trap cleanup EXIT
if ln "$CARD" "$CARD_LINK" 2>/dev/null; then
    RUN_CARD="$CARD_LINK"
else
    RUN_CARD="$CARD"
fi

report() { echo "$*" | tee -a "$OUT/jnext.out"; }

VERSION=$(env -u WAYLAND_DISPLAY QT_QPA_PLATFORM=offscreen JNEXT_CONFIG_DIR="$CFG" \
    timeout -k 5 10 "$BIN" --version 2>/dev/null | sed -n 's/^jnext \([0-9][^ ]*\).*/\1/p' | tail -n 1) || true
[[ -n "$VERSION" ]] || die "$BIN --version printed no jnext version"
report "JNEXT binary: $BIN (jnext $VERSION)"
if [[ -n "${JNEXT_VERSION:-}" && "$VERSION" != "$JNEXT_VERSION" ]]; then
    report "WARNING: jnext $VERSION is not the pinned version $JNEXT_VERSION; results may legitimately differ"
fi
report "JNEXT card: $CARD${JNEXT_SD_SHA256:+ (SHA-256 checked)}$([[ "$RUN_CARD" == "$CARD" ]] && echo ' (no hard link: shared path)')"

CMD=("$BIN" --headless --sdcard-readonly --sdcard "$RUN_CARD" --machine "$MACHINE"
     --load "$TAP" --map "$OUT/test-main.map" --script "$SCRIPT"
     --delayed-automatic-exit-frames "$FRAMES" --log-file "$OUT/run.log"
     --magic-port "$MAGIC_PORT" --magic-port-mode line "${EXTRA[@]}")
[[ "${JNEXT_COVERAGE:-0}" == 1 ]] && CMD+=(--coverage --export-skoolkit "$OUT/coverage")
report "JNEXT command: ${CMD[*]}"

# JNEXT runs in the background so that a signal to the runner reaches it
# (timeout runs in its own process group and forwards the signal).
( cd "$OUT" && exec env -u WAYLAND_DISPLAY QT_QPA_PLATFORM=offscreen JNEXT_CONFIG_DIR="$CFG" \
    timeout -k 10 "$TIMEOUT" "${CMD[@]}" 2> "$OUT/magic.out" ) &
JPID=$!
# shellcheck disable=SC2329  # invoked by the INT and TERM traps
on_signal() { kill -TERM "$JPID" 2>/dev/null || true; wait "$JPID" || true; exit "$1"; }
trap 'on_signal 130' INT
trap 'on_signal 143' TERM
STATUS=0
wait "$JPID" || STATUS=$?
trap - INT TERM

case "$STATUS" in
    0)   MEANING="clean exit" ;;
    1)   MEANING="load, script or capture error" ;;
    3)   MEANING="stop, failed assert, or frame bound reached without the verdict" ;;
    124) MEANING="wall-clock timeout (${TIMEOUT}s)" ;;
    *)   if (( STATUS > 128 )); then MEANING="killed by signal $((STATUS - 128))"; else MEANING="script exit $STATUS"; fi ;;
esac
report "JNEXT exit: $STATUS ($MEANING)"
exit "$STATUS"
