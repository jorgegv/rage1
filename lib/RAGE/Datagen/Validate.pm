package RAGE::Datagen::Validate;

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
## RAGE::Datagen::Validate — game-data consistency checks for datagen (Task 6,
## Stage 2 extraction).  Moved verbatim from tools/datagen.pl; the shared model
## globals live in the RAGE::Datagen::Context object ($ctx), threaded in as the
## first positional arg of each sub and reached as $ctx->{all_btiles},
## $ctx->{all_screens}, $ctx->{all_sprites}, $ctx->{all_items},
## $ctx->{game_config}; the helper subs from sibling modules
## (is_build_feature_enabled / add_build_feature from BuildFeatures) are
## imported here.  Behaviour (and any emitted
## bytes / warnings / fatal-error counts) is unchanged.
##
## NOTE: check_game_config_is_valid intentionally MUTATES $ctx->{game_config}
## (defaults zx_target / color mode / SUB addresses) and calls
## add_build_feature — those writes act on the same shared state datagen.pl uses
## afterwards.
##
################################################################################

use strict;
use warnings;
use utf8;

use RAGE::Datagen::BuildFeatures qw( is_build_feature_enabled add_build_feature cpc_mode cpc_mono_pens );
use RAGE::Datagen::GameConfig qw( cpc_sound_effects );
use RAGE::Datagen::Codesets qw( all_codesets_except_home );
use RAGE::Datagen::FlowRules qw( check_names check_rule_names );

use Exporter 'import';
our @EXPORT_OK = qw( check_game_config_is_valid run_consistency_checks );

# the BIN_TARGETs of each platform (#532); Makefile.common has the default ones
my %BIN_TARGETS = (
    zx48	=> [ qw( tap nex ) ],
    zx128	=> [ qw( tap p3dsk vtdsk nex ) ],
    cpc464	=> [ qw( cdt dsk ) ],
    cpc6128	=> [ qw( dsk cdt ) ],
);

sub check_screen_sprites_are_valid {
    my $ctx = shift;
    my $errors = 0;
    my %is_valid_sprite = map { $_->{'name'}, 1 } @{ $ctx->{all_sprites} };
    foreach my $screen ( @{ $ctx->{all_screens} } ) {
        foreach my $enemy ( @{ $screen->{'enemies'} } ) {
            if ( not $is_valid_sprite{ $enemy->{'sprite'} } ) {
                warn sprintf( "ENEMY: %s: Screen '%s': undefined sprite '%s' for enemy '%s'\n",
                    $enemy->{'where'},
                    $screen->{'name'},
                    $enemy->{'sprite'},
                    $enemy->{'name'},
                );
                $errors++;
            }
        }
    }
    return $errors;
}

sub check_screen_btiles_are_valid {
    my $ctx = shift;
    my $errors = 0;
    my %is_valid_btile = map { $_->{'name'}, 1 } @{ $ctx->{all_btiles} };
    foreach my $screen ( @{ $ctx->{all_screens} } ) {
        foreach my $btile ( @{ $screen->{'btiles'} } ) {
            if ( not $is_valid_btile{ $btile->{'btile'} } ) {
                warn sprintf( "%s: %s: Screen '%s': undefined btile '%s'\n", $btile->{'type'}, $btile->{'where'}, $screen->{'name'}, $btile->{'btile'} );
                $errors++;
                next;
            }
            my $sequences = $ctx->{all_btiles}[ $ctx->{btile_name_to_index}{ $btile->{'btile'} } ]{'sequence_name_to_index'} // {};
            if ( $btile->{'is_animated'} and not exists( $sequences->{ $btile->{'sequence'} } ) ) {
                warn sprintf( "%s: %s: Screen '%s': undefined SEQUENCE '%s': btile '%s' has %s\n", $btile->{'type'}, $btile->{'where'}, $screen->{'name'},
                    $btile->{'sequence'}, $btile->{'btile'}, join( ', ', sort keys %$sequences ) || 'none' );
                $errors++;
            }
        }
        # an animated btile record keeps its index in the screen's btile
        # list in a uint8_t (struct animated_btile_s.btile_pos_id, #501)
        foreach my $i ( 256 .. $#{ $screen->{'btiles'} } ) {
            my $btile = $screen->{'btiles'}[ $i ];
            next if not $btile->{'is_animated'};
            warn sprintf( "%s: %s: Screen '%s': animated btile '%s' is btile number %d of the screen, but an animated btile must be one of the first 256 (0..255): move its line before the others\n",
                $btile->{'type'}, $btile->{'where'}, $screen->{'name'}, $btile->{'name'}, $i );
            $errors++;
        }
        if ( defined( $screen->{'background'} ) and not $is_valid_btile{ $screen->{'background'}{'btile'} } ) {
            warn sprintf( "BACKGROUND: %s: Screen '%s': undefined BACKGROUND btile '%s'\n", $screen->{'background'}{'where'}, $screen->{'name'}, $screen->{'background'}{'btile'} );
            $errors++;
        }
    }
    return $errors;
}

# a screen's asset state table has a uint8_t num_states and is indexed by a
# uint8_t state_index, where 0xFF is ASSET_NO_STATE (rage1/game_state.h):
# at most 255 states, indexes 0..254.  Checked after all files are read,
# since a PATCH_SCREEN may add states (#504)
sub check_screen_asset_states_fit {
    my $ctx = shift;
    my $errors = 0;
    my $max_states = 255;
    foreach my $screen ( @{ $ctx->{all_screens} } ) {
        my $num_states = scalar( @{ $screen->{'asset_states'} } );
        if ( $num_states > $max_states ) {
            warn sprintf( "SCREEN: %s: Screen '%s': %d asset states, the maximum is %d: one for the screen, one for each ENEMY and CRUMB, and one for each OBSTACLE, DECORATION, HARMFUL and HOTZONE that has CAN_CHANGE_STATE=1 (the state index is 8-bit and 0xFF means no state)\n",
                $screen->{'where'}, $screen->{'name'}, $num_states, $max_states );
            $errors++;
        }
    }
    return $errors;
}

# the engine counts the screens, and the hotzones of a screen, in a uint8_t
# (game_state.c, rage1/map.h), and the crumb type in the low 4
# bits of the tile type (map.c, hero.c): the 17th would be the first (#536)
sub check_counts_fit {
    my $ctx = shift;
    my $errors = 0;
    foreach my $c ( [ 'SCREEN', $ctx->{all_screens}, 255, 'screens in the game' ],
                    [ 'CRUMB_TYPE', $ctx->{all_crumb_types}, 16, 'crumb types in the game' ],
                    ( map { [ 'HOTZONE', $_->{'hotzones'}, 255, "hotzones in screen '$_->{'name'}'" ] } @{ $ctx->{all_screens} } ) ) {
        my ( $what, $list, $max, $text ) = @$c;
        next if @$list <= $max;
        warn sprintf( "%s: %s: %d %s, the maximum is %d\n", $what, $list->[ $max ]{'where'}, scalar( @$list ), $text, $max );
        $errors++;
    }
    return $errors;
}

