# CODESET Design

This document describes the model for code that can be executed from the
high memory banks, so that low memory can be freed for all-time assets,
game state, etc.

This design builds on the previous design for banking and DATASETs (see
[BANKING_DESIGN.md](BANKING-DESIGN.md)), and enhances it for supporting
CODESETs. A thorough understanding of that document is very recommended
before reading this one.

## What is a CODESET

Expanding on the DATASET concept (that is: a set of data assets which is
stored compressed in high memory banks and it is decompressed to a fixed
buffer in low memory when it is needed), the CODESET has a similar
philosophy and design, but with the following important differences:

- It is not compressed

- It is not read-only

- It is loaded at address 0xC000 (the high memory bank base address)

- It is mapped at 0xC000 with the regular memory banking operations

- Code can be executed directly from the bank, with some restrictions (this
  is of course the main feature of this design)

## Design constraints

The design constraints for a CODESET are:

- It can only change DATA either in the global state or in its own memory
  bank, but not in other memory banks.

- It can run or call CODE  either in the low memory area or in its own
  memory bank, or in other memory banks via the `codeset_call_function`
  function

- The CODESET is loaded at a fixed address of 0xC000

- If no CODESET functions are included in the game, the CODESET
  infrastructure should not be compiled in.

Beware: SP1 code and data (for example) are stored in low memory + bank 0,
so they can't be called from any CODESET!  See the next section for the
full rules.

## Library code, home code and memory above 0xC000 (128K)

These rules apply to CODESET code and to the engine's banked code (bank 4,
see [BANKED-FUNCTIONS.md](BANKED-FUNCTIONS.md)).  Both run with their own
bank paged in at 0xC000, so while they run nothing of bank 0 above 0xC000
can be seen.  In 128K builds that part of bank 0 holds the end of
`main.bin` (library code is linked after the engine code: SP1 code, JSP
code, z88dk runtime) and the sprite library's data.

Each `codeset_N.bin` and `banked_code.bin` is linked on its own (`zcc
--no-crt`), before `main.bin`.  So:

- **Home functions cannot be called by name.**  The link has no home
  symbols: a call to an engine function such as `btile_draw()`, a sprite or
  gfx wrapper, or any other home function stops the build with `undefined
  symbol: _btile_draw`.  Home data are reached through the pointers in
  `all_codeset_assets` (CODESETs) or `main_shared_data` (banked code).

- **A z88dk library function is linked again into the bank.**  The CODESET
  or banked code gets its own private copy of every library function it
  calls, in its own bank.  That copy runs correctly unless it uses memory
  of bank 0 above 0xC000, or state shared with the home copy:

  - **SP1 must not be used from a CODESET or banked code.**  SP1's data
    live at fixed addresses, 0xD1ED-0xFFFF in bank 0: the update list
    (`SP1V_UPDATELISTH`, `SP1V_UPDATELISTT`), the pixel and attribute
    buffers, the update array (0xD200), the tile array and rotation tables
    (0xF000-0xFFFF).  They are the `SP1V_*` values of z88dk's
    `libsrc/_DEVELOPMENT/target/zx/config/config_sp1.m4`, fixed when the
    z88dk zx library is built; RAGE1 uses z88dk's library as shipped, with
    these defaults.  An SP1 function called from a bank works on whatever
    that bank has at those addresses, and corrupts it.  **The 128K build
    checks this**: `lowmemcheck` (`Makefile-128`, `tools/lowmemsym.pl -b`)
    fails if a CODESET map (`build/generated/codesets/codeset_N.map`) or
    the banked code map (`engine/banked_code/banked_code.map`) contains
    SP1 library code (section `code_temp_sp1` or a module under
    `temp/sp1/`).

  - **The rest of the z88dk runtime** (the SDCC helpers, `memcpy`,
    `memset`, the beeper fx routines...) is fine as a private copy, with
    one catch: a function with static state gets its own copy of that
    state.  Changes made from home code are not seen from the bank, nor
    the other way round (e.g. `_GLOBAL_ZX_PORT_FE`, the border colour that
    the beeper fx routine uses, has a copy in `banked_code.bin`; `rand()`'s
    seed would too).  The build does not check this.  `malloc()` does not
    link there: the heap's address, `_malloc_heap`, is home data.

