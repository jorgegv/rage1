#!/usr/bin/env perl
# T-mapgen-03: tools/mapgen.pl with screens larger than the ZX's 32x24 cells,
# as those of the CPC, 40x25 cells in mode 1 and 80x25 in mode 2 (#546;
# doc/testing/TEST-PLAN.md §5.4).
#
# For each size, a map of 2x2 screens drawn here with GD from cells of the
# games/mapgen tileset, so the expected output follows from how it was drawn:
# walls along the borders between screens with a hole in each one, and a wall,
# an item, a crumb and a drawn hotzone near the right side of a screen, beyond
# column 32 (and pixel 255).  Checked: the cells of the BTILEs of each screen
# (with --coalesce-tiny-btiles), the item and the crumb, the hotzones, the warp
# rules in the four directions, the check map, and a second run from the
# tileset cache.  Then datagen builds the C data of that map for cpc464, with
# the positions over 255 as they are, and refuses it for zx48.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use File::Temp qw( tempdir );
use GD;
use Test::More;
use BankTest qw( $ROOT run_tool slurp write_file );
use DatagenTest qw( make_game run_datagen edit_file );

# the tileset, 8x2 cells: a 4x2 wall, a 2x2 item, a 1x1 crumb and a black column
my $full = GD::Image->newFromPng( "$ROOT/games/mapgen/game_data/png/test-tiles.png", 1 ) or die 'GD: test-tiles.png';
my $tiles = GD::Image->new( 64, 16, 1 );
$tiles->copy( $full, 0, 0, 40, 32, 32, 16 );
$tiles->copy( $full, 32, 0, 0, 0, 16, 16 );
$tiles->copy( $full, 48, 0, 72, 32, 8, 8 );
my $TILEDEF = "wall 0 0 4 2 obstacle\ncandy 0 4 2 2 item\npill 0 6 1 1 crumb type=Pill\n";

sub mapgen {
    my ( $dir, @args ) = @_;
    my $res = run_tool( cwd => $dir, timeout => 120, cmd => [ $^X, "$ROOT/tools/mapgen.pl", @args ] );
    $res->{'all'} = $res->{'out'} . $res->{'err'};
    return $res;
}

# the largest screens and the last position of the game area are accepted
{
    my $dir = tempdir( CLEANUP => 1 );
    write_file( "$dir/tiles.png", $tiles->png );
    write_file( "$dir/tiles.tiledef", $TILEDEF );
    my $img = GD::Image->new( 8, 8, 1 );
    $img->copy( $tiles, 0, 0, 0, 0, 8, 8 );
    write_file( "$dir/map.png", $img->png );
    my $res = mapgen( $dir, qw( --screen-cols 1 --screen-rows 1 --game-area-top 24 --game-area-left 79
        --hero-sprite-width 16 --hero-sprite-height 16 --game-data-dir gd tiles.png map.png ) );
    is( $res->{'status'}, 0, 'game area at 24,79: exit 0' ) or diag( $res->{'all'} );
    like( slurp( "$dir/gd/map/AutoScreen_000_000.gdata" ), qr/\tROW=24 COL=79 /, 'game area at 24,79: ROW=24 COL=79' );
}

