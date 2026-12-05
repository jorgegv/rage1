#!/usr/bin/env perl
# T-datagen-07: computed values (doc/testing/TEST-PLAN.md §5.1)
#
# Every expected value is computed here from the fixture's inputs, never
# taken from datagen's output:
#
#   -steps    HERO_MOVE_HSTEP/VSTEP = int( 256 * step ) (FFP); the diagonal
#             steps are hstep * cos( atan2( v, h ) ) and vstep * sin( atan2( v, h ) )
#             (§5.1), computed as h*h/sqrt(h*h+v*v) and v*v/sqrt(h*h+v*v)
#   -limits   HERO_MOVE_XMIN/YMIN = GAME_AREA LEFT*8, TOP*8
#   -xymax    HERO_MOVE_XMAX/YMAX = ( RIGHT + 1 ) * 8 - width, ( BOTTOM + 1 ) * 8
#             - height: SKIP #169 (D-07, which side of the one-pixel difference
#             is right is under investigation)
#   -thresh   BULLET_SPRITE_XTHRESH/YTHRESH: SP1's sprite threshold is "hrot
#             must be at least this number of pixels for the last column of
#             the sprite to be drawn" (z88dk sp1.h, default 1), so with
#             REAL_PIXEL_WIDTH w the value is 8 * cols - w + 1 (and the same
#             for rows/height); 1 without REAL_PIXEL_*.  (w % 8 == 1 is not
#             tested: there the last column is never needed and datagen
#             emits 0, "always draw", which is harmless.)
#   -heap     BUILD_MAX_HEAP_SPRITE_USAGE = 20 + 26 * sprites + 30 * spritechars
#             (datagen's comment: 20 bytes margin, 6 per allocation, 20 per
#             sprite, 24 per sprite char); sprites = the most enemies on one
#             screen + hero + MAX_BULLETS; spritechars = ( rows + 1 ) * ( cols + 1 )
#             per SP1 sprite (one extra row and column), summed the same way.
#             The fixture's screen Second has both the most enemies and the
#             most sprite chars, so per-screen and independent maxima agree.
#   -enemies  GAME_NUM_TOTAL_ENEMIES = enemies on all screens
#   -items    items are numbered in definition order (map files in name
#             order): INVENTORY_ITEM_<NAME> = 1 << n, _NUM = n,
#             INVENTORY_MAX_ITEMS, INVENTORY_ALL_ITEMS_MASK = 2^items - 1, and
#             the mask in each all_items[] entry
#   -dsmap    screen_dataset_map[]: each screen's DATASET, and its index among
#             the screens of that dataset in definition order (128K); on 48K
#             (forced, -t 48) everything is in the home dataset, so the local
#             index is the global one (dataset_num is not used on 48K)

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file write_file slurp );
use Test::More;

my $GC   = 'game_config/Game.gdata';
my $HERO = 'heroes/Hero.gdata';

my %area = ( top => 2, left => 1, bottom => 20, right => 29 );
my $enemy = 'COLOR=INK_RED MOVEMENT=LINEAR XMIN=8 YMIN=8 XMAX=100 YMAX=8 INITX=8 INITY=8 DX=1 DY=0 SPEED_DELAY=1 ANIMATION_DELAY=2 SEQUENCE_DELAY=1';

# sprite file: name, rows, cols, extra lines
sub sprite {
    my ( $t, $name, $rows, $cols, @extra ) = @_;
    my $w = $cols * 8;
    write_file( $t, "sprites/$name.gdata", join( '', "BEGIN_SPRITE\n", map( { "\t$_\n" }
        "NAME $name", "ROWS $rows", "COLS $cols", 'FRAMES 1',
        ( 'PIXELS ' . ( '##' x $w ) ) x ( $rows * 8 ), ( 'MASK ' . ( '..' x $w ) ) x ( $rows * 8 ), @extra ), "END_SPRITE\n" ) );
}
sub screen {
    my ( $t, $name, $dataset, @lines ) = @_;
    write_file( $t, "map/$name.gdata", join( '', "BEGIN_SCREEN\n", map( { "\t$_\n" }
        "NAME $name", "DATASET $dataset", 'HERO STARTUP_XPOS=16 STARTUP_YPOS=16', 'DECORATION NAME=D BTILE=Block ROW=2 COL=2', @lines ),
        "END_SCREEN\n" ) );
}

# one game per hero step pair; the bullet sprite differs too
# [ hstep, vstep, bullet sprite [ rows, cols, real width, real height ], max bullets ]
my @games = (
    [ 1.5, 0.75, [ 1, 1, 5, 3 ], 2 ],
    [ 1,   1,    [ 1, 1 ],       1 ],
    [ 1,   2,    [ 2, 2, 12, 16 ], 1 ],
);

