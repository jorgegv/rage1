#!/usr/bin/env perl

################################################################################
##
## RAGE1 - Retro Adventure Game Engine, release 1
## (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
## 
## This code is published under a GNU GPL license version 3 or later.  See
## LICENSE file in the distribution for details.
## 
################################################################################

use strict;
use warnings;
use utf8;

use File::Basename;

use RAGE::PNGFileUtils;

sub btile_get_png_tiledef_filename {
    my $png_file = shift;
    return dirname( $png_file ) . '/' . basename( $png_file, '.png', '.PNG' ) . '.tiledef';
}

# reads the associated .tiledef file for a given PNG file and returns the
# list of btiles defined in the file
# returns: listref of hashrefs - { name =>, row =>, col =>, width =>, height => , file => , num_cells => ...}
sub btile_read_png_tiledefs {
    my $png_file = shift;
    my @tiledefs;

    my $tiledef_file = btile_get_png_tiledef_filename( $png_file );

    open TILEDEF, $tiledef_file or
        die "Could not open $tiledef_file for reading\n";

    my %name_already_seen_on_line;
    my $linecount = 0;
    while ( my $line = <TILEDEF> ) {
        $linecount++;
        chomp $line;
        $line =~ s/#.*$//g;		# remove comments
        next if $line =~ m/^\s*$/;	# skip line if empty or blanks only
        $line =~ s/^\s+//;		# remove leading spaces
        $line =~ s/\s+/ /g;		# replace multiple spaces with one

        # get fields - type and metadata may be empty
        my ( $name, $row, $col, $width, $height, $type, @metadata ) = split( /\s+/, $line );

        # validate params
        if ( $name_already_seen_on_line{ $name } ) {
            die "$tiledef_file:$linecount: BTILE name '$name' is duplicated (previous: line $name_already_seen_on_line{ $name })\n";
        }
        $name_already_seen_on_line{ $name } = $linecount;

        ( $row =~ /^\d+$/ ) or
            die "$tiledef_file:$linecount: row must be an integer value\n";
        ( $col =~ /^\d+$/ ) or
            die "$tiledef_file:$linecount: column must be an integer value\n";
        ( $width =~ /^\d+$/ ) or
            die "$tiledef_file:$linecount: width must be an integer value\n";
        ( $height =~ /^\d+$/ ) or
            die "$tiledef_file:$linecount: height must be an integer value\n";

        my $default_type = lc( $type || 'obstacle' );
        grep { $_ eq $default_type } qw( obstacle item decoration crumb harmful ) or
            die "$tiledef_file:$linecount: '$type' is not a valid BTILE type\n";

        # validate and process the metadata
        my $metadata;
        foreach my $meta ( @metadata ) {
            if ( not ( $meta =~ /([\w\.]+)=(.*)/ ) ) {
                die "$tiledef_file:$linecount: metadata syntax error, both key and value are needed\n"
            }
            my ( $key, $value ) = ( $1, $2 );
            if ( $key =~ /^(\w+)\.(\w+)$/ ) {
                # key has "section.param" format, so save with an indirection level
                my ( $section, $param ) = ( $1, $2 );
                $metadata->{ $section }{ $param } = $value;
            } else {
                # key has plain format "param", so save the value directly
                $metadata->{ $key } = $value;
            }
        }

        # save the tiledef
        push @tiledefs, {
            name		=> $name,
            default_type	=> $default_type,
            cell_row		=> $row,
            cell_col		=> $col,
            cell_width		=> $width,
            cell_height		=> $height,
            pixel_pos_x		=> $col * 8,
            pixel_pos_y		=> $row * 8,
            pixel_width		=> $width * 8,
            pixel_height	=> $height * 8,
            tiledef_line	=> $line,
            png_file		=> $png_file,
            metadata		=> $metadata,
        };
    }
    close TILEDEF;
    return \@tiledefs;    
}

sub btile_validate_png_tiledefs {
    my ( $png, $tiledefs ) = @_;
    my $max_row = png_get_height_cells( $png ) - 1;
    my $max_col = png_get_width_cells( $png ) - 1;
    my $max_x = png_get_width_pixels( $png ) - 1;
    my $max_y = png_get_height_pixels( $png ) - 1;
    my $errors = 0;
    foreach my $t ( @$tiledefs ) {
        if (
            ( $t->{'cell_row'} > $max_row ) or
            ( $t->{'cell_col'} > $max_col ) or
            ( $t->{'pixel_pos_x'} > $max_x ) or
            ( $t->{'pixel_pos_y'} > $max_y ) or
            ( $t->{'cell_row'} + $t->{'cell_height'} - 1 > $max_row ) or
            ( $t->{'cell_col'} + $t->{'cell_width'} - 1 > $max_col ) or
            ( $t->{'pixel_pos_x'} + $t->{'pixel_width'} - 1 > $max_x ) or
            ( $t->{'pixel_pos_y'} + $t->{'pixel_height'} - 1 > $max_y )
            ) {
            warn sprintf( "TILEDEF: Definition '%s' is not compatible with PNG file %s\n",
                $t->{'tiledef_line'}, $t->{'png_file'} );
            $errors++;
        }
    }
    return undef if $errors;
    return 1;
}