- **JSP cannot be called from a CODESET or banked code.**  RAGE1 compiles
  the JSP sources (`external/jsp/lib`) into `main.bin` only, so a `jsp_*`
  call from a bank stops the build with an undefined symbol, as home
  functions do.  If a CODESET brings its own copy of JSP's sources, the call
  links, but it works on whatever that bank has where JSP's data are.
  `lowmemcheck` fails then too: no map of a bank may have a symbol that
  begins with `jsp_`.  JSP's data block (`external/jsp/README.md`) is at
  0xE840-0xFFFF in bank 0 by default (`JSPDATA_SLOT3`); built with
  `-DJSPDATA_SLOT2` it would be at 0xA840-0xBFFF instead.  RAGE1 builds
  JSP with the default, so its data are above 0xC000 too, and so may be its
  code and its variables, at the end of the program.

- **Home functions reached through a pointer.**  A CODESET that calls a
  home function through a function pointer (e.g. one found through its
  assets) runs it with the CODESET bank still paged in: the function, and
  everything it calls or touches, must be below 0xC000.  `lowmemcheck` checks
  the engine's functions, but not those in `ENGINE_LIB_CSRC`
  (`Makefile.common`: `hotzone_is_inside()`, `controller_reset_all()`...), which
  are linked at the end of the program: see where they are in `main.map`.  The
  home engine
  wrappers over the sprite library (`btile_draw()`, the sprite and gfx
  functions) always end in SP1 or JSP code or data above 0xC000, so they
  must never be called that way.  The build cannot check calls through
  pointers.

Display work must therefore stay in home code: a CODESET or banked
function can set a flag (e.g. in `game_state.loop_flags`) for home code to
act on, as suggested in "Design of engine code migration to CODESET 0"
below.

## CODESETs on the CPC 6128 (memory map S)

On the CPC 6128 (`PLATFORM cpc6128`, memory map S, see
[CPC-MEMORY-MAP.md](CPC-MEMORY-MAP.md)) CODESETs work as on the ZX 128,
with other addresses:

- CODESET N is at the start of bank `codeset_valid_banks[N]` of
  `banking.cpc-banked` in `etc/rage1-config.yml`: banks 5, 6 and 7, so up
  to three CODESETs.  Bank 4 holds the engine's banked code.  banktool may
  put datasets after a CODESET in its bank, and after the banked code in
  bank 4.

- The bank window is `0x4000-0x7FFF` (`codeset_assets_base`), not
  `0xC000`: a CODESET is linked at `0x4000` and its `codeset_assets_s` is
  there.

- **The window is also the screen, so a CODESET must not draw.**  While a
  CODESET runs its bank is paged in over the screen: the video still shows
  the screen, but a write to `0x4000-0x7FFF` goes into the CODESET's own
  bank and overwrites its code or data.  JSP cannot be called from a
  CODESET (it is not linked into it), and no home function that draws (the
  gfx, sprite and btile functions, which end in JSP) may be called through
  a pointer from one.  Display work stays in home code, as on the ZX.