# per-screen enemy sprite sizes [ rows, cols ] of the main game: Main has a
# 1x1 enemy (and two items), Second (dataset 1) a 1x1 and a 2x2 (and one
# item), Third (dataset 0) none
my %screen_enemies = ( Main => [ [ 1, 1 ] ], Second => [ [ 1, 1 ], [ 2, 2 ] ], Third => [] );
my @screens = ( [ Main => 0 ], [ Second => 1 ], [ Third => 0 ] );
my @items = qw( Key Coin Gem );

sub make {
    my ( $hstep, $vstep, $shot, $max_bullets ) = @_;
    my $t = make_game();
    edit_file( $t, $GC, qr/^\tZX_TARGET\t48$/m, "\tZX_TARGET\t128" );
    edit_file( $t, $GC, qr/^\tGAME_AREA\t.*$/m, "\tGAME_AREA\tTOP=$area{top} LEFT=$area{left} BOTTOM=$area{bottom} RIGHT=$area{right}" );
    add_lines( $t, $GC, 'END_GAME_CONFIG', 'INVENTORY_AREA TOP=23 LEFT=21 BOTTOM=23 RIGHT=30' );
    sprite( $t, 'Big', 2, 2 );
    my ( $sr, $sc, $sw, $sh ) = @$shot;
    sprite( $t, 'Shot', $sr, $sc, ( defined $sw ? ( "REAL_PIXEL_WIDTH $sw", "REAL_PIXEL_HEIGHT $sh" ) : () ) );
    edit_file( $t, $HERO, qr/^\tHSTEP\t\t1$/m, "\tHSTEP\t\t$hstep" );
    edit_file( $t, $HERO, qr/^\tVSTEP\t\t1$/m, "\tVSTEP\t\t$vstep" );
    add_lines( $t, $HERO, 'END_HERO', "BULLET SPRITE=Shot DX=1 DY=1 DELAY=0 MAX_BULLETS=$max_bullets RELOAD_DELAY=1" );
    add_lines( $t, 'map/Main.gdata', 'END_SCREEN', "ENEMY NAME=E1 SPRITE=Hero $enemy",
        'ITEM NAME=Key BTILE=Block ROW=8 COL=8', 'ITEM NAME=Coin BTILE=Block ROW=8 COL=12' );
    screen( $t, 'Second', 1, "ENEMY NAME=E1 SPRITE=Hero $enemy", "ENEMY NAME=E2 SPRITE=Big $enemy", 'ITEM NAME=Gem BTILE=Block ROW=8 COL=8' );
    screen( $t, 'Third', 0 );
    return $t;
}

sub define {
    my ( $h, $name ) = @_;
    return $h =~ /^#define\s+\Q$name\E\s+(\S+)\s*$/m ? $1 : undef;
}

# SP1 threshold for a sprite dimension of $cells cells and $real pixels
sub thresh { my ( $cells, $real ) = @_; return defined $real ? 8 * $cells - $real + 1 : 1 }

