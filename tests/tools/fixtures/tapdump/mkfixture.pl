#!/usr/bin/env perl
# Writes the T-tapdump-01 fixture TAP to the file named as argument
# (tests/tools/fixtures/tapdump/fixture.tap).  See README in this directory.
#
# A TAP block is: 2-byte little-endian length (flag + data + checksum), a flag
# byte (0 = header, 255 = data), the data, and a checksum byte (XOR of the flag
# and all data bytes).  A header's data is 17 bytes: type (0 PROGRAM, 1 number
# array, 2 string array, 3 CODE), 10-byte space-padded name, data length,
# param1, param2 (16-bit little-endian each).

use strict;
use warnings;

( scalar( @ARGV ) == 1 ) or die "usage: $0 <out.tap>\n";

sub block {
    my ( $flag, $data, $bad_cksum ) = @_;
    my $cksum = $flag;
    $cksum ^= $_ for unpack( 'C*', $data );
    $cksum ^= 0xFF if $bad_cksum;
    return pack( 'v C', length( $data ) + 2, $flag ) . $data . pack( 'C', $cksum );
}

sub header {
    my ( $type, $name, $length, $param1, $param2 ) = @_;
    return block( 0, pack( 'C A10 v v v', $type, $name, $length, $param1, $param2 ) );
}

my $basic  = pack( 'C*', 0x00, 0x0A, 0x02, 0x00, 0xFB, 0x0D );                     # 10 CLS
my $code   = pack( 'C*', 0xF3, 0x3E, 0x02, 0xD3, 0xFE, 0xFB, 0xC9, 0x00 );         # di; ld a,2; out (0xfe),a; ei; ret; nop
my $numarr = pack( 'C*', 0x01, 0x01, 0x00, 0x00, 0x00, 0x05, 0x00, 0x00 );         # DIM a(1), a(1)=5
my $strarr = pack( 'C*', 0x01, 0x02, 0x00 ) . 'hi';                                 # DIM b$(2), b$="hi"
my $bank   = pack( 'C*', 0 .. 15 );

open( my $out, '>:raw', $ARGV[0] ) or die "$ARGV[0]: $!\n";
print $out
    header( 0, 'loader', length( $basic ), 10, length( $basic ) ),  # PROGRAM, LINE 10, no variables
    block( 255, $basic ),
    header( 3, 'code', length( $code ), 0x8000, 0x8000 ),           # CODE at 32768
    block( 255, $code ),
    header( 1, 'numarr', length( $numarr ), 0x8100, 0x8000 ),       # number array a(): name byte 0x81
    block( 255, $numarr ),
    header( 2, 'strarr', length( $strarr ), 0xC200, 0x8000 ),       # string array b$(): name byte 0xC2
    block( 255, $strarr ),
    block( 255, $bank ),                                            # headerless data block
    block( 255, pack( 'C*', 0xAA, 0x55, 0x01, 0x02 ), 1 );          # headerless, bad checksum
close( $out ) or die "$ARGV[0]: $!\n";
