; SUB ldzx0 of the tier U program "loading", variant sub128:
; LOAD_ADDRESS=0x6800 ORG_ADDRESS=0xE000 COMPRESS=1.
; The script checks that it runs once, at its RUN_ADDRESS, with interrupts
; disabled, and that the bytes at ORG are this file assembled.
; It waits for a key press and release (the script presses SPACE) and
; returns to the loader; it never enables interrupts (SINGLE-USE-BLOBS.md).

    org 0xE000

entry:
    nop                 ; the loops below must not jump back to the entry
key_down:
    xor a
    in a,(0xfe)
    cpl
    and 0x1f
    jr z,key_down       ; wait until a key is down
key_up:
    xor a
    in a,(0xfe)
    cpl
    and 0x1f
    jr nz,key_up        ; then until every key is up
    ret

    defm "SUB ldzx0 LOAD_ADDRESS=0x6800 ORG_ADDRESS=0xE000 COMPRESS=1"
; runs of equal bytes, so that ZX0 has matches to encode
    defs 64, 0xA5
    defm "0123456789"
    defs 32, 0x5A
    defm "0123456789"
