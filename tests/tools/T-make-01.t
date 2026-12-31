#!/usr/bin/env perl
# T-make-01: Makefile-zx128 SUB packaging (doc/testing/TEST-PLAN.md §5.3)
#
# The sub_%.tap rule of Makefile-zx128 packages a SUB's .bin.zx0 when the SUB
# has COMPRESS=1 and its .bin otherwise; it decides by the list of SUBs that
# datagen leaves in build/generated/single_use_blobs (#537).  datagen and the
# rule run here on their own, in a temporary directory laid out like the
# repository during a build (Makefile-zx128, Makefile.common and etc/ linked
# from the repository, the game of the datagen tests with the SUBs,
# build/generated/sub_<name>.bin and .bin.zx0 with different contents), and
# the data of the one-block TAP it makes must be the right file (the asm
# loader, made by loadertool from the same list, loads the SUB as compressed
# only if it has COMPRESS=1):
#   -compress  abc (COMPRESS=1) gets its .zx0
#   -plain     ef (no COMPRESS) gets its .bin
#   -prefix    ab (no COMPRESS), whose name is a prefix of abc's, gets its
#              .bin (#212, D-90: the grep matched name prefixes)
#   -comment   cd (no COMPRESS), with a commented-out SINGLE_USE_BLOB line
#              for the same name that has COMPRESS=1, gets its .bin (#212,
#              D-90: the grep matched comment lines)
#   -trailing  gh (no COMPRESS), with a trailing `// COMPRESS=1` comment,
#              gets its .bin (datagen and loadertool strip `//...` anywhere
#              on a line)
#   -trailing-flag  ij (`COMPRESS=1// was NAME=yy`) gets its .zx0
#   -trailing-name  yy (no COMPRESS), named only in ij's trailing comment,
#              gets its .bin
#   -lower-key  kl (`name=kl ... compress=1`, lowercase keys, which datagen
#              and loadertool accept) gets its .zx0
#   -split     mn, whose line is cut with '\', and has COMPRESS=1 after the
#              cut, gets its .zx0 (#537: it was not a SUB)
# and SUB_BINS of Makefile.common lists every SUB once, in the
# order of Game.gdata: the NAME=yy in ij's trailing comment is not a SUB
# (#295: it added a second sub_yy), and kl, named with a lowercase `name=`
# key, is one (#298: the name grep was case-sensitive)
# SKIP if z88dk-appmake is not on PATH.

use strict;
use warnings;
use FindBin;
use Cwd qw( abs_path );
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file );
use Test::More;

my $root = abs_path( "$FindBin::Bin/../.." );

plan( skip_all => 'z88dk-appmake not on PATH' ) if system( 'sh -c "command -v z88dk-appmake" >/dev/null 2>&1' ) != 0;

sub write_file {
    my ( $f, $content ) = @_;
    open( my $fh, '>', $f ) or die "$f: $!\n";
    print $fh $content;
    close( $fh );
}

my $GC  = 'game_config/Game.gdata';
my $tmp = make_game();
# etc/: Makefile-zx128 reads its banking values from etc/rage1-config.yml (#407)
symlink( "$root/$_", "$tmp/$_" ) or die "symlink $_: $!\n" for qw( Makefile-zx128 Makefile.common etc );
edit_file( $tmp, $GC, 'ZX_TARGET\s+48', "ZX_TARGET\t128" );
add_lines( $tmp, $GC, 'END_GAME_CONFIG', split( /\n/, <<'END' ) );
	SINGLE_USE_BLOB	NAME=ab LOAD_ADDRESS=0x5B00
	SINGLE_USE_BLOB	NAME=abc LOAD_ADDRESS=0x6000 ORG_ADDRESS=0xD200 COMPRESS=1
//	SINGLE_USE_BLOB	NAME=cd LOAD_ADDRESS=0x6800 ORG_ADDRESS=0xD200 COMPRESS=1
	SINGLE_USE_BLOB	NAME=cd LOAD_ADDRESS=0x6800
	SINGLE_USE_BLOB	NAME=ef LOAD_ADDRESS=0x7000
	SINGLE_USE_BLOB	NAME=gh LOAD_ADDRESS=0x7400 ORG_ADDRESS=0xD200 // COMPRESS=1
	SINGLE_USE_BLOB	NAME=ij LOAD_ADDRESS=0x7800 ORG_ADDRESS=0xD200 COMPRESS=1// was NAME=yy
	SINGLE_USE_BLOB	NAME=yy LOAD_ADDRESS=0x7C00
	SINGLE_USE_BLOB	name=kl load_address=0x8000 org_address=0xD200 compress=1
	SINGLE_USE_BLOB	\
		NAME=mn LOAD_ADDRESS=0x8400 ORG_ADDRESS=0xD200 \
		COMPRESS=1
END
my $gen = run_datagen( $tmp );
is( $gen->{status}, 0, 'datagen exits 0' ) or diag( $gen->{err} );
my @subs = qw( ab abc cd ef gh ij yy kl mn );
for my $s ( @subs ) {
    write_file( "$tmp/build/generated/sub_$s.bin",     "uncompressed sub $s" );
    write_file( "$tmp/build/generated/sub_$s.bin.zx0", "zx0 $s" );
}

# run the rule for every SUB, in a clean make environment
{
    local %ENV = %ENV;
    delete @ENV{ qw( MAKEFLAGS MFLAGS MAKELEVEL ) };
    $ENV{'LANG'} = 'C';
    my $out = `cd '$tmp' && make -f Makefile-zx128 @{[ map { "sub_$_.tap" } @subs ]} 2>&1`;
    is( $?, 0, 'make sub_<name>.tap exits 0' ) or diag( $out );
    $out = `cd '$tmp' && make -f Makefile-zx128 --eval 'show-subs: ; \@echo "SUB_BINS=\$(SUB_BINS)"' show-subs 2>&1`;
    my %var = $out =~ /^(SUB_BINS)=(.*)$/mg;
    is( $var{'SUB_BINS'}, join( ' ', map { "sub_$_.bin" } @subs ), 'T-make-01-sub-names: SUB_BINS has every SUB once, a NAME= in a trailing comment is not one, a name= key is one' ) or diag( $out );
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
is( tap_data( "$tmp/sub_ab.tap" ), 'uncompressed sub ab', 'T-make-01-prefix: ab (no COMPRESS, prefix of abc) is packaged uncompressed' );
is( tap_data( "$tmp/sub_cd.tap" ), 'uncompressed sub cd', 'T-make-01-comment: cd (no COMPRESS, a commented-out COMPRESS=1 line) is packaged uncompressed' );
is( tap_data( "$tmp/sub_gh.tap" ), 'uncompressed sub gh', 'T-make-01-trailing: gh (no COMPRESS, a trailing "// COMPRESS=1" comment) is packaged uncompressed' );
is( tap_data( "$tmp/sub_ij.tap" ), 'zx0 ij', 'T-make-01-trailing-flag: ij ("COMPRESS=1// ...") is packaged compressed' );
is( tap_data( "$tmp/sub_yy.tap" ), 'uncompressed sub yy', 'T-make-01-trailing-name: yy (no COMPRESS, named in a trailing comment of a compressed SUB) is packaged uncompressed' );
is( tap_data( "$tmp/sub_kl.tap" ), 'zx0 kl', 'T-make-01-lower-key: kl (lowercase name= and compress=1 keys) is packaged compressed' );
is( tap_data( "$tmp/sub_mn.tap" ), 'zx0 mn', "T-make-01-split: mn (its line cut with '\\') is packaged compressed" );

done_testing();
