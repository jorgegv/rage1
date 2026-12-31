################################################################################
##
## RAGE1 - Retro Adventure Game Engine, release 1
## (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
##
## This code is published under a GNU GPL license version 3 or later.  See
## LICENSE file in the distribution for details.
##
################################################################################

.SILENT:

MYMAKE	= make -s

# RAGE1_OUT_DIR=<dir> (#168): build in <dir> instead of in this tree, so that
# builds with different directories run at the same time, e.g.
#   make build target_game=games/minimal RAGE1_OUT_DIR=/tmp/out-minimal
# Every call copies what a build reads (RAGE1_OUT_SOURCES, without the
# objects and listings an in-tree build leaves there) into <dir> and runs
# the goals there, so every output (build/, game-zx48.tap, main.map, engine
# objects and listings, make mem/run) is in <dir>, at the path it has in
# this tree after an in-tree build.  A relative target_game is taken from
# where make runs.  <dir> must be new, empty, or made by an earlier
# RAGE1_OUT_DIR call (which leaves the marker file .rage1-out-dir there):
# a build starts with 'make clean', which empties <dir>'s top of build
# products (*.tap, *.log...).  The tree itself, symlinks to it and the
# directories it copies (and their subdirectories) are refused.  A file
# deleted from this tree stays in <dir>: remove <dir> then.  The
# test-suite goals (tests/Makefile) do not take it.
# Empty (the default): build in this tree, as always.
ifneq ($(RAGE1_OUT_DIR),)

# symlinks resolved; <dir> need not exist yet
RAGE1_OUT_PATH		:= $(shell realpath -m -- '$(RAGE1_OUT_DIR)')
RAGE1_TREE_PATH		:= $(realpath $(CURDIR))
RAGE1_OUT_SOURCES	= Makefile Makefile.common Makefile-48 Makefile-128 Makefile-zx48 Makefile-zx128 \
			  $(wildcard Makefile-cpc-*) $(wildcard mmap-*.inc) $(wildcard zpragma*.inc) $(wildcard crt0-*.asm) \
			  engine etc external games lib tools tests/Makefile
# what builds write next to the sources (see 'clean'), and git metadata
RAGE1_OUT_EXCLUDE	= .git '*.o' '*.lis' '*.sym' '*.map' '*.bin' '*.linked' '*.c.asm'
RAGE1_OUT_TEST_GOALS	= test test-full test-build test-tools test-units test-integration test-perf test-soak test-coverage test-update-refs

ifeq ($(RAGE1_OUT_PATH),$(RAGE1_TREE_PATH))
$(error RAGE1_OUT_DIR must not be the RAGE1 tree itself)
endif
ifneq ($(filter $(addprefix $(RAGE1_TREE_PATH)/,$(addsuffix /%,$(filter-out tests/Makefile,$(RAGE1_OUT_SOURCES)))),$(RAGE1_OUT_PATH)/),)
$(error RAGE1_OUT_DIR must not be inside a directory it copies ($(RAGE1_OUT_PATH)))
endif
ifneq ($(filter $(RAGE1_OUT_TEST_GOALS),$(MAKECMDGOALS)),)
$(error RAGE1_OUT_DIR is for build goals: the test-suite goals ($(filter $(RAGE1_OUT_TEST_GOALS),$(MAKECMDGOALS))) do not take it)
endif

rage1-out-dir:
	if [ -e "$(RAGE1_OUT_PATH)" ] && [ ! -e "$(RAGE1_OUT_PATH)/.rage1-out-dir" ] && [ -n "$$(ls -A "$(RAGE1_OUT_PATH)" 2>&1)" ]; then \
		echo "** Error: RAGE1_OUT_DIR $(RAGE1_OUT_PATH) is not empty and was not made by RAGE1_OUT_DIR (no .rage1-out-dir in it): give a new or empty directory"; \
		exit 1; \
	fi
	# build/ as in the tree (build/README): test-build-% writes its logs there
	mkdir -p "$(RAGE1_OUT_PATH)/build"
	touch "$(RAGE1_OUT_PATH)/.rage1-out-dir"
	set -o pipefail && tar -cf - $(addprefix --exclude=,$(RAGE1_OUT_EXCLUDE)) $(RAGE1_OUT_SOURCES) | tar -C "$(RAGE1_OUT_PATH)" -xf -
	# RAGE1_GIT_TREE: jsp-check (Makefile.common) checks this tree's gitlink, the copy has no .git
	$(MAKE) --no-print-directory -C "$(RAGE1_OUT_PATH)" RAGE1_OUT_DIR= RAGE1_GIT_TREE="$(RAGE1_TREE_PATH)" $(if $(target_game),target_game="$(abspath $(target_game))") $(MAKECMDGOALS)

$(filter-out rage1-out-dir,$(MAKECMDGOALS)): rage1-out-dir ; @:

else

-include Makefile.common

# build targets
.PHONY: data all build clean clean-config data_depend build-data help check-input-includes check-input-hal build-zx48 build-zx128 build48 build128 build-cpc464 data-cpc464 build-cpc6128 data-cpc6128 build-00cpc-compile-test build-00cpc-banked-compile-test build-minimal_audio_cpc build-minimal_vortex2_cpc build-minimal_jsp_cpc_mode1 build-minimal_jsp_cpc_mode2 build-minimal_jsp_cpc_mode0 build-minimal_jsp_cpc_mode0_imask build-cpc-banked-test all-test-builds all-test-builds-zx all-test-builds-cpc