sub btile_rotate_tiledefs {
    my ( $tiledefs, $width, $height, $count ) = @_;
    if ( $count ) {
        my $old_tiledefs = $tiledefs;
        my $new_tiledefs;
        my $new_width = $width;
        my $new_height = $height;
        while ( $count-- ) {
            $new_tiledefs = undef;
            foreach my $t ( @$old_tiledefs ) {
                my $new_r = $new_width - $t->{'cell_col'} - $t->{'cell_width'};
                my $new_c = $t->{'cell_row'};
                my $new_w = $t->{'cell_height'};
                my $new_h = $t->{'cell_width'};
                my $item = {
                    name		=> $t->{'name'},
                    default_type	=> $t->{'default_type'},
                    cell_row		=> $new_r,
                    cell_col		=> $new_c,
                    cell_width		=> $new_w,
                    cell_height		=> $new_h,
                    pixel_pos_x		=> 8 * $new_c,
                    pixel_pos_y		=> 8 * $new_r,
                    pixel_width		=> 8 * $new_w,
                    pixel_height	=> 8 * $new_h,
                    tiledef_line	=> sprintf( "%s %d %d %d %d %s",
                                                $t->{'name'}, $new_r, $new_c, $new_w, $new_h, $t->{'metadata'} || '',
                                            ),
                    png_file		=> $t->{'png_file'},
                    metadata		=> $t->{'metadata'},
                };
                push @$new_tiledefs, $item;
            }
            $old_tiledefs = $new_tiledefs;
            # swap new_height and new_width
            my $tmp = $new_width;
            $new_width = $new_height;
            $new_height = $tmp;
        }
        return $new_tiledefs;
    } else {
        return $tiledefs;
    }
}

sub btile_hmirror_tiledefs {
    my ( $tiledefs, $width, $height ) = @_;
    my $new_tiledefs;
    foreach my $t ( @$tiledefs ) {
        my $new_r = $t->{'cell_row'};
        my $new_c = $width - $t->{'cell_col'} - $t->{'cell_width'};
        my $new_w = $t->{'cell_width'};
        my $new_h = $t->{'cell_height'};
        my $item = {
            name		=> $t->{'name'},
            default_type	=> $t->{'default_type'},
            cell_row		=> $new_r,
            cell_col		=> $new_c,
            cell_width		=> $new_w,
            cell_height		=> $new_h,
            pixel_pos_x		=> 8 * $new_c,
            pixel_pos_y		=> 8 * $new_r,
            pixel_width		=> 8 * $new_w,
            pixel_height	=> 8 * $new_h,
            tiledef_line	=> sprintf( "%s %d %d %d %d %s",
                                        $t->{'name'}, $new_r, $new_c, $new_w, $new_h, $t->{'metadata'} || '',
                                    ),
            png_file		=> $t->{'png_file'},
            metadata		=> $t->{'metadata'} || '',
        };
        push @$new_tiledefs, $item;
    }
    return $new_tiledefs;
}

sub btile_vmirror_tiledefs {
    my ( $tiledefs, $width, $height ) = @_;
    my $new_tiledefs;
    foreach my $t ( @$tiledefs ) {
        my $new_r = $height - $t->{'cell_row'} - $t->{'cell_height'};
        my $new_c = $t->{'cell_col'};
        my $new_w = $t->{'cell_width'};
        my $new_h = $t->{'cell_height'};
        my $item = {
            name		=> $t->{'name'},
            default_type	=> $t->{'default_type'},
            cell_row		=> $new_r,
            cell_col		=> $new_c,
            cell_width		=> $new_w,
            cell_height		=> $new_h,
            pixel_pos_x		=> 8 * $new_c,
            pixel_pos_y		=> 8 * $new_r,
            pixel_width		=> 8 * $new_w,
            pixel_height	=> 8 * $new_h,
            tiledef_line	=> sprintf( "%s %d %d %d %d %s",
                                        $t->{'name'}, $new_r, $new_c, $new_w, $new_h, $t->{'metadata'} || '',
                                    ),
            png_file		=> $t->{'png_file'},
            metadata		=> $t->{'metadata'} || '',
        };
        push @$new_tiledefs, $item;
    }
    return $new_tiledefs;
}

