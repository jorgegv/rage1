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
## doc/design/CELL-MAPS.md): the plain obstacles of each screen as a grid of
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
# and with the Chain, that has no distances: the first cell of a segment, and
# another cell than the number before; the two of them are the end of the table
use constant { CHAIN_SEGMENT => 0x10, CHAIN_NEXT => 0x01 };
# the most cells in a segment: what is left of a bank after its last whole
# segment is not used
use constant CHAIN_MAX_CELLS => 32;
# what the Chain adds to the program (engine/src/cell_map.c), with a cell more
use constant CHAIN_CODE_SIZE => 56;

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
    die "GAME_FUNCTION: TYPE=USER_CELLS_LOADED: no screen has a plain OBSTACLE, so there are no cells to load\n"
        if not $grid_btiles and is_build_feature_enabled( $ctx, 'USER_CELLS_LOADED' );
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
# another one upside down or mirrored, that goes by the first of its forms by
# their bytes (its base).  Returns the bases in groups, and the cells of each
# base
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

# the flags to draw each cell that can be drawn from a stored one: the first
# ones for a symmetric cell
sub drawing_flags {
    my %flags;
    $flags{ $_->[1] } //= $_->[0] foreach cell_forms( $_[0] );
    return \%flags;
}

# the table of cells, from the stored cells in the order of their numbers: each
# one [ stored cell, its base, byte ], where the byte is what its first number
# has in the table over the flags, and the other ones 0.  Returns its bytes and
# the number of each cell
sub cell_table {
    my ( $stored, $variants ) = @_;
    my ( $table, %number ) = ( '' );
    foreach my $s ( @$stored ) {
        my ( $form, $base, $byte ) = @$s;
        my $flags = drawing_flags( $form );
        foreach my $cell ( sort { $flags->{ $a } <=> $flags->{ $b } } @{ $variants->{ $base } } ) {
            $table .= chr( $byte | $flags->{ $cell } );
            $byte = 0;
            $number{ $cell } = length( $table );
        }
    }
    return ( $table, \%number );
}

