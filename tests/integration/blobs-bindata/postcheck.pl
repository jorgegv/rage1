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

# POSTCHECK of I-blobs-bindata (TEST-PLAN.md 7):
#
#   postcheck.pl <run dir>
#
# games/blobs stores game_data/png/loading_screen.scr as BINARY_DATA
# SYMBOL=binary_stored_screen COMPRESS=1 CODESET=0. The script dumped the
# guest's memory at that symbol while codeset 0 was paged in (run.log,
# between "BINDATA BEGIN" and "BINDATA END": dump_mem lines "ADDR: bytes").
# Decompressed as ZX0 (the format z88dk-zx0 writes, which the engine's
# dzx0_standard reads; decoder below), those bytes must give the source file
# exactly, and the compressed stream must be as long as the array datagen
# declared for the symbol (uint8_t binary_stored_screen[ N ] in the build's
# generated codeset source, in the build cache). Prints the CASE line.

use strict;
use warnings;

my $dir = shift // die "usage: postcheck.pl <run dir>\n";
my $id = 'I-blobs-bindata';
my $src = 'games/blobs/game_data/png/loading_screen.scr';
my $gen = 'tests/results/integration/blobs/build/generated/codesets';

sub verdict {
    my $why = shift;
    print defined( $why ) ? "CASE $id FAIL $why\n" : "CASE $id PASS\n";
    exit 0;
}

# dzx0( $bytes ) -> ( $output, $consumed ): the ZX0 decoder of z88dk 2.5's
# z88dk-dzx0 (src/zx0/dzx0.c, "DZX0 v2.2", the format z88dk-zx0 writes
# without -c: ZX0 v2, whose offset MSB has its Elias gamma bits inverted,
# #271); dies on a stream that ends early or copies from before the output
sub dzx0 {
    my @in = unpack( 'C*', shift );
    my ( $pos, $mask, $bits, $last, $back, $off ) = ( 0, 0, 0, 0, 0, 1 );
    my $out = '';
    my $byte = sub {
        die "the stream ends early\n" if $pos > $#in;
        return $last = $in[ $pos++ ];
    };
    my $bit = sub {
        if ( $back ) { $back = 0; return $last & 1 }
        $mask >>= 1;
        if ( !$mask ) { $mask = 128; $bits = $byte->() }
        return ( $bits & $mask ) ? 1 : 0;
    };
    my $gamma = sub {
        my $inv = shift // 0;
        my $v = 1;
        while ( !$bit->() ) {
            $v = ( $v << 1 ) | ( $bit->() ^ $inv );
            die "bad Elias gamma code\n" if $v > 0x10000;
        }
        return $v;
    };
    my $copy = sub {
        my ( $o, $n ) = @_;
        die "offset $o before the start of the output\n" if $o > length( $out );
        $out .= substr( $out, -$o, 1 ) for 1 .. $n;
    };
    my $new = 0;
    while ( 1 ) {
        if ( !$new ) {
            # literals, then a copy from the last offset or a new one
            $out .= chr( $byte->() ) for 1 .. $gamma->();
            $new = $bit->();
            next if $new;
            $copy->( $off, $gamma->() );
            $new = $bit->();
        } else {
            my $msb = $gamma->( 1 );
            return ( $out, $pos ) if $msb == 256;
            $off = ( ( $msb - 1 ) << 7 ) + 128 - ( $byte->() >> 1 );
            $back = 1;
            $copy->( $off, $gamma->() + 1 );
            $new = $bit->();
        }
    }
}

# the dumped bytes, in address order
open( my $fh, '<', "$dir/run.log" ) or verdict( "no run.log in $dir" );
my ( $in, $start, $next, $dump ) = ( 0, undef, undef, '' );
while ( my $line = <$fh> ) {
    $line =~ s/\s*\[client \d+\]\s*$//;
    if ( $line =~ /\] BINDATA BEGIN (0x[0-9A-Fa-f]+)/ ) { $in = 1; $start = hex( $1 ); $next = $start; next }
    if ( $line =~ /\] BINDATA END/ ) { $in = 0; next }
    next unless $in && $line =~ /\] ([0-9A-F]{4}): ((?:[0-9A-F]{2} ?)+)$/;
    hex( $1 ) == $next or verdict( sprintf( 'dump line at %s, expected %04X', $1, $next ) );
    my @b = map { hex } split( ' ', $2 );
    $dump .= pack( 'C*', @b );
    $next += @b;
}
close $fh;
defined( $start ) && length( $dump ) or verdict( 'no BINDATA dump in run.log' );

# the declared size
my $size;
for my $c ( glob( "$gen/*.c $gen/*/*.c" ) ) {
    open( my $g, '<', $c ) or next;
    while ( <$g> ) { $size = $1 if /binary_stored_screen\s*\[\s*(\d+)\s*\]/ }
    close $g;
}
defined( $size ) or verdict( "no declaration of binary_stored_screen in $gen" );

my $want = do { open( my $s, '<:raw', $src ) or die "postcheck.pl: $src: $!\n"; local $/; <$s> };
my ( $got, $used ) = eval { dzx0( $dump ) };
defined( $got ) or verdict( sprintf( 'the %d bytes at %04X are not a ZX0 stream: %s', length( $dump ), $start, $@ =~ s/\n//r ) );
$got eq $want or verdict( sprintf( 'the bytes at %04X decompress to %d bytes that are not %s (%d bytes)',
    $start, length( $got ), $src, length( $want ) ) );
$used == $size or verdict( "the ZX0 stream is $used bytes, binary_stored_screen is declared with $size" );
verdict( undef );