############################################################
##
## BTILE CELL-DATA DEDUPLICATION FUNCTIONS
##
############################################################
##
## See doc/design/BTILE-DATA-DEDUPE.md document for descriptions
## of the algorithms below
##
############################################################

# Utility functions
my @digits = ( 0,1,2,3,4,5,6,7,8,9,'A','B','C','D','E','F' );
sub cell_hash {
    my $cell_bytes = shift;
    return join( '', map { use integer; $digits[ $_ / 16 ].$digits[ $_ % 16 ] } @$cell_bytes );
#    return join( '', map { sprintf( "%02x", $_ ) } @$cell_bytes );
}

sub lists_match {
    my ( $l1, $l2 ) = @_;
    my $l1_size = scalar( @$l1 );
    my $l2_size = scalar( @$l2 );

    return undef
        if ( $l1_size != $l2_size );

    foreach my $i ( 0 .. $l1_size - 1 ) {
        return undef
            if ( $l1->[ $i ] !=  $l2->[ $i ] );
    }

    return 1;
}

# returns the number of overlap bytes between the end of @$left and the
# beginning of @$right - @$left and @$right must both have $cs (the cell size,
# default 8) elements
sub max_length_match {
    my ( $left, $right, $cs ) = @_;
    $cs //= 8;
    if ( ( scalar( @$left ) != $cs ) or ( scalar( @$right ) != $cs ) ) {
        die "should have length $cs!\n";
    }
    foreach my $i ( 0 .. $cs - 1 ) {
        if ( lists_match( [ @$left[ $i .. $cs - 1 ] ], [ @$right[ 0 .. ( $cs - 1 - $i ) ] ] ) ) {
            return ( $cs - $i );
        }
    }
    return 0;
}

# args:
#   offsets: listref of offsets into the uncompressed arena (normally multiples of 8)
#   arena: listref of cell byte data
#   cs: cell size in bytes (optional, default 8)
# returns: a 2 element list (offsets, arena)
#   comp_offsets: listref of offsets into the compressed arena in the same order as the original ones
#   comp_arena: listref of deduplicated cell byte data
#
sub btile_deduplicate_arena_algo2 {
    my ( $offsets, $arena, $cs ) = @_;
    $cs //= 8;

    my @new_arena;
    my @new_offsets;

    # hash: byte_sequence => index_in_arena
    my %byte_sequence_pos;

    foreach my $offset ( @$offsets ) {
        my $cell_bytes = [ @$arena[ $offset .. ( $offset + $cs - 1 ) ] ];
        my $cell_hash = cell_hash( $cell_bytes );
        if ( not defined( $byte_sequence_pos{ $cell_hash } ) ) {
            my $cur_index = scalar( @new_arena );	# save current pointer

            # if we still have not emitted any bytes, just emit the full
            # cell and go to the next one
            if ( $cur_index == 0 ) {
                push @new_arena, @$cell_bytes;
                push @new_offsets, 0;
                $byte_sequence_pos{ $cell_hash } = 0;
                next;
            }

            # see if some bytes match the end of the arena
            my $max_length_match = max_length_match(
                [ @new_arena[ ( $cur_index - $cs ) .. ( $cur_index - 1 ) ] ],
                [ @$cell_bytes ],
                $cs
            );

            # set pointer back as needed
            my $pre_index = $cur_index - $max_length_match;

            # save the current sequence ptr for later reuse
            $byte_sequence_pos{ $cell_hash } = $pre_index;

            # save cell data pointer
            push @new_offsets, $pre_index;

            # emit bytes to the arena
            if ( $max_length_match < $cs ) {
                push @new_arena, @$cell_bytes[ $max_length_match .. $cs - 1 ];
            } else {
                die "should never be greater than $cs!\n";
            }

            # save all the new cell hashes that we have due to appending N
            # non-matched bytes to the arena
            if ( $cur_index >= $cs ) {
                foreach my $i ( ( $cur_index - $cs ) .. ( $cur_index - $max_length_match ) ) {
                    my $hash = cell_hash( [ @new_arena[ $i .. ( $i + $cs - 1 ) ] ] );
                    $byte_sequence_pos{ $hash } = $i;
                    }
            }
        } else {
            # if the cell has been seen, just use its pointer
            push @new_offsets, $byte_sequence_pos{ $cell_hash };
        }
    }

    return ( \@new_offsets, \@new_arena );
}

