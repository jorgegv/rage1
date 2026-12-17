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

# aytrace.pl - the AY register writes of a z88dk-ticks run (#359)
#
#   z88dk-ticks -trace ... prog.bin | aytrace.pl -h zx|cpc -f <frame-pc>
#
# Reads the -trace output of z88dk-ticks (the registers before each
# instruction, then the instruction) and decodes every OUT into the AY
# register write it makes:
#
#   zx   the Spectrum 128 ports: register select at 0xFFFD, data at 0xBFFD
#        (decoded on A15, A14 and A1, as the Spectrum does)
#   cpc  the CPC 8255 PPI: port A 0xF4xx holds the register number or the
#        value, port C 0xF6xx bits 7-6 the PSG function (11 select register,
#        10 write, 00 inactive). While the function is select or write, the
#        PSG follows port A, so a port A write in those states selects or
#        writes too (the Arkos2 player uses that).
#
# The run is cut into frames each time the program counter reaches
# <frame-pc> (hex): one output line per frame, the writes of that frame in
# order, "F<n> <reg>=<value> ..." (decimal register, hex value). Writes
# before the first frame mark are not printed. R7 is printed with bits 6-7
# masked out (-m 0 keeps them): on the CPC bit 6 must be 0 (the PSG port is
# the keyboard input), on the ZX it does not matter, so players differ there.
#
# Only the OUT forms "out (c),r", "out (c),0" and "out (n),a" are decoded; a
# block OUT (outi, otir...) stops the decoder with an error, as its value is
# not in the trace.

use strict;
use warnings;
use Getopt::Std;

my %opt;
getopts( 'h:f:m:', \%opt ) or die "usage: aytrace.pl -h zx|cpc -f <frame-pc> [-m <R7 mask>]\n";
my $hw = $opt{h} // '';
$hw eq 'zx' or $hw eq 'cpc' or die "aytrace.pl: -h zx|cpc\n";
defined( $opt{f} ) or die "aytrace.pl: -f <frame-pc> (hex) missing\n";
my $frame_pc = hex( $opt{f} );
my $r7_mask = defined( $opt{m} ) ? hex( $opt{m} ) : 0x3f;

my ( $pc, $af, $bc, $de, $hl ) = ( 0, 0, 0, 0, 0 );
my ( $latch, $function, $selected ) = ( 0, 0, 0 );
my $frame = -1;
my @writes;

sub end_frame {
    print "F$frame @writes\n" if $frame >= 0;
    @writes = ();
}

sub ay_write {
    my ( $reg, $value ) = @_;
    $value &= $r7_mask if $reg == 7;
    push @writes, sprintf( "%d=%02X", $reg, $value );
}

# an OUT of $value to $port
sub port_out {
    my ( $port, $value ) = @_;
    if ( $hw eq 'zx' ) {
        if ( ( $port & 0xc002 ) == 0xc000 ) {
            $selected = $value & 0x0f;
        } elsif ( ( $port & 0xc002 ) == 0x8000 ) {
            ay_write( $selected, $value );
        }
        return;
    }
    my $b = $port >> 8;
    if ( $b == 0xf4 ) {
        $latch = $value;
        if    ( $function == 0xc0 ) { $selected = $latch & 0x0f; }
        elsif ( $function == 0x80 ) { ay_write( $selected, $latch ); }
    } elsif ( $b == 0xf6 ) {
        $function = $value & 0xc0;
        if    ( $function == 0xc0 ) { $selected = $latch & 0x0f; }
        elsif ( $function == 0x80 ) { ay_write( $selected, $latch ); }
    }
}

while ( my $line = <STDIN> ) {
    if ( $line =~ /^pc=([0-9A-F]{4}),.*\bbc=([0-9A-F]{4}),\s+de=([0-9A-F]{4}),\s+hl=([0-9A-F]{4}),\s+af=([0-9A-F]{4})/ ) {
        ( $pc, $bc, $de, $hl, $af ) = map { hex } ( $1, $2, $3, $4, $5 );
        if ( $pc == $frame_pc ) {
            end_frame();
            $frame++;
        }
        next;
    }
    next if $line !~ /^\s+(out\w*|ot\w+)\s*(\S*)/;
    my ( $op, $args ) = ( $1, $2 );
    if ( $op ne 'out' ) {
        die "aytrace.pl: block OUT '$op' at pc " . sprintf( '%04X', $pc ) . " cannot be decoded\n";
    }
    my %r = (
        a => $af >> 8, b => $bc >> 8, c => $bc & 0xff, d => $de >> 8,
        e => $de & 0xff, h => $hl >> 8, l => $hl & 0xff, 0 => 0,
    );
    if ( $args =~ /^\(c\),([abcdehl0])$/ ) {
        port_out( $bc, $r{ $1 } );
    } elsif ( $args =~ /^\(\$([0-9a-f]+)\),a$/i ) {
        port_out( ( $r{a} << 8 ) | hex( $1 ), $r{a} );
    } else {
        die "aytrace.pl: unknown OUT form '$op $args' at pc " . sprintf( '%04X', $pc ) . "\n";
    }
}
end_frame();
