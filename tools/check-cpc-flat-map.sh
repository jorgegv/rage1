#!/bin/bash
#
# check-cpc-flat-map.sh: checks a cpc-flat link map against its memory map
# (etc/rage1-config.yml, memory_map.cpc_flat: map F2, #367; #340)
#
# Usage: check-cpc-flat-map.sh <map> <crt_org_code> <stack_size> <load_limit>
#
# The program, __head .. __BSS_END_tail (code, data and bss: the image
# AMSDOS loads), must start at crt_org_code, end below load_limit, and leave
# stack_size bytes below the stack top, REGISTER_SP in the map (the start of
# JSP's data block, #369).  JSP's tables (_jsp_ftt, _jsp_dtt, _jsp_btt,
# _jsp_rottbl, at JSP's own addresses) must not be below the stack top.
# A build without JSP (no REGISTER_SP and none of those tables: cpc-hello,
# #374) keeps the firmware's stack, so only its start and load_limit are
# checked.  Exits 1 on any failure.

set -uo pipefail

[ $# -eq 4 ] || { echo "usage: $0 <map> <crt_org_code> <stack_size> <load_limit>" >&2; exit 1; }
MAP="$1"
ORG=$(( $2 )); STACK=$(( $3 )); LIMIT=$(( $4 ))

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

[ "$HEAD" -eq "$ORG" ] || err "$( printf 'the program starts at $%04X, not at crt_org_code $%04X' "$HEAD" "$ORG" )"
[ "$END" -le "$LIMIT" ] || err "$( printf 'the program ends at $%04X, past load_limit $%04X' "$END" "$LIMIT" )"

if ! JSP=$( sym REGISTER_SP 2>/dev/null ); then
    for t in _jsp_ftt _jsp_dtt _jsp_btt _jsp_rottbl; do
        sym "$t" >/dev/null 2>&1 && err "no symbol REGISTER_SP (the stack top) in $MAP, but JSP's $t is there"
    done
    [ "$fail" -eq 0 ] || exit 1
    printf '  OK: program $%04X-$%04X, %d bytes free below load_limit $%04X (no JSP: the firmware stack)\n' \
        "$HEAD" $(( END - 1 )) $(( LIMIT - END )) "$LIMIT"
    exit 0
fi
[ "$END" -le $(( JSP - STACK )) ] || err "$( printf 'the program ends at $%04X, inside the %d bytes of stack below $%04X' "$END" "$STACK" "$JSP" )"
for t in _jsp_ftt _jsp_dtt _jsp_btt _jsp_rottbl; do
    A=$( sym "$t" ) || { fail=1; continue; }
    [ "$A" -ge "$JSP" ] || err "$( printf '%s is at $%04X, below the stack top $%04X' "$t" "$A" "$JSP" )"
done

[ "$fail" -eq 0 ] || exit 1
TOP=$(( JSP - STACK < LIMIT ? JSP - STACK : LIMIT ))
printf '  OK: program $%04X-$%04X, %d bytes free below $%04X (load_limit $%04X; stack $%04X down, %d bytes kept)\n' \
    "$HEAD" $(( END - 1 )) $(( TOP - END )) "$TOP" "$LIMIT" "$JSP" "$STACK"