# Compresses an uncompressed arena into a deduplicated one (Algorithm 3)
#
# args:
#   offsets: listref of offsets into the uncompressed arena (normally multiples of 8)
#   arena: listref of cell byte data
#   initial_cell: index of the first cell to process
# returns: a 2 element list (offsets, arena)
#   comp_offsets: listref of offsets into the compressed arena in the same order as the original ones
#   comp_arena: listref of deduplicated cell byte data

sub btile_deduplicate_arena_algo3 {
    my ( $cell_offsets, $arena, $initial_cell ) = @_;

    # these are the two compressed data pieces that the function returns
    my @comp_offsets;
    my @comp_arena;

    # some convenient values
    my $num_cells = scalar( @$cell_offsets );

    # create 7 dictionaries for N leading bytes of each cell (N=1..7)
    #
    # $shared_prefix_offsets{ $n }{ $hash }: listref of indexes of all cells which share the first $n bytes
    #
    my %shared_prefix_offsets;
    foreach my $j ( 0 .. $num_cells - 1 ) {
        # associate the hash of the first N bytes to each cell
        # so that they can be easily located later
        foreach my $n ( 1 .. 7 ) {
            my $hash = cell_hash( [ @$arena[ $cell_offsets->[ $j ] .. ( $cell_offsets->[ $j ] + $n - 1 ) ] ] );
            push @{ $shared_prefix_offsets{ $n }{ $hash } }, $j;
        }
    }

    # create the compressed data areas (cells and arena)
    # applying the compression algorithm

    # hash: byte_sequence => index_in_arena
    # stores the position of emitted byte sequences in the compressed arena
    my %byte_sequence_pos_in_comp_arena;

    # keeps track of already emited cells to skip them when needed
    my %cell_already_emitted;

    # keeps track of the order in which the original cells are emitted.  We
    # need this for the final reordering of the offset list, so that offsets
    # in the original and compressed list correspond to the same cell (=byte
    # sequence)
    my %orig_to_comp_offsets;

    # do some initial preconditioning
    my $cells_remaining = $num_cells;
    my $cell_index = 0;

    # the initial cell is output as-is
    my $cell_bytes = [ @$arena[ $cell_offsets->[ $initial_cell ] .. $cell_offsets->[ $initial_cell ] + 7 ] ];
    my $cell_hash = cell_hash( $cell_bytes );
    push @comp_offsets, 0;			# initial cell offset at comp arena is 0
    push @comp_arena, @$cell_bytes;		# emit initial cell bytes to comp arena
    $orig_to_comp_offsets{ $initial_cell } = 0;	# initial cell is output at pos 0 in @comp_offsets
    $cell_already_emitted{ $initial_cell }++;	# do housekeeping
    $cells_remaining--;

    # now emit the rest of the cells
    # do the main deduplication loop
    while ( $cells_remaining ) {

        # reset variable used for the search
        my $index_of_cell_to_emit = undef;

        # first we try to match from the 7 indexes
        # starting by the longest match index and descending
        my $matched_length = 0;
        foreach my $prefix_length ( 7, 6, 5, 4, 3, 2, 1 ) {

            # extract the last N bytes from the arena and generate its hash for searching
            my @last_arena_bytes = @comp_arena[ -$prefix_length .. -1 ];
            my $last_arena_bytes_hash = cell_hash( \@last_arena_bytes );

            # if the prefix exists in the index, walk the list of cells that
            # share that prefix and select the first one that has not been
            # already emitted
            if ( defined( $shared_prefix_offsets{ $prefix_length }{ $last_arena_bytes_hash } ) ) {
                foreach my $cell ( @{ $shared_prefix_offsets{ $prefix_length }{ $last_arena_bytes_hash } } ) {
                    if ( not $cell_already_emitted{ $cell } ) {
                        $index_of_cell_to_emit = $cell;
                        $matched_length = $prefix_length;
                        last;	# found
                    }
                }
            }
            last if defined( $index_of_cell_to_emit );
        }

        # if we do not find any match in the indexes, we just emit the next
        # cell, so walk the general list skipping any cells that have been
        # already emitted
        if ( not defined( $index_of_cell_to_emit ) ) {
            while ( $cell_index < $num_cells ) {
                if ( $cell_already_emitted{ $cell_index } ) {
                    $cell_index++;
                } else {
                    $index_of_cell_to_emit = $cell_index++;
                    last;
                }
            }
        }

        # we should have already selected a cell to emit here, either an
        # overlapping one or a fresh one
        if ( not defined( $index_of_cell_to_emit ) ) {
            die "Should not happen!\n";
        }

        # now emit the bytes corresponding to the cell we selected in the
        # previous searches
        my $comp_cell_new_index = scalar( @comp_offsets );	# save for later
        if ( $matched_length == 0 ) {
            # if matched_length == 0, this means we selected a fresh cell
            # so emit it as-is - 8 bytes
            push @comp_offsets, scalar( @comp_arena );	# current arena offset where new bytes start
            push @comp_arena, @$arena[ $cell_offsets->[ $index_of_cell_to_emit ] .. ( $cell_offsets->[ $index_of_cell_to_emit ] + 7 ) ];
        } else {
            # if an overlapping one was selected, we must output only the
            # non-overlapping bytes - at most 7 bytes
            push @comp_offsets, ( scalar( @comp_arena ) - $matched_length );
            push @comp_arena, @$arena[ ( $cell_offsets->[ $index_of_cell_to_emit ] + $matched_length ) .. ( $cell_offsets->[ $index_of_cell_to_emit ] + 7 ) ];
        }

        # comp bytes emitted, do housekeeping
        $orig_to_comp_offsets{ $index_of_cell_to_emit } = $comp_cell_new_index;
        $cell_already_emitted{ $index_of_cell_to_emit }++;
        $cells_remaining--;

        # save all the new cell hashes that we have due to appending N
        # non-matched bytes to the arena
        my $num_new_sequences = 8 - $matched_length;
        my $last_arena_offset = scalar( @comp_arena ) - 1 ;
        foreach my $i ( 0 .. ( $num_new_sequences - 1 ) ) {
            my $pos = $last_arena_offset - $i - 7;
            my $seq = [ @comp_arena[ $pos .. ( $pos + 7 ) ] ];
            my $hash = cell_hash( $seq );
            $byte_sequence_pos_in_comp_arena{ $hash } = $pos;
        }
    }

    # return the compressed data
    # the compressed arena is returned as-is, but the compressed offset list
    # must be reordered to match the order of the original offset list
    return ( [ map { $comp_offsets[ $orig_to_comp_offsets{ $_ } ] } ( 0 .. $num_cells - 1 ) ], \@comp_arena );
}

