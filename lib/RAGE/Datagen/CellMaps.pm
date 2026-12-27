package RAGE::Datagen::CellMaps;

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
## RAGE::Datagen::CellMaps — the cell maps (#530, SCREEN_STORE CELLMAP,
## doc/CELL-MAPS.md): the plain obstacles of each screen as a grid of
## cell numbers, and each different cell of the game stored once.
##
## Exported: split_cell_map_btiles (before the dataset dependencies: takes the
## placements of the grids out of the screens) and generate_cell_maps (the
## files in generated/cell_maps/, and their sizes in game_data.h).
##
################################################################################

use strict;
use warnings;
use utf8;

use File::Path qw( make_path );

use RAGE::Datagen::BuildFeatures qw( add_build_feature is_build_feature_enabled );
use RAGE::Datagen::FlowRules qw( find_existing_rule_index );

use Exporter 'import';
our @EXPORT_OK = qw( split_cell_map_btiles generate_cell_maps );

# the bits of a byte of the table, over the distance from the previous cell
use constant { CELL_HMIRROR => 0x20, CELL_VMIRROR => 0x40 };

# the grids have the attributes of the cells: on the ZX with COLOR MODE=FULL
sub has_attrs {
    my $ctx = shift;
    return ( is_build_feature_enabled( $ctx, 'GAMEAREA_COLOR_FULL' ) and
        ( $ctx->{game_config}{'platform'} // '' ) !~ /^cpc/ );
}

# the byte of an attribute written as in .gdata
sub attr_byte {
    my ( $attr, $btile ) = @_;
    my $colour = { map { ( qw( BLACK BLUE RED MAGENTA GREEN CYAN YELLOW WHITE ) )[ $_ ] => $_ } 0 .. 7 };
    my $byte = 0;
    foreach my $t ( split( /\|/, $attr =~ s/[\s()]//gr ) ) {
        my ( $what, $name ) = split( /_/, $t, 2 );
        my $shift = { INK => 0, PAPER => 3 }->{ $what };
        if ( defined( $shift ) and defined( $colour->{ $name // '' } ) ) { $byte |= $colour->{ $name } << $shift; }
        elsif ( $t eq 'BRIGHT' ) { $byte |= 0x40; }
        elsif ( $t eq 'FLASH' ) { $byte |= 0x80; }
        elsif ( $t =~ /^(0x[0-9a-f]+|\d+)$/i ) { $byte |= ( $t =~ /^0x/i ? hex( $t ) : $t ); }
        else { die "SCREEN_STORE CELLMAP: Btile '$btile': cannot read the attribute '$attr' ('$t')\n"; }
    }
    return $byte;
}

# takes out of each screen the BTILEs that go in its grid ($screen->{'cell_map'},
# a row of cells after another, each one its bytes as a string, or undef for no
# cell; and $screen->{'cell_map_attrs'}, their attributes).  The ones that stay are numbered again, so the rules that name them
# change too
sub split_cell_map_btiles {
    my $ctx = shift;
    my $area = $ctx->{game_config}->{'game_area'};
    my $backend = main::asset_backend( $ctx );
    my $btile_action = qr/^((?:EN|DIS)ABLE_BTILE)\t(\d+)$/;

    # the number of a BTILE in a rule of the game events is one for all the
    # screens
    foreach my $rule ( map { $ctx->{all_rules}[ $_ ] } @{ $ctx->{game_events_rule_table} } ) {
        die "SCREEN_STORE CELLMAP: a rule of the game events has ENABLE_BTILE or DISABLE_BTILE, and the BTILEs of each screen are numbered again\n"
            if grep { $_ =~ $btile_action } @{ $rule->{'do'} };
    }

    my $attrs = has_attrs( $ctx );
    my $grid_btiles = 0;
    foreach my $screen ( @{ $ctx->{all_screens} } ) {
        my %named;	# the numbers of the BTILEs in the rules of the screen
        foreach my $rule ( map { $ctx->{all_rules}[ $_ ] } map { @$_ } values %{ $screen->{'rules'} } ) {
            $named{ $_ }++ foreach map { $_ =~ $btile_action ? $2 : () } @{ $rule->{'do'} };
        }

        my ( @kept, @kept_boxes, %new_index );
        my $grid = $screen->{'cell_map'} = [];
        my $grid_attrs = $screen->{'cell_map_attrs'} = [];
        foreach my $i ( 0 .. $#{ $screen->{'btiles'} } ) {
            my $pos = $screen->{'btiles'}[ $i ];
            my $btile = $ctx->{all_btiles}[ $ctx->{btile_name_to_index}{ $pos->{'btile'} } ];
            my ( $row, $col, $rows, $cols ) = ( $pos->{'row'}, $pos->{'col'}, $btile->{'rows'}, $btile->{'cols'} );

            # the BTILEs that stay are drawn over the grid: one that is over
            # another that stays, stays too
            if ( $pos->{'type'} ne 'OBSTACLE' or "$pos->{'asset_state_index'}" ne 'ASSET_NO_STATE' or
                $pos->{'is_animated'} or $named{ $i } or
                grep { $row < $_->[2] and $row + $rows > $_->[0] and $col < $_->[3] and $col + $cols > $_->[1] } @kept_boxes ) {
                $new_index{ $i } = scalar( @kept );
                push @kept, $pos;
                push @kept_boxes, [ $row, $col, $row + $rows, $col + $cols ];
                next;
            }

            my $cells = $backend->btile_cell_bytes( $btile );
            my $btile_attrs = $attrs ? ( $btile->{'attr'} || $btile->{'png_attr'} ) : undef;
            foreach my $r ( 0 .. $rows - 1 ) {
                next if $row + $r < $area->{'top'} or $row + $r > $area->{'bottom'};
                foreach my $c ( 0 .. $cols - 1 ) {
                    next if $col + $c < $area->{'left'} or $col + $c > $area->{'right'};
                    my $i = ( $row + $r - $area->{'top'} ) * ( $area->{'right'} - $area->{'left'} + 1 ) + $col + $c - $area->{'left'};
                    $grid->[ $i ] = pack( 'C*', @{ $cells->[ $r * $cols + $c ] } );
                    $grid_attrs->[ $i ] = attr_byte( $btile_attrs->[ $r * $cols + $c ], $btile->{'name'} ) if $attrs;
                }
            }
            $grid_btiles++;
        }
        $screen->{'btiles'} = \@kept;

        # a rule may be in several screens, with other numbers in each one.  The
        # tables are sorted, as the new rules are numbered as they come
        foreach my $table ( sort keys %{ $screen->{'rules'} } ) {
            foreach my $index ( @{ $screen->{'rules'}{ $table } } ) {
                my $rule = $ctx->{all_rules}[ $index ];
                next if not grep { $_ =~ $btile_action } @{ $rule->{'do'} };
                my $new_rule = { %$rule, do => [ map { $_ =~ $btile_action ? "$1\t$new_index{ $2 }" : $_ } @{ $rule->{'do'} } ] };
                $index = find_existing_rule_index( $ctx, $new_rule ) // push( @{ $ctx->{all_rules} }, $new_rule ) - 1;
            }
        }
    }
    add_build_feature( $ctx, 'CELL_MAPS' ) if $grid_btiles;
}

# a cell upside down, and mirrored: the bytes of a cell are its columns, left
# to right, 8 lines each.  A byte of mode 1 has 4 pixels, their two bits in its
# two halves; one of the other modes with cells of 8 bytes, 8 pixels of a bit
sub vmirror_cell {
    return join( '', map { scalar( reverse( $_ ) ) } unpack( '(a8)*', $_[0] ) );
}
sub hmirror_cell {
    my @columns = map { pack( 'b8' x 8, unpack( 'B8' x 8, $_ ) ) } unpack( '(a8)*', $_[0] );
    @columns = map { pack( 'C*', map { ( $_ >> 4 ) | ( $_ & 0x0f ) << 4 } unpack( 'C*', $_ ) ) } @columns if @columns == 2;
    return join( '', reverse( @columns ) );
}

# the cells that the loader can draw from a stored one, by the flags: [ flags,
# cell ], the cell itself first.  The same flags draw the stored one from them
sub cell_forms {
    my $cell = shift;
    my $v = vmirror_cell( $cell );
    return length( $cell ) > 16 ? ( [ 0, $cell ], [ CELL_VMIRROR, $v ] ) :
        ( [ 0, $cell ], [ CELL_HMIRROR, hmirror_cell( $cell ) ], [ CELL_VMIRROR, $v ], [ CELL_HMIRROR | CELL_VMIRROR, hmirror_cell( $v ) ] );
}

# the cells of the grids that are to be stored: only one of those that are
# another one upside down or mirrored, that goes by the first of its forms by their
# bytes (its base).  Returns the bases in groups, and the cells of each base
sub group_cells {
    my $grids = shift;

    my ( %base, %variants );
    my ( %screens, @cells );	# how many screens have each cell, and the cells, as they appear
    foreach my $grid ( @$grids ) {
        my %seen;
        foreach my $cell ( grep { defined( $_ ) and not $seen{ $_ }++ } @$grid ) {
            next if $screens{ $cell }++;
            push @cells, $cell;
            ( $base{ $cell } ) = sort map { $_->[1] } cell_forms( $cell );
            push @{ $variants{ $base{ $cell } } }, $cell;
        }
    }

    # the numbers go in groups with the same high byte (number 0 is no cell):
    # first the base cells whose cells are in the most screens, that pack best
    my @bases = do { my %seen; grep { not $seen{ $_ }++ } map { $base{ $_ } } @cells };
    my %uses;
    $uses{ $base{ $_ } } += $screens{ $_ } foreach @cells;
    my ( @first, %in_first );
    my $count = 0;
    foreach my $base ( sort { $uses{ $b } <=> $uses{ $a } || $a cmp $b } @bases ) {
        my $n = scalar( @{ $variants{ $base } } );
        next if $count + $n > 255;
        $count += $n;
        push @first, $base;
        $in_first{ $base }++;
    }
    my @groups = ( \@first );
    my $limit = 255;
    foreach my $base ( grep { not $in_first{ $_ } } @bases ) {
        my $n = scalar( @{ $variants{ $base } } );
        if ( @groups == 1 or $count + $n > $limit ) {
            push @groups, [];
            $limit += 256;
        }
        $count += $n;
        push @{ $groups[ -1 ] }, $base;
    }
    return ( [ grep { @$_ } @groups ], \%variants );
}

# numbers the cells and lays them out: returns the bytes of the cells, the
# bytes of the table and the number of each cell
sub number_cells {
    my ( $grids, $cell_size ) = @_;
    my ( $groups, $variants ) = group_cells( $grids );

    # the base cells of a group overlap, each one in the form that overlaps
    # best, and its numbers follow the addresses
    my ( $bytes, $table, %number ) = ( '', '' );
    my $previous = -$cell_size;
    foreach my $group ( @$groups ) {
        my @forms = map { my %seen; [ grep { not $seen{ $_ }++ } map { $_->[1] } cell_forms( $_ ) ] } @$group;
        my ( $offsets, $chosen, $arena ) = main::greedy_superstring( \@forms );
        foreach my $i ( sort { $offsets->[ $a ] <=> $offsets->[ $b ] } 0 .. $#$group ) {
            my $address = length( $bytes ) + $offsets->[ $i ];
            my %flags;	# to draw each cell; a symmetric one has the first
            $flags{ $_->[1] } //= $_->[0] foreach cell_forms( $forms[ $i ][ $chosen->[ $i ] ] );
            foreach my $cell ( sort { $flags{ $a } <=> $flags{ $b } } @{ $variants->{ $group->[ $i ] } } ) {
                $table .= chr( ( $address - $previous ) | $flags{ $cell } );
                $previous = $address;
                $number{ $cell } = length( $table );
            }
        }
        $bytes .= $arena;
    }
    return ( $bytes, $table . chr( 0 ), \%number );
}

# the attributes of a grid: the one before where there is no cell, that packs best
sub attr_plane {
    my ( $screen, $grid_cells ) = @_;
    my $previous = ( grep { defined( $_ ) } @{ $screen->{'cell_map_attrs'} } )[ 0 ] // 0;
    return map { $previous = $screen->{'cell_map_attrs'}[ $_ ] // $previous } 0 .. $grid_cells - 1;
}

sub write_file {
    my ( $file, $bytes ) = @_;
    open( my $bin, '>:raw', $file ) or
        die "Could not write to $file\n";
    print $bin $bytes;
    close $bin;
}

# the ZX 48 and the CPC 464, that have no banks: the cells and the packed grids are in the
# program (generated/cell_maps.asm), and the cells are used there, so they are not
# overlapped nor mirrored: cell N is the Nth one of cells.bin.  The files of
# generated/cell_maps/ are cells.bin and grid_<screen>.bin, that the Makefiles pack
sub generate_cell_maps_resident {
    my ( $ctx, $grid_cells, $cell_size ) = @_;
    my @grids = map { $_->{'cell_map'} } @{ $ctx->{all_screens} };

    # the cells of the most screens first, as their high byte is 0
    my ( %screens, @cells );
    foreach my $grid ( @grids ) {
        my %seen;
        push @cells, grep { not $screens{ $_ }++ } grep { defined( $_ ) and not $seen{ $_ }++ } @$grid;
    }
    my %order = map { $cells[ $_ ] => $_ } 0 .. $#cells;
    my @rest = sort { $screens{ $b } <=> $screens{ $a } || $order{ $a } <=> $order{ $b } } @cells;
    my @first = splice( @rest, 0, 255 );
    @cells = map { sort { $order{ $a } <=> $order{ $b } } @$_ } \@first, \@rest;
    my %number = map { $cells[ $_ ] => $_ + 1 } 0 .. $#cells;

    my $dir = "$ctx->{build_dir}/generated/cell_maps";
    make_path( $dir );
    write_file( "$dir/cells.bin", join( '', @cells ) );
    foreach my $i ( 0 .. $#grids ) {
        my @numbers = map { defined( $grids[ $i ][ $_ ] ) ? $number{ $grids[ $i ][ $_ ] } : 0 } 0 .. $grid_cells - 1;
        write_file( "$dir/grid_$i.bin", pack( 'C*', ( map { $_ & 0xff } @numbers ),
            ( @cells > 255 ? map { $_ >> 8 } @numbers : () ),
            ( has_attrs( $ctx ) ? attr_plane( $ctx->{all_screens}[ $i ], $grid_cells ) : () ) ) );
    }
    write_file( "$ctx->{build_dir}/generated/cell_maps.asm", join( '',
        "section rodata_compiler\n", map { "$_\n" }
        'PUBLIC _cell_map_cells', '_cell_map_cells:', "\tBINARY \"cell_maps/cells.bin\"",
        'PUBLIC _cell_map_grids', '_cell_map_grids:', ( map { "\tdefw grid_$_" } 0 .. $#grids ),
        map { ( "grid_$_:", "\tBINARY \"cell_maps/grid_$_.zx0\"" ) } 0 .. $#grids ) );

    push @{ $ctx->{h_game_data_lines} }, "// Cell maps (doc/CELL-MAPS.md)\n", map { sprintf( "#define %-24s%d\n", @$_ ) }
        [ CELL_MAP_CELL_SIZE => $cell_size ],
        [ CELL_MAP_NUM_CELLS => scalar( @cells ) ],
        [ CELL_MAP_GRID_CELLS => $grid_cells ];
    push @{ $ctx->{h_game_data_lines} }, "\n";
}

# writes the files of generated/cell_maps/: cells.bin, the bytes of the cells;
# cells.tab, the table of cells; and grid_<dataset>_<screen in it>.bin, the
# grid of each screen, first the low bytes of the numbers, then the high ones, and
# then the attributes, if any
sub generate_cell_maps {
    my $ctx = shift;
    return if not $ctx->{conditional_build_features}{'CELL_MAPS'};

    my $area = $ctx->{game_config}->{'game_area'};
    my $grid_cells = ( $area->{'right'} - $area->{'left'} + 1 ) * ( $area->{'bottom'} - $area->{'top'} + 1 );
    my $cell_size = main::asset_backend( $ctx )->bytes_per_cell();
    return generate_cell_maps_resident( $ctx, $grid_cells, $cell_size ) if
        is_build_feature_enabled( $ctx, 'PLATFORM_ZX48' ) or is_build_feature_enabled( $ctx, 'PLATFORM_CPC464' );

    # the screens by dataset, as they are in each one
    my @screens;
    foreach my $dataset ( sort { $a <=> $b } grep { $_ ne 'home' } keys %{ $ctx->{dataset_dependency} } ) {
        my $screens = $ctx->{dataset_dependency}{ $dataset }{'screens'};
        push @screens, map { [ $dataset, $_, $ctx->{all_screens}[ $screens->[ $_ ] ] ] } 0 .. $#$screens;
    }
    my ( $bytes, $table, $number ) = number_cells( [ map { $_->[2]{'cell_map'} } @screens ], $cell_size );
    my $num_cells = length( $table ) - 1;
    my $attrs = has_attrs( $ctx );

    my $dir = "$ctx->{build_dir}/generated/cell_maps";
    make_path( $dir );
    write_file( "$dir/cells.bin", $bytes );
    write_file( "$dir/cells.tab", $table );
    my $max_cells = 0;
    foreach my $s ( @screens ) {
        my ( $dataset, $index, $screen ) = @$s;
        my $grid = $screen->{'cell_map'};
        my %seen;
        my $n = grep { defined( $_ ) and not $seen{ $_ }++ } @$grid;
        ( $n <= 256 ) or
            die "Screen '$screen->{name}': the grid of its cell map has $n different cells, and the most is 256\n";
        $max_cells = $n if $n > $max_cells;
        my @numbers = map { defined( $grid->[ $_ ] ) ? $number->{ $grid->[ $_ ] } : 0 } 0 .. $grid_cells - 1;
        my @attrs = $attrs ? attr_plane( $screen, $grid_cells ) : ();
        write_file( "$dir/grid_${dataset}_$index.bin", pack( 'C*', ( map { $_ & 0xff } @numbers ), ( map { $_ >> 8 } @numbers ), @attrs ) );
    }

    # the sizes, for the loader and for Makefile.common, that reads
    # CELL_MAP_LOW_SIZE and CELL_MAP_CELL_SIZE
    push @{ $ctx->{h_game_data_lines} }, "// Cell maps (doc/CELL-MAPS.md)\n", map { sprintf( "#define %-24s%d\n", @$_ ) }
        [ CELL_MAP_CELL_SIZE => $cell_size ],
        [ CELL_MAP_NUM_CELLS => $num_cells ],
        [ CELL_MAP_MAX_CELLS => $max_cells ],
        [ CELL_MAP_GRID_CELLS => $grid_cells ],
        [ CELL_MAP_LOW_SIZE => $max_cells * $cell_size + ( $attrs ? 3 : 2 ) * $grid_cells + $num_cells + 1 ];
    push @{ $ctx->{h_game_data_lines} }, "\n";
}

1;
