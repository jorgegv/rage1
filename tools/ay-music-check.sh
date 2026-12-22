#!/bin/bash
#
# tools/ay-music-check.sh (#359)
#
# Check that the Arkos2 player built for the CPC plays a song as the ZX build
# does. Two checks:
#
#   PERIODS  the note period table of each build is the one of its PSG clock:
#            period(n) = round(clock / (16 * f(n))), f(n) = 440 * 2^((n-57)/12)
#            for the 128 notes from C-0; the clock is 1773400 Hz on the
#            Spectrum and 1000000 Hz on the CPC
#   WRITES   with the same periods (the CPC run gets the Spectrum table copied
#            over its own before PLY_AKG_INIT), the AY register writes of both
#            builds, frame by frame, are the same: the CPC output path (PPI)
#            writes what the Spectrum one writes
#
# The song data is the same on both machines (.aks -> .asm is target-agnostic).
# Its pitch effects (slides, vibrato) are period offsets, not notes, so they
# are not scaled with the clock: on the CPC they are about 1.77 times wider than
# on the Spectrum. Neither check covers that; it is how the AT2 player works.
#
# Usage: tools/ay-music-check.sh [-n <frames>] [-s <subsong>] <song.asm> [<cpc-song.asm>]
#   <song.asm>      an Arkos2 song in RAGE1's asm form (one public label, the
#                   song; e.g. games/default/game_data/music/music1.asm, or a
#                   game's build/generated/tracker_song_*.asm)
#   <cpc-song.asm>  the song the CPC build plays (default: the same song); a
#                   different one is for testing this tool
#   -n <frames>     frames to play (default 1000, 20 s)
#   -s <subsong>    subsong (default 0, as DEFAULT_SUBSONG)
# Environment:
#   AY_MUSIC_CHECK_DIR     work directory (default: a temporary one, removed)
#   AY_MUSIC_CHECK_ZX_PLAYER, AY_MUSIC_CHECK_CPC_PLAYER
#                          the player asm of each machine (default: z88dk's,
#                          the one RAGE1 links; for testing)
#
# How: one harness program per machine, z88dk's player for it (#398: the
# sources of its library, libsrc/target/zx/sound/ay/asm_arkos_zx_smc.asm and
# libsrc/target/cpc/psg/asm_arkos_cpc_smc.asm, of the z88dk of ZCCCFG or of
# z88dk-z80asm), assembled with the song at 0x4000; it calls
# PLY_AKG_INIT and then PLY_AKG_PLAY once per frame. Each runs under
# z88dk-ticks -trace, and tools/aytrace.pl decodes the OUTs of the trace into
# AY register writes (Spectrum ports or CPC PPI), one line per frame (R7 bits
# 6-7 masked: the CPC player keeps bit 6 at 0). No emulator and no
# interrupts: the player is run as the ISR would run it.
#
# Output: "PERIODS: OK" and "WRITES: IDENTICAL: <n> frames, <w> register
# writes", exit 0; a failed check prints what differs, exit 1; exit 2 on
# errors.

set -u
HERE=$( cd "$( dirname "$0" )" && pwd )

usage() { sed -n '/^# Usage:/,/^# Environment:/s/^# \{0,1\}//p' "$0" | sed '$d' >&2; exit 2; }

FRAMES=1000
SUBSONG=0
while getopts 'n:s:' o; do
    case $o in
        n) FRAMES=$OPTARG ;;
        s) SUBSONG=$OPTARG ;;
        *) usage ;;
    esac
