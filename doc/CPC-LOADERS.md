# The CPC loaders, for who knows the ZX one

How a RAGE1 game gets from the disc or the tape into the memory of an Amstrad
CPC, compared with the ZX Spectrum 128 loader (`engine/loader-zx128/`). It is
about the CPC 6128, whose loader is the complete one; the CPC 464 is at the end.

The figures of files, times and tracks are those of a real game in development:
Cesare, `PLATFORM cpc6128`, with a loading screen, 4 bank files and 3 SUBs
(single use blobs, code that runs once at boot). Where something was read in a
disassembly of the ROMs, the address is given; `W+n` is byte n of the workspace
of AMSDOS.

## The idea

On the ZX the tape is a row of blocks without names. The loader knows how many
there are, in what order and how long each is, because the build wrote it in the
code, and it reads them with `LD_BYTES`, a routine that needs nothing but the
ROM.

On the CPC the disc has files with names, and reading one takes a small
operating system: the firmware (32K of ROM, and RAM at `0xB100-0xBFFF`) and AMSDOS
(another ROM, and RAM at `0xA700-0xABFF`). So the CPC loader has two halves:

1. **With the firmware on**, it loads every file into the RAM that the firmware
   leaves free. It cannot put things where the game wants them if the firmware
   lives there.
2. **With the firmware off**, it has the whole machine, but cannot read the disc
   any more. It moves each thing to its final place and starts the game.

Everything else follows from this. In particular, the program is not loaded at its
address, `0x8000`, as the ZX does: it would run over AMSDOS and the firmware while
they are loading it. It is loaded low and packed, and unpacked at the end.

| | ZX 128 | CPC 6128 |
|---|---|---|
| First program | BASIC, that loads and calls the asm loader | none: `RUN"GAME` loads and runs machine code |
| Loader | `asmloader.asm.in` at `0x8000`, written by `loadertool.pl` | `boot.asm` at `0x0200`; the same for all the games, with a list of banks and SUBs |
| Reads with | `LD_BYTES` in the ROM, entered at `0x0562` | firmware calls `CAS IN OPEN`, `CAS IN DIRECT`, `CAS IN ABANDON` |
| What to read | the next block | a file, by name |
| Address and length | in the code of the loader | the address in the code; the length in the file's header |
| Interrupts while loading | off | on: the firmware needs them |
| Bank switch | `out (0x7FFD)`, bank at `0xC000` | `out (0x7Fxx)`, bank at `0x4000` |
| Main program | loaded at its address, not packed | loaded low, packed; unpacked to `0x8000` |
| Order | banks, program, SUBs | program (packed, with the boot stage), banks, SUBs |
| Loading error | back to BASIC | the loader stops in a loop |

## The disc

### Tracks, sectors and blocks

`z88dk-appmake +cpmdisk -f cpcsystem` makes the disc, in the "system" format of
the CPC: one side, 40 tracks, 9 sectors of 512 bytes in each track, numbered `0x41`
to `0x49`. (In the "data" format they are `0xC1` to `0xC9`, and that is how AMSDOS
tells them apart.)

