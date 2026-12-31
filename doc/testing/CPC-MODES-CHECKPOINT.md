# CPC video modes: owner checkpoint (end of phase 6)

Epic #420, phase 6, task 6.7 (#434). One demo game per `CPC_MODE` value,
each built for the CPC 464 and the CPC 6128, with its tier C reference
screenshots. The modes are described in
[USAGE-OVERVIEW.md](../design/USAGE-OVERVIEW.md), "CPC video modes", and in
[DATAGEN.md](../design/DATAGEN.md), `CPC_MODE`.

## How to look at a demo

From the root of a RAGE1 checkout of this branch, build the demo, then
boot its `game-<platform>.dsk` in Caprice32 (the build leaves it in the root):

```
make build target_game=games/<game> PLATFORM=<cpc464|cpc6128>
```

On a CPC 464:

```
~/src/cpc/caprice32/cap32 -c ~/src/cpc/caprice32/cap32.cfg -O system.model=0 -O system.ram_size=64 -O rom.slot07=amsdos.rom -O system.limit_speed=1 -a $'run"GAME.\n' game-cpc464.dsk
```

On a CPC 6128:

```
~/src/cpc/caprice32/cap32 -c ~/src/cpc/caprice32/cap32.cfg -O system.model=2 -O system.ram_size=128 -O rom.slot07=amsdos.rom -O system.limit_speed=1 -a $'run"GAME.\n' game-cpc6128.dsk
```

The game starts by itself (the menu of the `minimal_jsp*` games waits for
no key). `P` walks the hero right, `O` left, `Q` up, `A` down, `SPACE`
fires; `default_jsp` stops at its menu: `1` (keyboard), then any key (e.g.
`X`) at the intro screen. F10 quits Caprice32. `make mem` after the build shows the
memory the game uses.

Each tier C case is `tests/cpc/<case>/`: its `test.conf` says what it
does, and `ref/C-<case>.png` is Caprice32's screenshot of the reference
run (nothing compares the PNG: the case compares the screen state,
`ref/C-<case>.cpcscr`). `make test-cpc ONLY=C-<case>,...` runs them.

## The modes

### `1_MONO`: mode 1, 2 colours — `games/minimal_jsp` (through its `cpc464/` and `cpc6128/` overlays)

```
make build target_game=games/minimal_jsp PLATFORM=cpc464
make build target_game=games/minimal_jsp PLATFORM=cpc6128
```

- `tests/cpc/minimal_jsp-cpc464-boot/ref/C-minimal_jsp-cpc464-boot.png`
- `tests/cpc/minimal_jsp-cpc464-walk/ref/C-minimal_jsp-cpc464-walk.png`
- `tests/cpc/minimal_jsp-cpc464-f1/ref/C-minimal_jsp-cpc464-f1.png` (memory map F1)
- `tests/cpc/minimal_jsp-cpc6128-boot/ref/C-minimal_jsp-cpc6128-boot.png`
- `tests/cpc/minimal_jsp-cpc6128-walk/ref/C-minimal_jsp-cpc6128-walk.png`

### `1`: mode 1, 4 colours — `games/minimal_jsp_cpc_mode1`

```
make build target_game=games/minimal_jsp_cpc_mode1 PLATFORM=cpc464
make build target_game=games/minimal_jsp_cpc_mode1 PLATFORM=cpc6128
```

- `tests/cpc/minimal_jsp_cpc_mode1-cpc464-boot/ref/C-minimal_jsp_cpc_mode1-cpc464-boot.png`
- `tests/cpc/minimal_jsp_cpc_mode1-cpc464-walk/ref/C-minimal_jsp_cpc_mode1-cpc464-walk.png`
- `tests/cpc/minimal_jsp_cpc_mode1-cpc6128-boot/ref/C-minimal_jsp_cpc_mode1-cpc6128-boot.png`
- `tests/cpc/minimal_jsp_cpc_mode1-cpc6128-walk/ref/C-minimal_jsp_cpc_mode1-cpc6128-walk.png`

### `1_IMASK`: mode 1, 4 colours, graph-only sprites — `games/default_jsp` (through its `cpc464/` and `cpc6128/` overlays)

```
make build target_game=games/default_jsp PLATFORM=cpc464
make build target_game=games/default_jsp PLATFORM=cpc6128
```

