#!/bin/bash
#
# Memory usage report — JSP gfx backend, 128K target.
# Backend+target specific: the Makefile 'mem' target selects this script
# from BUILD_GFX_BACKEND and ZX_TARGET. Do NOT add detection logic here.
#
# RAGE1 builds JSP in JSPDATA_SLOT3 mode (JSP's default): the JSP
# sprite-engine data tables (rotation table, BTT, BAT, DTT, FTT) sit at the
# top of memory — the jspdata region $e840-$ffff — within the standard
# 5,2,0 mapping (bank 0 in slot 3). It is NOT a dedicated bank: the SLOT
# setting only selects the address, so jspdata lives at the same place in
# 48K and 128K. (JSPDATA_SLOT2 would place the tables at $a840-$bfff
# instead — unused by RAGE1.)
#
# The 128K interrupt layout (interrupts_128) is shared with SP1 128K.

MAIN_MAP=main.map
BANKED_MAP=engine/banked_code/banked_code.map

# ansi color sequences
RED='\e[41m\e[37;1m'
GREEN='\e[42m\e[37;1m'
BLUE='\e[44m\e[37;1m'
RESET='\e[0m'


function map_data {
	grep -E '^__' "$1" |sort|uniq|sort -k3|sed 's/= \$/= /g'
}

function hex2dec {
	read -r n && printf "%d" "0x$n"
}

echo
echo -e "${GREEN}    MEMORY AND BANK USAGE REPORT     ${RESET}"
echo

# the memory of the cell maps, if any, at the end of the dataset buffer
CELL_MAP_LOW=$( sed -n 's/^#define CELL_MAP_LOW_SIZE *//p' build/generated/game_data.h )
DATASET_MAX_SIZE=$(( $( grep BUILD_MAX_DATASET_SIZE build/generated/game_data.h | awk '{print $3'} ) - ${CELL_MAP_LOW:-0} ))

# main.map (banks 5,2,0, 49152 bytes)
MAIN_DATA_START=$( map_data $MAIN_MAP | grep -E '^__data_compiler_head' | awk '{print $3}' | hex2dec )
MAIN_DATA_END=$( map_data $MAIN_MAP | grep -E '^__data_stdlib_tail' | awk '{print $3}' | hex2dec )
MAIN_BSS_START=$( map_data $MAIN_MAP | grep -E '^__bss_compiler_head' | awk '{print $3}' | hex2dec )
MAIN_BSS_END=$( map_data $MAIN_MAP | grep -E '^__bss_stdlib_tail' | awk '{print $3}' | hex2dec)
MAIN_CODE_START=$( map_data $MAIN_MAP | grep -E '^__code_compiler_head' | awk '{print $3}' | hex2dec )
MAIN_CODE_END=$( map_data $MAIN_MAP | grep -E '^__code_user_tail' | awk '{print $3}' | hex2dec )
# self-modifying code (smc_* sections, placed after the code; JSP v0.3.0 has some)
MAIN_SMC_START=$( map_data $MAIN_MAP | grep -E '^__smc_jump_vectors_head' | awk '{print $3}' | hex2dec )
MAIN_SMC_END=$( map_data $MAIN_MAP | grep -E '^__smc_user_tail' | awk '{print $3}' | hex2dec )
# JSP's C variables, at the end of the program (Makefile-zx128)
MAIN_JSPBSS_START=$( map_data $MAIN_MAP | grep -E '^__bss_user_head' | awk '{print $3}' | hex2dec )
MAIN_JSPBSS_END=$( map_data $MAIN_MAP | grep -E '^__bss_user_tail' | awk '{print $3}' | hex2dec )
STARTUP_START=$( map_data $MAIN_MAP | grep -E '^__Start' | awk '{print $3}' | hex2dec )
# end of the main binary (exclusive): the main program occupies __Start .. MAIN_END - 1
MAIN_END=$( map_data $MAIN_MAP | grep -E '^__BSS_END_tail' | awk '{print $3}' | hex2dec )
STARTUP_END=$(( MAIN_DATA_START - 1 ))