help:
	echo "============================================================"
	echo "==  RAGE1 library Makefile                                =="
	echo "============================================================"
	echo ""
	echo "Usage: make <target> [options]..."
	echo ""
	echo "Available targets:"
	grep -P '^[\w\-]+:' Makefile | grep -v ":=" | cut -f1 -d: | grep -v -E '^default' | sed 's/^/    /g'
	echo ""
	echo "Platform build targets:"
	echo "    build-zx48     force ZX Spectrum 48K build"
	echo "    build-zx128    force ZX Spectrum 128K build"
	echo "    build48        legacy silent alias for build-zx48 (permanent, README §5.6)"
	echo "    build128       legacy silent alias for build-zx128 (permanent, README §5.6)"
	echo "    build-cpc464   force CPC464/664 (cpc-flat) build"
	echo "    build-cpc6128  force CPC 6128 (cpc-banked) build"
	echo ""
	echo "Parallel test-build options (all-test-builds-zx, all-test-builds-cpc):"
	echo "    MAX_PARALLEL_JOBS=N  games built concurrently, each in build/_tests/<game>/ (default 4)"
	echo "    BUILD_JOBS=N         inner -j per game on the parallel path        (default 4)"
	echo "    (serial run: MAX_PARALLEL_JOBS=1; all-test-builds builds the ZX games one by one in this tree)"
	echo ""
	echo "Run targets (the last build):"
	echo "    run            JNEXT on the ZX (--machine 48k/128k), Caprice32 on the CPC (CAP32DIR, CAP32)"
	echo "    run-jnext      JNEXT (JNEXT, JNEXT_SD_CARD)"
	echo "    run-fuse       FUSE"
	echo "    debug          FUSE with its debugger fed from debug_script.cfg"
	echo ""
	echo "* Use 'make new-game' for creating a new template game using the library"
	echo ""

