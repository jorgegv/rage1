# CPC renderer library: vendoring + integration

> # ⚠ SUPERSEDED 2026-06-05 — CPC graphics engine is now JSP, not cpctelera
>
> **cpctelera is fully revoked** (README [§5.13](README.md#513-cpc-graphics-engine-switched-from-cpctelera-to-jsp-cpctelera-fully-revoked)).
> The CPC graphics backend is **JSP in CPC mode** (`GFX_BACKEND=jsp`,
> platform-discriminated), which gives **pixel-smooth (1 px) horizontal
> movement**.
>
> **Explored & discarded — no 1-px horizontal movement.** cpctelera (and
> byte-aligned CPC sprite libraries in general — e.g. cpcrslib) were evaluated
> and rejected as the RAGE1 CPC sprite engine: a byte-aligned blitter can only
> place sprites on byte boundaries, so the finest horizontal step it can render
> is one screen byte = **2 px in Mode 0, 4 px in Mode 1, 8 px in Mode 2**. None
> can do single-pixel horizontal motion. JSP — a **realtime-shift** sprite
> engine (it shifts pixels at draw time rather than pre-shifting byte-aligned
> frames) — delivers 1-px movement, which is why it was chosen instead. The
> interim cpctelera-based `gfx_cpctel` backend was therefore retired and the
> `external/cpctelera` submodule removed in **R10**.
>
> The **current** CPC-renderer plan is
> **[§0 below](#0-current-plan-cpc-graphics-engine--jsp-phases-r6r10)**
> (phases **R6–R10**).
>
> Everything from **§1 onward** (the cpctelera library survey, licence
> audit, submodule layout, sdas→z80asm translation workflow, and the
> original phases **R1–R5**) is **retained as history**. R1–R5 were
> executed and produced the *interim* `gfx_cpctel` backend (retired at R10);
> they are not deleted because the hand-translated CPC hardware-I/O primitives
> they produced are **kept, with their cpctelera credit intact** (see §0.6).

## 0. CURRENT PLAN: CPC graphics engine = JSP (phases R6–R10)

This section is the authoritative CPC-renderer plan as of 2026-06-05.
It replaces R1–R5. Cross-cutting rationale and the per-doc ripple table
live in README §5.13 / §5.13a.

### 0.1 Position

JSP is the SP1-derived sprite library already vendored at `external/jsp`
and **already a first-class RAGE1 graphics backend** (`GFX_BACKEND=jsp`,
in production on ZX via `engine/src/gfx_jsp.c` / `gfx_jsp.h`). JSP now has
full CPC support: `CPC_MODE1` (4 pens, 320 px), **1-pixel horizontal
positioning via runtime rotation tables (no pre-shifting)**, masked
deferred-recompositing rendering, and vendored PNG→asset converters. It
builds natively with `zcc +cpc -compiler=sdcc` — so the cpctelera↔z88dk
SDCC-fork compatibility problem that dominated R1–R5 simply does not exist.

Practical references in the JSP checkout:
[external/jsp/doc/CPC-USAGE.md](../../../external/jsp/doc/CPC-USAGE.md)
(build flags, the mode+palette setup `main` must do, asset-tool
invocations), [external/jsp/doc/CPC-ASSETS-FORMAT.md](../../../external/jsp/doc/CPC-ASSETS-FORMAT.md)
(exact per-mode byte layouts), and the JSP `Makefile`'s `cpc-run-test`
target / `CPC_CFLAGS` as a working build reference.

### 0.2 Mode

Phase-1 target is JSP **`CPC_MODE1`** (regular, **not** `CPC_MODE1_MONO`,
not the `*_FAST` byte-aligned variants) — 4 pens, 320 px, per-pixel
colour, 1 px X. Mode 0/2 and the MONO/FAST variants are deferred (README
§5.13a). The two-layer colour model (README §5.5) and JSP's compile-time
mode guard accommodate them later without API change.

### 0.3 Backend selection (no new `GFX_BACKEND` value)

Per README §5.4 the value is the library short-name, so JSP on CPC is the
**same `jsp` backend** as on ZX. The CPC build is chosen by the `PLATFORM`
axis (cpc-flat / cpc-banked → `BUILD_FEATURE_PLATFORM_CPC_*`). The
graphics HAL diverges for CPC inside the existing JSP backend, either as
`#ifdef BUILD_FEATURE_PLATFORM_CPC_*` sections in `gfx_jsp.{c,h}` or in a
sibling `gfx_jsp_cpc.{c,h}` pulled in under that guard — an execution-time
implementation choice. The retired `cpctel` backend's
`BUILD_FEATURE_GFX_BACKEND_CPCTEL` macro and `gfx_cpctel.{c,h}` are
removed at R10.

### 0.4 Phases

**R6 — JSP `+cpc` build integration into RAGE1.** Add the CPC arm to the
JSP wiring in `Makefile.common` (today it only wires JSP for `+zx`): when
`GFX_BACKEND=jsp` and `PLATFORM` is a CPC target, compile
`external/jsp/lib/*.{c,asm}` **plus** `external/jsp/lib/cpc/*.asm`, and
pass JSP's required CPC flags — `-DJSP_TARGET_CPC -Ca-DJSP_TARGET_CPC`,
the mode guard `-DCPC_MODE1 -Ca-DCPC_MODE1`, the assembler include root
`-Ca-I external/jsp`, and reconcile JSP's `REGISTER_SP` / data-block
placement (`0x9800–0xBFFF`) with RAGE1's CPC memory map (banking.md;
note RAGE1 places the screen at `0xC000` like JSP). Deliverable: a trivial
RAGE1-side translation unit compiles and links JSP-CPC. *(Replaces R1/R2 —
no submodule add, no sdas translation.)*

**R7 — `gfx_jsp` CPC platform sections.** Implement the CPC arm of the
JSP HAL: `gfx_init` programs **Mode 1 + the pen palette before the first
`jsp_redraw`** (JSP leaves this to the caller — use the kept
`engine/src/cpc/cpct_video.asm` `cpct_setVideoMode`/`cpct_setPALColour`
primitives, or a RAGE1 equivalent); 16-bit X coordinates (already widened
by G4); `attr`/colour API inert (README §5.5); the remaining `gfx_*`
macros map straight to `jsp_*` exactly as the ZX JSP backend does today.
Compile-test against the existing CPC compile-test game. *(Replaces R4 /
the JSP half of G7–G8; mirrored as gfx.md G10.)*

**R8 — JSP CPC asset pipeline.** Re-point `tools/cpc_asset_convert.pl` to
wrap JSP's converters instead of `cpct_img2tileset`:
`external/jsp/tools/cpcgfx.pl --mode 1` for colour sprites/tiles
(`-g sprite_mask`→MASK2 / `-g sprite_load`→LOAD1 / `-g tile`;
`--extra-top-rows --extra-bottom-row` for sprites; `--multicolor`
+ `--palette-symbol` for >2 pens) and `external/jsp/tools/gfxgen.pl` for
1bpp/mono. These emit **Z80 ASM**, so the build links the generated
`.asm` (not generated C). Wire the datagen CPC dispatch branch (assets A3)
to call it. Re-evaluate the README §5.9 mono BTile path: JSP's blitter can
expand 1bpp `gfxgen.pl` output at blit time, potentially removing the
need for the bespoke 512-byte LUT. *(Replaces R3/A5; mirrored as
assets.md A8.)*

**R9 — migrate `games/minimal_cpc` to `GFX_BACKEND=jsp`; converge it on
`games/minimal`; prove pixel-smooth.** Do this in **two ordered steps so a
pixel diff is attributable** (the backend change and the content change must
not land in one rebaseline):

- **R9a — backend switch only, content unchanged.** Build the *current*
  `games/minimal_cpc` with `GFX_BACKEND=jsp` on cpc-flat, verify **1 px**
  hero movement in Caprice32 (this closes the parked cell-granular task,
  `.prompts/2026-06-05.md` Task 1), and **rebaseline** TS3 (pixel-smooth
  output legitimately differs from the cell-granular `cpctel` baseline).
  This proves JSP parity in isolation.
- **R9b — converge content onto `games/minimal` + reuse assets** (README
  §5.13b), as a second commit with its own deliberate rebaseline.

**What "converge" means (the target shape — resolves the content divergence
between the two games):** `games/minimal` and `games/minimal_cpc` are *not*
the same game today — `minimal` has an 8-frame Hero + `Bullet01`; `minimal_cpc`
has a 2-frame Hero + `Enemy` + a `Wall` btile + a wide-movement screen. The
target is a **single shared `game_data/` = the union both platforms build**
(8-frame Hero, `Live`, `Bullet01`, **and** `Enemy`/`Wall`), with only genuinely
platform-specific bits (CPC palette/colour, the CPC `menu.c` from IN6) in a
`cpc*/game_data/` + `cpc*/game_src/` overlay. Assets are reused via the
assets.md **A8-7** text-mode→PNG bridge (the ZX games author sprites/btiles as
`PIXELS`/`MASK` ASCII; the JSP CPC tools reach them through a synthesised PNG).

**Constraints (do not regress already-shipped work):**
- **Preserve the G8a coverage.** `games/minimal_cpc` is where G8a's 16-bit
  sprite-X (>255) and right-edge bounds-clamp work landed; its regression
  evidence is the **multiple** `g8a-*` baselines in the game dir
  (`g8a-fullwidth-two-enemies-past-x255`, `g8a-rightedge-bounds-clamp`,
  `g8a-blob2-right-region`), which need the `Enemy` sprite + a full-width
  movement screen. Keep those scenarios (Enemy + wide screen) in the
  converged game / its CPC overlay, and migrate **all** the `g8a-*`
  baselines — not a single one — into `tests/00regression/`. Do **not**
  drop them in the rewrite.
- **Widening `minimal`'s shared core touches a ZX regression game.** Any
  asset added to the shared `game_data/` (e.g. `Enemy`/`Wall`) changes the
  ZX build of `minimal`, so re-baseline `minimal` on ZX in the same step
  (§9 phase-exit: ZX `tests/00regression/` stays green). If keeping
  `minimal` ZX-byte-frozen is preferred instead, move the Enemy/wide
  coverage to a different CPC game (e.g. `default`) and say so — but the
  default plan is the union-core above.

End goal: building `games/minimal` for a CPC `PLATFORM` works off the shared
core, and the CPC-only stub is on track for retirement at testing.md TS6.

**R10 — retire the interim backend + remove cpctelera. DONE (2026-06-06).**
Deleted `engine/src/gfx_cpctel.{c,h}` and `BUILD_FEATURE_GFX_BACKEND_CPCTEL`;
migrated `games/minimal_audio_cpc` and `games/00cpc-compile-test` to
`GFX_BACKEND=jsp`; retired `games/cpc-a5-png-test`; removed the
`cpct_img2tileset` full-colour converter wiring from `datagen.pl` (plus the
`cpc_asset_convert.pl` wrapper, the `install-cpctelera-converters.sh` installer,
and the matching CI / Dockerfile steps); `git rm external/cpctelera` and dropped
its `.gitmodules` stanza. **`engine/src/cpc/` was kept UNCHANGED** — all four
asm files (`cpct_video.asm`, `cpct_gfx_m1.asm`, `cpct_strings_m1.asm`,
`cpct_keyboard.asm`) plus `asmdata_cpc.c` stay, with their cpctelera
attribution headers intact (§0.6); JSP links them as its CPC HW-I/O layer.
ZX output is byte-identical and `games/minimal_cpc` renders unchanged. Audio
(R5-4) was already cpctelera-independent; input (R5-5) keeps using
`cpct_keyboard.asm`.

### 0.5 Banking / firmware primitives (cross-ref banking.md)

cpctelera's `cpct_pageMemory()` and `cpct_disableFirmware()` are **not**
adopted. Bank switching on cpc-banked is a ~6-byte direct Gate-Array MMR
write (port `0x7F00`), and firmware/ROM disable is a direct Gate-Array
write — both already the preferred answers in banking.md (OQ-B2). The
cpc-flat stack-budget estimate (previously sized off cpctelera's ~60 B
deepest frame) is re-measured against JSP's actual call depth.

### 0.6 Kept cpctelera-derived primitives — **credit preserved**

The hand-translated CPC hardware-I/O sources under `engine/src/cpc/` stay.
They are cpctelera-derived by lineage but compile standalone under z88dk
with no cpctelera library dependency. **Their cpctelera attribution / credit
comments are kept verbatim** — this code genuinely comes from cpctelera and
credit is given where it is due. We drop the *library and the
`external/cpctelera` submodule*, never the acknowledgement. Each kept file
retains its "hand-translated from cpctelera <pinned-commit>, © ronaldo /
cpctelera project, LGPL-3.0" header. Kept: `cpct_video.asm` (mode/palette),
`cpct_keyboard.asm` (PPI keyboard scan), `cpct_getScreenPtr` +
`cpct_setBorder` (`cpct_gfx_m1.asm`). The LGPL-3.0 attribution note from
§3 (licence audit) therefore remains live for these files even though the
submodule is gone.

---

> **History below (§1–§8, phases R1–R5): the original cpctelera plan,
> superseded by §0. Retained for provenance.**

This document was the **library-selection and vendoring plan** for the Amstrad
CPC graphics backend of cross-platform RAGE1. It picks the library, audits
its licence, defines the submodule layout and how its runtime gets built
into RAGE1, covers the library-specific asset converters, and proposes a
phased integration plan.

It sits inside the wider multi-platform plan:

- The HAL surface that this backend implements (`gfx_*` API, including any
  audit changes to remove ZX assumptions) is owned by `gfx.md`. This
  document only assumes such a surface exists and that the CPC backend
  file is `gfx_cpctel.c` (paralleling the existing `engine/src/gfx_sp1.c` and
  `engine/src/gfx_jsp.c`).
- The general asset pipeline (shared `.gdata` core, per-platform overlays,
  `datagen.pl` / `mapgen.pl` / `btilegen.pl` changes) is owned by
  `assets.md`. Here we cover only the **library-specific** asset
  converters (`cpct_img2tileset`, `cpct_img2sprites`).
- The platform/build matrix, per-platform `Makefile-cpc-flat` /
  `Makefile-cpc-banked`, BASIC loader,
  and CDT/DSK packaging are owned by `toolchain.md`. This document
  covers only the **library-specific** toolchain bits (SDCC version,
  build-system collision avoidance, link-time integration).
- Banking, audio and input are owned by `banking.md`, `audio.md` and
  `input.md` respectively. We note in passing what cpctelera covers in
  those areas (it is a full framework, not just a renderer), but defer
  real design there.

### JSP precedent

The repo already establishes the "vendor an external Z80 graphics library
as a git submodule under `external/<libname>` and wire it into the build
via `Makefile.common`" pattern via JSP. Concretely:

- `.gitmodules` declares `external/jsp` pointing at
  `https://github.com/jorgegv/jsp.git`, branch `main`.
- `Makefile.common:127-134` sets `JSP_DIR = external/jsp` and, when the
  feature flag is on, pulls `external/jsp/lib/*.c` into `CSRC`,
  `external/jsp/lib/*.asm` into `ASMSRC`, and adds `external/jsp/include`
  to the include path. The library is compiled inline by the host
  toolchain (`zcc +zx`) with no subbuild.
- Vendoring commit `cc8e942` ("jsp: vendor JSP sprite library as git
  submodule at external/jsp") changed exactly four files: `.gitmodules`,
  `Makefile.common`, the submodule pointer, and `.github/workflows/`
  (`--recurse-submodules` checkout in CI).
- The HAL-side mapping lives in `engine/src/gfx_jsp.c` + matching header
  `engine/include/rage1/gfx_jsp.h`. The generic `gfx.c`/`gfx.h` dispatch
  to either `gfx_sp1.c` or `gfx_jsp.c` at build time via
  `BUILD_FEATURE_SPRITE_ENGINE_*` macros.

This document proposes following exactly that pattern, with the
adjustments forced by cpctelera being a much larger and more opinionated
library than JSP.

---

## 1. Library survey

Three serious candidates plus one quick disqualification.

### 1.1 cpctelera

- **What**: "Astonishingly fast Amstrad CPC game engine for C developers"
  — a full low-level framework, not just a sprite library.
- **Source / docs**:
  - Repo: `https://github.com/lronaldo/cpctelera`
  - Reference manual: `http://lronaldo.github.io/cpctelera/`
- **Scope**: organised into discrete modules under `cpctelera/src/`:
  - `sprites/` — masked / unmasked / blended sprite blits, flipped
    variants for modes 0/1/2, tile-aligned fast paths (e.g.
    `cpct_drawSprite`, `cpct_drawSpriteMasked`, `cpct_drawSpriteBlended`,
    `cpct_drawTileAligned2x8`)
  - `easytilemaps/` — tilemap rendering for 2x4-byte tiles
    (`cpct_etm_drawTilemap2x4_f`, `cpct_etm_drawTileBox2x4`,
    `cpct_etm_drawTileRow2x4`)
  - `video/` — modes 0/1/2 setup, palette (HW + firmware), VSYNC,
    double-buffering, scrolling
  - `audio/` — Arkos Tracker player (`cpct_akp_musicPlay`,
    `cpct_akp_musicInit`, `cpct_akp_SFXPlay`, fade)
  - `keyboard/` — fast scan + state query (`cpct_scanKeyboard`,
    `cpct_isKeyPressed`)
  - `firmware/` — disable/re-enable firmware, ROM enable/disable,
    interrupt handler hooks
  - `memutils/` — `cpct_memcpy`, `cpct_memset`, `cpct_pageMemory`, banking
    macros
  - `strings/` — ROM-charset string/character draw without firmware
  - `bitarray/` — 1/2/4-bit packed array helpers
  - `random/`, `macros/` — misc utilities
- **Implementation language**: ~86% C, with hot paths (sprite blits,
  tilemap row writers, keyboard scan) in Z80 assembly. Calling
  conventions are SDCC-native, with explicit `__z88dk_callee` /
  `__z88dk_fastcall` annotations on many functions — relevant later.
- **Compiler**: built around **SDCC**, with a private bundled SDCC tree
  (`cpctelera/tools/sdcc-3.6.8-r9946/`) used by default. The
  `__z88dk_callee` and `__z88dk_fastcall` annotations mean the same C
  sources can be compiled by z88dk's patched SDCC (currently 4.3.x as
  of z88dk v2.3/v2.4).
- **Toolchain**: ships a complete build system:
  - `cpct_mkproject` scaffolds a new project tree with a fixed
    `cfg/build_config.mk` + `Makefile` template
  - bundled tools: SDCC 3.6.8, iDSK 0.13, Hex2Bin 2.0, 2cdt, Arkos
    Tracker, an emulator launcher
  - asset converters: `cpct_img2tileset` and `cpct_bin2c` as Bash
    scripts in `cpctelera/tools/scripts/`; **sprite-sheet conversion**
    is provided by the `IMG2SPRITES` Makefile macro in
    `cpctelera/cfg/global_functions.mk`, which wraps `cpct_img2tileset`
    with sprite-oriented flags (it is **not** a separate script). Plus
    `cpct_pack` (RLE/aPLib packer wrapper) and the underlying Img2CPC
    binary by Augusto Ruiz.
  - host OS support: Linux, OSX, Windows-via-Cygwin
- **Licence**: GNU LGPL v3.0 (verified: `LICENSE` file on master is the
  verbatim LGPL-3.0 text from 29 June 2007; the bundled `cpctelera/src/`
  header notes "low-level library, examples and scripts are distributed
  under GNU Lesser General Public License v3"; bundled third-party
  tools under `cpctelera/tools/` carry their own licences).
- **Latest tagged version**: v1.4.2 (16 July 2017).
- **Maintenance**:
  - master HEAD as of late May 2026 is a commit dated **6 May 2026**
    ("Bugfix: fix misaligned `dc_mode1_ct` carry computation closes
    #193") — i.e. master is alive but rarely touched.
  - Between that and the previous master commit (Feb 2023) the project
    was effectively dormant on master for 3 years.
  - The `development` branch carries 2200+ commits and the in-tree
    `v1.5/dev` version marker, but its most recent commit is dated
    **12 November 2025** — i.e. ~6 months stale at review time. There
    is no announced "in-flight v1.5 release"; the marker is a long-
    running internal label, not an active release line.
  - Issues from 2024 and 2025 are open; triage activity is sporadic.
  - Community: ~250 GitHub stars, ~60 forks; active references on
    CPCWiki and cpcrulez.
- **Verdict**: by far the most complete and well-documented option;
  fits the "vendor an external library" mandate; comes with the
  awkwardness of being a framework rather than a plain library.

### 1.2 Alternatives (brief)

#### 1.2.1 CPCRSlib

- **What**: a sprite + tilemap + sound library for Amstrad CPC.
- **Source**: `https://github.com/cpcitor/cpcrslib` (Git mirror of the
  original SourceForge project, cleaned history).
- **Author**: Artaburu (Raúl Simarro), repo imported by cpcitor.
- **Language**: ~93% Z80 assembly, ~6% C — almost entirely asm.
- **Compiler**: targets both z88dk and SDCC.
- **Scope**: sprites, tile maps, sound (AY) and keyboard — narrower than
  cpctelera, comparable to SP1+beepfx scope on Spectrum.
- **Licence**: MIT.
- **Maintenance**: no GitHub releases, very low recent activity, small
  community presence. Historically used in some published games and
  referenced by CPCtelera v1.4 release notes as a third-party option.
- **Verdict**: licence is friendlier (MIT < LGPL < GPL) and the surface
  is closer to what RAGE1 needs, but the asm-heavy implementation, lack
  of asset-conversion tooling, lack of audio beyond a small AY player,
  and weak documentation make the integration cost similar to or worse
  than cpctelera while delivering fewer features. Realistically a
  fallback, not a contender.

#### 1.2.2 z88dk built-in CPC support (`+cpc` target)

- **What**: z88dk's own platform target for the Amstrad CPC, paralleling
  `+zx`.
- **Scope**: native math + floating point, file I/O via the CAS_
  interface, `appmake` for `.dsk` / `.cdt` / `.sna`, a generic graphics
  library, and conio/console drivers. It does **not** ship an SP1-
  equivalent sprite library; the z88dk wiki explicitly points users at
  cpcrslib or Crocolib for sprites/tilemaps.
- **Implementation language**: mix of C and asm, integrated with the
  rest of z88dk's runtime.
- **Licence**: Clarified BSD / public-domain mosaic (z88dk's standard
  per-file licensing).
- **Verdict**: useful as the **toolchain** for the CPC backend (since
  RAGE1 already lives in z88dk's `zcc` world for ZX), but does not on
  its own provide the sprite/tilemap layer the engine needs.

#### 1.2.3 Crocolib

- **What**: a z88dk-based CPC framework with hardware-level features
  (video, scrolling, sound).
- **Source**: development-thread on the z88dk forum, plus documentation
  at cpcrulez.fr; no canonical GitHub repository surfaced in this
  survey.
- **Language**: C on z88dk, with low-level support routines.
- **Licence**: not clearly stated in publicly indexed material.
- **Maintenance**: niche; one-person project; documentation in French
  on cpcrulez; not widely adopted.
- **Verdict**: not a serious contender — too small, licence unclear,
  unhostable without forking. Worth re-checking later as a source of
  ideas, not as a vendored dependency.

#### 1.2.4 ugBASIC runtime (quick disqualification)

- **What**: a BASIC-dialect compiler targeting ~26 8-bit systems
  including CPC664.
- **Why disqualified**: ugBASIC's CPC runtime is part of a BASIC
  compiler's emitted output; it is not packaged as a library to be
  linked from external C/asm code. Extracting just the runtime would
  be a fork.

### 1.3 Comparison summary

| Property                                   | cpctelera                                 | CPCRSlib  | z88dk +cpc              | Crocolib       |
|--------------------------------------------|-------------------------------------------|-----------|-------------------------|----------------|
| Sprite blits (masked / unmasked / blended) | yes, multiple variants                    | yes (asm) | basic only              | yes            |
| Easy tilemaps                              | yes (`cpct_etm_*`)                        | yes       | no                      | yes            |
| AY music + SFX (Arkos)                     | yes                                       | partial   | no                      | yes            |
| Keyboard scan                              | yes (fast)                                | yes       | yes                     | yes            |
| Asset converters (PNG → tileset/sprite)    | yes (`cpct_img2*`)                        | no        | no                      | partial        |
| CDT / DSK packaging                        | yes (bundled iDSK + 2cdt)                 | no        | yes (`appmake`)         | via z88dk      |
| C / asm split                              | 86% / 14%                                 | 6% / 93%  | mixed                   | C-heavy        |
| Implementation language fit (C-leaning)    | best                                      | worst     | good                    | good           |
| Licence                                    | LGPL-3.0                                  | MIT       | BSD-ish                 | unclear        |
| Latest activity (as of 2026-05)            | May 2026 master fix; active `development` | low       | very active             | very low       |
| Community size                             | moderate (250+ stars)                     | small     | large (z88dk)           | tiny           |
| Documentation                              | extensive reference manual                | sparse    | moderate (wiki)         | sparse, French |
| Build-system collision risk                | high (own Makefile template)              | low       | low (we already use it) | medium         |

---

## 2. Recommendation

**Vendor cpctelera as the CPC graphics + audio + keyboard backend.**
Specifically:

1. Add `external/cpctelera` as a git submodule (JSP precedent). The
   submodule add is owned by toolchain.md Phase T0 (so the toolchain
   spike can prove the build end-to-end before R-phase work starts);
   R1 then verifies, pins, and records the licence.
2. Use cpctelera as a **reference source library**, not a compiled
   dependency. RAGE1 never compiles `cpctelera/src/` (superseded model;
   see §4.1/§4.2 and the **2026-05-30 Option (b) decision** in §6 below).
   z88dk ships **no `sdasz80`** and its SDCC fork emits/consumes only
   `z80asm` syntax, so cpctelera's all-assembly sources cannot be globbed
   into a `zcc +cpc` build. Instead the small shortlist of primitives
   RAGE1 needs is **hand-translated (sdas → z80asm) under
   `engine/src/cpc/`** and built as native engine asm (Phase R1-5),
   the same way every other engine `.asm` source is built.
3. Map RAGE1's `gfx_*` HAL to cpctelera primitives via a new file
   `engine/src/gfx_cpctel.c` + header `engine/include/rage1/gfx_cpctel.h`.
4. Drive cpctelera's asset converters (`cpct_img2tileset`,
   `cpct_img2sprites`) as subprocesses from RAGE1's CPC-side asset
   pipeline.

### Justification

- **Functional coverage**. cpctelera is the only candidate that covers
  sprite blits, easy tilemaps, AY music/SFX (Arkos), keyboard scan and
  asset conversion in one tree. The other candidates would force
  stitching together two or three sub-libraries, multiplying the
  vendoring + integration cost. Even though audio and input belong to
  `audio.md` / `input.md`, having one upstream that supplies clean APIs
  for all three reduces the surface area we have to design.
- **Fit with `gfx_*` HAL**. The cpctelera primitives map naturally onto
  the kind of operations the JSP/SP1 HAL exposes (init video, draw
  sprite, undraw sprite via saved background, draw tilemap row, etc.).
  We will write a thin C adapter, exactly as `gfx_jsp.c` does for JSP.
  No part of `gfx_*` HAL is so ZX-specific that cpctelera cannot back
  it once the gfx.md audit removes the obvious ZX assumptions
  (attribute cell, BAT, 32×24 screen dimension).
- **API fit (corrected 2026-05-30)**. An earlier draft of this section
  claimed cpctelera is "overwhelmingly C". That is **wrong**: cpctelera
  is **entirely hand-written Z80 assembly** — 0 `.c` files; 265 `.s` +
  97 `.asm` files in SDCC `sdas` dialect — exposed to C through header
  declarations plus per-function `_cbindings.s` / `_asmbindings.s` stubs
  using `__z88dk_callee` / `__z88dk_fastcall`. The value cpctelera
  offers is its **clean, exhaustively documented primitive set and its
  C-callable ABI**, which maps naturally onto RAGE1's `gfx_*` HAL. Because
  the source is `sdas` asm (which z88dk's `z80asm` cannot assemble — see
  §4.3 and §6), RAGE1 lifts the primitives it needs by **hand-translation
  to z80asm** (§4.2, R1-5) rather than compilation. Compared with CPCRSlib
  (also mostly asm, but a custom calling convention), cpctelera's
  documented `__z88dk_*` ABI keeps the per-primitive translation tractable.
- **Toolchain fit**. RAGE1 already lives in z88dk (`zcc +zx`). The same
  `zcc` driver supports `+cpc`, with a patched SDCC that honours the
  `__z88dk_callee` / `__z88dk_fastcall` markers cpctelera's headers
  use. We do **not** need cpctelera's bundled SDCC 3.6.8.
- **Licence compatibility**. LGPL-3.0 is compatible with RAGE1's
  GPL-3-or-later: LGPL grants explicit permission to relicense under
  GPL-3+ for combined works (LGPLv3 §3); the resulting binary is
  legitimately distributable as GPL-3+. See section 3.
- **Maturity and traction**. cpctelera is the canonical CPC C engine in
  practice: it is cited in CPCWiki and used in publicly released games.
  Releases are infrequent: master had a real bug-fix commit in May 2026
  after a 3-year dormancy, and the `development` branch (carrying
  2200+ commits and the `v1.5/dev` marker) was last touched in
  November 2025. Upstream is alive but slow — see risk R-7.
- **Asset converters**. cpctelera's `cpct_img2tileset` /
  `cpct_img2sprites` know how to encode pixels in each CPC video mode
  including the awkward two-pixels-per-byte mode-0 layout. Reimple-
  menting that in `mapgen.pl` / `btilegen.pl` is a non-trivial slice of
  work we get for free by shelling out.

### Expected trade-offs

- **No more "self-contained build"**. We now depend on cpctelera's
  source-tree layout staying stable enough for us to glob it. JSP is
  Jorge's own repo and trivially stable; cpctelera is an external
  project. We pin to a specific commit on a specific branch.
- **Branch choice**. master is conservative and stale; `development`
  carries the bulk of the work and the v1.5/dev marker but is also
  ~6 months stale. We pin to a **specific commit** on the
  `development` branch (rather than tracking the branch head),
  re-evaluated per phase. If upstream stays dormant we may need to
  fork — LGPL-3.0 permits this cleanly (see §3).
- **We will not use cpctelera's build system**, even though it is
  battle-tested. That is the real integration cost — see section 4.3.
- **Memory layout assumptions** (e.g. screen base at 0xC000 on CPC,
  vs. 0x4000 on ZX) sit inside cpctelera and inside our wider banking
  story. Banking effects on dataset/codeset swapping land in
  `banking.md`; here we just confirm cpctelera supports
  `cpct_pageMemory` and explicit RAM-bank macros that should let us
  build a CPC dataset/codeset model analogous to ZX 128's.

---

## 3. Licence audit

cpctelera is **LGPL-3.0**. The repo root `LICENSE` file is the verbatim
GNU LGPL v3 (29 June 2007) text, and `cpctelera/src/readme.txt` states:

> "CPCtelera low-level library, examples and scripts are distributed
> under GNU Lesser General Public License v3"

Bundled third-party tools under `cpctelera/tools/` (SDCC, iDSK, Hex2Bin,
2cdt, Arkos Tracker player) have their **own** licences. We do not
intend to vendor those — see section 4.1 for the subset we actually pull
in.

### LGPL-3.0 + RAGE1 (GPL-3)

RAGE1's top-level `LICENSE` file is the verbatim GNU GPL v3 text
(29 June 2007). Whether the project intends "GPL-3-only" or
"GPL-3-or-later" is not explicit in the LICENSE filename and is to be
confirmed in R1-3 (see phase R1 below). The conclusion below holds in
**either** case: LGPL-3.0 combines cleanly with GPL-3 (and with
GPL-3-or-later) under LGPLv3 §3 / §4.

The relevant clause of LGPLv3 is §3 ("Object Code Incorporating
Material from Library Header Files") and §4 ("Combined Works"), plus
LGPLv3 §0 ("As used herein, ‘this License' refers to version 3 of the
GNU Lesser General Public License…"), and the LGPLv3 preamble's
explicit statement that:

> "You may convey a covered work under sections 3 and 4 of this License
> without being bound by section 3 of the GNU GPL."

And, decisively, LGPLv3 §3 permits relicensing under GPL-3+:

> "You may convey a covered work under the terms of sections 3 and 4 of
> this License. … as an alternative … you may convey it under the terms
> of the GNU General Public License, version 3 or later, applicable to
> the modified version."

(Wording paraphrased — the binding text is the LICENSE file itself; see
section 7 ("Combined Libraries") for the explicit GPL-conveyance
permission.)

**In practice**, for our distribution scenario:

- We ship combined source: RAGE1 engine + game (GPL-3+), the pinned
  cpctelera submodule (LGPL-3.0, reference), **and hand-translated
  derivatives of specific cpctelera primitives under `engine/src/cpc/`**.
  Those translated files are LGPL-derived works: each preserves
  cpctelera's copyright + LGPL notice and records the upstream commit SHA
  it derives from (corrected 2026-05-30 — we incorporate translated
  source, not a linked LGPL binary).
- The combined work is distributed under **GPL-3+**, with cpctelera's
  origin and licence preserved (LICENSE file kept in `external/
  cpctelera/`, headers' copyright notices preserved as required by
  LGPLv3 §4).
- We must make the cpctelera **source** available alongside binaries —
  trivial since we ship as source anyway and pin a submodule commit.
- The user retains the right to relink RAGE1 against a modified
  cpctelera (the "LGPL relinking" requirement). Since the entire engine
  is shipped as source, this is satisfied automatically.

### Caveats

1. **Bundled SDCC**. cpctelera's `cpctelera/tools/sdcc-3.6.8-r9946/`
   includes a full SDCC source tree, GPL-licensed in its own right. We
   do **not** vendor `cpctelera/tools/` — see section 4.1 — so this
   does not enter our distribution. Documenting that omission is part
   of the integration plan.
2. **Arkos attribution (cross-platform).** RAGE1 already vendors its
   own copy of the Arkos AT2 AKG player for ZX AY music. The CPC
   audio backend reuses that integration: Arkos supports CPC
   natively via a CPC-flavoured player `.asm` variant (CPC's AY is
   reached via the i8255 PPI on ports `0xF400-0xF7FF` rather than
   the ZX 128 direct-port wiring at `0xFFFD/0xBFFD`), and the
   AKG-format music data itself is platform-agnostic. We therefore
   do **not** vendor or compile cpctelera's bundled Arkos player
   under `cpctelera/src/audio/`. The Arkos attribution requirement
   ("Music done with Arkos Tracker by Targhan/Arkos") applies
   because we use Arkos at all, and is satisfied by a single notice
   in `doc/credits.md` (or equivalent) covering both ZX and CPC use.
   Owned by `audio.md`; R1 should explicitly verify that the
   existing RAGE1 Arkos player retargets to the CPC AY-via-PPI
   wiring without pulling in cpctelera's audio sources. Fall-back
   (only if the retarget proves expensive): use cpctelera's bundled
   Arkos player and absorb the additional vendoring.

3. **Asset-converter executables** (`cpct_img2tileset` etc. and the
   underlying Img2CPC binary): if we ship pre-built binaries we must
   ship their LICENSE files too. Simpler: require the developer/CI to
   install or build them from source. The asset pipeline does not need
   to bundle them into the distributable `.cdt` / `.dsk` output, only
   into the build environment.
4. **No static-linking-without-relinkability problem**. LGPLv3 §4(d)
   normally requires either dynamic linking or shipping the object code
   for relinking. We are an all-source distribution: §4(d)(0) is
   satisfied because users have full source of the combined work.

### Conclusion

LGPL-3.0 (library) + GPL-3+ (engine + game) is a clean, well-trodden
combination. The combined RAGE1+cpctelera+game binary is distributable
as GPL-3+. No licence-blocking issues for vendoring.

---

## 4. Integration approach

### 4.1 Submodule layout (`external/cpctelera`) — JSP precedent

Submodule add:

```
git submodule add -b development \
  https://github.com/lronaldo/cpctelera.git external/cpctelera
git -C external/cpctelera checkout <pinned-commit>
```

We pin to a specific commit (initially the latest stable point on
`development`, re-evaluated at the start of each subsequent integration
phase). `master` is too stale; `development` is where v1.5 lives.

The submodule entry in `.gitmodules` mirrors the JSP entry:

```
[submodule "external/cpctelera"]
    path = external/cpctelera
    url = https://github.com/lronaldo/cpctelera.git
    branch = development
```

We use cpctelera **as-is from upstream**, without forking. We do **not**
compile any of it (corrected 2026-05-30 — z88dk cannot assemble its
`sdas` asm; §4.2 / §4.3). It is consumed in only two ways: as
**reference source** for hand-translation, and as **host asset tools**
run as subprocesses.

The cpctelera tree we **do** consume:

- `external/cpctelera/cpctelera/src/` — **reference only**, read while
  hand-translating shortlisted primitives into `engine/src/cpc/` (R1-5).
  Never added to a compile `-I` or to a `CSRC` / `ASMSRC` glob.
- `external/cpctelera/cpctelera/cfg/` — referenced (e.g. fixed memory
  addresses) while translating; not a compile include.
- `external/cpctelera/cpctelera/tools/` — the asset converters we need:
  `cpct_img2tileset`, `cpct_img2sprites`, `cpct_bin2c` (driven as host
  subprocesses; see section 5). The Img2CPC binary they call is built
  from `cpctelera/tools/img2cpc/`.

The cpctelera tree we **do not** consume:

- `external/cpctelera/cpctelera/tools/sdcc-3.6.8-r9946/` — bundled
  SDCC; we use z88dk's SDCC.
- `external/cpctelera/cpctelera/tools/iDSK*` and bundled emulator —
  toolchain.md will decide whether to use these or system-provided
  alternatives.
- `external/cpctelera/examples/`, `cpctelera/docs/` — examples and
  docs; not built into RAGE1.

There is no fork; if we discover upstream bugs during integration we
file PRs / issues against `lronaldo/cpctelera` and pin past them in the
meantime by bumping the submodule SHA, exactly as we would handle a JSP
bug.

### 4.2 Build-time integration

> **SUPERSEDED 2026-05-30 (R2 recon).** The three strategies below — all
> of which compile or link cpctelera's own source/objects — are
> **rejected by the Option (b) decision** (§6, "R1 decision UPDATED
> 2026-05-30"). Empirically confirmed during R2 recon: z88dk ships **no
> `sdasz80`**, and its `z80asm` cannot parse cpctelera's `sdas` dialect
> (`.module`, `.area`, `#0xNN` immediates, `.include /file/`). So **none**
> of cpctelera's 362 asm files can be globbed into a `zcc +cpc` build —
> Strategy A is impossible, not merely undesirable; B's `.lib` is sdld
> format (not z88dk-link-compatible). The table is kept for history.

Three strategies were originally considered (all now superseded):

| Strategy | Description | Verdict |
|---|---|---|
| **A. Source-glob inline compile** | Add cpctelera asm sources to `ASMSRC` and let `zcc +cpc` assemble them alongside engine code, like JSP. | ~~Chosen~~ → **impossible**: `z80asm` cannot assemble `sdas` syntax and z88dk has no `sdasz80`. |
| **B. Pre-built library** | Run cpctelera's own SDCC+`sdasz80` build to a `.lib`, link RAGE1 against it. | Rejected — sdld `.lib` is SDCC-relocatable format, not z88dk-link-compatible. |
| **C. Driven subbuild** | Shell out to cpctelera's Makefile per build. | Rejected — same incompatibility as B plus build-system coupling. |

**Actual model (Option (b), Phase R1-5).** The shortlisted cpctelera
primitives are hand-translated `sdas` → `z80asm` and committed under
`engine/src/cpc/`; they enter the build as ordinary engine asm. No
cpctelera source path is ever added to `CSRC` / `ASMSRC`, and cpctelera's
own build system is never invoked. The only reference into the submodule
is human reading while translating — never a compile `-I`/glob. Sketch:

```make
# in Makefile-cpc-flat / Makefile-cpc-banked (final form in toolchain.md)
# cpctelera is reference-only; RAGE1 builds its own TRANSLATED primitives:
ASMSRC        += $(wildcard engine/src/cpc/*.asm)
# (no glob into external/cpctelera/cpctelera/src — it is never compiled)
```

Which primitives are translated, and from which upstream commit SHA, is
recorded in `engine/src/cpc/README.md` (R1-5). The shortlist is driven by
the `gfx_cpctel.h` HAL surface (Phase R4), not by a blanket glob.

#### Asm dialect & routing (RESOLVED 2026-05-30, R2 recon)

The routing question — *"can `zcc +cpc` be made to send cpctelera's asm
through an `sdasz80`?"* — is **resolved: no.** This z88dk (2.4) has **no
`sdasz80` binary at all** (`bin/` ships only `z88dk-zsdcc`), and its SDCC
fork emits **z80asm** syntax, not `sdas`. Both `.s` and `.asm` cpctelera
files are `sdas` dialect (`.module`, `.area`, `#0xNN` immediates,
`.include /file/`); feeding either to `zcc +cpc` routes it to `z80asm`,
which errors on the first `.module` (verified). No `zcc` flag makes z88dk
consume `sdas`. Consequence: cpctelera asm is brought in by
**hand-translation** to z80asm (§4.2, R1-5), not by routing.

cpctelera's header-level `__z88dk_callee` / `__z88dk_fastcall` calling
conventions *are* understood by z88dk's SDCC, so a translated body's
C-callable ABI lines up without renaming symbols — only the asm *dialect*
of the body changes. See §7 risk R-1.

#### What about cpctelera's audio backend?

Moot, for two reasons. (1) cpctelera's audio is `sdas` asm like the rest,
so it could not be globbed in even if we wanted it. (2) `audio.md` (R5-4,
resolved 2026-05-26) decided **not** to use cpctelera's Arkos player at
all — RAGE1's existing Arkos integration is retargeted for CPC instead.
So no cpctelera audio source is translated or built.

### 4.3 Toolchain marriage (SDCC version, build-system collision avoidance)

This is the single non-trivial novelty vs JSP.

#### Bundled vs host SDCC (corrected 2026-05-30)

- cpctelera ships SDCC 3.6.8 (`cpctelera/tools/sdcc-3.6.8-r9946/`) with
  the matching `sdasz80` assembler + `sdld` linker; its whole library is
  assembled by that `sdasz80`.
- z88dk ships its own patched SDCC fork (4.x) **but no `sdasz80`**: it
  patches SDCC to emit **z80asm** syntax and assembles with z88dk's own
  `z80asm`. There is no `sdas` path anywhere in z88dk.
- An earlier draft claimed "asm syntax … unchanged between 3.6.8 and
  4.3.x … no translation needed." That is **wrong**: the obstacle is not
  the SDCC *version*, it is the *assembler dialect*. cpctelera's bodies
  are `sdas`; z88dk only consumes `z80asm`. The C **calling conventions**
  (`__z88dk_*`) do line up — only the asm dialect differs.

Conclusion (corrected): we use **z88dk's SDCC for RAGE1's own C** (engine
+ game), exactly as on ZX, and we **never** invoke cpctelera's SDCC or
`sdasz80`. The cpctelera *primitives* we need are hand-translated to
z80asm (§4.2, R1-5). We do not install cpctelera's bundled SDCC tree.

Validation: the R2 hello-world PoC demonstrates a full build-and-run on
CPC using only `zcc +cpc`, linking a **translated** cpctelera primitive
(e.g. `cpct_setVideoMode`) — not any cpctelera-built object.

#### Avoiding build-system collisions

cpctelera projects expect a `cfg/build_config.mk` and a generated
`Makefile` that pulls in `cpctelera/buildsys/cmd/*.mk`. We do not run
`cpct_mkproject`. We do not include cpctelera's `Makefile` fragments.
We do not source `cpctelera/scripts/cpct-env.sh`.

What we **do** use from the submodule:

- The asset-converter scripts/binaries under `cpctelera/cpctelera/tools/`
  (e.g. `cpct_img2tileset`, `img2cpc`) — invoked as **host subprocesses**
  at asset-build time (Phase R3). These are unaffected by the asm-dialect
  problem.
- The `cpctelera/src/` tree as **human reference** while hand-translating
  primitives (R1-5). It is read, never compiled.

What we **do not** do (corrected 2026-05-30):

- We do **not** add cpctelera headers as a compile `-I`, and do **not**
  glob its `.s` / `.asm` into `CSRC` / `ASMSRC` — z88dk cannot assemble
  them (§4.2 / §4.3). The translated primitives live under
  `engine/src/cpc/`.
- No `CPCT_PATH` shenanigans, no cpctelera `cfg/build_config.mk`, no
  cpctelera emulator launcher, no `cpct_mkproject`.

This is therefore **not** symmetric with JSP: JSP is z80asm + C and is
globbed straight into the build; cpctelera is `sdas` asm and is instead
**translated** file-by-file into `engine/src/cpc/`.

#### CDT/DSK output

cpctelera's bundled `iDSK` / `2cdt` produce `.dsk` / `.cdt`. RAGE1's
current ZX output is `.tap` via z88dk's `bas2tap` + `appmake`. For CPC
output we have two paths:

1. Use z88dk's `appmake` `+cpc` and `+amstradcpc` modes (`appmake +cpc
   -b game.bin --org 0x1000 -o game --disk`, sketched), which can emit
   `.dsk` and `.cdt`. This is consistent with the rest of RAGE1's
   z88dk-driven build.
2. Drive cpctelera's bundled `iDSK` / `2cdt` as subprocesses.

Both are viable; the decision belongs to `toolchain.md`. The library-
specific recommendation here is: **prefer option 1** unless `appmake`
turns out to lack a feature we need. `iDSK` and `2cdt` are simple tools
that `appmake` largely already covers.

---

## 5. Asset pipeline integration

cpctelera's bundled converters:

- `cpct_img2tileset` — PNG / image → C-array tileset + matching `.h`.
  Handles split-into-tiles, masks, and Mode-0/1/2 pixel encoding.
  Implemented as a Bash script in
  `cpctelera/tools/scripts/cpct_img2tileset.sh` that wraps the
  `Img2CPC` binary (under `cpctelera/tools/img2cpc/`, written by
  Augusto Ruiz, separate sub-licence to confirm).
- `IMG2SPRITES` — sprite-sheet conversion is **not a separate
  script** but a Makefile macro defined in
  `cpctelera/cfg/global_functions.mk`. It invokes the same
  `cpct_img2tileset` script under the hood with sprite-oriented
  flags (per-sprite width/height, mask handling, output formatting).
  From RAGE1's perspective we either replicate the macro's flag set
  in our own wrapper script, or call `cpct_img2tileset` directly
  with the equivalent flags.
- `cpct_bin2c` — binary → C-array helper (script).
- `cpct_pack` — RLE/aPLib packer wrapper.

Three options were considered:

| Option | Description | Verdict |
|---|---|---|
| **A. Drive cpctelera converters as subprocesses** | RAGE1's CPC asset pipeline shells out to `cpct_img2tileset` / `cpct_img2sprites` to generate C arrays, then `datagen.pl` / `btilegen.pl` consume those. | **Chosen.** |
| **B. Replicate the conversion in Perl** | Add Mode-0/1/2 encoders to `btilegen.pl` / sprite generation. | Rejected for phase R1 — encoding mode 0 (two pixels packed into a byte with interleaved bit layout) is correct-by-construction in cpctelera but error-prone to re-implement. Could be revisited later if subprocess invocation proves brittle. |
| **C. Skip cpctelera converters; write fresh** | Same as B but starting from scratch (no reference). | Rejected outright. |

#### How option A wires in

`assets.md` defines the shared-core `.gdata` + per-platform overlay
model and picks a **sibling-tree** layout: per-platform overrides live
at `<platform>/game_data/...` (e.g. `cpc6128/game_data/btiles/`,
`cpc6128/game_data/sprites/`) at the same level as the shared
`game_data/`, and shadow shared files at copy time into `build/`. The
CPC backend uses that layout — there is **no** `game_data/cpc/`
sub-tree.

The CPC asset pipeline step (owned by `assets.md` for architecture,
owned by us for the cpctelera-specific bit):

1. For each sprite/tile PNG in the resolved CPC asset set, run
   `cpct_img2tileset` (or `cpct_img2sprites`) with the appropriate
   tile dimensions and Mode (declared in `.gdata`) to emit a generated
   `.c` + `.h` under `build/generated/cpc/`.
2. The emitted C arrays are pulled into the CPC build same as today's
   ZX generated sprite/tile data.
3. `datagen.pl` is extended (per `assets.md`) to know how to emit
   metadata (animation frames, sequencing, mask vs no-mask) referring
   to cpctelera's array layout.

#### Caveats

- **Img2CPC is a C++ binary** built from cpctelera's own
  `cpctelera/tools/img2cpc/` tree. Installing this binary on CI is a
  one-off `make` step inside the submodule. The CI Docker image
  (`rage1-z88dk` — see `toolchain.md`) needs to gain Img2CPC.
- **`cpct_*` scripts are Bash.** They are mildly opinionated about
  environment (some expect `CPCT_PATH`). We work around this either
  with a wrapper script in `tools/` that fakes the minimum
  environment, or by invoking the underlying Img2CPC binary directly
  with the same flags. To be settled in R3.
- **Generated-file naming**. cpctelera converters emit C variable names
  derived from the PNG filename; we'll need to either rename the
  outputs or follow that convention in RAGE1's generated includes.

---

## 6. Phased work plan

Five phases. Each phase is independently testable; phase exit requires
both `make all-test-builds` green on the ZX side **and** an explicit
exit-criterion test on the CPC side. Phase exit criteria match the
top-level "best-effort ZX back-compat at phase boundaries" rule from
`2026-05-23.md`.

These phases sit **after** the gfx.md HAL audit phases (phase G* in
gfx.md) and the toolchain.md `+cpc` plumbing phases (phase T*); they
assume those have landed. Concretely, the prerequisites are:

- ZX gfx_* HAL has been audited and abstracted (so its surface is
  platform-neutral as a contract, even if implementation is still ZX-
  only).
- A minimal `Makefile-cpc-flat` exists that can compile + link an
  empty RAGE1-shaped binary with `zcc +cpc`. (Owned by toolchain.md;
  the `Makefile-cpc-banked` variant lands in toolchain.md T3, after
  cpc-flat is proven.)

### Phase R1 — Submodule verification + licence wiring

The cpctelera submodule was added (and CI updated to recurse
submodules) in toolchain.md Phase T0 — that's the canonical
submodule-add step. R1 confirms the result, pins the commit, and
records the licence/attribution work that T0 does not own.

- **R1-1** Verify that the cpctelera submodule landed correctly in
  T0 and is pinned to a specific commit on the `development`
  branch (the commit chosen during T0; R1 may bump it if a more
  recent fix is needed).
  - *What to test*: `git submodule status external/cpctelera`
    shows the expected commit; `external/cpctelera/cpctelera/src/cpctelera.h`
    exists; CI checks out submodules recursively per the JSP
    workflow precedent.
  - *Expected outcome*: submodule present and pinned; no engine
    code change.
- **R1-2** Update CI to recursively check out submodules for CPC
  builds. (JSP precedent: `.github/workflows/build-test-games.yaml`
  already does this — verify cpctelera is also picked up.)
  - *What to change*: confirm `submodules: recursive` is already in
    place; add no new flags if it is.
- **R1-3** Record licence files and attributions.
  - *What to change*: new section in `doc/credits.md` (or top-level
    README) crediting cpctelera (Francisco Gallego-Durán et al.),
    LGPL-3.0, with the Arkos Tracker attribution placeholder.
  - *What to test*: `find external/cpctelera -name LICENSE*` confirms
    the LICENSE is preserved in-tree.
- **R1-4** Add `.gitignore` entries for any cpctelera build artefacts
  if/when present in the submodule tree.
- **Phase-exit criteria**:
  - `make all-test-builds` (ZX) green — submodule add must not regress
    ZX builds.
  - `git submodule status` clean; submodule pinned commit recorded
    in-repo.
  - Licence text and credit added to project docs.

> **R1 entry-point question (added 2026-05-25 from T0-spike outcome)**:
> cpctelera's `.s`/`.asm` source files use SDCC sdas dialect and cannot
> be drop-in compiled by z88dk's `z80asm`. R1 must resolve which
> integration path to take BEFORE R2 (hello-world PoC):
>
> - **Option (a)**: Pre-build cpctelera with its own SDCC + `sdasz80`
>   toolchain into a `.lib`; have RAGE1's `make` orchestrate the
>   prebuild step and link the `.lib` into z88dk-driven builds.
>   Preserves cpctelera upstream untouched; adds a "build cpctelera"
>   Make target as an R1 deliverable.
> - **Option (b)**: Re-port the (handful of) cpctelera primitives RAGE1
>   actually needs into z80asm syntax under `engine/src/cpc/`. Cuts the
>   cpctelera dependency to header-only definitions and a small ported
>   subset; gives full control over the asm but creates a maintenance
>   burden on every cpctelera upstream change.
>
> Recommended: Option (a) — keeps cpctelera intact and
> upstream-mergeable; the prebuild overhead is acceptable. Confirm at
> R1 kick-off. Cross-link: `toolchain.md` Phase T0 outcomes.

> **R1 decision (recorded 2026-05-26)**: confirmed **Option (a)**.
> cpctelera will be prebuilt into a `.lib` via its own bundled
> SDCC + `sdasz80` toolchain in a new Phase R1-5 (added below). The
> `cpctelera-build-lib` Make target will land in Phase R1-5; the lib
> path will be `external/cpctelera/build/cpctelera.lib` (or similar —
> the exact name/path is confirmed by the R1-5 implementation, which
> reads cpctelera's own Makefile to find the canonical output). R1-5
> itself is **not implemented in R1**; it is a Phase R2 / R3
> prerequisite and is scheduled to land before R2's hello-world PoC
> can link.

> **R1 decision UPDATED (2026-05-30) — supersedes the 2026-05-26 entry above**:
> Two new findings reframe the choice:
>
> 1. **z88dk patches SDCC to emit z80asm syntax (not sdas).** There is no
>    hidden path inside z88dk that consumes sdas; cpctelera's `.s`/`.asm`
>    files genuinely have to be transformed *outside* both cpctelera and
>    z88dk before they reach z88dk's `z80asm`.
> 2. **cpctelera's prebuilt `.lib` is almost certainly NOT z88dk-link-
>    compatible.** sdld emits SDCC-format relocatable object files (`.rel`)
>    archived as a thin `.lib`; z88dk-z80asm produces its own object format
>    and consumes its own `.lib`. The two are unlikely to be binary-compatible
>    and no format converter is known to exist. Option (a) therefore collapses
>    to "build cpctelera, throw away the `.lib`, and you still need translated
>    source for z88dk to consume" — strictly dominated by Option (b).
>
> **Decision (2026-05-30)**: adopt **Option (b) with LLM-assisted manual
> translation**. Concretely:
>
> - Identify the small, bounded set of cpctelera primitives RAGE1 needs for
>   `gfx_cpctel.c` (Phase R4 surface): mode 1 init, sprite blit / erase,
>   BTile blit, palette / pen setup, border, keyboard scan, plus the AT2
>   AKG player path already proven by the `misc/au-spike/` dual-target build.
>   Shortlist target: 8–15 files.
> - For each shortlisted file, translate the sdas-flavoured `.s`/`.asm`
>   source into z88dk-`z80asm` syntax. Translations are one-shot, committed
>   under `engine/src/cpc/` (alongside a thin C header wrapper under
>   `engine/include/rage1/`), and never re-translated at build time. cpctelera
>   upstream stays pinned in `external/cpctelera/` as the canonical
>   reference; we lift primitives from there file-by-file as the engine
>   needs them.
> - Heavy macros (loop unrolling, scanline math, hardware-pen patterns):
>   prefer to translate the macro definition into a `z80asm` macro when the
>   semantics map cleanly; pre-expand at translate time when they don't.
>   Per-file judgement.
> - Naming convention: SDCC and z88dk both use `_`-prefixed externals for
>   C linkage, so the boundary should align without rewriting symbol names.
>   Verify on the first translated file.
> - No general translator is built. If patterns are highly repetitive across
>   files, a small Perl helper (one-off, hand-curated output) is acceptable;
>   a fully general sdas→z80asm translator is explicitly NOT in scope —
>   maintenance cost is dominated by the macro / conditional-assembly
>   surface.
>
> **Why Option (a) is dropped**: see finding 2 above. The prebuilt `.lib`
> would land in a format z88dk's linker cannot consume; the cpctelera
> build still has to be re-driven through z88dk's z80asm somehow, which
> brings us back to translation.
>
> **Why a general translator is not pursued**: SDAS (ASxxxx family) and
> z88dk-z80asm differ on directives, number prefixes (`#0xNN` vs `0xNN`),
> conditional-assembly syntax, macro parameter binding, local-label scope,
> and section/linker attribute semantics. A robust general translator is a
> small compiler (~1–2 KLOC Perl) and would silently break on every cpctelera
> upstream syntax addition. The per-file LLM-translated approach absorbs
> the same complexity once, at translation time, with the human in the loop
> per file.
>
> **Process gate**: translate one POC file first (smallest non-trivial
> primitive, e.g. `cpct_setVideoMode.asm` or `cpct_setBorder.asm`). If POC
> assembles + links + executes correctly under Caprice32, lock in this
> approach for the rest of the shortlist. If POC blows up on macros or
> conditional assembly, reconsider — possibly pre-expand the offending
> constructs, or hand-rewrite that specific primitive from cpctelera's
> documentation rather than its source.
>
> R1-5 below is rewritten to reflect this decision. Cross-link:
> `toolchain.md` Phase T0 outcomes (z88dk-patches-SDCC clarification
> added 2026-05-30); `README.md` §6 risks index.

- **R1-5** Translate the shortlisted cpctelera primitives into z88dk-`z80asm`
  syntax, file-by-file, and commit under `engine/src/cpc/`.
  - *What to change*:
    1. Produce a shortlist of cpctelera `.s`/`.asm` files RAGE1 needs for
       `gfx_cpctel.c` (Phase R4 surface). Source the list from the
       `gfx_cpctel.h` HAL contract draft; cross-check against
       `cpct_img2tileset` output expectations. Document the shortlist
       in `engine/src/cpc/README.md` (created as part of R1-5) with the
       upstream commit SHA each translation was derived from.
    2. Translate one POC file first (smallest non-trivial primitive,
       e.g. `cpct_setVideoMode.asm` or `cpct_setBorder.asm`) into z88dk-
       `z80asm` syntax. Commit under `engine/src/cpc/`. Wrap with a thin
       C header in `engine/include/rage1/`. Verify it assembles via
       z88dk's `z80asm`, links cleanly, and runs correctly under
       Caprice32 (TS2 emulator surface, Phase R2 hello-world).
    3. If POC succeeds, fan out the same translate-commit-verify cycle to
       the remaining shortlisted files. Per-file: read upstream `.s`/
       `.asm`, translate sdas dialect (directives, number prefixes,
       conditionals, macros, section / linker attributes) into z80asm
       syntax, commit with a brief commit message noting upstream SHA
       and translator (LLM-assisted, file-by-file, one-shot).
    4. Wire the translated files into the existing engine build path —
       they participate in `make build-cpc*` exactly like any other
       engine-side `.asm` source. No `make cpctelera-lib` target; no
       prebuild step; cpctelera's own build system is never invoked.
  - *What to test*: each translated file assembles cleanly under
    z88dk's `z80asm`. The first POC file additionally links and runs
    under Caprice32 (gate for the rest of the shortlist). For each
    primitive that has an obvious behavioural test (e.g. mode set
    changes screen layout; palette set changes colours), add a small
    smoke verification in `engine/src/cpc/test/` or fold into Phase R2
    test scaffolding.
  - *Expected outcome*: the cpctelera primitives RAGE1 actually uses are
    available to z88dk-driven CPC builds as native z80asm-format objects.
    cpctelera stays pinned in `external/cpctelera/` as the canonical
    reference but is never compiled by RAGE1's build.
  - *Dependencies*: this is a **Phase R2 / R3 prerequisite**. R1-5 is
    recorded here as a placeholder owned by R1 (the decision phase);
    the per-file translation work itself is scheduled across R2 (POC
    file) and R3–R4 (rest of the shortlist), folded into the CPC
    bring-up workflow.
  - *Risk*: cpctelera's macros may be denser than expected — the per-file
    judgement of "translate macro vs pre-expand" can grow into a
    bottleneck on complex files (sprite blit, scroll). If a specific
    file resists clean translation, fall back to hand-writing the
    equivalent z80asm from cpctelera's API documentation. Recorded in
    the cross-doc Risks index.

### Phase R2 — Hello-world PoC: translate one primitive + run on CPC

This phase deliberately bypasses RAGE1's engine. The point is to prove
the **Option (b) translation pipeline** end-to-end: hand-translate one
cpctelera primitive `sdas` → `z80asm`, build it with `zcc +cpc` only,
and run it on a CPC emulator. This is the gate the R1-5 decision (§6)
calls for. If translation blows up on macros / conditional assembly, the
approach is reconsidered (per the R1-5 fallback).

> **Re-scoped 2026-05-30 (R2 recon).** The original R2-1/2/3 assumed
> cpctelera's source could be compiled by `zcc +cpc` (glob it, build it,
> catalogue which files fail). R2 recon proved that impossible — z88dk
> ships no `sdasz80` and `z80asm` rejects `sdas` syntax (§4.2 / §4.3). R2
> is therefore re-scoped to the **translation PoC**. The "catalogue which
> cpctelera files compile under z88dk" task is dropped: the answer is
> *none*. The relevant artefact is the **translation shortlist** in
> `engine/src/cpc/README.md` (R1-5).

- **R2-1** Translate the smallest non-trivial primitive
  (`cpct_setVideoMode`, plus `cpct_setBorder` / a PAL-pen setter for
  visible output) from `sdas` → `z80asm`, committed under
  `engine/src/cpc/` with a thin C header under `engine/include/rage1/`.
  Add a standalone harness under `tools/cpc-poc/` (`main.c` + `Makefile`)
  that calls the translated primitive(s) and renders something visible
  (mode change + a colour / sprite), built with `zcc +cpc` only.
  - *What to test*: the translated `.asm` assembles under `z80asm`;
    `make -C tools/cpc-poc` produces a CPC-loadable image (`.cdt`/`.dsk`
    via z88dk `appmake +cpc`, or `2cdt`).
  - *Expected outcome*: a loadable image built with **no** cpctelera-built
    object and **no** `sdasz80`.
- **R2-2** Confirm the translation is faithful: check the translated body
  against the cpctelera source's documented behaviour / register
  contract. Record the upstream commit SHA each translation derives from
  in `engine/src/cpc/README.md`.
  - *What to test*: the translated primitive behaves as documented (mode
    set changes screen layout; pen/border set changes colour).
- **R2-3** Run the PoC image in a CPC emulator (Caprice32 — emulator
  choice owned by `testing.md`); confirm the expected output appears.
  - *What to test*: take a screenshot, eyeball-verify. (Pixel-perfect
    baseline is a `testing.md` deliverable, not blocking here.)
- **Phase-exit criteria**:
  - PoC image builds with `zcc +cpc` only (no cpctelera-built objects, no
    `sdasz80`), linking the **translated** primitive(s).
  - PoC runs in Caprice32 and renders the expected output.
  - The translation approach is validated end-to-end (or, if a primitive
    resists clean translation, that is recorded with the R1-5 fallback).
  - ZX builds still green.
- **R2 OUTCOME (2026-05-30) — PASSED.** The Option (b) pipeline is proven
  end-to-end. Deliverables:
  - `engine/src/cpc/cpct_video.asm` + `cpct_strings_m1.asm` — hand-translated
    `cpct_setVideoMode`, `cpct_setPALColour`, `cpct_setDrawCharM1`,
    `cpct_drawStringM1` (+ inner renderer & tables), from cpctelera `662fc885`;
    see `engine/src/cpc/README.md`.
  - `tools/cpc-poc/` (`main.c` + `Makefile`) builds `poc.dsk` with
    **`zcc +cpc -compiler=sdcc` only** (no `sdasz80`, no cpctelera compile).
  - `tools/cap32-shot.sh` — headless Caprice32 screenshot driver (dedicated
    **Xvfb** + forced SDL **x11** backend + `import -window root`; the live
    Wayland `:0` cannot be root-grabbed). This is an interim stand-in until
    `testing.md` TS2 lands the proper Caprice32+Xvfb/Docker harness.
  - Verified: mode-1 yellow-on-blue text renders correctly in Caprice32.
  - **Two non-obvious gotchas (carry into R4 / banking.md / toolchain.md T2):**
    1. **Lower-ROM-font link caveat (PoC-specific — NOT a memory-map rule).**
       The PoC reused the CPC firmware font in the lower ROM, so
       `cpct_drawStringM1` pages the lower ROM in (0x0000–0x3FFF) to read it;
       while paged in, RAM there is masked, so any code/data the routine touches
       must sit above that window. z88dk's low `+cpc` default org (0x1200) fell
       inside it → crash; the PoC worked around it with `-zorg=0x4000`. This is
       a PoC convenience, not an engine requirement: **do not hardcode 0x4000.**
       Real CPC placement follows the designed memory map (`banking.md` §3.1),
       and since RAGE1 minimises firmware use and renders from its own
       charset/glyph data (not the firmware ROM font), the R4 `gfx_cpctel`
       renderer generally won't page the lower ROM during drawing and this
       caveat won't apply.
    2. z88dk writes the AMSDOS file with an **empty extension**, so
       `RUN"NAME` (which AMSDOS expands to `.BAS`/`.BIN`) fails — use
       `RUN"NAME.` (explicit empty extension).
  - The translations themselves were correct on first build; both issues were
    link/launch concerns, not asm-dialect problems — further evidence the
    translation approach is sound.

### Phase R3 — Asset converter wiring

- **R3-1** Build cpctelera's `Img2CPC` binary as part of CI image
  setup, and install the `cpct_img2tileset` Bash script onto PATH
  (note: there is only **one** cpctelera converter script —
  `cpct_img2tileset`. Sprite-sheet conversion is the `IMG2SPRITES`
  Makefile macro and reduces to a flag-tuned invocation of
  `cpct_img2tileset`, which we either replicate in our wrapper or
  call directly.)
  - *What to change*: `Dockerfile` for `rage1-z88dk` (owned by
    `toolchain.md`, depends on us); `tools/install-cpctelera-
    converters.sh` helper.
  - *What to test*: in CI, `cpct_img2tileset --help` runs without
    error.
- **R3-2** Wrap `cpct_img2tileset` (with two invocation modes: tileset
  and sprite-sheet, the latter replicating cpctelera's `IMG2SPRITES`
  macro flag set) in a small `tools/cpc_asset_convert.pl` (or `.sh`)
  that gives a fixed invocation surface decoupled from cpctelera's
  `CPCT_PATH`-environment assumptions.
- **R3-3** Demonstrate end-to-end conversion: a hand-authored PNG
  under `tools/cpc-poc/assets/test.png` → generated `.c`/`.h` via
  the wrapper → linked into the R2 PoC to render a real sprite (not a
  hard-coded array).
  - *What to test*: PoC `.cdt` renders the PNG content.
- **Phase-exit criteria**:
  - Asset converter is available on the CI image and reachable from a
    fixed-shape command.
  - PoC has been re-built using PNG-derived data, not hard-coded
    arrays.
  - ZX builds still green.

### Phase R4 — gfx_cpctel.c skeleton + minimal CPC test game

- **R4-1** Create `engine/include/rage1/gfx_cpctel.h` and
  `engine/src/gfx_cpctel.c`, mapping the audited `gfx_*` HAL onto
  cpctelera primitives.
  - *What to change*: two new files; `Makefile-cpc-flat` /
    `Makefile-cpc-banked` select them instead of `gfx_sp1.c` /
    `gfx_jsp.c`.
  - *What to test*: file compiles, no link errors.
- **R4-2** Add the `BUILD_FEATURE_GFX_BACKEND_CPCTEL` macro family
  (per README §5.4) so the right backend is selected per platform
  target.
- **R4-3** Create a `games/minimal_cpc/` (or `tests/minimal_cpc/`)
  test game with the smallest possible `.gdata` set that exercises
  init, a sprite, a tile, and `gfx_*` HAL flush — enough to confirm
  the HAL-to-cpctelera mapping is correct.
  - *What to test*: emulator screenshot matches expected.
- **R4-4** Wire this game into `make all-test-builds` under the new
  CPC target (mechanism owned by `toolchain.md`).
- **Phase-exit criteria**:
  - `games/minimal_cpc/` builds and renders correctly under emulator.
  - `make all-test-builds` (now covering both ZX and CPC) green.
  - First entries in `tests/00regression/` exist for CPC (initial
    screenshot baseline — full regression flow is `testing.md`'s job).

### Phase R5 — Hardening + upstream feedback

- **R5-1** Add a `tests/00regression/` baseline screenshot for
  `games/minimal_cpc/`; ensure the regression workflow runs both ZX
  and CPC tests.
- **R5-2** File any upstream bugs encountered in R2/R4 against
  `lronaldo/cpctelera`. Track our pinned commit so we can bump past
  fixes.
- **R5-3** Document the cpctelera pin policy: when to bump (security/
  bug-fix only mid-phase; broader updates at phase boundaries).
- **R5-4** Confirm the audio integration with `audio.md`: cpctelera's
  audio backend is **NOT included** (OQ-3 resolved 2026-05-26 —
  RAGE1's existing Arkos integration is retargeted for CPC instead). No
  cpctelera audio primitive is translated; `cpctelera/src/audio/` is
  simply never lifted (there is no source glob to exclude it from —
  corrected 2026-05-30).
- **R5-5** Confirm the input integration with `input.md`: cpctelera's
  keyboard scan **IS used** (OQ-4 resolved 2026-05-26 by input.md
  §4.3 — `cpct_scanKeyboard_if` + `cpct_isKeyPressed`); the relevant
  `cpctelera/src/keyboard/` primitives are on the **translation
  shortlist** (R1-5), hand-ported into `engine/src/cpc/` — not globbed
  (corrected 2026-05-30).
- **Phase-exit criteria**:
  - CPC regression baseline checked in.
  - cpctelera-vs-RAGE1 integration is documented (this file, plus
    cross-refs from `audio.md` and `input.md`).
  - Pin policy documented.

---

## 7. Risks

- **R-1 (CONFIRMED 2026-05-30 — was "high"; now the basis of the
  translation model) — z88dk cannot assemble cpctelera's asm at all.**
  cpctelera's `.s` / `.asm` are `sdas` dialect; this z88dk ships **no
  `sdasz80`** and its `z80asm` rejects `sdas` syntax outright (verified).
  This is **not** a "subtle syntax difference" — it is total
  incompatibility. (An earlier draft here wrongly stated z88dk "ships a
  newer sdasz80"; it ships none — only `z88dk-zsdcc`, which emits z80asm.)
  The residual risk is therefore **translation burden**, not assembler
  rejection: per-file hand-translation of the shortlisted primitives
  (R1-5), where macro-dense / conditional-assembly files (sprite blit,
  scroll) may be costly. *Mitigation*: per-file judgement (translate macro
  vs pre-expand); if a file resists clean translation, hand-write the
  equivalent z80asm from cpctelera's API docs; worst case fall back to
  CPCRSlib for that one primitive. Phase R2 validates the pipeline on the
  smallest primitive first.
- **R-2 (medium) — cpctelera upstream stays dormant**. Both master
  and `development` had only sporadic activity in 2025–2026 (master:
  one commit in 3 years, then a fix in May 2026; development: last
  commit Nov 2025, ~6 months stale at review). A stale pin is the
  control, but we may have to apply patches locally for bugs that
  upstream is slow to merge. *Mitigation*: pin a specific commit
  (documented in R5-3); be willing to carry small local patches in
  the submodule pin notes; if dormancy becomes terminal, fork — the
  LGPL-3.0 licence makes this clean.
- **R-3 (medium) — Img2CPC build on CI is fragile**. It's C++,
  requires a working compiler in the CI image. *Mitigation*: pre-
  build the binary in the `rage1-z88dk` Docker image, never rebuild
  during a normal `make`.
- **R-4 (medium) — Memory-layout assumptions clash with RAGE1's
  banking model**. cpctelera assumes specific screen base addresses
  (0xC000 by default), RAM banking via Gate Array port — different
  from ZX 128 paging. RAGE1's dataset/codeset infrastructure is built
  around ZX 0xC000-bank semantics. *Mitigation*: `banking.md` owns
  the redesign; here, we note that cpctelera does expose
  `cpct_pageMemory` and explicit bank macros, which appears sufficient
  to implement an equivalent paging-driven dataset/codeset model.
- **R-5 (low) — Arkos audio licence attribution requirement**.
  *Mitigation*: small action item in R1-3 to add the standard
  attribution; otherwise non-blocking.
- **R-6 (low) — Img2CPC sub-licence**. Img2CPC by Augusto Ruiz is
  bundled inside cpctelera/tools/ with its own header; needs an
  explicit read in R1-3 to confirm it is also LGPL or otherwise
  GPL-compatible. *Mitigation*: read the file; if incompatible (very
  unlikely), drive only `cpct_img2tileset` outputs without invoking
  Img2CPC inside RAGE1's build, i.e. require it as a host tool, not
  vendored.
- **R-7 (informational) — long-term dormancy**. Covered as the
  worst case of R-2; left here as an explicit reminder that the fork
  option is on the table if upstream stops responding entirely.

---

## 8. Open Questions

- **OQ-1** ✅ — Default CPC pixel mode. **RESOLVED (2026-05-25)**:
  **Mode 1** in Phase 1. Mirrors the gfx.md Q7 resolution (the
  two-layer model from README §5.5 keeps modes 0/2 open as a
  backend-internal mode parameter for a future phase, with no HAL
  change). Mode 0 / Mode 2 are deferred; cross-link:
  [gfx.md Q7](gfx.md), [README §5.5](README.md).
- **OQ-2** ✅ — cpctelera pin branch. **RESOLVED (2026-05-25)**:
  pin a **specific commit on `development`**. That branch carries
  the bulk of post-1.4.2 work and the `v1.5/dev` marker; the precise
  SHA is chosen during Phase R1 verification.
- **OQ-3** ✅ — cpctelera Arkos vs RAGE1's own. **RESOLVED
  (2026-05-25)**: **reuse RAGE1's existing Arkos integration** on
  CPC (Arkos supports CPC natively via its CPC-flavoured player
  `.asm` variant; AKG music data is platform-agnostic). Do NOT
  translate or lift cpctelera's `cpctelera/src/audio/` — it is simply
  never used; there is no source glob to exclude it from (corrected
  2026-05-30 — cpctelera is reference-only, never compiled). R1
  verifies the retarget is cheap; if it isn't, the fall-back is
  cpctelera's bundled Arkos. See §4 Caveats item 2.
  Owned by `audio.md`.
- **OQ-4** ✅ — cpctelera keyboard scan vs our own.
  **RESOLVED (2026-05-26)** by [input.md §4.3](input.md): use
  cpctelera's `cpct_scanKeyboard_if` + `cpct_isKeyPressed`.
  Custom-scan alternative considered and rejected — cpctelera's
  scan is near the theoretical minimum at 848 T-states; joystick
  coverage (Joy0/Joy1 on matrix rows 9 and 6) comes for free;
  integration boundary stays uniform with the rest of the CPC
  backend (`gfx_cpctel.*`).
- **OQ-5** ✅ — DSK/CDT packaging. **RESOLVED (2026-05-25)**: use
  z88dk's **`appmake`** for consistency (CDT via `2cdt` as a small
  external tool per toolchain.md; DSK native via
  `appmake +cpc -subtype=disk`). Avoids the cpctelera `iDSK` /
  `2cdt` integration. Cross-link: [toolchain.md §4.2](toolchain.md).
- **OQ-6** — cpctelera `--org` address vs RAGE1 memory map.
  Deferred to `banking.md` (the CPC memory map decision lives there;
  the `--org` is a downstream consequence). R2 PoC builds with
  cpctelera's default ORG and inspects; the final value is
  cross-checked against the banking.md CPC memory map.
- **OQ-7** ✅ — Compatibility shim for swapping cpctelera ↔
  CPCRSlib. **RESOLVED (2026-05-25)**: **no shim**. The HAL is
  already that abstraction. A future CPCRSlib backend is a new
  first-class backend named per the README §5.4 naming rule —
  `cpcrs`, sources at `engine/{include/rage1,src}/gfx_cpcrs.{h,c}`,
  feature macro `BUILD_FEATURE_GFX_BACKEND_CPCRS` — selected at
  build time via `GFX_BACKEND`. Not a runtime concern, not a shim
  problem.

---

## References

- cpctelera repo: https://github.com/lronaldo/cpctelera
- cpctelera reference manual: http://lronaldo.github.io/cpctelera/
- cpctelera v1.4.2 release notes:
  https://github.com/lronaldo/cpctelera/releases/tag/v1.4.2
- CPCRSlib mirror: https://github.com/cpcitor/cpcrslib
- CPCWiki: CPCtelera
  https://www.cpcwiki.eu/index.php/CPCtelera
- z88dk CPC platform page:
  https://www.z88dk.org/wiki/doku.php?id=platform:amstradcpc
- JSP vendoring commit: `cc8e942` ("jsp: vendor JSP sprite library as
  git submodule at external/jsp")
- JSP build wiring: `Makefile.common:127-134`
- Existing HAL split: `engine/src/gfx.c`, `engine/src/gfx_sp1.c`,
  `engine/src/gfx_jsp.c`, `engine/include/rage1/gfx.h`,
  `engine/include/rage1/gfx_sp1.h`, `engine/include/rage1/gfx_jsp.h`
