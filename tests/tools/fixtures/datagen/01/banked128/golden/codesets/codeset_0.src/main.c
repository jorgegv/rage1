#include <stdlib.h>

#include "features.h"

#include "rage1/codeset.h"

#include "game_data.h"

// codeset functions table
extern void menu_fn( void );
codeset_function_t codeset_functions[ 1 ] = {
	&menu_fn,
};

// binary data item 'banked_blob'
uint8_t banked_blob[ 8 ] = {
	0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88
};

