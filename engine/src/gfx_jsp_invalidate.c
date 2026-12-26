////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// A file of its own: only in the games that call it (ENGINE_LIB_CSRC,
// Makefile.common)

#include "rage1/platform.h"

#include "rage1/gfx.h"

#include "game_data.h"

#if defined( BUILD_FEATURE_GFX_BACKEND_JSP ) && defined( GFX_JSP_SCREEN_MOVED )

// gfx_jsp.c
extern struct jsp_rect gfx_jsp_rect;
void gfx_jsp_cpc_rect( struct jsp_rect *dst, gfx_rect_t *src );

void gfx_jsp_invalidate( gfx_rect_t *rect ) __z88dk_fastcall {
    gfx_jsp_cpc_rect( &gfx_jsp_rect, rect );
    jsp_invalidate_rect( &gfx_jsp_rect );
}

#endif // BUILD_FEATURE_GFX_BACKEND_JSP && GFX_JSP_SCREEN_MOVED
