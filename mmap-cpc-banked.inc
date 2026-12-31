;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;
;; RAGE1 memory map for the linker: cpc-banked (CPC 6128), memory map S
;; (doc/obsolete/MULTIPLATFORM-PLAN.md section 5.2, #408)
;;
;; Enabled by `#pragma output MMAP = -1` (zpragma-cpc-banked.inc) and staged
;; as ./mmap.inc by Makefile-cpc-banked (crt/classic/crt_section.inc includes
;; "./mmap.inc" when __MMAP == -1).  This is z88dk's classic standard map
;; (crt/classic/crt_section_standard.inc) with one addition: the sections
;; code_crt_common (the engine's state shared with the interrupt handler,
;; engine/src/cpc-banked/asmdata_cpc_banked.asm, the handler itself and the
;; generated dataset_info) and code_compress_zx0 (the dataset decompressor),
;; which the standard map does not place (the linker would put them at
;; 0x0000), are placed after the startup code.
;;
;; The whole program (code, data, bss) is one block from CRT_ORG_CODE
;; (0x8000) up to 0xFFFF, always mapped: the bank window, 0x4000-0x7FFF, is
;; the screen, and the stack and buffers are below 0x4000.  No BANK_<n>
;; sections: the bank files are built by tools/banktool.pl and loaded by the
;; boot stage (engine/loader-cpc-banked/boot.asm).
;;
;; This file is published under the same license as Z88DK itself.
;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

    SECTION CODE
    SECTION code_crt_init
    SECTION code_crt_init_exit
    SECTION code_crt_exit
    SECTION code_crt_exit_exit
    SECTION code_crt_common
    SECTION code_compress_zx0

    INCLUDE "crt/classic/crt_section_code.inc"
    INCLUDE "crt/classic/crt_section_rodata.inc"
    SECTION ROMABLE_END
IF !__crt_model
    INCLUDE "crt/classic/crt_section_data.inc"
ENDIF
    INCLUDE "crt/classic/crt_section_bss.inc"
IF __crt_model > 0
    SECTION DATA
    org     -1
    defb    0		; control name of data binary
    INCLUDE "crt/classic/crt_section_data.inc"
ENDIF
    SECTION BSS_END
