; SUB ldswap of the tier U program "loading", variant sub128:
; LOAD_ADDRESS=0x6000 ORG_ADDRESS=0xD200 RUN_ADDRESS=0xD208.
; The script checks that it runs once, at its RUN_ADDRESS, with interrupts
; disabled, and that the bytes at ORG are this file assembled.
; It waits for a key press and release (the script presses SPACE) and
; returns to the loader; it never enables interrupts (SINGLE-USE-BLOBS.md).

    org 0xD200

; RUN_ADDRESS is ORG + 8: executing ORG is a fault the script reports
    defm "LDSWAP-O"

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

    defm "SUB ldswap LOAD_ADDRESS=0x6000 ORG_ADDRESS=0xD200 RUN_ADDRESS=0xD208"
