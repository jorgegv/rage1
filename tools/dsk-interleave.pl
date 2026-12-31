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

# dsk-interleave.pl <file.dsk>: puts the sectors of each track of a CPC disc
# image in the order in which the CPC formats its discs, 1 6 2 7 3 8 4 9 5,
# in the same file.  Each track starts two places later than the one before
# it: that shift is ours, not the CPC's.  The sectors keep their numbers and
# their data, so the files on the disc do not change.
#
# z88dk-appmake writes them as 1 2 3 4 5 6 7 8 9 in every track.  AMSDOS reads
# them one by one and is not ready for the next one in time, so in that order
# it waits a whole turn of the disc, 0.2 seconds, for almost every sector.
# The two places are the time that the head takes to go to the next track
# (doc/design/CPC-LOADERS.md).
#
# It also frees the empty entries of the directory.  z88dk-appmake writes one,
# all zeros, after each file of 16 blocks (from 15,361 to 16,384 bytes with its
# header), or of 32, 48..., and CAT shows it as a file with no name and 0K:
# a free entry is all 0xE5.

use strict;
use warnings;

@ARGV == 1 or die "usage: $0 <file.dsk>\n";
my ( $file ) = @ARGV;

open( my $in, '<:raw', $file ) or die "$file: $!\n";
my $dsk = do { local $/; <$in> };
close( $in );

# the header of the image: 256 bytes, with the number of tracks and of sides,
# and the size of each track / 256; the header of a track, the first 256 bytes
# of it: the size and the number of its sectors, and 8 bytes for each one, its
# number the third
$dsk =~ /^EXTENDED CPC DSK/ or die "$file: not a disc image of z88dk-appmake\n";
my ( $tracks, $sides ) = unpack( 'x48 C C', $dsk );
my $pos = 256;

foreach my $t ( 0 .. $tracks * $sides - 1 ) {
    my $track_size = 256 * ord( substr( $dsk, 0x34 + $t, 1 ) );
    $pos + $track_size <= length( $dsk ) or die "$file: track $t: the image is cut\n";
    my ( $size, $num ) = unpack( 'x20 C C', substr( $dsk, $pos, $track_size ) );
    $size = 128 << $size;
    256 + $num * $size == $track_size or die "$file: track $t: unexpected sectors\n";
    my @sectors = sort { ord( substr( $a->[0], 2 ) ) <=> ord( substr( $b->[0], 2 ) ) }
        map { [ substr( $dsk, $pos + 0x18 + 8 * $_, 8 ), substr( $dsk, $pos + 256 + $size * $_, $size ) ] } 0 .. $num - 1;
    # the directory of a disc in the system format, the only one that the builds
    # make: 64 entries of 32 bytes in sectors 0x41 to 0x44 of track 2
    if ( $t == 2 && $num >= 4 && ord( substr( $sectors[ 0 ][ 0 ], 2 ) ) == 0x41 ) {
        foreach my $sector ( @sectors[ 0 .. 3 ] ) {
            foreach my $entry ( 0 .. $size / 32 - 1 ) {
                substr( $sector->[1], 32 * $entry, 32 ) = "\xE5" x 32 if substr( $sector->[1], 32 * $entry, 32 ) eq "\0" x 32;
            }
        }
    }
    # the first half goes in the even places, the second in the odd ones,
    # from place 2 * $t on
    my $half = int( ( $num + 1 ) / 2 );
    foreach my $i ( 0 .. $num - 1 ) {
        my $sector = $sectors[ $i % 2 ? $half + ( $i - 1 ) / 2 : $i / 2 ];
        my $place = ( $i + 2 * $t ) % $num;
        substr( $dsk, $pos + 0x18 + 8 * $place, 8 ) = $sector->[0];
        substr( $dsk, $pos + 256 + $size * $place, $size ) = $sector->[1];
    }
    $pos += $track_size;
}

open( my $out, '>:raw', $file ) or die "$file: $!\n";
print $out $dsk;
close( $out ) or die "$file: $!\n";
