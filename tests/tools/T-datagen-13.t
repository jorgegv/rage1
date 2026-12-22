#!/usr/bin/env perl
# T-datagen-13: a home btile on a screen of a numbered dataset (doc/testing/TEST-PLAN.md §5.1, D-57)
#
# A 128K game where btile Rock is DATASET home (home index 1, after the lives
# btile Block) and is used on Second, a screen of dataset 1 (index 0 there),
# as a DECORATION and as the BACKGROUND; Slime is used only on Second.
#
#   -defines     dataset 1's source does not define BTILE_ROCK/BTILE_ID_ROCK
#                again (game_data.h, which it includes, defines them for home:
#                "macro redefined unidentically", D-57); Slime keeps its
#                dataset BTILE_ID_SLIME, but gets no BTILE_SLIME pointer (it
#                would point into home_assets with the dataset's index, #481)
#   -background  the screen data is drawn from dataset 1's btile table, so
#                Second's background names Rock by its dataset 1 index (the
#                one its DECORATION has), not by the home BTILE_ID_ROCK

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen edit_file write_file slurp );
use Test::More;

sub btile {
    my ( $name, $extra ) = @_;
    return "BEGIN_BTILE\n\tNAME\t$name\n$extra\tROWS\t1\n\tCOLS\t1\n"
        . join( '', map { "\tPIXELS\t....########....\n" } 1 .. 8 )
        . "\tATTR\tINK_WHITE | PAPER_RED\nEND_BTILE\n";
}

my $t = make_game();
edit_file( $t, 'game_config/Game.gdata', qr/^\tZX_TARGET\t48$/m, "\tZX_TARGET\t128" );
write_file( $t, 'btiles/Rock.gdata', btile( 'Rock', "\tDATASET\thome\n" ) );
write_file( $t, 'btiles/Slime.gdata', btile( 'Slime', '' ) );
write_file( $t, 'map/Second.gdata', <<'EOF' );
BEGIN_SCREEN
	NAME		Second
	DATASET		1
	HERO		STARTUP_XPOS=24 STARTUP_YPOS=24
	DECORATION	NAME=Stone BTILE=Rock ROW=6 COL=6
	DECORATION	NAME=Goo BTILE=Slime ROW=8 COL=8
	BACKGROUND	BTILE=Rock ROW=1 COL=1 WIDTH=30 HEIGHT=21 PROBABILITY=255
END_SCREEN
EOF
my $res = run_datagen( $t );
is( $res->{status}, 0, 'T-datagen-13: datagen exits 0' ) or diag( $res->{err} );

my $h  = slurp( "$res->{gen}/game_data.h" );
my $ds = slurp( "$res->{gen}/datasets/dataset_1.src/main.c" );
like( $h, qr/^#define BTILE_ID_ROCK\t1$/m, 'T-datagen-13-defines: game_data.h defines BTILE_ID_ROCK with the home index' );
unlike( $ds, qr/^#define BTILE(?:_ID)?_ROCK\b/m, 'T-datagen-13-defines: dataset 1 does not define BTILE_ROCK/BTILE_ID_ROCK again (D-57)' );
like( $ds, qr/^#define BTILE_ID_SLIME\t\d+$/m, 'T-datagen-13-defines: a btile only in dataset 1 keeps its dataset BTILE_ID_' );
unlike( $ds, qr/^#define BTILE_[A-Z0-9_]+\t\(/m, 'T-datagen-13-defines: dataset 1 defines no BTILE_<name> pointer (#481)' );

my ( $rock_id ) = $ds =~ /\.row = 6, \.col = 6, \.btile_id = (\d+),/;
is( $rock_id, 0, 'T-datagen-13-background: Rock (the decoration at 6,6) has dataset 1 index 0' );
like( $ds, qr/\.background_data = \{ 0, 255, /, 'T-datagen-13-background: the background names Rock by its dataset 1 index' );

done_testing();
