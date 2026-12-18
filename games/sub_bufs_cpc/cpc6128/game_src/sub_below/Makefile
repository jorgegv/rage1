# The SUB below of sub_bufs_cpc on the CPC 6128 (#427): main_cpc.asm (the
# game's game_src/sub_codebuf is the CPC 464 SUB, not built here).
# This Makefile must always offer the target "sub_bin" which is used by the
# main Makefiles and the loadertool

.SILENT:

.PHONY: clean sub_bin

SUB_BIN = sub.bin
SUB_SRC = main_cpc.asm

# LOAD_ADDRESS of the SUB in game_data/game_config/Game.gdata
ORG = 0xA29C

BIN_CMD = zcc +cpc --no-crt -zorg=$(ORG) -Ca -D__ORG=$(ORG) -m -o $(SUB_BIN)

# binary-only generation, used for getting exact size
sub_bin:
	$(BIN_CMD) $(SUB_SRC)

clean:
	-rm -f sub* *.map *.lis
