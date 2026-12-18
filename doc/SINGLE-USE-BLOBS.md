# SINGLE USE BLOBS

A RAGE1 game uses some big buffers:

- In 128K games: the DATASET decompression buffer at $5B00-$8000 (or higher,
  depending on the location of the INT table), about 9K

- In both 128K and 48K games: the SP1 buffers at $D1ED-$FFFF, about 11K

These buffers are overwritten when the game is initialized and also while
running, but they are empty just after program load.

They could be used for storing code and data that can be run at the very
beginning of the game initialization, just when it has just finished
loading, knowing that it will be wiped away when the real game is started. 
This can be ideal for **intros/demos/ credits, etc.** that are shown/run
just once after game load.

- For the SP1 buffer (uncontended memory, SP1BUF): the intro code at that
  address can be directly loaded and run from there.

- For the DATASET buffer (contended memory, DSBUF): in case the intro code
  needs to run from uncontended memory (e.g.  beeper tunes), it can be
  temporarily _swapped_ with an area in higher non-contended memory, run the
  intro code, and then restore the contents of the non-contended area (which
  have been saved previously).  Or it can be run directly from there if
  contended memory is not an issue for the intro code.

So we could define a maximum of 2 single use blobs (SUBs), one for SP1
buffer and other for DATASET buffer.  The changes needed for RAGE1 are
indicated in the next sections.

## DATAGEN changes

- The `GAME_CONFIG` section will add support for a new `SINGLE_USE_BLOB`
  element, similar to this:
```
GAME_CONFIG
	(...)
	SINGLE_USE_BLOB NAME=<name> LOAD_ADDRESS=XXXX ORG_ADDRESS=YYYY RUN_ADDRESS=ZZZZ COMPRESS=1
	(...)
END_GAME_CONFIG

```

- `LOAD_ADDRESS` indicates where the blob will be loaded in the load stage

- `ORG_ADDRESS` (optional) indicates where the blob must be located for
  running.  If not specified LOAD_ADDRESS will be used as ORG_ADDRESS.

- `RUN_ADDRESS` (optional) indicates the entry point that will be called to
  execute the code.  If not specified, ORG_ADDRESS will be used as
RUN_ADDRESS.

- `NAME` is a regular RAGE1 identifier used to refer to the proper SUB.

- If LOAD_ADDRESS is different from ORG_ADDRESS, the block wil be exchanged
  temporarily from LOAD_ADDRESS to ORG_ADDRESS before running, and restored
  to the original location after it has finished.  The memory block at
  ORG_ADDRESS is also temporarily saved at LOAD_ADDRESS, so nothing is lost.

- The possibility of this temporary swap is intended for code that can be
  loaded in free contended memory (e.g.  the decompression buffer at 0x5B00)
  but needs to run in uncontended memory (e.g. because it uses an advanced
  beeper routine).

- Addresses can be specified in decimal, or in hex notation, with '0x' or
  '$' prefixes

- Checks will be implemented to enable DSBUF SUB only in 128K mode. SP1BUF
  SUB will be allowed in both modes.

- If COMPRESS is 1, then the binary will be stored compressed with ZX0, and
  decompressed to ORG_ADDRESS before being executed.  COMPRESS=1 is only
  allowed in 128K mode.

## Loadertool changes

- The regular ASM loader will be modified to also load SUBs after all banks
  have been loaded.  The loader code will load, swap (if needed), decompress
  (if needed) and run the SUB code before jumping to the main program.

- The SUBs will be loaded and run in the same order as they are specified in
  the GAME_CONFIG directive.

- The SUBs will start their execution at the address indicated in their
  `RUN_ADDRESS` parameter (or the defaults indicated above), with
  _interrupts disabled_.

- SUBs must NOT enable interrupts at any time.  The SUBs are called with
  interrupts disabled, and should stay this way.  If they were run with the
  normal interrupt configuration (i.e.  the ROM ISR routine), some system
  variables in the SYSVARS area (0x5B00 and above, or BANK 7 at 0xD200) will
  be updated by the ROM ISR, and will corrupt the data we just loaded at
  that address, with catastrophic consequences.