for my $g ( @games ) {
    my ( $hs, $vs, $shot, $max_bullets ) = @$g;
    my $id = "steps $hs/$vs";
    my $res = run_datagen( make( @$g ) );
    is( $res->{status}, 0, "$id: datagen exits 0" ) or do { diag( $res->{err} ); next };
    my $h = slurp( "$res->{gen}/game_data.h" );

    my $len = sqrt( $hs * $hs + $vs * $vs );
    my %want = (
        HERO_MOVE_HSTEP		=> int( 256 * $hs ),
        HERO_MOVE_VSTEP		=> int( 256 * $vs ),
        HERO_MOVE_HSTEP_DIAG	=> int( 256 * $hs * $hs / $len ),
        HERO_MOVE_VSTEP_DIAG	=> int( 256 * $vs * $vs / $len ),
    );
    is( define( $h, $_ ), $want{ $_ }, "T-datagen-07-steps: $id: $_" ) for sort keys %want;

    is( define( $h, 'HERO_MOVE_XMIN' ), $area{left} * 8, "T-datagen-07-limits: $id: HERO_MOVE_XMIN" );
    is( define( $h, 'HERO_MOVE_YMIN' ), $area{top} * 8, "T-datagen-07-limits: $id: HERO_MOVE_YMIN" );
    SKIP: {	# (the hero sprite is 1x1: 8 pixels wide and high)
        skip( '#169: hero right/bottom limit (D-07) under investigation', 2 );
        is( define( $h, 'HERO_MOVE_XMAX' ), ( $area{right} + 1 ) * 8 - 8, "T-datagen-07-xymax: $id: HERO_MOVE_XMAX" );
        is( define( $h, 'HERO_MOVE_YMAX' ), ( $area{bottom} + 1 ) * 8 - 8, "T-datagen-07-xymax: $id: HERO_MOVE_YMAX" );
    }

    my ( $sr, $sc, $sw, $sh ) = @$shot;
    is( define( $h, 'BULLET_SPRITE_XTHRESH' ), thresh( $sc, $sw ), "T-datagen-07-thresh: $id: BULLET_SPRITE_XTHRESH" );
    is( define( $h, 'BULLET_SPRITE_YTHRESH' ), thresh( $sr, $sh ), "T-datagen-07-thresh: $id: BULLET_SPRITE_YTHRESH" );

    # heap: most enemies / sprite chars on one screen, plus hero (1x1) and bullets
    my ( $max_spr, $max_chr ) = ( 0, 0 );
    for my $list ( values %screen_enemies ) {
        my $n = scalar @$list;
        my $c = 0;
        $c += ( $_->[0] + 1 ) * ( $_->[1] + 1 ) for @$list;
        $max_spr = $n if $n > $max_spr;
        $max_chr = $c if $c > $max_chr;
    }
    my $sprites = $max_spr + 1 + $max_bullets;
    my $chars   = $max_chr + 2 * 2 + $max_bullets * ( $sr + 1 ) * ( $sc + 1 );
    is( define( $h, 'BUILD_MAX_NUM_SPRITES_PER_SCREEN' ), $sprites, "T-datagen-07-heap: $id: BUILD_MAX_NUM_SPRITES_PER_SCREEN" );
    is( define( $h, 'BUILD_MAX_NUM_SPRITECHARS_PER_SCREEN' ), $chars, "T-datagen-07-heap: $id: BUILD_MAX_NUM_SPRITECHARS_PER_SCREEN" );
    is( define( $h, 'BUILD_MAX_HEAP_SPRITE_USAGE' ), 20 + 26 * $sprites + 30 * $chars, "T-datagen-07-heap: $id: BUILD_MAX_HEAP_SPRITE_USAGE" );

    next unless $g == $games[0];

    my $enemies = 0;
    $enemies += scalar @$_ for values %screen_enemies;
    is( define( $h, 'GAME_NUM_TOTAL_ENEMIES' ), $enemies, 'T-datagen-07-enemies: GAME_NUM_TOTAL_ENEMIES' );

    is( define( $h, 'INVENTORY_MAX_ITEMS' ), scalar @items, 'T-datagen-07-items: INVENTORY_MAX_ITEMS' );
    is( define( $h, 'INVENTORY_ALL_ITEMS_MASK' ), 2 ** @items - 1, 'T-datagen-07-items: INVENTORY_ALL_ITEMS_MASK' );
    for my $n ( 0 .. $#items ) {
        is( define( $h, 'INVENTORY_ITEM_' . uc( $items[ $n ] ) ), 1 << $n, "T-datagen-07-items: INVENTORY_ITEM_\U$items[ $n ]" );
        is( define( $h, 'INVENTORY_ITEM_' . uc( $items[ $n ] ) . '_NUM' ), $n, "T-datagen-07-items: INVENTORY_ITEM_\U$items[ $n ]\E_NUM" );
    }
    my $c = slurp( "$res->{gen}/game_data.c" );
    my ( $tab ) = $c =~ /^struct item_info_s all_items\[ INVENTORY_MAX_ITEMS \] = \{\n(.*?)^\};/ms;
    my @masks = map { /^\t\{ BTILE_ID_BLOCK, (0x[0-9a-f]{4}), F_ITEM_ACTIVE \},?$/ ? hex( $1 ) : -1 } split( /\n/, $tab // '' );
    is_deeply( \@masks, [ map { 1 << $_ } 0 .. $#items ], 'T-datagen-07-items: all_items[] masks' );

    # 128K: dataset and local index in that dataset
    my ( %seen, @want );
    for my $s ( @screens ) {
        my ( $name, $ds ) = @$s;
        push @want, sprintf( "\t{ .dataset_num = %d, .dataset_local_screen_num = %d },\t// Screen '%s'", $ds, $seen{ $ds }++ // 0, $name );
    }
    my ( $map ) = $c =~ /^struct screen_dataset_map_s screen_dataset_map\[ (\d+ \] = \{\n.*?)^\};/ms;
    is( $map, sprintf( "%d ] = {\n%s\n", scalar @screens, join( "\n", @want ) ), 'T-datagen-07-dsmap: 128K screen_dataset_map' );
}

# 48K (forced): the local index is the global one
{
    my $res = run_datagen( make( @{ $games[0] } ), target => 48 );
    is( $res->{status}, 0, '48K: datagen exits 0' ) or diag( $res->{err} );
    my $c = slurp( "$res->{gen}/game_data.c" );
    my ( $map ) = $c =~ /^struct screen_dataset_map_s screen_dataset_map\[ \d+ \] = \{\n(.*?)^\};/ms;
    my @local = map { /\.dataset_local_screen_num = (\d+) \},\t\/\/ Screen '(\w+)'$/ ? "$2=$1" : $_ } split( /\n/, $map // '' );
    is_deeply( \@local, [ map { "$screens[ $_ ][0]=$_" } 0 .. $#screens ], 'T-datagen-07-dsmap: 48K local screen indexes are the global ones' );
}

done_testing();
