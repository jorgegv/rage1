#!/bin/bash
#
# Memory usage report — cpc6128 (cpc-banked, JSP), memory map S (#424).
# Platform specific: the Makefile 'mem' target selects this script for a
# cpc6128 build. Do NOT add detection logic here.
#
# The map is etc/rage1-config.yml, memory_map.cpc-banked and
# banking.cpc-banked (doc/design/CPC-MEMORY-MAP.md):
#   - the program at crt_org_code up to 0xFFFF, always mapped (main.map);
#   - low memory, 0x0040 up to the bank window: the dataset buffer from
#     banked_dataset_base (as big as the largest dataset,
#     build/generated/datasets/dataset_<n>.bin), the stack (stack_size bytes
#     down from REGISTER_SP, main.map) and JSP's tables (from _jsp_btt,
#     the lowest of them, JSP_CPC_DATA_START, main.map, up to the window).
#     The rows are sorted by address and the gaps between them are 'free',
#     so the stack can be above or below the buffer; the largest dataset
#     allowed is the room from the buffer's start to the next row above it.
#     With a block of BTile cells shared by the datasets (#516,
#     build/generated/shared_btile_cells.bin), it is at
#     BUILD_SHARED_BTILE_CELLS_BASE, and the buffer at
#     BUILD_DATASET_BASE_ADDRESS (build/generated/game_data.h); with cell maps (#530, doc/design/CELL-MAPS.md), their
#     CELL_MAP_LOW_SIZE bytes (build/generated/game_data.h) are below JSP's
#     tables;
#   - the banks 4-7, paged in at the window: what banktool put in each one
#     (build/generated/bank_bins.cfg; the banked code,
#     engine/banked_code/banked_code.bin, in engine_code_memory_bank), and
#     its bytes used, the size of build/generated/bank_<n>.bin.

MAIN_MAP=main.map
GEN=build/generated
BANK_CFG=$GEN/bank_bins.cfg
BANKED_CODE_BIN=engine/banked_code/banked_code.bin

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
# value of <section>.cpc-banked.<key> of $CONFIG_YML; numbers in
# decimal, lists joined with spaces
function cfg {
	perl -MYAML -e 'my $v = YAML::LoadFile($ARGV[2])->{$ARGV[0]}{"cpc-banked"}{$ARGV[1]};
		defined $v or die "no $ARGV[0].cpc-banked.$ARGV[1] in $ARGV[2]\n";
		print join( " ", map { /^0x/i ? hex : $_ } ref $v ? @$v : $v )' "$1" "$2" $CONFIG_YML
}
# value of a define of build/generated/game_data.h, in decimal; empty if it is not there
function gdefine {
	local v=$( sed -n "s/^#define $1 *//p" $GEN/game_data.h 2>/dev/null )
	[ -z "$v" ] || echo $(( v ))
}
# size of a file in bytes, 0 if it does not exist
function fsize {
	[ -e "$1" ] && stat -c%s "$1" || echo 0
}

for s in __head __CODE_head __DATA_head __BSS_head __BSS_END_tail REGISTER_SP _jsp_btt; do
	[ -n "$( sym $s )" ] || { echo "no $s in $MAIN_MAP" >&2; exit 1; }
done
START=$( sym __head )
CODE_START=$( sym __CODE_head )
DATA_START=$( sym __DATA_head )
BSS_START=$( sym __BSS_head )
END=$( sym __BSS_END_tail )
SP=$( sym REGISTER_SP )
JSP_START=$( sym _jsp_btt )
STACK_SIZE=$( cfg memory_map stack_size ) || exit 1
DS_BASE=$( gdefine BUILD_DATASET_BASE_ADDRESS )
[ -n "$DS_BASE" ] || DS_BASE=$( cfg memory_map banked_dataset_base ) || exit 1
WIN=$( cfg banking swap_window ) || exit 1
BANK_SIZE=$( cfg banking bank_size ) || exit 1
ENGINE_BANK=$( cfg banking engine_code_memory_bank ) || exit 1
BANKS=$( { cfg banking dataset_valid_banks; echo; cfg banking codeset_valid_banks; echo; echo $ENGINE_BANK; } | tr ' ' '\n' | grep . | sort -n | uniq )

# the largest dataset, uncompressed: what the buffer must hold
DS_MAX=0
for f in $GEN/datasets/dataset_*.bin; do
	[ -e "$f" ] || continue
	s=$( fsize "$f" )
	[ "$s" -le "$DS_MAX" ] || DS_MAX=$s
done

echo
echo -e "${GREEN}    MEMORY AND BANK USAGE REPORT (CPC 6128)    ${RESET}"
echo