- The ASM loader itself runs with interrupts disabled from its first
  instruction to its jump to the main program (#297), so the ROM ISR never
  runs while SUBs are loaded, swapped, decompressed or run.  The ROM's
  `LD_BYTES` (0x0556) returns through SA/LD-RET (0x053F), which enables
  interrupts (`EI` at 0x054F) and restores the border; so the loader does
  not call it, but has its own `LD_BYTES` routine: it runs the ROM's
  prologue (0x0556-0x055C) and jumps into the ROM at 0x0562, past the push
  of SA/LD-RET, so the ROM returns straight to the loader.  The loader
  restores the border from BORDCR (0x5C48) once, after its last load.
  BREAK during a load still aborts it: the loader returns to BASIC
  (`to_basic`), without the "D BREAK - CONT repeats" report.
  Before, the ISR could run after every load, and for the whole swap or
  decompression of the first SUB, which ran before the first `di`: on 128K
  it then wrote FRAMES (0x5C78) into a SUB loaded at 0x5B00 and covering
  it, before that SUB ran (#274).  48K is not affected: there SUBs are
  loaded at 0xC000 or above, away from the system variables.

- The stack (#275).  The BASIC loader's `CLEAR` (24063 on 48K, 32768 on
  128K) leaves the BASIC stack right below the ASM loader (0x5E00 on 48K,
  0x8000 on 128K), where a SUB may be loaded.  So the ASM loader saves the
  BASIC stack pointer (it is used again only to return to BASIC after a
  tape loading error) and sets SP to the start of the main binary (0x5F00
  on 48K; `base_code_address` of `interrupts_128` in
  `etc/rage1-config.yml`, 0x8184 by default, on 128K) before it loads
  anything.  The stack then lives between the end of the loader and the
  start of the main binary, a range that no SUB may be loaded, decompressed
  or swapped into (loadertool rejects such a SUB).

- A SUB runs on that stack, and its own code has `main start - loader end -
  2` bytes of stack room (the 2 bytes are the return address of the
  loader's `call` to the SUB).  The loader itself needs at most 6 bytes of
  it, the call frames of a tape load or of the ZX0 decompressor: no ROM ISR
  runs on it (see above; `tools/loadertool.pl` gives the derivation).  The
  size of the loader depends on the number of banks and SUBs (see the
  table below); the main start does not change.  Keep the SUB's stack use
  below the room left: its stack writes go down into the loader's code.

  Loader sizes of the test games (z88dk 2.4 host build), and the stack
  room left:

  | Game           | Target | Banks | SUBs | Loader          | Stack area      | Room for a SUB |
  |----------------|--------|-------|------|-----------------|-----------------|----------------|
  | `minimal`      | 48K    | -     | 0    | 56 bytes        | 0x5E38-0x5EFF   | 198 bytes      |
  | `sub_bufs_48`  | 48K    | -     | 1    | 76 bytes        | 0x5E4C-0x5EFF   | 178 bytes      |
  | `default`      | 128K   | 3     | 0    | 133 bytes       | 0x8085-0x8183   | 253 bytes      |
  | `sub_bufs_128` | 128K   | 2     | 4    | 304 bytes       | 0x8130-0x8183   | 82 bytes       |

  Each bank adds 21 bytes to the loader and each SUB 20 (load and call),
  plus 9 for a compressed SUB and 24 for a swapped one; the first
  compressed SUB adds the 69-byte ZX0 decompressor and the first swapped
  one a 10-byte swap routine.  The loader must still leave its own 6
  bytes of stack below the main start (#273).

- The loader and its own stack must fit below the main start (#273): the
  build fails, after assembling the loader, if the loader size plus 6
  bytes is larger than main start - loader ORG (256 bytes on 48K, 388 on
  128K with the default `base_code_address`), with a message giving the
  sizes.  On 48K this limits a game to 9 plain SUBs (#281).

## Build changes

- For each SUB there will be a directory under `game_src` called
  `sub_<subname>`, where `subname` is the name specified with the NAME
  parameter described above.

- The code inside each of those directories must be completely
  self-contained.  They need to be completely independent programs that can
  run standalone.

- A private Makefile skeleton will be provided to compile the same code
  either as a standalone TAP file (for easy testing and debugging) or as a
  headerless TAP file which can be used in the global RAGE1 build. This can
  be copied to the SUB directory as a starting point.

- The global RAGE1 Makefile will use a specific `sub_bin` target in the
  private Makefile for the binary output, which will be called `sub.bin`,
  and another one `sub_tap_nohdr` for generating a headerless TAP file.

- The loader tool will be modified to gather information about the SUBs and
  generate additional code for loading and running them before jumping to
  the main program.

## RAGE1 startup changes

- The SUBs will run befre any RAGE1 initialization has taken place, even
  before the `main()` function has been called.  This is to ensure that the
  RAGE1 engine initializes everything after all SUBs have run, so no
  unexpected changes can happen.

- Only the SUBs configured in GAME_CONFIG will be run.

- When the SUBs return, the rest of the RAGE1 game startup will continue. 
  RAGE1 will take full control over the machine and the DSBUF and SP1BUF
  will be wiped and used for their intended purpose during the game.  At
  this point, the entry code stored in DSBUF and SP1BUF will be fully gone.

## Code notes for SUBs and Z88DK

- Try to use as little of the standard library and the ROM as possible (or
  not at all).  The library and ROM assume that they control the machine,
  and that you'll return to BASIC, and they update some SYSVARs (which may
  corrupt some of your code)

- Try to use --no-crt compilation option (for no CRT), and use your own
  trivial CRT (in asm) to set an ORG, call `main()` and return to the
  caller.

- A SUB completely done in assembler allows you full control of the code
  that will run.

- See the SUBs in `game_src` directory inside the test games `sub_bufs_128`
  and `sub_bufs_48` for working examples of SUBs.

## SUBs on the CPC 464 (cpc-flat, #364)

On the CPC the main binary is loaded by AMSDOS, not by a RAGE1 loader, so
a game with SUBs boots from a BASIC loader instead:

- `tools/loadertool.pl --platform cpc-flat` writes it from
  `engine/loader-cpc-flat/loader.bas.in` as an ASCII BASIC program:
  `MEMORY` below the lowest SUB, a `LOAD` of every SUB at its
  `LOAD_ADDRESS`, a `CALL` of every SUB at its `RUN_ADDRESS` (both in
  `GAME_CONFIG` order), then `RUN"MAIN.`.

- `Makefile-cpc-flat` builds each SUB with its own Makefile (target
  `sub_bin`, as on ZX) and writes the disc: `GAME` (the BASIC loader, so
  `RUN"GAME.` boots every CPC game), `MAIN` (the main binary) and
  `SUB<n>.BIN` (n the SUB's order in `GAME_CONFIG`, with an AMSDOS header).
  The `.cpc` and `.cdt` images hold the main binary only.

- A SUB runs before the main binary is loaded, which is loaded over it, so
  it may use any RAM BASIC leaves free: loadertool accepts a SUB in
  `0x1400-0xA67B` (above the BASIC loader and the 4K file buffer BASIC
  needs below `MEMORY`: on an emulated 464 a SUB at 0x1100 fails with
  "Memory full" and one at 0x1200 boots; up to HIMEM on a CPC with
  AMSDOS). It runs where it is loaded: `ORG_ADDRESS` must be `LOAD_ADDRESS`
  and `COMPRESS=1` is rejected.

- A SUB runs with the firmware alive, called from BASIC: it may call the
  firmware, must leave interrupts enabled, must keep the alternate register
  set and the stack, and returns with `RET`.

- A SUB is machine code for one machine: the game's `cpc464/` overlay gives
  its own `game_src/sub_<name>/` (Makefile and source) and its own
  `game_data/game_config/Game.gdata` (the SUB's CPC address), as
  `games/sub_bufs_48` does. Tape (`.cdt`) loading of SUBs is not done yet.

## SUBs on the CPC 6128 (cpc-banked, memory map S, #419)

A cpc6128 game with SUBs boots from the same BASIC loader as on the CPC
464, which RUNs the boot stage (`engine/loader-cpc-banked/boot.asm`)
instead of the main binary:

- `tools/loadertool.pl --platform cpc-banked` checks the SUBs and writes
  the loader and the list of SUB files as for cpc-flat.

- `Makefile-cpc-banked` builds each SUB with its own Makefile and writes
  the disc: `GAME` (the BASIC loader), `MAIN` (the boot stage, the `GAME`
  of a game without SUBs), the bank files `GAME.B<n>` and the SUBs,
  `SUB<n>.BIN`. The `.cpc` and `.cdt` images are those of the game
  without its SUBs.

- The SUBs run before the boot stage is loaded, with the firmware alive,
  so the rules of the CPC 464 apply: a SUB runs where it is loaded, in
  `0x1400-0xA67B` (the low memory of map S and its program space up to
  `0xA67B`), with no `COMPRESS=1` and no `ORG_ADDRESS` other than
  `LOAD_ADDRESS`. It cannot be in a bank: the boot stage loads the banks
  after the SUBs have run. AMSDOS then loads the boot stage over them,
  which boots the game as it does a game without SUBs.

- `games/sub_bufs_128` has a `cpc6128/` overlay: two SUBs, `lowmem` at
  `0x1400` and `codebuf` at `0x8000`, each a CPC program that shows its
  name and waits for a key, as the CPC SUB of `sub_bufs_48`.
