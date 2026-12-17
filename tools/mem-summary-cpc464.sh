#!/bin/bash
#
# Memory usage report — cpc464 (cpc-flat, JSP), memory map F2 (the default, #367) or F1 (#340).
# Platform specific: the Makefile 'mem' target selects this script for a
# cpc464 build. Do NOT add detection logic here.
#
# The map is etc/rage1-config.yml, memory_map.cpc-flat: the program from
# crt_org_code, free RAM up to load_limit or the stack, whichever is lower,
# then (noload) RAM the loaded image cannot reach, which only the stack can
# use, the stack down from REGISTER_SP (main.map), JSP's tables from
# REGISTER_SP to 0xBFFF, the screen at 0xC000.
# A build without JSP (games/cpc-hello) has no REGISTER_SP: z88dk's +cpc
# startup then leaves the stack where the firmware put it, just below 0xC000
# (__register_sp = -1, TAR__register_sp in z88dk's cpc_crt0.asm), so the RAM
# from load_limit up is the firmware's and AMSDOS's, with that stack (#377).

MAIN_MAP=main.map

# ansi color sequences
RED='\e[41m\e[37;1m'
GREEN='\e[42m\e[37;1m'
RESET='\e[0m'

# value of a map symbol, in decimal; empty if the map does not have it
function sym {
	local v=$( awk -v s="$1" '$1 == s && $2 == "=" { sub( /^\$/, "", $3 ); print $3; exit }' "$MAIN_MAP" )
	[ -z "$v" ] || printf "%d" "0x$v"
}
# value of a memory_map.cpc-flat key, in decimal
function cfg {
	printf "%d" "$( perl -MYAML -e 'print YAML::LoadFile("etc/rage1-config.yml")->{"memory_map"}{"cpc-flat"}{$ARGV[0]}' "$1" )"
}

START=$( sym __head )
CODE_START=$( sym __CODE_head )
DATA_START=$( sym __DATA_head )
BSS_START=$( sym __BSS_head )
END=$( sym __BSS_END_tail )
JSP_START=$( sym REGISTER_SP )
STACK_SIZE=$( cfg stack_size )
LOAD_LIMIT=$( cfg load_limit )
JSP_END=$(( 0xC000 ))
if [ -n "$JSP_START" ]; then
	STACK_START=$(( JSP_START - STACK_SIZE ))
	TOP=$(( LOAD_LIMIT < STACK_START ? LOAD_LIMIT : STACK_START ))
else
	TOP=$LOAD_LIMIT
fi

echo
echo -e "${GREEN}    MEMORY USAGE REPORT (CPC 464)    ${RESET}"
echo

# map F2 (the default, #367) has the code from 0x0200, F1 from 0x1200
# (make ... CPC_CRT_ORG_CODE=0x1200)
case $START in
	$(( 0x1200 )) ) MAP=F1 ;;
	$(( 0x0200 )) ) MAP=F2 ;;
	* ) MAP=$( printf 'F1 with the code from $%04x' "$START" ) ;;
esac
echo "64K RAM, map $MAP"
printf "  %-12s  %-5s  %-5s  %5s\n" SECTION START END SIZE
row() { printf "  %-12s  \$%04x  \$%04x  %5d\n" "$1" "$2" $(( $3 - 1 )) $(( $3 - $2 )); }
row startup $START $CODE_START
row code $CODE_START $DATA_START
row data $DATA_START $BSS_START
row bss $BSS_START $END
row free $END $TOP
if [ -n "$JSP_START" ]; then
	[ $TOP -lt $STACK_START ] && row noload $TOP $STACK_START
	row stack $STACK_START $JSP_START
	row jspdata $JSP_START $JSP_END
else
	row firmware $TOP $JSP_END
	echo "  (no JSP: the stack is the firmware's, down from \$c000)"
fi
echo

printf "$GREEN  PROGRAM (loaded image)     %6d  $RESET\n" $(( END - START ))
printf "$RED  FREE                       %6d  $RESET\n" $(( TOP - END ))
echo