# JSP sprite-engine data — JSPDATA_SLOT3: topmost of the visible memory.
SPRITE_DATA_LABEL=jspdata
SPRITE_START=$( echo E840 | hex2dec )
SPRITE_END=$( echo FFFF | hex2dec )
# the engine configuration of the build (RAGE1_CONFIG_YML, Makefile.common)
CONFIG_YML=build/generated/rage1-config.yml
[ -e $CONFIG_YML ] || CONFIG_YML=etc/rage1-config.yml
INT_KEY=interrupts_128
INT_START=$( perl -MYAML -e "my \$c=YAML::LoadFile('$CONFIG_YML'); my \$v=\$c->{'$INT_KEY'}{'iv_table_addr'}; printf '%d', \$v=~/^0x/i ? hex(\$v) : \$v" )
INT_END=$(( $( perl -MYAML -e "my \$c=YAML::LoadFile('$CONFIG_YML'); my \$v=\$c->{'$INT_KEY'}{'base_code_address'}; printf '%d', \$v=~/^0x/i ? hex(\$v) : \$v" ) - 1 ))
# the BTile cells shared by the datasets, if any
SHARED_BIN=build/generated/shared_btile_cells.bin
SHARED_SIZE=0
if [ -e $SHARED_BIN ]; then
	SHARED_SIZE=$( stat -c%s $SHARED_BIN )
	SHARED_START=$( perl -MYAML -e "my \$v=YAML::LoadFile('$CONFIG_YML')->{'memory_map'}{'zx128'}{'shared_btile_cells_base'}; printf '%d', \$v=~/^0x/i ? hex(\$v) : \$v" )
