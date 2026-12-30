################################################################################
##
## RAGE1 - Retro Adventure Game Engine, release 1
## (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
##
## This code is published under a GNU GPL license version 3 or later.  See
## LICENSE file in the distribution for details.
##
################################################################################

package RAGE::DSK;

# disc images (.dsk) for the Spectrum +3 (#532), as the dsktool.pl of zxtools
# writes them: one side, 40 tracks of 9 sectors of 512 bytes

use strict;
use warnings;

require Exporter;
our @ISA	= qw( Exporter );
our @EXPORT_OK	= qw( dsk_image DSK_TRACKS DSK_SECTORS DSK_SECTOR_SIZE DSK_SIZE );

use constant {
    DSK_TRACKS		=> 40,
    DSK_SECTORS		=> 9,
    DSK_SECTOR_SIZE	=> 512,
    DSK_SIZE		=> 40 * 9 * 512,
};

my $filler = "\xE5";

# returns the bytes of the .dsk file of a disc.  $data is its contents, track
# 0 first, each one from its sector 1 to its sector 9; the rest of the disc
# is filled with 0xE5.  $order, optional, is the order of the sectors around each
# track, a list of their numbers, and $shift how many places later than the
# track before it each track starts; without them, 1 to 9 in every track
sub dsk_image {
    my ( $data, $order, $shift ) = @_;
    my @order = $order ? @$order : 1 .. DSK_SECTORS;
    $shift //= 0;
    length( $data ) <= DSK_SIZE or
        die sprintf( "** Error: %d bytes do not fit in a disc of %d bytes: %d bytes too many\n",
            length( $data ), DSK_SIZE, length( $data ) - DSK_SIZE );
    $data .= $filler x ( DSK_SIZE - length( $data ) );
    my $track_size = DSK_SECTORS * DSK_SECTOR_SIZE;

    # disc information block: 256 bytes, with the size of a track and its header
    my $image = pack( 'a34 a14 C C v x204', "MV - CPCEMU Disk-File\r\nDisk-Info\r\n", 'DSKTOOL.ZXJOGV',
        DSK_TRACKS, 1, 256 + $track_size );
    foreach my $track ( 0 .. DSK_TRACKS - 1 ) {
        # track information block: 256 bytes, with 8 bytes per sector.  The size
        # of a sector is 128 << 2; 0x2A is the gap used to read and write
        my $header = pack( 'a12 x4 C C x2 C C C a', "Track-Info\r\n", $track, 0, 2, DSK_SECTORS, 0x2A, $filler );
        my @sectors = map { $order[ ( $_ - $shift * $track ) % DSK_SECTORS ] } 0 .. DSK_SECTORS - 1;
        $header .= pack( 'C4 x4', $track, 0, $_, 2 ) foreach @sectors;
        $image .= pack( 'a256', $header );
        $image .= substr( $data, $track * $track_size + ( $_ - 1 ) * DSK_SECTOR_SIZE, DSK_SECTOR_SIZE ) foreach @sectors;
    }
    return $image;
}

1;
