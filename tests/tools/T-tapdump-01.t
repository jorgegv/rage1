#!/usr/bin/env perl
# T-tapdump-01: tools/tapdump.pl parses a checked-in fixture TAP correctly
# (doc/testing/TEST-PLAN.md §5.4; B-11 reads game.tap through it).
#
# The fixture tests/tools/fixtures/tapdump/fixture.tap (700 bytes) is written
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
    # block 0 at 0: 2 + 19 bytes; length 268 = 0x010C = 262 (program, 0x0106) + 6 (variables),
    # autostart 1000 = 0x03E8; cksum 0x00^0x00^"loader    "^0C 01^E8 03^06 01 = 0xF0
    [ 'PROGRAM header',
      'Block #0: pos = 0, size = 19, flag = 0 (header), cksum = 240',
      '  [Header] Type: PROGRAM, File Name: "loader    ", Length: 268, Autostart: 1000, Program Length: 262' ],
    # block 1 at 21: 1000 REM + 256 x + LET a=5, 268 bytes, size 270 = 0x010E;
    # cksum 0xFF^03 E8 02 01 EA^(256 x = 0)^0D 61 00 00 05 00 00 = 0x94
    [ 'PROGRAM data',
      'Block #1: pos = 21, size = 270, flag = 255 (data), cksum = 148',
      '  [Data] Size: 268' ],
    # block 2 at 293: length 291 = 0x0123, start 0xABCD; cksum 0x00^0x03^"code      "^23 01^CD AB^00 80 = 0xCA
    [ 'CODE header',
      'Block #2: pos = 293, size = 19, flag = 0 (header), cksum = 202',
      '  [Header] Type: CODE, File Name: "code      ", Length: 291, Start Address: 43981 (0xABCD)' ],
    # block 3 at 314: bytes 0..255 then 0..34, size 293 = 0x0125; cksum 0xFF^0^(0^1^...^34 = 0x23) = 0xDC
    [ 'CODE data',
      'Block #3: pos = 314, size = 293, flag = 255 (data), cksum = 220',
      '  [Data] Size: 291' ],
    # block 4 at 609: cksum 0x00^0x01^"numarr    "^08 00^00 81^00 80 = 0x1F; name byte 0x81
    [ 'number array header',
      'Block #4: pos = 609, size = 19, flag = 0 (header), cksum = 31',
      '  [Header] Type: NUMVAR, File Name: "numarr    ", Length: 8, Variable Name: 129' ],
    # block 5 at 630: cksum 0xFF^01 01 00 00 00 05 00 00 = 0xFA
    [ 'number array data',
      'Block #5: pos = 630, size = 10, flag = 255 (data), cksum = 250',
      '  [Data] Size: 8' ],
    # block 6 at 642: cksum 0x00^0x02^"strarr    "^05 00^00 C2^00 80 = 0x51; name byte 0xC2
    [ 'string array header',
      'Block #6: pos = 642, size = 19, flag = 0 (header), cksum = 81',
      '  [Header] Type: STRVAR, File Name: "strarr    ", Length: 5, Variable Name: 194' ],
    # block 7 at 663: cksum 0xFF^01 02 00 68 69 = 0xFD
    [ 'string array data',
      'Block #7: pos = 663, size = 7, flag = 255 (data), cksum = 253',
      '  [Data] Size: 5' ],
    # block 8 at 672: bytes 0..15, cksum 0xFF^0 = 0xFF
    [ 'headerless data',
      'Block #8: pos = 672, size = 18, flag = 255 (data), cksum = 255',
      '  [Data] Size: 16' ],
    # block 9 at 692, ends at 700: correct cksum 0xFF^AA 55 01 02 = 0x03, stored 0x03^0xFF = 0xFC
    [ 'headerless data, bad checksum',
      'Block #9: pos = 692, size = 6, flag = 255 (data), cksum = 252',
      '  [Data] Size: 4' ],
);

# run tapdump with stdout and stderr to separate files (list-form system, no shell)
my $pid = fork() // die "fork: $!";
if ( $pid == 0 ) {
    open( STDOUT, '>', "$tmp/out" ) or die "$tmp/out: $!";
    open( STDERR, '>', "$tmp/err" ) or die "$tmp/err: $!";
    exec( $^X, $tapdump, "$fixdir/fixture.tap" ) or die "exec: $!";
}
waitpid( $pid, 0 );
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