done
shift $(( OPTIND - 1 ))
[ $# -ge 1 ] && [ $# -le 2 ] || usage
ZX_SONG=$( readlink -f "$1" )
CPC_SONG=$( readlink -f "${2:-$1}" )
[[ $FRAMES =~ ^[0-9]+$ ]] && [ "$FRAMES" -ge 1 ] && [ "$FRAMES" -le 65535 ] || { echo "-n: 1..65535" >&2; exit 2; }
[[ $SUBSONG =~ ^[0-9]+$ ]] && [ "$SUBSONG" -le 255 ] || { echo "-s: 0..255" >&2; exit 2; }
for t in z88dk-z80asm z88dk-ticks; do
    command -v $t >/dev/null || { echo "$t not found" >&2; exit 2; }
done
Z88DK=${ZCCCFG:-$( dirname "$( readlink -f "$( command -v z88dk-z80asm )" )" )/../lib/config/}/../..
SPECTRUM_PLAYER=$( readlink -f "${AY_MUSIC_CHECK_ZX_PLAYER:-$Z88DK/libsrc/target/zx/sound/ay/asm_arkos_zx_smc.asm}" )
CPC_PLAYER=$( readlink -f "${AY_MUSIC_CHECK_CPC_PLAYER:-$Z88DK/libsrc/target/cpc/psg/asm_arkos_cpc_smc.asm}" )
for p in "$SPECTRUM_PLAYER" "$CPC_PLAYER"; do
    [ -f "$p" ] || { echo "no player $p" >&2; exit 2; }
done

if [ -n "${AY_MUSIC_CHECK_DIR:-}" ]; then
    WD=$AY_MUSIC_CHECK_DIR
    mkdir -p "$WD" || exit 2
else
    WD=$( mktemp -d ) || exit 2
    trap 'rm -rf "$WD"' EXIT
fi

# the 128 note periods for a PSG clock, one per line
periods() { awk -v clk=$1 'BEGIN { for ( n = 0; n < 128; n++ ) print int( clk / ( 16 * 440 * 2 ^ ( ( n - 57 ) / 12 ) ) + 0.5 ) }'; }

# map_addr <map> <label>: the hex address of label in a z80asm map
map_addr() { awk -v l="$2" '$1 == l { sub( /^\$/, "", $3 ); print $3 }' "$1"; }

# build <hw> <song.asm>: the harness binary $WD/h_<hw>_code_compiler.bin (the
# code and the song: the song section follows the code) and its map
build() {
    local hw=$1 song=$2 label copy="" player
    label=$( grep -i -m1 -E '^\s*public\s+' "$song" | awk '{print $2}' )
    [ -n "$label" ] || { echo "$song: no public label (the song)" >&2; return 2; }
    if [ "$hw" = CPC ]; then
        # WRITES: the CPC run plays the Spectrum periods
        copy="    ld hl,zx_periods
    ld de,PLY_AKG_PERIODTABLE
    ld bc,256
    ldir"
    fi
    player=${hw}_PLAYER
    cat > "$WD/h_$hw.asm" <<EOF
extern $label
section code_compiler
org 0x4000
    di
    ld sp,0x3ff0
$copy
    ld hl,$label
    ld a,$SUBSONG
    call PLY_AKG_INIT
    ld bc,$FRAMES
frame:
    push bc
    call PLY_AKG_PLAY
    pop bc
    dec bc
    ld a,b
    or c
    jr nz,frame
done:
    jr done
zx_periods:
$( periods 1773400 | sed 's/^/    defw /' )
include "${!player}"
EOF
    cp "$song" "$WD/song_$hw.asm"
    ( cd "$WD" && z88dk-z80asm -b -m -o="h_$hw.bin" "h_$hw.asm" "song_$hw.asm" ) >&2 || return 2
    local l
    for l in frame done PLY_AKG_PERIODTABLE; do
        [ -n "$( map_addr "$WD/h_$hw.map" $l )" ] || { echo "$WD/h_$hw.map: no $l" >&2; return 2; }
    done
}

# table <hw>: the 128 periods of the player in the binary, one per line
table() {
    local off=$(( 0x$( map_addr "$WD/h_$1.map" PLY_AKG_PERIODTABLE ) - 0x4000 ))
    od -A n -t u2 -v -j $off -N 256 --endian=little "$WD/h_$1_code_compiler.bin" | tr -s ' ' '\n' | grep -v '^$'
}

# trace <hw>: the writes, one line per frame, on stdout
trace() {
    local hw=$1 map="$WD/h_$1.map"
    z88dk-ticks -trace -l 0x4000 -end "$( map_addr "$map" done )" "$WD/h_${hw}_code_compiler.bin" \
        | "$HERE/aytrace.pl" -h "$( [ "$hw" = CPC ] && echo cpc || echo zx )" -f "$( map_addr "$map" frame )"
}

build SPECTRUM "$ZX_SONG" || exit 2
build CPC "$CPC_SONG" || exit 2

rc=0
bad=""
diff -q <( table SPECTRUM ) <( periods 1773400 ) >/dev/null || bad="$bad Spectrum (1773400 Hz)"
diff -q <( table CPC ) <( periods 1000000 ) >/dev/null || bad="$bad CPC (1000000 Hz)"
if [ -z "$bad" ]; then
    echo "PERIODS: OK"
else
    echo "PERIODS: WRONG note period table for the PSG clock:$bad; first notes: Spectrum $( table SPECTRUM | head -3 | xargs ), CPC $( table CPC | head -3 | xargs )"
    rc=1
fi

trace SPECTRUM > "$WD/zx.txt" || exit 2
trace CPC > "$WD/cpc.txt" || exit 2
n=$( wc -l < "$WD/zx.txt" )
# the frame cut: the PLAY of each frame; the last loop pass ends at done
[ "$n" -eq "$FRAMES" ] && [ "$( wc -l < "$WD/cpc.txt" )" -eq "$FRAMES" ] || {
    echo "ERROR: expected $FRAMES frames, ZX $n, CPC $( wc -l < "$WD/cpc.txt" )" >&2; exit 2; }
w=$( awk '{ n += NF - 1 } END { print n }' "$WD/zx.txt" )
[ "$w" -gt 0 ] || { echo "ERROR: no AY register writes in the ZX run" >&2; exit 2; }
if cmp -s "$WD/zx.txt" "$WD/cpc.txt"; then
    echo "WRITES: IDENTICAL: $n frames, $w register writes"
else
    echo "WRITES: DIFFERS: first differing frames (< ZX, > CPC):"
    diff "$WD/zx.txt" "$WD/cpc.txt" | head -20
    rc=1
fi
exit $rc
