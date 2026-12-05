        org	23296
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Asset index for this bank - This structure must be the first data item
;; generated in the bank: it contains pointers to the rest of the bank data
;; items!
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

        section	data_compiler

extern	_all_btiles
extern	_all_sprite_graphics
extern	_all_flow_rules
extern	_all_screens

public	_all_assets_dataset_1

_all_assets_dataset_1:
    dw	1		;; .num_btiles
    dw	_all_btiles		;; .all_btiles
    db	1		;; .num_sprite_graphics
    dw	_all_sprite_graphics	;; .all_sprite_graphics
    db	1		;; .num_flow_rules
    dw	_all_flow_rules	;; .all_flow_rules
    db	1		;; .num_screens
    dw	_all_screens	;; .all_screens

