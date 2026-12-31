package RAGE::Datagen::Btiles;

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
## RAGE::Datagen::Btiles — BTile validation/compilation and C emission for
## datagen (Task 6, Stage 2 extraction).  Moved verbatim from tools/datagen.pl;
## the shared globals live in the RAGE::Datagen::Context object ($ctx), threaded
## in as the first positional arg of each sub and reached as $ctx->{all_btiles},
## $ctx->{dataset_dependency}, $ctx->{btile_name_to_index},
## $ctx->{conditional_build_features}, $ctx->{h_game_data_lines} and the
## per-dataset C emit accumulator $ctx->{c_dataset_lines}; the sibling helper is
## imported (pixels_to_byte from Util), and the callbacks that stay in
## datagen.pl — asset_backend() (shared with the Sprite emitter, threaded $ctx),
## btile_deduplicate_arena_best() and overlap_lists() (loaded into main:: by
## RAGE::BTileUtils, which has no package declaration) — are called as
## main::asset_backend($ctx), main::btile_deduplicate_arena_best() and
## main::overlap_lists().
##
################################################################################

use strict;
use warnings;
use utf8;

use RAGE::Datagen::Util qw( check_sequence_frames pixels_to_byte optional_hex_decode );
use RAGE::Datagen::BuildFeatures qw( is_build_feature_enabled get_gfx_backend );

use Exporter 'import';
our @EXPORT_OK = qw( validate_and_compile_btile generate_btiles place_shared_btile_cells report_packing );