# Compresses an uncompressed arena into a deduplicated one (Algorithm 4)
#
# args:
#   offsets: listref of offsets into the uncompressed arena (normally multiples of 8)
#   arena: listref of cell byte data
# returns: a 2 element list (offsets, arena)
#   comp_offsets: listref of offsets into the compressed arena in the same order as the original ones
#   comp_arena: listref of deduplicated cell byte data

sub btile_deduplicate_arena_algo4 {
    my ( $cell_offsets, $arena ) = @_;

    my $minimum_size = 999999999;
    my $minimum_initial_cell = undef;
    foreach my $initial_cell ( 0 .. scalar( @$cell_offsets ) - 1 ) {
        my ( $new_offsets, $new_arena ) = btile_deduplicate_arena_algo3( $cell_offsets, $arena, $initial_cell );
        if ( scalar( @$new_arena ) < $minimum_size ) {
            $minimum_size = scalar( @$new_arena );
            $minimum_initial_cell = $initial_cell;
        }
    }
    return btile_deduplicate_arena_algo3( $cell_offsets, $arena, $minimum_initial_cell );
}

# Compresses an uncompressed arena into a deduplicated one (Algorithm 5 - Jigsaw)
#
# args:
#   offsets: listref of offsets into the uncompressed arena (normally multiples of 8)
#   arena: listref of cell byte data
# returns: a 2 element list (offsets, arena)
#   comp_offsets: listref of offsets into the compressed arena in the same order as the original ones
#   comp_arena: listref of deduplicated cell byte data

# returns a list of the common elements to two list(refs)
# we assume no elements are repeated inside each list
sub common_elements {
    my ( $list_a, $list_b ) = @_;
    my %seen;
    foreach my $element ( @$list_a, @$list_b ) { $seen{ $element }++; }
    return ( grep { $seen{ $_ } == 2 } keys %seen );
}

sub hex_bytes {
    return join( ' ', map { sprintf( '%02x', $_ ) } @_ );
}

sub list_max {
    my @sorted = sort { $b <=> $a } @_;
    return $sorted[ 0 ];
}

sub min {
    my ( $a, $b ) = @_;
    return ( $a > $b ? $b : $a );
}

# returns the sequence composed by overlapping the last $n elements of
# $list_a over the first $n of $list_b
sub overlapped_sequences {
    my ( $list_a, $list_b, $overlap ) = @_;
    return ( @$list_a, @$list_b[ $overlap .. scalar( @$list_b ) - 1 ] );
}

