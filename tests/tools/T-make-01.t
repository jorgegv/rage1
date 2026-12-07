#!/usr/bin/env perl
# T-make-01: Makefile-128 SUB packaging (doc/testing/TEST-PLAN.md §5.3)
#
# The sub_%.tap rule of Makefile-128 packages a SUB's .bin.zx0 when the SUB
# has COMPRESS=1 and its .bin otherwise; it decides by grepping the game's
# SINGLE_USE_BLOB lines.  The rule runs here on its own, in a temporary
# directory laid out like the repository during a build (Makefile-128 and
# Makefile.common linked from the repository, build/game_data/game_config/
# Game.gdata, build/generated/sub_<name>.bin and .bin.zx0 with different
# contents), and the data of the one-block TAP it makes must be the right
# file (the asm loader, made by loadertool from the parsed gdata, loads the
# SUB as compressed only if it has COMPRESS=1):
#   -compress  abc (COMPRESS=1) gets its .zx0
#   -plain     ef (no COMPRESS) gets its .bin
#   -prefix    ab (no COMPRESS), whose name is a prefix of abc's, gets its
#              .bin — XFAIL #212 (D-90: 'NAME=ab' also matches 'NAME=abc')
#   -comment   cd (no COMPRESS), with a commented-out SINGLE_USE_BLOB line
#              for the same name that has COMPRESS=1, gets its .bin — XFAIL
#              #212 (D-90: comment lines match too)
# SKIP if z88dk-appmake is not on PATH.

use strict;
use warnings;
use FindBin;
use Cwd qw( abs_path );
use File::Path qw( make_path );
use File::Temp qw( tempdir );
use Test::More;

my $root = abs_path( "$FindBin::Bin/../.." );

plan( skip_all => 'z88dk-appmake not on PATH' ) if system( 'sh -c "command -v z88dk-appmake" >/dev/null 2>&1' ) != 0;

sub write_file {
    my ( $f, $content ) = @_;
    open( my $fh, '>', $f ) or die "$f: $!\n";
    print $fh $content;
    close( $fh );
}

my $tmp = tempdir( 'make-XXXXXX', TMPDIR => 1, CLEANUP => 1 );
symlink( "$root/$_", "$tmp/$_" ) or die "symlink $_: $!\n" for qw( Makefile-128 Makefile.common );
make_path( "$tmp/build/game_data/game_config", "$tmp/build/generated" );
write_file( "$tmp/build/game_data/game_config/Game.gdata", <<'END' );
BEGIN_GAME_CONFIG
	NAME		Subs
	ZX_TARGET	128
	SINGLE_USE_BLOB	NAME=ab LOAD_ADDRESS=0x5B00
	SINGLE_USE_BLOB	NAME=abc LOAD_ADDRESS=0x6000 ORG_ADDRESS=0xD200 COMPRESS=1
//	SINGLE_USE_BLOB	NAME=cd LOAD_ADDRESS=0x6800 ORG_ADDRESS=0xD200 COMPRESS=1
	SINGLE_USE_BLOB	NAME=cd LOAD_ADDRESS=0x6800
	SINGLE_USE_BLOB	NAME=ef LOAD_ADDRESS=0x7000
END_GAME_CONFIG
END
my @subs = qw( ab abc cd ef );
for my $s ( @subs ) {
    write_file( "$tmp/build/generated/sub_$s.bin",     "uncompressed sub $s" );
    write_file( "$tmp/build/generated/sub_$s.bin.zx0", "zx0 $s" );
}

# run the rule for every SUB, in a clean make environment
{
    local %ENV = %ENV;
    delete @ENV{ qw( MAKEFLAGS MFLAGS MAKELEVEL ) };
    $ENV{'LANG'} = 'C';
    my $out = `cd '$tmp' && make -f Makefile-128 @{[ map { "sub_$_.tap" } @subs ]} 2>&1`;
    is( $?, 0, 'make sub_<name>.tap exits 0' ) or diag( $out );
}

# the data of a TAP made of one headerless block (length, flag, data, checksum)
sub tap_data {
    my $f = shift;
    open( my $fh, '<:raw', $f ) or return "<no $f>";
    local $/;
    my $tap = <$fh> // '';
    close( $fh );
    my $len = length( $tap ) >= 2 ? unpack( 'v', $tap ) : -1;
    return "<not one block: $f>" if $len < 2 or length( $tap ) != $len + 2;
    return substr( $tap, 3, $len - 2 );
}

is( tap_data( "$tmp/sub_abc.tap" ), 'zx0 abc', 'T-make-01-compress: abc (COMPRESS=1) is packaged compressed' );
is( tap_data( "$tmp/sub_ef.tap" ), 'uncompressed sub ef', 'T-make-01-plain: ef (no COMPRESS) is packaged uncompressed' );
TODO: {
    local $TODO = '#212 (D-90): the COMPRESS grep matches name prefixes and comment lines';
    is( tap_data( "$tmp/sub_ab.tap" ), 'uncompressed sub ab', 'T-make-01-prefix: ab (no COMPRESS, prefix of abc) is packaged uncompressed' );
    is( tap_data( "$tmp/sub_cd.tap" ), 'uncompressed sub cd', 'T-make-01-comment: cd (no COMPRESS, a commented-out COMPRESS=1 line) is packaged uncompressed' );
}

done_testing();
