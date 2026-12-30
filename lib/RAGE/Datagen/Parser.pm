package RAGE::Datagen::Parser;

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
## RAGE::Datagen::Parser — the .gdata parser / state-machine for datagen
## (Task 6, Stage 2 — final/largest extraction).  read_input_data() reads every
## .gdata file and builds the whole datagen model: it pushes into the model
## arrays (@all_btiles, @all_sprites, @all_screens, @all_items, @all_rules,
## @all_crumb_types, @all_codeset_functions, @game_events_rule_table), fills the
## name->index hashes (%btile_name_to_index, %sprite_name_to_index,
## %screen_name_to_index, %item_name_to_index, %crumb_type_name_to_index),
## assigns $game_config / $hero, and registers build features.  Moved verbatim
## from tools/datagen.pl; the shared globals live in the RAGE::Datagen::Context
## object ($ctx), threaded in as read_input_data's first positional arg and
## reached as $ctx->{field} (e.g. $ctx->{all_btiles}, $ctx->{game_config},
## $ctx->{hero}); $ctx is also passed first into the sibling helpers imported
## from their RAGE::Datagen::* modules (see the use list below), except the pure
## input_backend_for_platform, which takes no $ctx.  Behaviour (and emitted
## bytes) is unchanged.
##
## Exported: read_input_data.
##
################################################################################

use strict;
use warnings;
use utf8;

use RAGE::Datagen::ColorTokens qw( resolve_color_tokens );
use RAGE::Datagen::PngDispatch qw( dispatch_png_asset_handling );
use RAGE::Datagen::CpcColours qw( load_cpc_png_region fw_of_rgb is_cpc_rgb is_color_map_key );
use RAGE::Datagen::BuildFeatures qw( add_build_feature input_backend_for_platform );
use RAGE::Datagen::Util qw( optional_hex_decode integer_in_range );
use RAGE::Datagen::Btiles qw( validate_and_compile_btile );
use RAGE::Datagen::Sprites qw( validate_and_compile_sprite );
use RAGE::Datagen::Entities qw( validate_and_compile_hero validate_hero_lives );
use RAGE::Datagen::Screens qw( validate_screen compile_screen compile_screen_data compile_screen_harmful_btiles compile_screen_animated_btiles );
use RAGE::Datagen::FlowRules qw( validate_and_compile_rule find_existing_rule_index check_flow_rule_name_is_known );

use Exporter 'import';
our @EXPORT_OK = qw( read_input_data );

# reports a name that is already in a name-to-index map: the map would be
# silently overwritten
sub check_name_is_new {
    my ( $ctx, $kind, $name_to_index, $name, $file, $line ) = @_;
    return if not defined( $name );
    if ( exists( $name_to_index->{ $name } ) ) {
        warn "$kind: $file, line $line: duplicate $kind name '$name'\n";
        $ctx->{input_errors}++;
    }
}