- **The rest of the memory stays mapped.**  The whole program
  (`0x8000-0xFFFF`: code, data, bss, the z88dk runtime) and
  `0x0040-0x3FFF` (the stack, the dataset buffer, JSP's tables) are never
  paged out.  So a home function reached through a pointer may use any
  home code and data, as long as it does not draw: the ZX rule "below
  0xC000" does not apply.  The engine's banked functions can be called that
  way too: their trampolines (`memory_call_banked_function*`,
  `rage1/memory.h`) page bank 4 in over the CODESET's bank, and the
  CODESET's bank back when the function returns.

- **Interrupts run while a CODESET is paged in.**  The interrupt handler is
  in the program and its stack in low memory; its music tick calls the
  tracker in bank 4 through a trampoline, which pages the CODESET's bank
  back in before the handler returns.

- A CODESET function is called as on the ZX: by the engine for a game
  function (`USER_GAME_INIT`, ...), and by game code, a flow rule's custom
  function included, with its `CALL_CODESET_FUNCTION_*()` macro.

`games/cpc-banked-test` checks all of this on an emulated 6128 (tier C,
`C-cpc-banked-test-cpc6128-start`): one CODESET in each of the banks 5, 6
and 7; one calls home code, one calls a bank-4 function through its
trampoline, and one, the `USER_GAME_INIT` function, waits with its bank
paged in while the music tick pages bank 4 in and out (#418).

## Data structures and memory layout

- A CODESET owns a memory bank. Banks dedicated to CODESETs cannot be used
  for DATASETs.

- Similar to DATASETs, each CODESET has at address 0xC000 a data structure
  of type `struct codeset_assets_s` which contains info about the assets in
  the CODESET: pointers to low memory data structs, and a table of the
  functions that are callable from outside the CODESET.

- All CODESET functions have the same prototype: void f(void);

- The local `struct codeset_assets_s` in CODESETs is initialized at program
  startup with pointers to low memory data structures: `game_state`,
  `home_assets`,`banked_assets`.

- CODESET functions receive no parameters and return void.  All accesses to
  low memory data from the CODESET functions has to be done via the pointers
  set up in its assets structure.

- CODESET code reaches its assets structure through the symbol
  `all_codeset_assets` (`extern struct codeset_assets_s
  all_codeset_assets;`), and home code reaches the one of the CODESET that
  is paged in through the `codeset_assets` pointer.  The same CODESET source
  builds and gets the same view in 48K mode (see Case 2 below).

- A global table `all_codeset_functions`is generated in low memory with data
  for all the CODESET functions in all CODESETS.  A global index is assigned
  to each function.  The function data includes the CODESET where it lives,
  and the local index into the CODESET function table.  The
  `all_codeset_functions` table is indexed with the global function index to
  get the CODESET and the local function index in that CODESET.

## Mechanism for calling a CODESET function from low memory

- Function `codeset_call_function` (in `engine/src/codeset.c`) allows
  calling a given function given its global index.

- The `codeset_call_function` function does the following tasks to invoke
  the codeset function requested:

  - Index the `all_codeset_functions` table with the global function index
    received as its parameter, to get the codeset number and the local
    function index into its codeset

  - Index the `codeset_info` table with the codeset number from the previous
    step to get the memory bank number which we need to activate

  - Switch to the new memory bank (via call to `memory_switch_bank`
    function)

  - Access the `codeset_assets_s` structure at the beginning of the codeset
    (fixed address 0xC000), use the local function index obtained in the
    first step to access the codeset functions table and invoke the
    function.

  - Switch back to bank 0 and return

- As it was said before, the codeset functions accept no parameters and
  return no value.  All interaction with the program has to be done via the
  global `game_state` variable and the asset pointers that are setup with
  the codeset init function.

## Mechanism for calling low memory code from a CODESET function

(TBD)

## DATAGEN and BANKTOOL options for CODESETs

(To be refined)

- Parts of the RAGE1 Engine code can be moved to CODESETs, and also game
  functions specified as GAME_FUNCTIONS in GDATA files

- CODESET N is mapped to memory bank `codeset_valid_banks[N]` from
  `etc/rage1-config.yml` (currently only CODESET 0, in bank 6).  Bank 4
  holds the RAGE1 banked code and cannot be used for a CODESET

DATAGEN Changes:

- Directive GAME_FUNCTIONS changes to GAME_FUNCTION and specifies a single
  function.  Before, several functions could be defined in the same line,
  but this unnecesarily complicates the definition for multiple attributes
  for the same function.

- New syntax: GAME_FUNCTION NAME=function_name TYPE=MENU,INTRO,GAME_END,GAME_OVER
  CODESET=1 FILE=function_name.c

- The FILE component is accepted but not used.  The functions with no
  CODESET are compiled from the `.c` and `.asm` files in the `game_src`
  directory for your game, and the files of CODESET N are all the files in
  `game_src/codeset_N` (see [CODESET-TIPS.md](CODESET-TIPS.md))

- With the above changes, the DATAGEN tool can generate a list of functions
  with their names, types, codeset and filenames for each one.  This list
  should be dumped in the internal_state.dmp intermediate file.

- Besides generating the DATASET files into directory
  `build/generated/datasets`, it will also generate the CODESET files in
  dedicated directories under directory
  `build/generated/codesets/codeset_XX.src`, being `XX` the codeset number.

- For each CODESET used by a GAME_FUNCTION, CRUMB_TYPE or BINARY_DATA, in
  128K mode it moves all the files in `game_src/codeset_N` to the
  `codeset_N.src` directory, next to the generated CODESET files, and the
  Makefile compiles them into the CODESET binary.  In 48K mode it moves
  them to `game_src` instead, so they are compiled into the main program

BANKTOOL Changes:

- The 128K BASIC loader generated by BANKTOOL must be modified to take into
  account the loading of the new CODESETs (= banks)

- In 48K mode everything goes into low memory and the codeset function calls
  are #defined to be just calls to the regular functions, with no CODESET
  translation step.

Makefile changes:

- The Makefile has rules and targets similar to those for the DATASET
  builds, which generate more BANK_N.BIN and associated .TAP files which are
  used to build the final TAP.

## Implementation Notes

What DATAGEN must do for the combination of 2 different variables:

- 48K / 128K mode compilation

- GAME_FUNCTION directives have/do not have CODESET parameter

So, 4 different cases:

### Case 1: 48K MODE + NO CODESET in GAME_FUNCTION

- In 48K mode, codesets are not used

- Since no CODESET is specified, all GAME_FUNCTIONs go into `home` codeset
  (low memory)

- All codeset function call macros must be resolved to regular function calls

- No loss of efficiency, everything is resolved at C macro level

### Case 2: 48K MODE + CODESET in GAME_FUNCTION

- In 48K mode, codesets are not used

- Each GAME_FUNCTION has an associated codeset. The ones that do not
  have a codeset go into `home` codeset (low memory)

- Since codesets make no sense in 48K mode, they should be ignored when
  generating code in 48K mode

- All codeset function call macros must be resolved to regular function calls

- No loss of efficiency, everything is resolved at C macro level

- The codeset code is compiled into the main program, and reaches home data
  as in 128K mode: DATAGEN generates `all_codeset_assets` in home memory
  (`game_data.c`, build feature `CODESETS_48`), and `codeset_assets` points
  at it from program startup.  `game_state` and `home_assets` point at the
  home data, and `banked_assets` also points at the home assets, as the
  engine's `banked_assets` does in 48K mode (all assets are home ones).
  `num_functions` is 0 and `functions` is NULL: the functions are called
  directly, so codeset code calls them by name or through their call
  macros, never through that table.  The structure and its startup
  assignment take a few bytes, only in 48K builds with codeset functions

### Cases 3 and 4: 128K MODE + CODESET/NO CODESET in GAME_FUNCTION

- In 128K mode, codesets ARE used

- Each GAME_FUNCTION has an associated codeset. The ones that do not
  have a codeset go into `home` codeset (low memory)

- For functions in `home` codeset, their function call macros must resolve
  to a direct function call.  For functions in other codesets, their
  function call macros must resolve to a call to codeset_call_function()

- Slight efficiency loss when calling codeset functions, since a bank switch
  is needed before and after the call

- If no GAME_FUNCTIONs have an associated CODESET, they all go into the
  `home` codeset, the BUILD_FEATURE_CODESETS macro is not defined, all
  codeset infrastructure is not compiled, and all codeset function calls
  must be resolved to regular function calls, so no loss of efficiency.

## Migration of engine code to CODESET 0

It is convenient to migrate some of the engine functionality to CODESET 0,
so that more low memory is freed for assets that need to be in low memory:
hero graphics, etc.

### Design of engine code migration to CODESET 0

- Engine code which runs in CODESETs must be stored separately, in
  `engine/codeset/N`, with N being the codeset (normally 0)

- Files under `engine/codeset/N` will not be included in the normal build
  target

- If building in 48K mode, files under `engine/codeset/N` will be copied to
  `build/game_src` so that they are included in the general compilation

- If building in 128K mode, files under `engine/codeset/N` will be copied to
  `build/generated/codesets/codeset_N.src` so that they are compiled inside
  the proper CODESET

- Engine functions that are moved to a CODESET must have a definition in
  `engine/include/rage1/codeset.h`, similar to the following:

~~~
#ifdef BUILD_FEATURE_ZX_TARGET_48
    #define CALL_ENGINE_FUNCTION_MY_FUNCTION()	(my_function())
#endif
#ifdef BUILD_FEATURE_ZX_TARGET_128
    #define CODESET_FUNCTION_MY_FUNCTION	1
    #define CALL_ENGINE_FUNCTION_MY_FUNCTION()	(codeset_call_function( CODESET_FUNCTION_MY_FUNCTION ))
#endif
~~~

- Also in `engine/include/rage1/codeset.h`, the
  `CODESET_GLOBAL_INDEX_RESERVED_MAX` must be always updated with the higher
  function ID that has been reserved for engine codeset functions.  This is
  meant so that user functions which are requested to be in codesets are
  assigned IDs starting from the next free ID.  Function IDs are
  consecutive.

- Finally, functions that have been migrated to CODESET functions must be
  always called with the above macro definition (e.g.
  `CALL_ENGINE_FUNCTION_MY_FUNCTION()`) so that the correct function call is
  resolved at compile time depending on the build type: if building for 48K,
  a regular function call will be done, and if 128K the call will be done
  through the `codeset_call_function` trampoline.

- Best initial candidates for migration to CODESET are functions that only
  access global game state or data (i.e. no display).

- Some functions may be refactored so that display calls can be diverted to
  other moments in the main game loop (e.g. via some flag in `loop_flags`),
  and those calls are avoided in the function, which may make it easy to
  migrate it to a codeset.
