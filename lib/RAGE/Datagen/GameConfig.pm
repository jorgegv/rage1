package RAGE::Datagen::GameConfig;

################################################################################
##
## RAGE1 - Retro Adventure Game Engine, release 1
## (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
##
## This code is published under a GNU GPL license version 3 or later.  See
## LICENSE file in the distribution for details.
##
################################################################################
##
## RAGE::Datagen::GameConfig — game-functions, game-areas, the game_data.h
## header/ending, the game-configuration emitter, misc data, conditional
## build-feature macros and the interrupt-configuration values, for datagen
## (Task 6, Stage 2 extraction).  Moved verbatim from tools/datagen.pl; the
## shared globals live in the RAGE::Datagen::Context object ($ctx), threaded in
## as the first positional arg of each sub and reached as $ctx->{game_config},
## $ctx->{all_screens}, $ctx->{all_sprites}, $ctx->{sprite_name_to_index},
## $ctx->{screen_name_to_index}, $ctx->{hero}, $ctx->{max_flow_var_id},
## $ctx->{conditional_build_features}, $ctx->{cfg}, $ctx->{build_dir},
## $ctx->{valid_game_functions} and the emit accumulators $ctx->{c_game_data_lines},
## $ctx->{h_game_data_lines} and $ctx->{h_build_features_lines}.
## get_gfx_backend, add_build_feature and is_build_feature_enabled are imported
## from RAGE::Datagen::BuildFeatures.  Behaviour (and emitted bytes) is
## unchanged.
##
## Exported: generate_game_functions, generate_game_areas, generate_h_header,
## generate_h_ending, generate_game_config, generate_misc_data,
## generate_conditional_build_features, generate_configuration_values,
## cpc_sound_effects, cpc_sound_effect (#358).
## generate_single_game_area is module-private (only called by
## generate_game_areas).
##
################################################################################

use strict;
use warnings;
use utf8;

use RAGE::Datagen::BuildFeatures qw( cpc_mono_pens get_gfx_backend add_build_feature is_build_feature_enabled );
use RAGE::Datagen::CpcColours qw( cpc_pens cpc_colours );

use Exporter 'import';
our @EXPORT_OK = qw(
    generate_game_functions generate_game_areas generate_h_header
    generate_h_ending generate_game_config generate_misc_data
    generate_conditional_build_features generate_configuration_values
    cpc_sound_effects cpc_sound_effect
);

# #358: the built-in AY effects of the SOUND events on the CPC, the values
# CPC_SOUND_MAP takes; the engine defines them as audio_cpc_sfx_<name in lowercase>
# (engine/src/audio_cpc_ay_sfx.c)
my @cpc_sound_effects = qw( SHOT HIT BOOM JUMP ITEM BEEP NOPE ALARM );
sub cpc_sound_effects { return @cpc_sound_effects; }

# without a CPC_SOUND_MAP entry, the effect of a SOUND event is chosen by the kind
# of z88dk beeper effect (BEEPFX_*) the event names on ZX; any other value
# gets BEEP
my @cpc_sound_defaults = (
    [ qr/\ABEEPFX_(SHOT_\d+|ROBOBLIP)\z/				=> 'SHOT' ],
    [ qr/\ABEEPFX_(HIT_\d+|CLANG|DROP_\d+)\z/			=> 'HIT' ],
    [ qr/\ABEEPFX_(BOOM_\d+|JET_BURST|POWER_OFF|WATER_TAP)\z/	=> 'BOOM' ],
    [ qr/\ABEEPFX_(JUMP_\d+|GULP|EAT)\z/				=> 'JUMP' ],
    [ qr/\ABEEPFX_(ITEM_\d+|PICK|GRAB_\d+|SCORE|YEAH|UH_HUH)\z/	=> 'ITEM' ],
    [ qr/\ABEEPFX_(NOPE|AWW)\z/					=> 'NOPE' ],
    [ qr/\ABEEPFX_ALARM_\d+\z/					=> 'ALARM' ],
);

# cpc_sound_effect( $ctx, $event ): the CPC AY effect of SOUND event $event
# (lowercase, as stored by the parser): its CPC_SOUND_MAP entry, or the default
sub cpc_sound_effect {
    my ( $ctx, $event ) = @_;
    my $mapped = $ctx->{game_config}->{'sound_map'}{ $event };
    return $mapped if defined( $mapped );
    my $value = $ctx->{game_config}->{'sounds'}{ $event } // '';
    foreach my $d ( @cpc_sound_defaults ) {
        return $d->[1] if $value =~ $d->[0];
    }
    return 'BEEP';
}