row() { printf "  %-12s  \$%04x  \$%04x  %5d\n" "$1" "$2" $(( $3 - 1 )) $(( $3 - $2 )); }

echo "PROGRAM (always mapped), map S"
printf "  %-12s  %-5s  %-5s  %5s\n" SECTION START END SIZE
row startup $START $CODE_START
row code $CODE_START $DATA_START
row data $DATA_START $BSS_START
row bss $BSS_START $END
row free $END 65536
echo
printf "$GREEN  PROGRAM                    %6d  $RESET\n" $(( END - START ))
printf "$RED  FREE                       %6d  $RESET\n" $(( 65536 - END ))
echo

# the BTile cells shared by the datasets, if any
SHARED_BIN=$GEN/shared_btile_cells.bin
if [ -e "$SHARED_BIN" ]; then
	SHARED_BASE=$( gdefine BUILD_SHARED_BTILE_CELLS_BASE )
fi

# the memory of the cell maps, if any
CELL_MAP_LOW=$( sed -n 's/^#define CELL_MAP_LOW_SIZE *//p' $GEN/game_data.h 2>/dev/null )

# low memory: "<start> <end> <name>" (end exclusive), sorted by address,
# with the gaps between them as free rows
LOW=$( { echo "$DS_BASE $(( DS_BASE + DS_MAX )) databuf"
	 echo "$(( SP - STACK_SIZE )) $SP stack"
	 [ -e "$SHARED_BIN" ] && echo "$SHARED_BASE $(( SHARED_BASE + $( fsize "$SHARED_BIN" ) )) sharedcells"
	 [ -n "$CELL_MAP_LOW" ] && echo "$(( JSP_START - CELL_MAP_LOW )) $JSP_START cellmap"
	 echo "$JSP_START $WIN jspdata"; } | sort -n )
# the largest dataset allowed: up to the first row above the buffer's start
DS_LIMIT=$( echo "$LOW" | awk -v b=$DS_BASE -v w=$WIN 'BEGIN { l = w } $1 > b && $1 < l { l = $1 } END { print l - b }' )

echo "LOW MEMORY, \$0040-\$$( printf '%04x' $(( WIN - 1 )) )"
printf "  %-12s  %-5s  %-5s  %5s\n" SECTION START END SIZE
LOW_FREE=0
at=$(( 0x0040 ))
while read -r s e name; do
	if [ "$s" -gt "$at" ]; then
		row free $at $s
		LOW_FREE=$(( LOW_FREE + s - at ))
	fi
	[ "$e" -gt "$s" ] && row $name $s $e
	[ "$e" -le "$at" ] || at=$e
done <<< "$LOW"
echo
echo "  Largest dataset: $DS_MAX bytes; max. allowed: $DS_LIMIT bytes"
echo
printf "$RED  FREE                       %6d  $RESET\n" $LOW_FREE
echo

echo "BANKS 4-7, $BANK_SIZE bytes each, paged in at \$$( printf '%04x' $WIN )"
for bank in $BANKS; do
	echo
	echo "BANK $bank"
	printf "  %-14s  %6s\n" CONTENTS SIZE
	n=0
	if [ "$bank" -eq "$ENGINE_BANK" ]; then
		printf "  %-14s  %6d\n" banked_code $( fsize $BANKED_CODE_BIN )
		n=1
	fi
	for cs in $( awk -v b=$bank '$1 == "codeset" && $2 == b { for ( i = 4; i <= NF; i++ ) print $i }' $BANK_CFG 2>/dev/null ); do
		printf "  %-14s  %6d\n" codeset_$cs $( fsize $GEN/codesets/codeset_$cs.bin )
		n=1
	done
	for ds in $( awk -v b=$bank '$1 == "dataset" && $2 == b { for ( i = 4; i <= NF; i++ ) print $i }' $BANK_CFG 2>/dev/null ); do
		printf "  %-14s  %6d  (%d uncompressed)\n" dataset_$ds $( fsize $GEN/datasets/dataset_$ds.zx0 ) $( fsize $GEN/datasets/dataset_$ds.bin )
		n=1
	done
	for s in $( awk -v b=$bank '$1 == "cells" && $2 == b { print $4 }' $BANK_CFG 2>/dev/null ); do
		printf "  %-14s  %6d\n" cells $s
		n=1
	done
	[ $n -eq 1 ] || echo "  (empty)"
	USED=$( fsize $GEN/bank_$bank.bin )
	echo
	printf "$GREEN  USED                       %6d  $RESET\n" $USED
	printf "$RED  FREE                       %6d  $RESET\n" $(( BANK_SIZE - USED ))
done
echo
