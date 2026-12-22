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
#   cpcscr.pl -b <main.map> <run.sna> <out.cpcscr>
#                                        extract it without the sprites (#482)
#   cpcscr.pl -c <ref.cpcscr> <got.cpcscr>
#                                        compare two screen states
#   cpcscr.pl -t <got.cpcscr> <rom> <row> <col> <ink> <paper> <text>
#                                        check that <text> is drawn in the
#                                        ROM font (#447)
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
# Without the sprites (-b, #482): each cell of JSP's grid shows the tile
# JSP's background tile table (BTT) holds for it, the screen as JSP would
# draw it with no sprite on it.  main.map, the build's map file, gives the
# table's address (_jsp_btt) and its size (up to _jsp_ftt, 2 bytes a cell:
# 25 rows of 80, 40 or 20 cells), and each cell is 8 lines of 80 / columns
# byte columns at row * 80 + column * bytes of the screen page, its tile 8
# bytes a byte column (the layout of JSP's modes 0, 1 and 2 and their FAST
# and IMASK variants; a 1_MONO build, whose map defines CPC_MODE1_MONO, is
# refused).  The CPU addresses are read through the snapshot's RAM
# configuration (SNA offset 0x41).  Fails if fewer than 9 in 10 of the
# cells whose tile is not blank already show it on the screen: the layout
# is not the build's, or the snapshot was taken while JSP was drawing.
#
# Compare: exit 0 if the files are equal, 1 if they differ (one line per
# kind of difference on stdout), 2 on errors (stderr).  The inks of the pens
# the screen mode does not show are not compared (#482): pens 4-15 in mode 1
# (and 3), 2-15 in mode 2, when both files have that mode.  The firmware
# flashes pens 14 and 15, and a game that leaves them alone keeps the inks
# of the frame in which it switched the firmware off.
#
# Text (#447): the cells from <row>, <col> on (character cells of the
# screen mode: 8 lines of 2, 4 or 8 bytes in mode 0, 1 or 2, from the CRTC
# start address) must each show the glyph of their character of <text> in
# the 8x8 font of the lower ROM file <rom> (at 0x3800): one font pixel per
# screen pixel, pen <ink> where the font pixel is set, <paper> where it is
# not.  Exit 0 if they do, 1 if not (the first wrong cell on stdout, its
# lines as pens and the expected ones), 2 on errors.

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

# the RAM blocks the CPU sees at 0x0000, 0x4000, 0x8000 and 0xC000 in each
# of the 6128's RAM configurations
my %BLOCKS = (
    0 => [ 0, 1, 2, 3 ], 1 => [ 0, 1, 2, 7 ], 2 => [ 4, 5, 6, 7 ], 3 => [ 0, 3, 2, 7 ],
    4 => [ 0, 4, 2, 3 ], 5 => [ 0, 5, 2, 3 ], 6 => [ 0, 6, 2, 3 ], 7 => [ 0, 7, 2, 3 ],
);