sub generate_game_functions {
    my $ctx = shift;
    push @{ $ctx->{h_game_data_lines} }, "// game config\n";

    # generate extern declarations, only for functions in 'home' codeset
    push @{ $ctx->{h_game_data_lines} }, join( "\n",
        map {
            sprintf( "void %s( void );", $ctx->{game_config}->{'game_functions'}{ $_ }{'name'} )
        } grep {
            ( $ctx->{game_config}->{'zx_target'} eq '48' ) or
            ( $ctx->{game_config}->{'game_functions'}{ $_ }{'codeset'} eq 'home' )
        } grep {
            $_ ne 'custom'
        } sort keys %{ $ctx->{game_config}->{'game_functions'} } );
    push @{ $ctx->{h_game_data_lines} }, "\n\n";

    # the same for the TYPE=CUSTOM ones, for their CALL_CODESET_FUNCTION_*()
    # macros, but not for a function that a rule or a crumb also calls: that one
    # has an argument, and its own declaration (#538)
    my %with_argument = map { $_ => 1 } (
        ( map { $_->{'function'} } @{ $ctx->{check_custom_functions} }, @{ $ctx->{action_custom_functions} } ),
        ( map { $_->{'name'} } grep { $_->{'type'} eq 'crumb_action' } @{ $ctx->{all_codeset_functions} } ),
    );
    my @custom_functions = grep {
        ( ( $ctx->{game_config}->{'zx_target'} eq '48' ) or ( $_->{'codeset'} eq 'home' ) ) and
        not $with_argument{ $_->{'name'} }
    } @{ $ctx->{game_config}->{'game_functions'}{'custom'} // [] };
    if ( scalar( @custom_functions ) ) {
        push @{ $ctx->{h_game_data_lines} }, "// custom functions\n";
        push @{ $ctx->{h_game_data_lines} }, map { sprintf( "void %s( void );\n", $_->{'name'} ) } @custom_functions;
        push @{ $ctx->{h_game_data_lines} }, "\n";
    }

    # generate macro calls for all functions
    push @{ $ctx->{h_game_data_lines} }, join( "\n",
        map {
            sprintf( "#define run_game_function_%-30s %s",
                lc( $_ ) . '()',
                ( defined( $ctx->{game_config}->{'game_functions'}{ $_ } ) ?
                  $ctx->{game_config}->{'game_functions'}{ $_ }{'codeset_function_call_macro'} :
                  '' ),
            )
        } grep {
            $_ ne 'custom'
        } sort @{ $ctx->{valid_game_functions} }
    );

    push @{ $ctx->{h_game_data_lines} }, "\n\n";
}

sub generate_single_game_area {
    my $ctx = shift;
    my $area = shift;
    return if not defined ( $ctx->{game_config}->{ $area } );
    push @{ $ctx->{c_game_data_lines} }, "\n" . join( "\n", map {
        sprintf( "gfx_rect_t %s = { %s_TOP, %s_LEFT, %s_WIDTH, %s_HEIGHT };",
            $_, ( uc( $_ ) ) x 4 )
        } ( $area )
    ) . "\n";
    push @{ $ctx->{h_game_data_lines} }, "\n" . join( "\n", map {
            "// " .uc( $_ ). " definitions\n" .
            sprintf( "#define %s_TOP	%d\n", uc( $_ ), $ctx->{game_config}->{ $_ }{'top'} ) .
            sprintf( "#define %s_LEFT	%d\n", uc( $_ ), $ctx->{game_config}->{ $_ }{'left'} ) .
            sprintf( "#define %s_BOTTOM	%d\n", uc( $_ ), $ctx->{game_config}->{ $_ }{'bottom'} ) .
            sprintf( "#define %s_RIGHT	%d\n", uc( $_ ), $ctx->{game_config}->{ $_ }{'right'} ) .
            sprintf( "#define %s_WIDTH	( %s_RIGHT - %s_LEFT + 1 )\n", uc( $_ ), uc( $_ ), uc( $_ ) ) .
            sprintf( "#define %s_HEIGHT	( %s_BOTTOM - %s_TOP + 1 )\n", uc( $_ ), uc( $_ ), uc( $_ ) ) .
            sprintf( "extern gfx_rect_t %s;\n", $_ )
        } ( $area )
    ) . "\n\n";
}

sub generate_game_areas {
    my $ctx = shift;

    # output mandatory game areas
    push @{ $ctx->{c_game_data_lines} }, "// screen areas\n";
    foreach my $area ( qw( game_area lives_area debug_area ) ) {
        generate_single_game_area( $ctx, $area );
    }

    # output optional game areas
    if ( is_build_feature_enabled( $ctx, 'INVENTORY' ) ) {
        generate_single_game_area( $ctx, 'inventory_area' );
    }
    if ( is_build_feature_enabled( $ctx, 'SCREEN_TITLES' ) ) {
        generate_single_game_area( $ctx, 'title_area' );
    }

}

sub generate_h_header {
    my $ctx = shift;
    push @{ $ctx->{h_game_data_lines} }, <<GAME_DATA_H_1
#ifndef _GAME_DATA_H
#define _GAME_DATA_H

#include <stdint.h>

#include "rage1/gfx.h"
#include "rage1/dataset.h"

extern struct dataset_assets_s all_assets_dataset_home;

GAME_DATA_H_1
;
}

sub generate_h_ending {
    my $ctx = shift;
    # at the end: it includes game_state.h, which needs the definitions above
    if ( is_build_feature_enabled( $ctx, 'CODESETS' ) ) {
        push @{ $ctx->{h_game_data_lines} }, "// codeset_call_function(), for the CALL_CODESET_FUNCTION_*() macros\n";
        push @{ $ctx->{h_game_data_lines} }, "#include \"rage1/codeset.h\"\n\n";
    }
    push @{ $ctx->{h_game_data_lines} }, <<GAME_DATA_H_4
#endif // _GAME_DATA_H
GAME_DATA_H_4
;
}

sub generate_game_config {
    # Emit the BUILD_FEATURE_GFX_BACKEND_<X> macro (defaults to SP1 if not
    # set in game config; JSP on a CPC platform, #403, get_gfx_backend). The legacy BUILD_FEATURE_SPRITE_ENGINE_<X>
    # macro is also emitted as a silent, indefinite alias — old engine
    # code and external games can keep using either spelling forever
    # (per doc/obsolete/multiplatform-plan/gfx.md §5.6 / README §5.6). No removal
    # is scheduled.
    my $ctx = shift;
    my $engine_upper = uc( get_gfx_backend( $ctx ) );
    add_build_feature( $ctx, 'GFX_BACKEND_'   . $engine_upper );
    add_build_feature( $ctx, 'SPRITE_ENGINE_' . $engine_upper );

    push @{ $ctx->{h_game_data_lines} }, "\n// game configuration data\n";
    push @{ $ctx->{h_game_data_lines} }, sprintf( "#define MAP_NUM_SCREENS\t%d\n", scalar( @{ $ctx->{all_screens} } ) );
    push @{ $ctx->{h_game_data_lines} }, sprintf( "#define MAP_INITIAL_SCREEN\t%d\n", $ctx->{screen_name_to_index}{ $ctx->{game_config}->{'screen'}{'initial'} } );
    push @{ $ctx->{h_game_data_lines} }, sprintf( "#define DEFAULT_BG_ATTR ( %s )\n", $ctx->{game_config}->{'default_bg_attr'} );

    push @{ $ctx->{h_game_data_lines} }, "\n// sound effect constants\n";
    my $platform = $ctx->{game_config}->{'platform'} // '';
    if ( $platform eq 'cpc464' ) {
        # #358: on the CPC a SOUND event is a built-in AY effect
        # (engine/src/audio_cpc_ay_sfx.c), chosen by cpc_sound_effect
        my %effect = map { $_ => lc( cpc_sound_effect( $ctx, $_ ) ) } keys %{$ctx->{game_config}->{'sounds'}};
        foreach my $fx ( sort { $a cmp $b } keys %{ { map { $_ => 1 } values %effect } } ) {
            push @{ $ctx->{h_game_data_lines} }, sprintf( "extern const uint8_t audio_cpc_sfx_%s[];\n", $fx );
        }
        foreach my $event ( sort keys %effect ) {
            push @{ $ctx->{h_game_data_lines} }, sprintf( "#define SOUND_%s ( (const void *) audio_cpc_sfx_%s )\n", uc( $event ), $effect{ $event } );
        }
        add_build_feature( $ctx, 'AUDIO_SFX_BACKEND_CPC_SOUND' ) if scalar( keys %effect );
    } elsif ( $platform =~ /^cpc/ ) {
        # #429: on cpc6128 the effects are in bank 4 with their code, which
        # home code reaches through the banked-function trampolines: there
        # SOUND_<EVENT> is the index of its effect in @cpc_sound_effects,
        # the order of the engine's table (audio_cpc_sfx_table)
        my %index = map { $cpc_sound_effects[ $_ ] => $_ } 0 .. $#cpc_sound_effects;
        foreach my $event ( sort keys %{$ctx->{game_config}->{'sounds'}} ) {
            my $fx = cpc_sound_effect( $ctx, $event );
            push @{ $ctx->{h_game_data_lines} }, sprintf( "#define SOUND_%s ( (void *) %d )\t// %s\n", uc( $event ), $index{ uc( $fx ) }, uc( $fx ) );
        }
        add_build_feature( $ctx, 'AUDIO_SFX_BACKEND_CPC_SOUND' ) if scalar( keys %{$ctx->{game_config}->{'sounds'}} );
    } else {
        foreach my $effect ( sort keys %{$ctx->{game_config}->{'sounds'}} ) {
            push @{ $ctx->{h_game_data_lines} }, sprintf( "#define SOUND_%s %s\n", uc( $effect ), $ctx->{game_config}->{'sounds'}{ $effect } );
        }
    }

    # check maximum sprite usage
    my $max_sprites = 0;
    my $max_sprites_screen;
    my $max_spritechars = 0;

    # start with the screens
    foreach my $screen ( @{ $ctx->{all_screens} } ) {
        my $screen_sprites = 0;
        my $screen_spritechars = 0;
        foreach my $sprite ( map { $ctx->{all_sprites}[ $ctx->{sprite_name_to_index}{ $_->{'sprite'} } ] } @{ $screen->{'enemies'} } ) {
            $screen_sprites++;
            # remember: SP1 sprites have 1 extra row and col
            $screen_spritechars += ( $sprite->{'rows'} + 1 ) * ( $sprite->{'cols'} + 1 )
        }
        if ( $screen_sprites > $max_sprites ) {
            $max_sprites = $screen_sprites;
            $max_sprites_screen = $screen->{'name'};
        }
        if ( $screen_spritechars > $max_spritechars ) {
            $max_spritechars = $screen_spritechars;
        }
    }

    # add the hero sprite - just 1
    $max_sprites++;
    my $hs = $ctx->{all_sprites}[ $ctx->{sprite_name_to_index}{ $ctx->{hero}->{'sprite'} } ];
    $max_spritechars += ( $hs->{'rows'} + 1 ) * ( $hs->{'cols'} + 1 );

    # add the bullet sprites - the N bullets
    if ( defined( $ctx->{hero}->{'bullet'} ) ) {
        $max_sprites += $ctx->{hero}->{'bullet'}{'max_bullets'};
        my $bs = $ctx->{all_sprites}[ $ctx->{sprite_name_to_index}{ $ctx->{hero}->{'bullet'}{'sprite'} } ];
        $max_spritechars += $ctx->{hero}->{'bullet'}{'max_bullets'} * ( $bs->{'rows'} + 1 ) * ( $bs->{'cols'} + 1 );
    }

    # JSP pool-sizing constants (only emitted when gfx backend is JSP)
    if ( get_gfx_backend( $ctx ) eq 'jsp' ) {
        # JSP composites at most JSP_SPRITE_REGISTRY_SIZE sprites, and
        # Makefile.common sets it to GFX_JSP_MAX_SPRITES (#313); the registry
        # count is 8-bit, so jsp.h accepts 1..255 (D-133)
        my $jsp_max = 255;
        if ( $max_sprites > $jsp_max ) {
            my $enemies = $max_sprites - 1 - ( defined( $ctx->{hero}->{'bullet'} ) ? $ctx->{hero}->{'bullet'}{'max_bullets'} : 0 );
            die sprintf( "SPRITE_ENGINE JSP: the game needs %d sprites (GFX_JSP_MAX_SPRITES: %d enemies on screen '%s', 1 hero, %d bullets) but JSP draws at most %d (JSP_SPRITE_REGISTRY_SIZE)\n",
                $max_sprites, $enemies, $max_sprites_screen // '-', $max_sprites - 1 - $enemies, $jsp_max );
        }

        my $max_sprite_rows = ( sort { $b <=> $a } map { $_->{'rows'} } @{ $ctx->{all_sprites} } )[0];
        my $max_sprite_cols = ( sort { $b <=> $a } map { $_->{'cols'} } @{ $ctx->{all_sprites} } )[0];
        push @{ $ctx->{h_game_data_lines} }, <<EOF_JSP_POOL
// JSP sprite pool sizing constants
#define GFX_JSP_MAX_SPRITES		$max_sprites
#define GFX_JSP_MAX_SPRITE_ROWS		$max_sprite_rows
#define GFX_JSP_MAX_SPRITE_COLS		$max_sprite_cols

EOF_JSP_POOL
;
    }

    # 20 bytes for a safety margin, plus 6 bytes per allocation, plus 20
    # bytes per sprite, plus 24 bytes per sprite char.  Only SP1 takes its
    # sprites from the heap: with JSP there is none (engine/src/memory.c)
    my $max_heap_usage = get_gfx_backend( $ctx ) eq 'jsp' ? 0 :
        20 + $max_sprites * (20 + 6) + $max_spritechars * (24 + 6);

    # max dataset size: memory from $5B00 up to the IV table minus the heap,
    # which ends just below the IV table (engine/src/memory.c)
    # 128K interrupt config is the same for both sprite engines
    my $int_key = 'interrupts_128';
    my $max_dataset_size = (
        ( $ctx->{cfg}->{ $int_key }{'iv_table_addr'} =~ /^0x/ ?
            hex( $ctx->{cfg}->{ $int_key }{'iv_table_addr'} ) :
            $ctx->{cfg}->{ $int_key }{'iv_table_addr'} )
         - 0x5B00 ) - $max_heap_usage;

    push @{ $ctx->{h_game_data_lines} }, <<EOF_BLDCFG1

// maximum sprite and heap usage
#define BUILD_MAX_NUM_SPRITES_PER_SCREEN	$max_sprites
#define BUILD_MAX_NUM_SPRITECHARS_PER_SCREEN	$max_spritechars

// 20 bytes for a safety margin, plus 6 bytes per allocation, plus 20
// bytes per sprite, plus 24 bytes per sprite char
#define BUILD_MAX_HEAP_SPRITE_USAGE		$max_heap_usage

// max dataset size when uncompressed to \$5B00
#define	BUILD_MAX_DATASET_SIZE			$max_dataset_size

EOF_BLDCFG1
;


    # add CUSTOM_CHARSET definitions of present
    if ( defined( $ctx->{game_config}->{'custom_charset'} ) ) {
        my ( $char_min, $char_max ) = ( 32, 127 );	# defaults: all ZX ASCII range
        if ( $ctx->{game_config}->{'custom_charset'}{'range'} ) {
            $ctx->{game_config}->{'custom_charset'}{'range'} =~ m/^(\d+)\-(\d+)$/;
            ( $char_min, $char_max ) = ( $1, $2 );
        }
        push @{ $ctx->{h_game_data_lines} }, "\n// custom charset minimum and maximum characters\n";
        push @{ $ctx->{h_game_data_lines} }, sprintf( "#define CUSTOM_CHARSET_MIN_CHAR %d\n", $char_min );
        push @{ $ctx->{h_game_data_lines} }, sprintf( "#define CUSTOM_CHARSET_MAX_CHAR %d\n", $char_max );

        # ...and CUSTOM_CHARSET data to game_data.c
        open( CHAR_DATA, "$ctx->{build_dir}/$ctx->{game_config}->{'custom_charset'}{'file'}" ) or
            die "CUSTOM_CHARSET: could not open $ctx->{game_config}->{'custom_charset'}{'file'} for reading\n";
        binmode CHAR_DATA;
        my $data;
        my $data_offset = ( $char_min - 32 ) * 8;
        my $data_size = ( $char_max - $char_min + 1 ) * 8;
        # the file starts at char 32: skip to char_min, then read the range
        if ( not seek( CHAR_DATA, $data_offset, 0 ) or
                read( CHAR_DATA, $data, $data_size ) != $data_size ) {
            die "CUSTOM_CHARSET: error reading $data_size bytes from $ctx->{game_config}->{'custom_charset'}{'file'}, offset $data_offset\n";
        }
        close CHAR_DATA;
        my @bytes = unpack( 'C*', $data );
        my $glyph_bytes = 8;
        # CPC_MODE 1 (#353): 16-byte mode 1 glyphs, in the text pens; 32-byte
        # mode 0 glyphs in CPC_MODE 0 (#431)
        if ( cpc_pens( $ctx ) ) {
            my $c = cpc_colours( $ctx );
            @bytes = map { $c->glyph_bytes( @bytes[ $_ * 8 .. $_ * 8 + 7 ] ) } 0 .. ( $char_max - $char_min );
            $glyph_bytes = ( cpc_pens( $ctx ) == 16 ) ? 32 : 16;
        }
        push @{ $ctx->{c_game_data_lines} }, "\n// custom charset binary data\n";
        push @{ $ctx->{c_game_data_lines} }, sprintf( "// first char: %d ('%c'), last char: %d ('%c')\n", $char_min, $char_min, $char_max, $char_max );
        push @{ $ctx->{c_game_data_lines} }, "uint8_t custom_charset[ ( CUSTOM_CHARSET_MAX_CHAR - CUSTOM_CHARSET_MIN_CHAR + 1 ) * $glyph_bytes ] = {\n";
        push @{ $ctx->{c_game_data_lines} }, "\t" . join( ", ", map { sprintf "0x%02x", $_ } @bytes ) . "\n";
        push @{ $ctx->{c_game_data_lines} }, "};\n\n";
    }

    # add gamearea default attribute if monochrome mode is used
    if ( defined( $ctx->{game_config}->{'color'}{'gamearea_attr'} ) ) {
        push @{ $ctx->{h_game_data_lines} }, "\n// gamearea default attr for monochrome mode\n";
        push @{ $ctx->{h_game_data_lines} }, sprintf( "#define GAMEAREA_COLOR_MONO_ATTR (%s)\n\n", $ctx->{game_config}->{'color'}{'gamearea_attr'} );
    }

    # add custom_state_data config
    if ( defined( $ctx->{game_config}->{'custom_state_data'} ) ) {
        push @{ $ctx->{h_game_data_lines} }, "\n// custom state data size\n";
        push @{ $ctx->{h_game_data_lines} }, sprintf( "#define CUSTOM_STATE_DATA_SIZE %d\n\n", $ctx->{game_config}->{'custom_state_data'}{'size'} );
    }

}

# generate data that does not logically fit elsewhere
sub generate_misc_data {
    my $ctx = shift;

    # number of enemies alive at game reset: the active ones (ACTIVE=0
    # enemies count when they are enabled)
    my $count = 0;
    foreach my $screen ( @{ $ctx->{all_screens} } ) {
        $count += scalar( grep { ! defined( $_->{'active'} ) || $_->{'active'} } @{ $screen->{'enemies'} } );
    }
    push @{ $ctx->{h_game_data_lines} }, "\n// Number of enemies alive at game start (the active ones)\n";
    push @{ $ctx->{h_game_data_lines} }, sprintf( "#define\tGAME_NUM_TOTAL_ENEMIES\t%d\n\n", $count );

    # number of flow vars
    if ( defined( $ctx->{max_flow_var_id} ) ) {
        push @{ $ctx->{h_game_data_lines} }, "\n// Total number of flow vars in the game\n";
        push @{ $ctx->{h_game_data_lines} }, sprintf( "#define\tGAME_NUM_FLOW_VARS\t%d\n\n", ( $ctx->{max_flow_var_id} + 1 ) );
    }
}

sub generate_conditional_build_features {
    my $ctx = shift;

    # output build features for conditional compiles
    push @{ $ctx->{h_build_features_lines} }, <<EOF_FEATURES1

////////////////////////////////////////////////////////////////
// BUILD FEATURE MACROS FOR CONDITIONAL COMPILES
////////////////////////////////////////////////////////////////

#ifndef _FEATURES_H
#define _FEATURES_H

EOF_FEATURES1
;

    # CPC_MODE 1_MONO with a CPC_PALETTE: sprites in pens 1 to 3
    my $mono_pens = cpc_mono_pens( $ctx );
    add_build_feature( $ctx, 'CPC_MONO_SPRITE_PENS' ) if $mono_pens;

    foreach my $f ( sort keys %{ $ctx->{conditional_build_features} } ) {
        push @{ $ctx->{h_build_features_lines} }, sprintf( "#define BUILD_FEATURE_%s\n", uc($f) );
    }

    # CPC_SCREEN_POSITION (#347): on a CPC platform, the CPC screen cell of
    # the game's row 0, column 0 (0, 0 when not given), here because
    # gfx_jsp.h tests it before game_data.h is read
    if ( ( $ctx->{game_config}->{'platform'} // '' ) =~ /^cpc/ ) {
        my $pos = $ctx->{game_config}->{'cpc_screen_position'} // {};
        push @{ $ctx->{h_build_features_lines} },
            sprintf( "\n#define CPC_SCREEN_POSITION_TOP\t%d\n#define CPC_SCREEN_POSITION_LEFT\t%d\n",
                $pos->{'top'} // 0, $pos->{'left'} // 0 );
    }

    # CPC_MODE 1 (#352, #353): the palette, gate array inks of pens 0..3,
    # set by gfx_init; and the pens of text, for the glyphs it expands.
    # CPC_MODE 0 (#431): the same for pens 0..15
    if ( cpc_pens( $ctx ) ) {
        my $c = cpc_colours( $ctx );
        my ( $ip, $pp ) = $c->text_pens();
        push @{ $ctx->{h_build_features_lines} },
            sprintf( "\n// CPC_MODE %d palette: firmware colours %s\n#define CPC_PALETTE_INKS\t%s\n#define CPC_TEXT_INK_PEN\t%d\n#define CPC_TEXT_PAPER_PEN\t%d\n",
                ( cpc_pens( $ctx ) == 16 ) ? 0 : 1,
                join( ',', $c->palette() ), join( ',', map { sprintf( '0x%02x', $_ ) } $c->palette_hw_inks() ), $ip, $pp );
    }

    # the gate array inks of pens 0..3, and the pen of each ZX colour
    if ( $mono_pens ) {
        my $c = cpc_colours( $ctx );
        push @{ $ctx->{h_build_features_lines} },
            sprintf( "\n// CPC_MODE 1_MONO palette: firmware colours %s\n#define CPC_PALETTE_INKS\t%s\n#define CPC_MONO_SPRITE_PENS\t%s\n",
                join( ',', $c->palette() ), join( ',', map { sprintf( '0x%02x', $_ ) } $c->palette_hw_inks() ),
                join( ',', $c->mono_sprite_pens() ) );
    }

    push @{ $ctx->{h_build_features_lines} }, <<EOF_FEATURES2

////////////////////////////////////////////////////////////////
// END OF BUILD FEATURE MACROS
////////////////////////////////////////////////////////////////

#endif // _FEATURES_H

EOF_FEATURES2
;

}

sub generate_configuration_values {
    my $ctx = shift;

    # interrupt configuration values (same for both sprite engines)
    my $int_key = 'interrupts_128';
    push @{ $ctx->{h_game_data_lines} }, "// Interrupt configuration\n";
    foreach my $k ( qw( iv_table_addr isr_vector_byte base_code_address ) ) {
        my $value = $ctx->{cfg}->{ $int_key }{ $k };
        if ( $value =~ /^0x/ ) {
            $value = hex( $value );
        }
        push @{ $ctx->{h_game_data_lines} }, sprintf( "#define RAGE1_CONFIG_INT128_%-29s 0x%x\n", uc($k), $value );
        if ( $k eq 'isr_vector_byte' ) {
            push @{ $ctx->{h_game_data_lines} }, sprintf( "#define RAGE1_CONFIG_INT128_ISR_ADDRESS                   0x%02x%02x\n",
                $value, $value
            );
        }
    }
    push @{ $ctx->{h_game_data_lines} }, "\n";

    # the block of BTile cells shared by the datasets, if any (#516): for the
    # Makefiles and tools/mem-summary-*.sh
    if ( $ctx->{shared_btile_cells_size} ) {
        push @{ $ctx->{h_game_data_lines} }, "// BTile cells shared by the datasets (doc/design/SHARED-BTILE-CELLS.md)\n",
            sprintf( "#define BUILD_SHARED_BTILE_CELLS_BASE     0x%04X\n", $ctx->{shared_btile_cells_base} ),
            sprintf( "#define BUILD_SHARED_BTILE_CELLS_MAXSIZE  %d\n", $ctx->{shared_btile_cells_size} ),
            ( is_build_feature_enabled( $ctx, 'PLATFORM_CPC_BANKED' ) ?
                sprintf( "#define BUILD_DATASET_BASE_ADDRESS        0x%04X\n", $ctx->{dataset_base_address} ) : () ),
            "\n";
    }
}

1;
