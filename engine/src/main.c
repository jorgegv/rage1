//////l//////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
// 
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
// 
////////////////////////////////////////////////////////////////////////////////

#include "rage1/input.h"

#include "features.h"

#include "rage1/audio.h"
#include "rage1/memory.h"
#include "rage1/interrupts.h"
#include "rage1/controller.h"
#include "rage1/screen.h"
#include "rage1/game_loop.h"
#include "rage1/hero.h"
#include "rage1/game_state.h"
#include "rage1/debug.h"
#include "rage1/dataset.h"
#include "rage1/codeset.h"
#include "rage1/charset.h"
#include "rage1/timer.h"

#include "rage1/banked.h"

#include "game_data.h"

void init_program(void) {

   // from this point, RAGE1 takes full control of the machine and memory
   init_memory();
   init_gfx();
   init_interrupts();
   init_datasets();

#ifdef	BUILD_FEATURE_CODESETS
   init_codesets();
#endif

#ifdef	BUILD_FEATURE_CODESETS_48
   // 48K: the codeset assets structure is home data (datagen)
   codeset_assets = &all_codeset_assets;
#endif

// B7 step 9.3: init_banked_code() only matters when engine code runs BANKED:
// on ZX 128, and on cpc-banked (bank 4, #413)
#if defined( BUILD_FEATURE_ZX_TARGET_128 ) || defined( BUILD_FEATURE_PLATFORM_CPC_BANKED )
   // this must be called after datasets have been initialized
   init_banked_code();
#endif

   init_controllers();
   init_hero();

#ifndef BUILD_FEATURE_GAMEAREA_COLOR_FULL
   // btiles drawn before the first game (menu, intro) need it too
   game_state.default_mono_attr = GAMEAREA_COLOR_MONO_ATTR;
#endif

#ifdef BUILD_FEATURE_HERO_HAS_WEAPON
   init_bullets();
#endif

// B7 step 9.3: this ZX-128 beeper init is ZX-specific; on CPC the beeper SFX is
// the inline no-op stub and cpc-flat never calls it, so keep cpc-banked aligned
// with cpc-flat (no call). Stays ZX-128-only. ZX128 byte-identical.
#ifdef BUILD_FEATURE_ZX_TARGET_128
   // this one is only needed when compiling for 128
   // for 48 mode the beepr gets initialized by regular BSS init code
   audio_sfx_beeper_init();
#endif

#ifdef	BUILD_FEATURE_CUSTOM_CHARSET
   init_custom_charset();
#endif

#ifdef BUILD_FEATURE_GAME_TIME
   init_timer();
#endif
#ifdef BUILD_FEATURE_AUDIO_MUSIC
   audio_music_init();
#endif
#ifdef BUILD_FEATURE_AUDIO_SFX_TRACKER
   audio_sfx_tracker_init();
#endif

   // this must be called last
   interrupt_enable_periodic_isr_tasks();
}

void main(void)
{
// on the CPC the loader waits, with the loading screen still shown (#436)
#if defined( BUILD_FEATURE_LOADING_SCREEN_WAIT_ANY_KEY ) && ! defined( BUILD_FEATURE_PLATFORM_CPC464 ) && ! defined( BUILD_FEATURE_PLATFORM_CPC6128 )
   input_wait_key();
   input_wait_nokey();
#endif

   init_program();

   // run one-time initialization, if any
   run_game_function_user_init();
   while (1) {
      run_game_function_menu();
      run_game_function_intro();
      run_main_game_loop();
#if defined( BUILD_FEATURE_FLOW_RULE_ACTION_CPC_SET_INK ) && \
    ( defined( BUILD_FEATURE_PLATFORM_CPC464 ) || defined( BUILD_FEATURE_PLATFORM_CPC6128 ) )
      // the game's own inks and border again, whatever CPC_SET_INK did in
      // this game (#433): flow rules run only inside run_main_game_loop(),
      // so this one point covers the game end or game over screen, the
      // next menu and intro, and the next game
      gfx_jsp_cpc_start_inks();
#endif
      // game end wins: a last-life hit and a GAME_END in the same
      // game-loop pass set both flags (#262)
      if ( GET_GAME_FLAG( F_GAME_END ) ) {
         run_game_function_game_end();
      } else {
         run_game_function_game_over();
      }
   }
}
