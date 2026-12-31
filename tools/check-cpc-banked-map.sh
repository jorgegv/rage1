#!/bin/bash
#
# check-cpc-banked-map.sh: checks a cpc-banked (CPC 6128) link map against
# memory map S (etc/rage1-config.yml, memory_map.cpc-banked and
# banking.cpc-banked; doc/obsolete/MULTIPLATFORM-PLAN.md section 5.2, task 5.4, #408)
#
# Usage: check-cpc-banked-map.sh <map> <crt_org_code> <swap_window> <bank_size> <stack_size> <dataset_base>
#
# A bank paged in at the window hides the base RAM there, so nothing the
# program uses may be linked in it.  On map S the whole program is always
# needed (codesets can call any home function, the interrupt handler runs
# while a bank is paged), so the check is on every address symbol of the map,
# not on a list as on ZX (lowmemsym.pl): each one must be in the program,
# __head .. __BSS_END_tail, which must start at crt_org_code and end by
# 0x10000; none may be in the window.  The stack top (REGISTER_SP,
# memory_map.cpc-banked.stack_top, #415) must leave stack_size bytes above
# 0x0040 (the IM 1 jump at 0x0038 and the stack's guard word just below it
# stay clear) and be at or below the dataset buffer (dataset_base).  JSP's
# tables (_jsp_ftt, _jsp_dtt, _jsp_btt, _jsp_rottbl, at JSP's own addresses:
# constants in the map) must be in the map, at or above the dataset buffer
# and below the window.  Exits 1 on any failure.

set -uo pipefail

[ $# -eq 6 ] || { echo "usage: $0 <map> <crt_org_code> <swap_window> <bank_size> <stack_size> <dataset_base>" >&2; exit 1; }
MAP="$1"
ORG=$(( $2 )); WIN=$(( $3 )); WINEND=$(( $3 + $4 )); STACK=$(( $5 )); DSBASE=$(( $6 ))

[ -f "$MAP" ] || { echo "  ERROR: no map file $MAP"; exit 1; }

# value of a map symbol ("name = $XXXX ; ..."), in decimal
sym() {
    local v
    v=$( awk -v s="$1" '$1 == s && $2 == "=" { sub( /^\$/, "", $3 ); print $3; exit }' "$MAP" )
    [ -n "$v" ] || { echo "  ERROR: no symbol $1 in $MAP" >&2; return 1; }
    echo $(( 0x$v ))
}

fail=0
err() { echo "  ERROR: $*"; fail=1; }

HEAD=$( sym __head ) || exit 1
END=$( sym __BSS_END_tail ) || exit 1
SP=$( sym REGISTER_SP ) || exit 1

[ "$HEAD" -eq "$ORG" ] || err "$( printf 'the program starts at $%04X, not at crt_org_code $%04X' "$HEAD" "$ORG" )"
# the code of the cell maps is in the program
STORE=
sym _cell_map_draw > /dev/null 2>&1 && STORE=': reduce the program size, or try SCREEN_STORE BTILE (doc/design/SCREEN-STORE.md)'
[ "$END" -le 65536 ] || err "$( printf 'the program ends at $%X, past 0xFFFF, %d bytes over%s' "$END" $(( END - 65536 )) "$STORE" )"

# every address symbol: "<name> = $<addr> ; addr, ..."
while read -r name addr; do
    a=$(( 0x$addr ))
    if [ "$a" -ge "$WIN" ] && [ "$a" -lt "$WINEND" ]; then
        err "$( printf '%s is at $%04X, inside the bank window $%04X-$%04X' "$name" "$a" "$WIN" $(( WINEND - 1 )) )"
    elif [ "$a" -lt "$HEAD" ] || [ "$a" -gt "$END" ]; then
        err "$( printf '%s is at $%04X, outside the program $%04X-$%04X' "$name" "$a" "$HEAD" $(( END - 1 )) )"
    fi
done < <( awk '$2 == "=" && $4 == ";" && $5 == "addr," { sub( /^\$/, "", $3 ); print $1, $3 }' "$MAP" )

[ "$SP" -le "$DSBASE" ] || err "$( printf 'the stack top $%04X is above the dataset buffer $%04X' "$SP" "$DSBASE" )"
[ "$SP" -ge $(( 0x0040 + STACK )) ] || err "$( printf 'the stack top $%04X leaves less than %d bytes above $0040' "$SP" "$STACK" )"

for t in _jsp_ftt _jsp_dtt _jsp_btt _jsp_rottbl; do
    A=$( sym "$t" ) || { fail=1; continue; }
    { [ "$A" -ge "$DSBASE" ] && [ "$A" -lt "$WIN" ]; } \
        || err "$( printf '%s is at $%04X, not between the dataset buffer $%04X and the bank window $%04X' "$t" "$A" "$DSBASE" "$WIN" )"
done

[ "$fail" -eq 0 ] || exit 1
printf '  OK: program $%04X-$%04X, %d bytes free; nothing in the bank window $%04X-$%04X; stack $%04X down, below the dataset buffer $%04X\n' \
    "$HEAD" $(( END - 1 )) $(( 65536 - END )) "$WIN" $(( WINEND - 1 )) "$SP" "$DSBASE"
