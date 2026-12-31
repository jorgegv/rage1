#!/usr/bin/env perl
# T-datagen-25: every *_AREA must fit on the screen: the ZX one (#376), or
# on a CPC platform the CPC one from the cell CPC_SCREEN_POSITION gives
# (#372) (doc/design/DATAGEN.md)
#
# On ZX TOP and BOTTOM must be 0..23, LEFT and RIGHT 0..31.  On CPC the
# *_AREA cells count from the CPC screen cell TOP, LEFT (CPC_SCREEN_POSITION,
# 0, 0 when not given), and mode 1 has 40x25 cells: TOP and BOTTOM must be
# 0..24-TOP, LEFT and RIGHT 0..39-LEFT.  The base fixture says ZX_TARGET 48;
# the CPC cases replace it with PLATFORM cpc464.  CPC_SCREEN_POSITION goes
# after the areas, so the check does not depend on the order:
#   -fits     every area at the limits, with no position, TOP=1 LEFT=8 and
#             LEFT=4: datagen exits 0
#   -edge     one off on each edge (TOP=-1, LEFT=-1, BOTTOM and RIGHT one
#             past the limit) of each area: fails, naming the setting, the
#             file and line, and the limit
#   -value    a value not given or not a number fails the same way
#   -zx-fits  ZX: every area at rows 0..23, columns 0..31 builds
#   -zx-edge  ZX: one off on each edge of each area fails, naming the
#             setting, the file and line, and the limit; CPC_SCREEN_POSITION
#             (ignored on ZX) does not change the limits
#   -zx-value ZX: a value not given or not a number fails the same way
#   -mode2    CPC_MODE 2 (#430, given after the areas) has 80x25 cells:
#             LEFT and RIGHT 0..79-LEFT; every area at the limits builds,
#             with no position, TOP=1 LEFT=48 and LEFT=24; RIGHT one past
#             the limit fails as in -edge

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file slurp );
use Test::More;

my $GC = 'game_config/Game.gdata';
my @AREAS = qw( GAME_AREA LIVES_AREA INVENTORY_AREA DEBUG_AREA TITLE_AREA );