sub validate_and_compile_btile {
    my $ctx = shift;
    my $tile = shift;

    # FRAMES is not mandatory for BTILEs
    if ( not defined( $tile->{'frames'} ) ) {
        $tile->{'frames'} = 1;
    }

    defined( $tile->{'name'} ) or
        die "Btile has no NAME\n";
    defined( $tile->{'rows'} ) or
        die "Btile '$tile->{name}' has no ROWS\n";
    defined( $tile->{'cols'} ) or
        die "Btile '$tile->{name}' has no COLS\n";

    # #440: a BTile with CPC_PNG_DATA art may leave out its ZX art (PIXELS,
    # ATTR), which CPC_MODE 1, 1_IMASK, 0 and 0_IMASK do not draw; whether
    # the game draws it is known when all the files are read
    # (check_zx_art_is_given, Validate.pm)
    my $png_only = defined( $tile->{'cpc_png'} );
    defined( $tile->{'pixels'} ) or $png_only or
        die "Btile '$tile->{name}' has no PIXELS\n";
    defined( $tile->{'attr'} ) or defined( $tile->{'png_attr'} ) or $png_only or
        die "Btile '$tile->{name}' has no ATTR or PNG_ATTRS\n";
    my $num_attrs = $tile->{'rows'} * $tile->{'cols'} * $tile->{'frames'};
    if ( defined( $tile->{'attr'} ) ) {
        ( scalar( @{$tile->{'attr'}} ) == $num_attrs ) or
            die "Btile '$tile->{name}' should have $num_attrs ATTR elements\n";
    } elsif ( defined( $tile->{'png_attr'} ) ) {
        ( scalar( @{$tile->{'png_attr'}} ) == $num_attrs ) or
            die "Btile '$tile->{name}' should have $num_attrs elements in PNG_ATTR\n";
    }
    ( not defined( $tile->{'pixels'} ) or scalar( @{$tile->{'pixels'}} ) == $tile->{'rows'} * 8 * $tile->{'frames'} ) or
        die "Btile '$tile->{name}' should have ".( $tile->{'rows'} * 8 * $tile->{'frames'} )." PIXELS elements\n";
    foreach my $p ( @{ $tile->{'pixels'} // [] } ) {
        ( length( $p ) == $tile->{'cols'} * 2 * 8 ) or
            die "Btile '$tile->{name}': PIXELS lines should be of length ".( $tile->{'cols'} * 2 * 8 )." (COLS x 16), not ".length( $p )."\n";
    }

    # compile pixel string data to numeric data for output
    my $cur_row = 0;
    my $byte_count = 0;
    foreach my $p ( @{ $tile->{'pixels'} // [] } ) {
        my @parts = unpack("(A16)*", $p );
        my $cur_col = 0;
        foreach my $b ( @parts ) {
            push @{$tile->{'pixel_bytes'}[ $cur_row * $tile->{'cols'} + $cur_col++ ] },
                pixels_to_byte( $b );
            if ( not ( ++$byte_count % ( 8 * $tile->{'cols'} ) ) ) { $cur_row++; }
        }
    }

    # compile animation sequences
    foreach my $seq ( @{ $tile->{'sequences'} } ) {
        $seq->{'frame_list'} = [ split( /,/, $seq->{'frames'} ) ];
        check_sequence_frames( $seq, $tile->{'frames'} );
    }
}

# the lowest address of the data of the sprite library on the ZX 128
# (tools/check-zx-map.pl checks the block against the one in main.map)
my %ZX128_SPRITE_DATA = ( jsp => 0xE840, sp1 => 0xD1ED );

# SHARED_BTILE_CELLS ENABLED=1 (#516): where the block of BTile cells shared by the
# datasets goes, if there are any.  On the ZX 128, just below the data of the
# sprite library.  On cpc-banked, just above the stack (and not below 0x0100:
# JSP takes a cell there as the number of a tile), and the dataset buffer goes
# after it.  The Makefiles read the addresses in game_data.h
# (generate_configuration_values)
sub place_shared_btile_cells {
    my $ctx = shift;
    my $shared = $ctx->{game_config}->{'shared_btile_cells'};
    return if not $shared or not $shared->{'enabled'};

    my $is_cpc = is_build_feature_enabled( $ctx, 'PLATFORM_CPC_BANKED' );
    if ( $is_cpc ) {
        my $stack_top = optional_hex_decode( $ctx->{cfg}->{'memory_map'}{'cpc-banked'}{'stack_top'} );
        $ctx->{shared_btile_cells_base} = $stack_top > 0x0100 ? $stack_top : 0x0100;
    } elsif ( is_build_feature_enabled( $ctx, 'PLATFORM_ZX128' ) ) {
        $ctx->{shared_btile_cells_base} = $ZX128_SPRITE_DATA{ get_gfx_backend( $ctx ) } - $shared->{'size'};
    } else {
        return;
    }
    $ctx->{shared_btile_cells_size} = $shared->{'size'};

    if ( not %{ shared_btile_cells( $ctx ) } ) {
        $ctx->{shared_btile_cells_size} = 0;
    } elsif ( $is_cpc ) {
        my $end = $ctx->{shared_btile_cells_base} + $shared->{'size'};
        $ctx->{dataset_base_address} = $end if $ctx->{dataset_base_address} < $end;
    }
}

# the block of BTile cells shared by the datasets (#516), when it has a place
# (place_shared_btile_cells): the cells that more than one dataset (not
# home) uses, those of the most datasets first, until the block is full.  They
# overlap in it as in an arena.  The boot stage (cpc-banked) or
# init_datasets() (zx128) copies it to its address, where it stays, and the BTiles of the datasets point to it.  Returns the
# address of each cell in it (by its bytes, joined with commas), and leaves the
# block in shared_btile_cells.bin (no file if it is empty)
sub shared_btile_cells {
    my $ctx = shift;
    return {} if not $ctx->{shared_btile_cells_size};
    return $ctx->{shared_btile_cells} if defined( $ctx->{shared_btile_cells} );

    my ( %datasets, %uses );	# of each cell
    foreach my $dataset ( grep { $_ ne 'home' } keys %{ $ctx->{dataset_dependency} } ) {
        my %seen;
        foreach my $tile ( map { $ctx->{all_btiles}[ $_ ] } @{ $ctx->{dataset_dependency}{ $dataset }{'btiles'} } ) {
            foreach my $cell ( map { join( ',', @$_ ) } @{ main::asset_backend( $ctx )->btile_cell_bytes( $tile ) } ) {
                $uses{ $cell }++;
                $datasets{ $cell }++ if not $seen{ $cell }++;
            }
        }
    }
    my @shared = grep { $datasets{ $_ } > 1 }
        sort { $datasets{ $b } <=> $datasets{ $a } || $uses{ $b } <=> $uses{ $a } || $a cmp $b } keys %datasets;
    my $bpc = main::asset_backend( $ctx )->bytes_per_cell();
    # the cells of the block are overlapped too: first as many as fit without
    # that, then one more while the overlapped block is not over the size
    my $overlap = sub {
        my @cells = @shared[ 0 .. $_[0] - 1 ];
        return main::btile_deduplicate_arena_best( [ map { $_ * $bpc } 0 .. $#cells ], [ map { split( /,/ ) } @cells ], $bpc, 'Greedy', 'Jigsaw' );
    };
    my $num_cells = int( $ctx->{shared_btile_cells_size} / $bpc );
    $num_cells = scalar( @shared ) if $num_cells > scalar( @shared );
    my ( $offsets, $block, @packing ) = $overlap->( $num_cells );
    while ( $num_cells < scalar( @shared ) ) {
        my ( $new_offsets, $new_block, @new_packing ) = $overlap->( $num_cells + 1 );
        last if scalar( @$new_block ) > $ctx->{shared_btile_cells_size};
        ( $offsets, $block, @packing ) = ( $new_offsets, $new_block, @new_packing );
        $num_cells++;
    }

    if ( $num_cells ) {
        $ctx->{packing}{'the shared cells'} = \@packing;
        my $file = "$ctx->{build_dir}/generated/shared_btile_cells.bin";
        open( my $bin, '>:raw', $file ) or
            die "Could not write to $file\n";
        print $bin pack( 'C*', @$block );
        close $bin;
    }
    $ctx->{shared_btile_cells} = { map { $shared[ $_ ] => $ctx->{shared_btile_cells_base} + $offsets->[ $_ ] } 0 .. $num_cells - 1 };
    return $ctx->{shared_btile_cells};
}

sub generate_btiles {
    my $ctx = shift;
    my $dataset = shift;

    # generate the list of dataset btiles, return immediately if empty
    my @dataset_btiles = map { $ctx->{all_btiles}[ $_ ] } @{ $ctx->{dataset_dependency}{ $dataset }{'btiles'} };
    return if not scalar( @dataset_btiles );

    push @{ $ctx->{h_game_data_lines} }, <<EOF_TILES_H

////////////////////////////
// Big Tile definitions
////////////////////////////

EOF_TILES_H
;

    push @{ $ctx->{c_dataset_lines}->{ $dataset } }, <<EOF_TILES

////////////////////////////
// Big Tile definitions
////////////////////////////

EOF_TILES
;


    # generate the tiles

    my $animated_btiles = $ctx->{conditional_build_features}{'ANIMATED_BTILES'} || 0;

    my $gamearea_color_full = $ctx->{conditional_build_features}{'GAMEAREA_COLOR_FULL'} || 0;

    # All btiles carry inline pixel_bytes.  (R10 retired the CPC full-colour
    # extern path, where pixel bytes lived in a cpctelera-generated .c/.h.)
    my @inline_btiles = @dataset_btiles;

    # Task 5: the platform asset backend owns the per-cell byte format and size.
    # Recompute pixel_bytes here (generation time, when PLATFORM is fully known)
    # so the cell bytes are the platform's: ZX = 8-byte 1bpp (byte-identical to
    # the parse-time compile); CPC mode 1 = 16-byte mode-1 pixel-cells (CPCGfx).
    my $bpc = main::asset_backend( $ctx )->bytes_per_cell();
    foreach my $tile ( @inline_btiles ) {
        $tile->{'pixel_bytes'} = main::asset_backend( $ctx )->btile_cell_bytes( $tile );
    }

    # generate the offsets and byte arena for INLINE btiles only.  Cells are
    # $bpc bytes (8 on ZX and CPC mode 1 mono, 16 on CPC mode 1), and the
    # dedupe works on cells of that size.  The cells in the block shared by
    # the datasets (#516) are not in the arena
    my $shared = ( $dataset eq 'home' ? {} : shared_btile_cells( $ctx ) );
    my @shared_cells;		# the address of each cell in the block, or undef
    my @orig_cell_offsets;
    my @orig_byte_arena;
    foreach my $cell ( map { @{ $_->{'pixel_bytes'} } } @inline_btiles ) {
        push @shared_cells, $shared->{ join( ',', @$cell ) };
        next if defined( $shared_cells[ -1 ] );
        push @orig_cell_offsets, scalar( @orig_byte_arena );
        push @orig_byte_arena, @$cell;
    }

    # deduplication and arena output — only needed when there are inline tiles
    # with cells out of the shared block
    my @cell_offsets;
    if ( @orig_byte_arena ) {
        my ( $new_cell_offsets, $new_arena, @packing ) = main::btile_deduplicate_arena_best( \@orig_cell_offsets, \@orig_byte_arena, $bpc );
        $ctx->{packing}{ $dataset eq 'home' ? 'the BTILEs in the program' : "dataset_$dataset" } = \@packing;
        @cell_offsets = @$new_cell_offsets;
        my @byte_arena = @$new_arena;

        # generate the code for the arena (offsets will be used later)
        push @{ $ctx->{c_dataset_lines}->{ $dataset } }, "// Dataset BTILE byte arena\n";
        push @{ $ctx->{c_dataset_lines}->{ $dataset } }, sprintf( "uint8_t all_dataset_btile_data[ %d ] = {\n", scalar( @byte_arena ) );
        my @bytes = @byte_arena;	# splice (below) is destructive!
        while ( @bytes ) {		# output the arena in 16-byte chunks
            push @{ $ctx->{c_dataset_lines}->{ $dataset } }, "\t" . join('', map { sprintf( '0x%02x,', $_ ) } splice( @bytes, 0, 16 ) ) . "\n";
        }
        push @{ $ctx->{c_dataset_lines}->{ $dataset } }, "};\n";
    }

    # the C pointer to each cell, in the arena or in the shared block
    my @cell_pointers = map { defined( $_ ) ? sprintf( "(uint8_t *) 0x%04x", $_ ) :
        sprintf( "&all_dataset_btile_data[ %d ]", shift( @cell_offsets ) ) } @shared_cells;

    # the pointers of each frame of each btile, a row at a time.  They all go in
    # one array, overlapped: a frame that has the pointers of a part of
    # another one, or that starts with the last ones of another, shares them
    my @frame_pointers;
    foreach my $tile ( @dataset_btiles ) {
        my @tile_pointers = splice( @cell_pointers, 0, scalar( @{ $tile->{'pixel_bytes'} } ) );
        my $num_cells = scalar( @tile_pointers ) / $tile->{'frames'};
        push @frame_pointers, [ splice( @tile_pointers, 0, $num_cells ) ] foreach 1 .. $tile->{'frames'};
    }
    my ( $frame_offsets, $pointers ) = main::overlap_lists( \@frame_pointers );
    $ctx->{btile_pointers}{'shared'} += scalar( @$pointers );
    $ctx->{btile_pointers}{'alone'} += scalar( @$_ ) foreach @frame_pointers;

    push @{ $ctx->{c_dataset_lines}->{ $dataset } }, "\n// Pointers to the cells of the BTILEs.  Each BTILE says below where its own are\n";
    push @{ $ctx->{c_dataset_lines}->{ $dataset } }, sprintf( "uint8_t *btile_tiles[ %d ] = {\n", scalar( @$pointers ) );
    push @{ $ctx->{c_dataset_lines}->{ $dataset } }, map { "\t$pointers->[ $_ ],\t// $_\n" } 0 .. $#$pointers;
    push @{ $ctx->{c_dataset_lines}->{ $dataset } }, "};\n";

    # generate btile data structs (frame arrays, attr arrays, sequence arrays)
    # btiles always have 'frames' == 1, or the number of frames if specified
    my %tiles;		# the C pointer to the pointers of each frame of each btile
    foreach my $tile ( @dataset_btiles ) {

        push @{ $ctx->{c_dataset_lines}->{ $dataset } }, sprintf( "\n// Start of Big tile '%s'\n\n", $tile->{'name'} );

        # Inline BTile — frame tiles reference the shared arena.
        foreach my $frame ( 0 .. ( $tile->{'frames'} - 1 ) ) {
            my $offset = shift( @$frame_offsets );
            $tiles{ $tile->{'name'} }[ $frame ] = "&btile_tiles[ $offset ]";
            push @{ $ctx->{c_dataset_lines}->{ $dataset } }, sprintf( "// Frame %d: pointers %d to %d of btile_tiles\n",
                $frame,
                $offset,
                $offset + scalar( @{ shift( @frame_pointers ) } ) - 1 );
        }

        # manually specified attrs have preference over PNG ones
        # warning: this list will be destroyed by splice calls later!
        # attrs are not output when in monochrome mode
        # (#440: a BTile with CPC art only has no ATTR; a CPC draws none, 0s)
        if ( $gamearea_color_full ) {
            my @attrs = @{ $tile->{'attr'} || $tile->{'png_attr'} || [ ( 0 ) x ( $tile->{'rows'} * $tile->{'cols'} * $tile->{'frames'} ) ] };
            foreach my $frame ( 0 .. ( $tile->{'frames'} - 1 ) ) {
                my @frame_attrs = splice( @attrs, 0, $tile->{'rows'} * $tile->{'cols'} );
                push @{ $ctx->{c_dataset_lines}->{ $dataset } }, sprintf( "uint8_t btile_%s_frame_%d_attrs[ %d ] = {\n\t%s\n};\n",
                    $tile->{'name'},
                    $frame,
                    scalar( @frame_attrs ),
                    join( ",\n\t", @frame_attrs ) );
            }
        }

        # if using ANIMATED_BTILES, frame and sequence tables for the btile have to be output
        if ( $animated_btiles ) {

            # output frame table
            # attrs are not output when in monochrome mode
            if ( $gamearea_color_full ) {
                push @{ $ctx->{c_dataset_lines}->{ $dataset } },
                    sprintf( "struct btile_frame_s btile_%s_frames[ %d ] = {\n\t%s\n};\n\n",
                        $tile->{'name'},
                        $tile->{'frames'},
                        join( ",\n\t", map {
                                sprintf( "{ .tiles = %s, .attrs = &btile_%s_frame_%d_attrs[0] }",
                                    $tiles{ $tile->{'name'} }[ $_ ],
                                    $tile->{'name'}, $_,
                                )
                            } ( 0 .. ( $tile->{'frames'} - 1 ) ) ),
                    );
            } else {
                push @{ $ctx->{c_dataset_lines}->{ $dataset } },
                    sprintf( "struct btile_frame_s btile_%s_frames[ %d ] = {\n\t%s\n};\n\n",
                        $tile->{'name'},
                        $tile->{'frames'},
                        join( ",\n\t", map {
                                sprintf( "{ .tiles = %s }",
                                    $tiles{ $tile->{'name'} }[ $_ ],
                                )
                            } ( 0 .. ( $tile->{'frames'} - 1 ) ) ),
                    );
            }

            # output sequence table
            # first output each sequence
            foreach my $seq ( @{ $tile->{'sequences' } } ) {
                push @{ $ctx->{c_dataset_lines}->{ $dataset } },
                    sprintf( "uint8_t btile_%s_sequence_%s_frame_numbers[ %d ] = { %s };\n",
                        $tile->{'name'},
                        $seq->{'name'},
                        scalar( @{ $seq->{'frame_list'} } ),
                        join( ',', @{ $seq->{'frame_list'} } ),
                    );
            }

            # now the table of sequences itself
            if ( scalar( @{ $tile->{'sequences'} } ) ) {
                push @{ $ctx->{c_dataset_lines}->{ $dataset } },
                    sprintf( "struct animation_sequence_s btile_%s_sequences[ %d ] = {\n\t%s\n};\n\n",
                        $tile->{'name'},
                        scalar( @{ $tile->{'sequences'} } ),
                        join( ",\n\t", map {
                                sprintf( "{ .num_frames = %d, .frame_numbers = &btile_%s_sequence_%s_frame_numbers[0] }",
                                    scalar( @{ $_->{'frame_list'} } ),
                                    $tile->{'name'},
                                    $_->{'name'},
                                );
                            } ( @{ $tile->{'sequences'} } )
                        ),
                    );
            }
        }

        # output auxiliary definitions
        if ( $dataset eq 'home' ) {
            push @{ $ctx->{h_game_data_lines} }, sprintf( "#define BTILE_%s\t( &home_assets->all_btiles[ %d ] )\n",
                uc( $tile->{'name'} ),
                $ctx->{dataset_dependency}{ $dataset }{'btile_global_to_dataset_index'}{ $ctx->{btile_name_to_index}{ $tile->{'name'} } },
            );
            push @{ $ctx->{h_game_data_lines} }, sprintf( "#define BTILE_ID_%s\t%d\n",
                uc( $tile->{'name'} ),
                $ctx->{dataset_dependency}{ $dataset }{'btile_global_to_dataset_index'}{ $ctx->{btile_name_to_index}{ $tile->{'name'} } },
            );
        # a btile also in the home dataset keeps the home definitions from
        # game_data.h, which the dataset source includes (D-57).  A dataset
        # source gets only BTILE_ID_<name>, its index in the dataset's own
        # table; no BTILE_<name> pointer: nothing in a dataset build uses one,
        # and home_assets would be the wrong table for a dataset index (#481)
        } elsif ( not exists( $ctx->{dataset_dependency}{'home'}{'btile_global_to_dataset_index'}{ $ctx->{btile_name_to_index}{ $tile->{'name'} } } ) ) {
            push @{ $ctx->{c_dataset_lines}->{ $dataset } }, sprintf( "#define BTILE_ID_%s\t%d\n",
                uc( $tile->{'name'} ),
                $ctx->{dataset_dependency}{ $dataset }{'btile_global_to_dataset_index'}{ $ctx->{btile_name_to_index}{ $tile->{'name'} } },
            );
        }

        push @{ $ctx->{c_dataset_lines}->{ $dataset } }, sprintf( "\n// End of Big tile '%s'\n\n", $tile->{'name'} );
    }

    # generate the global btile table for this dataset

    # the btile_s structures differ when using (or not) ANIMATED_BTILES
    push @{ $ctx->{c_dataset_lines}->{ $dataset } }, "// Dataset BTile table\n";
    push @{ $ctx->{c_dataset_lines}->{ $dataset } }, sprintf( "struct btile_s all_btiles[ %d ] = {\n", scalar( @dataset_btiles ) );
    foreach my $tile ( @dataset_btiles ) {
        if ( $animated_btiles ) {
            push @{ $ctx->{c_dataset_lines}->{ $dataset } },
                sprintf( "\t{ .num_rows = %d, .num_cols = %d, ",
                    $tile->{'rows'},
                    $tile->{'cols'}
                );
            push @{ $ctx->{c_dataset_lines}->{ $dataset } },
                sprintf( ".num_frames = %d, .frames = &btile_%s_frames[0], ",
                    $tile->{'frames'},
                    $tile->{'name'}
                );
            push @{ $ctx->{c_dataset_lines}->{ $dataset } },
                sprintf( ".num_sequences = %d, .sequences = %s },\n",
                    scalar( @{ $tile->{'sequences'} } ),
                    ( scalar( @{ $tile->{'sequences'} } ) ?
                        sprintf( "&btile_%s_sequences[0]", $tile->{'name'} ) :
                        'NULL'
                    )
                );
        } else {
            # when no ANIMATED_BTILES are used, the tiles and attrs pointers
            # are short-circuited to frame 0, which always exists

            # attrs are not output when in monochrome mode
            if ( $gamearea_color_full ) {
                push @{ $ctx->{c_dataset_lines}->{ $dataset } },
                    sprintf( "\t{ %d, %d, %s, &btile_%s_frame_0_attrs[0] },\n",
                        $tile->{'rows'},
                        $tile->{'cols'},
                        $tiles{ $tile->{'name'} }[ 0 ],
                        $tile->{'name'} );
            } else {
                push @{ $ctx->{c_dataset_lines}->{ $dataset } },
                    sprintf( "\t{ %d, %d, %s },\t// %s\n",
                        $tile->{'rows'},
                        $tile->{'cols'},
                        $tiles{ $tile->{'name'} }[ 0 ],
                        $tile->{'name'} );
            }
        }
    }
    push @{ $ctx->{c_dataset_lines}->{ $dataset } }, "};\n";
    push @{ $ctx->{c_dataset_lines}->{ $dataset } }, "// End of Dataset BTile table\n\n";


}

# says what each packing algorithm takes for the cells of each place of the game,
# and the one that was selected (doc/design/BTILE-DATA-DEDUPE.md), and in a last line
# those of all the game, that is left in generated/packing.txt for make mem, with
# what the pointers of the BTILEs take.
# $ctx->{packing} has, for each place: the bytes of each algorithm, the one
# selected and a note.  No algorithm: the cells are not packed there
sub report_packing {
    my $ctx = shift;
    my %packing = %{ $ctx->{packing} // {} };
    my $commas = sub { my $n = shift; 1 while $n =~ s/^(\d+)(\d{3})/$1,$2/; return $n };
    my %number = map { $_ => /(\d+)/ ? $1 : -1 } keys %packing;	# of the dataset

    my ( $total, %selected ) = ( 0 );
    foreach my $place ( sort { $number{ $a } <=> $number{ $b } or $a cmp $b } keys %packing ) {
        my ( $size, $algorithm, $note ) = @{ $packing{ $place } };
        if ( not $algorithm ) {
            print "  packing of $place: none, the cells are used where they are in the program\n";
            next;
        }
        printf "  packing of %s: %s bytes: %s selected%s\n", $place,
            join( ', ', map { "$_ " . $commas->( $size->{ $_ } ) } grep { defined( $size->{ $_ } ) } 'Iteration 2', 'Jigsaw', 'Greedy', 'Chain' ),
            $algorithm, $note // '';
        $total += $size->{ $algorithm };
        push @{ $selected{ $algorithm } }, $place;
    }

    my $file = "$ctx->{build_dir}/generated/packing.txt";
    unlink( $file );
    return if not %selected;
    my $line = sprintf( 'packing of the game: %s: %s bytes', join( '; ',
        map { my $n = grep { /^dataset_/ } @{ $selected{ $_ } };
            "$_ for " . join( ', ', ( grep { not /^dataset_/ } @{ $selected{ $_ } } ), $n ? "$n dataset" . ( $n > 1 ? 's' : '' ) : () ) }
        grep { $selected{ $_ } } 'Chain', 'Greedy', 'Jigsaw', 'Iteration 2' ), $commas->( $total ) );
    $line .= sprintf( "\npointers of the BTILEs: %s bytes without sharing them, %s shared",
        map { $commas->( 2 * $_ ) } @{ $ctx->{btile_pointers} }{ 'alone', 'shared' } ) if $ctx->{btile_pointers};
    print $line =~ s/^/  /gmr, "\n";
    open( my $out, '>', $file ) or
        die "Could not write to $file\n";
    print $out "$line\n";
    close $out;
}

1;