clean:
	-rm -rf *.{lis,linked,bin,tap,c.asm,map,log,sym} \
		$(BUILD_DIR)/{game_src,game_data,generated} \
		$(ENGINE_DIR)/src/*.{map,lis,linked,o,c.asm,sym,bin} \
		$(ENGINE_DIR)/src/cpc/*.{map,lis,linked,o,c.asm,sym,bin} \
		$(ENGINE_DIR)/src/cpc-banked/*.{map,lis,linked,o,c.asm,sym,bin} \
		$(ENGINE_DIR)/loader-cpc/*.o \
		$(ENGINE_DIR)/loader-cpc-banked/*.o \
		$(ENGINE_DIR)/lowmem/*.{map,lis,linked,o,c.asm,sym,bin} \
		$(GAME_SRC_DIR)/*.{map,lis,linked,o,c.asm,sym,bin} \
		$(GAME_DATA_DIR)/*.{map,lis,linked,o,c.asm,sym,bin} \
		$(BANKED_CODE_DIR)/*.{map,lis,linked,o,c.asm,,sym,bin} \
		$(BANKED_CODE_DIR_COMMON)/*.{map,lis,linked,o,c.asm,,sym,bin} \
		$(BANKED_CODE_DIR_128)/*.{map,lis,linked,o,c.asm,,sym,bin} \
		$(BANKED_CODE_DIR_AUDIO)/*.{map,lis,linked,o,c.asm,,sym,bin} \
		$(BANKED_CODE_DIR_CPC_BANKED)/*.{map,lis,linked,o,c.asm,,sym,bin} \
		$(JSP_DIR)/lib/*.{lis,o,sym} \
		$(JSP_DIR)/lib/zx/*.{lis,o,sym} \
		$(JSP_DIR)/lib/cpc/*.{lis,o,sym} \
		game-zx48.nex game-zx128.nex game-zx128-vtdsk.dsk game-zx128-p3dsk.dsk \
		game-cpc464.cdt game-cpc464.dsk game-cpc6128.dsk game-cpc6128.cdt game.cpc \
		2>/dev/null
config:
	-rm -rf $(GAME_SRC_DIR)/* $(GAME_DATA_DIR)/* $(GENERATED_DIR)/* 2>/dev/null
	-mkdir -p $(GAME_SRC_DIR)/		\
		$(GAME_DATA_DIR)/		\
		$(GENERATED_DIR)/		\
		$(GENERATED_DIR_DATASETS)/	\
		$(GENERATED_DIR_CODESETS)/	\
		$(GENERATED_DIR_BANKED_128)/	\
		$(GENERATED_DIR_BANKED_COMMON)/	\
		$(GENERATED_DIR_ASMLOADER)/	\
		$(GENERATED_DIR_SUBS)/
	# the game's changes to etc/rage1-config.yml (RAGE1_CONFIG_YML, Makefile.common)
	if [ -f $(TARGET_GAME)/rage1-config.yml ]; then \
		./tools/merge-config.pl etc/rage1-config.yml $(TARGET_GAME)/rage1-config.yml $(GENERATED_DIR)/rage1-config.yml ; \
	fi
	cp -r $(TARGET_GAME)/game_data/* $(GAME_DATA_DIR)/
	cp -r $(TARGET_GAME)/game_src/* $(GAME_SRC_DIR)/
	# A2-1: per-platform sibling overlay copy. After the shared trees
	# above land in build/, overlay any files from the per-platform
	# sibling subtree at $(TARGET_GAME)/$(PLATFORM)/{game_data,game_src}/
	# on top. Later `cp -r` wins by default, so shared files at the same
	# relative path get shadowed. No-op when the overlay directory is
	# absent (any game that has not opted into multi-platform yet), or
	# empty (#476: 'ls' lists what the '*' below matches)
	if [ -n "$(PLATFORM)" ] && [ -n "$$(ls $(TARGET_GAME)/$(PLATFORM)/game_data 2>/dev/null)" ]; then \
		cp -r $(TARGET_GAME)/$(PLATFORM)/game_data/* $(GAME_DATA_DIR)/ ; \
	fi
	if [ -n "$(PLATFORM)" ] && [ -n "$$(ls $(TARGET_GAME)/$(PLATFORM)/game_src 2>/dev/null)" ]; then \
		cp -r $(TARGET_GAME)/$(PLATFORM)/game_src/* $(GAME_SRC_DIR)/ ; \
	fi
	$(MYMAKE) show	# shows game name and build configuration

# A1-4 / T1-1: resolve target platform from the game's .gdata.
#   - PLATFORM directive (preferred): zx48 / zx128 / cpc464 / cpc6128
#   - ZX_TARGET directive (permanent silent alias per README §5.6): 48 / 128
# A1-6: tools/detect-platform.sh checks the platform-selection rule
# (CLI override > declared default; rejection if resolved platform has
# no overlay, or is unknown); 'build' stops when it fails.
# The legacy ZX_TARGET internal token (48/128) is derived locally and passed
# to sub-makes for backward-compat with every ZX_TARGET-keyed lookup.
_DETECT_PLATFORM_RC	= $(shell ./tools/detect-platform.sh $(TARGET_GAME) $(PLATFORM) >/dev/null 2>&1; echo $$?)
_RESOLVED_ZX_TARGET	= $(patsubst zx%,%,$(_RESOLVED_PLATFORM))

# A2-1: full platform name (zx48/zx128/cpc464/cpc6128), which selects
# `Makefile-$(_RESOLVED_PLATFORM)`. Mirrors the resolution logic in
# tools/detect-platform.sh and emits the canonical platform token instead
# of the internal ZX_TARGET (48/128). Honours the CLI override $(PLATFORM)
# first, then the game's declared default.
_RESOLVED_PLATFORM	= $(shell \
				if [ -n "$(PLATFORM)" ]; then \
					echo "$(PLATFORM)" | tr '[:upper:]' '[:lower:]' ; \
				else \
					grep -hE '^\s*PLATFORM\s+\w+\s*$$' $(TARGET_GAME)/game_data/game_config/*.gdata 2>/dev/null \
						| grep -vP '^\s*//' \
						| head -1 \
						| awk '{print tolower($$2)}' \
						| { read p; \
						    if [ -n "$$p" ]; then echo "$$p"; \
						    else \
						        z=$$(grep -hE '^\s*ZX_TARGET\s+(48|128)\s*$$' $(TARGET_GAME)/game_data/game_config/*.gdata 2>/dev/null \
						                | grep -vP '^\s*//' | head -1 | awk '{print $$2}') ; \
						        if [ "$$z" = "48" ]; then echo zx48 ; \
						        elif [ "$$z" = "128" ]; then echo zx128 ; \
						        fi ; \
						    fi ; \
						  } ; \
				fi)

# build: starts a build of the target game in the mode specified in the game config
# (or in PLATFORM=...); cpc464 builds with build-cpc464 (#346), cpc6128 with
# build-cpc6128 (#413)
build:
	if [ "$(_DETECT_PLATFORM_RC)" != "0" ]; then ./tools/detect-platform.sh $(TARGET_GAME) $(PLATFORM); exit 1; fi
	if [ "$(_RESOLVED_PLATFORM)" = cpc464 ]; then $(MYMAKE) build-cpc464; exit $$?; fi; \
	if [ "$(_RESOLVED_PLATFORM)" = cpc6128 ]; then $(MYMAKE) build-cpc6128; exit $$?; fi; \
	$(MYMAKE) clean && \
	$(MYMAKE) ZX_TARGET=$(_RESOLVED_ZX_TARGET) PLATFORM=$(_RESOLVED_PLATFORM) config && \
	$(MYMAKE) ZX_TARGET=$(_RESOLVED_ZX_TARGET) data && \
	$(MYMAKE) -f Makefile-$(_RESOLVED_PLATFORM) build

# T1-5: canonical per-platform forced-build targets.
build-zx48:
	$(MYMAKE) clean
	$(MYMAKE) ZX_TARGET=48 PLATFORM=zx48 config
	$(MYMAKE) ZX_TARGET=48 data
	$(MYMAKE) -f Makefile-zx48 build

build-zx128:
	$(MYMAKE) clean
	$(MYMAKE) ZX_TARGET=128 PLATFORM=zx128 config
	$(MYMAKE) ZX_TARGET=128 data
	$(MYMAKE) -f Makefile-zx128 build

# T1-5: legacy build48 / build128 stay as permanent silent aliases for
# build-zx48 / build-zx128 (README §5.6).
build48: build-zx48
build128: build-zx128

