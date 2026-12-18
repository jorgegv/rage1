# The SUB of sub_bufs_cpc on the CPC 464 (#364, #427: the CPC version of
# the SUB of sub_bufs_48), codebuf (#396; the ZX one is sp1buf): main_cpc.asm.
# This Makefile must always offer the target "sub_bin" which is used by the
# main Makefiles and the loadertool

.SILENT:

.PHONY: clean sub_bin

SUB_BIN = sub.bin
SUB_SRC = main_cpc.asm

# LOAD_ADDRESS of the SUB in game_data/game_config/Game.gdata
ORG = 0x4000

BIN_CMD = zcc +cpc --no-crt -zorg=$(ORG) -Ca -D__ORG=$(ORG) -m -o $(SUB_BIN)

# binary-only generation, used for getting exact size
sub_bin:
	$(BIN_CMD) $(SUB_SRC)

clean:
	-rm -f sub* *.map *.lis
