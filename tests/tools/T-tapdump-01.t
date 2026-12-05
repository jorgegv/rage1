#!/usr/bin/env perl
# T-tapdump-01: tools/tapdump.pl parses a checked-in fixture TAP correctly
# (doc/testing/TEST-PLAN.md §5.4; B-11 reads game.tap through it).
#
# The fixture tests/tools/fixtures/tapdump/fixture.tap (155 bytes) is written
# by mkfixture.pl in the same directory (see its README): PROGRAM, CODE,
# number-array and string-array headers each followed by their data block, a
# headerless data block, and a headerless block with a bad checksum.
#
# The expected output below was computed by hand from the block list in
# mkfixture.pl, not taken from tapdump.  Fields: pos = file offset of the
# block's length word; size = flag + data + checksum; cksum = the stored
# checksum byte (XOR of flag and data, except in the last block).  tapdump
# prints the stored checksum but does not verify it, so the bad checksum can
# only be checked as its raw value (252; the correct one would be 3).
# "Variable Name" is the raw name byte (header byte 14) in decimal.

use strict;
use warnings;
use FindBin;
use File::Temp qw( tempdir );
use File::Compare qw( compare );
use Test::More;

my $tapdump = "$FindBin::Bin/../../tools/tapdump.pl";
my $fixdir  = "$FindBin::Bin/fixtures/tapdump";
my $tmp     = tempdir( CLEANUP => 1 );

# the checked-in fixture is what its recipe produces
is( system( $^X, "$fixdir/mkfixture.pl", "$tmp/regen.tap" ), 0, 'mkfixture.pl runs' );
is( compare( "$fixdir/fixture.tap", "$tmp/regen.tap" ), 0, 'fixture.tap matches mkfixture.pl output' );

my @expected = (
    # block 0 at 0: 2 + 19 bytes; cksum 0x00^0x00^"loader    "^06 00^0a 00^06 00 = 0x1B
    [ 'PROGRAM header',
      'Block #0: pos = 0, size = 19, flag = 0 (header), cksum = 27',
      '  [Header] Type: PROGRAM, File Name: "loader    ", Length: 6, Autostart: 10, Program Length: 6' ],
    # block 1 at 21: 10 CLS, 6 bytes; cksum 0xFF^00 0A 02 00 FB 0D = 0x01
    [ 'PROGRAM data',
      'Block #1: pos = 21, size = 8, flag = 255 (data), cksum = 1',
      '  [Data] Size: 6' ],
    # block 2 at 31: cksum 0x00^0x03^"code      "^08 00^00 80^00 80 = 0x06
    [ 'CODE header',
      'Block #2: pos = 31, size = 19, flag = 0 (header), cksum = 6',
      '  [Header] Type: CODE, File Name: "code      ", Length: 8, Start Address: 32768 (0x8000)' ],
    # block 3 at 52: cksum 0xFF^F3 3E 02 D3 FE FB C9 00 = 0x2F
    [ 'CODE data',
      'Block #3: pos = 52, size = 10, flag = 255 (data), cksum = 47',
      '  [Data] Size: 8' ],
    # block 4 at 64: cksum 0x00^0x01^"numarr    "^08 00^00 81^00 80 = 0x1F; name byte 0x81
    [ 'number array header',
      'Block #4: pos = 64, size = 19, flag = 0 (header), cksum = 31',
      '  [Header] Type: NUMVAR, File Name: "numarr    ", Length: 8, Variable Name: 129' ],
    # block 5 at 85: cksum 0xFF^01 01 00 00 00 05 00 00 = 0xFA
    [ 'number array data',
      'Block #5: pos = 85, size = 10, flag = 255 (data), cksum = 250',
      '  [Data] Size: 8' ],
    # block 6 at 97: cksum 0x00^0x02^"strarr    "^05 00^00 C2^00 80 = 0x51; name byte 0xC2
    [ 'string array header',
      'Block #6: pos = 97, size = 19, flag = 0 (header), cksum = 81',
      '  [Header] Type: STRVAR, File Name: "strarr    ", Length: 5, Variable Name: 194' ],
    # block 7 at 118: cksum 0xFF^01 02 00 68 69 = 0xFD
    [ 'string array data',
      'Block #7: pos = 118, size = 7, flag = 255 (data), cksum = 253',
      '  [Data] Size: 5' ],
    # block 8 at 127: bytes 0..15, cksum 0xFF^0 = 0xFF
    [ 'headerless data',
      'Block #8: pos = 127, size = 18, flag = 255 (data), cksum = 255',
      '  [Data] Size: 16' ],
    # block 9 at 147, ends at 155: correct cksum 0xFF^AA 55 01 02 = 0x03, stored 0x03^0xFF = 0xFC
    [ 'headerless data, bad checksum',
      'Block #9: pos = 147, size = 6, flag = 255 (data), cksum = 252',
      '  [Data] Size: 4' ],
);

system( "'$^X' '$tapdump' '$fixdir/fixture.tap' >'$tmp/out' 2>'$tmp/err'" );
is( $? >> 8, 0, 'tapdump exits 0' );

open( my $fh, '<', "$tmp/out" ) or die "$tmp/out: $!";
chomp( my @out = <$fh> );
close( $fh );
open( $fh, '<', "$tmp/err" ) or die "$tmp/err: $!";
my $err = do { local $/; <$fh> } // '';
close( $fh );

is( $err, '', 'tapdump prints nothing on stderr' );
is( scalar @out, 2 * @expected, 'one Block line and one info line per block' );
for my $i ( 0 .. $#expected ) {
    my ( $what, $block, $info ) = @{ $expected[ $i ] };
    is( $out[ 2 * $i ],     $block, "block $i ($what): Block line" );
    is( $out[ 2 * $i + 1 ], $info,  "block $i ($what): info line" );
}

done_testing();