# screen size, game area top and left, CPC_MODE
for my $case ( [ 40, 25, 0, 0, '1_MONO' ], [ 38, 23, 1, 1, '1_MONO' ], [ 80, 25, 0, 0, '2' ] ) {
    my ( $C, $R, $top, $left, $mode ) = @$case;
    my $name = "screens of ${C}x$R at $top,$left";
    my $root = make_game();
    my $dir = "$root/build";	# as in the build, with the PNGs in game_data/png
    write_file( "$dir/game_data/png/tiles.png", $tiles->png );
    write_file( "$dir/game_data/png/tiles.tiledef", $TILEDEF );

    # the map; %drawn has the cells of the BTILEs of each screen
    my %drawn;
    my $img = GD::Image->new( 16 * $C, 16 * $R, 1 );
    my $put = sub {
        my ( $row, $col, $tile_col, $w, $h ) = @_;
        $img->copy( $tiles, 8 * $col, 8 * $row, 8 * $tile_col, 0, 8 * $w, 8 * $h );
        for my $r ( $row .. $row + $h - 1 ) {
            $drawn{ sprintf( 'AutoScreen_%03d_%03d', $r / $R, $_ / $C ) }{ ( $r % $R + $top ) . ',' . ( $_ % $C + $left ) }++ for $col .. $col + $w - 1;
        }
    };
    # walls at both sides of each border; the holes: rows 10-13, and the 5 columns from C - 6
    for my $r ( grep { $_ % $R < 10 or $_ % $R > 13 } 0 .. 2 * $R - 1 ) {
        $put->( $r, $_, 0, 1, 1 ) for $C - 1, $C;
    }
    for my $c ( grep { ( $_ % $C < $C - 6 or $_ % $C > $C - 2 ) and $_ != $C - 1 and $_ != $C } 0 .. 2 * $C - 1 ) {
        $put->( $_, $c, 0, 1, 1 ) for $R - 1, $R;
    }
    $put->( 3, $C - 6, 0, 4, 2 );		# wall on screen 0,0
    $put->( 7, $C - 5, 4, 2, 2 );		# item on screen 0,0
    $put->( 16, 2 * $C - 3, 6, 1, 1 );	# crumb on screen 0,1
    # hotzone of 10x12 pixels on screen 0,1
    my $hz_x = 8 * ( $C - 9 ) + 3;
    $img->filledRectangle( 8 * $C + $hz_x, 33, 8 * $C + $hz_x + 9, 44, $img->colorAllocate( 0, 255, 0 ) );
    write_file( "$dir/game_data/png/map.png", $img->png );
    my $start = 'hero.startup_xpos=' . 8 * ( $left + $C - 10 ) . ' hero.startup_ypos=' . 8 * ( $top + 10 );
    write_file( "$dir/game_data/png/map.mapdef", join( '', map { "$_ dataset=0 $start\n" } '0 0', '0 1', '1 0', '1 1' ) );

    my @args = ( '--screen-cols', $C, '--screen-rows', $R, '--game-area-top', $top, '--game-area-left', $left,
        qw( --hero-sprite-width 16 --hero-sprite-height 16 --auto-hotzones --coalesce-tiny-btiles --generate-check-map ) );
    my @png = map { "game_data/png/$_.png" } qw( tiles map );
    my $res = mapgen( $dir, @args, '--update-tileset-cache', '--game-data-dir', 'game_data', @png );
    is( $res->{'status'}, 0, "$name: exit 0" ) or do { diag( $res->{'all'} ); next };
    my $gd = "$dir/game_data";
    my %map = map { $_ => slurp( "$gd/map/$_.gdata" ) } sort keys %drawn;
    my %flow = map { $_ => slurp( "$gd/flow/$_.gdata" ) } sort keys %drawn;
    my @S = sort keys %drawn;	# screens 0,0 0,1 1,0 1,1

    # the cells of the BTILEs placed
    my %size = ( 'crumb' => [ 1, 1 ] );
    for my $f ( glob( "$gd/btiles/auto_*.gdata" ) ) {
        my ( $n, $rows, $cols ) = slurp( $f ) =~ /NAME\s+(\S+)\s+ROWS\s+(\d+)\s+COLS\s+(\d+)/;
        $size{ $n } = [ $rows, $cols ];
    }
    for my $s ( @S ) {
        my %placed;
        while ( $map{ $s } =~ /^\t(?:OBSTACLE|ITEM|(CRUMB))\t(.*)ROW=(\d+) COL=(\d+)/mg ) {
            my ( $crumb, $args, $row, $col ) = ( $1, $2, $3, $4 );
            my ( $h, $w ) = @{ $size{ $crumb ? 'crumb' : ( $args =~ /BTILE=(\S+)/ )[0] } };
            for my $r ( $row .. $row + $h - 1 ) { $placed{ "$r,$_" }++ for $col .. $col + $w - 1 }
        }
        is_deeply( \%placed, $drawn{ $s }, "$name: $s: the BTILEs cover the cells drawn, once" );
    }
    like( $map{ $S[0] }, qr/^\tOBSTACLE\t.*BTILE=tiles_r0_wall\tROW=@{[ $top + 3 ]} COL=@{[ $left + $C - 6 ]} /m, "$name: the wall" );
    like( $map{ $S[0] }, qr/^\tITEM\t.*\tROW=@{[ $top + 7 ]} COL=@{[ $left + $C - 5 ]}$/m, "$name: the item" );
    like( $map{ $S[1] }, qr/^\tCRUMB\t.*TYPE=Pill ROW=@{[ $top + 16 ]} COL=@{[ $left + $C - 3 ]}$/m, "$name: the crumb" );

    # hotzones: [ x, y, width, height ] on the screen
    my ( $x0, $y0 ) = ( 8 * $left, 8 * $top );
    my %door = (
        right => [ $x0 + 8 * $C - 8, $y0 + 80, 8, 32 ],
        left  => [ $x0, $y0 + 80, 8, 32 ],
        down  => [ $x0 + 8 * $C - 48, $y0 + 8 * $R - 8, 40, 8 ],
        up    => [ $x0 + 8 * $C - 48, $y0, 40, 8 ],
    );
    my %want = ( $S[0] => [ @door{ qw( right down ) } ], $S[1] => [ @door{ qw( left down ) }, [ $x0 + $hz_x, $y0 + 33, 10, 12 ] ],
        $S[2] => [ @door{ qw( right up ) } ], $S[3] => [ @door{ qw( left up ) } ] );
    for my $s ( @S ) {
        my @got = $map{ $s } =~ /^\tHOTZONE\t\S+\t(X=\d+ Y=\d+ PIX_WIDTH=\d+ PIX_HEIGHT=\d+)$/mg;
        is_deeply( [ sort @got ], [ sort map { sprintf( 'X=%d Y=%d PIX_WIDTH=%d PIX_HEIGHT=%d', @$_ ) } @{ $want{ $s } } ], "$name: $s: hotzones" );
    }

    # warp rules: the hero just out of the hotzone of the other screen
    my %warp = ( right => 'X=' . ( $x0 + 8 ), left => 'X=' . ( $x0 + 8 * $C - 8 - 16 ),
        down => 'Y=' . ( $y0 + 8 ), up => 'Y=' . ( $y0 + 8 * $R - 8 - 16 ) );
    my %dest = ( $S[0] => [ right => $S[1], down => $S[2] ], $S[1] => [ left => $S[0], down => $S[3] ],
        $S[2] => [ right => $S[3], up => $S[0] ], $S[3] => [ left => $S[2], up => $S[1] ] );
    for my $s ( @S ) {
        my %d = @{ $dest{ $s } };
        my @got = $flow{ $s } =~ /^\tDO\tWARP_TO_SCREEN DEST_SCREEN=(.*)$/mg;
        is_deeply( [ sort @got ], [ sort map { "$d{ $_ } DEST_HERO_$warp{ $_ }" } keys %d ], "$name: $s: warp rules" );
    }

    # the check map: outlines of the item, the crumb and the door to the right
    my $check = GD::Image->newFromPng( "$gd/check/map-check-map.png", 1 );
    is( join( 'x', $check->getBounds ), 16 * $C . 'x' . 16 * $R, "$name: check map: size" );
    my $rgb = sub { sprintf( '%02X%02X%02X', $check->rgb( $check->getPixel( @_ ) ) ) };
    is( $rgb->( 8 * ( $C - 5 ), 56 ), '0000FF', "$name: check map: the item" );
    is( $rgb->( 8 * ( 2 * $C - 3 ), 128 ), 'FFFF00', "$name: check map: the crumb" );
    is( $rgb->( 8 * $C - 1, 96 ), '00FF00', "$name: check map: the hotzone" );

    # the same output from the tileset cache
    $res = mapgen( $dir, @args, '--use-tileset-cache', '--game-data-dir', 'cached', @png );
    is( $res->{'status'}, 0, "$name: --use-tileset-cache: exit 0" ) or diag( $res->{'all'} );
    is_deeply( [ grep { slurp( "$dir/cached/map/$_.gdata" ) ne $map{ $_ } or slurp( "$dir/cached/flow/$_.gdata" ) ne $flow{ $_ } } @S ], [],
        "$name: --use-tileset-cache: the same screens and rules" );

    # datagen
    unlink( "$gd/map/Main.gdata" ) or die $!;
    my ( $bottom, $right ) = ( $top + $R - 1, $left + $C - 1 );
    edit_file( $root, 'game_config/Game.gdata', qr/^\tSCREEN.*?^\tGAME_AREA[^\n]*$/ms,
        "\tSCREEN\tINITIAL=$S[0]\n\tDEFAULT_BG_ATTR\tINK_WHITE | PAPER_BLACK\n\tCRUMB_TYPE\tNAME=Pill BTILE=tiles_r0_pill\n\tINVENTORY_AREA\tTOP=0 LEFT=0 BOTTOM=0 RIGHT=9\n" .
        "\tGAME_AREA\tTOP=$top LEFT=$left BOTTOM=$bottom RIGHT=$right" );
    $res = run_datagen( $root );
    isnt( $res->{'status'}, 0, "$name: datagen for zx48 fails" );
    like( $res->{'err'}, qr/^GAME_AREA: .*: RIGHT=$right does not fit on the ZX screen, RIGHT must be 0\.\.31$/m, "$name: datagen for zx48: message" );
    edit_file( $root, 'game_config/Game.gdata', qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\tcpc464\n\tGFX_BACKEND\tJSP\n\tCPC_MODE\t$mode" );
    $res = run_datagen( $root );
    is( $res->{'status'}, 0, "$name: datagen for cpc464: exit 0" ) or diag( $res->{'err'} );
    my $c = join( '', map { slurp( $_ ) } split( /\n/, `find $res->{'gen'} -name '*.[ch]'` ) );
    for my $s ( @S ) {
        my ( $hz ) = $c =~ /^struct hotzone_info_s screen_${s}_hotzones\[ \d+ \] = \{\n(.*?)^\};/ms;
        my @got = ( $hz // '' ) =~ /(\.x\.part\.integer = \d+, \.y\.part\.integer = \d+, \.xmax = \d+, \.ymax = \d+)/g;
        is_deeply( [ sort @got ], [ sort map { sprintf( '.x.part.integer = %d, .y.part.integer = %d, .xmax = %d, .ymax = %d',
            $_->[0], $_->[1], $_->[0] + $_->[2] - 1, $_->[1] + $_->[3] - 1 ) } @{ $want{ $s } } ], "$name: datagen for cpc464: $s: hotzones" );
    }
    my $back = ( $warp{'left'} =~ /(\d+)/ )[0];
    is( scalar( () = $c =~ /\.hero_x = $back,/g ), 2, "$name: datagen for cpc464: the two warps to x $back" );
}

done_testing();