`appmake` writes the sectors of each track in order, 1 to 9. `tools/dsk-interleave.pl`
then puts them in the order in which the CPC formats its discs, and starts each
track two places later than the one before it (that shift is ours, not the CPC's):

```
track 0:  1 6 2 7 3 8 4 9 5
track 1:  9 5 1 6 2 7 3 8 4
track 2:  8 4 9 5 1 6 2 7 3
```

The sectors keep their numbers and their data; only where they are on the
track changes. The files do not notice, but the time to load them does: see "What
the time goes in".

iDSK 0.13 cannot read these discs, because it uses the sector order of track 0 for
all the tracks; libdsk, Caprice32 and MAME can.

- Tracks 0 and 1 are reserved for CP/M. The boot code of CP/M would be there; we
  do not use it.
- The rest is numbered in **blocks** of 1K, two sectors: 171 blocks.
- Blocks 0 and 1 are the **directory**: 64 entries of 32 bytes.

There is no FAT. The directory entry itself has the list of blocks of the file:

```
byte 0       user number, 0xE5 if the entry is free
     1-8     name, with spaces at the end
     9-11    extension
     12      extent: 0 for the first entry of the file, 1 for the second...
     15      records of 128 bytes in this entry, 0x80 if it is full
     16-31   the numbers of its blocks, up to 16
```

An entry holds 16K, so a file of more has several. The 16K of `SCREEN` already
need two, because of the header (below). After a file of 16 blocks, or of 32, 48..., `appmake`
adds an empty entry, all zeros, that `CAT` shows as a file of 0K with no name;
`tools/dsk-interleave.pl` frees it. The disc of the game:

| File | Blocks | Loaded at | Bytes | What it is |
|---|---|---|---|---|
| `GAME` | 2 | `0x0040` | 124 | the stage that shows the loading screen |
| `SCREEN` | 3-19 | `0xC000` | 16,384 | the loading screen |
| `MAIN` | 20-39 | `0x0200` | 19,450 | the boot stage, with the program packed |
| `GAME.B4` | 40-54 | `0x4000` in bank 4 | 14,794 | bank 4 |
| `GAME.B5` | 55-70 | `0x4000` in bank 5 | 16,149 | bank 5 |
| `GAME.B6` | 71-86 | `0x4000` in bank 6 | 15,613 | bank 6 |
| `GAME.B7` | 87-101 | `0x4000` in bank 7 | 15,118 | bank 7 |
| `SUB0.BIN` | 102-106 | `0x8C80` | 4,510 | first SUB |
| `SUB1.BIN` | 107-109 | `0x5700` | 2,918 | second SUB |
| `SUB2.BIN` | 110-120 | `0x6280` | 10,509 | third SUB |

The files are in the order in which they are read, each in consecutive blocks, so
the head only goes forward, except that it returns to the directory (track 2) to
open each file.

A game without a loading screen has no `SCREEN` nor `MAIN`: `GAME` is the boot
stage itself.

### The header of a file

A binary file starts with 128 bytes that the directory knows nothing about. It is
the equivalent of the 17 bytes of the ZX tape header, but inside the file:

```
byte 18      type: 0 BASIC, 2 binary
     21-22   load address
     24-25   length
     26-27   entry address
     64-66   length again, 24 bits
     67-68   checksum: the sum of bytes 0 to 66
```

If the checksum is not right, AMSDOS takes the file as one without a header (a text).
`z88dk-appmake +cpc --org --exec` writes it.

## Reading a file: from the call to the disc controller

This is the code that loads a bank, without the error checks
(`engine/loader-cpc-banked/boot.asm`):

```
	ld	b,7			; length of the name
	ld	hl,boot_bank_name	; "GAME.B4"
	ld	de,0x4000		; a 2K buffer
	call	0xBC77			; CAS IN OPEN
	ld	hl,0x4000		; where to load it
	call	0xBC83			; CAS IN DIRECT: the whole file
	call	0xBC7D			; CAS IN ABANDON
```

`CAS IN ABANDON` closes the file, as `CAS IN CLOSE` (`0xBC7A`) does, but leaves the
motor of the drive on for the next one.

`CAS` is for cassette: the calls are those of the CPC 464, which only had tape.

### 1. The jump table

A program never calls the ROM of the CPC directly. It calls a table in RAM, from
`0xBB00`, with 3 bytes for each call, and it is there to be changed. In a
machine without a disc, `0xBC77` leads to the tape routine. AMSDOS, when it
starts, writes over 13 entries of the table (`0xCCD5`): `CAS IN OPEN` to
`CAS TEST EOF`, `CAS OUT OPEN` to `CAS OUT DIRECT`, and `CAS CATALOG`. In each it
puts

```
	rst	0x18		; far call
	defw	W+0x18B		; where the address is: 0x30, 0xCD, and the ROM number, 7
```

`RST 0x18` pages in ROM 7, calls `0xCD30` in it, and on the way back leaves the ROMs
as they were. The 13 entries go to the same address; `0xCD30` looks at the return
address on the stack to know which one was called, and jumps to its routine.

That is why the same loader works from disc and from tape: the calls are the
same, and what changes is who has written the table. `|TAPE` puts back the
original entries, which AMSDOS keeps at `W+0x164`.

### 2. Open (`0xCEAF`)

It searches the directory for the name. If the name has no extension, it tries with
none, then `.BAS`, then `.BIN`; `RUN"GAME.` with the dot only tries the first.

Then it reads the first 128 bytes of the file, and if the checksum is right it
keeps them as the header. It returns with carry set, and the load address in `DE`,
the length in `BC` and the type in `A`. We ignore them.

The 2K buffer is only for reading byte by byte (`CAS IN CHAR`). `CAS IN DIRECT`
does not touch it on disc, so we give it the address where the file goes.

### 3. Read (`0xCFF5`)

It divides the length by 128 and reads that many **records** of 128 bytes. For
each one it finds the block in the list of the directory entry, and from it the
track and the sector. If that sector is not the one it already has, it reads it
to its own buffer of 512 bytes (`W+0x2B0`, `0xA9B0`); then it copies the 128 bytes
to their place with an `LDIR`. What is left over, less than 128 bytes, goes through
another buffer, so not one byte is written after the end of the file.

So every byte is copied twice, and AMSDOS never reads directly to our
address. In exchange we can load to any RAM that is paged in, even
under a ROM: with the AMSDOS ROM at `0xC000`, a write goes to the RAM below it.
`SCREEN` is loaded that way, and you see it appear.

### 4. The sector (`0xC666`)

The disc controller is a µPD765, the same as in the Spectrum +3. It has two ports, and
the motor another:

| Port | What |
|---|---|
| `0xFA7E` | the motor: 1 on, 0 off |
| `0xFB7E` | status |
| `0xFB7F` | commands and data |

To read a sector, AMSDOS turns the motor on if it is off, and waits a second (50
ticks, `0xC5D4`); moves the head with command `0x0F`; and sends the nine bytes of a
read command:

```
0x66, drive, track, 0, sector, 2, last sector, gap, 0xFF
```

There is no DMA. The controller gives a byte each 32 µs and the Z80 has to be there
to take it, with the interrupts off (`0xC6DF`):

```
read:	inc	c		; 0xFB7F, data
	in	a,(c)
	ld	(hl),a
	dec	c		; 0xFB7E, status
	inc	hl
wait:	in	a,(c)
	jp	p,wait		; bit 7: is there a byte?
	and	0x20		; bit 5: is it still reading?
	jr	nz,read
```

It is the same work as in `LD_BYTES`, but by bytes and not by the length of the
pulses. If it fails it tries again, up to 16 times, moving the head.

Between sectors the interrupts are on again. The motor is turned off by a timer of
the firmware 5 seconds after the last access (250 ticks) or by `CAS IN CLOSE`, at
once (`0xD1B6`). `CAS IN ABANDON` enters the same routine 6 bytes later, after the
call that does it.

## The boot, step by step

### 0. `RUN"GAME`

BASIC opens the file, sees that it is binary, and calls `MC BOOT PROGRAM` in the
firmware (`0x05ED`): it resets the firmware, loads the file and jumps to its entry
address. The reset also means that **nobody has started the other ROMs again**,
AMSDOS among them. The jump table is that of the tape again.

So the first thing our program does is bring AMSDOS back
(`engine/loader-cpc/loadscreen.asm`, or `boot.asm` if there is no loading screen):

```
	ld	hl,(0xBE7D)		; the workspace of AMSDOS
	ld	a,(hl)			; its first byte: the drive in use
	ld	(ls_drive + 1),a
	ld	c,0xFF			; no ROM
	ld	hl,ls_fw
	call	0xBD16			; MC START PROGRAM: reset, and run ls_fw
ls_fw:	call	0xBCCB			; KL ROM WALK: starts all the ROMs
ls_drive:
	ld	a,0
	ld	hl,(0xBE7D)
	ld	(hl),a			; the drive again
```

Without the drive part, a game run from drive B would look for its other files in
A.

### 1. The loading screen stage: `GAME`, 124 bytes at `0x0040`

It sets the mode and the inks, loads `SCREEN` at `0xC000`, loads `MAIN` at `0x0200`
and jumps there. It is so low to leave all the rest to `MAIN`. On the ZX this
is done by the BASIC loader, with `LOAD "" SCREEN$`.

### 2. The boot stage loads: `MAIN`, at `0x0200`

It is `boot.asm` built with `-DBOOT_NO_RESTART`, because another reset would clear
the screen. First the banks. For each one:

```
	out	(0x7Fxx),0xC0 + n	; bank n at 0x4000-0x7FFF
	load GAME.B<n> at 0x4000
	out	(0x7Fxx),0xC0		; the normal RAM again
```

The gate array has this port, and the two top bits of the byte say what it is
for: `11`, the RAM configuration. The firmware does not know that we have changed it
and does not need to: it uses nothing between `0x4000` and `0x7FFF`.

Then the SUBs, each at its `LOAD_ADDRESS`. At this point the memory is:

```
0x0000  restart vectors of the firmware; free from 0x0040
0x0200  MAIN: boot stage, shared cells, packed program     to 0x4DF9
        free
0x5700  SUB1, SUB2, SUB0                                   to 0x9E1D
        free
0xA700  AMSDOS
0xAC00  the firmware, its jump table and its stack         to 0xBFFF
0xC000  the loading screen
```

Everything has to fit in the free RAM at once, up to `0xA6FB`. That is the hardest
limit of the CPC loader, and the reason to pack the program.

### 3. The firmware off

```
	di
	ld	bc,0x7F8D		; gate array: mode 1, both ROMs off
	out	(c),c
	ld	bc,0x7FC0		; the normal RAM
	out	(c),c
	ld	bc,0xFA7E		; bit 0 of C is 0: the motor off
	out	(c),c
	ld	sp,0x0200
```

From here on there is no way back: the RAM of AMSDOS and of the firmware is ours.
The motor is still on after the last file, and the timer of 5 seconds does not
work without interrupts, so the boot stage turns it off itself. It does it once,
here, whatever the files of the game are.

### 4. The SUBs run

One after another, as on the ZX and with the same code. See
[SINGLE-USE-BLOBS.md](SINGLE-USE-BLOBS.md).

### 5. The program

It is unpacked with ZX0 from the end of `MAIN` to `0x8000`, over the SUBs, AMSDOS,
the firmware and the loading screen, which until then is seen (at `0xC000`). Then
the RAM at `0x4000-0x7FFF` is cleared and the video is pointed to it (CRTC
registers 12 and 13): it is the screen of the game.

### 6. The last steps

`ei; ret` is written at `0x0038`, the interrupt vector, so that an interrupt does no
harm until the engine installs its own. The shared BTile cells are copied to
`0x0100` ([SHARED-BTILE-CELLS.md](SHARED-BTILE-CELLS.md)), over the boot stage
itself, and it jumps to `0x8000`. The disc is not used again.

## What the time goes in

Measured in MAME, which models the disc turning, from the moment `RUN"GAME` turns
the motor on until the firmware is off, for the 119K of the game:

| | Seconds |
|---|---|
| sectors in order, `CAS IN CLOSE` after each file | 74.6 |
| sectors in order, `CAS IN ABANDON` | 66.6 |
| sectors alternated, the same in all the tracks, `CAS IN CLOSE` | 32.1 |
| sectors alternated and each track two places later, `CAS IN ABANDON` | **25.4** |

The last one is what the build makes.

### The turn of the disc

The disc takes 0.2 seconds to turn, and a sector passes under the head in 20
milliseconds. AMSDOS reads the sectors one by one. After each one it copies its four
pieces of 128 bytes, finds the block and the track of the next and sends the
command: about 13 milliseconds. If the next sector is right behind, its beginning
has passed already, and the drive waits a whole turn. With the sectors in order that
happens in almost all of them: 0.22 seconds each.

With one sector in between, it arrives in time: 0.04 seconds each. A track is read
in two turns and not in nine. With two in between (3 to 1) the load is 7 to 9
seconds longer.

The shift is for the next track. After sector 9 the head has to move, and
AMSDOS waits 12 milliseconds for the step and 15 for the head to settle: about 42 in
all, a little more than two sectors. Without the shift the first sector of the next
track is just at the limit. Depending on the space that there is between the sectors
and on whether the controller waits for the head to load (4 milliseconds by its data
sheet; MAME seems not to count them), it is lost in every track or in none: 24.2 to
29.7 seconds, in MAME and in a CPCEC changed to model the turn and that wait. With
two places more it is always in time: 25.4 to 26.0.

### The motor

`CAS IN CLOSE` turns it off, and the next `CAS IN OPEN` turns it on and waits a
second. With 10 files, 8 seconds in all. That is why all the files are closed with
`CAS IN ABANDON`, but for the last one of a CPC 464 with a loading screen.

### The directory

The head goes back to track 2 to open each file, and once more in the middle of those
that have two entries. It is about 12 of the 25 seconds.

### The emulators

Caprice32 and CPCEC do not make the program wait for the disc to turn: the order of
the sectors does not change anything in them, only the motor does. The same load
goes from 24.5 to 16.6 seconds in CPCEC and from 24 to 17 in Caprice32. A real machine
has not been measured.

## The tape

`game.cdt` has the same files in the same order, and the calls are the same ones.
What changes:

- Before `RUN"`, on a 6128, one has to type `|TAPE`. After `RUN"` the jump
  table is that of the tape, so the stage built for the tape does not start AMSDOS
  again.
- The firmware asks to press PLAY for each file. `CAS NOISY` (`0xBC6B`) with A
  other than 0 turns off those messages.
- The files are in pieces of up to 2K, each with a header. The names count: the
  firmware passes over the files that do not have the one asked for.
- `CAS IN ABANDON` and `CAS IN CLOSE` are the same routine (`0x2550` and `0x2557` in
  the ROM of the 6128; `CLOSE` only looks first if there is a file open), and
  neither touches the motor of the tape.

A tape at 2,000 baud takes about 5 seconds for each K, so this game needs more than
10 minutes.

## The CPC 464

It has 64K and no banks (`cpc-flat`), and the program is loaded at its address,
`0x0100`, not packed: `GAME` is the whole game, and the firmware loads it with
`RUN"`. With a loading screen, `GAME` is the stage of step 1 and `MAIN` the
program. With SUBs, `GAME` is a BASIC program that loads them, calls them and does
`RUN"MAIN.` The code and data have to end below AMSDOS. See
[CPC-MEMORY-MAP.md](CPC-MEMORY-MAP.md).

## Where each thing is

| File | What |
|---|---|
| `engine/loader-cpc/loadscreen.asm` | the loading screen stage |
| `engine/loader-cpc-banked/boot.asm` | the boot stage of the 6128 |
| `engine/loader-cpc-banked/boot.sub*.in` | what `tools/loadertool.pl` adds to it for the SUBs |
| `engine/loader-cpc-flat/loader.bas.in` | the BASIC loader of the 464, for SUBs |
| `tools/dsk-interleave.pl` | the order of the sectors on the disc |
| `Makefile-cpc-banked` | targets `boot`, `loadscreen`, `dsk` and `cdt` |
| `memory_map.cpc-banked` in `etc/rage1-config.yml` | the addresses |