# Jigsaw and Greedy: the cells of a group overlap, and its numbers follow the
# addresses.  The Greedy stores each cell in the form that overlaps best, and
# Jigsaw in the first.  A byte of the table has the distance from the previous
# cell, and the last one is 0
sub pack_overlapped {
    my ( $groups, $variants, $algorithm ) = @_;
    my $cell_size = length( $groups->[ 0 ][ 0 ] );
    my ( $bytes, $previous, @stored ) = ( '', -$cell_size );
    foreach my $group ( @$groups ) {
        my ( $offsets, $arena, @forms );
        if ( $algorithm eq 'Greedy' ) {
            my @all_forms = map { my %seen; [ grep { not $seen{ $_ }++ } map { $_->[1] } cell_forms( $_ ) ] } @$group;
            ( $offsets, my $chosen, $arena ) = main::greedy_superstring( \@all_forms );
            @forms = map { $all_forms[ $_ ][ $chosen->[ $_ ] ] } 0 .. $#$group;
        } else {
            ( $offsets, $arena ) = main::btile_deduplicate_arena_jigsaw(
                [ map { $_ * $cell_size } 0 .. $#$group ], [ map { unpack( 'C*', $_ ) } @$group ], $cell_size );
            $arena = pack( 'C*', @$arena );
            @forms = @$group;
        }
        foreach my $i ( sort { $offsets->[ $a ] <=> $offsets->[ $b ] } 0 .. $#$group ) {
            my $address = length( $bytes ) + $offsets->[ $i ];
            push @stored, [ $forms[ $i ], $group->[ $i ], $address - $previous ];
            $previous = $address;
        }
        $bytes .= $arena;
    }
    my ( $table, $number ) = cell_table( \@stored, $variants );
    return ( $bytes, $table . chr( 0 ), $number );
}

# the bytes that are not the same in two cells
sub bytes_changed { return ( $_[0] ^ $_[1] ) =~ tr/\0//c }

# the Chain: the order of some cells in which each one is most like the one
# before, in any of its forms.  $previous is the cell before the first, if any
sub chain_order {
    my ( $previous, @cells ) = @_;

    # the distance between every two cells: 0 is the one before.  It is the same
    # for any form of the first one, with another of the second
    my @d = ( [ map { $previous ? undef : 0 } 0 .. @cells ] );
    unshift @cells, $previous // '';
    foreach my $j ( 1 .. $#cells ) {
        my @forms = map { $_->[1] } cell_forms( $cells[ $j ] );
        foreach my $i ( ( $previous ? 0 : 1 ) .. $j - 1 ) {
            my $min = 999;
            foreach my $form ( @forms ) {
                my $n = ( $cells[ $i ] ^ $form ) =~ tr/\0//c;
                $min = $n if $n < $min;
            }
            $d[ $i ][ $j ] = $d[ $j ][ $i ] = $min;
        }
        $d[ $j ][ 0 ] //= 0;
    }

    # first go always to the nearest one
    my @order = ( 0 );
    my @left = ( 1 .. $#cells );
    while ( @left ) {
        my ( $row, $min, $nearest ) = ( $d[ $order[ -1 ] ], 999 );
        foreach ( 0 .. $#left ) { ( $min, $nearest ) = ( $row->[ $left[ $_ ] ], $_ ) if $row->[ $left[ $_ ] ] < $min }
        push @order, splice( @left, $nearest, 1 );
    }

    # and then move pieces of 1 to 3 cells, or turn a piece of any length round,
    # while something is won.  After the last cell there is nothing: cell -1, at
    # distance 0
    push @$_, 0 foreach @d;
    push @d, [ ( 0 ) x ( @cells + 1 ) ];
    push @order, -1;
    my $won = 1;
    while ( $won ) {
        $won = 0;
        foreach my $length ( 1 .. 3 ) {
            for ( my $i = 1; $i + $length < @order; $i++ ) {
                my ( $before, $first, $last, $after ) = @order[ $i - 1, $i, $i + $length - 1, $i + $length ];
                my $gain = $d[ $before ][ $first ] + $d[ $last ][ $after ] - $d[ $before ][ $after ];
                next if $gain <= 0;
                my ( $df, $dl, $min, $place, $turned ) = ( $d[ $first ], $d[ $last ], $gain );
                foreach my $k ( 0 .. $i - 2, $i + $length .. $#order - 1 ) {
                    my ( $p, $q ) = @order[ $k, $k + 1 ];
                    my $old = $d[ $p ][ $q ];
                    my $new = $df->[ $p ] + $dl->[ $q ] - $old;
                    ( $min, $place, $turned ) = ( $new, $k, 0 ) if $new < $min;
                    $new = $dl->[ $p ] + $df->[ $q ] - $old;
                    ( $min, $place, $turned ) = ( $new, $k, 1 ) if $new < $min;
                }
                next if not defined( $place );
                my @piece = splice( @order, $i, $length );
                @piece = reverse( @piece ) if $turned;
                splice( @order, ( $place > $i ? $place - $length : $place ) + 1, 0, @piece );
                $won += $gain - $min;
            }
        }
        foreach my $i ( 1 .. $#order - 2 ) {
            my ( $before, $first ) = @order[ $i - 1, $i ];
            my ( $db, $df, $old, $min, $end ) = ( $d[ $before ], $d[ $first ], $d[ $before ][ $first ], 0 );
            foreach my $j ( $i + 1 .. $#order - 1 ) {
                my ( $p, $q ) = @order[ $j, $j + 1 ];
                my $new = $db->[ $p ] + $df->[ $q ] - $old - $d[ $p ][ $q ];
                ( $min, $end ) = ( $new, $j ) if $new < $min;
            }
            next if not defined( $end );
            @order[ $i .. $end ] = reverse( @order[ $i .. $end ] );
            $won -= $min;
        }
    }
    return @cells[ @order[ 1 .. $#order - 1 ] ];
}

# the Chain: of each cell only the bytes that are not the same in the one
# before. The cells go in segments, that start with the length of the rest (2
# bytes) and a whole cell; each other cell has, for each 8 of its bytes, a byte
# with a bit for each one that changes (bit 7 the first), and those that change.
# A screen decodes only the segments where it has cells, up to its last one
# there
sub pack_chain {
    my ( $groups, $variants, $grids ) = @_;
    my $cell_size = length( $groups->[ 0 ][ 0 ] );

    my %screens;	# of each cell
    foreach my $i ( 0 .. $#$grids ) {
        my %seen;
        push @{ $screens{ $_ } }, $i foreach grep { defined( $_ ) and not $seen{ $_ }++ } @{ $grids->[ $i ] };
    }

    my @bases;
    push @bases, chain_order( $bases[ -1 ], @$_ ) foreach @$groups;
    my ( @cells, @changed );	# each one in the form most like the one before
    foreach my $base ( @bases ) {
        my ( $min, $best ) = ( 999 );
        foreach my $form ( map { $_->[1] } cell_forms( $base ) ) {
            my $n = @cells ? bytes_changed( $cells[ -1 ], $form ) : 0;
            ( $min, $best ) = ( $n, $form ) if $n < $min;
        }
        push @cells, $best;
        push @changed, $min;
    }

    # where to cut the segments: the least sum of the bytes and of the time,
    # where a cell decoded in every screen is as much as a quarter of its size
    # in bytes. $best[ N ] is that of the first N cells, by the number of
    # screens
    my ( @best, @start ) = ( 0 );
    foreach my $first ( 0 .. $#cells ) {
        my ( $bytes, $decoded, %last ) = ( 2 + $cell_size, 0 );
        foreach my $i ( $first .. main::min( $first + CHAIN_MAX_CELLS - 1, $#cells ) ) {
            $bytes += $cell_size / 8 + $changed[ $i ] if $i > $first;
            foreach my $screen ( map { @{ $screens{ $_ } } } @{ $variants->{ $bases[ $i ] } } ) {
                $decoded += $i - ( $last{ $screen } // $first - 1 );
                $last{ $screen } = $i;
            }
            my $sum = $best[ $first ] + @$grids * $bytes + $cell_size / 4 * $decoded;
            ( $best[ $i + 1 ], $start[ $i + 1 ] ) = ( $sum, $first ) if not defined( $best[ $i + 1 ] ) or $sum < $best[ $i + 1 ];
        }
    }
    my @cuts = ( scalar( @cells ) );
    unshift @cuts, $start[ $cuts[ 0 ] ] while $cuts[ 0 ];

    my ( $bytes, @stored ) = ( '' );
    foreach my $s ( 1 .. $#cuts ) {
        my @range = ( $cuts[ $s - 1 ] .. $cuts[ $s ] - 1 );

        # all the segment can be mirrored or upside down, with the same bytes:
        # the way that takes the screens less time to draw (a mirrored cell some
        # 3 times that of one upside down)
        my ( $min, $segment );
        foreach my $form ( 0 .. $#{ [ cell_forms( $cells[ 0 ] ) ] } ) {
            my @turned = map { ( cell_forms( $_ ) )[ $form ][1] } @cells[ @range ];
            my $time = 0;
            foreach my $i ( 0 .. $#range ) {
                my $flags = drawing_flags( $turned[ $i ] );
                $time += @{ $screens{ $_ } } * ( $flags->{ $_ } & CELL_HMIRROR ? 3 : $flags->{ $_ } ? 1 : 0 )
                    foreach @{ $variants->{ $bases[ $range[ $i ] ] } };
            }
            ( $min, $segment ) = ( $time, \@turned ) if not defined( $min ) or $time < $min;
        }

        my $data = $segment->[ 0 ];
        foreach my $i ( 0 .. $#range ) {
            push @stored, [ $segment->[ $i ], $bases[ $range[ $i ] ], $i ? CHAIN_NEXT : CHAIN_SEGMENT ];
            next if not $i;
            foreach my $column ( 0 .. $cell_size / 8 - 1 ) {
                my ( $before, $now ) = map { substr( $_, 8 * $column, 8 ) } @$segment[ $i - 1, $i ];
                my @lines = grep { substr( $before, $_, 1 ) ne substr( $now, $_, 1 ) } 0 .. 7;
                my $mask = 0;
                $mask |= 0x80 >> $_ foreach @lines;
                $data .= chr( $mask ) . join( '', map { substr( $now, $_, 1 ) } @lines );
            }
        }
        $bytes .= pack( 'v', length( $data ) ) . $data;
    }
    my ( $table, $number ) = cell_table( \@stored, $variants );
    return ( $bytes, $table . chr( CHAIN_SEGMENT | CHAIN_NEXT ), $number );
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

    push @{ $ctx->{h_game_data_lines} }, "// Cell maps (doc/design/CELL-MAPS.md)\n", map { sprintf( "#define %-24s%d\n", @$_ ) }
        [ CELL_MAP_CELL_SIZE => $cell_size ],
        [ CELL_MAP_NUM_CELLS => scalar( @cells ) ],
        [ CELL_MAP_GRID_CELLS => $grid_cells ];
    push @{ $ctx->{h_game_data_lines} }, "\n";
    $ctx->{packing}{'the cell maps'} = [];	# none
}

# packs the cells of the grids with each algorithm, and returns the smallest
# one: its name, the bytes of the cells, those of the table and the number of
# each cell.  The size of each one is what it takes in the banks, with the
# packed table. The grids are not counted: they take the same with the three,
# but for a few bytes, as the groups of numbers are the same
sub pack_cells {
    my ( $ctx, $dir, $grids ) = @_;
    my ( $groups, $variants ) = group_cells( $grids );
    my %result = (
        ( map { $_ => [ pack_overlapped( $groups, $variants, $_ ) ] } qw( Jigsaw Greedy ) ),
        Chain => [ pack_chain( $groups, $variants, $grids ) ],
    );
    my %size;
    foreach my $algorithm ( keys %result ) {
        write_file( "$dir/packed.tab", $result{ $algorithm }[1] );
        my @packed = main::file_to_compressed_bytes( "$dir/packed.tab" );
        $size{ $algorithm } = length( $result{ $algorithm }[0] ) + @packed;
    }
    unlink( "$dir/packed.tab" );

    # the Chain has to win what its code takes, too
    my $selected = $size{'Jigsaw'} < $size{'Greedy'} ? 'Jigsaw' : 'Greedy';
    my $note = '';
    if ( $size{'Chain'} < $size{ $selected } ) {
        my $code = CHAIN_CODE_SIZE + length( $groups->[ 0 ][ 0 ] );
        if ( $size{'Chain'} + $code < $size{ $selected } ) {
            $selected = 'Chain';
        } else {
            $note = " (the Chain needs $code bytes more of program)";
        }
    }
    # only for the tests of RAGE1
    ( $selected, $note ) = ( $ENV{'RAGE1_TEST_PACKING'}, ' by RAGE1_TEST_PACKING' ) if $ENV{'RAGE1_TEST_PACKING'};
    $ctx->{packing}{'the cell maps'} = [ \%size, $selected, $note ];
    return ( $selected, @{ $result{ $selected } } );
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
    my $dir = "$ctx->{build_dir}/generated/cell_maps";
    make_path( $dir );
    my ( $algorithm, $bytes, $table, $number ) = pack_cells( $ctx, $dir, [ map { $_->[2]{'cell_map'} } @screens ] );
    add_build_feature( $ctx, 'CELL_MAPS_CHAIN' ) if $algorithm eq 'Chain';
    my $num_cells = length( $table ) - 1;
    my $attrs = has_attrs( $ctx );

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
    push @{ $ctx->{h_game_data_lines} }, "// Cell maps (doc/design/CELL-MAPS.md)\n", map { sprintf( "#define %-24s%d\n", @$_ ) }
        [ CELL_MAP_CELL_SIZE => $cell_size ],
        [ CELL_MAP_NUM_CELLS => $num_cells ],
        [ CELL_MAP_MAX_CELLS => $max_cells ],
        [ CELL_MAP_GRID_CELLS => $grid_cells ],
        [ CELL_MAP_LOW_SIZE => $max_cells * $cell_size + ( $attrs ? 3 : 2 ) * $grid_cells + $num_cells + 1 ];
    push @{ $ctx->{h_game_data_lines} }, "\n";
}

1;