# the base game, for CPC 464 if $cpc, with @lines added to its GAME_CONFIG
sub game {
    my ( $cpc, @lines ) = @_;
    my $t = make_game();
    edit_file( $t, $GC, qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\tcpc464\n\tGFX_BACKEND\tJSP" ) if $cpc;
    add_lines( $t, $GC, 'END_GAME_CONFIG', @lines ) if @lines;
    return $t;
}
# the CPC_SCREEN_POSITION line for ( top, left ), none for ( 0, 0 )
sub position {
    my ( $top, $left ) = @_;
    return ( $top or $left ) ? ( "CPC_SCREEN_POSITION TOP=$top LEFT=$left" ) : ();
}
# the line number of the last line of $t's game config that starts with $area
sub line_of {
    my ( $t, $area ) = @_;
    my @lines = split( /\n/, slurp( "$t/build/game_data/$GC" ) );
    my ( $n ) = reverse grep { $lines[ $_ - 1 ] =~ /^\s*\Q$area\E\s/ } 1 .. @lines;
    return $n;
}

# -fits
foreach my $p ( [ 0, 0 ], [ 1, 8 ], [ 0, 4 ] ) {
    my ( $top, $left ) = @$p;
    my ( $b, $r ) = ( 24 - $top, 39 - $left );
    my $name = "T-datagen-25-fits (TOP=$top LEFT=$left)";
    my $res = run_datagen( game( 1, ( map { "$_ TOP=0 LEFT=0 BOTTOM=$b RIGHT=$r" } @AREAS ), position( $top, $left ) ) );
    is( $res->{status}, 0, "$name: every area at rows 0..$b, columns 0..$r: datagen exits 0" ) or diag( $res->{err} );
}

# -edge and -value: $area gets $args, the other areas fit; fails with $key's
# limit.  $top, $left: the CPC screen position, or undef for a ZX game
# @mode: the CPC_MODE line, if any (#430: 80 columns in CPC_MODE 2)
sub bad {
    my ( $name, $top, $left, $area, $args, $key, $shown, @mode ) = @_;
    my $cpc = defined( $top );
    my $cpc_cols = ( "@mode" eq 'CPC_MODE 2' ) ? 80 : 40;
    my ( $rows, $cols ) = $cpc ? ( 25 - $top, $cpc_cols - $left ) : ( 24, 32 );
    my %max = ( TOP => $rows - 1, BOTTOM => $rows - 1, LEFT => $cols - 1, RIGHT => $cols - 1 );
    my $screen = $cpc ? "CPC screen: with CPC_SCREEN_POSITION TOP=$top LEFT=$left" : 'ZX screen';
    my @lines = map { $_ eq $area ? "$_ $args" : "$_ TOP=0 LEFT=0 BOTTOM=1 RIGHT=1" } @AREAS;
    my $t = game( $cpc, @lines, $cpc ? position( $top, $left ) : ( 'CPC_SCREEN_POSITION TOP=1 LEFT=8' ), @mode );
    my $line = line_of( $t, $area );
    my $res = run_datagen( $t );
    isnt( $res->{status}, 0, "$name: datagen fails" );
    # what is not a number from 0 to 255 fails where it is read (#535)
    if ( $shown !~ /^\d+$/ ) {
        my $msg = ( $shown eq '(not given)' ) ? "missing $key argument" : "$key must be a number from 0 to 255, not '$shown'";
        like( $res->{err}, qr{^\Q$area: build/game_data/$GC, line $line: $msg\E}m, "$name: message names the argument, file and line" ) or diag( $res->{err} );
        return;
    }
    like( $res->{err},
        qr{^\Q$area: build/game_data/$GC, line $line: $key=$shown does not fit on the $screen, $key must be 0..$max{ $key }\E$}m,
        "$name: message names the setting, file, line and limit" ) or diag( $res->{err} );
    is( scalar( () = $res->{err} =~ /does not fit on the (?:ZX|CPC) screen/g ), 1, "$name: only that value is reported" );
}
foreach my $p ( [ 0, 0 ], [ 1, 8 ] ) {
    my ( $top, $left ) = @$p;
    my ( $b, $r ) = ( 24 - $top, 39 - $left );
    foreach my $area ( @AREAS ) {
        foreach my $e ( [ "TOP=-1 LEFT=0 BOTTOM=$b RIGHT=$r", 'TOP', -1 ],
                        [ "TOP=0 LEFT=-1 BOTTOM=$b RIGHT=$r", 'LEFT', -1 ],
                        [ "TOP=0 LEFT=0 BOTTOM=" . ( $b + 1 ) . " RIGHT=$r", 'BOTTOM', $b + 1 ],
                        [ "TOP=0 LEFT=0 BOTTOM=$b RIGHT=" . ( $r + 1 ), 'RIGHT', $r + 1 ] ) {
            my ( $args, $key, $shown ) = @$e;
            bad( "T-datagen-25-edge (TOP=$top LEFT=$left): $area $args", $top, $left, $area, $args, $key, $shown );
        }
    }
}
bad( 'T-datagen-25-value: BOTTOM not given', 0, 0, 'GAME_AREA', 'TOP=0 LEFT=0 RIGHT=10', 'BOTTOM', '(not given)' );
bad( 'T-datagen-25-value: RIGHT not a number', 1, 8, 'LIVES_AREA', 'TOP=0 LEFT=0 BOTTOM=1 RIGHT=x', 'RIGHT', 'x' );

# -mode2
foreach my $p ( [ 0, 0 ], [ 1, 48 ], [ 0, 24 ] ) {
    my ( $top, $left ) = @$p;
    my ( $b, $r ) = ( 24 - $top, 79 - $left );
    my $name = "T-datagen-25-mode2 (TOP=$top LEFT=$left)";
    my $res = run_datagen( game( 1, ( map { "$_ TOP=0 LEFT=0 BOTTOM=$b RIGHT=$r" } @AREAS ), position( $top, $left ), 'CPC_MODE 2' ) );
    is( $res->{status}, 0, "$name: every area at rows 0..$b, columns 0..$r: datagen exits 0" ) or diag( $res->{err} );
    bad( "$name: GAME_AREA RIGHT=" . ( $r + 1 ), $top, $left, 'GAME_AREA', "TOP=0 LEFT=0 BOTTOM=$b RIGHT=" . ( $r + 1 ), 'RIGHT', $r + 1, 'CPC_MODE 2' );
}

# -zx-fits, -zx-edge, -zx-value
{
    my $name = 'T-datagen-25-zx-fits';
    my $res = run_datagen( game( 0, map { "$_ TOP=0 LEFT=0 BOTTOM=23 RIGHT=31" } @AREAS ) );
    is( $res->{status}, 0, "$name: every area at rows 0..23, columns 0..31: datagen exits 0" ) or diag( $res->{err} );
}
foreach my $area ( @AREAS ) {
    foreach my $e ( [ 'TOP=-1 LEFT=0 BOTTOM=23 RIGHT=31', 'TOP', -1 ],
                    [ 'TOP=0 LEFT=-1 BOTTOM=23 RIGHT=31', 'LEFT', -1 ],
                    [ 'TOP=0 LEFT=0 BOTTOM=24 RIGHT=31', 'BOTTOM', 24 ],
                    [ 'TOP=0 LEFT=0 BOTTOM=23 RIGHT=32', 'RIGHT', 32 ] ) {
        my ( $args, $key, $shown ) = @$e;
        bad( "T-datagen-25-zx-edge: $area $args", undef, undef, $area, $args, $key, $shown );
    }
}
bad( 'T-datagen-25-zx-value: LEFT not given', undef, undef, 'DEBUG_AREA', 'TOP=0 BOTTOM=0 RIGHT=10', 'LEFT', '(not given)' );
bad( 'T-datagen-25-zx-value: TOP not a number', undef, undef, 'TITLE_AREA', 'TOP=a LEFT=0 BOTTOM=1 RIGHT=1', 'TOP', 'a' );

done_testing();
