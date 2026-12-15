;;-----------------------------------------------------------------------------
;; RAGE1 - CPC backend : translated cpctelera video primitives (Phase R1-5/R2)
;;
;; Hand-translated sdas -> z88dk z80asm from cpctelera (pinned 662fc885):
;;   src/video/cpct_setVideoMode.asm (+ _cbindings.s)
;;   src/video/cpct_setPALColour.asm (+ _cbindings.s)
;;   src/video/videomode.s        (constants)
;;   src/firmware/cpc_mode_rom_status.s (mode/rom status byte)
;;   src/video/cpct_setBorder / GA border-ink set (moved here from the deleted
;;   cpct_gfx_m1.asm, #336)
;;
;; cpctelera is LGPL-3.0 (c) ronaldo / Fremos / Cheesetea / ByteRealms
;; (@FranGallegoBR). These translations are LGPL-derived works, built as
;; ordinary engine asm.  The external/cpctelera submodule (canonical reference)
;; was removed at R10; these translations derive from cpctelera commit 662fc885.
;; See engine/src/cpc/README.md.
;;-----------------------------------------------------------------------------

        MODULE cpct_video_poc

        defc GA_port_byte = 0x7F        ;; 8-bit port of the Gate Array
        defc PAL_INKR     = 0x40        ;; GA "set INK of selected PEN" command
        defc PAL_BORDER   = 0x10        ;; "border" is PEN 16 on the Gate Array

;;-----------------------------------------------------------------------------
;; Mode / ROM / interrupt-generator status byte. Default 0x8D matches
;; cpctelera's cpc_mode_rom_status.s (mode 1, upper+lower ROM disabled).
;;-----------------------------------------------------------------------------
        PUBLIC _cpct_mode_rom_status
_cpct_mode_rom_status:
        defb 0x8D

;;-----------------------------------------------------------------------------
;; void cpct_setVideoMode( u8 videoMode ) __z88dk_fastcall
;;   fastcall: videoMode in L.  Sends SET_VIDEO_MODE to the Gate Array.
;;-----------------------------------------------------------------------------
        PUBLIC _cpct_setVideoMode
_cpct_setVideoMode:
        ld   c, l                       ;; C = video mode (0..3)
        ld   hl, _cpct_mode_rom_status
        ld   a, (hl)                    ;; A = current mode/rom/int status
        and  0xFC                       ;; clear the 2 mode bits
        or   c                          ;; insert requested mode
        ld   b, GA_port_byte            ;; B = 0x7F (GA port hi byte; lo byte ignored by GA)
        out  (c), a                     ;; GA: set video mode
        ld   (hl), a                    ;; remember new status
        ret

;;-----------------------------------------------------------------------------
;; void cpct_setPALColour( u8 pen, u8 hw_ink ) __z88dk_callee
;;   callee: params on stack; after the pop/ex below  L = pen, H = hw_ink.
;;-----------------------------------------------------------------------------
        PUBLIC _cpct_setPALColour
_cpct_setPALColour:
        pop  hl                         ;; HL = return address
        ex   (sp), hl                   ;; L = pen, H = hw_ink ; ret addr back on stack
        ld   b, GA_port_byte            ;; B = 0x7F
        out  (c), l                     ;; GA: select PEN (PENR cmd 0x00 | pen, in L)
        ld   a, PAL_INKR                ;; A = INKR command (0x40)
        or   h                          ;; A = 0x40 | hw_ink
        out  (c), a                     ;; GA: set INK of the selected PEN
        ret

;;-----------------------------------------------------------------------------
;; void cpct_setBorder( u8 hw_ink ) __z88dk_fastcall
;;   Sets the CPC border colour. fastcall: hw_ink in L (the 6-bit GA hardware
;;   ink value, NOT firmware index).  Border is PEN 16 on the Gate Array.
;;-----------------------------------------------------------------------------
        PUBLIC _cpct_setBorder
_cpct_setBorder:
        ld   c, l                       ;; C = hw_ink
        ld   b, GA_port_byte            ;; B = 0x7F
        ld   a, PAL_BORDER              ;; select PEN 16 (border): cmd 0x00 | 16
        out  (c), a
        ld   a, PAL_INKR                ;; INKR command (0x40)
        or   c                          ;; A = 0x40 | hw_ink
        out  (c), a                     ;; set border ink
        ret