# T2-7: CPC464/664 flat build target (symmetric with build-zx48 / build-zx128).
# CPC664 is a runtime target of the same cpc464 build; no build-cpc664 target.
# 'data' step still uses datagen.pl with -p cpc464 (no ZX_TARGET for CPC).
build-cpc464:
	$(MYMAKE) clean
	$(MYMAKE) PLATFORM=cpc464 config
	$(MYMAKE) PLATFORM=cpc464 data-cpc464
	$(MYMAKE) -f Makefile-cpc-flat build

# build-cpc464 linked for z88dk-ticks instead of a disc: ticks.bin and
# ticks.map, for the CPC tier U programs (#366, tests/lib/run-cpc-units.sh)
build-cpc464-ticks:
	$(MYMAKE) clean
	$(MYMAKE) PLATFORM=cpc464 config
	$(MYMAKE) PLATFORM=cpc464 data-cpc464
	$(MYMAKE) -f Makefile-cpc-flat -j$(or $(BUILD_JOBS),8) ticks

# T2-7: datagen invocation for CPC464 — uses -p cpc464 instead of -p zx$(ZX_TARGET).
# Only emits game_data_home.c and features.h; no banked-function machinery.
data-cpc464:
	$(DATAGEN) -p cpc464 -c -d $(GENERATED_DIR) $(GDATA_FILES) $(GDATA_PATCHES)

# CPC6128 (cpc-banked) forced build target, symmetric with build-cpc464:
# Makefile-cpc-banked, memory map S (#408): the whole engine and JSP (#412)
build-cpc6128:
	$(MYMAKE) clean
	$(MYMAKE) PLATFORM=cpc6128 config
	$(MYMAKE) PLATFORM=cpc6128 data-cpc6128
	$(MYMAKE) -f Makefile-cpc-banked build

# T3-7: datagen invocation for CPC6128 — -p cpc6128 (emits PLATFORM_CPC6128 +
# PLATFORM_CPC_BANKED). As data-cpc464, plus -B / -C: the dataset buffer and
# the codeset base of memory map S (Makefile.common, from memory_map.cpc-banked in etc/rage1-config.yml).
# B6-3/B6-4: cpc-banked is a BANKED platform, so (unlike cpc-flat) it also
# needs the generated banked-function definitions header: memory.h includes
# banked_function_defs.h under the banked-platform guard, and 00lowmem.c's
# trampolines reference it.  Generate it with -p cpc-banked so the table org
# comes from banking.cpc-banked.swap_window (0x4000), mirroring the generic
# ZX `data:` target.
data-cpc6128:
	$(DATAGEN) -p cpc6128 -B $(BANKED_DATASET_BASE_CPC) -C $(CODESET_ASSETS_BASE_CPC) -c -d $(GENERATED_DIR) $(GDATA_FILES) $(GDATA_PATCHES)
	./tools/generate_banked_function_defs.pl -p cpc-banked

###############################################
##
## TARGETS FOR TEST GAME BUILDS
##
###############################################

# contains all the test games
ALL_TEST_GAMES		= $(shell cd $(TEST_GAMES_DIR)/ && ls -1 )