# the hero's and its bullets' COLOR (#510): one of the 8 INK_* colours, as
# the games give an enemy's COLOR; dies with $where otherwise
sub check_ink_color {
    my ( $color, $where ) = @_;
    ( defined( $color ) and $color =~ /^INK_(BLACK|BLUE|RED|MAGENTA|GREEN|CYAN|YELLOW|WHITE)$/ ) or
        die "$where must be one of INK_BLACK, INK_BLUE, INK_RED, INK_MAGENTA, INK_GREEN, INK_CYAN, INK_YELLOW, INK_WHITE, not '" . ( $color // '' ) . "'\n";
    return $color;
}

# a numeric CODESET, once validated, is kept as its integer's decimal string,
# so '00' and '0' are the same codeset in hash keys and generated names
# (GAME_FUNCTION, CRUMB_TYPE, BINARY_DATA; #285)
sub normalise_codeset {
    my $codeset = shift;
    return ( $codeset =~ m/^\d+$/ ? sprintf( '%d', $codeset ) : $codeset );
}

# CPC_PNG_DATA (#354) FILE=<png> XPOS=<x> YPOS=<y> WIDTH=<w> HEIGHT=<h>, and
# MASKCOLOR=<rrggbb> for a sprite: { pixels => rows of 'rrggbb', mask =>
# the mask colour in lower case }
sub _cpc_png_region {
    my ( $ctx, $args, $file, $line, $sprite ) = @_;
    my $vars = { map { my ( $k, $v ) = split( /=/, $_, 2 ); lc( $k ), $v } split( /\s+/, $args ) };
    my @need = ( qw( file xpos ypos width height ), $sprite ? ( 'maskcolor' ) : () );
    foreach my $k ( @need ) {
        defined( $vars->{ $k } ) or
            die sprintf( "CPC_PNG_DATA: $file, line $line: missing %s argument\n", uc( $k ) );
        $k eq 'file' or $k eq 'maskcolor' or $vars->{ $k } =~ /^\d+$/ or
            die sprintf( "CPC_PNG_DATA: $file, line $line: %s must be a number\n", uc( $k ) );
    }
    foreach my $k ( keys %$vars ) {
        grep { $_ eq $k } @need or
            die sprintf( "CPC_PNG_DATA: $file, line $line: unknown argument %s\n", uc( $k ) );
    }
    ( not $sprite or $vars->{'maskcolor'} =~ /^[0-9a-f]{6}$/i ) or
        die "CPC_PNG_DATA: $file, line $line: MASKCOLOR must be a colour RRGGBB in hex\n";
    my $pixels = eval { load_cpc_png_region( "$ctx->{build_dir}/$vars->{'file'}", map { $vars->{ $_ } } qw( xpos ypos width height ) ) };
    defined( $pixels ) or die "CPC_PNG_DATA: $file, line $line: $@";
    # colours off the CPC levels are taken as the nearest CPC colour
    my $mask = $sprite ? lc( $vars->{'maskcolor'} ) : '';
    my %off = map { $_ => 1 } grep { $_ ne $mask and !is_cpc_rgb( $_ ) } map { @$_ } @$pixels;
    warn sprintf( "CPC_PNG_DATA: $file, line $line: %s: colour %s is not a CPC colour (each component 00, 80 or FF), taken as firmware colour %d\n",
        $vars->{'file'}, $_, fw_of_rgb( $_ ) ) foreach sort keys %off;
    return { pixels => $pixels, file => $vars->{'file'}, mask => ( $sprite ? $mask : undef ) };
}

# #337: in a PATCH_BTILE / PATCH_SPRITE, the first line that sets a list
# field (PIXELS, ATTR, MASK...) drops the original's value of it, so the
# patch's lines replace the original's instead of being added to them;
# $cleared holds the fields this patch has already dropped
sub _patch_replace {
    my ( $obj, $cleared, @fields ) = @_;
    foreach my $f ( @fields ) {
        delete $obj->{ $f } if not $cleared->{ $f }++;
    }
}

# #337: a PATCH_BTILE / PATCH_SPRITE SEQUENCE replaces the sequence of its
# NAME, or adds one
sub _add_sequence {
    my ( $obj, $vars, $patching ) = @_;
    my $index = $obj->{'sequence_name_to_index'}{ $vars->{'name'} };
    if ( $patching and defined( $index ) ) {
        $obj->{'sequences'}[ $index ] = $vars;
        return;
    }
    $index = defined( $obj->{'sequences'} ) ? scalar( @{ $obj->{'sequences'} } ) : 0 ;
    push @{ $obj->{'sequences'} }, $vars;
    $obj->{'sequence_name_to_index'}{ $vars->{'name'} } = $index;
}

sub read_input_data {
    my $ctx = shift;
    # possible states: NONE, BTILE, SCREEN, SPRITE, HERO, GAME_CONFIG, RULE
    # initial state
    my $state = 'NONE';
    my $cur_btile = undef;
    my $cur_screen = undef;
    my $cur_sprite = undef;
    my $cur_rule = undef;

    # read and process input
    # A2-4: generalised PATCH directives — each *_patching flag suppresses
    # the normal "push new struct + register in name_to_index" path at the
    # matching END_*, and (for HERO) skips re-running validate_and_compile_*
    # on the already-compiled entity; BTILE/SPRITE compile again (#337).
    # See doc/DATAGEN.md "Generalised PATCH directives".
    my $screen_patching     = 0;
    my $btile_patching      = 0;
    my $sprite_patching     = 0;
    my $hero_patching       = 0;
    my $game_config_patching = 0;
    my %patch_cleared;		# #337: see _patch_replace
    my @patch_screen_data;	# #508: the SCREEN_DATA lines of a PATCH_SCREEN
    my $pending_split_lines;
    my $pending_line;		# line of the last '\' continuation

    # where the current block was opened, to report it if it is left open
    my $block_begin;
    my $block_line;

    # after option processing, the remaining ags are the files to process
    my @files = @ARGV;
    my $num_files = scalar( @files );
    my $num_files_read = 0;

    foreach my $file ( @files ) {

        my $current_line = 0;

        open GDATA, $file or
            die "** Error: could not open $file for reading\n";

        while (my $line = <GDATA>) {

            $current_line++;

            # cleanup the line
            chomp $line;
            $line =~ s/^\s*//g;		# remove leading blanks
            $line =~ s/\/\/.*$//g;	# remove comments (//...)
            $line =~ s/\s*$//g;		# remove trailing blanks
            next if $line eq '';		# ignore blank lines

            # if there were previous pending split lines (ending in '\'), add
            # them to the beginning of the current line
            if ( defined( $pending_split_lines ) ) {
                $line = $pending_split_lines . $line;
                $pending_split_lines = undef;
            }

            # if the current line ends in '\', save it for next iteration
            if ( $line =~ /\\$/ ) {
                $line =~ s/\\$//g;	# remove trailing '\' char
                $pending_split_lines = $line;
                $pending_line = $current_line;
                next;
            }

            # process the line
            if ( $state eq 'NONE' ) {
                ( $block_begin ) = split( /\s+/, $line );
                $block_line = $current_line;
                if ( $line =~ /^BEGIN_BTILE$/ ) {
                    $state = 'BTILE';
                    $cur_btile = undef;
                    next;
                }
                if ( $line =~ /^BEGIN_SCREEN$/ ) {
                    $state = 'SCREEN';
                    # we start with empty lists, and with one reserved
                    # asset_state: the first one (0) for this screen, with all
                    # flags reset
                    $cur_screen = { btiles => [ ], items => [ ], hotzones => [ ], sprites => [ ], asset_states => [ { value => 0, comment => 'Screen state' } ] };
                    next;
                }
                if ( $line =~ /^PATCH_SCREEN\s+NAME=(.+)$/ ) {
                    my $name = $1;
                    if ( not defined( $ctx->{screen_name_to_index}{ $name } ) ) {
                        die "PATCH_SCREEN: $file, line $current_line: '$name' is not the name of an existing screen\n";
                    }
                    $state = 'SCREEN';
                    $screen_patching = 1;
                    @patch_screen_data = ();
                    $cur_screen = $ctx->{all_screens}[ $ctx->{screen_name_to_index}{ $name } ];
                    next;
                }
                # A2-4: generalised PATCH directives (README §5.11).
                # All four mirror PATCH_SCREEN: look up the existing entity in
                # its name-index, enter the matching parser state with $cur_*
                # pointing at the already-loaded struct (no copy), and set the
                # matching *_patching flag so the END_* handler skips push +
                # name_to_index registration. Loaded entities must already
                # exist (Makefile contract: regular files first, patches last).
                if ( $line =~ /^PATCH_GAME_CONFIG$/ ) {
                    if ( not defined( $ctx->{game_config} ) ) {
                        die "PATCH_GAME_CONFIG: $file, line $current_line: GAME_CONFIG has not been loaded yet\n";
                    }
                    $state = 'GAME_CONFIG';
                    $game_config_patching = 1;
                    next;
                }
                if ( $line =~ /^PATCH_BTILE\s+NAME=(.+)$/ ) {
                    my $name = $1;
                    if ( not defined( $ctx->{btile_name_to_index}{ $name } ) ) {
                        die "PATCH_BTILE: $file, line $current_line: '$name' is not the name of an existing BTILE\n";
                    }
                    $state = 'BTILE';
                    $btile_patching = 1;
                    %patch_cleared = ();
                    $cur_btile = $ctx->{all_btiles}[ $ctx->{btile_name_to_index}{ $name } ];
                    # #337: END_BTILE compiles it again
                    delete $cur_btile->{'pixel_bytes'};
                    next;
                }
                if ( $line =~ /^PATCH_SPRITE\s+NAME=(.+)$/ ) {
                    my $name = $1;
                    if ( not defined( $ctx->{sprite_name_to_index}{ $name } ) ) {
                        die "PATCH_SPRITE: $file, line $current_line: '$name' is not the name of an existing SPRITE\n";
                    }
                    $state = 'SPRITE';
                    $sprite_patching = 1;
                    %patch_cleared = ();
                    $cur_sprite = $ctx->{all_sprites}[ $ctx->{sprite_name_to_index}{ $name } ];
                    # #337: END_SPRITE compiles it again, and adds the
                    # sequence 'Main' again after the patch's: drop it (the
                    # compile added it last, so no index moves)
                    delete $cur_sprite->{'pixel_bytes'};
                    delete $cur_sprite->{'mask_bytes'};
                    splice( @{ $cur_sprite->{'sequences'} }, delete( $cur_sprite->{'sequence_name_to_index'}{'Main'} ), 1 );
                    next;
                }
                if ( $line =~ /^PATCH_HERO\s+NAME=(.+)$/ ) {
                    my $name = $1;
                    if ( not defined( $ctx->{hero} ) ) {
                        die "PATCH_HERO: $file, line $current_line: HERO has not been loaded yet\n";
                    }
                    if ( ( $ctx->{hero}->{'name'} // '' ) ne $name ) {
                        die "PATCH_HERO: $file, line $current_line: '$name' is not the name of the loaded HERO (loaded: '" . ( $ctx->{hero}->{'name'} // '<unnamed>' ) . "')\n";
                    }
                    $state = 'HERO';
                    $hero_patching = 1;
                    next;
                }
                if ( $line =~ /^BEGIN_SPRITE$/ ) {
                    $state = 'SPRITE';
                    $cur_sprite = undef;
                    next;
                }
                if ( $line =~ /^BEGIN_HERO$/ ) {
                    if ( defined( $ctx->{hero} ) ) {
                        die "HERO: $file, line $current_line: a HERO is already defined, there can be only one\n";
                    }
                    $state = 'HERO';
                    $cur_sprite = undef;
                    next;
                }
                if ( $line =~ /^BEGIN_GAME_CONFIG$/ ) {
                    if ( defined( $ctx->{game_config} ) ) {
                        die "GAME_CONFIG: $file, line $current_line: a GAME_CONFIG is already defined, there can be only one\n";
                    }
                    $state = 'GAME_CONFIG';
                    next;
                }
                if ( $line =~ /^BEGIN_RULE$/ ) {
                    $state = 'RULE';
                    $cur_rule = undef;
                    next;
                }
                die "Syntax error: $file, line $current_line: '$line' not recognized (global section)\n";

            } elsif ( $state eq 'BTILE' ) {

                if ( $line =~ /^NAME\s+(\w+)$/ ) {
                    check_name_is_new( $ctx, 'BTILE', $ctx->{btile_name_to_index}, $1, $file, $current_line )
                        if not $btile_patching;
                    $cur_btile->{'name'} = $1;
                    next;
                }
                if ( $line =~ /^DATASET\s+(\w+)$/ ) {
                    $cur_btile->{'dataset'} = $1;
                    next;
                }
                if ( $line =~ /^ROWS\s+(\d+)$/ ) {
                    $cur_btile->{'rows'} = $1;
                    next;
                }
                if ( $line =~ /^COLS\s+(\d+)$/ ) {
                    $cur_btile->{'cols'} = $1;
                    next;
                }
                if ( $line =~ /^PIXELS\s+([\.#]+)$/ ) {
                    _patch_replace( $cur_btile, \%patch_cleared, 'pixels' ) if $btile_patching;
                    push @{$cur_btile->{'pixels'}}, $1;
                    next;
                }
                if ( $line =~ /^ATTR\s+(.+)$/ ) {
                    _patch_replace( $cur_btile, \%patch_cleared, 'attr' ) if $btile_patching;
                    push @{$cur_btile->{'attr'}}, $1;
                    next;
                }
                if ( $line =~ /^PNG_DATA\s+(.*)$/ ) {
                    my $args = $1;
                    my $vars = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };
                    # A3-2: route PNG asset handling through the
                    # per-platform dispatcher (BTILE branch).
                    my $platform = $ctx->{game_config}->{'platform'};
                    my $png = dispatch_png_asset_handling( $ctx, $platform,
                        'load_png_file', $ctx->{build_dir} . '/' . $vars->{'file'} ) or
                        die "** Error: $file, line $current_line: could not load PNG file " . $ctx->{build_dir} . '/' . $vars->{'file'} . "\n";

                    if ( $vars->{'png_rotate'} || 0 ) {
                        $png = dispatch_png_asset_handling( $ctx, $platform,
                            'png_rotate', $png, $vars->{'png_rotate'} );
                    }
                    if ( $vars->{'png_hmirror'} || 0 ) {
                        $png = dispatch_png_asset_handling( $ctx, $platform,
                            'png_hmirror', $png );
                    }
                    if ( $vars->{'png_vmirror'} || 0 ) {
                        $png = dispatch_png_asset_handling( $ctx, $platform,
                            'png_vmirror', $png );
                    }

                    dispatch_png_asset_handling( $ctx, $platform,
                        'map_png_colors_to_zx_colors', $png );

                    my $data = dispatch_png_asset_handling( $ctx, $platform,
                        'png_to_pixels_and_attrs',
                        $png,
                        $vars->{'xpos'}, $vars->{'ypos'},
                        $vars->{'width'}, $vars->{'height'},
                    );
                    # #337: in a patch, the PNG's attributes replace the
                    # original's ATTR too, which would win over them
                    _patch_replace( $cur_btile, \%patch_cleared, 'pixels', 'png_attr', 'attr' ) if $btile_patching;
                    $cur_btile->{'pixels'} = $data->{'pixels'};
                    $cur_btile->{'png_attr'} = $data->{'attrs'};
                    next;
                }
                # CPC_PNG_DATA (#354): CPC art for CPC_MODE 1, in any of
                # its 4 pens; ignored by the other modes and on ZX
                if ( $line =~ /^CPC_PNG_DATA\s+(.*)$/ ) {
                    my $r = _cpc_png_region( $ctx, $1, $file, $current_line, 0 );
                    _patch_replace( $cur_btile, \%patch_cleared, 'cpc_png', 'cpc_png_file' ) if $btile_patching;
                    push @{ $cur_btile->{'cpc_png'} }, @{ $r->{'pixels'} };
                    push @{ $cur_btile->{'cpc_png_file'} }, ( $r->{'file'} ) x scalar( @{ $r->{'pixels'} } );
                    next;
                }
                if ( $line =~ /^FRAMES\s+(\d+)$/ ) {
                    $cur_btile->{'frames'} = $1;
                    next;
                }
                if ( $line =~ /^SEQUENCE\s+(.*)$/ ) {
                    my $args = $1;
                    my $vars = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };
                    _add_sequence( $cur_btile, $vars, $btile_patching );
                    next;
                }
                if ( $line =~ /^END_BTILE$/ ) {
                    validate_and_compile_btile( $ctx, $cur_btile );
                    if ( not $btile_patching ) {
                        my $index = scalar( @{ $ctx->{all_btiles} } );
                        push @{ $ctx->{all_btiles} }, $cur_btile;
                        $ctx->{btile_name_to_index}{ $cur_btile->{'name'} } = $index;
                    } else {
                        # A2-4: PATCH_BTILE — already registered; compiled
                        # again above with the patch's data (#337)
                        $btile_patching = 0;
                    }
                    $state = 'NONE';
                    next;
                }
                die "Syntax error: $file, line $current_line: '$line' not recognized (BTILE section)\n";

            } elsif ( $state eq 'SPRITE' ) {

                if ( $line =~ /^NAME\s+(\w+)$/ ) {
                    check_name_is_new( $ctx, 'SPRITE', $ctx->{sprite_name_to_index}, $1, $file, $current_line )
                        if not $sprite_patching;
                    $cur_sprite->{'name'} = $1;
                    next;
                }
                if ( $line =~ /^ROWS\s+(\d+)$/ ) {
                    $cur_sprite->{'rows'} = $1;
                    next;
                }
                if ( $line =~ /^COLS\s+(\d+)$/ ) {
                    $cur_sprite->{'cols'} = $1;
                    next;
                }
                if ( $line =~ /^FRAMES\s+(\d+)$/ ) {
                    $cur_sprite->{'frames'} = $1;
                    next;
                }
                if ( $line =~ /^REAL_PIXEL_WIDTH\s+(\d+)$/ ) {
                    $cur_sprite->{'real_pixel_width'} = $1;
                    next;
                }
                if ( $line =~ /^REAL_PIXEL_HEIGHT\s+(\d+)$/ ) {
                    $cur_sprite->{'real_pixel_height'} = $1;
                    next;
                }
                if ( $line =~ /^PIXELS\s+([\.#]+)$/ ) {
                    _patch_replace( $cur_sprite, \%patch_cleared, 'pixels' ) if $sprite_patching;
                    push @{$cur_sprite->{'pixels'}}, $1;
                    next;
                }
                if ( $line =~ /^MASK\s+(.+)$/ ) {
                    _patch_replace( $cur_sprite, \%patch_cleared, 'mask' ) if $sprite_patching;
                    push @{$cur_sprite->{'mask'}}, $1;
                    next;
                }
                if ( $line =~ /^PNG_DATA\s+(.*)$/ ) {
                    my $args = $1;
                    my $vars = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };
                    # A3-2: route PNG asset handling through the
                    # per-platform dispatcher (SPRITE PNG_DATA branch).
                    my $platform = $ctx->{game_config}->{'platform'};
                    my $fgcolor = uc( $vars->{'fgcolor'} );
                    my $png = dispatch_png_asset_handling( $ctx, $platform,
                        'load_png_file', $ctx->{build_dir} . '/' . $vars->{'file'} ) or
                        die "** Error: $file, line $current_line: could not load PNG file " . $ctx->{build_dir} . '/' . $vars->{'file'} . "\n";

                    dispatch_png_asset_handling( $ctx, $platform,
                        'map_png_colors_to_zx_colors', $png );

                    my $pix = dispatch_png_asset_handling( $ctx, $platform,
                        'pick_pixel_data_by_color_from_png',
                        $png, $vars->{'xpos'}, $vars->{'ypos'}, $vars->{'width'}, $vars->{'height'}, $fgcolor,
                        ( $vars->{'hmirror'} || 0 ), ( $vars->{'vmirror'} || 0 )
                        );
                    _patch_replace( $cur_sprite, \%patch_cleared, 'pixels' ) if $sprite_patching;
                    push @{$cur_sprite->{'pixels'}}, @{ $pix };
                    next;
                }
                if ( $line =~ /^PNG_MASK\s+(.*)$/ ) {
                    my $args = $1;
                    my $vars = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };
                    # A3-2: route PNG asset handling through the
                    # per-platform dispatcher (SPRITE PNG_MASK branch).
                    my $platform = $ctx->{game_config}->{'platform'};
                    my $maskcolor = uc( $vars->{'maskcolor'} );
                    my $png = dispatch_png_asset_handling( $ctx, $platform,
                        'load_png_file', $ctx->{build_dir} . '/' . $vars->{'file'} ) or
                        die "** Error: $file, line $current_line: could not load PNG file " . $ctx->{build_dir} . '/' . $vars->{'file'} . "\n";

                    dispatch_png_asset_handling( $ctx, $platform,
                        'map_png_colors_to_zx_colors', $png );

                    my $msk = dispatch_png_asset_handling( $ctx, $platform,
                        'pick_pixel_data_by_color_from_png',
                        $png, $vars->{'xpos'}, $vars->{'ypos'}, $vars->{'width'}, $vars->{'height'}, $maskcolor,
                        ( $vars->{'hmirror'} || 0 ), ( $vars->{'vmirror'} || 0 )
                        );
                    _patch_replace( $cur_sprite, \%patch_cleared, 'mask' ) if $sprite_patching;
                    push @{$cur_sprite->{'mask'}}, @{ $msk };
                    next;
                }
                # CPC_PNG_DATA (#354): CPC art for CPC_MODE 1, in any of
                # its 4 pens, MASKCOLOR transparent; ignored by the other
                # modes and on ZX
                if ( $line =~ /^CPC_PNG_DATA\s+(.*)$/ ) {
                    my $r = _cpc_png_region( $ctx, $1, $file, $current_line, 1 );
                    _patch_replace( $cur_sprite, \%patch_cleared, 'cpc_png', 'cpc_png_file', 'cpc_png_mask' ) if $sprite_patching;
                    ( not defined( $cur_sprite->{'cpc_png_mask'} ) or $cur_sprite->{'cpc_png_mask'} eq $r->{'mask'} ) or
                        die "CPC_PNG_DATA: $file, line $current_line: MASKCOLOR must be the same in all the CPC_PNG_DATA lines of a sprite\n";
                    $cur_sprite->{'cpc_png_mask'} = $r->{'mask'};
                    push @{ $cur_sprite->{'cpc_png'} }, @{ $r->{'pixels'} };
                    push @{ $cur_sprite->{'cpc_png_file'} }, ( $r->{'file'} ) x scalar( @{ $r->{'pixels'} } );
                    next;
                }
                if ( $line =~ /^ATTR\s+(.+)$/ ) {
                    _patch_replace( $cur_sprite, \%patch_cleared, 'attr' ) if $sprite_patching;
                    push @{$cur_sprite->{'attr'}}, $1;
                    next;
                }
                if ( $line =~ /^SEQUENCE\s+(.*)$/ ) {
                    my $args = $1;
                    my $vars = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };
                    _add_sequence( $cur_sprite, $vars, $sprite_patching );
                    next;
                }
                if ( $line =~ /^END_SPRITE$/ ) {
                    validate_and_compile_sprite( $ctx, $cur_sprite );
                    if ( not $sprite_patching ) {
                        $ctx->{sprite_name_to_index}{ $cur_sprite->{'name'}} = scalar( @{ $ctx->{all_sprites} } );
                        push @{ $ctx->{all_sprites} }, $cur_sprite;
                    } else {
                        # A2-4: PATCH_SPRITE — already registered; compiled
                        # again above with the patch's data (#337)
                        $sprite_patching = 0;
                    }
                    $state = 'NONE';
                    next;
                }
                die "Syntax error: $file, line $current_line: '$line' not recognized (SPRITE section)\n";

            } elsif ( $state eq 'SCREEN' ) {

                if ( $line =~ /^NAME\s+(\w+)$/ ) {
                    check_name_is_new( $ctx, 'SCREEN', $ctx->{screen_name_to_index}, $1, $file, $current_line )
                        if not $screen_patching;
                    $cur_screen->{'name'} = $1;
                    next;
                }
                if ( $line =~ /^DATASET\s+(\w+)$/ ) {
                    $cur_screen->{'dataset'} = $1;
                    next;
                }
                if ( $line =~ /^TITLE\s+"(.+)"$/ ) {
                    $cur_screen->{'title'} = $1;
                    add_build_feature( $ctx, 'SCREEN_TITLES' );
                    next;
                }
                if ( $line =~ /^DECORATION\s+(\w.*)$/ ) {
                    # ARG1=val1 ARG2=va2 ARG3=val3...
                    my $args = "$1 TYPE=DECORATION";
                    my $item = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };

                    # check if it can change state during the game, and assign a
                    # state slot if it can; an inactive btile also needs one,
                    # since ASSET_NO_STATE means always active
                    if ( defined( $item->{'active'} ) and ( ( $item->{'can_change_state'} || 0 ) or not $item->{'active'} ) ) {
                        $item->{'asset_state_index'} = scalar( @{ $cur_screen->{'asset_states'} } );
                        push @{ $cur_screen->{'asset_states'} }, { value => $item->{'active'}, comment => "Decoration '$item->{name}'" } ;
                    } else {
                        $item->{'asset_state_index'} = 'ASSET_NO_STATE';
                    }

                    my $index = scalar( @{ $cur_screen->{'btiles'} } );
                    push @{ $cur_screen->{'btiles'} }, $item;
                    $cur_screen->{'btile_name_to_index'}{ $item->{'name'} } = $index;
                    next;
                }
                if ( $line =~ /^HARMFUL\s+(\w.*)$/ ) {
                    # ARG1=val1 ARG2=va2 ARG3=val3...
                    my $args = "$1 TYPE=HARMFUL";
                    my $item = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };

                    # check if it can change state during the game, and assign a
                    # state slot if it can; an inactive btile also needs one,
                    # since ASSET_NO_STATE means always active
                    if ( defined( $item->{'active'} ) and ( ( $item->{'can_change_state'} || 0 ) or not $item->{'active'} ) ) {
                        $item->{'asset_state_index'} = scalar( @{ $cur_screen->{'asset_states'} } );
                        push @{ $cur_screen->{'asset_states'} }, { value => $item->{'active'}, comment => "Harmful '$item->{name}'" } ;
                    } else {
                        $item->{'asset_state_index'} = 'ASSET_NO_STATE';
                    }

                    my $index = scalar( @{ $cur_screen->{'btiles'} } );
                    push @{ $cur_screen->{'btiles'} }, $item;
                    $cur_screen->{'btile_name_to_index'}{ $item->{'name'} } = $index;
                    next;
                }
                if ( $line =~ /^OBSTACLE\s+(\w.*)$/ ) {
                    # ARG1=val1 ARG2=va2 ARG3=val3...
                    my $args = "$1 TYPE=OBSTACLE";
                    my $item = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };

                    # check if it can change state during the game, and assign a
                    # state slot if it can; an inactive btile also needs one,
                    # since ASSET_NO_STATE means always active
                    if ( defined( $item->{'active'} ) and ( ( $item->{'can_change_state'} || 0 ) or not $item->{'active'} ) ) {
                        $item->{'asset_state_index'} = scalar( @{ $cur_screen->{'asset_states'} } );
                        push @{ $cur_screen->{'asset_states'} }, { value => $item->{'active'}, comment => "Obstacle '$item->{name}'" };
                    } else {
                        $item->{'asset_state_index'} = 'ASSET_NO_STATE';
                    }

                    my $index = scalar( @{ $cur_screen->{'btiles'} } );
                    push @{ $cur_screen->{'btiles'} }, $item;
                    $cur_screen->{'btile_name_to_index'}{ $item->{'name'} } = $index;
                    next;
                }
                if ( $line =~ /^ENEMY\s+(\w.*)$/ ) {
                    # ARG1=val1 ARG2=va2 ARG3=val3...
                    my $args = $1;
                    my $item = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };

                    # enemies can always change state (=killed or disabled), so assign a state slot
                    $item->{'asset_state_index'} = scalar( @{ $cur_screen->{'asset_states'} } );
                    # if 'active' is defined, respect its value. If it is not, assume active=1
                    if ( defined( $item->{'active'} ) ) {
                        push @{ $cur_screen->{'asset_states'} }, { value => ($item->{'active'} ? 'F_ENEMY_ACTIVE' : 0), comment => "Enemy '$item->{name}'" } ;
                    } else {
                        push @{ $cur_screen->{'asset_states'} }, { value => 'F_ENEMY_ACTIVE', comment => "Enemy '$item->{name}'" };
                    }

                    my $index = defined( $cur_screen->{'enemies'} ) ? scalar( @{ $cur_screen->{'enemies'} } ) : 0;
                    push @{ $cur_screen->{'enemies'} }, $item;
                    $cur_screen->{'enemy_name_to_index'}{ $item->{'name'} } = $index;
                    next;
                }
                if ( $line =~ /^HERO\s+(\w.*)$/ ) {
                    # ARG1=val1 ARG2=va2 ARG3=val3...
                    my $args = $1;
                    $cur_screen->{'hero'} = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };
                    next;
                }
                if ( $line =~ /^ITEM\s+(\w.*)$/ ) {
                    # ARG1=val1 ARG2=va2 ARG3=val3...
                    my $args = $1;
                    my $item = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };
                    check_name_is_new( $ctx, 'ITEM', $ctx->{item_name_to_index}, $item->{'name'}, $file, $current_line );
                    $item->{'screen'} = $cur_screen->{'name'};
                    my $item_index = scalar( @{ $ctx->{all_items} } );
                    push @{ $ctx->{all_items} }, $item;
                    push @{ $cur_screen->{'items'} }, $item_index;
                    $ctx->{item_name_to_index}{ $item->{'name'} } = $item_index;
                    add_build_feature( $ctx, 'HERO_CHECK_TILES_BELOW' );
                    add_build_feature( $ctx, 'INVENTORY' );
                    next;
                }
                if ( $line =~ /^CRUMB\s+(\w.*)$/ ) {
                    # ARG1=val1 ARG2=va2 ARG3=val3...
                    my $args = $1;
                    my $item = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };

                    if ( not defined( $ctx->{crumb_type_name_to_index}{ $item->{'type'} } ) ) {
                        die "CRUMB: $file, line $current_line: undefined crumb TYPE '$item->{type}'\n";
                    }

                    # crumbs can change state (=grabbed), so assign a state slot
                    $item->{'asset_state_index'} = scalar( @{ $cur_screen->{'asset_states'} } );
                    push @{ $cur_screen->{'asset_states'} }, { value => 'F_CRUMB_ACTIVE', comment => "Crumb '$item->{name}'" };

                    push @{ $cur_screen->{'crumbs'} }, $item;

                    add_build_feature( $ctx, 'HERO_CHECK_TILES_BELOW' );
                    add_build_feature( $ctx, 'CRUMBS' );
                    next;
                }
                if ( $line =~ /^HOTZONE\s+(\w.*)$/ ) {
                    # ARG1=val1 ARG2=va2 ARG3=val3...
                    my $args = $1;
                    my $item = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };

                    # check if it can change state during the game, and assign a
                    # state slot if it can; an inactive hotzone also needs one,
                    # since ASSET_NO_STATE means always active
                    if ( defined( $item->{'active'} ) and ( ( $item->{'can_change_state'} || 0 ) or not $item->{'active'} ) ) {
                        $item->{'asset_state_index'} = scalar( @{ $cur_screen->{'asset_states'} } );
                        push @{ $cur_screen->{'asset_states'} }, { value => $item->{'active'}, comment => "Hotzone '$item->{name}'" };
                    } else {
                        $item->{'asset_state_index'} = 'ASSET_NO_STATE';
                    }

                    my $index = scalar( @{ $cur_screen->{'hotzones'} } );
                    push @{ $cur_screen->{'hotzones'} }, $item;
                    $cur_screen->{'hotzone_name_to_index'}{ $item->{'name'} } = $index;
                    next;
                }
                if ( $line =~ /^BACKGROUND\s+(\w.*)$/ ) {
                    # ARG1=val1 ARG2=va2 ARG3=val3...
                    my $args = $1;
                    $cur_screen->{'background'} = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };
                    next;
                }
                if ( $line =~ /^DEFINE\s+(\w.*)$/ ) {
                    # ARG1=val1 ARG2=va2 ARG3=val3...
                    my $args = $1;
                    my $item = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };
                    $cur_screen->{'digraphs'}{ $item->{'digraph'} } = $item;
                    next;
                }
                if ( $line =~ /^SCREEN_DATA\s+"(.*)"$/ ) {
                    if ( $screen_patching ) {
                        push @patch_screen_data, $1;
                    } else {
                        push @{ $cur_screen->{'screen_data'} }, $1;
                    }
                    next;
                }
                if ( $line =~ /^END_SCREEN$/ ) {
                    validate_screen( $ctx, $cur_screen );
                    if ( not $screen_patching ) {
                        compile_screen( $ctx, $cur_screen );
                        $ctx->{screen_location}{ $cur_screen->{'name'} } = "$file, line $block_line";
                        $ctx->{screen_name_to_index}{ $cur_screen->{'name'}} = scalar( @{ $ctx->{all_screens} } );
                        push @{ $ctx->{all_screens} }, $cur_screen;
                    } else {
                        # the patch's SCREEN_DATA lines are a grid of their
                        # own: compiled alone, with the screen's DEFINEs and
                        # the patch's, and their btiles go after the screen's
                        # (#508)
                        if ( @patch_screen_data ) {
                            local $cur_screen->{'screen_data'} = [ @patch_screen_data ];
                            compile_screen_data( $ctx, $cur_screen );
                        }
                        # the patch may add HARMFUL (#507) and animated (#503) btiles
                        compile_screen_harmful_btiles( $ctx, $cur_screen );
                        compile_screen_animated_btiles( $ctx, $cur_screen );
                        $screen_patching = 0;
                    }
                    $state = 'NONE';
                    next;
                }
                die "Syntax error: $file, line $current_line: '$line' not recognized (SCREEN section)\n";

            } elsif ( $state eq 'HERO' ) {

                if ( $line =~ /^NAME\s+(\w+)$/ ) {
                    $ctx->{hero}->{'name'} = $1;
                    next;
                }
                if ( $line =~ /^LIVES\s+(\w.*)$/ ) {
                    # ARG1=val1 ARG2=va2 ARG3=val3...
                    my $args = $1;
                    $ctx->{hero}->{'lives'} = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };
                    next;
                }
                if ( $line =~ /^DAMAGE_MODE\s+(\w.*)$/ ) {
                    # ARG1=val1 ARG2=va2 ARG3=val3...
                    my $args = $1;
                    $ctx->{hero}->{'damage_mode'} = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };
                    add_build_feature( $ctx, 'HERO_ADVANCED_DAMAGE_MODE' );
                    if ( defined( $ctx->{hero}->{'damage_mode'}{'health_display_function'} ) ) {
                        add_build_feature( $ctx, 'HERO_ADVANCED_DAMAGE_MODE_USE_HEALTH_DISPLAY_FUNCTION' );
                    }
                    next;
                }
                if ( $line =~ /^HSTEP\s+([\d\.]+)$/ ) {
                    $ctx->{hero}->{'hstep'} = $1;
                    next;
                }
                if ( $line =~ /^VSTEP\s+([\d\.]+)$/ ) {
                    $ctx->{hero}->{'vstep'} = $1;
                    next;
                }
                if ( $line =~ /^ANIMATION_DELAY\s+(\d+)$/ ) {
                    $ctx->{hero}->{'animation_delay'} = $1;
                    next;
                }
                if ( $line =~ /^SPRITE\s+(\w+)$/ ) {
                    $ctx->{hero}->{'sprite'} = $1;
                    next;
                }
                if ( $line =~ /^COLOR\s+(\S+)$/ ) {
                    # an INK_* colour, as an enemy's COLOR (#510)
                    $ctx->{hero}->{'color'} = check_ink_color( $1, "HERO: $file, line $current_line: COLOR" );
                    next;
                }
                if ( $line =~ /^SEQUENCE_UP\s+(\w+)$/ ) {
                    $ctx->{hero}->{'sequence_up'} = $1;
                    next;
                }
                if ( $line =~ /^SEQUENCE_DOWN\s+(\w+)$/ ) {
                    $ctx->{hero}->{'sequence_down'} = $1;
                    next;
                }
                if ( $line =~ /^SEQUENCE_LEFT\s+(\w+)$/ ) {
                    $ctx->{hero}->{'sequence_left'} = $1;
                    next;
                }
                if ( $line =~ /^SEQUENCE_RIGHT\s+(\w+)$/ ) {
                    $ctx->{hero}->{'sequence_right'} = $1;
                    next;
                }
                if ( $line =~ /^STEADY_FRAMES\s+(.*)$/ ) {
                    my $args = $1;
                    my $vars = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };
                    $ctx->{hero}->{'steady_frames'} = $vars;
                    next;
                }
                if ( $line =~ /^BULLET\s+(\w.*)$/ ) {
                    # ARG1=val1 ARG2=va2 ARG3=val3...
                    my $args = $1;
                    $ctx->{hero}->{'bullet'} = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };
                    check_ink_color( $ctx->{hero}->{'bullet'}{'color'}, "HERO: $file, line $current_line: BULLET COLOR" )
                        if exists( $ctx->{hero}->{'bullet'}{'color'} );
                    next;
                }
                if ( $line =~ /^END_HERO$/ ) {
                    if ( not $hero_patching ) {
                        validate_and_compile_hero( $ctx, $ctx->{hero} );
                    } else {
                        # A2-4: PATCH_HERO — hero already validated/compiled
                        # at first load; skip re-validation, except LIVES,
                        # which the patch may have replaced (#175)
                        validate_hero_lives( $ctx, $ctx->{hero} );
                        $hero_patching = 0;
                    }
                    $state = 'NONE';
                    next;
                }
                die "Syntax error: $file, line $current_line: '$line' not recognized (HERO section)\n";

            } elsif ( $state eq 'GAME_CONFIG' ) {

                if ( $line =~ /^NAME\s+(\w+)$/ ) {
                    $ctx->{game_config}->{'name'} = $1;
                    next;
                }
                # A1-1: PLATFORM <name> — preferred multiplatform directive.
                # Accepted values: zx48, zx128, cpc464 (T2-6 adds cpc464).
                # Always emits BOTH PLATFORM_* and legacy ZX_TARGET_* macros
                # for ZX targets so existing engine #ifdefs keep working.
                # For cpc464 (T2-6) emits PLATFORM_CPC464 + PLATFORM_CPC_FLAT.
                if ( $line =~ /^PLATFORM\s+(\w+)$/ ) {
                    my $platform = lc( $1 );
                    # datagen -p cpc464|cpc6128 (#346): the game is built for
                    # that CPC platform, whatever PLATFORM it declares
                    $platform = $ctx->{forced_platform} if defined( $ctx->{forced_platform} );
                    if ( $platform ne 'zx48' and $platform ne 'zx128'
                         and $platform ne 'cpc464' and $platform ne 'cpc6128' ) {
                        die "PLATFORM: $file, line $current_line: PLATFORM must be one of: zx48, zx128, cpc464, cpc6128\n";
                    }
                    # T2-6: CPC464 handling — emit machine-identity AND memory-model macros.
                    if ( $platform eq 'cpc464' ) {
                        $ctx->{game_config}->{'platform'} = $platform;
                        # No ZX_TARGET for CPC; skip derived_zx_target.
                        add_build_feature( $ctx, 'PLATFORM_CPC464' );      # machine identity
                        add_build_feature( $ctx, 'PLATFORM_CPC_FLAT' );    # memory model
                        # IN5-3: input backend is forced by PLATFORM (cpc* -> CPC).
                        add_build_feature( $ctx, input_backend_for_platform( $platform ) );
                        next;
                    }
                    # T3-7: CPC6128 handling — machine identity CPC6128, memory model
                    # CPC_BANKED (the banked CPC ext-RAM model; symmetric with cpc464 ->
                    # cpc-flat). No ZX_TARGET. Banking infra lands in Phase B6/B7.
                    if ( $platform eq 'cpc6128' ) {
                        $ctx->{game_config}->{'platform'} = $platform;
                        add_build_feature( $ctx, 'PLATFORM_CPC6128' );     # machine identity
                        add_build_feature( $ctx, 'PLATFORM_CPC_BANKED' );  # memory model
                        # IN5-3: input backend is forced by PLATFORM (cpc* -> CPC).
                        add_build_feature( $ctx, input_backend_for_platform( $platform ) );
                        next;
                    }
                    my $derived_zx_target = ( $platform eq 'zx48' ) ? '48' : '128';
                    # CLI override (-t) still wins; it carries 48|128 from
                    # the Makefile (kept legacy for A1-4 compatibility).
                    if ( $ctx->{forced_build_target} ) {
                        $derived_zx_target = $ctx->{forced_build_target};
                        $platform = ( $ctx->{forced_build_target} eq '48' ) ? 'zx48' : 'zx128';
                    }
                    $ctx->{game_config}->{'zx_target'} = $derived_zx_target;
                    $ctx->{game_config}->{'platform'}  = $platform;
                    add_build_feature( $ctx, sprintf( "ZX_TARGET_%s", $derived_zx_target ) );
                    add_build_feature( $ctx, sprintf( "PLATFORM_%s", uc( $platform ) ) );
                    # IN5-3: input backend is forced by PLATFORM (zx* -> ZX).
                    add_build_feature( $ctx, input_backend_for_platform( $platform ) );
                    next;
                }
                # A1-2: ZX_TARGET is a permanent silent alias for PLATFORM
                # (per README §5.6). Same emission as PLATFORM — both
                # macros are always emitted so the two spellings produce
                # byte-identical builds.
                if ( $line =~ /^ZX_TARGET\s+(\w+)$/ ) {
                    if ( $ctx->{forced_build_target} ) {
                        $ctx->{game_config}->{'zx_target'} = $ctx->{forced_build_target};
                    } else {
                        $ctx->{game_config}->{'zx_target'} = $1;
                    }
                    if ( ( $ctx->{game_config}->{'zx_target'} ne '48' ) and
                        ( $ctx->{game_config}->{'zx_target'} ne '128' ) ) {
                            die "ZX_TARGET: $file, line $current_line: ZX_TARGET must be either 48 or 128\n";
                        }
                    # internal mapping ZX_TARGET 48|128 -> PLATFORM zx48|zx128
                    $ctx->{game_config}->{'platform'} = ( $ctx->{game_config}->{'zx_target'} eq '48' ) ? 'zx48' : 'zx128';
                    add_build_feature( $ctx, sprintf( "ZX_TARGET_%s", $ctx->{game_config}->{'zx_target'} ) );
                    add_build_feature( $ctx, sprintf( "PLATFORM_ZX%s", $ctx->{game_config}->{'zx_target'} ) );
                    # IN5-3: input backend is forced by PLATFORM (zx* -> ZX).
                    add_build_feature( $ctx, input_backend_for_platform( $ctx->{game_config}->{'platform'} ) );
                    next;
                }
                # GFX_BACKEND is the canonical name; SPRITE_ENGINE is the
                # legacy alias, accepted indefinitely as a silent synonym
                # (per doc/obsolete/multiplatform-plan/gfx.md §5.6 / README §5.6).
                if ( $line =~ /^(GFX_BACKEND|SPRITE_ENGINE)\s+(\w+)$/ ) {
                    my $keyword = $1;
                    my $engine = lc($2);
                    # Valid backends: 'sp1' (ZX SP1) and 'jsp' (the realtime-shift
                    # sprite engine, used for both ZX and CPC). The interim CPC
                    # 'cpctel' backend was retired in Phase 4J R10 — byte-aligned
                    # CPC sprite libs cannot do 1-px horizontal movement, so JSP
                    # is the CPC sprite engine (see cpc-renderer.md).
                    die "$keyword: $file, line $current_line: must be 'SP1' or 'JSP'\n"
                        if $engine ne 'sp1' and $engine ne 'jsp';
                    $ctx->{game_config}->{'gfx_backend'} = $engine;
                    next;
                }
                if ( $line =~ /^DEFAULT_BG_ATTR\s+(.*)$/ ) {
                    # A1-7: resolve generic FG_/BG_ tokens to their ZX
                    # INK_*/PAPER_*/BRIGHT/FLASH form (byte-identical;
                    # legacy spellings pass through unchanged).
                    $ctx->{game_config}->{'default_bg_attr'} = resolve_color_tokens( $1 );
                    next;
                }
                if ( $line =~ /^HERO\s+(\w.*)$/ ) {
                    # ARG1=val1 ARG2=va2 ARG3=val3...
                    my $args = $1;
                    $ctx->{game_config}->{'hero'} = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };
                    next;
                }
                if ( $line =~ /^SCREEN\s+(\w.*)$/ ) {
                    # ARG1=val1 ARG2=va2 ARG3=val3...
                    my $args = $1;
                    $ctx->{game_config}->{'screen'} = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };
                    next;
                }
                if ( $line =~ /^GAME_FUNCTION\s+(\w.*)$/ ) {
                    # ARG1=val1 ARG2=va2 ARG3=val3...
                    my $args = $1;
                    my $item = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };

                    # check that codeset is a valid value
                    # ('home' or digits in range, as for BINARY_DATA; #296)
                    if ( defined( $item->{'codeset'} ) ) {
                        if ( ( $item->{'codeset'} ne 'home' ) and
                            ( ( $item->{'codeset'} !~ m/^\d+$/ ) or ( $item->{'codeset'} > ( scalar( @{ $ctx->{codeset_valid_banks} } ) - 1 ) ) ) ) {
                            die sprintf( "CODESET: $file, line $current_line: invalid CODESET '%s', it must be 'home' or in range 0..%d\n",
                                $item->{'codeset'}, scalar( @{ $ctx->{codeset_valid_banks} } ) - 1 );
                        }
                        $item->{'codeset'} = normalise_codeset( $item->{'codeset'} );
                    } else {
                        $item->{'codeset'} = 'home';
                    }

                    # add the needed codeset-related fields.  if a function has
                    # no codeset directive, it goes to the 'home' codeset
                    my $codeset = $item->{'codeset'};
                    if ( not defined( $ctx->{codeset_functions_by_codeset}{ $codeset } ) ) {
                        $ctx->{codeset_functions_by_codeset}{ $codeset } = [];
                    }
                    $item->{'local_index'} = scalar( @{ $ctx->{codeset_functions_by_codeset}{ $codeset } } );

                    # add the function to the codeset lists
                    push @{ $ctx->{all_codeset_functions} }, $item;
                    push @{ $ctx->{codeset_functions_by_codeset}{ $codeset } }, $item;

                    # crumb_action is a valid function type, but only for
                    # CRUMB_TYPE ... ACTION_FUNCTION=, not here (#298)
                    if ( lc( $item->{'type'} // '' ) eq 'crumb_action' ) {
                        die sprintf( "GAME_FUNCTION: $file, line $current_line: TYPE=%s is not a game function type, declare a crumb action with CRUMB_TYPE ... ACTION_FUNCTION=%s\n",
                            $item->{'type'}, $item->{'name'} // '<name>' );
                    }

                    # check that the type is a valid function type
                    if ( not scalar( grep { lc( $item->{'type'} ) eq $_ } @{ $ctx->{valid_game_functions} } ) ) {
                        die sprintf( "GAME_FUNCTION:  $file, line $current_line: Invalid game function type: %s\n", lc( $item->{'type'} ) );
                    }

                    # add the function to the game config
                    if ( lc( $item->{'type'} ) eq 'custom' ) {
                        push @{ $ctx->{game_config}->{'game_functions'}{'custom'} }, $item;
                    } else {
                        $ctx->{game_config}->{'game_functions'}{ lc( $item->{'type'} ) } = $item;
                    }

                    # adjust build feature
                    if ( $codeset ne 'home' ) {
                        add_build_feature( $ctx, 'CODESETS' );
                    }
                    next;
                }
                if ( $line =~ /^SOUND\s+(\w.*)$/ ) {
                    # ARG1=val1 ARG2=va2 ARG3=val3...
                    my $args = $1;
                    my $vars = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };
                    foreach my $k ( keys %$vars ) {
                        $ctx->{game_config}->{'sounds'}{ $k } = $vars->{ $k };
                    }
                    next;
                }
                # CPC_SOUND_MAP (#358): the CPC AY effect of a SOUND event,
                # EVENT=EFFECT... (ignored on ZX; checked by Validate.pm)
                if ( $line =~ /^CPC_SOUND_MAP\s+(\w.*)$/ ) {
                    my $args = $1;
                    foreach my $kv ( split( /\s+/, $args ) ) {
                        my ( $k, $v ) = split( /=/, $kv, 2 );
                        $ctx->{game_config}->{'sound_map'}{ lc( $k ) } = uc( $v // '' );
                    }
                    next;
                }
                # CPC_PALETTE (#352): the 4 CPC firmware colours (0..26) of
                # pens 0..3 in CPC_MODE 1, or the 16 of pens 0..15 in
                # CPC_MODE 0 (#431) and 0_IMASK (#432), comma-separated; ignored by CPC_MODE
                # 1_MONO and 2 and on ZX builds.  The count is checked
                # against the mode once CPC_MODE is known, which may come
                # later (Validate.pm, check_game_config_is_valid)
                if ( $line =~ /^CPC_PALETTE\s+([\d,\s]+)$/ ) {
                    ( my $pal = $1 ) =~ s/\s+//g;   # strip whitespace
                    my @fw = split( /,/, $pal, -1 );
                    ( ( scalar( @fw ) == 4 or scalar( @fw ) == 16 ) and not grep { !/^\d+$/ or $_ > 26 } @fw ) or
                        die "CPC_PALETTE: $file, line $current_line: CPC_PALETTE must be 4 CPC firmware colours 0..26 (16 in CPC_MODE 0 and 0_IMASK), separated by commas\n";
                    $ctx->{game_config}->{'cpc_palette'} = join( ',', map { $_ + 0 } @fw );
                    $ctx->{cpc_palette_location} = "$file, line $current_line";
                    next;
                }
                # CPC_MODE (#342): the CPC video mode the game is built in,
                # which selects JSP's mode flag and datagen's cell format on a
                # CPC platform (1 when not given, since #403; BuildFeatures::cpc_mode);
                # ignored on ZX.  1_MONO: mode 1 in two colours, drawn from
                # the ZX 1 bpp cells; 1: mode 1 in 4 colours (#352); 1_IMASK:
                # 1 with graph-only sprites, pen 0 transparent (#399); 2:
                # mode 2, 80x25 cells in two colours, the ZX 1 bpp cells as
                # they are (#430); 0: mode 0, 20x25 cells in 16 colours,
                # CPC art only (CPC_PNG_DATA, #431); 0_IMASK: 0 with
                # graph-only sprites, pen 0 transparent (#432)
                if ( $line =~ /^CPC_MODE\s+(\w+)$/ ) {
                    my $mode = uc( $1 );
                    if ( $mode ne '1_MONO' and $mode ne '1' and $mode ne '1_IMASK' and $mode ne '2' and $mode ne '0' and $mode ne '0_IMASK' ) {
                        die "CPC_MODE: $file, line $current_line: CPC_MODE must be 1_MONO, 1, 1_IMASK, 2, 0 or 0_IMASK\n";
                    }
                    $ctx->{game_config}->{'cpc_mode'} = $mode;
                    next;
                }
                # CPC_ROM_FONT (#518): 0 leaves the copy of the CPC's ROM font
                # out of the program (1, the default, has it); ignored on ZX.
                # Checked against the game's texts in Validate.pm
                if ( $line =~ /^CPC_ROM_FONT\s+(\w+)$/ ) {
                    my $rom_font = $1;
                    if ( $rom_font ne '0' and $rom_font ne '1' ) {
                        die "CPC_ROM_FONT: $file, line $current_line: CPC_ROM_FONT must be 0 or 1\n";
                    }
                    $ctx->{game_config}->{'cpc_rom_font'} = $rom_font;
                    next;
                }
                # CPC_FAST_SPRITES (#521): 1 draws the moving sprites in one
                # go (JSP_LONE_SPRITES), 0, the default, does
                # not; ignored on ZX.  CPC_MODE 1_MONO only, checked once
                # CPC_MODE is known (Validate.pm)
                if ( $line =~ /^CPC_FAST_SPRITES\s+(\w+)$/ ) {
                    my $fast = $1;
                    if ( $fast ne '0' and $fast ne '1' ) {
                        die "CPC_FAST_SPRITES: $file, line $current_line: CPC_FAST_SPRITES must be 0 or 1\n";
                    }
                    $ctx->{game_config}->{'cpc_fast_sprites'} = $fast;
                    $ctx->{cpc_fast_sprites_location} = "$file, line $current_line";
                    next;
                }
                # CPC_SPRITE_SECOND_PEN: 1 gives the sprites a third colour
                # (JSP_MONO_SECOND_PEN), 0, the default, does not; ignored on
                # ZX.  CPC_MODE 1_MONO with a CPC_PALETTE only, checked once
                # they are known (Validate.pm)
                if ( $line =~ /^CPC_SPRITE_SECOND_PEN\s+(\w+)$/ ) {
                    my $second = $1;
                    if ( $second ne '0' and $second ne '1' ) {
                        die "CPC_SPRITE_SECOND_PEN: $file, line $current_line: CPC_SPRITE_SECOND_PEN must be 0 or 1\n";
                    }
                    $ctx->{game_config}->{'cpc_sprite_second_pen'} = $second;
                    $ctx->{cpc_sprite_second_pen_location} = "$file, line $current_line";
                    next;
                }
                # ENEMY_FRAME_ON_MOVE (#524): 1 shows the new frame of an enemy that
                # moves only with its next move, so that it is drawn once and
                # not twice (0, the default, shows each frame at once)
                if ( $line =~ /^ENEMY_FRAME_ON_MOVE\s+(\w+)$/ ) {
                    my $on_move = $1;
                    if ( $on_move ne '0' and $on_move ne '1' ) {
                        die "ENEMY_FRAME_ON_MOVE: $file, line $current_line: ENEMY_FRAME_ON_MOVE must be 0 or 1\n";
                    }
                    $ctx->{game_config}->{'enemy_frame_on_move'} = $on_move;
                    next;
                }
                # SCREEN_STORE (#530): how the scenery of the screens is stored:
                # BTILE, the default, the placements of the BTILEs; CELLMAP,
                # packed grids of cells (CellMaps.pm)
                if ( $line =~ /^SCREEN_STORE\s+(\w+)$/ ) {
                    my $store = uc( $1 );
                    if ( $store ne 'BTILE' and $store ne 'CELLMAP' ) {
                        die "SCREEN_STORE: $file, line $current_line: SCREEN_STORE must be BTILE or CELLMAP\n";
                    }
                    $ctx->{game_config}->{'screen_store'} = $store;
                    next;
                }
                # BIN_TARGET (#532): the files to make for the platform that is
                # built, separated by commas; the last one wins, so it is checked
                # when everything is read (check_game_config_is_valid)
                if ( $line =~ /^BIN_TARGET$/ or $line =~ /^BIN_TARGET\s+(.+)$/ ) {
                    my %seen;
                    my @targets = map { lc( $_ ) } split( /\s*,\s*/, $1 // '', -1 );
                    die "BIN_TARGET: $file, line $current_line: BIN_TARGET needs one or more targets, separated by commas\n"
                        if not @targets or grep { $_ eq '' } @targets;
                    $ctx->{game_config}->{'bin_target'} = {
                        targets	=> [ grep { not $seen{ $_ }++ } @targets ],
                        where	=> "$file, line $current_line",
                    };
                    next;
                }
                # SHARED_BTILE_CELLS (#516): ENABLED=1 stores once the cells
                # that several datasets use, in a block of at most SIZE bytes
                # (zx128 and cpc6128; place_shared_btile_cells, Btiles.pm).
                # The dataset buffer, or the low RAM of the CPC, is less than
                # 16384 bytes
                if ( $line =~ /^SHARED_BTILE_CELLS\s+(\w.*)$/ ) {
                    my $args = $1;
                    my $shared = {
                        size => 2048,
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };
                    foreach my $k ( sort keys %$shared ) {
                        ( $k eq 'enabled' or $k eq 'size' ) or
                            die sprintf( "SHARED_BTILE_CELLS: $file, line $current_line: unknown option %s\n", uc( $k ) );
                    }
                    ( $shared->{'enabled'} // '' ) =~ /^[01]$/ or
                        die "SHARED_BTILE_CELLS: $file, line $current_line: ENABLED must be 0 or 1\n";
                    $shared->{'size'} = optional_hex_decode( $shared->{'size'} // '' );
                    ( $shared->{'size'} =~ /^\d+$/ and integer_in_range( $shared->{'size'}, 1, 16384 ) ) or
                        die "SHARED_BTILE_CELLS: $file, line $current_line: SIZE must be a number of bytes from 1 to 16384\n";
                    $ctx->{game_config}->{'shared_btile_cells'} = $shared;
                    next;
                }
                # CPC_SCREEN_POSITION (#347): the cell of the CPC screen
                # where the game's row 0, column 0 goes: TOP and LEFT, both
                # optional, default 0; ignored on ZX.  The 32x24 ZX screen
                # must fit in the mode's cells: TOP 0..1, LEFT 0..8 (40x25,
                # mode 1) or 0..48 (80x25, mode 2, #430); in mode 0 (20x25,
                # #431; 0_IMASK, #432) the game is as wide as the screen: LEFT 0.  The values are
                # checked once CPC_MODE is known, which may come later
                # (Validate.pm, check_game_config_is_valid)
                if ( $line =~ /^CPC_SCREEN_POSITION\s+(\w.*)$/ ) {
                    my $args = $1;
                    my $pos = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };
                    foreach my $k ( sort keys %$pos ) {
                        ( $k eq 'top' or $k eq 'left' ) or
                            die sprintf( "CPC_SCREEN_POSITION: $file, line $current_line: unknown option %s\n", uc( $k ) );
                    }
                    $ctx->{game_config}->{'cpc_screen_position'} = $pos;
                    $ctx->{cpc_screen_position_location} = "$file, line $current_line";
                    next;
                }
                if ( $line =~ /^(GAME_AREA|LIVES_AREA|INVENTORY_AREA|DEBUG_AREA|TITLE_AREA)\s+(\w.*)$/ ) {
                    # ARG1=val1 ARG2=va2 ARG3=val3...
                    my ( $directive, $args ) = ( $1, $2 );
                    $ctx->{game_config}->{ lc( $directive ) } = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };
                    # where it was given, for the CPC fit check (#372)
                    $ctx->{area_location}{ lc( $directive ) } = "$file, line $current_line";
                    add_build_feature( $ctx, 'SCREEN_AREA_' . $directive );
                    next;
                }
                if ( $line =~ /^LOADING_SCREEN\s+(.*)$/ ) {
                    # ARG1=val1 ARG2=va2 ARG3=val3...
                    my $args = $1;
                    $ctx->{game_config}->{'loading_screen'} = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };
                    if ( scalar( grep { defined } map { $ctx->{game_config}->{'loading_screen'}{ $_ } } qw( png scr ) ) != 1 ) {
                        die "LOADING_SCREEN: $file, line $current_line: exactly one of PNG or SCR options (but not both) must be specified\n";
                    }
                    # CPC_MODE (#442): the CPC screen mode of the loading
                    # screen, whatever the game's own; ignored on ZX
                    my $ls_mode = $ctx->{game_config}->{'loading_screen'}{'cpc_mode'};
                    if ( defined( $ls_mode ) and $ls_mode !~ /^[012]$/ ) {
                        die "LOADING_SCREEN: $file, line $current_line: CPC_MODE must be 0, 1 or 2\n";
                    }
                    add_build_feature( $ctx, "LOADING_SCREEN" );
                    if ( $ctx->{game_config}->{'loading_screen'}{'wait_any_key'} ) {
                        add_build_feature( $ctx, "LOADING_SCREEN_WAIT_ANY_KEY" );
                    }
                    next;
                }
                if ( $line =~ /^CUSTOM_CHARSET\s+(.*)$/ ) {
                    # ARG1=val1 ARG2=va2 ARG3=val3...
                    my $args = $1;
                    $ctx->{game_config}->{'custom_charset'} = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };
                    if ( not defined( $ctx->{game_config}->{'custom_charset'}{'file'} ) ) {
                        die "CUSTOM_CHARSET: $file, line $current_line: FILE must be specified\n";
                    }
                    if ( defined( $ctx->{game_config}->{'custom_charset'}{'range'} ) ) {
                        my $range = $ctx->{game_config}->{'custom_charset'}{'range'};
                        if ( $range !~ m/^\d+\-\d+$/ ) {
                            die "CUSTOM_CHARSET: $file, line $current_line: RANGE option must be integers MM-NN\n";
                        }
                        # the file's first glyph is char 32, and the engine
                        # registers chars as 8-bit tile codes (#283)
                        my ( $min, $max ) = split( /-/, $range );
                        if ( ( $min < 32 ) or ( $min > $max ) or ( $max > 255 ) ) {
                            die "CUSTOM_CHARSET: $file, line $current_line: invalid RANGE '$range', it must be MIN-MAX with 32 <= MIN <= MAX <= 255\n";
                        }
                    }
                    add_build_feature( $ctx, "CUSTOM_CHARSET" );
                    next;
                }
                if ( $line =~ /^BINARY_DATA\s+(.*)$/ ) {
                    # ARG1=val1 ARG2=va2 ARG3=val3...
                    my $args = $1;
                    my $blob_info = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };
                    if ( not defined( $blob_info->{'file'} ) ) {
                        die "BINARY_DATA: $file, line $current_line: FILE must be specified\n";
                    }
                    if ( not defined( $blob_info->{'symbol'} ) ) {
                        die "BINARY_DATA: $file, line $current_line: SYMBOL must be specified\n";
                    }
                    if ( defined( $blob_info->{'compress'} ) ) {
                        if ( $blob_info->{'compress'} !~ m/^[01]$/ ) {
                            die "BINARY_DATA: $file, line $current_line: COMPRESS option must be 0 or 1\n";
                        }
                    }
                    if ( not defined( $blob_info->{'codeset'} ) ) {
                        $blob_info->{'codeset'} = 'home';
                    }
                    # same range as GAME_FUNCTION and CRUMB_TYPE CODESET
                    my $codeset = $blob_info->{'codeset'};
                    if ( ( $codeset ne 'home' ) and
                        ( ( $codeset !~ m/^\d+$/ ) or ( $codeset > ( scalar( @{ $ctx->{codeset_valid_banks} } ) - 1 ) ) ) ) {
                        warn sprintf( "BINARY_DATA: $file, line $current_line: SYMBOL '%s': invalid CODESET '%s', it must be 'home' or in range 0..%d\n",
                            $blob_info->{'symbol'}, $codeset, scalar( @{ $ctx->{codeset_valid_banks} } ) - 1 );
                        $ctx->{input_errors}++;
                    }
                    $blob_info->{'codeset'} = normalise_codeset( $codeset );
                    # there can be more than one instance of BINARY_DATA for
                    # different pieces of data
                    push @{ $ctx->{game_config}->{'binary_data'} }, $blob_info;
                    next;
                }
                if ( $line =~ /^CRUMB_TYPE\s+(\w.*)$/ ) {
                    # ARG1=val1 ARG2=va2 ARG3=val3...
                    my $args = $1;
                    my $item = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };

                    # check mandatory fields
                    if ( not defined( $item->{'name'} ) ) {
                        die "CRUMB_TYPE: $file, line $current_line: NAME field is mandatory\n";
                    }

                    if ( not defined( $item->{'btile'} ) ) {
                        die "CRUMB_TYPE:  $file, line $current_line: BTILE field is mandatory\n";
                    }

                    # if an action_function is defined, do some checks
                    if ( defined( $item->{'action_function' } ) ) {

                        my $action_function = {
                            name	=> $item->{'action_function' },
                            codeset	=> ( $item->{'codeset'} // 'home' ),
                            type	=> 'crumb_action',
                        };

                        # check that codeset is a valid value
                        # ('home' or digits in range, as for BINARY_DATA; #296)
                        if ( ( $action_function->{'codeset'} ne 'home' ) and
                            ( ( $action_function->{'codeset'} !~ m/^\d+$/ ) or ( $action_function->{'codeset'} > ( scalar( @{ $ctx->{codeset_valid_banks} } ) - 1 ) ) ) ) {
                            die sprintf( "CRUMB_TYPE: $file, line $current_line: invalid CODESET '%s', it must be 'home' or in range 0..%d\n",
                                $action_function->{'codeset'}, scalar( @{ $ctx->{codeset_valid_banks} } ) - 1 );
                        }
                        $action_function->{'codeset'} = normalise_codeset( $action_function->{'codeset'} );

                        # add the needed codeset-related fields.  if a function has
                        # no codeset directive, it goes to the 'home' codeset
                        my $codeset = $action_function->{'codeset'};
                        if ( not defined( $ctx->{codeset_functions_by_codeset}{ $codeset } ) ) {
                            $ctx->{codeset_functions_by_codeset}{ $codeset } = [];
                        }
                        $action_function->{'local_index'} = scalar( @{ $ctx->{codeset_functions_by_codeset}{ $codeset } } );

                        # add the function to the codeset lists
                        push @{ $ctx->{all_codeset_functions} }, $action_function;
                        push @{ $ctx->{codeset_functions_by_codeset}{ $codeset } }, $action_function;

                        # adjust build feature
                        if ( $codeset ne 'home' ) {
                            add_build_feature( $ctx, 'CODESETS' );
                        }
                    }

                    # if an inventory mask is defined keep it, otherwise set it to 0
                    if ( not defined( $item->{'required_items'} ) ) {
                        $item->{'required_items'} = 0;
                    }

                    check_name_is_new( $ctx, 'CRUMB_TYPE', $ctx->{crumb_type_name_to_index}, $item->{'name'}, $file, $current_line );

                    # add the crumb type to the global list
                    my $index = scalar( @{ $ctx->{all_crumb_types} } );
                    push @{ $ctx->{all_crumb_types} }, $item;
                    $ctx->{crumb_type_name_to_index}{ $item->{'name'} } = $index;
                    next;	# $line
                }
                if ( $line =~ /^TRACKER\s+(\w.*)$/ ) {
                    # ARG1=val1 ARG2=va2 ARG3=val3...
                    my $args = $1;
                    my $item = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };

                    if ( not defined( $ctx->{game_config}->{'tracker'} ) ) {
                        $ctx->{game_config}->{'tracker'} = $item;
                    } else {
                        $ctx->{game_config}->{'tracker'} = { %{ $ctx->{game_config}->{'tracker'} }, %$item };
                    }

                    add_build_feature( $ctx, 'TRACKER' );
                    ( defined( $item->{'type'} ) and grep { $item->{'type'} eq $_ } @{ $ctx->{valid_trackers} } ) or
                        die "TRACKER: TYPE is mandatory, must be one of ".join(",",@{ $ctx->{valid_trackers} })."\n";
                    add_build_feature( $ctx, 'TRACKER_'.uc( $item->{'type'} ) );

                    if ( ( lc( $item->{'type'} ) eq 'vortex2' ) and
                        ( defined( $item->{'fx_channel'} ) or defined( $item->{'fx_volume'} ) ) ) {
                        die "TRACKER: tracker type vortex2 does not support Sound FX\n";
                    }

                    if ( defined( $item->{'fx_channel'} ) ) {
                        if ( not grep { $_ == $item->{'fx_channel'} } ( 0, 1, 2 ) ) {
                            die "TRACKER: $file, line $current_line: FX_CHANNEL can only be 0, 1 or 2\n";
                        }
                        add_build_feature( $ctx, 'TRACKER_SOUNDFX' );
                        if ( defined( $item->{'fx_volume'} ) ) {
                            if ( not grep { $_ == $item->{'fx_volume'} } ( 0 .. 16 ) ) {
                                die "TRACKER: $file, line $current_line: FX_VOLUME must be in range 0-16\n";
                            }
                        } else {
                            # fx_volume is always defined
                            $item->{'fx_volume'} = 16;	# default value
                        }
                    }
                    next;
                }
                if ( $line =~ /^TRACKER_SONG\s+(\w.*)$/ ) {
                    # ARG1=val1 ARG2=va2 ARG3=val3...
                    my $args = $1;
                    my $item = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };
                    if ( not defined( $item->{'name'} ) ) {
                        die "TRACKER_SONG: $file, line $current_line: missing NAME argument\n";
                    }
                    if ( not defined( $item->{'file'} ) ) {
                        die "TRACKER_SONG: $file, line $current_line: missing FILE argument\n";
                    }
                    if ( defined( $item->{'address'} ) ) {
                        # packed song (#517); Validate.pm checks where it can be used
                        $item->{'address'} = optional_hex_decode( $item->{'address'} );
                        if ( $item->{'address'} !~ /^\d+$/ or $item->{'address'} > 65535 ) {
                            die "TRACKER_SONG: $file, line $current_line: ADDRESS must be a number in range 0-65535 (0xNNNN for hexadecimal)\n";
                        }
                        add_build_feature( $ctx, 'TRACKER_PACKED_SONGS' );
                    }
                    check_name_is_new( $ctx, 'TRACKER_SONG', $ctx->{game_config}->{'tracker'}{'song_index'} // {}, $item->{'name'}, $file, $current_line );
                    my $index = defined( $ctx->{game_config}->{'tracker'}{'songs'} ) ?
                        scalar( @{ $ctx->{game_config}->{'tracker'}{'songs'} } ) : 0;
                    $item->{'song_index'} = $index;
                    push @{ $ctx->{game_config}->{'tracker'}{'songs'} }, $item;
                    $ctx->{game_config}->{'tracker'}{'song_index'}{ $item->{'name'} } = $index;
                    next;
                }
                if ( $line =~ /^TRACKER_FXTABLE\s+(\w.*)$/ ) {
                    # ARG1=val1 ARG2=va2 ARG3=val3...
                    my $args = $1;
                    my $item = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };
                    if ( not defined( $item->{'file'} ) ) {
                        die "TRACKER_FXTABLE: $file, line $current_line: missing FILE argument\n";
                    }
                    $ctx->{game_config}->{'tracker'}{'fxtable'} = $item;
                    next;
                }
                if ( $line =~ /^COLOR\s+(\w.*)$/ ) {
                    # ARG1=val1 ARG2=va2 ARG3=val3...
                    my $args = $1;
                    my $item = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };
                    if ( not defined( $item->{'mode'} ) ) {
                        die "COLOR: $file, line $current_line: missing MODE argument\n";
                    }
                    # A1-7: resolve generic FG_/BG_ tokens in the
                    # GAMEAREA_ATTR value to their ZX form. Legacy
                    # INK_*/PAPER_*/BRIGHT/FLASH spellings pass through
                    # byte-identically.
                    if ( defined( $item->{'gamearea_attr'} ) ) {
                        $item->{'gamearea_attr'} = resolve_color_tokens( $item->{'gamearea_attr'} );
                    }
                    $ctx->{game_config}->{'color'} = $item;
                    next;
                }
                if ( $line =~ /^CUSTOM_STATE_DATA\s+(\w.*)$/ ) {
                    # ARG1=val1 ARG2=va2 ARG3=val3...
                    my $args = $1;
                    my $item = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };
                    if ( not defined( $item->{'size'} ) ) {
                        die "CUSTOM_STATE_DATA: $file, line $current_line: missing SIZE argument\n";
                    }
                    $ctx->{game_config}->{'custom_state_data'} = $item;
                    add_build_feature( $ctx, 'CUSTOM_STATE_DATA' );
                    next;
                }
                if ( $line =~ /^SINGLE_USE_BLOB\s+(.*)$/ ) {
                    # ARG1=val1 ARG2=va2 ARG3=val3...
                    my $args = $1;
                    my $item = {
                        map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                        split( /\s+/, $args )
                    };
                    if ( not defined( $item->{'name'} ) ) {
                        die "SINGLE_USE_BLOB: $file, line $current_line: missing NAME argument\n";
                    }
                    if ( $item->{'name'} !~ /^[A-Za-z0-9_]+$/ ) {
                        die "SINGLE_USE_BLOB: $file, line $current_line: invalid NAME '$item->{'name'}', only letters, digits and '_' are allowed\n";
                    }
                    if ( not defined( $item->{'load_address'} ) ) {
                        die "SINGLE_USE_BLOB: $file, line $current_line: missing LOAD_ADDRESS argument\n";
                    }
                    push @{ $ctx->{game_config}->{'single_use_blobs'} }, $item;
                    add_build_feature( $ctx, 'SINGLE_USE_BLOB' );
                    next;
                }
                # A1-7: BEGIN_CPC_COLOR_MAP ... END_CPC_COLOR_MAP block.
                # Per README §5.10 / §5.6, the block is platform-overlay-
                # scoped: ZX builds parse and silently drop it. Phase A5
                # CPC bring-up will consume the parsed map. OQ-A9
                # (canonical FG/BG → CPC firmware-colour mapping) must
                # be verified before CPC bring-up uses these values.
                if ( $line =~ /^BEGIN_CPC_COLOR_MAP$/ ) {
                    $state = 'CPC_COLOR_MAP';
                    $ctx->{game_config}->{'cpc_color_map'} ||= {};
                    next;
                }
                if ( $line =~ /^END_GAME_CONFIG$/ ) {
                    # A2-4: PATCH_GAME_CONFIG — every directive above is
                    # replace-by-key, so just clear the flag and return to
                    # NONE state. No push / register step in this section.
                    $game_config_patching = 0;
                    $state = 'NONE';
                    next;
                }
                die "Syntax error: $file, line $current_line: '$line' not recognized (GAME_CONFIG section)\n";

            } elsif ( $state eq 'CPC_COLOR_MAP' ) {
                # A1-7: each line maps one colour token (with or without
                # BRIGHT) to an explicit CPC firmware-colour number.
                # Format:  <COLOR_TOKEN>   FW=<n>
                # Unspecified tokens fall back to the canonical table
                # (README §5.10). ZX builds keep the map but never emit
                # it. CPC builds will consume it in Phase A5.
                if ( $line =~ /^END_CPC_COLOR_MAP$/ ) {
                    $state = 'GAME_CONFIG';
                    # A1-7: heads-up warning on ZX builds — the block is
                    # parsed and stored but never emitted to features.h /
                    # game_data.h on ZX. Authors usually want this in a
                    # CPC overlay's game_config/, not in shared .gdata.
                    my $platform = $ctx->{game_config}->{'platform'} // '';
                    if ( $platform =~ /^zx/ or $platform eq '' ) {
                        warn "CPC_COLOR_MAP: $file: block defined on a non-CPC build (platform=" .
                             ( $platform || '<unset>' ) .
                             "); parsed and dropped. Move it to a CPC overlay's game_config/ to take effect.\n";
                    }
                    next;
                }
                if ( $line =~ /^(\w+)\s+FW=(\d+)$/ ) {
                    my ( $tok, $fw ) = ( uc( $1 ), $2 + 0 );
                    is_color_map_key( $tok ) or
                        die "CPC_COLOR_MAP: $file, line $current_line: $tok is not a ZX colour (BLACK, BLUE, RED, MAGENTA, GREEN, CYAN, YELLOW, WHITE, with or without BRIGHT_)\n";
                    if ( $fw < 0 or $fw > 26 ) {
                        die "CPC_COLOR_MAP: $file, line $current_line: FW must be a CPC firmware-colour number 0..26 (got $fw)\n";
                    }
                    $ctx->{game_config}->{'cpc_color_map'}{ $tok } = $fw;
                    next;
                }
                die "Syntax error: $file, line $current_line: '$line' not recognized (CPC_COLOR_MAP section)\n";

            } elsif ( $state eq 'RULE' ) {
                if ( $line =~ /^SCREEN\s+(\w+)$/ ) {
                    # if screen is __EVENTS__ then this rule goes into the game events rule table
                    $cur_rule->{'screen'} = $1;
                    next;
                }
                if ( $line =~ /^WHEN\s+(\w+)$/ ) {
                    # the WHEN clause is ignored if screen is __EVENTS__
                    $cur_rule->{'when'} = lc( $1 );
                    next;
                }
                if ( $line =~ /^CHECK\s+(.+)$/ ) {
                    push @{$cur_rule->{'check'}}, $1;
                    check_flow_rule_name_is_known( $ctx, 'CHECK', $1, $file, $current_line );
                    next;
                }
                if ( $line =~ /^DO\s+(.+)$/ ) {
                    my $do = $1;
                    push @{$cur_rule->{'do'}}, $do;
                    check_flow_rule_name_is_known( $ctx, 'DO', $do, $file, $current_line );
                    # #441: each CPC_SET_INK and where it is, for the pen
                    # range of the CPC_MODE (Validate.pm), known at the end
                    my ( $name, $args ) = split( /\s+/, $do, 2 );
                    push @{ $ctx->{cpc_set_ink_actions} }, [ $args // '', "$file, line $current_line" ]
                        if $name eq 'CPC_SET_INK';
                    next;
                }
                if ( $line =~ /^END_RULE$/ ) {
                    # validate rule before deduplicating it
                    validate_and_compile_rule( $ctx, $cur_rule );

                    # we must delete WHEN and SCREEN for deduplicating rules,
                    # but we must keep them for properly storing the rule
                    my $when = $cur_rule->{'when'} || '<undefined>';
                    delete $cur_rule->{'when'};
                    my $screen = $cur_rule->{'screen'};
                    delete $cur_rule->{'screen'};

                    # find an identical rule if it exists
                    my $found = find_existing_rule_index( $ctx, $cur_rule );
                    my $index;
                    # use it if found, otherwise add the new one to the global rule list
                    if ( defined( $found ) ) {
                        $index = $found;
                    } else {
                        $index = scalar( @{ $ctx->{all_rules} } );
                        push @{ $ctx->{all_rules} }, $cur_rule;
                    }

                    # add the rule index to the proper screen rule table, or the events rule table
                    if ( $screen eq '__EVENTS__' ) {
                        push @{ $ctx->{game_events_rule_table} }, $index;
                    } else {
                        push @{ $ctx->{all_screens}[ $ctx->{screen_name_to_index}{ $screen } ]{'rules'}{ $when } }, $index;
                    }

                    # clean up for next rule
                    $cur_rule = undef;
                    $state = 'NONE';
                    next;
                }
                die "Syntax error: $file, line $current_line: '$line' not recognized (RULE section)\n";

            } else {
                die "Unknown state '$state'\n";
            }
        }

        # close input file
        close GDATA;

        # a block must be closed in the same file where it was opened
        if ( $state ne 'NONE' ) {
            warn "$state: $file, line $block_line: $block_begin without END_$state\n";
            $ctx->{input_errors}++;
            $state = 'NONE';
            $screen_patching = 0;
            $btile_patching = 0;
            $sprite_patching = 0;
            $hero_patching = 0;
            $game_config_patching = 0;
        } elsif ( defined( $pending_split_lines ) ) {
            # and so must a '\' continuation (inside a block, the error above covers it)
            warn "Syntax error: $file, line $pending_line: '\\' line continuation at the end of the file\n";
            $ctx->{input_errors}++;
        }
        $pending_split_lines = undef;

        # do accounting and show progress
        $num_files_read++;
        if ( not ( $num_files_read % 159 ) ) {
            printf "\rGDATA files read: %d/%d", $num_files_read, $num_files;
        }
    }	# end foreach my $file
    printf "\rGDATA files read: %d/%d\n", $num_files_read, $num_files;
}

1;