# Jigsaw: stage 1
sub jigsaw_dedupe {
    my $sequences = shift;

    # maximum length found in the provided sequences
    my $max_length = list_max( map { scalar( @$_ ) } @$sequences );

    #############################
    # first prepare the indexes
    #############################
    my %prefix_cells;
    my %suffix_cells;

    foreach my $length ( reverse ( 1 .. $max_length ) ) {
        my $seq_index = 0;
        foreach my $seq ( @$sequences ) {
            # only add the sequence to the relevant indexes
            if ( scalar( @$seq ) >= $length ) {
                # add the sequence to the prefix index
                push @{ $prefix_cells{ $length }{ cell_hash( [ @$seq[ 0 .. ( $length - 1 ) ] ] ) } }, $seq_index;
                # add the sequence to the suffix index
                push @{ $suffix_cells{ $length }{ cell_hash( [ @$seq[ ( scalar( @$seq ) - $length ) .. ( scalar( @$seq ) - 1 ) ] ] ) } }, $seq_index;
            }
            # index for next sequence
            $seq_index++;
        }
    }

    #############################################
    # start the search by the longest sequences
    #############################################
    my @new_sequences;
    my %matched_sequences;

    foreach my $length ( reverse ( 1 .. $max_length ) ) {
        if ( defined( $prefix_cells{ $length } ) and defined( $suffix_cells{ $length } ) ) {
            my %seen;
            foreach my $element ( keys %{ $prefix_cells{ $length } }, keys %{ $suffix_cells{ $length } } ) { 
                $seen{ $element }++;
            }
            my @common_sequences =  grep { $seen{ $_ } == 2 } sort keys %seen;

            # just match among the common sequences
            foreach my $common_seq ( @common_sequences ) {

                # get the first non-matched element from the list of
                # elements that have the current suffix
                my $seq_a_index;
                do {
                    $seq_a_index = pop @{ $suffix_cells{ $length }{ $common_seq } };
                } while ( defined( $seq_a_index ) and $matched_sequences{ $seq_a_index } );

                # if not defined, we have finished with this common sequence, skip to next
                next if not defined( $seq_a_index );

                # mark as matched
                $matched_sequences{ $seq_a_index }++;

                # get the first non-matched element from the list of
                # elements that have the current prefix
                my $seq_b_index;
                do {
                    $seq_b_index = pop @{ $prefix_cells{ $length }{ $common_seq } };
                } while ( defined( $seq_b_index ) and $matched_sequences{ $seq_b_index } );

                # if not defined, we have finished with this common_sequence, skip to next
                if ( not defined( $seq_b_index ) ) {
                    # undo matching of seq_a, if here it was defined
                    $matched_sequences{ $seq_a_index }--;
                    next;
                }

                # mark as matched
                $matched_sequences{ $seq_b_index }++;

                # build the new sequence as the overlapping of the previous ones
                my $new_seq = [ overlapped_sequences( 
                        $sequences->[ $seq_a_index ],
                        $sequences->[ $seq_b_index ],
                        $length 
                    ) ];

                # save it and mark the component sequenes as matched
                push @new_sequences, $new_seq;
            }
        }
    }

    ##############################################################
    # add the non-matched sequences to the list of new sequences
    ##############################################################
    push @new_sequences, map { $sequences->[ $_ ] }
        grep { not defined( $matched_sequences{ $_ } ) or not $matched_sequences{ $_ } }
        ( 0 .. scalar( @$sequences ) - 1 );

    # return the new sequence list
    return \@new_sequences;
}

# main compression function
#
# compresses an uncompressed arena into a deduplicated one
# args:
#   offsets: listref of offsets into the uncompressed arena (normally multiples of 8)
#   arena: listref of cell byte data
# returns: a 2 element list (offsets, arena)
#   comp_offsets: listref of offsets into the compressed arena in the same order as the original ones
#   comp_arena: listref of deduplicated cell byte data
sub btile_deduplicate_arena_jigsaw {
    my ( $cell_offsets, $arena, $cs ) = @_;
    $cs //= 8;

    # first, prepare all the initial $cs-byte sequences
    # @sequences is a list of listrefs
    my @sequences = map { [ @$arena[ $_ .. $_ + $cs - 1 ] ] } @$cell_offsets;

    # apply algorithm until no changes (stage 2)
    my $new_sequences = \@sequences;
    my $old_num_seqs = 0;
    while ( $old_num_seqs != scalar( @$new_sequences ) ) {
        $old_num_seqs = scalar( @$new_sequences );
        $new_sequences = jigsaw_dedupe( $new_sequences );
    }

    # stage 3: create the new arena and pointer list

    # $new_sequences is a listref of listrefs, so just deference the listref
    # and emit its elements straight away
    my @comp_arena;
    push @comp_arena, map { @$_ } @$new_sequences;

    # now create the $cs-byte sequence index
    my %sequence_index;
    foreach my $index ( 0 .. scalar( @comp_arena ) - $cs ) {
        my $cell_hash = cell_hash( [ @comp_arena[ $index .. $index + $cs - 1 ] ] );
        $sequence_index{ $cell_hash } = $index;
    }

    # now remap the original offset list into the new one
    my @comp_offsets;
    push @comp_offsets, map { $sequence_index{ cell_hash( $_ ) } } @sequences;

    # return values
    return ( \@comp_offsets, \@comp_arena );
}

