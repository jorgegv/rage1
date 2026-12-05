;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;
;; We need this ASM file to force the linking of the codeset_assets_s
;; structure exactly at start of the binary (0xC000)
;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

	section	code_compiler
	org	49152

extern	_codeset_functions
public	_all_codeset_assets

_all_codeset_assets:
	dw	0			;; .game_state
	dw	0			;; .banked_assets
	dw	0			;; .home_assets
	db	1			;; .num_functions
	dw	_codeset_functions	;; .functions