# T2: split the test-game matrix by platform axis.
#   CPC_TEST_GAMES — games that build for the Amstrad CPC (cpc-flat/...).
#   ZX_TEST_GAMES  — everything else (the ZX 48/128 subset).
# The split keeps CPC binary output out of the ZX pass/fail log scrape and
# lets `make all-test-builds-zx` (toolchain.md T2 phase-exit criterion) build
# ONLY the ZX games.
# #375: a game is a CPC game when the platform it declares (the first
# PLATFORM line of its game_data/game_config/*.gdata, the rule of `make build`
# above) is a CPC one, whatever its name; any other game (PLATFORM zx48 or
# zx128, the legacy ZX_TARGET, or none) is in the ZX subset, as before.
# MANUAL_TEST_GAMES are exercised by hand (e.g. `make data-cpc464`), NOT by the
# automated all-test-builds matrix, and are excluded from BOTH subsets. Empty
# since R10 retired the only entry (cpc-a5-png-test, the full-colour CPC PNG
# converter test) along with the converter itself. Kept as a hook for future
# manual-only games.
MANUAL_TEST_GAMES	=
CPC_DECLARED_GAMES	= $(shell cd $(TEST_GAMES_DIR)/ && for g in *; do \
				p=$$(grep -hE '^\s*PLATFORM\s+\w+\s*$$' $$g/game_data/game_config/*.gdata 2>/dev/null \
					| head -1 | awk '{print tolower($$2)}'); \
				if [ "$${p#cpc}" != "$$p" ]; then echo $$g; fi; \
			  done)
CPC_TEST_GAMES		= $(filter-out $(MANUAL_TEST_GAMES),$(filter $(CPC_DECLARED_GAMES),$(ALL_TEST_GAMES)))
ZX_TEST_GAMES		= $(filter-out $(MANUAL_TEST_GAMES),$(filter-out $(CPC_DECLARED_GAMES),$(ALL_TEST_GAMES)))
# #364: a ZX game with a cpc464/game_data/ overlay also builds for the CPC
# 464; all-test-builds-cpc builds it as <game>-cpc464 (build-%-cpc464).  One
# with a cpc6128/game_data/ overlay builds for the CPC 6128 as
# <game>-cpc6128 (build-%-cpc6128, #414); so does a CPC 464 game with one
# (sub_bufs_cpc, #427)
CPC_OVERLAY_BUILDS	= $(addsuffix -cpc464,$(filter-out $(MANUAL_TEST_GAMES),$(shell cd $(TEST_GAMES_DIR)/ && \
				for g in $(ZX_TEST_GAMES); do [ -d $$g/cpc464/game_data ] && echo $$g; done))) \
			  $(addsuffix -cpc6128,$(filter-out $(MANUAL_TEST_GAMES),$(shell cd $(TEST_GAMES_DIR)/ && \
				for g in $(ZX_TEST_GAMES) $(CPC_TEST_GAMES); do [ -d $$g/cpc6128/game_data ] && echo $$g; done)))

# ---------------------------------------------------------------------------
# Task 7: PARALLEL SPLIT-DIR TEST BUILDS
#
# The all-test-builds* targets build each game in its OWN isolated copy of the
# source tree under build/_tests/<game>/, so several games build in parallel
# without sharing object files (engine/**/*.o, external/jsp/**/*.o) or repo-root
# artifacts (main.bin/.map, the game's TAP or CPC images). The tree is copied with
# `cp -a` (modern coreutils default --reflink=auto: a near-instant, near-zero
# disk CoW snapshot on btrfs; a plain copy elsewhere). Each game's artifacts
# stay intact in build/_tests/<game>/ for later visual testing.
#
# The default `make build` path is UNCHANGED — only these targets use split
# dirs. Two CLI-overridable knobs:
#   MAX_PARALLEL_JOBS  games built concurrently            (default 4)
#   BUILD_JOBS         inner -j per game on this path       (default 4)
# Serial run (single code path, degenerate case): MAX_PARALLEL_JOBS=1
#
# Adding a new test game needs NO change here: the ALL_TEST_GAMES glob + the
# ZX/CPC subset filters auto-discover it; it only needs its own build-<game>
# target (the existing convention).
# ---------------------------------------------------------------------------
MAX_PARALLEL_JOBS	?= 4
BUILD_JOBS		?= 4

SPLIT_TESTS_DIR		= $(BUILD_DIR)/_tests

# Top-level entries copied into each per-game snapshot: everything a build
# touches. Excludes .git, build/, docs/tests and stale repo-root artifacts.
SPLIT_COPY_ITEMS	= engine external tools lib etc games \
			  Makefile Makefile.common Makefile-48 Makefile-128 \
			  Makefile-zx48 Makefile-zx128 Makefile-cpc-flat Makefile-cpc-banked Makefile.game \
			  $(wildcard *.inc) $(wildcard crt0-*.asm)

# #462: a ZX 48K game (PLATFORM zx48) with a zx128/game_data/ overlay also
# builds for the 128K; all-test-builds and all-test-builds-zx build it as
# <game>-zx128 (build-%-zx128)
ZX_OVERLAY_BUILDS	= $(addsuffix -zx128,$(filter-out $(MANUAL_TEST_GAMES),$(shell cd $(TEST_GAMES_DIR)/ && \
				for g in $(ZX_TEST_GAMES); do [ -d $$g/zx128/game_data ] && \
					grep -qE '^\s*PLATFORM\s+zx48\s*$$' $$g/game_data/game_config/*.gdata && echo $$g; done)))

ZX_SPLIT_TARGETS	= $(addprefix test-build-split-,$(ZX_TEST_GAMES) $(ZX_OVERLAY_BUILDS))
CPC_SPLIT_TARGETS	= $(addprefix test-build-split-,$(CPC_TEST_GAMES) $(CPC_OVERLAY_BUILDS))

# Build one game in its own isolated tree copy and record OK/ERR in a RESULT
# file (scraped by the aggregate verdict). The recipe itself always succeeds so
# one game's failure does not abort the parallel batch (mirrors test-build-%).
# The log is beside the tree, not in it: the game's 'make clean' removes *.log
test-build-split-%:
	rm -rf $(SPLIT_TESTS_DIR)/$* 2>/dev/null; mkdir -p $(SPLIT_TESTS_DIR)/$*
	cp -a $(SPLIT_COPY_ITEMS) $(SPLIT_TESTS_DIR)/$*/
	# the top Makefile includes tests/Makefile
	cp -a --parents tests/Makefile $(SPLIT_TESTS_DIR)/$*/
	if $(MAKE) -s -C $(SPLIT_TESTS_DIR)/$* BUILD_JOBS=$(BUILD_JOBS) build-$* \
			>$(SPLIT_TESTS_DIR)/$*.log 2>&1 ; then \
		echo OK > $(SPLIT_TESTS_DIR)/$*/RESULT ; \
		printf '  %-26s Build OK\n' "$*" ; \
	else \
		echo ERR > $(SPLIT_TESTS_DIR)/$*/RESULT ; \
		printf '  %-26s ERRORS - see %s.log\n' "$*" "$(SPLIT_TESTS_DIR)/$*" ; \
	fi

# AU5: minimal_audio_cpc — minimal_cpc + a real CPC Arkos2 AY tracker song and
# SFX table.  Links the AT2 AKG player for +cpc (CPC PSG output via the 8255
# PPI), runs the music tick in the 50 Hz ISR, and plays a tracker SFX from a
# flow rule.  cpc-flat (cpc464) per AU5 PLATFORM-scope deviation (README §5.12);
# cpc6128 + games/default CPC SFX deferred to Phase T3/Phase 5.
build-minimal_audio_cpc:
	$(MYMAKE) clean
	$(MYMAKE) PLATFORM=cpc464 config target_game=$(TEST_GAMES_DIR)/minimal_audio_cpc
	$(MYMAKE) PLATFORM=cpc464 data-cpc464 target_game=$(TEST_GAMES_DIR)/minimal_audio_cpc
	$(MYMAKE) -f Makefile-cpc-flat build

# minimal_vortex2_cpc (#360): minimal_audio_cpc with a Vortex2 tracker; its
# PLATFORM selects build-cpc464
build-minimal_vortex2_cpc:
	$(MYMAKE) build target_game=$(TEST_GAMES_DIR)/minimal_vortex2_cpc

# minimal_jsp_cpc_mode1 (#355, D22): games/minimal_jsp as a cpc464 game in
# CPC_MODE 1 (4 colours, CPC_PNG_DATA art); its PLATFORM selects
# build-cpc464, and its cpc6128/ overlay builds with
# build-minimal_jsp_cpc_mode1-cpc6128 (#434)
build-minimal_jsp_cpc_mode1:
	$(MYMAKE) build target_game=$(TEST_GAMES_DIR)/minimal_jsp_cpc_mode1

# minimal_jsp_cpc_mode2 (#430): games/minimal_jsp as a cpc464 game in
# CPC_MODE 2 (80x25 cells, 2 colours, the ZX 1 bpp art as it is); its
# PLATFORM selects build-cpc464, and its cpc6128/ overlay builds with
# build-minimal_jsp_cpc_mode2-cpc6128
build-minimal_jsp_cpc_mode2:
	$(MYMAKE) build target_game=$(TEST_GAMES_DIR)/minimal_jsp_cpc_mode2

# minimal_jsp_cpc_mode0 (#431): games/minimal_jsp as a cpc464 game in
# CPC_MODE 0 (20x25 cells, 16 colours, CPC PNG art), with its own map; its
# PLATFORM selects build-cpc464, and its cpc6128/ overlay builds with
# build-minimal_jsp_cpc_mode0-cpc6128
build-minimal_jsp_cpc_mode0:
	$(MYMAKE) build target_game=$(TEST_GAMES_DIR)/minimal_jsp_cpc_mode0

# minimal_jsp_cpc_mode0_imask (#432): minimal_jsp_cpc_mode0 in CPC_MODE
# 0_IMASK (mode 0 with graph-only sprites, pen 0 transparent); its PLATFORM
# selects build-cpc464, and its cpc6128/ overlay builds with
# build-minimal_jsp_cpc_mode0_imask-cpc6128
build-minimal_jsp_cpc_mode0_imask:
	$(MYMAKE) build target_game=$(TEST_GAMES_DIR)/minimal_jsp_cpc_mode0_imask

# cpc-banked-test (#408, #378, #412, #418): the banked test game of the CPC
# 6128 build, memory map S: two banked datasets, a codeset in each of the
# banks 5, 6 and 7; it runs on an emulated 6128 (tier C,
# C-cpc-banked-test-cpc6128-*)
build-cpc-banked-test:
	$(MYMAKE) build-cpc6128 target_game=$(TEST_GAMES_DIR)/cpc-banked-test

# G7-4: synthetic CPC engine compile-test. Configures + datagens the
# 00cpc-compile-test game for cpc464, then COMPILE-ONLY type-checks the whole
# RAGE1 engine (engine/src/*.c) under +cpc against the live JSP backend.
# Linkage is intentionally not attempted (gfx.md Phase G7 phase-exit: "linkage
# may fail; that is acceptable"). The point is C-level type-checking.
build-00cpc-compile-test:
	$(MYMAKE) clean
	$(MYMAKE) PLATFORM=cpc464 config target_game=$(TEST_GAMES_DIR)/00cpc-compile-test
	$(MYMAKE) PLATFORM=cpc464 data-cpc464 target_game=$(TEST_GAMES_DIR)/00cpc-compile-test
	$(MYMAKE) -f Makefile-cpc-flat compile-test

# B6-3/B6-4 (step 4): cpc6128 sibling of build-00cpc-compile-test.  Configures +
# datagens the 00cpc-banked-compile-test game as cpc6128 (PLATFORM_CPC_BANKED),
# then COMPILE-ONLY type-checks the engine under +cpc with the banking
# codepaths ACTIVE (00lowmem.c / dataset.c / codeset.c / 00bswitch.c); see
# Makefile-cpc-banked. Linkage is intentionally not attempted.
build-00cpc-banked-compile-test:
	$(MYMAKE) clean
	$(MYMAKE) PLATFORM=cpc6128 config target_game=$(TEST_GAMES_DIR)/00cpc-banked-compile-test
	$(MYMAKE) PLATFORM=cpc6128 data-cpc6128 target_game=$(TEST_GAMES_DIR)/00cpc-banked-compile-test
	$(MYMAKE) -f Makefile-cpc-banked compile-test

# detailed build rules for each test game
build-minimal:
	$(MYMAKE) build target_game=$(TEST_GAMES_DIR)/minimal

build-blobs:
	$(MYMAKE) build target_game=$(TEST_GAMES_DIR)/blobs

build-crumbs:
	$(MYMAKE) build target_game=$(TEST_GAMES_DIR)/crumbs

build-mapgen:
	$(MYMAKE) clean
	cd $(TEST_GAMES_DIR)/mapgen && ../../tools/btilegen.pl game_data/png/test-tiles.png > game_data/btiles/autobtiles.gdata
	cd $(TEST_GAMES_DIR)/mapgen && ../../tools/mapgen.pl --screen-cols 24 --screen-rows 16 \
		--game-data-dir game_data --game-area-top 1 --game-area-left 1 \
		--hero-sprite-width 16 --hero-sprite-height 16 --auto-hotzones \
		--generate-check-map \
		game_data/png/test-tiles.png \
		game_data/png/demo-map-3x2-screens-24x16.png
	$(MYMAKE) ZX_TARGET=48 PLATFORM=zx48 config target_game=$(TEST_GAMES_DIR)/mapgen
	$(MYMAKE) ZX_TARGET=48 data
	$(MYMAKE) -f Makefile-zx48 build

build-damage_mode:
	$(MYMAKE) build target_game=$(TEST_GAMES_DIR)/damage_mode

build-get_weapon:
	$(MYMAKE) build target_game=$(TEST_GAMES_DIR)/get_weapon

build-monochrome:
	$(MYMAKE) build target_game=$(TEST_GAMES_DIR)/monochrome

build-vortex2:
	$(MYMAKE) build target_game=$(TEST_GAMES_DIR)/vortex2

build-sub_bufs_48:
	$(MYMAKE) build target_game=$(TEST_GAMES_DIR)/sub_bufs_48

build-sub_bufs_128:
	$(MYMAKE) build target_game=$(TEST_GAMES_DIR)/sub_bufs_128

# sub_bufs_cpc (#364, #427): the CPC SUB test game, for the CPC 464; its
# cpc6128/ overlay builds with build-sub_bufs_cpc-cpc6128
build-sub_bufs_cpc:
	$(MYMAKE) build target_game=$(TEST_GAMES_DIR)/sub_bufs_cpc

# loadscreen_cpc (#381): minimal_jsp_cpc_mode1 with a CPC LOADING_SCREEN,
# for the CPC 464; its cpc6128/ overlay builds with
# build-loadscreen_cpc-cpc6128
build-loadscreen_cpc:
	$(MYMAKE) build target_game=$(TEST_GAMES_DIR)/loadscreen_cpc

# loadscreen_wait_cpc (#436): loadscreen_cpc with LOADING_SCREEN ...
# WAIT_ANY_KEY, for the CPC 464; its cpc6128/ overlay builds with
# build-loadscreen_wait_cpc-cpc6128
build-loadscreen_wait_cpc:
	$(MYMAKE) build target_game=$(TEST_GAMES_DIR)/loadscreen_wait_cpc

# loadscreen_mode0_cpc, loadscreen_mode2_cpc (#442): loadscreen_cpc with
# LOADING_SCREEN ... CPC_MODE=0 and CPC_MODE=2, for the CPC 464; their
# cpc6128/ overlays build with build-loadscreen_mode0_cpc-cpc6128 and
# build-loadscreen_mode2_cpc-cpc6128
build-loadscreen_mode0_cpc:
	$(MYMAKE) build target_game=$(TEST_GAMES_DIR)/loadscreen_mode0_cpc

build-loadscreen_mode2_cpc:
	$(MYMAKE) build target_game=$(TEST_GAMES_DIR)/loadscreen_mode2_cpc

# palette_cpc (#433): minimal_jsp_cpc_mode1 with a CPC_SET_INK flow rule,
# for the CPC 464; its cpc6128/ overlay builds with build-palette_cpc-cpc6128
build-palette_cpc:
	$(MYMAKE) build target_game=$(TEST_GAMES_DIR)/palette_cpc

# palette_mono_cpc (#514): palette_cpc in CPC_MODE 1_MONO with a CPC_PALETTE,
# sprites in pens 1 to 3, for the CPC 464; its cpc6128/ overlay builds with
# build-palette_mono_cpc-cpc6128
build-palette_mono_cpc:
	$(MYMAKE) build target_game=$(TEST_GAMES_DIR)/palette_mono_cpc

build-minimal_jsp:
	$(MYMAKE) build target_game=$(TEST_GAMES_DIR)/minimal_jsp

build-default_jsp:
	$(MYMAKE) build target_game=$(TEST_GAMES_DIR)/default_jsp

# colour themes chosen in the menu (doc/design/COLOUR-THEMES.md), for the ZX 48K; its
# cpc6128/ overlay builds with build-colour_themes-cpc6128
build-colour_themes:
	$(MYMAKE) build target_game=$(TEST_GAMES_DIR)/colour_themes

# Phase A4: exercises the sibling-tree overlay mechanism end-to-end.
# Shared game_data/ + a zx128/ overlay that recolours the Live BTile.
build-overlay_shadow:
	$(MYMAKE) build target_game=$(TEST_GAMES_DIR)/overlay_shadow

# tutorial (#462): the example game of the tutorial (doc/tutorial/), a 48K
# game; its zx128/ overlay builds with build-tutorial-zx128 and its cpc464/
# overlay with build-tutorial-cpc464
build-tutorial:
	$(MYMAKE) build target_game=$(TEST_GAMES_DIR)/tutorial

# #462: the zx128 build of a ZX 48K game through its zx128/ overlay (the
# ZX_OVERLAY_BUILDS of all-test-builds and all-test-builds-zx)
build-%-zx128:
	$(MYMAKE) build target_game=$(TEST_GAMES_DIR)/$* PLATFORM=zx128

# #364: the cpc464 build of a ZX game through its cpc464/ overlay (the
# CPC_OVERLAY_BUILDS of all-test-builds-cpc)
build-%-cpc464:
	$(MYMAKE) build target_game=$(TEST_GAMES_DIR)/$* PLATFORM=cpc464

# #414: the cpc6128 build of a ZX game (or of a CPC 464 game, #427) through
# its cpc6128/ overlay (the CPC_OVERLAY_BUILDS of all-test-builds-cpc)
build-%-cpc6128:
	$(MYMAKE) build target_game=$(TEST_GAMES_DIR)/$* PLATFORM=cpc6128

# just a target for the default game for completeness
build-default: build

# generic rule for test builds
test-build-%:
	printf 'Building test game %.15s...' "'$*'..............."
	if ( ! $(MYMAKE) build-$* >$(BUILD_DIR)/build-$*.log 2>&1 ) then echo " Errors - see $(BUILD_DIR)/build-$*.log"; else echo " Build OK"; fi

# T2/Task 7: ZX-only test build. Builds ONLY the ZX games, each in its own
# isolated tree copy (test-build-split-%), MAX_PARALLEL_JOBS at a time. Verdict
# is scraped from the per-game RESULT files (a missing RESULT counts as a
# failure), so it is binary-safe and parallel-safe. -Otarget groups each game's
# progress line atomically under -j.
all-test-builds-zx:
	echo -n "START (zx): "
	date
	$(MYMAKE) check-input-includes
	$(MYMAKE) check-input-hal
	$(MAKE) -s -Otarget -j$(MAX_PARALLEL_JOBS) $(ZX_SPLIT_TARGETS)
	echo -n "END (zx): "
	date
	fail=0; for g in $(ZX_TEST_GAMES) $(ZX_OVERLAY_BUILDS); do \
		if [ "$$(cat $(SPLIT_TESTS_DIR)/$$g/RESULT 2>/dev/null)" != "OK" ]; then fail=1; fi; \
	done; \
	if [ $$fail -ne 0 ]; then \
		echo "*** Some ZX tests failed ***"; \
		exit 1; \
	else \
		echo "All ZX tests succeeded"; \
		exit 0; \
	fi

# T2/Task 7: CPC-only test build. Builds the CPC games (cpc-flat/...), each in
# its own isolated tree copy. Kept separate from the ZX target per toolchain.md's
# per-platform matrix.
all-test-builds-cpc:
	echo -n "START (cpc): "
	date
	$(MAKE) -s -Otarget -j$(MAX_PARALLEL_JOBS) $(CPC_SPLIT_TARGETS)
	echo -n "END (cpc): "
	date
	fail=0; for g in $(CPC_TEST_GAMES) $(CPC_OVERLAY_BUILDS); do \
		if [ "$$(cat $(SPLIT_TESTS_DIR)/$$g/RESULT 2>/dev/null)" != "OK" ]; then fail=1; fi; \
	done; \
	if [ $$fail -ne 0 ]; then \
		echo "*** Some CPC tests failed ***"; \
		exit 1; \
	else \
		echo "All CPC tests succeeded"; \
		exit 0; \
	fi

# the ZX test games, one by one in this tree; the CPC games are left out
# until they build again (#120 phase 2): all-test-builds-cpc builds them
all-test-builds:
	echo -n "START: "
	date
	for i in $(ZX_TEST_GAMES) $(ZX_OVERLAY_BUILDS); do $(MYMAKE) test-build-$$i; done | tee $(BUILD_DIR)/all-test-builds.log
	echo -n "END: "
	date
	if ( grep -i Errors $(BUILD_DIR)/all-test-builds.log ) then \
		echo "*** Some tests failed ***"; \
		exit 1; \
	else \
		echo "All tests succeeded"; \
		exit 0; \
	fi

###############################################
##
## STATIC CHECKS (Phase IN1-3 onwards)
##
###############################################

# Phase IN1-3: guard that no NEW file under engine/banked_code/ pulls
# z88dk's <input.h> directly. Allowed exceptions are frozen in
# tools/check-input-include-guard.sh and documented in
# doc/obsolete/multiplatform-plan/input-baseline-coverage.md §IN1-3.
check-input-includes:
	bash tools/check-input-include-guard.sh

# Phase IN3-5: stricter guard that no engine source outside the HAL
# allowlist (rage1/input.h, rage1/input_zx.h, engine/src/input.c)
# references any legacy z88dk-input symbol. This is the IN3-exit
# invariant — see doc/obsolete/multiplatform-plan/input.md §5 Phase IN3-5.
check-input-hal:
	bash tools/check-input-hal-clean.sh

###############################################
##
## TEST SUITE (tests/Makefile, doc/testing/TEST-PLAN.md)
##
###############################################

include tests/Makefile

endif