# the screen page $page (16K) of snapshot $d with each JSP cell showing its
# BTT tile (-b)
sub background {
    my ( $d, $map, $page ) = @_;
    my %sym;
    open( my $mf, '<', $map ) or die "cpcscr.pl: $map: $!\n";
    while ( <$mf> ) {
        my @f = split;
        $sym{ $f[0] } = hex( substr( $f[2], 1 ) ) if @f > 4 and $f[0] =~ /^(_jsp_[bf]tt|CPC_MODE1_MONO)$/ and $f[1] eq '=' and $f[2] =~ /^\$[0-9A-Fa-f]{1,4}$/;
    }
    close( $mf );
    !defined( $sym{ CPC_MODE1_MONO } ) or die "cpcscr.pl: $map: a 1_MONO build: its tile layout is not handled\n";
    for ( qw( _jsp_btt _jsp_ftt ) ) {
        defined( $sym{ $_ } ) or die "cpcscr.pl: $map: no symbol $_\n";
    }
    my $cells = ( $sym{ _jsp_ftt } - $sym{ _jsp_btt } ) / 2;
    my $cols = $cells / 25;
    grep { $_ == $cols } ( 20, 40, 80 ) or die "cpcscr.pl: $map: a BTT of $cells cells is not 25 rows of 20, 40 or 80\n";
    my $bytes = 80 / $cols;    # byte columns a cell
    my $cfg = ord( substr( $d, 0x41, 1 ) ) & 0x3F;
    $cfg < 8 or die "cpcscr.pl: RAM configuration $cfg (expansion RAM) not handled\n";
    my $ram = length( $d ) - 0x100;
    my $peek = sub {    # the bytes at a CPU address
        my ( $a, $n ) = @_;
        my $r = '';
        for ( 0 .. $n - 1 ) {
            my $x = ( $a + $_ ) & 0xFFFF;
            my $o = $BLOCKS{ $cfg }[ $x >> 14 ] * 0x4000 + ( $x & 0x3FFF );
            $o < $ram or die "cpcscr.pl: address $x is beyond the snapshot's RAM\n";
            $r .= substr( $d, 0x100 + $o, 1 );
        }
        return $r;
    };
    my $scr = substr( $d, 0x100 + $page * 0x4000, 0x4000 );
    my ( $drawn, $same ) = ( 0, 0 );
    for my $cell ( 0 .. $cells - 1 ) {
        my $tile = $peek->( unpack( 'v', $peek->( $sym{ _jsp_btt } + 2 * $cell, 2 ) ), 8 * $bytes );
        my $base = int( $cell / $cols ) * 80 + ( $cell % $cols ) * $bytes;
        my $was = '';
        for my $k ( 0 .. $bytes - 1 ) {
            for my $l ( 0 .. 7 ) {
                $was .= substr( $scr, $base + $k + $l * 0x800, 1 );
                substr( $scr, $base + $k + $l * 0x800, 1 ) = substr( $tile, $k * 8 + $l, 1 );
            }
        }
        next if $tile eq "\0" x length( $tile );
        $drawn++;
        $same++ if $was eq $tile;
    }
    $drawn and $same * 10 >= $drawn * 9 or die "cpcscr.pl: $same of the $drawn cells whose BTT tile is not blank show it on the screen: not JSP's layout of this build, or JSP was drawing\n";
    return $scr;
}

sub extract {
    my ( $sna, $out, $map ) = @_;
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
        . ( defined( $map ) ? background( $d, $map, $page ) : substr( $d, 0x100 + $page * 0x4000, 0x4000 ) );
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
    my @out;
    push @out, "mode $g[0], reference $r[0]\n" if $r[0] != $g[0];
    # the pens the mode shows (all of them if the modes differ)
    my $pens = $r[0] == $g[0] ? ( 16, 4, 2, 4 )[ $r[0] & 3 ] : 16;
    for my $i ( 1 .. 17 ) {
        next if $i <= 16 and $i - 1 >= $pens;
        push @out, sprintf( "%s: ink %d, reference %d\n", $i == 17 ? 'border' : 'pen ' . ( $i - 1 ), $g[ $i ], $r[ $i ] ) if $r[ $i ] != $g[ $i ];
    }
    for my $i ( 0 .. 17 ) {
        push @out, sprintf( "CRTC R%d: 0x%02X, reference 0x%02X\n", $i, $g[ 18 + $i ], $r[ 18 + $i ] ) if $r[ 18 + $i ] != $g[ 18 + $i ];
    }
    my @diff = grep { $r[ 36 + $_ ] != $g[ 36 + $_ ] } 0 .. 16383;
    push @out, sprintf( "screen RAM: %d of 16384 bytes differ, first at offset 0x%04X\n", scalar( @diff ), $diff[0] ) if @diff;
    print @out;
    return @out ? 1 : 0;
}

