#!/bin/bash
#
# Memory usage report — JSP sprite engine, 48K target.
# Spritelib+target specific: the Makefile 'mem' target selects this script
# from BUILD_SPRITE_ENGINE and ZX_TARGET. Do NOT add detection logic here.
#
# JSP memory map — RAGE1 uses JSPDATA_SLOT3 (JSP's default): the JSP
# sprite-engine data tables (rotation table, BTT, BAT, DTT, FTT) sit at the
# top of memory, the jspdata region $e840-$ffff, with free RAM below it.
# The SLOT setting only selects the address — jspdata lives at the same
# place ($e840-$ffff) in both 48K and 128K. (JSPDATA_SLOT2 would place the
# tables at $a840-$bfff instead — unused by RAGE1.)

MAIN_MAP=main.map

# ansi color sequences
RED='\e[41m\e[37;1m'
GREEN='\e[42m\e[37;1m'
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

# main.map
MAIN_DATA_START=$( map_data $MAIN_MAP | grep -E '^__data_compiler_head' | awk '{print $3}' | hex2dec )
MAIN_DATA_END=$( map_data $MAIN_MAP | grep -E '^__data_stdlib_tail' | awk '{print $3}' | hex2dec )
MAIN_BSS_START=$( map_data $MAIN_MAP | grep -E '^__bss_compiler_head' | awk '{print $3}' | hex2dec )
MAIN_BSS_END=$( map_data $MAIN_MAP | grep -E '^__bss_stdlib_tail' | awk '{print $3}' | hex2dec)
MAIN_CODE_START=$( map_data $MAIN_MAP | grep -E '^__code_compiler_head' | awk '{print $3}' | hex2dec )
MAIN_CODE_END=$( map_data $MAIN_MAP | grep -E '^__code_user_tail' | awk '{print $3}' | hex2dec )
# self-modifying code (smc_* sections, placed after the code; JSP v0.3.0 has some)
MAIN_SMC_START=$( map_data $MAIN_MAP | grep -E '^__smc_jump_vectors_head' | awk '{print $3}' | hex2dec )
MAIN_SMC_END=$( map_data $MAIN_MAP | grep -E '^__smc_user_tail' | awk '{print $3}' | hex2dec )
STARTUP_START=$( map_data $MAIN_MAP | grep -E '^__Start' | awk '{print $3}' | hex2dec )
# end of the main binary (exclusive): the main program occupies __Start .. MAIN_END - 1
MAIN_END=$( map_data $MAIN_MAP | grep -E '^__BSS_END_tail' | awk '{print $3}' | hex2dec )
STARTUP_END=$MAIN_DATA_START

# JSP sprite engine — 48K fixed memory layout
SPRITE_DATA_LABEL=jspdata
SPRITE_START=$( echo E840 | hex2dec )
SPRITE_END=$( echo FFFF | hex2dec )
INT_START=$( echo E000 | hex2dec )
INT_END=$( echo E1E3 | hex2dec )

echo "Banks 5,2,0 [Screen + RAGE1 Heap + Lowmem]"
printf "  %-12s  %-5s  %-5s  %5s\n" SECTION START END SIZE

printf "  %-12s  \$%04x  \$%04x  %5d\n" startup $STARTUP_START $STARTUP_END $(( STARTUP_END - STARTUP_START + 1 ))
printf "  %-12s  \$%04x  \$%04x  %5d\n" data $MAIN_DATA_START $MAIN_DATA_END $(( MAIN_DATA_END - MAIN_DATA_START ))
printf "  %-12s  \$%04x  \$%04x  %5d\n" bss $MAIN_BSS_START $MAIN_BSS_END $(( MAIN_BSS_END - MAIN_BSS_START ))
printf "  %-12s  \$%04x  \$%04x  %5d\n" code $MAIN_CODE_START $MAIN_CODE_END $(( MAIN_CODE_END - MAIN_CODE_START ))
printf "  %-12s  \$%04x  \$%04x  %5d\n" smc $MAIN_SMC_START $MAIN_SMC_END $(( MAIN_SMC_END - MAIN_SMC_START ))
printf "  %-12s  \$%04x  \$%04x  %5d\n" intstk $INT_START $INT_END $(( INT_END - INT_START + 1 ))
printf "  %-12s  \$%04x  \$%04x  %5d\n" $SPRITE_DATA_LABEL $SPRITE_START $SPRITE_END $(( SPRITE_END - SPRITE_START + 1 ))
echo

TOTAL=$(( MAIN_END - STARTUP_START + INT_END - INT_START + 1 + SPRITE_END - SPRITE_START + 1 ))
printf "$GREEN  TOTAL                      %6d  $RESET\n" $TOTAL
# 41216 = 64k - $5F00 (__Start)
printf "$RED  FREE                       %6d  $RESET\n" $(( 65536 - STARTUP_START - TOTAL ))
echo