# what a game with screens can't do without (#536)
sub check_game_is_complete {
    my $ctx = shift;
    my $errors = 0;
    my $game = $ctx->{game_config};
    foreach my $c ( [ $game->{'screen'}, "GAME_CONFIG has no SCREEN INITIAL=<screen>: it gives the screen where the game starts" ],
                    [ $game->{'game_area'}, "GAME_CONFIG has no GAME_AREA: it gives the part of the screen where the game is drawn" ],
                    [ $game->{'default_bg_attr'}, "GAME_CONFIG has no DEFAULT_BG_ATTR: it gives the colours of the empty cells" ],
                    [ $ctx->{hero}, "the game has no hero: it needs a BEGIN_HERO ... END_HERO block" ] ) {
        next if defined( $c->[0] );
        warn "Game Config: $c->[1]\n";
        $errors++;
    }
    return $errors;
}

# the screen where the game is built for: ( its name, its rows, its columns ), in
# cells.  On ZX the 32x24 cells, rows 0..23 and columns 0..31; on a CPC platform
# the cells count from the CPC screen cell TOP, LEFT of CPC_SCREEN_POSITION (row
# 0, column 0 when not given), so the mode's 40x25, 80x25 or 20x25 cells from
# there: rows 0..24-TOP, columns 0..39-LEFT, 0..79-LEFT or 0..19
sub screen_size {
    my $ctx = shift;
    return ( 'ZX screen', 24, 32 ) if ( $ctx->{game_config}->{'platform'} // '' ) !~ /^cpc/;
    my $pos = $ctx->{game_config}->{'cpc_screen_position'} // {};
    my ( $top, $left ) = ( $pos->{'top'} // 0, $pos->{'left'} // 0 );
    return ( "CPC screen: with CPC_SCREEN_POSITION TOP=$top LEFT=$left", 25 - $top, cpc_columns( $ctx ) - $left );
}

# the columns of the CPC screen in the game's CPC_MODE
sub cpc_columns {
    my $ctx = shift;
    return { '2' => 80, '0' => 20, '0_IMASK' => 20 }->{ cpc_mode( $ctx ) } // 40;
}

# the positions of what is in the screens must be positions of the screen (#536).
# With nothing of it in the GAME_AREA there is only a warning: it is never seen,
# but an ITEM there can be given by a rule.  The hero can't leave the GAME_AREA,
# and a BACKGROUND is not cut, so it must be whole in it.  The box of an ENEMY and
# a HOTZONE can go past the end of the screen, up to what a pos_int_t can hold
sub check_positions_are_valid {
    my $ctx = shift;
    my $errors = 0;
    my ( undef, $rows, $cols ) = screen_size( $ctx );
    my ( $xmax, $ymax ) = ( 8 * $cols - 1, 8 * $rows - 1 );
    my $pos_max = ( $ctx->{game_config}{'platform'} // '' ) =~ /^cpc/ ? 65535 : 255;	# pos_int_t
    my %max = ( ROW => $rows - 1, COL => $cols - 1, STARTUP_XPOS => $xmax, DEST_HERO_X => $xmax, STARTUP_YPOS => $ymax, DEST_HERO_Y => $ymax );
    my $report = sub { warn "$_[0]\n"; $errors++; };
    my $check = sub {
        my ( $what, $element, @args ) = @_;
        foreach my $arg ( @args ) {
            my $value = $element->{ lc( $arg ) } // 0;
            $report->( "$what: $arg=$value is out of the screen, $arg must be 0..$max{ $arg }" ) if $value =~ /^\d+$/ and $value > $max{ $arg };
        }
    };

    # nothing of the pixels $first..$last of an axis is in the GAME_AREA (without
    # one, it is reported by check_game_is_complete)
    my $area = $ctx->{game_config}->{'game_area'};
    my $is_out = sub {
        my ( $axis, $first, $last ) = @_;
        return 0 if not defined( $area );
        my ( $min, $max ) = @{ $area }{ $axis eq 'X' ? qw( left right ) : qw( top bottom ) };
        return ( $first > 8 * $max + 7 or $last < 8 * $min );
    };
    my $check_area = sub {
        my ( $what, $left, $right, $top, $bottom ) = @_;
        return if not $is_out->( 'X', $left, $right ) and not $is_out->( 'Y', $top, $bottom );
        warn( "Warning: $what: nothing of it is in the GAME_AREA, rows $area->{'top'}..$area->{'bottom'} and columns $area->{'left'}..$area->{'right'}\n" );
    };
    # what has the size of a BTILE or of a sprite; one that is not defined is
    # reported by other checks
    my %btile = map { $_->{'name'}, $_ } @{ $ctx->{all_btiles} };
    my %sprite = map { $_->{'name'}, $_ } @{ $ctx->{all_sprites} };
    my %crumb_type = map { $_->{'name'}, $_ } @{ $ctx->{all_crumb_types} };
    my $check_btile = sub {
        my ( $kind, $element, $name ) = @_;
        my $what = "$kind: $element->{'where'}: '$element->{'name'}'";
        my $before = $errors;
        $check->( $what, $element, qw( ROW COL ) );
        my $btile = $btile{ $name // '' };
        return if $errors != $before or not defined( $btile );
        my ( $x, $y ) = ( 8 * $element->{'col'}, 8 * $element->{'row'} );
        $check_area->( $what, $x, $x + 8 * $btile->{'cols'} - 1, $y, $y + 8 * $btile->{'rows'} - 1 );
    };
    # a position of the hero.  A warp can give only one of the two coordinates,
    # and an expression can't be checked
    my $hero_sprite = $sprite{ ( $ctx->{hero} // {} )->{'sprite'} // '' };
    my $check_hero = sub {
        my ( $what, $position, $x_arg, $y_arg ) = @_;
        my $before = $errors;
        $check->( $what, $position, $x_arg, $y_arg );
        return if $errors != $before or not defined( $hero_sprite );
        foreach my $c ( [ 'X', $x_arg, 'cols', 'left', 'right', 'columns' ], [ 'Y', $y_arg, 'rows', 'top', 'bottom', 'rows' ] ) {
            my ( $axis, $arg, $size, $first, $last, $cells ) = @$c;
            my $value = $position->{ lc( $arg ) } // '';
            next if $value !~ /^\d+$/ or not $is_out->( $axis, $value, $value + 8 * $hero_sprite->{ $size } - 1 );
            $report->( "$what: $arg=$value puts the hero out of the GAME_AREA, $cells $area->{ $first }..$area->{ $last }" );
        }
    };

    foreach my $screen ( @{ $ctx->{all_screens} } ) {
        $check_btile->( $_->{'type'}, $_, $_->{'btile'} ) foreach @{ $screen->{'btiles'} };
        $check_btile->( 'ITEM', $_, $_->{'btile'} ) foreach map { $ctx->{all_items}[ $_ ] } @{ $screen->{'items'} };
        $check_btile->( 'CRUMB', $_, $crumb_type{ $_->{'type'} }{'btile'} ) foreach @{ $screen->{'crumbs'} // [] };
        $check_hero->( "HERO: $screen->{'hero'}{'where'}", $screen->{'hero'}, qw( STARTUP_XPOS STARTUP_YPOS ) );
        foreach my $enemy ( @{ $screen->{'enemies'} } ) {
            my $what = "ENEMY: $enemy->{'where'}: '$enemy->{'name'}'";
            my $before = $errors;
            foreach my $arg ( qw( XMIN XMAX INITX YMIN YMAX INITY ) ) {
                my $value = $enemy->{ lc( $arg ) };
                $report->( "$what: $arg=$value is too big, $arg must be 0..$pos_max" ) if $value > $pos_max;
            }
            foreach my $axis ( qw( X Y ) ) {
                my ( $min, $max ) = map { $enemy->{ lc( $axis ) . $_ } } qw( min max );
                $report->( "$what: ${axis}MIN=$min is greater than ${axis}MAX=$max" ) if $min > $max;
                my $last = $axis eq 'X' ? $xmax : $ymax;
                $report->( "$what: its box is out of the screen: ${axis}MIN=$min, and the last pixel is $axis=$last" ) if $min > $last and $min <= $pos_max;
            }
            my $sprite = $sprite{ $enemy->{'sprite'} };
            next if $errors != $before or not defined( $sprite );
            $check_area->( $what, $enemy->{'xmin'}, $enemy->{'xmax'} + 8 * $sprite->{'cols'} - 1, $enemy->{'ymin'}, $enemy->{'ymax'} + 8 * $sprite->{'rows'} - 1 );
        }
        foreach my $hz ( @{ $screen->{'hotzones'} } ) {
            my ( $left, $top ) = ( $hz->{'x'} // $hz->{'col'} * 8, $hz->{'y'} // $hz->{'row'} * 8 );
            my ( $right, $bottom ) = ( $left + ( $hz->{'pix_width'} // $hz->{'width'} * 8 ) - 1, $top + ( $hz->{'pix_height'} // $hz->{'height'} * 8 ) - 1 );
            my $what = "HOTZONE: $hz->{'where'}: '$hz->{'name'}'";
            if ( $left > $xmax or $top > $ymax ) {
                $report->( "$what is out of the screen: it starts at pixel X=$left Y=$top, and the last one is X=$xmax Y=$ymax" );
            } elsif ( $right > $pos_max or $bottom > $pos_max ) {
                $report->( "$what is too big: it ends at pixel X=$right Y=$bottom, and it can't go past $pos_max" );
            } else {
                $check_area->( $what, $left, $right, $top, $bottom );
            }
        }
        my $bg = $screen->{'background'};
        next if not defined( $bg ) or not defined( $area );
        my ( $bottom, $right ) = ( $bg->{'row'} + $bg->{'height'} - 1, $bg->{'col'} + $bg->{'width'} - 1 );
        $report->( "BACKGROUND: $bg->{'where'}: its rows $bg->{'row'}..$bottom and columns $bg->{'col'}..$right go out of the GAME_AREA, rows $area->{'top'}..$area->{'bottom'} and columns $area->{'left'}..$area->{'right'}" )
            if $bg->{'row'} < $area->{'top'} or $bottom > $area->{'bottom'} or $bg->{'col'} < $area->{'left'} or $right > $area->{'right'};
    }
    $check_hero->( $_->[2], { dest_hero_x => $_->[0], dest_hero_y => $_->[1] }, qw( DEST_HERO_X DEST_HERO_Y ) ) foreach @{ $ctx->{hero_positions} // [] };
    return $errors;
}

# on zx128 and cpc6128 (#536) the engine only reads screens from the banked dataset at 0x5B00
# (screen_dataset_map, map_enter_screen), so a screen in the 'home' dataset
# (no DATASET, the default) would be read from the wrong dataset (#278).
# Checked after all files are read, since a PATCH_SCREEN may set DATASET.
# Elsewhere DATASET is 'home' or a number: any other word (HOME) was mapped
# to dataset 0 with only a Perl warning (#475)
sub check_screen_datasets_are_valid {
    my $ctx = shift;
    my $errors = 0;
    if ( not is_build_feature_enabled( $ctx, 'ZX_TARGET_128' ) and not is_build_feature_enabled( $ctx, 'PLATFORM_CPC_BANKED' ) ) {
        foreach my $screen ( @{ $ctx->{all_screens} } ) {
            if ( $screen->{'dataset'} !~ /^(home|\d+)$/ ) {
                warn sprintf( "SCREEN: %s: screen '%s' has DATASET '%s': DATASET must be a number or 'home'\n",
                    $screen->{'where'}, $screen->{'name'}, $screen->{'dataset'} );
                $errors++;
            }
        }
        return $errors;
    }
    foreach my $screen ( @{ $ctx->{all_screens} } ) {
        if ( $screen->{'dataset'} !~ /^\d+$/ ) {
            warn sprintf( "SCREEN: %s: screen '%s' has no numeric DATASET ('%s'): on zx128 and cpc6128 every SCREEN needs DATASET <n>, the 'home' default only applies on zx48 and cpc464\n",
                $screen->{'where'}, $screen->{'name'}, $screen->{'dataset'} );
            $errors++;
        }
    }
    return $errors;
}

# items are btiles
sub check_screen_items_are_valid {
    my $ctx = shift;
    my $errors = 0;
    my %is_valid_btile = map { $_->{'name'}, 1 } @{ $ctx->{all_btiles} };
    foreach my $screen ( @{ $ctx->{all_screens} } ) {
        foreach my $item ( map { $ctx->{all_items}[ $_ ] } @{ $screen->{'items'} } ) {
            if ( not $is_valid_btile{ $item->{'btile'} } ) {
                warn sprintf( "ITEM: %s: Screen '%s': undefined btile '%s' for item '%s'\n",
                    $item->{'where'},
                    $screen->{'name'},
                    $item->{'btile'},
                    $item->{'name'},
                );
                $errors++;
            }
        }
    }
    # one bit per item in the inventory's uint16_t owned_items (rage1/inventory.h)
    my $max_items = 16;
    if ( scalar( @{ $ctx->{all_items} } ) > $max_items ) {
        warn sprintf( "ITEM: %s: %d items defined, the maximum is %d\n", $ctx->{all_items}[ $max_items ]{'where'}, scalar( @{ $ctx->{all_items} } ), $max_items );
        $errors++;
    }
    return $errors;
}

# the frames that STEADY_FRAMES and BULLET name must exist in their sprite (#536)
sub check_hero_frames {
    my ( $directive, $vars, $sprite, @args ) = @_;
    my $errors = 0;
    foreach my $arg ( grep { ( $vars->{ lc( $_ ) } // 0 ) >= $sprite->{'frames'} } @args ) {
        warn "$directive: $vars->{'where'}: $arg=$vars->{ lc( $arg ) }: sprite '$sprite->{'name'}' has only the frames 0.." . ( $sprite->{'frames'} - 1 ) . "\n";
        $errors++;
    }
    return $errors;
}

sub check_hero_is_valid {
    my $ctx = shift;
    my $errors = 0;
    my $hero = $ctx->{hero};
    return $errors if not defined( $hero );
    my %is_valid_btile = map { $_->{'name'}, 1 } @{ $ctx->{all_btiles} };
    if ( not defined( $ctx->{sprite_name_to_index}{ $hero->{'sprite'} } ) ) {
        warn "HERO: $hero->{'where'}: Hero '$hero->{name}': undefined SPRITE '$hero->{sprite}'\n";
        $errors++;
    } else {
        my $sprite = $ctx->{all_sprites}[ $ctx->{sprite_name_to_index}{ $hero->{'sprite'} } ];
        foreach my $seq ( qw( sequence_up sequence_down sequence_left sequence_right ) ) {
            if ( not defined( $sprite->{'sequence_name_to_index'}{ $hero->{ $seq } } ) ) {
                warn sprintf( "HERO: %s: Hero '%s': %s: undefined sequence '%s' for sprite '%s'\n",
                    $hero->{'where'}, $hero->{'name'}, uc( $seq ), $hero->{ $seq }, $hero->{'sprite'} );
                $errors++;
            }
        }
        $errors += check_hero_frames( 'STEADY_FRAMES', $hero->{'steady_frames'}, $sprite, qw( UP DOWN LEFT RIGHT ) );
    }
    if ( not $is_valid_btile{ $hero->{'lives'}{'btile'} } ) {
        warn "LIVES: $hero->{'lives'}{'where'}: Hero '$hero->{name}': LIVES: undefined BTILE '$hero->{lives}{btile}'\n";
        $errors++;
    }
    if ( defined( $hero->{'bullet'} ) ) {
        my $index = $ctx->{sprite_name_to_index}{ $hero->{'bullet'}{'sprite'} };
        if ( not defined( $index ) ) {
            warn "BULLET: $hero->{'bullet'}{'where'}: Hero '$hero->{name}': BULLET: undefined SPRITE '$hero->{bullet}{sprite}'\n";
            $errors++;
        } else {
            $errors += check_hero_frames( 'BULLET', $hero->{'bullet'}, $ctx->{all_sprites}[ $index ],
                qw( SPRITE_FRAME_UP SPRITE_FRAME_DOWN SPRITE_FRAME_LEFT SPRITE_FRAME_RIGHT ) );
        }
        if ( defined( $hero->{'bullet'}{'weapon_item'} ) and not defined( $ctx->{item_name_to_index}{ $hero->{'bullet'}{'weapon_item'} } ) ) {
            warn "BULLET: $hero->{'bullet'}{'where'}: Hero '$hero->{name}': BULLET: undefined WEAPON_ITEM '$hero->{bullet}{weapon_item}'\n";
            $errors++;
        }
    }
    return $errors;
}

sub check_game_config_is_valid {
    my $ctx = shift;
    my $errors = 0;
    # T2-6: CPC platforms have no ZX_TARGET concept; skip the check.
    my $is_cpc = ( defined( $ctx->{game_config}->{'platform'} ) and
                   $ctx->{game_config}->{'platform'} =~ /^cpc/ );
    if ( $is_cpc ) {
        # For CPC, set a synthetic zx_target so the rest of datagen.pl's
        # ZX-centric code (dataset layout, codeset/banking paths, 48K
        # fallback paths) degrades to the MATCHING ZX path:
        #   - banked CPC (cpc6128 / cpc-banked) -> '128': real banked
        #     datasets/codesets, exactly like ZX 128 (the dataset-layout and
        #     codeset code keys on zx_target eq '48' ? home : banked).
        #   - flat CPC (cpc464 / cpc-flat, no banking) -> '48': everything
        #     in the home dataset (the conservative no-banking fallback).
        # B7 step 9.3: before this, ALL CPC forced '48', which collapsed every
        # cpc-banked screen into the home dataset (no bank ever generated).
        my $is_banked_cpc = is_build_feature_enabled( $ctx, 'PLATFORM_CPC_BANKED' );
        $ctx->{game_config}->{'zx_target'} = ( $is_banked_cpc ? '128' : '48' )
            unless defined( $ctx->{game_config}->{'zx_target'} );
        # #391: the CPC sprite engine is JSP, the default on a CPC platform
        # (#403, BuildFeatures.pm); a game that gives another would build
        # with it and fail later
        my $gfx = $ctx->{game_config}->{'gfx_backend'};
        if ( defined( $gfx ) and $gfx ne 'jsp' ) {
            warn sprintf( "Game Config: PLATFORM %s: the CPC sprite engine is JSP, not %s: remove the %s setting (JSP is the default on a CPC platform), or add 'GFX_BACKEND JSP' to the PATCH_GAME_CONFIG of the game's %s overlay\n",
                $ctx->{game_config}->{'platform'}, uc( $gfx ), uc( $gfx ), $ctx->{game_config}->{'platform'} );
            $errors++;
        }
        # #381: a CPC loading screen is a PNG (datagen converts it, the
        # loading screen stage shows it while the rest loads); an SCR is a
        # ZX screen, ignored with a warning (#403) and without the
        # LOADING_SCREEN feature, nor WAIT_ANY_KEY's.  With a PNG,
        # WAIT_ANY_KEY keeps its feature: the loading screen stage (cpc464)
        # or the boot stage (cpc6128) waits for a key after loading, with
        # the screen still shown, and the engine does not (#436)
        my $ls = $ctx->{game_config}->{'loading_screen'};
        if ( defined( $ls ) and not defined( $ls->{'png'} ) ) {
            warn sprintf( "Game Config: PLATFORM %s: LOADING_SCREEN SCR=... ignored, a ZX screen: a CPC loading screen is LOADING_SCREEN PNG=<320x200 PNG, 4 colours>\n",
                $ctx->{game_config}->{'platform'} );
            delete $ctx->{conditional_build_features}{'LOADING_SCREEN'};
            delete $ctx->{conditional_build_features}{'LOADING_SCREEN_WAIT_ANY_KEY'};
        }
        # #441: a cpc464 game boots through its loading screen stage or,
        # with SUBs, through the SUB loader: not both yet (#381; the
        # cpc6128 boot stage does both)
        if ( defined( $ls ) and defined( $ls->{'png'} ) and is_build_feature_enabled( $ctx, 'PLATFORM_CPC_FLAT' )
                and scalar( @{ $ctx->{game_config}->{'single_use_blobs'} // [] } ) ) {
            warn "Game Config: PLATFORM cpc464: a game with SUBs (SINGLE_USE_BLOB) cannot have a LOADING_SCREEN yet: remove one of them, or build it for the cpc6128\n";
            $errors++;
        }
    } elsif ( defined( $ctx->{game_config}->{'zx_target'} ) ) {
        ( $ctx->{game_config}->{'zx_target'} eq '48' ) or
        ( $ctx->{game_config}->{'zx_target'} eq '128' ) or do {
            warn sprintf( "Game Config: invalid '%s' value for 'zx_target' setting", $ctx->{game_config}->{'zx_target'} );
            $errors++;
        }
    } else {
        warn "Game Config: neither PLATFORM nor ZX_TARGET defined, set PLATFORM to zx48, zx128, cpc464 or cpc6128 (or ZX_TARGET to 48 or 128)\n";
        $errors++;
    }
    if ( defined( $ctx->{game_config}->{'screen'} ) and not exists( $ctx->{screen_name_to_index}{ $ctx->{game_config}->{'screen'}{'initial'} } ) ) {
        warn "SCREEN: $ctx->{game_config}->{'screen'}{'where'}: undefined INITIAL screen '$ctx->{game_config}->{screen}{initial}'\n";
        $errors++;
    }
    my %is_valid_btile = map { $_->{'name'}, 1 } @{ $ctx->{all_btiles} };
    foreach my $crumb_type ( @{ $ctx->{all_crumb_types} } ) {
        if ( not $is_valid_btile{ $crumb_type->{'btile'} } ) {
            warn "CRUMB_TYPE: $crumb_type->{'where'}: CRUMB_TYPE '$crumb_type->{name}': undefined BTILE '$crumb_type->{btile}'\n";
            $errors++;
        }
        $errors += check_names( $ctx, 'item', $crumb_type->{'required_items'}, "CRUMB_TYPE: $crumb_type->{'where'}: REQUIRED_ITEMS" );
    }

    if ( is_build_feature_enabled( $ctx, 'INVENTORY') and not defined( $ctx->{game_config}->{'inventory_area'} ) ) {
        warn "Game Config: using INVENTORY feature, but no INVENTORY_AREA defined\n";
        $errors++;
    }

    if ( is_build_feature_enabled( $ctx, 'SCREEN_TITLES') and not defined( $ctx->{game_config}->{'title_area'} ) ) {
        warn "Game Config: using SCREEN_TITLES feature, but no TITLE_AREA defined\n";
        $errors++;
    }

    # CPC_SOUND_MAP (#358): each entry names a SOUND event and a built-in CPC AY
    # effect; checked on every platform, so a shared Game.gdata fails on ZX too
    {
        my %is_effect = map { $_ => 1 } cpc_sound_effects();
        foreach my $event ( sort keys %{ $ctx->{game_config}->{'sound_map'} // {} } ) {
            my $fx = $ctx->{game_config}->{'sound_map'}{ $event };
            if ( not exists( $ctx->{game_config}->{'sounds'}{ $event } ) ) {
                warn sprintf( "Game Config: CPC_SOUND_MAP: event %s has no SOUND\n", uc( $event ) );
                $errors++;
            }
            if ( not $is_effect{ $fx } ) {
                warn sprintf( "Game Config: CPC_SOUND_MAP: %s=%s: unknown effect, valid effects are %s\n",
                    uc( $event ), $fx, join( ' ', cpc_sound_effects() ) );
                $errors++;
            }
        }
    }

    # CPC_SCREEN_POSITION (#347), on every platform: the 32x24 ZX screen
    # must fit in the cells of the game's CPC_MODE, 40x25 in mode 1 and
    # 80x25 in mode 2 (#430): TOP 0..1, LEFT 0..8 or 0..48.  Mode 0's 20
    # columns (#431, and 0_IMASK's, #432) are fewer than the ZX's 32: there the game is as wide
    # as the screen, LEFT 0.  Checked here and not where it is read,
    # because CPC_MODE may come after it
    my $cpc_cols = cpc_columns( $ctx );
    {
        my $pos = $ctx->{game_config}->{'cpc_screen_position'} // {};
        my %max = ( top => 25 - 24, left => $cpc_cols - ( $cpc_cols < 32 ? $cpc_cols : 32 ) );
        foreach my $k ( grep { defined( $pos->{ $_ } ) } qw( left top ) ) {
            next if $pos->{ $k } <= $max{ $k };
            warn sprintf( "CPC_SCREEN_POSITION: %s: %s must be 0..%d\n", $pos->{'where'}, uc( $k ), $max{ $k } );
            $errors++;
            $pos->{ $k } = 0;   # for the *_AREA check below
        }
    }

    # CPC_PALETTE (#352, #431): 4 colours in CPC_MODE 1 and 1_IMASK, 16 in
    # CPC_MODE 0 and 0_IMASK (#432); checked here because CPC_MODE may come after it.
    # 2 takes its 2 colours from DEFAULT_BG_ATTR, and fails on it (#441), as
    # does 1_MONO without it: with 4 colours its sprites are drawn in pens 1
    # to 3 (generate_conditional_build_features); ZX ignores it
    if ( $is_cpc and defined( $ctx->{game_config}->{'cpc_palette'} ) ) {
        my $want = { '0' => 16, '0_IMASK' => 16, '1' => 4, '1_IMASK' => 4, '1_MONO' => 4 }->{ cpc_mode( $ctx ) };
        my $n = () = split( /,/, $ctx->{game_config}->{'cpc_palette'}, -1 );
        if ( not defined( $want ) ) {
            warn sprintf( "CPC_PALETTE: %s: CPC_MODE %s takes its 2 colours from DEFAULT_BG_ATTR (pen 0 its paper, pen 1 its ink), not from CPC_PALETTE: remove it\n",
                $ctx->{cpc_palette_location}, cpc_mode( $ctx ) );
            $errors++;
        } elsif ( $n != $want ) {
            warn sprintf( "CPC_PALETTE: %s: CPC_MODE %s needs %d colours, CPC_PALETTE gives %d\n",
                $ctx->{cpc_palette_location}, cpc_mode( $ctx ), $want, $n );
            $errors++;
        }
    }

    # CPC_ROM_FONT 0 (#518): the CPC's ROM font is left out, so chars 33-127
    # have a glyph only from CUSTOM_CHARSET, and the others are drawn blank.
    # The screen titles are the only texts that datagen knows; the default
    # range of CUSTOM_CHARSET, 32-127, is that of GameConfig.pm
    if ( $is_cpc and ( $ctx->{game_config}->{'cpc_rom_font'} // 1 ) eq '0' ) {
        add_build_feature( $ctx, 'CPC_NO_ROM_FONT' );
        my $charset = $ctx->{game_config}->{'custom_charset'};
        my ( $min, $max ) = defined( $charset ) ? split( /-/, $charset->{'range'} // '32-127' ) : ( 128, 128 );
        foreach my $screen ( grep { defined( $_->{'title'} ) } @{ $ctx->{all_screens} } ) {
            my %missing = map { $_ => 1 } grep { ord( $_ ) > 32 and ord( $_ ) < 128 and ( ord( $_ ) < $min or ord( $_ ) > $max ) }
                split( //, $screen->{'title'} );
            next if not %missing;
            warn sprintf( "Screen '%s': TITLE \"%s\": no glyph for '%s': with CPC_ROM_FONT 0 they must be in the RANGE of a CUSTOM_CHARSET\n",
                $screen->{'name'}, $screen->{'title'}, join( '', sort keys %missing ) );
            $errors++;
        }
    }

    # CPC_FAST_SPRITES 1 (#521): only JSP's CPC_MODE 1_MONO has it; ZX ignores it
    if ( $is_cpc and ( $ctx->{game_config}->{'cpc_fast_sprites'} // 0 ) eq '1' ) {
        if ( cpc_mode( $ctx ) eq '1_MONO' ) {
            add_build_feature( $ctx, 'CPC_FAST_SPRITES' );
        } else {
            warn sprintf( "CPC_FAST_SPRITES: %s: it needs CPC_MODE 1_MONO, and the game is in CPC_MODE %s\n",
                $ctx->{cpc_fast_sprites_location}, cpc_mode( $ctx ) );
            $errors++;
        }
    }

    # CPC_SPRITE_SECOND_PEN 1: the sprites must be in pens 1 to 3; ZX ignores it
    if ( $is_cpc and ( $ctx->{game_config}->{'cpc_sprite_second_pen'} // 0 ) eq '1' ) {
        if ( cpc_mono_pens( $ctx ) ) {
            add_build_feature( $ctx, 'CPC_SPRITE_SECOND_PEN' );
        } else {
            warn sprintf( "CPC_SPRITE_SECOND_PEN: %s: it needs CPC_MODE 1_MONO and a CPC_PALETTE\n",
                $ctx->{cpc_sprite_second_pen_location} );
            $errors++;
        }
    }

    # ENEMY_FRAME_ON_MOVE 1 (#524): a new frame waits for the enemy's next move
    if ( $ctx->{game_config}->{'enemy_frame_on_move'} ) {
        add_build_feature( $ctx, 'ENEMY_FRAME_ON_MOVE' );
    }

    # every *_AREA must fit on the screen (#372, #376)
    {
        my ( $screen, $rows, $cols ) = screen_size( $ctx );
        my %max = ( top => $rows - 1, bottom => $rows - 1, left => $cols - 1, right => $cols - 1 );
        foreach my $area ( qw( game_area lives_area inventory_area debug_area title_area ) ) {
            my $rect = $ctx->{game_config}->{ $area };
            next if not defined( $rect );
            foreach my $k ( qw( top left bottom right ) ) {
                my $v = $rect->{ $k };
                next if $v <= $max{ $k };
                warn sprintf( "%s: %s: %s=%s does not fit on the %s, %s must be 0..%d\n",
                    uc( $area ), $rect->{'where'}, uc( $k ), $v, $screen, uc( $k ), $max{ $k } );
                $errors++;
            }
        }
    }

    # tracker configuration
    if ( is_build_feature_enabled( $ctx, 'FLOW_RULE_ACTION_TRACKER_SELECT_SONG' ) and not defined( $ctx->{game_config}->{'tracker'} ) ) {
        my ( $use ) = grep { $_->[0] eq 'song' } @{ $ctx->{rule_names} };
        warn "$use->[2]: it needs a TRACKER in the GAME_CONFIG\n";
        $errors++;
    }
    if ( defined( $ctx->{game_config}->{'tracker'} ) ) {
        my $tracker = $ctx->{game_config}->{'tracker'};
        # (TRACKER_SONG and TRACKER_FXTABLE give a tracker without them)
        $tracker->{'where'} //= ( $tracker->{'songs'}[0] // $tracker->{'fxtable'} )->{'where'};
        my $where = "TRACKER: $tracker->{'where'}";
        if ( not defined( $ctx->{game_config}->{'tracker'}{'type'} ) ) {
            warn "$where: TRACKER_SONG and TRACKER_FXTABLE need a TRACKER directive, with its TYPE\n";
            $errors++;
        }
        if ( not scalar( @{ $ctx->{game_config}->{'tracker'}{'songs'} // [] } ) ) {
            warn "$where: no music songs defined (TRACKER_SONG directive)\n";
            $errors++;
        }
        if ( defined( $ctx->{game_config}->{'tracker'}{'in_game_song'} ) and
                not grep { $_->{'name'} eq $ctx->{game_config}->{'tracker'}{'in_game_song'} }
                @{ $ctx->{game_config}->{'tracker'}{'songs'} } ) {
            warn "$where: IN_GAME_SONG: unknown song '$tracker->{'in_game_song'}'\n";
            $errors++;
        }
        if ( defined( $ctx->{game_config}->{'tracker'}{'fx_channel'} ) and
                not defined( $ctx->{game_config}->{'tracker'}{'fxtable'} ) ) {
            warn "$where: FX_CHANNEL needs the sound effects (TRACKER_FXTABLE directive)\n";
            $errors++;
        }
        # TRACKER (arkos2 or vortex2) is supported on ZX128 (AY), on ZX48
        # with an AY add-on on the 128K ports (#107; the player is resident)
        # and on CPC (AY; vortex2 since #360).
        if ( ( lc( $ctx->{game_config}->{'tracker'}{'type'} // '' ) eq 'vortex2' ) ) {
            if ( defined(  $ctx->{game_config}->{'tracker'}{'fxtable'} ) ) {
                warn "$where: vortex2 tracker does not support sound effects (TRACKER_FXTABLE directive)\n";
                $errors++;
            }
            if ( defined(  $ctx->{game_config}->{'tracker'}{'fx_channel'} ) ) {
                warn "$where: vortex2 tracker does not support sound effects (FX_CHANNEL directive)\n";
                $errors++;
            }
            if ( defined(  $ctx->{game_config}->{'tracker'}{'fx_volume'} ) ) {
                warn "$where: vortex2 tracker does not support sound effects (FX_VOLUME directive)\n";
                $errors++;
            }
        }
        # an Arkos 2 song in .asm is linked by the name of its label, which can be
        # defined in any way: label:, defc, equ, or in a file that it includes (#536)
        foreach my $song ( grep { $_->{'file'} =~ /\.asm$/i } @{ ( $tracker->{'type'} // '' ) eq 'arkos2' ? $tracker->{'songs'} // [] : [] } ) {
            my $label = "_tracker_song_$song->{'name'}";
            my $text = '';
            if ( open( my $asm, '<', "$ctx->{build_dir}/$song->{'file'}" ) ) {
                local $/;
                $text = <$asm> // '';
            }
            next if $text =~ /\b\Q$label\E\b|^[ \t]*(?i:include)\b/m;
            warn "TRACKER_SONG: $song->{'where'}: file $song->{'file'} has no label '$label': the label of a song in an .asm file is _tracker_song_ and its NAME\n";
            $errors++;
        }
        # packed songs (ADDRESS, #517): unpacked to the memory of the datasets
        # when selected, so only where there is such memory, and not for the
        # songs that the engine selects while a dataset may be in it
        foreach my $song ( grep { defined( $_->{'address'} ) } @{ $ctx->{game_config}->{'tracker'}{'songs'} } ) {
            if ( lc( $ctx->{game_config}->{'tracker'}{'type'} // '' ) ne 'vortex2' ) {
                warn sprintf( "TRACKER_SONG: $song->{'where'}: '%s': ADDRESS needs TYPE=vortex2: an Arkos 2 song only plays at the address where it was assembled\n", $song->{'name'} );
                $errors++;
            }
            # (zx_target is 128 on cpc6128 too, and 48 on cpc464)
            if ( $ctx->{game_config}->{'zx_target'} ne '128' ) {
                warn sprintf( "TRACKER_SONG: $song->{'where'}: '%s': ADDRESS can only be used on zx128 and cpc6128, which have dataset memory to unpack the song to\n", $song->{'name'} );
                $errors++;
            }
            if ( $song->{'song_index'} == 0 ) {
                warn sprintf( "TRACKER_SONG: $song->{'where'}: '%s': the first song can't have an ADDRESS: the engine selects it when the program starts\n", $song->{'name'} );
                $errors++;
            }
            if ( $song->{'name'} eq ( $ctx->{game_config}->{'tracker'}{'in_game_song'} // '' ) ) {
                warn sprintf( "TRACKER_SONG: $song->{'where'}: '%s': the IN_GAME_SONG can't have an ADDRESS: it plays while the datasets use that memory\n", $song->{'name'} );
                $errors++;
            }
        }
    }

    # check color mode, if nothing specified set to FULL
    if ( defined( $ctx->{game_config}->{'color'} ) ) {
        if ( lc( $ctx->{game_config}->{'color'}{'mode'} ) eq 'mono' and not defined( $ctx->{game_config}->{'color'}{'gamearea_attr'} ) ) {
            warn "COLOR: $ctx->{game_config}->{'color'}{'where'}: when MODE=MONO, GAMEAREA_ATTR parameter is mandatory\n";
            $errors++;
        }
    } else {
        $ctx->{game_config}->{'color'}{'mode'} = 'full';
    }
    # now we are sure color mode is one of 'full' or 'mono'
    if ( lc( $ctx->{game_config}->{'color'}{'mode'} ) eq 'mono' ) {
        add_build_feature( $ctx, 'GAMEAREA_COLOR_MONO' );
    } else {
        add_build_feature( $ctx, 'GAMEAREA_COLOR_FULL' );
    }
    # RUNTIME_MONO=1: a FULL game that can draw all with one attribute, as a
    # MONO one, while game_state.default_mono_attr is not 0
    if ( $ctx->{game_config}->{'color'}{'runtime_mono'} ) {
        if ( lc( $ctx->{game_config}->{'color'}{'mode'} ) eq 'mono' ) {
            warn "COLOR: $ctx->{game_config}->{'color'}{'where'}: RUNTIME_MONO=1 is for MODE=FULL: a game with MODE=MONO already draws all with one attribute, game_state.default_mono_attr\n";
            $errors++;
        }
        add_build_feature( $ctx, 'GAMEAREA_COLOR_RUNTIME_MONO' );
    }

    # the function that changes the cells of a screen before they are drawn: only
    # where they are copied to low memory.  Its accessors (rage1/cell_map.h) are
    # in the program, and a codeset can't call them
    if ( my $function = $ctx->{game_config}->{'game_functions'}{'user_cells_loaded'} ) {
        if ( ( $ctx->{game_config}->{'screen_store'} // 'BTILE' ) ne 'CELLMAP' ) {
            warn "GAME_FUNCTION: $function->{'where'}: TYPE=USER_CELLS_LOADED needs SCREEN_STORE CELLMAP\n";
            $errors++;
        }
        if ( ( $ctx->{game_config}->{'zx_target'} // '' ) eq '48' ) {
            warn "GAME_FUNCTION: $function->{'where'}: TYPE=USER_CELLS_LOADED can only be used on zx128 and cpc6128: on zx48 and cpc464 the cells are drawn from the program, with no copy to change\n";
            $errors++;
        }
        if ( $function->{'codeset'} ne 'home' ) {
            warn "GAME_FUNCTION: $function->{'where'}: TYPE=USER_CELLS_LOADED can't be in a CODESET, where it could not call the functions of rage1/cell_map.h: remove CODESET=$function->{'codeset'}\n";
            $errors++;
        }
        add_build_feature( $ctx, 'USER_CELLS_LOADED' );
    }

    # the engine goes through the codesets from 0 to NUM_CODESETS - 1, so their
    # numbers can't have a gap (#538)
    my @codesets = sort { $a <=> $b } all_codesets_except_home( $ctx );
    my ( $gap ) = grep { $codesets[ $_ ] != $_ } 0 .. $#codesets;
    if ( defined( $gap ) ) {
        warn "CODESET: codeset $codesets[ $gap ] is used but codeset $gap is not: use the CODESET numbers in order, from 0, with no gaps\n";
        $errors++;
    }

    # BIN_TARGET (#532): only the targets of the platform that is built
    if ( my $bin_target = $ctx->{game_config}->{'bin_target'} ) {
        my $platform = $ctx->{game_config}->{'platform'} // '';
        my @valid = @{ $BIN_TARGETS{ $platform } // [] };
        foreach my $target ( @{ $bin_target->{'targets'} } ) {
            next if grep { $_ eq $target } @valid;
            warn sprintf( "BIN_TARGET: %s: '%s' is not a target of platform %s, whose targets are: %s (separated by commas). A platform overlay can give its own BIN_TARGET in a PATCH_GAME_CONFIG\n",
                $bin_target->{'where'}, $target, $platform, join( ', ', @valid ) );
            $errors++;
        }
    }

    # check SUBs configuration
    my %used_sub_names;
    foreach my $sub ( @{ $ctx->{game_config}->{'single_use_blobs'} } ) {
        if ( not defined( $sub->{'org_address'} ) ) {
            $sub->{'org_address'} = $sub->{'load_address'};
        }
        if ( not defined( $sub->{'run_address'} ) ) {
            $sub->{'run_address'} = $sub->{'org_address'};
        }
        if ( not defined( $sub->{'compress'} ) ) {
            $sub->{'compress'} = 0;
        }

        # at this point, NAME,LOAD_ADDRESS,ORG_ADDRESS,RUN_ADDRESS and COMPRESS are always defined
        # Now with the logic checks

        if ( $used_sub_names{ $sub->{'name'} }++ ) {
            warn "SINGLE_USE_BLOB: $sub->{'where'}: $sub->{'name'}: duplicate SUB name\n";
            $errors++;
        }

        # CPC SUBs (cpc-flat, #364; cpc-banked, #422) go anywhere in the RAM
        # their loader leaves free: loadertool checks them, with their sizes
        if ( ( $sub->{'load_address'} < 0xC000 ) and not is_build_feature_enabled( $ctx, 'ZX_TARGET_128' )
                and not is_build_feature_enabled( $ctx, 'PLATFORM_CPC_FLAT' )
                and not is_build_feature_enabled( $ctx, 'PLATFORM_CPC_BANKED' ) ) {
            warn "SINGLE_USE_BLOB: $sub->{'where'}: $sub->{'name'}: LOAD_ADDRESS lower than 0xC000 can only be used in 128K mode games\n";
            $errors++;
        }

        # cpc6128 (#422): the boot stage decompresses as the ZX 128 loader
        if ( $sub->{'compress'} and not is_build_feature_enabled( $ctx, 'ZX_TARGET_128' )
                and not is_build_feature_enabled( $ctx, 'PLATFORM_CPC_BANKED' ) ) {
            warn "SINGLE_USE_BLOB: $sub->{'where'}: $sub->{'name'}: COMPRESS=1 can only be used in 128K mode games\n";
            $errors++;
        }

        if ( ( $sub->{'compress'} ) and ( $sub->{'load_address'} == $sub->{'org_address'} ) ) {
            warn "SINGLE_USE_BLOB: $sub->{'where'}: $sub->{'name'}: LOAD_ADDRESS and ORG_ADDRESS can't be the same if COMPRESS=1\n";
            $errors++;
        }
    }

    return $errors;
}

# #440: a BTile or sprite with CPC_PNG_DATA art may leave out its ZX art
# (validate_and_compile_btile, validate_and_compile_sprite), which CPC_MODE 1,
# 1_IMASK, 0 and 0_IMASK do not draw; a ZX game and CPC_MODE 1_MONO and 2
# draw the ZX art and not the CPC one, so they need it
sub check_zx_art_is_given {
    my $ctx = shift;
    my $platform = $ctx->{game_config}->{'platform'} // '';
    return 0 if $platform =~ /^cpc/ and cpc_mode( $ctx ) =~ /^(1|1_IMASK|0|0_IMASK)$/;
    my $drawer = ( $platform =~ /^cpc/ ) ? 'CPC_MODE ' . cpc_mode( $ctx ) : 'a ZX game';
    my $errors = 0;
    foreach my $obj ( ( map { [ 'Btile', $_, [ 'PIXELS', 'pixels' ], [ 'ATTR', 'attr', 'png_attr' ] ] } @{ $ctx->{all_btiles} } ),
                      ( map { [ 'Sprite', $_, [ 'PIXELS', 'pixels' ], [ 'MASK', 'mask' ] ] } @{ $ctx->{all_sprites} } ) ) {
        my ( $what, $o, @art ) = @$obj;
        my @missing = map { $_->[0] } grep { my ( undef, @keys ) = @$_; not grep { defined( $o->{ $_ } ) } @keys } @art;
        next if not @missing;
        warn sprintf( "%s: %s: %s '%s' has no %s: %s draws the ZX art, its CPC_PNG_DATA is drawn only on a CPC in CPC_MODE 1, 1_IMASK, 0 and 0_IMASK\n",
            uc( $what ), $o->{'where'}, $what, $o->{'name'}, join( ' and ', @missing ), $drawer );
        $errors++;
    }
    return $errors;
}

# CPC_SET_INK (#433, #441): on a CPC its PEN must be one of the pens of the
# game's CPC_MODE, 2 in 1_MONO (4 with a CPC_PALETTE, #514) and 2, 4 in 1 and
# 1_IMASK, 16 in 0 and 0_IMASK, or BORDER; on ZX the action does nothing, and datagen generates
# nothing for it: no action in the rule's table, no
# FLOW_RULE_ACTION_CPC_SET_INK feature (so no engine function).  A rule left
# without actions stays, its checks run and it does nothing
sub check_cpc_set_ink {
    my $ctx = shift;
    my $errors = 0;
    if ( ( $ctx->{game_config}->{'platform'} // '' ) !~ /^cpc/ ) {
        $_->{'do'} = [ grep { ( split( /\s+/, $_ ) )[0] ne 'CPC_SET_INK' } @{ $_->{'do'} } ] foreach @{ $ctx->{all_rules} };
        delete $ctx->{conditional_build_features}{'FLOW_RULE_ACTION_CPC_SET_INK'};
        return 0;
    }
    my $pens = { '1_MONO' => 2, '2' => 2, '1' => 4, '1_IMASK' => 4, '0' => 16, '0_IMASK' => 16 }->{ cpc_mode( $ctx ) };
    $pens = 4 if cpc_mono_pens( $ctx );
    foreach my $act ( @{ $ctx->{cpc_set_ink_actions} // [] } ) {
        my ( $pen, $where ) = @$act;
        next if $pen < $pens;
        warn sprintf( "RULE: %s: CPC_SET_INK: PEN=%d, but CPC_MODE %s has pens 0..%d (and BORDER)\n", $where, $pen, cpc_mode( $ctx ), $pens - 1 );
        $errors++;
    }
    return $errors;
}

# this function is called from main
sub run_consistency_checks {
    my $ctx = shift;
    my $errors = 0;
    $errors += $ctx->{input_errors};
    $errors += check_game_config_is_valid( $ctx );
    $errors += check_screen_sprites_are_valid( $ctx );
    $errors += check_screen_btiles_are_valid( $ctx );
    $errors += check_screen_asset_states_fit( $ctx );
    $errors += check_counts_fit( $ctx );
    $errors += check_game_is_complete( $ctx );
    $errors += check_positions_are_valid( $ctx );
    $errors += check_rule_names( $ctx );
    $errors += check_screen_datasets_are_valid( $ctx );
    $errors += check_screen_items_are_valid( $ctx );
    $errors += check_hero_is_valid( $ctx );
    $errors += check_zx_art_is_given( $ctx );
    $errors += check_cpc_set_ink( $ctx );
    die sprintf( "*** %d errors were found in configuration\n", $errors )
        if ( $errors );
}

1;