# Algorithm 6 - Greedy
#
# The classic greedy for the shortest common superstring: join the two pieces
# with the longest overlap, again and again; at the end, put the pieces that
# are left one after another.  Hashes are used only to look up, so the result
# does not depend on their order: ties go to the first cells of the list
#
# A cell can be stored in any of several forms, when whoever reads it can turn
# it (the cell maps: mirrored or upside down): the first join of a cell chooses
# its form.  A cell that joins no other is stored in its first form
#
# args:
#   cells: listref of cells, all different, each one a listref of its
#     forms, byte strings of the same length.  The cells can have different
#     lengths if none is inside another (overlap_lists)
# returns: a 3 element list (offsets, chosen, arena)
#   offsets: listref of the offset of each cell in the arena
#   chosen: listref of the form of each cell that is there, as an index
#   arena: the bytes, as a string
sub greedy_superstring {
    my $cells = shift;

    # a piece is a chain of cells: the next cell of each one and the bytes
    # they share, the first cell of the piece that ends in each cell, and the
    # last cell of the piece that starts in each cell
    my ( @chosen, @next, @overlap, @has_previous );
    my @first = ( 0 .. $#$cells );
    my @last = ( 0 .. $#$cells );

    # the overlap of two pieces is that of the last cell of one and the first
    # cell of the other, so it is enough to go down from the longest one
    my @length = map { length( $_->[ 0 ] ) } @$cells;
    foreach my $length ( reverse( 1 .. list_max( @length ) - 1 ) ) {
        my %prefix_cells;
        foreach my $cell ( grep { not $has_previous[ $_ ] and $length[ $_ ] > $length } 0 .. $#$cells ) {
            foreach my $form ( $chosen[ $cell ] // ( 0 .. $#{ $cells->[ $cell ] } ) ) {
                push @{ $prefix_cells{ substr( $cells->[ $cell ][ $form ], 0, $length ) } }, [ $cell, $form ];
            }
        }
        CELL: foreach my $cell ( grep { not defined( $next[ $_ ] ) and $length[ $_ ] > $length } 0 .. $#$cells ) {
            foreach my $form ( $chosen[ $cell ] // ( 0 .. $#{ $cells->[ $cell ] } ) ) {
                my $candidates = $prefix_cells{ substr( $cells->[ $cell ][ $form ], -$length ) } or next;
                foreach my $index ( 0 .. $#$candidates ) {
                    # not the start of this same piece, nor one that was joined
                    # or got another form after the index was made
                    my ( $next, $next_form ) = @{ $candidates->[ $index ] };
                    next if $next == $first[ $cell ] or $has_previous[ $next ] or ( $chosen[ $next ] // $next_form ) != $next_form;
                    splice( @$candidates, $index, 1 );
                    ( $chosen[ $cell ], $chosen[ $next ] ) = ( $form, $next_form );
                    $next[ $cell ] = $next;
                    $overlap[ $next ] = $length;
                    $has_previous[ $next ] = 1;
                    $first[ $last[ $next ] ] = $first[ $cell ];
                    $last[ $first[ $cell ] ] = $last[ $next ];
                    next CELL;
                }
            }
        }
    }
    $chosen[ $_ ] //= 0 foreach 0 .. $#$cells;

    # emit the pieces
    my $arena = '';
    my @offsets;
    foreach my $start ( grep { not $has_previous[ $_ ] } 0 .. $#$cells ) {
        for ( my $cell = $start; defined( $cell ); $cell = $next[ $cell ] ) {
            my $length = $overlap[ $cell ] // 0;
            $offsets[ $cell ] = length( $arena ) - $length;
            $arena .= substr( $cells->[ $cell ][ $chosen[ $cell ] ], $length );
        }
    }
    return ( \@offsets, \@chosen, $arena );
}

# Compresses an uncompressed arena into a deduplicated one with the Greedy, each
# cell as it is
#
# args:
#   offsets: listref of offsets into the uncompressed arena (normally multiples of 8)
#   arena: listref of cell byte data
#   cs: cell size in bytes (optional, default 8)
# returns: a 2 element list (offsets, arena)
#   comp_offsets: listref of offsets into the compressed arena in the same order as the original ones
#   comp_arena: listref of deduplicated cell byte data
sub btile_deduplicate_arena_greedy {
    my ( $offsets, $arena, $cs ) = @_;
    $cs //= 8;

    # the cells as byte strings, and the different ones
    my $bytes = pack( 'C*', @$arena );
    my @sequences = map { substr( $bytes, $_, $cs ) } @$offsets;
    my %seen;
    my @cells = grep { not $seen{ $_ }++ } @sequences;
    return ( [], [] ) if not @cells;

    my ( $cell_offsets, undef, $comp_arena ) = greedy_superstring( [ map { [ $_ ] } @cells ] );
    my %cell_offset;
    @cell_offset{ @cells } = @$cell_offsets;
    return ( [ map { $cell_offset{ $_ } } @sequences ], [ unpack( 'C*', $comp_arena ) ] );
}

# Overlaps lists of any values and any lengths (the pointers to the cells of the
# BTILEs) with the Greedy: each value is a character of a string.  The lists that
# are inside another one are left out first, as they need nothing more
#
# args:
#   lists: listref of listrefs of values, compared as strings
# returns: a 2 element list (offsets, pool)
#   offsets: listref of the offset of each list in the pool
#   pool: listref of values
sub overlap_lists {
    my $lists = shift;
    my ( %character, @values );
    my @strings = map { join( '', map { $character{ $_ } //= chr( push( @values, $_ ) ) } @$_ ) } @$lists;

    my %is_kept;
    my $all_kept = chr( 0 );	# separates them, as no value has it
    foreach my $string ( sort { length( $b ) <=> length( $a ) } @strings ) {
        next if index( $all_kept, $string ) >= 0;
        $is_kept{ $string } = 1;
        $all_kept .= $string . chr( 0 );
    }

    # in the order of the lists, and not by length: ZX0 packs the pool better
    my ( undef, undef, $pool ) = greedy_superstring( [ map { [ $_ ] } grep { delete( $is_kept{ $_ } ) } @strings ] );
    return ( [ map { index( $pool, $_ ) } @strings ], [ map { $values[ ord( $_ ) - 1 ] } split( //, $pool ) ] );
}

# Compresses an uncompressed arena into a deduplicated one (Best algorithm)
#
# args:
#   offsets: listref of offsets into the uncompressed arena (normally multiples of 8)
#   arena: listref of cell byte data
#   cs: cell size in bytes (optional, default 8: ZX and CPC mode 1 mono; 16
#       in CPC mode 1)
#   order: the names of the algorithms to run, the preferred one first when they
#       take the same (optional)
# returns: a 4 element list (offsets, arena, sizes, selected)
#   comp_offsets: listref of offsets into the compressed arena in the same order as the original ones
#   comp_arena: listref of deduplicated cell byte data
#   sizes: hashref with the bytes that each algorithm takes
#   selected: the name of the algorithm of the result
#
# Applies the algorithms and returns the data from the one with best results.
# Iteration 2 never was smaller than the other two (T-btile-01 has the cells of
# many games), but where it is as small it goes first, as always, so that the games
# do not change.  It is named only if the result is not also that of another one
sub btile_deduplicate_arena_best {
    my ( $offsets, $arena, $cs, @order ) = @_;
    @order = ( 'Iteration 2', 'Jigsaw', 'Greedy' ) if not @order;
    my %run = ( 'Iteration 2' => \&btile_deduplicate_arena_algo2, Jigsaw => \&btile_deduplicate_arena_jigsaw,
        Greedy => \&btile_deduplicate_arena_greedy );
    my %result = map { $_ => [ $run{ $_ }->( $offsets, $arena, $cs ) ] } @order;
    my %size = map { $_ => scalar( @{ $result{ $_ }[1] } ) } @order;
    my ( $first, @others ) = sort { $size{ $a } <=> $size{ $b } } @order;	# keeps the order if equal
    my $selected = $first;
    if ( $first eq 'Iteration 2' ) {
        my $bytes = sub { join( ' ', map { @$_ } @{ $result{ $_[0] } } ) };
        ( $selected ) = ( ( grep { $bytes->( $_ ) eq $bytes->( $first ) } @others ), $first );
    }
    delete $size{'Iteration 2'} if $selected ne 'Iteration 2';
    return ( @{ $result{ $first } }, \%size, $selected );
}

1;
