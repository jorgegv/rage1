# `engine/src/cpc/` — translated cpctelera primitives

Per the cross-platform plan **Option (b)** decision
(`doc/obsolete/multiplatform-plan/cpc-renderer.md` §4.2 / §6, Phase R1-5):
cpctelera is **all `sdas`-dialect Z80 assembly**, and z88dk ships no
`sdasz80` (its `z80asm` cannot parse `sdas`). So the CPC primitives RAGE1
needs are **hand-translated `sdas` → z88dk-`z80asm`** and committed here,
then built as ordinary engine asm by `zcc +cpc -compiler=sdcc`. cpctelera
was vendored as the `external/cpctelera/` submodule (reference only, never
compiled); that submodule was **removed at R10** (see
`doc/obsolete/multiplatform-plan/cpc-renderer.md` §0), leaving these hand-translations
as the engine's only CPC primitives.

Each translation is an LGPL-3.0-derived work (cpctelera © ronaldo /
Fremos / Cheesetea / ByteRealms); cpctelera's copyright + LGPL notice are
retained, and the upstream commit SHA each file derives from is recorded
below.

## Upstream provenance

All translations below derive from cpctelera commit **`662fc885`** — the pin
of the former `external/cpctelera` submodule (removed at R10).

## Translated primitives (R2 video + IN6 input)

| File | C symbol(s) | Translated from (cpctelera `src/…`) |
|---|---|---|
| `cpct_video.asm` | `cpct_setVideoMode`, `cpct_setPALColour`, `cpct_setBorder`, data `_cpct_mode_rom_status` | `video/cpct_setVideoMode.asm`+`_cbindings.s`, `video/cpct_setPALColour.asm`+`_cbindings.s`, `video/videomode.s`, `firmware/cpc_mode_rom_status.s`, GA border-ink set (`cpct_setBorder`, formerly in the deleted `cpct_gfx_m1.asm`) |
| `cpct_keyboard.asm` (IN6) | `cpct_scanKeyboard`, `cpct_scanKeyboard_f`, `cpct_isKeyPressed` (fastcall), `cpct_isAnyKeyPressed_f`, data `_cpct_keyboardStatusBuffer` (10 bytes) | `keyboard/cpct_scanKeyboard.s`, `keyboard/cpct_scanKeyboard_f.s`, `keyboard/cpct_isKeyPressed.s`, `keyboard/cpct_isAnyKeyPressed_f.s`, `keyboard/keyboard.s` |

**Note on `cpct_video.asm`:** the video-mode, palette and border primitives
have no caller while the CPC part of `gfx_jsp.c` is parked (task 1.6); they
are used by `gfx_init` on CPC again from task 2.2.

**Note on `cpct_keyboard.asm` (IN6):** faithful translations (no behavioural
change) of cpctelera's keyboard primitives. They back the real CPC input HAL
bodies in `engine/src/input*.c` and the `input_*` macros in
`rage1/input_cpc.h` (Phase IN6). `cpct_isKeyPressed` keeps the
`__z88dk_fastcall` ABI (keyID in HL: high byte = bit mask, low byte = matrix
line); the scan routines self-manage DI/EI, so they are safe to call from the
main-loop call site (`input_scan()` in `check_controller()`).

## Translation conventions (sdas → z80asm)

- `.module X` → `MODULE X`; `.globl s` → `PUBLIC s` (definer) / `EXTERN s` (user).
- sdas global label `_sym::` → `PUBLIC _sym` + `_sym:`.
- Immediate prefix dropped: `ld a,#0x07` → `ld a,0x07`; binary `#0b…` → hex.
- `.equ N,v` → `defc N = v`; `.db`→`DEFB`; `.ds n`→`DEFS n`.
- Implicit-A arithmetic made explicit where required: `add l`→`add a,l`,
  `adc h`→`adc a,h` (`sub`/`and`/`or`/`xor r` keep their single-operand form).
- `ld a,(iy)` → `ld a,(iy+0)`.

The C-callable ABI (`__z88dk_fastcall` / `__z88dk_callee`) is preserved
exactly, so no symbol renaming is needed at the C boundary.
