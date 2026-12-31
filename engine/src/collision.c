////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
// 
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
// 
////////////////////////////////////////////////////////////////////////////////

#include "rage1/collision.h"
#include "rage1/sprite.h"
#include "rage1/game_state.h"
#include "rage1/debug.h"
#include "rage1/bullet.h"
#include "rage1/screen.h"
#include "rage1/enemy.h"
#include "rage1/dataset.h"
#include "rage1/hero.h"

#include "game_data.h"

#define COLLISION_TOLERANCE	2

// both tolerances are added on one side, none subtracted: the positions are
// unsigned, and xmax or ymax less a tolerance would wrap in a box at the
// screen's edge or in an enemy without a position yet (#519)
uint8_t collision_check( struct position_data_s *a,struct position_data_s *b ) {
    if ( b->x.part.integer + 2 * COLLISION_TOLERANCE > a->xmax ) return 0;
    if ( a->x.part.integer + 2 * COLLISION_TOLERANCE > b->xmax ) return 0;
    if ( b->y.part.integer + 2 * COLLISION_TOLERANCE > a->ymax ) return 0;
    if ( a->y.part.integer + 2 * COLLISION_TOLERANCE > b->ymax ) return 0;
    return 1;
}

// the same check for the hero's box, made for every hot zone and enemy of the
// screen in every game loop: its position is read in place, without arguments
// in the stack. The tolerances are added here, not subtracted there: the
// hero is wider and higher than 4 pixels, so his side gives no underflow
#define HERO_BOX	( game_state.hero.position )
uint8_t collision_check_hero( struct position_data_s *b ) __z88dk_fastcall {
    if ( b->x.part.integer    > HERO_BOX.xmax - 2 * COLLISION_TOLERANCE ) return 0;
    if ( b->xmax              < HERO_BOX.x.part.integer + 2 * COLLISION_TOLERANCE ) return 0;
    if ( b->y.part.integer    > HERO_BOX.ymax - 2 * COLLISION_TOLERANCE ) return 0;
    if ( b->ymax              < HERO_BOX.y.part.integer + 2 * COLLISION_TOLERANCE ) return 0;
    return 1;
}

void collision_check_hero_with_sprites(void) {
    static struct enemy_info_s *s;
    uint8_t i;

#ifdef BUILD_FEATURE_HERO_ADVANCED_DAMAGE_MODE
    // return immediately if the hero is currently immune
    if ( IS_HERO_IMMUNE( game_state.hero ) )
        return;
#endif

    // walked with a pointer, last to first
    i = game_state.current_screen_ptr->enemy_data.num_enemies;
    s = &game_state.current_screen_ptr->enemy_data.enemies[ i ];
    while ( i-- ) {
        s--;
        if ( IS_ENEMY_ACTIVE( game_state.current_screen_asset_state_table_ptr[ s->state_index ].asset_state ) &&
            collision_check_hero( &s->position ) ) {
                hero_handle_hit();
                return;
        }
    }
}

#ifdef BUILD_FEATURE_HERO_HAS_WEAPON

void collision_check_bullets_with_sprites( void ) {
    struct enemy_info_s *s;
    uint8_t si,bi;

    bi = BULLET_MAX_BULLETS;
    while ( bi-- ) {
        if ( IS_BULLET_ACTIVE( game_state.bullet.bullets[ bi ] ) ) {
            si = game_state.current_screen_ptr->enemy_data.num_enemies;
            while ( si-- ) {
                s = &game_state.current_screen_ptr->enemy_data.enemies[ si ];
                if ( IS_ENEMY_ACTIVE( game_state.current_screen_asset_state_table_ptr[ s->state_index ].asset_state ) ) {
                    if ( collision_check( &game_state.bullet.bullets[ bi ].position, &s->position ) ) {
                        // set bullet inactive and move away
                        RESET_BULLET_FLAG( game_state.bullet.bullets[ bi ], F_BULLET_ACTIVE );
                        game_state.bullet.active_bullets--;
                        gfx_sprite_park( game_state.bullet.bullets[ bi ].sprite );
                        // set sprite inactive (killed: ENABLE_ENEMY does not revive it) and move away
                        game_state.current_screen_asset_state_table_ptr[ s->state_index ].asset_state = F_ENEMY_KILLED;
                        gfx_sprite_park( s->sprite );
                        // TO DO: increment score, etc.
                        if ( ! --game_state.enemies_alive )
                            SET_GAME_FLAG( F_GAME_ALL_ENEMIES_KILLED );
                        ++game_state.enemies_killed;
                        SET_GAME_EVENT( E_ENEMY_WAS_HIT );
                        // the bullet is spent: it cannot hit other enemies
                        break;
                    }
                }
            }
        }
    }
}

#endif // BUILD_FEATURE_HERO_HAS_WEAPON
