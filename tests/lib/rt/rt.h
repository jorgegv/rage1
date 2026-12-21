////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// In-guest test library (TEST-PLAN.md 3.5). Output goes to the JNEXT magic
// port RT_MAGIC_PORT in line mode (jnext --magic-port 0xCAFF
// --magic-port-mode line), one line per case or event (on the CPC, under
// z88dk-ticks, into the buffer rt_out instead: TEST-PLAN.md §6a):
//
//   CASE <id> PASS
//   CASE <id> FAIL check=<n> got=<x> want=<y> fails=<k>
//   CASE <id> SKIP <reason>[ check=<n> got=<x> want=<y> fails=<k>]
//   EV <code> <arg>
//
// Numbers are decimal. check/got/want are those of the first failed check;
// fails is the number of failed checks in the case. A failed rt_check()
// reports got=0 want=1. rt_case_end() without rt_case_begin() reports
// "CASE NO_CASE_BEGIN FAIL". rt_case_skip() ends a case as SKIP instead (a
// behaviour under investigation: the reason names the issue, TEST-PLAN.md
// 3.3); the checks still run, and the first failed one is appended, so the
// line shows what the case would have reported.

#ifndef _RT_H
#define _RT_H

#include <stdint.h>

#define RT_MAGIC_PORT	0xCAFF

// CPC programs run under z88dk-ticks: output buffer size (rt.c)
#define RT_OUT_SIZE	2048

void rt_case_begin( const char *case_id );
void rt_check( uint8_t cond, uint8_t check_no );
void rt_check_eq16( uint16_t got, uint16_t want, uint8_t check_no );
void rt_case_end( void );
void rt_case_skip( const char *reason );
void rt_event( uint8_t code, uint8_t arg );

#ifdef __CPC__
// CPC programs (z88dk-ticks, TEST-PLAN.md §6a): a screen hash, which the
// runner compares with the case's reference, as "HASH <id> <8 hex digits>"
void rt_hash( const char *case_id, uint32_t hash );
#endif

// never inlined, and not empty (rt.c, #271): sync points for the JNEXT
// script (on execute @rt_mark when L == n ... / on execute @rt_done ...)
void rt_mark( uint8_t n ) __z88dk_fastcall;
void rt_done( void );

// back to the initial game state; only from USER_GAME_INIT / USER_GAME_LOOP
void rt_reset_game( void );

#endif // _RT_H
