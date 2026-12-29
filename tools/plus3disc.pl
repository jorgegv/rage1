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

# plus3disc.pl <files.txt> <file.dsk>: writes the image of a +3DOS disc, of
# 180K, with the files of the list, one per line (#532):
#
#   <name on the disc> <address> <file>	a CODE file
#   <name on the disc> basic <file.tap>	the BASIC program in a TAP of bas2tap
#
# Each file gets the header of +3DOS, so that BASIC can LOAD it.  z88dk-appmake
# +cpmdisk is not used: it always names its first file *.COM, adds no headers,
# and leaves an empty name in the directory after a file of exactly 16K.

use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/../lib";

use RAGE::DSK qw( dsk_image DSK_TRACKS DSK_SECTORS DSK_SECTOR_SIZE );

# the format of the +3: track 0 is reserved, then blocks of 1K; the first two
# are the directory, 64 entries of 32 bytes, each one for up to 16 blocks
my $track_size	= DSK_SECTORS * DSK_SECTOR_SIZE;
my $blocks	= int( ( DSK_TRACKS - 1 ) * $track_size / 1024 );
my $dir_blocks	= 2;

sub read_file {
    my ( $file ) = @_;
    open my $fh, '<:raw', $file or
        die "** Error: could not open $file for reading: $!\n";
    local $/;
    my $bytes = <$fh>;
    close $fh;
    return $bytes;
}

# the header of +3DOS, 128 bytes: the type and the two parameters are those of
# the header of a tape
sub with_header {
    my ( $type, $param1, $param2, $data ) = @_;
    my $header = pack( 'a8 C C C V C v v v x105', 'PLUS3DOS', 0x1A, 1, 0, 128 + length( $data ), $type, length( $data ), $param1, $param2 );
    return $header . chr( unpack( '%8C*', $header ) ) . $data;
}

@ARGV == 2 or
    die "usage: $0 <files.txt> <file.dsk>\n";
my ( $list_file, $dsk_file ) = @ARGV;

my ( $directory, $data, $num_files ) = ( '', '', 0 );
my $next_block = $dir_blocks;
foreach my $line ( split( /\n/, read_file( $list_file ) ) ) {
    my ( $name, $address, $file ) = split( ' ', $line, 3 );
    $name =~ /^[A-Z0-9]{1,8}$/ or
        die "** Error: '$name' is not a name for a file of the disc\n";
    my $bytes = read_file( $file );
    if ( $address eq 'basic' ) {
        # the TAP: 2 bytes of size, flag, the header (type, name, size, two
        # parameters) and checksum; 2 bytes of size, flag, program, checksum
        my ( $size, $param1, $param2 ) = unpack( 'x14 v v v', $bytes );
        $bytes = with_header( 0, $param1, $param2, substr( $bytes, 24, $size ) );
    } else {
        $bytes = with_header( 3, hex( $address ), 0, $bytes );
    }

    my $size = length( $bytes );
    my $file_blocks = int( ( $size + 1023 ) / 1024 );
    foreach my $entry ( 0 .. int( ( $file_blocks - 1 ) / 16 ) ) {
        my $records = int( ( $size - $entry * 16384 + 127 ) / 128 );
        $records = 128 if $records > 128;
        my $first = $entry * 16;
        my $last = ( $first + 15 < $file_blocks ? $first + 15 : $file_blocks - 1 );
        $directory .= pack( 'C A8 A3 C x2 C a16', 0, $name, '', $entry, $records,
            pack( 'C*', map { ( $next_block + $_ ) & 0xFF } $first .. $last ) );
    }
    $data .= $bytes . "\x1A" x ( $file_blocks * 1024 - $size );
    $next_block += $file_blocks;
    $num_files++;
}

$next_block <= $blocks or
    die sprintf( "** Error: the files do not fit in the disc: they take %dK and it has %dK, %dK too many\n",
        $next_block - $dir_blocks, $blocks - $dir_blocks, $next_block - $blocks );
length( $directory ) <= $dir_blocks * 1024 or
    die sprintf( "** Error: too many files for the directory of the disc: %d entries, and it has %d\n",
        length( $directory ) / 32, $dir_blocks * 32 );

$directory .= "\xE5" x ( $dir_blocks * 1024 - length( $directory ) );
open my $fh, '>:raw', $dsk_file or
    die "** Error: could not open $dsk_file for writing: $!\n";
# +3DOS is not ready for the next sector until two more have passed, and needs
# four places to go to the next track.  Measured with a game of 100K, in seconds:
# in this order 20; in the order 1 to 9, 46, a turn of the disc for each sector
print $fh dsk_image( "\xE5" x $track_size . $directory . $data, [ 1, 4, 7, 2, 5, 8, 3, 6, 9 ], 4 );
close $fh;
printf "  %s: %d files, %dK, %dK free\n", $dsk_file, $num_files, $next_block - $dir_blocks, $blocks - $next_block;