fi
# dataset buffer: where the engine decompresses datasets (dataset.h)
DATASET_BASE=$( printf "%d" "$( awk '$1 == "#define" && $2 == "BANKED_DATASET_BASE_ADDRESS" { print $3 }' engine/include/rage1/dataset.h )" )

echo "BANKS 5,2,0 [Screen + Lowmem]"
echo
printf "  %-12s  %-5s  %-5s  %5s\n" SECTION START END SIZE

printf "  %-12s  \$%04x  \$%04x  %5d\n" screen 16384 23295 6912
printf "  %-12s  \$%04x  \$%04x  %5d\n" databuf $DATASET_BASE $(( DATASET_BASE + DATASET_MAX_SIZE - 1 )) $DATASET_MAX_SIZE
[ -n "$CELL_MAP_LOW" ] && printf "  %-12s  \$%04x  \$%04x  %5d\n" cellmap $(( DATASET_BASE + DATASET_MAX_SIZE )) $(( DATASET_BASE + DATASET_MAX_SIZE + CELL_MAP_LOW - 1 )) $CELL_MAP_LOW
printf "  %-12s  \$%04x  \$%04x  %5d\n" intstk $INT_START $INT_END $(( INT_END - INT_START + 1 ))
printf "  %-12s  \$%04x  \$%04x  %5d\n" startup $STARTUP_START $STARTUP_END $(( STARTUP_END - STARTUP_START + 1 ))
printf "  %-12s  \$%04x  \$%04x  %5d\n" data $MAIN_DATA_START $MAIN_DATA_END $(( MAIN_DATA_END - MAIN_DATA_START ))
printf "  %-12s  \$%04x  \$%04x  %5d\n" bss $MAIN_BSS_START $MAIN_BSS_END $(( MAIN_BSS_END - MAIN_BSS_START ))
printf "  %-12s  \$%04x  \$%04x  %5d\n" code $MAIN_CODE_START $MAIN_CODE_END $(( MAIN_CODE_END - MAIN_CODE_START ))
printf "  %-12s  \$%04x  \$%04x  %5d\n" smc $MAIN_SMC_START $MAIN_SMC_END $(( MAIN_SMC_END - MAIN_SMC_START ))
printf "  %-12s  \$%04x  \$%04x  %5d\n" jspbss $MAIN_JSPBSS_START $MAIN_JSPBSS_END $(( MAIN_JSPBSS_END - MAIN_JSPBSS_START ))
[ $SHARED_SIZE -gt 0 ] && printf "  %-12s  \$%04x  \$%04x  %5d\n" sharedcells $SHARED_START $(( SHARED_START + SHARED_SIZE - 1 )) $SHARED_SIZE
printf "  %-12s  \$%04x  \$%04x  %5d\n" $SPRITE_DATA_LABEL $SPRITE_START $SPRITE_END $(( SPRITE_END - SPRITE_START + 1 ))
echo

TOTAL=$(( MAIN_END - 16384 + SPRITE_END - SPRITE_START + 1 + SHARED_SIZE ))
# jspdata ends at 0xFFFF; UPPER_BOUND is the byte after SPRITE_END
UPPER_BOUND=$(( SPRITE_END + 1 ))
printf "$GREEN  TOTAL                      %6d  $RESET\n" $TOTAL
printf "$RED  FREE                       %6d  $RESET\n" $(( UPPER_BOUND - 16384 - TOTAL ))
echo

# banked.map
BANKED_SIZE=$( ls -l engine/banked_code/banked_code.bin | awk '{print $5}' )

echo "BANK 4 [RAGE1 code/dataset]"
echo
echo "  SECTION                      SIZE"
printf "  %-12s                %5d\n" rage1_code $BANKED_SIZE
echo

DATASETS_TOTAL=0
if ( grep -qE "^dataset 4" build/generated/bank_bins.cfg ) then
	echo "  DATASET              SIZE   CSIZE"
	for dataset in $( grep -P "^dataset 4" build/generated/bank_bins.cfg | cut -f4- -d' ' ); do
		comp_size=$( stat "build/generated/datasets/dataset_$dataset.zx0" -t|awk '{print $2}' )
		uncomp_size=$( stat "build/generated/datasets/dataset_$dataset.bin.save" -t|awk '{print $2}' )
		printf "  %-10s         %6d  %6d\n" "dataset_$dataset" $uncomp_size $comp_size
		DATASETS_TOTAL=$(( DATASETS_TOTAL + comp_size ))
	done

	echo
	echo "  Max. allowed dataset size: $DATASET_MAX_SIZE"
	echo
fi

for s in $( awk -v b=4 '$1 == "cells" && $2 == b { print $4 }' build/generated/bank_bins.cfg ); do
	printf "  %-12s                %5d\n" cells $s
	echo
	DATASETS_TOTAL=$(( DATASETS_TOTAL + s ))
done
TOTAL=$(( BANKED_SIZE + DATASETS_TOTAL ))
printf "$GREEN  TOTAL                      %6d  $RESET\n" $TOTAL
printf "$RED  FREE                       %6d  $RESET\n" $(( 16384 - TOTAL ))
echo

# banks, except bank 4
BANKS=$( grep -E '^\w' build/generated/bank_bins.cfg | awk '{print $2}' | sort | grep -v 4 | uniq )

# codeset/dataset banks
for bank_num in $BANKS; do
	echo "BANK $bank_num [codeset/dataset]"
	echo

	BANK_TOTAL=0

	codeset_num=$( grep -P "^codeset $bank_num" build/generated/bank_bins.cfg | awk '{print $4}' )
	if [ -n "$codeset_num" ]; then
		codeset_map=build/generated/codesets/codeset_$codeset_num.map
		CODESET_DATA_START=$( map_data $codeset_map | grep -E '^__data_compiler_head' | awk '{print $3}' | hex2dec )
		CODESET_DATA_END=$( map_data $codeset_map | grep -E '^__data_compiler_tail' | awk '{print $3}' | hex2dec )
		CODESET_BSS_START=$( map_data $codeset_map | grep -E '^__bss_compiler_head' | awk '{print $3}' | hex2dec )
		CODESET_BSS_END=$( map_data $codeset_map | grep -E '^__bss_compiler_tail' | awk '{print $3}' | hex2dec)
		CODESET_CODE_START=$( map_data $codeset_map | grep -E '^__code_compiler_head' | awk '{print $3}' | hex2dec )
		CODESET_CODE_END=$( map_data $codeset_map | grep -E '^__code_compiler_tail' | awk '{print $3}' | hex2dec )

		CODESET_SIZE=$( ls -l build/generated/codesets/codeset_$codeset_num.bin | awk '{print $5}' )
		echo "  SECTION                      SIZE"
		printf "  %-12s                %5d\n" codeset_$codeset_num $CODESET_SIZE
		BANK_TOTAL=$(( BANK_TOTAL + CODESET_SIZE ))
		echo
	fi

	if ( grep -qE "^dataset $bank_num" build/generated/bank_bins.cfg ) then
		echo "  DATASET              SIZE   CSIZE"
		for dataset in $( grep -P "^dataset $bank_num" build/generated/bank_bins.cfg | cut -f4- -d' ' ); do
			comp_size=$( stat "build/generated/datasets/dataset_$dataset.zx0" -t|awk '{print $2}' )
			uncomp_size=$( stat "build/generated/datasets/dataset_$dataset.bin.save" -t|awk '{print $2}' )
			printf "  %-10s         %6d  %6d\n" "dataset_$dataset" $uncomp_size $comp_size
			BANK_TOTAL=$(( BANK_TOTAL + comp_size ))
		done

		echo
		echo "  Max. allowed dataset size: $DATASET_MAX_SIZE"
		echo
	fi

	for s in $( awk -v b="$bank_num" '$1 == "cells" && $2 == b { print $4 }' build/generated/bank_bins.cfg ); do
		printf "  %-12s                %5d\n" cells $s
		echo
		BANK_TOTAL=$(( BANK_TOTAL + s ))
	done
	printf "$GREEN  TOTAL                      %6d  $RESET\n" $BANK_TOTAL
	printf "$RED  FREE                       %6d  $RESET\n" $(( 16384 - BANK_TOTAL ))
	echo
done
