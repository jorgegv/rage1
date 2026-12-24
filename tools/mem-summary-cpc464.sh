#!/bin/bash
#
# Memory usage report — cpc464 (cpc-flat, JSP), memory map F3 (the default, #382) or F1 (#340).
# Platform specific: the Makefile 'mem' target selects this script for a
# cpc464 build. Do NOT add detection logic here.
#
# The map is etc/rage1-config.yml, memory_map.cpc-flat: the stack,
# low_stack_size bytes down from REGISTER_SP (main.map), below the program
# (#456, #459); the program from crt_org_code (the loaded image, code and
# data, to __BSS_head, then the bss, which is not loaded: the startup
# clears it, #457); the free RAM the program can grow into (until its image
# reaches load_limit or its bss JSP's tables, whichever comes first); then
# (noload) the rest of the RAM up to JSP's tables, which the program cannot
# reach because its image would pass load_limit; JSP's tables from
# _jsp_btt, their start, to 0xBFFF; the screen at 0xC000.  Every CPC game
# has JSP (#405).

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
# the engine configuration of the build (RAGE1_CONFIG_YML, Makefile.common)
CONFIG_YML=build/generated/rage1-config.yml
[ -e $CONFIG_YML ] || CONFIG_YML=etc/rage1-config.yml
# value of a memory_map.cpc-flat key, in decimal
function cfg {
	printf "%d" "$( perl -MYAML -e 'print YAML::LoadFile($ARGV[1])->{"memory_map"}{"cpc-flat"}{$ARGV[0]}' "$1" $CONFIG_YML )"
}

START=$( sym __head )
CODE_START=$( sym __CODE_head )
DATA_START=$( sym __DATA_head )
BSS_START=$( sym __BSS_head )
END=$( sym __BSS_END_tail )
SP=$( sym REGISTER_SP )
LOAD_LIMIT=$( cfg load_limit )
JSP_END=$(( 0xC000 ))
[ -n "$SP" ] || { echo "no REGISTER_SP (the stack top) in $MAIN_MAP" >&2; exit 1; }
STACK_SIZE=$( cfg low_stack_size )
JSP_START=$( sym _jsp_btt )
[ -n "$JSP_START" ] || { echo "no _jsp_btt (JSP's tables) in $MAIN_MAP" >&2; exit 1; }
STACK_START=$(( SP - STACK_SIZE ))
NOLOAD_END=$JSP_START
# free: until the image (to __BSS_head) reaches load_limit or the bss
# JSP's tables, whichever comes first (#457)
FREE=$(( LOAD_LIMIT - BSS_START < NOLOAD_END - END ? LOAD_LIMIT - BSS_START : NOLOAD_END - END ))
TOP=$(( END + FREE ))

echo
echo -e "${GREEN}    MEMORY USAGE REPORT (CPC 464)    ${RESET}"
echo

# map F3 (the default, #382: F2, #367, with JSP's packed tables) has the
# code from 0x0100 (#456), F1 from 0x1200 (make ... CPC_CRT_ORG_CODE=0x1200)
case $START in
	$(( 0x1200 )) ) MAP=F1 ;;
	$(( 0x0100 )) ) MAP=F3 ;;
	* ) MAP=$( printf 'F1 with the code from $%04x' "$START" ) ;;
esac
echo "64K RAM, map $MAP"
printf "  %-12s  %-5s  %-5s  %5s\n" SECTION START END SIZE
row() { printf "  %-12s  \$%04x  \$%04x  %5d\n" "$1" "$2" $(( $3 - 1 )) $(( $3 - $2 )); }
row stack $STACK_START $SP
row startup $START $CODE_START
row code $CODE_START $DATA_START
row data $DATA_START $BSS_START
row bss $BSS_START $END
row free $END $TOP
[ $TOP -lt $NOLOAD_END ] && row noload $TOP $NOLOAD_END
row jspdata $JSP_START $JSP_END
echo

printf "$GREEN  PROGRAM (loaded image)     %6d  $RESET\n" $(( BSS_START - START ))
printf "$RED  FREE                       %6d  $RESET\n" $FREE
echo
