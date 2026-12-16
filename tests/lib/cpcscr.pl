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

# cpcscr.pl - the emulated CPC screen of a Caprice32 snapshot, for tier C
# (doc/testing/TEST-PLAN.md §7a)
#
#   cpcscr.pl <run.sna> <out.cpcscr>     extract the screen state
#   cpcscr.pl -c <ref.cpcscr> <got.cpcscr>
#                                        compare two screen states
#
# A .cpcscr file holds what decides the picture, read from the snapshot (SNA
# version 1 or later, as cap32 writes it: a 256-byte header, then the RAM):
#   1 byte      the screen mode (gate array, low 2 bits of its ROM/mode
#               register)
#   17 bytes    the gate array inks: pens 0-15 and the border (hardware
#               colour numbers)
#   18 bytes    CRTC registers R0-R17
#   16384 bytes the 16K page of RAM the CRTC shows (bits 4-5 of R12)
# It does not depend on how the emulator renders the picture (scaling,
# filters, window size): only on the emulated machine.
#
# Compare: exit 0 if the files are equal, 1 if they differ (one line per
# kind of difference on stdout), 2 on errors (stderr).

use strict;
use warnings;

my $LEN = 1 + 17 + 18 + 16384;

sub slurp_bin {
    my $f = shift;
    open( my $fh, '<:raw', $f ) or die "cpcscr.pl: $f: $!\n";
    local $/;
    my $d = <$fh>;
    close( $fh );
    return $d // '';
}

sub extract {
    my ( $sna, $out ) = @_;
    my $d = slurp_bin( $sna );
    substr( $d, 0, 8 ) eq 'MV - SNA' or die "cpcscr.pl: $sna: not an SNA snapshot\n";
    my $ram_kb = unpack( 'v', substr( $d, 0x6B, 2 ) );
    length( $d ) >= 0x100 + $ram_kb * 1024 and $ram_kb >= 64
        or die "cpcscr.pl: $sna: short snapshot ($ram_kb K of RAM announced, " . length( $d ) . " bytes)\n";
    my @crtc = unpack( 'C18', substr( $d, 0x43, 18 ) );
    my $page = ( $crtc[12] >> 4 ) & 3;
    my $state = pack( 'C', ord( substr( $d, 0x40, 1 ) ) & 3 )
        . substr( $d, 0x2F, 17 )
        . substr( $d, 0x43, 18 )
        . substr( $d, 0x100 + $page * 0x4000, 0x4000 );
    open( my $fh, '>:raw', $out ) or die "cpcscr.pl: $out: $!\n";
    print $fh $state;
    close( $fh ) or die "cpcscr.pl: $out: $!\n";
}

sub compare {
    my ( $ref, $got ) = map { slurp_bin( $_ ) } @_;
    for ( [ $_[0], $ref ], [ $_[1], $got ] ) {
        length( $_->[1] ) == $LEN or die "cpcscr.pl: $_->[0]: not a screen state ($LEN bytes)\n";
    }
    return 0 if $ref eq $got;
    my @r = unpack( 'C*', $ref );
    my @g = unpack( 'C*', $got );
    print "mode $g[0], reference $r[0]\n" if $r[0] != $g[0];
    for my $i ( 1 .. 17 ) {
        printf( "%s: ink %d, reference %d\n", $i == 17 ? 'border' : 'pen ' . ( $i - 1 ), $g[ $i ], $r[ $i ] ) if $r[ $i ] != $g[ $i ];
    }
    for my $i ( 0 .. 17 ) {
        printf( "CRTC R%d: 0x%02X, reference 0x%02X\n", $i, $g[ 18 + $i ], $r[ 18 + $i ] ) if $r[ 18 + $i ] != $g[ 18 + $i ];
    }
    my @diff = grep { $r[ 36 + $_ ] != $g[ 36 + $_ ] } 0 .. 16383;
    printf( "screen RAM: %d of 16384 bytes differ, first at offset 0x%04X\n", scalar( @diff ), $diff[0] ) if @diff;
    return 1;
}

my $status = eval {
    if ( @ARGV == 3 and $ARGV[0] eq '-c' ) {
        compare( @ARGV[ 1, 2 ] );
    } elsif ( @ARGV == 2 and $ARGV[0] !~ /^-/ ) {
        extract( @ARGV );
        0;
    } else {
        die "usage: cpcscr.pl <run.sna> <out.cpcscr> | cpcscr.pl -c <ref.cpcscr> <got.cpcscr>\n";
    }
};
if ( not defined $status ) {
    print STDERR $@;
    exit 2;
}
exit $status;
