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

  Loader sizes of the test games (z88dk 2.5 host build, #271), and the stack
  room left:

  | Game           | Target | Banks | SUBs | Loader          | Stack area      | Room for a SUB |
  |----------------|--------|-------|------|-----------------|-----------------|----------------|
  | `minimal`      | 48K    | -     | 0    | 56 bytes        | 0x5E38-0x5EFF   | 198 bytes      |
  | `sub_bufs_48`  | 48K    | -     | 1    | 76 bytes        | 0x5E4C-0x5EFF   | 178 bytes      |
  | `default`      | 128K   | 3     | 0    | 133 bytes       | 0x8085-0x8183   | 253 bytes      |
  | `sub_bufs_128` | 128K   | 2     | 4    | 303 bytes       | 0x812F-0x8183   | 83 bytes       |

  Each bank adds 21 bytes to the loader and each SUB 20 (load and call),
  plus 9 for a compressed SUB and 24 for a swapped one; the first
  compressed SUB adds the 68-byte ZX0 decompressor and the first swapped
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
  and `sub_bufs_48` for working examples of SUBs (`sub_bufs_cpc` for the
  CPC).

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
  The `.cpc` image holds the main binary only. The tape (`.cdt`, #435)
  holds the same files in the order they load: `GAME`, the SUB files, then
  `MAIN`. Its `GAME` is the same loader with `!` before each file name
  (`LOAD"!SUB<n>.BIN"`, `RUN"!MAIN`), which turns BASIC's cassette
  messages off: after `RUN"` and PLAY every file loads without another
  "Press PLAY then any key:" (`CALL &BC6B,1`, CAS NOISY, before the
  `LOAD`s does not do it, #380).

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
  `game_data/game_config/Game.gdata` (the SUB's CPC address). The CPC test
  game `games/sub_bufs_cpc` is the game of `sub_bufs_48` with CPC SUBs
  (#427; it was the `cpc464/` overlay of `sub_bufs_48`).

## SUBs on the CPC 6128 (cpc-banked, memory map S, #422)

On the CPC 6128 SUBs work as on ZX 128: the boot stage
(`engine/loader-cpc-banked/boot.asm`, the disc file `GAME`) loads them and
runs them with the firmware off, so `COMPRESS=1` and an `ORG_ADDRESS` other
than `LOAD_ADDRESS` work as described above. (#419 had used the BASIC loader
of the CPC 464; the owner chose this model on 2026-12-18.)

- The order. AMSDOS loads `GAME` (the boot stage's code, then its payload,
  the program, ZX0-packed, #515) at `boot_org` (`0x0200`). The boot stage
  loads the bank files, then each SUB file `SUB<n>.BIN` (n its order in
  `GAME_CONFIG`) at its `LOAD_ADDRESS`, with AMSDOS, the base RAM paged in
  (RAM configuration `0xC0`). It switches the interrupts, the firmware and
  both ROMs off, sets its stack below `boot_org`, and runs the SUBs in
  `GAME_CONFIG` order, each as the ZX 128 loader does (the same code,
  `engine/loader-zx128`): swapped from `LOAD_ADDRESS` to `ORG_ADDRESS` and
  back, or decompressed there, and called at `RUN_ADDRESS` with interrupts
  disabled. After each SUB it sets the gate array back to mode 1 with both
  ROMs off and RAM configuration `0xC0`. Then it boots as a game without
  SUBs does: it unpacks the program to `0x8000`, moves the screen to
  `0x4000` and starts the program.

- Where a SUB may be. The SUBs run before the program is unpacked, so a SUB
  may sit where the program goes afterwards (`0x8000-0xFFFF`), as a ZX SUB
  sits in the buffers the game uses afterwards. `tools/loadertool.pl` checks
  the SUBs (with `--platform cpc-banked` when it writes their code, and with
  `-c` against the assembled boot stage):
  - nothing below `boot_org`: the restart vectors and the boot stage's
    stack (`0x0040-0x01FF`, about 450 bytes, for the boot stage and the
    SUBs);
  - loaded (`LOAD_ADDRESS`, the compressed size for `COMPRESS=1`): outside
    `GAME` (`boot_org` to its end, which the build prints) and outside the
    RAM of AMSDOS and the firmware, `load_limit` (`0xA6FC`) to `0xBFFF`,
    which AMSDOS cannot load over. That leaves the RAM from the end of
    `GAME` to `0xA6FB` and the screen of the firmware, `0xC000-0xFFFF`
    (where a SUB shows as noise until it runs), and the bank window
    `0x4000-0x7FFF` where `GAME` does not reach: that is the base RAM, the
    screen of map S afterwards;
  - run or decompressed (`ORG_ADDRESS`): outside `GAME`, but the firmware is
    off by then, so `0xA6FC-0xBFFF` is free too;
  - swapped (`ORG_ADDRESS` other than `LOAD_ADDRESS`, not compressed): it may
    run over the payload (the low memory of map S, `0x1400` in the test
    game), which the swap back restores, but not over the boot stage's code;
  - `RUN_ADDRESS` inside the run range; SUBs overlapping each other are
    rejected as on ZX.

- A SUB in a bank. There is no option for a SUB in banks 4-7: as on ZX 128,
  where a SUB at `0xC000` or above is in the bank paged in there (bank 0), a
  SUB in the window `0x4000-0x7FFF` is in the bank paged in there, the base
  RAM (RAM configuration `0xC0`), when it is loaded and when it runs.

- The contract, as on ZX 128: the SUB is called with interrupts disabled and
  must not enable them (the firmware's interrupt code would run, with its
  ROMs off); it runs on the boot stage's stack and returns with `RET`. The
  firmware is off: the SUB drives the hardware itself (gate array, CRTC,
  PPI/PSG for the keyboard), and it may page the ROMs or the banks in, but
  it must not run code or keep its stack in `0x0000-0x3FFF` while the lower
  ROM is in. The stack it is called on is the boot stage's, at
  `0x0040-0x01FF` (`SP` starts at `boot_org`), inside `0x0000-0x3FFF`:
  a SUB that pages the lower ROM in must first switch `SP` to RAM outside
  `0x0000-0x3FFF`, and switch it back after it pages the ROM out, before it
  returns (with the ROM in, a `RET` or `POP` there reads the ROM). It may
  change the mode, the ROMs and the RAM configuration (the boot stage sets
  them again), CRTC R12/R13 (the screen start) and the inks (the program
  sets those it uses; an ink it does not use keeps the SUB's colour: pen 2
  in the mono test game), but not the other CRTC registers. The screen it
  finds is the firmware's, at `0xC000`, in mode 1.

- `Makefile-cpc-banked` builds each SUB with its own Makefile, compresses it
  when `COMPRESS=1` (`z88dk-zx0`, as on ZX 128), assembles the boot stage
  with the SUB code loadertool writes (`boot_subs.inc`) and puts the SUB
  files on the disc, and on the tape after the bank files (the tape's boot
  stage loads them from there, #380).

- AMSDOS's `CAS IN OPEN` asks for a 2K buffer: the boot stage gives it the
  SUB's own `LOAD_ADDRESS`, as z88dk's CPC bank loader does. Measured in
  Caprice32 (#422, 6128 with AMSDOS): open, direct read and close of the
  three test SUBs change no RAM outside the SUBs but AMSDOS's own, so the
  2K from `LOAD_ADDRESS` past the end of a short SUB stay free. The
  `cpc6128/` overlay of `games/sub_bufs_cpc` runs that on a 6128 (#427):
  a SUB shorter than an AMSDOS record (128 bytes) loaded right below one
  loaded before it, which still runs, and a short one ending at `0xFFFF`,
  whose buffer would wrap onto the boot stage at `0x0000`.

- `games/sub_bufs_128` has a `cpc6128/` overlay with three SUBs, each a
  program that shows its name and waits for a key: `lowmem` (loaded at
  `0x9000`, swapped to `0x1400`), `codebuf` (loaded compressed at `0xA000`,
  decompressed to `0x8000`) and `window` (loaded and run at `0x6000`, in the
  bank window).

- `games/sub_bufs_cpc` has a `cpc6128/` overlay with three SUBs at the edges
  (#427), run in this order: `top` (0x60 bytes loaded and run at `0xFFA0`,
  ending at `0xFFFF`), `edge` (0x400 bytes at `0xA2FC`, ending at
  `0xA6FB`, `load_limit` - 1; it shows its name) and `below` (0x60 bytes at
  `0xA29C`, right below `edge`, loaded after it); `top` and `below` change
  inks. The last byte of `top` and of `edge` is a colour each SUB sets, so
  a load that stops short shows. Each waits for a key.

## The CPC 6128 compared with the ZX 128

The idea is the same, and so is most of the code: the `SINGLE_USE_BLOB` line, the
`sub_bin` target, all the SUBs loaded first and then run in order, and the code that
unpacks, swaps and calls them (`engine/loader-zx128/asmloader.sub-run-*`, used by
both). What changes is where the room is, because of the order in which things are
loaded and because of AMSDOS ([CPC-LOADERS.md](CPC-LOADERS.md)).

| | ZX 128 | CPC 6128 |
|---|---|---|
| Loaded by | the asm loader, with the ROM's tape routine, interrupts off | the boot stage, with AMSDOS, firmware and interrupts on |
| Arrives as | a tape block without a header | a file, `SUB<n>.BIN` |
| When it runs, the program is | already at its address | still packed, at `0x0200` and up |
| The room comes from | buffers that the engine fills later: the dataset buffer, and that of the sprite library | the same, and all the place of the program: `0x8000-0xFFFF` |
| Not to be loaded at | the loader, the program | `GAME`, and AMSDOS and the firmware (`0xA6FC-0xBFFF`) |
| Not to be run at | the loader; the program too, if it unpacks there | `GAME` (swapped: only its code) |
| Swapped with | anything but the loader, also the program | anything but the code of the boot stage, also the packed program |
| Stack | the loader's: 83 to 253 bytes in the test games | about 450 bytes, `0x0040-0x01FF` |
| Contended memory | `0x4000-0x7FFF` and the odd banks: a reason to swap | the same speed everywhere: no reason to swap for it |
| Interrupts while it runs | off | off |
| The screen it finds | the loading screen, `0x4000` | the loading screen, `0xC000` |
| Can use | the ROM, with care | no firmware: only the hardware |

Two limits of different kind, then:

- On the ZX the program is there from the start. A SUB fits in the holes that the
  program leaves, when it is loaded and when it runs.
- On the CPC there are two moments. **While loading**, everything is in memory at
  once and AMSDOS is alive: the program (packed) and all the SUBs have to fit
  between `0x0200` and `0xA6FB`, or in the screen. **While running**, AMSDOS and the
  firmware are gone, and a SUB can take everything above `GAME`, except the
  SUBs that still have to run.

So on the CPC the tight moment is the first one, and it is there that packing a SUB
pays.

### What the boot stage does with each kind

`hl`, `de` and `bc` are the load address, the `ORG_ADDRESS` and the size.

```
as it is             packed (COMPRESS=1)       elsewhere (ORG not LOAD)

call RUN_ADDRESS     call dzx0_standard        call memswap
                     call RUN_ADDRESS          call RUN_ADDRESS
                                               call memswap
```

and after each one, only on the CPC:

```
	di
	ld	bc,0x7F8D		; mode 1, both ROMs off
	out	(c),c
	ld	bc,0x7FC0		; the normal RAM
	out	(c),c
```

On the CPC the mode, the ROMs and the RAM are all in one chip, the gate array, and
a SUB may have changed any of them. If a ROM were left on at `0x0000`, the `ret`
that the boot stage does next would read its address from the ROM and not from the
stack.

### A SUB that unpacks itself over itself

`COMPRESS=1` needs the packed SUB and the unpacked one in different places at the
same time. When there is no room for the two, a SUB can unpack in place. RAGE1 does
not do it: the SUB is declared without `COMPRESS`, and it is a few bytes of code
followed by the packed data.

The trick is the direction. If the data are unpacked upwards over themselves, the
output soon runs over the packed data that are still to be read. `z88dk-zx0 -b` packs
them to be unpacked from the last byte to the first one:

```
before     [code][packed data      ]
                                   ^ reads from here down
after      [code]....[the program                          ]
                                                           ^ writes from here down
```

The one that writes starts far above and gets closer to the one that reads, because it
writes more bytes than it reads. They almost meet at the end, at the bottom. So
the destination has to start a few bytes above the packed data; `zx0` prints how
many, the "delta", which is 2 or 3 in the examples below. It would work on the ZX too.

```
	ld	hl,last byte of the packed data
	ld	de,last byte of the unpacked program
	call	asm_dzx0_standard_back	; from the z88dk library
	jp	program
```

What is above it in memory is lost, so it must not be a SUB that still has to
run, and the build does not check that.

### An example: three SUBs of 36 KB

The intro of Cesare, a tune, a voice and a comic, in the same order on both
machines. On the ZX (the program is at `0x8D90-0xD0DA`):

| SUB | Loaded at | Runs at | |
|---|---|---|---|
| Tune | `0xD200` | `0xD200` | as it is, in the buffer of the sprites |
| Voice | `0xF483`, packed, after the tune | `0xD1ED` | over the tune, which has already run |
| Comic | `0x6186`, packed, in the dataset buffer | `0xD1ED` | over the voice |

On the CPC (`GAME` ends at `0x4DF9`):

| SUB | Loaded at | Bytes | Runs at | Bytes | |
|---|---|---|---|---|---|
| Tune | `0x8C80-0x9E1D` | 4,510 | `0x8CD8-0xBFF0` | 13,081 | unpacks in place, over AMSDOS and the firmware |
| Voice | `0x5700-0x6265` | 2,918 | `0x9000-0xA668` | 5,737 | `COMPRESS=1`, over the tune |
| Comic | `0x6280-0x8B8C` | 10,509 | `0x62D8-0xA8B1` | 17,882 | unpacks in place, over the voice |

```
         loaded             tune runs          voice runs         comic runs
0x0200   GAME               GAME               GAME               GAME
0x5700   voice (packed)     voice (packed)     voice (packed)     free
0x6280   comic (packed)     comic (packed)     comic (packed)     COMIC
0x8C80   tune (packed)      TUNE                                  COMIC
0x9000                      TUNE               VOICE              COMIC
0xA6FC   AMSDOS, firmware   TUNE               free               COMIC, to 0xA8B1
0xC000   the screen         the screen         the screen         the screen
```

The first one to run is the highest in memory because it grows upwards, where
nothing is waiting. Loaded, the three take 17,937 bytes; unpacked they are 36,700,
which is more than all the RAM that is free while loading.