- `tests/cpc/default_jsp-cpc464-menu/ref/C-default_jsp-cpc464-menu.png`
- `tests/cpc/default_jsp-cpc464-intro/ref/C-default_jsp-cpc464-intro.png`
- `tests/cpc/default_jsp-cpc464-start/ref/C-default_jsp-cpc464-start.png`
- `tests/cpc/default_jsp-cpc464-stairs/ref/C-default_jsp-cpc464-stairs.png`
- `tests/cpc/default_jsp-cpc6128-menu/ref/C-default_jsp-cpc6128-menu.png`
- `tests/cpc/default_jsp-cpc6128-intro/ref/C-default_jsp-cpc6128-intro.png`
- `tests/cpc/default_jsp-cpc6128-start/ref/C-default_jsp-cpc6128-start.png`
- `tests/cpc/default_jsp-cpc6128-stairs/ref/C-default_jsp-cpc6128-stairs.png`

### `2`: mode 2, 80x25 cells, 2 colours — `games/minimal_jsp_cpc_mode2`

```
make build target_game=games/minimal_jsp_cpc_mode2 PLATFORM=cpc464
make build target_game=games/minimal_jsp_cpc_mode2 PLATFORM=cpc6128
```

- `tests/cpc/minimal_jsp_cpc_mode2-cpc464-boot/ref/C-minimal_jsp_cpc_mode2-cpc464-boot.png`
- `tests/cpc/minimal_jsp_cpc_mode2-cpc464-walk/ref/C-minimal_jsp_cpc_mode2-cpc464-walk.png`
- `tests/cpc/minimal_jsp_cpc_mode2-cpc6128-boot/ref/C-minimal_jsp_cpc_mode2-cpc6128-boot.png`
- `tests/cpc/minimal_jsp_cpc_mode2-cpc6128-walk/ref/C-minimal_jsp_cpc_mode2-cpc6128-walk.png`

### `0`: mode 0, 20x25 cells, 16 colours — `games/minimal_jsp_cpc_mode0`

```
make build target_game=games/minimal_jsp_cpc_mode0 PLATFORM=cpc464
make build target_game=games/minimal_jsp_cpc_mode0 PLATFORM=cpc6128
```

- `tests/cpc/minimal_jsp_cpc_mode0-cpc464-boot/ref/C-minimal_jsp_cpc_mode0-cpc464-boot.png`
- `tests/cpc/minimal_jsp_cpc_mode0-cpc464-walk/ref/C-minimal_jsp_cpc_mode0-cpc464-walk.png`
- `tests/cpc/minimal_jsp_cpc_mode0-cpc6128-boot/ref/C-minimal_jsp_cpc_mode0-cpc6128-boot.png`
- `tests/cpc/minimal_jsp_cpc_mode0-cpc6128-walk/ref/C-minimal_jsp_cpc_mode0-cpc6128-walk.png`

### `0_IMASK`: mode 0, 16 colours, graph-only sprites — `games/minimal_jsp_cpc_mode0_imask`

```
make build target_game=games/minimal_jsp_cpc_mode0_imask PLATFORM=cpc464
make build target_game=games/minimal_jsp_cpc_mode0_imask PLATFORM=cpc6128
```

- `tests/cpc/minimal_jsp_cpc_mode0_imask-cpc464-boot/ref/C-minimal_jsp_cpc_mode0_imask-cpc464-boot.png`
- `tests/cpc/minimal_jsp_cpc_mode0_imask-cpc464-walk/ref/C-minimal_jsp_cpc_mode0_imask-cpc464-walk.png`
- `tests/cpc/minimal_jsp_cpc_mode0_imask-cpc6128-boot/ref/C-minimal_jsp_cpc_mode0_imask-cpc6128-boot.png`
- `tests/cpc/minimal_jsp_cpc_mode0_imask-cpc6128-walk/ref/C-minimal_jsp_cpc_mode0_imask-cpc6128-walk.png`

All the cases of one mode in one run, e.g. for `1`:

```
make test-cpc ONLY=C-minimal_jsp_cpc_mode1-cpc464-boot,C-minimal_jsp_cpc_mode1-cpc464-walk,C-minimal_jsp_cpc_mode1-cpc6128-boot,C-minimal_jsp_cpc_mode1-cpc6128-walk
```