# the pen of pixel x (0 = leftmost) of a screen byte in mode 0, 1 or 2
sub pixel_pen {
    my ( $mode, $b, $x ) = @_;
    if ( $mode == 0 ) {
        $b <<= $x;
        return ( ( $b >> 7 ) & 1 ) | ( ( ( $b >> 3 ) & 1 ) << 1 ) | ( ( ( $b >> 5 ) & 1 ) << 2 ) | ( ( ( $b >> 1 ) & 1 ) << 3 );
    }
    return ( ( $b >> ( 7 - $x ) ) & 1 ) | ( ( ( $b >> ( 3 - $x ) ) & 1 ) << 1 ) if $mode == 1;
    return ( $b >> ( 7 - $x ) ) & 1;
}

sub text {
    my ( $got, $rom, $row, $col, $ink, $paper, $text ) = @_;
    my $d = slurp_bin( $got );
    length( $d ) == $LEN or die "cpcscr.pl: $got: not a screen state ($LEN bytes)\n";
    my $font = slurp_bin( $rom );
    length( $font ) >= 0x4000 or die "cpcscr.pl: $rom: not a 16K ROM\n";
    my @s = unpack( 'C*', $d );
    my $mode = $s[0];
    $mode <= 2 or die "cpcscr.pl: $got: screen mode $mode\n";
    my $bpc = { 0 => 4, 1 => 2, 2 => 1 }->{ $mode };    # bytes per cell
    my $ppb = 8 / $bpc;                         # pixels per byte
    my $start = ( ( ( $s[ 18 + 12 ] & 3 ) << 8 ) | $s[ 18 + 13 ] ) * 2;
    my @c = split( //, $text );
    for my $i ( 0 .. $#c ) {
        my ( @got, @want );
        for my $l ( 0 .. 7 ) {
            my $g = ord( substr( $font, 0x3800 + 8 * ord( $c[ $i ] ) + $l, 1 ) );
            my ( $gl, $wl ) = ( '', '' );
            for my $k ( 0 .. $bpc - 1 ) {
                my $a = $l * 0x800 + ( $start + $row * 80 + ( $col + $i ) * $bpc + $k ) % 0x800;
                for my $x ( 0 .. $ppb - 1 ) {
                    $gl .= sprintf( '%x', pixel_pen( $mode, $s[ 36 + $a ], $x ) );
                    $wl .= sprintf( '%x', ( ( $g << ( $k * $ppb + $x ) ) & 0x80 ) ? $ink : $paper );
                }
            }
            push @got, $gl;
            push @want, $wl;
        }
        if ( "@got" ne "@want" ) {
            printf( "cell %d,%d '%s': pens %s, expected %s\n", $row, $col + $i, $c[ $i ], join( '/', @got ), join( '/', @want ) );
            return 1;
        }
    }
    return 0;
}

my $status = eval {
    if ( @ARGV == 3 and $ARGV[0] eq '-c' ) {
        compare( @ARGV[ 1, 2 ] );
    } elsif ( @ARGV == 8 and $ARGV[0] eq '-t' ) {
        text( @ARGV[ 1 .. 7 ] );
    } elsif ( @ARGV == 2 and $ARGV[0] !~ /^-/ ) {
        extract( @ARGV );
        0;
    } elsif ( @ARGV == 4 and $ARGV[0] eq '-b' ) {
        extract( @ARGV[ 2, 3, 1 ] );
        0;
    } else {
        die "usage: cpcscr.pl <run.sna> <out.cpcscr> | cpcscr.pl -b <main.map> <run.sna> <out.cpcscr>\n"
          . "     | cpcscr.pl -c <ref.cpcscr> <got.cpcscr>\n"
          . "     | cpcscr.pl -t <got.cpcscr> <rom> <row> <col> <ink> <paper> <text>\n";
    }
};
if ( not defined $status ) {
    print STDERR $@;
    exit 2;
}
exit $status;
