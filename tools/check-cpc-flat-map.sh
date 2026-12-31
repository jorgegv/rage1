#!/bin/bash
#
# check-cpc-flat-map.sh: checks a cpc-flat link map against its memory map
# (etc/rage1-config.yml, memory_map.cpc-flat: map F3, #382: the code from
# 0x0100, #367, #456, and JSP's tables packed for the game's mode, #369; map
# F1, #340, is the same with the code from 0x1200)
#
# Usage: check-cpc-flat-map.sh <map> <crt_org_code> <load_limit> <low_stack_size>
#
# The program, __head .. __BSS_END_tail (code, data and bss), must start at
# crt_org_code; the image AMSDOS loads, __head .. __BSS_head (code and data:
# the bss is not loaded, the startup clears it, #457), must end at or below
# load_limit; the bss may go on past it, up to JSP's tables (_jsp_ftt,
# _jsp_dtt, _jsp_btt, _jsp_rottbl, at JSP's own addresses), which must be in
# the map: every CPC game has JSP (#405).  The stack is below the program
# (#456, #459): its top, REGISTER_SP in the map, must be at or below
# crt_org_code and leave low_stack_size bytes above 0x0040 (the IM 1 jump
# at 0x0038 and the stack's guard word just below it).  Exits 1 on any
# failure.

set -uo pipefail

[ $# -eq 4 ] || { echo "usage: $0 <map> <crt_org_code> <load_limit> <low_stack_size>" >&2; exit 1; }
MAP="$1"
ORG=$(( $2 )); LIMIT=$(( $3 )); STACK=$(( $4 ))

[ -f "$MAP" ] || { echo "  ERROR: no map file $MAP"; exit 1; }

# value of a map symbol ("name = $XXXX ; ..."), in decimal
sym() {
    local v
    v=$( awk -v s="$1" '$1 == s && $2 == "=" { sub( /^\$/, "", $3 ); print $3; exit }' "$MAP" )
    [ -n "$v" ] || { echo "  ERROR: no symbol $1 in $MAP" >&2; return 1; }
    echo $(( 0x$v ))
}

# the scenery is in the program: it may be smaller stored the other way
OTHER=CELLMAP
grep -q '^_cell_map_draw ' "$MAP" && OTHER=BTILE
HINT=": reduce the program size, or try SCREEN_STORE $OTHER (doc/design/SCREEN-STORE.md)"

fail=0
err() { echo "  ERROR: $*"; fail=1; }

HEAD=$( sym __head ) || exit 1
IMG=$( sym __BSS_head ) || exit 1
END=$( sym __BSS_END_tail ) || exit 1

[ "$HEAD" -eq "$ORG" ] || err "$( printf 'the program starts at $%04X, not at crt_org_code $%04X' "$HEAD" "$ORG" )"
[ "$IMG" -le "$LIMIT" ] || err "$( printf 'the loaded image ends at $%04X, past load_limit $%04X: %d bytes too many' "$IMG" "$LIMIT" $(( IMG - LIMIT )) )$HINT"

SP=$( sym REGISTER_SP ) || exit 1
LOW=
for t in _jsp_ftt _jsp_dtt _jsp_btt _jsp_rottbl; do
    A=$( sym "$t" ) || { fail=1; continue; }
    [ -n "$LOW" ] && [ "$LOW" -le "$A" ] || LOW=$A
done
[ "$SP" -le "$ORG" ] || err "$( printf 'the stack top $%04X is above crt_org_code $%04X: the stack must be below the program' "$SP" "$ORG" )"
[ "$SP" -ge $(( 0x0040 + STACK )) ] || err "$( printf 'the stack top $%04X leaves less than %d bytes above $0040' "$SP" "$STACK" )"
[ -z "$LOW" ] || [ "$END" -le "$LOW" ] || err "$( printf "the program ends at \$%04X, inside JSP's tables, which start at \$%04X: %d bytes too many" "$END" "$LOW" $(( END - LOW )) )$HINT"

[ "$fail" -eq 0 ] || exit 1
# the room the program can still grow into: until its image reaches
# load_limit or its bss reaches JSP's tables, whichever comes first
FREE=$(( LIMIT - IMG < LOW - END ? LIMIT - IMG : LOW - END ))
printf '  OK: program $%04X-$%04X, image to $%04X, %d bytes free (load_limit $%04X; bss up to $%04X; stack $%04X down, %d bytes kept)\n' \
    "$HEAD" $(( END - 1 )) $(( IMG - 1 )) "$FREE" "$LIMIT" "$LOW" "$SP" "$STACK"
