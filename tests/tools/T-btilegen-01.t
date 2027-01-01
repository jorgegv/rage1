#!/usr/bin/env perl
# T-btilegen-01: tools/btilegen.pl golden on test-tiles.png
# (doc/testing/TEST-PLAN.md §5.4).
#
# btilegen runs as the Makefile's build-mapgen target does (working directory
# games/mapgen, argument game_data/png/test-tiles.png), here in a temporary
# copy; its output must equal the checked-in
# games/mapgen/game_data/btiles/autobtiles.gdata, which build-mapgen writes.
#
# The golden is checked against the .tiledef, parsed here as doc/design/BTILEGEN.md
# and doc/design/MAPGEN.md give the format (name row col width height [type
# [metadata]], cell units, '#' comments, blank lines ignored): one BTILE per
# tiledef line, in file order, each a BEGIN_BTILE/END_BTILE block with NAME,
# ROWS (= height), COLS (= width) and a PNG_DATA line (doc/design/DATAGEN.md) whose
# FILE is the argument and XPOS/YPOS/WIDTH/HEIGHT are col/row/width/height x 8,
# inside the PNG (size read with GD); the block's comment repeats the tiledef
# line with blanks collapsed.
#
# Updating the golden: UPDATE_REFS=1 (make test-update-refs) does not apply
# to this test.  `make build-mapgen` (also run by `make all-test-builds`)
# rewrites autobtiles.gdata in place with the same command line; review the
# diff and commit it.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use File::Copy qw( copy );
use File::Path qw( make_path );
use File::Temp qw( tempdir );
use GD;
use Test::More;
use BankTest qw( $ROOT run_tool slurp );

my $game = "$ROOT/games/mapgen/game_data";
my $tmp  = tempdir( CLEANUP => 1 );
my $arg  = 'game_data/png/test-tiles.png';
make_path( "$tmp/game_data/png" );
copy( "$game/png/test-tiles.$_", "$tmp/game_data/png/test-tiles.$_" ) or die $! for qw( png tiledef );

sub btilegen { return run_tool( cwd => $tmp, timeout => 30, cmd => [ $^X, "$ROOT/tools/btilegen.pl", @_ ] ) }

my $res = btilegen( $arg );
is( $res->{'status'}, 0, 'exit 0' ) or diag( $res->{'err'} );
is( $res->{'err'}, '', 'nothing on stderr' );
my $golden = slurp( "$game/btiles/autobtiles.gdata" );
is( $res->{'out'}, $golden, 'output equals games/mapgen/game_data/btiles/autobtiles.gdata' );

######## the golden against the .tiledef

my @tiledef;
open( my $fh, '<', "$tmp/game_data/png/test-tiles.tiledef" ) or die $!;
while ( my $line = <$fh> ) {
    $line =~ s/#.*//;
    my @f = split( ' ', $line );
    push @tiledef, \@f if @f;
}
close( $fh );
is( scalar( @tiledef ), 22, 'test-tiles.tiledef: 22 BTILE lines' );

my $png = GD::Image->newFromPng( "$tmp/$arg", 1 ) or die "GD: $arg";
my ( $pw, $ph ) = ( $png->width, $png->height );

my @blocks = $golden =~ m{(// tiledef line: '[^\n]*'\nBEGIN_BTILE\n.*?\nEND_BTILE\n)}gs;
is( scalar( @blocks ), scalar( @tiledef ), 'golden: one BTILE block per tiledef line' );
( my $rest = $golden ) =~ s{// tiledef line: '[^\n]*'\nBEGIN_BTILE\n.*?\nEND_BTILE\n}{}gs;
like( $rest, qr/^\s*$/, 'golden: nothing outside the blocks but blank lines' );

my @bad;
foreach my $i ( 0 .. $#tiledef ) {
    my ( $name, $row, $col, $w, $h ) = @{ $tiledef[ $i ] };
    my $b = $blocks[ $i ] // '';
    my %kv = ( ( $b =~ /^\s*PNG_DATA\s+(.*)$/m )[0] // '' ) =~ /(\w+)=(\S+)/g;
    my @lines = grep { /\S/ } split( /\n/, $b );
    my @want = (
        "// tiledef line: '@{ $tiledef[ $i ] }'", 'BEGIN_BTILE', "NAME $name", "ROWS $h", "COLS $w",
        "PNG_DATA FILE=$arg XPOS=" . 8 * $col . ' YPOS=' . 8 * $row . ' WIDTH=' . 8 * $w . ' HEIGHT=' . 8 * $h, 'END_BTILE' );
    my @got = map { my $l = $_; $l =~ s/^\s+|\s+$//g; $l =~ s/\s+/ /g unless $l =~ m{^//}; $l } @lines;
    push @bad, "$name: block is [@got]" if "@got" ne "@want";
    push @bad, "$name: region outside the ${pw}x$ph PNG" if 8 * ( $col + $w ) > $pw or 8 * ( $row + $h ) > $ph;
}
is( join( "\n", @bad ), '', 'golden: each block is its tiledef line in cells x 8, inside the PNG' );

######## arguments and errors

$res = btilegen( $arg, $arg );
is( $res->{'out'}, $golden x 2, 'two PNG arguments: the BTILEs of each, in order' );
# --cpc-colors (#551): the same BTILEs, as CPC art
$res = btilegen( '--cpc-colors', $arg );
is( $res->{'status'}, 0, '--cpc-colors: exit 0' ) or diag( $res->{'err'} );
( my $zx = $res->{'out'} ) =~ s/^(\s+)CPC_PNG_DATA /$1PNG_DATA /mg;
is( $zx, $golden, '--cpc-colors: the same output, with CPC_PNG_DATA' );
unlike( $res->{'out'}, qr/^\s*PNG_DATA\b/m, '--cpc-colors: no PNG_DATA' );
$res = btilegen( '--other', $arg );
isnt( $res->{'status'}, 0, 'unknown option: non-zero exit' );
$res = btilegen();
isnt( $res->{'status'}, 0, 'no arguments: non-zero exit' );
like( $res->{'err'}, qr/^usage: btilegen\.pl/, 'no arguments: usage' );
copy( "$tmp/$arg", "$tmp/game_data/png/other.png" ) or die $!;
$res = btilegen( 'game_data/png/other.png' );
isnt( $res->{'status'}, 0, 'PNG without .tiledef: non-zero exit' );
like( $res->{'err'}, qr{game_data/png/other\.tiledef}, 'PNG without .tiledef: names the missing file' );

done_testing();
