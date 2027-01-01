#!/usr/bin/env perl
# T-mapgen-02: tools/mapgen.pl option handling and errors
# (doc/testing/TEST-PLAN.md §5.4).
#
# Each case runs mapgen in a fresh temporary directory on a small tileset
# cut from the games/mapgen one (the 4x2 wall at cell 4,5 of test-tiles.png,
# defined as wall_1x1 and wall_4x2; small, so each run is fast) and a small
# map drawn here with GD by copying tileset cells, so the expected output
# follows from how the map was drawn.  Screens are 8x6 cells (64x48 pixels).
# Expected
# behaviour comes from mapgen's usage text and doc/design/MAPGEN.md,
# doc/design/MAPGEN-DESIGN.md:
#  - errors: missing options and out-of-range values (usage text ranges); a
#    BTILE PNG without its .tiledef, or missing; map pixel size not a multiple
#    of 8, cell size not a multiple of the screen size; a MAPDEF screen outside
#    the map; a map cell that is no BTILE ("report that some of the BTILEs
#    could not be identified", MAPGEN-DESIGN.md), while a cell drawn only in
#    the hotzone colour (and black) is accepted;
#  - options: --game-area-top/left offset ROW/COL (cells; the HOTZONE X/Y
#    offset is checked by T-mapgen-01); --generate-check-map; without --auto-hotzones only drawn
#    hotzones exist, a drawn one across a border is split in two with warp
#    rules; --hotzone-color; --auto-hotzone-width; --auto-hotzones puts
#    hotzones only over holes in a border ("tries to
#    find holes between screens", MAPGEN.md): none on a walled border, one
#    over the gap only on a border with one gap, none when
#    --auto-hotzone-bgcolor is a colour the gap is not;
#  - --auto-hotzones looks for the obstacles, not for the pixels (#550): a wall
#    with black lines is no hole, a decoration, item or crumb in a hole does
#    not close nor split it, a passage at a corner has a hotzone; where the
#    other screen has a wall next to the hole the hotzone is shorter, so that
#    its rule (5 pixels of the hero over the hotzone) fires only where he fits
#    in the hole; a hole too narrow for that, or with an obstacle or harmful
#    BTILE where he would land, gives a warning; --auto-hotzone-width must be 5
#    or more, and leave room for the hero in the screen; a drawn hotzone gives
#    a warning if it has less than 5 pixels at a side of the border, or if the
#    hero can land on an obstacle or harmful BTILE with it;
#  - the defaults the usage text shows for --auto-hotzone-width,
#    --hotzone-color and --tileset-cache-file are the ones used (#493);
#  - --coalesce-tiny-btiles names its BTILEs with valid characters only, even
#    when the map or tileset file name has others (#494);
#  - a "-- Screen (r,c): matched" line for each screen that has BTILEs, whole
#    or only 1x1 cells, and none for an empty screen (#495);
#  - a decoration, item, crumb or harmful BTILE of fewer than 6 cells is
#    placed whole, with its type, not as 1x1 obstacle cells; a 1x1 crumb or a
#    1x2 decoration is not coalesced with the obstacle cells next to it by
#    --coalesce-tiny-btiles (#498);
#  - a screen with 256 BTILEs placed, all 1x1 cells, is
#    accepted: the engine counts them in a uint16_t (btile_data.num_btiles,
#    engine/include/rage1/map.h), mapgen's per-screen limit (#499);
#  - a KEY=VALUE value is split on the first '=' only, as datagen does (#187,
#    #272): a MAPDEF title=a=b gives TITLE "a=b", and a GAME_CONFIG
#    CRUMB_TYPE NAME=a=b matches a crumb BTILE of tiledef type=a=b;
#  - input that was misread or ignored (#540): MAPDEF lines may start with
#    blanks, blank lines are skipped, row and column must be integers, two
#    screens cannot have the same name, and the metadata message is printed
#    only when there is a MAPDEF file; the two colour options are accepted in
#    lower case and must be one of the 15 ZX colours; no map PNG is an error;
#    a drawn hotzone smaller than 4x4 pixels is an error naming its cell, but
#    the hotzone colour in the graphics of a BTILE is not; the CRUMB_TYPE
#    message names Game.gdata; it can be in any file of the GAME_CONFIG, or in a
#    patch, and in a line cut with '\' (#541);
#  - the pixels of a BTILE with the hotzone colour are in no hotzone, nor
#    change the size of the one that touches them; a drawn hotzone on a screen
#    without BTILEs is left out with a warning, an automatic one without it;
#    one warning for each BTILE on the map with a cell filled with the hotzone
#    colour, which a hotzone cell can be taken for, and none for a BTILE with
#    only some pixels of it; a MAPDEF value without '=' is an error; the check
#    map has the border of every screen, also with more screens than cells in a
#    screen (#544).

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use File::Temp qw( tempdir );
use GD;
use Test::More;
use BankTest qw( $ROOT run_tool slurp write_file );

my $full = GD::Image->newFromPng( "$ROOT/games/mapgen/game_data/png/test-tiles.png", 1 ) or die 'GD: test-tiles.png';
my $tiles = GD::Image->new( 32, 16, 1 );
$tiles->copy( $full, 0, 0, 40, 32, 32, 16 );
my $TILEDEF = "wall_1x1 0 0 1 1 obstacle\nwall_4x2 0 0 4 2 obstacle\n";
my @WALL = ( 0, 0 );	# tileset cell of wall_1x1

# new_dir(): a fresh directory with the tileset (tiles.png + tiles.tiledef)
sub new_dir {
    my $dir = tempdir( CLEANUP => 1 );
    write_file( "$dir/tiles.png", $tiles->png );
    write_file( "$dir/tiles.tiledef", $TILEDEF );
    return $dir;
}

# draw_map( $file, $width, $height, [ map_row, map_col, tile_row, tile_col, cells_w, cells_h ]... ):
# a black map with tileset cells copied in
sub draw_map {
    my ( $file, $w, $h, @copies ) = @_;
    my $img = GD::Image->new( $w, $h, 1 );
    $img->filledRectangle( 0, 0, $w - 1, $h - 1, $img->colorAllocate( 0, 0, 0 ) );
    $img->copy( $tiles, 8 * $_->[1], 8 * $_->[0], 8 * $_->[3], 8 * $_->[2], 8 * ( $_->[4] // 1 ), 8 * ( $_->[5] // 1 ) ) for @copies;
    write_file( $file, $img->png );
    return $img;
}

# rewrites a map PNG with a filled rectangle of colour RRGGBB
sub fill_rect {
    my ( $file, $img, $x1, $y1, $x2, $y2, $rgb ) = @_;
    $img->filledRectangle( $x1, $y1, $x2, $y2, $img->colorAllocate( map { hex } $rgb =~ /(..)(..)(..)/ ) );
    write_file( $file, $img->png );
}

my @STD = ( '--screen-cols', 8, '--screen-rows', 6, '--game-data-dir', 'gd', '--game-area-top', 0,
    '--game-area-left', 0, '--hero-sprite-width', 16, '--hero-sprite-height', 16 );

# mapgen( $dir, @args ): runs mapgen in $dir
sub mapgen {
    my ( $dir, @args ) = @_;
    my $res = run_tool( cwd => $dir, timeout => 30, cmd => [ $^X, "$ROOT/tools/mapgen.pl", @args ] );
    $res->{'all'} = $res->{'out'} . $res->{'err'};
    return $res;
}

# fails( $name, $res, $msg_re ): non-zero exit with a message
sub fails {
    my ( $name, $res, $re ) = @_;
    isnt( $res->{'status'}, 0, "$name: non-zero exit" );
    like( $res->{'all'}, $re, "$name: message" );
}

sub gdata { my ( $dir, $f ) = @_; return -f "$dir/gd/$f" ? slurp( "$dir/gd/$f" ) : '' }

######## options: missing and out of range (checked before any PNG is read)

{
    my $dir = new_dir();
    draw_map( "$dir/map.png", 64, 48, [ 0, 0, @WALL ] );
    fails( 'no arguments', mapgen( $dir ), qr/^Usage: mapgen\.pl/m );
    my @no_cols = @STD[ 2 .. $#STD ];
    fails( 'no --screen-cols', mapgen( $dir, @no_cols, 'tiles.png', 'map.png' ), qr/^Usage: mapgen\.pl/m );
    fails( 'one PNG only', mapgen( $dir, @STD, 'map.png' ), qr/^Usage: mapgen\.pl/m );
    my %range = (
        '--screen-cols'        => [ [ 0, 81 ], qr/--screen-cols must be in 1-80 range/ ],
        '--screen-rows'        => [ [ 26 ], qr/--screen-rows must be in 1-25 range/ ],
        '--game-area-top'      => [ [ 25 ], qr/--game-area-top must be in 0-24 range/ ],
        '--game-area-left'     => [ [ 80 ], qr/--game-area-left must be in 0-79 range/ ],
        '--hero-sprite-width'  => [ [ 0 ], qr/--hero-sprite-width must be greater than 0/ ],
        '--hero-sprite-height' => [ [ 0 ], qr/--hero-sprite-height must be greater than 0/ ],
    );
    for my $opt ( sort keys %range ) {
        for my $v ( @{ $range{ $opt }[0] } ) {
            my @args = @STD;
            $args[ ( grep { $STD[ $_ ] eq $opt } 0 .. $#STD )[0] + 1 ] = $v;
            fails( "$opt $v", mapgen( $dir, @args, 'tiles.png', 'map.png' ), $range{ $opt }[1] );
        }
    }
    ok( !-e "$dir/gd", 'option errors: no output directory written' );
}

######## missing tileset, bad map sizes, MAPDEF outside the map

{
    my $dir = new_dir();
    draw_map( "$dir/map.png", 64, 48, [ 0, 0, @WALL ] );
    rename( "$dir/tiles.tiledef", "$dir/tiles.td" ) or die $!;
    fails( 'tileset without .tiledef', mapgen( $dir, @STD, 'tiles.png', 'map.png' ),
        qr/all PNG files except the main map must have associated \.tiledef files.*tiles\.png/s );
    rename( "$dir/tiles.td", "$dir/missing.tiledef" ) or die $!;
    fails( 'tileset PNG missing (its .tiledef present)', mapgen( $dir, @STD, 'missing.png', 'map.png' ), qr/missing\.png/ );
    write_file( "$dir/tiles.tiledef", $TILEDEF );
    fails( 'map PNG missing', mapgen( $dir, @STD, 'tiles.png', 'nomap.png' ), qr/nomap\.png/ );

    draw_map( "$dir/odd.png", 68, 48, [ 0, 0, @WALL ] );
    fails( 'map width 68 pixels', mapgen( $dir, @STD, 'tiles.png', 'odd.png' ), qr/not a multiple of 8/ );
    draw_map( "$dir/rows.png", 64, 56, [ 0, 0, @WALL ] );
    fails( 'map of 7 cell rows, screens of 6', mapgen( $dir, @STD, 'tiles.png', 'rows.png' ), qr/must be a multiple of screen height/ );
    draw_map( "$dir/cols.png", 72, 48, [ 0, 0, @WALL ] );
    fails( 'map of 9 cell columns, screens of 8', mapgen( $dir, @STD, 'tiles.png', 'cols.png' ), qr/must be a multiple of screen width/ );

    write_file( "$dir/map.mapdef", "0 1 name=Beyond\n" );
    fails( 'MAPDEF screen 0,1 on a 1x1 map', mapgen( $dir, @STD, 'tiles.png', 'map.png' ), qr/column 1 is outside of the map/ );
    write_file( "$dir/map.mapdef", "1 0 name=Below\n" );
    fails( 'MAPDEF screen 1,0 on a 1x1 map', mapgen( $dir, @STD, 'tiles.png', 'map.png' ), qr/row 1 is outside of the map/ );
}

######## no map PNG (#540)

{
    my $dir = new_dir();
    write_file( "$dir/tiles2.$_", slurp( "$dir/tiles.$_" ) ) for qw( png tiledef );
    my $res = mapgen( $dir, @STD, 'tiles.png', 'tiles2.png' );
    fails( 'every PNG has a .tiledef', $res, qr/there is no main map/ );
    unlike( $res->{'all'}, qr/uninitialized/, 'every PNG has a .tiledef: no Perl warnings' );
}

######## MAPDEF lines (#540)

{
    my $dir = new_dir();
    draw_map( "$dir/map.png", 128, 48, [ 1, 1, 0, 0, 4, 2 ], [ 1, 9, 0, 0, 4, 2 ] );	# wall_4x2 on screens 0,0 and 0,1
    my $res = mapgen( $dir, @STD, 'tiles.png', 'map.png' );
    is( $res->{'status'}, 0, 'no MAPDEF: exit 0' ) or diag( $res->{'all'} );
    unlike( $res->{'all'}, qr/MAPDEF/, 'no MAPDEF: no message that it was loaded' );

    write_file( "$dir/map.mapdef", "# comment\n  \t\n 0 1 name=Corridor title=The_Corridor\n\t0 0\tname=Start\n" );
    $res = mapgen( $dir, @STD, 'tiles.png', 'map.png' );
    is( $res->{'status'}, 0, 'MAPDEF lines with leading blanks: exit 0' ) or diag( $res->{'all'} );
    is( $res->{'err'}, '', 'MAPDEF lines with leading blanks: nothing on stderr' );
    like( $res->{'out'}, qr/^-- Screen metadata loaded from MAPDEF file$/m, 'MAPDEF: message that it was loaded' );
    like( gdata( $dir, 'map/Corridor.gdata' ), qr/^\tTITLE\t"The Corridor"$/m, 'MAPDEF " 0 1 name=Corridor": TITLE on Corridor' );
    like( $res->{'out'}, qr/^-- File gd\/map\/$_\.gdata for screen '$_' was created$/m, "MAPDEF lines with leading blanks: screen $_" ) for qw( Corridor Start );
    unlike( $res->{'out'}, qr/AutoScreen/, 'MAPDEF lines with leading blanks: both screens named' );

    for my $case ( [ 'x y name=Foo', 'row' ], [ '0 y name=Foo', 'column' ], [ '-1 0 name=Foo', 'row' ], [ '0', 'column' ] ) {
        write_file( "$dir/map.mapdef", "# comment\n$case->[0]\n" );
        fails( "MAPDEF line '$case->[0]'", mapgen( $dir, @STD, 'tiles.png', 'map.png' ), qr/map\.mapdef:2: $case->[1] must be an integer value/ );
    }

    # a value without '=' (#544)
    for my $case ( [ '0 0 name', 'name' ], [ '0 0 title=The Hall', 'Hall' ] ) {
        write_file( "$dir/map.mapdef", "# comment\n$case->[0]\n" );
        my $res = mapgen( $dir, @STD, 'tiles.png', 'map.png' );
        fails( "MAPDEF line '$case->[0]'", $res, qr/map\.mapdef:2: '$case->[1]': metadata syntax error, both key and value are needed/ );
        unlike( $res->{'all'}, qr/uninitialized/, "MAPDEF line '$case->[0]': no Perl warnings" );
    }

    write_file( "$dir/map.mapdef", "0 0 name=Same\n0 1 name=Same\n" );
    fails( 'MAPDEF: two screens with one name', mapgen( $dir, @STD, 'tiles.png', 'map.png' ), qr/screens \(0,0\) and \(0,1\) have the same name 'Same'/ );
}

######## a map cell that is no BTILE

{
    my $dir = new_dir();
    my $img = draw_map( "$dir/map.png", 64, 48, [ 1, 1, 0, 0, 4, 2 ] );	# wall_4x2
    $img->setPixel( 40 + $_, 32 + $_, $img->colorAllocate( 255, 0, 0 ) ) for 0 .. 7;	# cell 4,5: a red diagonal
    write_file( "$dir/map.png", $img->png );
    my $res = mapgen( $dir, @STD, 'tiles.png', 'map.png' );
    isnt( $res->{'status'}, 0, 'unknown cell: non-zero exit' );
    like( $res->{'all'}, qr/\(4,5\) \(pixel x=40,y=32\) matches no BTILE/, 'unknown cell: reported with its cell and pixel position' );

    # the same cell half covered by a drawn hotzone (4x8 pixels): accepted, the hotzone found
    $img = draw_map( "$dir/map.png", 64, 48, [ 1, 1, 0, 0, 4, 2 ] );
    fill_rect( "$dir/map.png", $img, 40, 32, 43, 39, '00FF00' );
    $res = mapgen( $dir, @STD, 'tiles.png', 'map.png' );
    is( $res->{'status'}, 0, 'hotzone-colour cell: exit 0' ) or diag( $res->{'all'} );
    like( gdata( $dir, 'map/AutoScreen_000_000.gdata' ), qr/^\s*HOTZONE\s+NAME=\S+\s+X=40 Y=32 PIX_WIDTH=4 PIX_HEIGHT=8$/m,
        'hotzone-colour cell: hotzone found' );
}

######## options

# --game-area-top/left offset BTILE ROW/COL; --generate-check-map
{
    my $dir = new_dir();
    draw_map( "$dir/map.png", 64, 48, [ 3, 4, 0, 0, 4, 2 ] );	# wall_4x2 at cell 3,4
    my $res = mapgen( $dir, @STD, 'tiles.png', 'map.png' );
    is( $res->{'status'}, 0, 'area 0,0: exit 0' ) or diag( $res->{'all'} );
    like( gdata( $dir, 'map/AutoScreen_000_000.gdata' ), qr/^\s*OBSTACLE\s+NAME=\S+\s+BTILE=tiles_r0_wall_4x2\s+ROW=3 COL=4\b/m, 'area 0,0: ROW=3 COL=4' );
    ok( !-e "$dir/gd/check", 'no --generate-check-map: no check map' );
    my @args = @STD;
    @args[ 7, 9 ] = ( 2, 3 );	# --game-area-top 2 --game-area-left 3
    $res = mapgen( $dir, @args, '--generate-check-map', 'tiles.png', 'map.png' );
    is( $res->{'status'}, 0, 'area 2,3: exit 0' ) or diag( $res->{'all'} );
    like( gdata( $dir, 'map/AutoScreen_000_000.gdata' ), qr/^\s*OBSTACLE\s+NAME=\S+\s+BTILE=tiles_r0_wall_4x2\s+ROW=5 COL=7\b/m, 'area 2,3: ROW=5 COL=7' );
    ok( -f "$dir/gd/check/map-check-map.png", '--generate-check-map: gd/check/map-check-map.png' );
}

# the check map has the border of every screen, also when there are more
# screens across or down than cells in a screen of 8x6 (#544)
for my $size ( [ 9, 1 ], [ 1, 7 ] ) {
    my ( $cols, $rows ) = @$size;
    my $dir = new_dir();
    draw_map( "$dir/map.png", 64 * $cols, 48 * $rows, [ 1, 1, 0, 0, 4, 2 ] );
    my $res = mapgen( $dir, @STD, '--generate-check-map', 'tiles.png', 'map.png' );
    is( $res->{'status'}, 0, "check map of ${cols}x$rows screens: exit 0" ) or diag( $res->{'all'} );
    my $check = GD::Image->newFromPng( "$dir/gd/check/map-check-map.png", 1 );
    my @missing;
    for my $r ( 0 .. $rows - 1 ) {
        for my $c ( 0 .. $cols - 1 ) {
            my ( $x, $y ) = ( 64 * $c, 48 * $r );
            push @missing, "($r,$c)" if grep { join( ',', $check->rgb( $check->getPixel( @$_ ) ) ) ne '255,255,255' }
                [ $x, $y + 24 ], [ $x + 63, $y + 24 ], [ $x + 32, $y ], [ $x + 32, $y + 47 ];
        }
    }
    is( "@missing", '', "check map of ${cols}x$rows screens: every screen has its border" );
}

# two screens side by side, open border; hotzones drawn or automatic
{
    my $dir = new_dir();
    # walls on the outer frame of the 16x6-cell map, the shared border (cols 7, 8) open
    my @walls = ( ( map { [ 0, $_, @WALL ], [ 5, $_, @WALL ] } 0 .. 15 ), ( map { [ $_, 0, @WALL ], [ $_, 15, @WALL ] } 1 .. 4 ) );
    my $img = draw_map( "$dir/map.png", 128, 48, @walls );
    my $res = mapgen( $dir, @STD, 'tiles.png', 'map.png' );
    is( $res->{'status'}, 0, 'two screens: exit 0' ) or diag( $res->{'all'} );
    unlike( gdata( $dir, 'map/AutoScreen_000_000.gdata' ) . gdata( $dir, 'map/AutoScreen_000_001.gdata' ), qr/HOTZONE/,
        'no --auto-hotzones, nothing drawn: no HOTZONE' );

    # a green rectangle across the border (global x 56-71, y 16-31): split in two, with warp rules
    fill_rect( "$dir/map.png", $img, 56, 16, 71, 31, '00FF00' );
    $res = mapgen( $dir, @STD, 'tiles.png', 'map.png' );
    is( $res->{'status'}, 0, 'drawn hotzone: exit 0' ) or diag( $res->{'all'} );
    like( gdata( $dir, 'map/AutoScreen_000_000.gdata' ), qr/^\s*HOTZONE\s+NAME=(\S+)\s+X=56 Y=16 PIX_WIDTH=8 PIX_HEIGHT=16\b/m, 'drawn hotzone: left part, x 56-63' );
    like( gdata( $dir, 'map/AutoScreen_000_001.gdata' ), qr/^\s*HOTZONE\s+NAME=(\S+)\s+X=0 Y=16 PIX_WIDTH=8 PIX_HEIGHT=16\b/m, 'drawn hotzone: right part, x 0-7 of screen 0,1' );
    like( gdata( $dir, 'flow/AutoScreen_000_000.gdata' ), qr/WARP_TO_SCREEN DEST_SCREEN=AutoScreen_000_001 DEST_HERO_X=8\b/,
        'drawn hotzone: warp right, hero just after the 8-pixel linked hotzone' );
    like( gdata( $dir, 'flow/AutoScreen_000_001.gdata' ), qr/WARP_TO_SCREEN DEST_SCREEN=AutoScreen_000_000 DEST_HERO_X=40\b/,
        'drawn hotzone: warp left, hero (16 wide) ends just before the linked hotzone (64 - 8 - 16)' );

    # --hotzone-color: the same rectangle in bright magenta
    fill_rect( "$dir/map.png", $img, 56, 16, 71, 31, 'FF00FF' );
    $res = mapgen( $dir, @STD, '--hotzone-color', 'FF00FF', 'tiles.png', 'map.png' );
    is( $res->{'status'}, 0, '--hotzone-color FF00FF: exit 0' ) or diag( $res->{'all'} );
    like( gdata( $dir, 'map/AutoScreen_000_000.gdata' ), qr/^\s*HOTZONE\s+NAME=\S+\s+X=56 Y=16 PIX_WIDTH=8 PIX_HEIGHT=16\b/m, '--hotzone-color FF00FF: magenta hotzone found' );

    # the same in lower case (#540)
    $res = mapgen( $dir, @STD, '--hotzone-color', 'ff00ff', 'tiles.png', 'map.png' );
    is( $res->{'status'}, 0, '--hotzone-color ff00ff: exit 0' ) or diag( $res->{'all'} );
    like( gdata( $dir, 'map/AutoScreen_000_000.gdata' ), qr/^\s*HOTZONE\s+NAME=\S+\s+X=56 Y=16 PIX_WIDTH=8 PIX_HEIGHT=16\b/m, '--hotzone-color ff00ff: magenta hotzone found' );

    # not a ZX colour (#540)
    for my $opt ( '--hotzone-color', '--auto-hotzone-bgcolor' ) {
        fails( "$opt $_", mapgen( $dir, @STD, $opt, $_, 'tiles.png', 'map.png' ), qr/^\Q$opt\E must be one of the 15 ZX colors/m ) for qw( FF00FE magenta C000FF );
    }

    # --auto-hotzones --auto-hotzone-width 6, nothing drawn
    fill_rect( "$dir/map.png", $img, 56, 16, 71, 31, '000000' );
    $res = mapgen( $dir, @STD, '--auto-hotzones', '--auto-hotzone-width', 6, 'tiles.png', 'map.png' );
    is( $res->{'status'}, 0, '--auto-hotzones: exit 0' ) or diag( $res->{'all'} );
    my @hz0 = gdata( $dir, 'map/AutoScreen_000_000.gdata' ) =~ /^\s*HOTZONE\s+NAME=\S+\s+X=(\d+) Y=\d+ PIX_WIDTH=(\d+)/mg;
    my @hz1 = gdata( $dir, 'map/AutoScreen_000_001.gdata' ) =~ /^\s*HOTZONE\s+NAME=\S+\s+X=(\d+) Y=\d+ PIX_WIDTH=(\d+)/mg;
    is( "@hz0 / @hz1", '58 6 / 0 6', '--auto-hotzone-width 6: one hotzone each side of the border, 6 pixels wide' );
    like( gdata( $dir, 'flow/AutoScreen_000_000.gdata' ), qr/DEST_SCREEN=AutoScreen_000_001 DEST_HERO_X=6\b/, '--auto-hotzone-width 6: warp right to x 6' );
}

# --auto-hotzones on a border walled from top to bottom: no hole, no hotzone
{
    my $dir = new_dir();
    draw_map( "$dir/map.png", 128, 48, map { [ $_, 7, @WALL ], [ $_, 8, @WALL ] } 0 .. 5 );
    my $res = mapgen( $dir, @STD, '--auto-hotzones', 'tiles.png', 'map.png' );
    is( $res->{'status'}, 0, 'walled border: exit 0' ) or diag( $res->{'all'} );
    unlike( gdata( $dir, 'map/AutoScreen_000_000.gdata' ) . gdata( $dir, 'map/AutoScreen_000_001.gdata' ), qr/HOTZONE/, 'walled border: no HOTZONE' );
    unlike( gdata( $dir, 'flow/AutoScreen_000_000.gdata' ) . gdata( $dir, 'flow/AutoScreen_000_001.gdata' ), qr/WARP_TO_SCREEN/, 'walled border: no warp rule' );
}

# --auto-hotzones on a border walled but for a gap at cell rows 2-3 (y 16-31):
# one hotzone each side, over the gap only, with its warp rule
{
    my $dir = new_dir();
    draw_map( "$dir/map.png", 128, 48, map { [ $_, 7, @WALL ], [ $_, 8, @WALL ] } 0, 1, 4, 5 );
    my $res = mapgen( $dir, @STD, '--auto-hotzones', 'tiles.png', 'map.png' );
    is( $res->{'status'}, 0, 'border with a gap: exit 0' ) or diag( $res->{'all'} );
    my @hz0 = gdata( $dir, 'map/AutoScreen_000_000.gdata' ) =~ /^\s*HOTZONE\s+NAME=\S+\s+(X=\d+ Y=\d+ PIX_WIDTH=\d+ PIX_HEIGHT=\d+)/mg;
    my @hz1 = gdata( $dir, 'map/AutoScreen_000_001.gdata' ) =~ /^\s*HOTZONE\s+NAME=\S+\s+(X=\d+ Y=\d+ PIX_WIDTH=\d+ PIX_HEIGHT=\d+)/mg;
    is( join( ' / ', @hz0, @hz1 ), 'X=56 Y=16 PIX_WIDTH=8 PIX_HEIGHT=16 / X=0 Y=16 PIX_WIDTH=8 PIX_HEIGHT=16',
        'border with a gap: one hotzone each side, over the gap only' );
    my @warp0 = gdata( $dir, 'flow/AutoScreen_000_000.gdata' ) =~ /WARP_TO_SCREEN (DEST_SCREEN=\S+ DEST_HERO_X=\d+)/g;
    my @warp1 = gdata( $dir, 'flow/AutoScreen_000_001.gdata' ) =~ /WARP_TO_SCREEN (DEST_SCREEN=\S+ DEST_HERO_X=\d+)/g;
    is( join( ' / ', @warp0, @warp1 ), 'DEST_SCREEN=AutoScreen_000_001 DEST_HERO_X=8 / DEST_SCREEN=AutoScreen_000_000 DEST_HERO_X=40',
        'border with a gap: one warp rule each side' );

    # the gap is black: with another background colour it is no hole
    $res = mapgen( $dir, @STD, '--auto-hotzones', '--auto-hotzone-bgcolor', '0000FF', 'tiles.png', 'map.png' );
    is( $res->{'status'}, 0, '--auto-hotzone-bgcolor 0000FF: exit 0' ) or diag( $res->{'all'} );
    unlike( gdata( $dir, 'map/AutoScreen_000_000.gdata' ) . gdata( $dir, 'map/AutoScreen_000_001.gdata' ), qr/HOTZONE/,
        '--auto-hotzone-bgcolor 0000FF: a black gap is no hole, no HOTZONE' );
}

# --auto-hotzone-bgcolor in lower case (#540): the same gap, filled with blue
{
    my $dir = new_dir();
    my $img = draw_map( "$dir/map.png", 128, 48, map { [ $_, 7, @WALL ], [ $_, 8, @WALL ] } 0, 1, 4, 5 );
    my $blue = GD::Image->new( 32, 24, 1 );	# the tileset and a blue cell at 2,0
    $blue->copy( $tiles, 0, 0, 0, 0, 32, 16 );
    $blue->filledRectangle( 0, 16, 7, 23, $blue->colorAllocate( 0, 0, 255 ) );
    write_file( "$dir/tiles.png", $blue->png );
    write_file( "$dir/tiles.tiledef", $TILEDEF . "blue 2 0 1 1 decoration\n" );
    fill_rect( "$dir/map.png", $img, 56, 16, 71, 31, '0000FF' );
    my $res = mapgen( $dir, @STD, '--auto-hotzones', '--auto-hotzone-bgcolor', '0000ff', 'tiles.png', 'map.png' );
    is( $res->{'status'}, 0, '--auto-hotzone-bgcolor 0000ff: exit 0' ) or diag( $res->{'all'} );
    like( gdata( $dir, 'map/AutoScreen_000_000.gdata' ), qr/^\s*HOTZONE\s+NAME=\S+\s+X=56 Y=16 PIX_WIDTH=8 PIX_HEIGHT=16\b/m, '--auto-hotzone-bgcolor 0000ff: hotzone over the blue gap' );
}

######## drawn hotzones smaller than 4x4 pixels (#540)

{
    my $dir = new_dir();
    for my $size ( [ 3, 3 ], [ 3, 16 ], [ 16, 3 ] ) {
        my ( $w, $h ) = @$size;
        my $img = draw_map( "$dir/map.png", 64, 48, [ 1, 1, 0, 0, 4, 2 ] );
        fill_rect( "$dir/map.png", $img, 42, 33, 42 + $w - 1, 33 + $h - 1, '00FF00' );
        fails( "hotzone of ${w}x$h pixels", mapgen( $dir, @STD, 'tiles.png', 'map.png' ),
            qr/areas of the HOTZONE color.*too small for a HOTZONE.*4x4 pixels.*Cell \(4,5\) \(pixel x=42,y=33\)/s );
    }
    my $img = draw_map( "$dir/map.png", 64, 48, [ 1, 1, 0, 0, 4, 2 ] );
    fill_rect( "$dir/map.png", $img, 42, 33, 45, 36, '00FF00' );
    my $res = mapgen( $dir, @STD, 'tiles.png', 'map.png' );
    is( $res->{'status'}, 0, 'hotzone of 4x4 pixels: exit 0' ) or diag( $res->{'all'} );
    like( gdata( $dir, 'map/AutoScreen_000_000.gdata' ), qr/^\s*HOTZONE\s+NAME=\S+\s+X=42 Y=33 PIX_WIDTH=4 PIX_HEIGHT=4$/m, 'hotzone of 4x4 pixels: found' );

    # a BTILE with a green line of 1 pixel in its graphics
    my $green = GD::Image->new( 32, 16, 1 );
    $green->copy( $tiles, 0, 0, 0, 0, 32, 16 );
    $green->line( 0, 3, 31, 3, $green->colorAllocate( 0, 255, 0 ) );
    write_file( "$dir/tiles.png", $green->png );
    $img = GD::Image->new( 64, 48, 1 );
    $img->copy( $green, 8, 8, 0, 0, 32, 16 );
    write_file( "$dir/map.png", $img->png );
    $res = mapgen( $dir, @STD, 'tiles.png', 'map.png' );
    is( $res->{'status'}, 0, 'BTILE with thin green graphics: exit 0' ) or diag( $res->{'all'} );

    # a hotzone of 3x3 pixels that touches that line: still an error
    fill_rect( "$dir/map.png", $img, 40, 10, 42, 12, '00FF00' );
    fails( 'hotzone of 3x3 pixels that touches green graphics', mapgen( $dir, @STD, 'tiles.png', 'map.png' ),
        qr/too small for a HOTZONE.*Cell \(1,5\) \(pixel x=40,y=10\)/s );
}

# the green pixels of a BTILE are not part of the hotzones that touch it (#544)
{
    my $dir = new_dir();
    # green_btile( $rect... ): the tileset with green rectangles [ x1, y1, x2, y2 ]
    my $green_btile = sub {
        my $img = GD::Image->new( 32, 16, 1 );
        $img->copy( $tiles, 0, 0, 0, 0, 32, 16 );
        $img->filledRectangle( @$_, $img->colorAllocate( 0, 255, 0 ) ) for @_;
        write_file( "$dir/tiles.png", $img->png );
        return $img;
    };
    # draw( $tiles, $cell_row, $cell_col, $rect ): a map with the BTILE there and the hotzone $rect
    my $draw = sub {
        my ( $btile, $row, $col, $rect ) = @_;
        my $img = GD::Image->new( 64, 48, 1 );
        $img->copy( $btile, 8 * $col, 8 * $row, 0, 0, 32, 16 );
        fill_rect( "$dir/map.png", $img, @$rect, '00FF00' );
    };

    # an 8x16 hotzone on a floor whose top line is green in 5, 6 or 7 pixels of each cell
    for my $n ( 5 .. 7 ) {
        my $floor = $green_btile->( map { [ 8 * $_, 0, 8 * $_ + $n - 1, 0 ] } 0 .. 3 );
        # black after the green pixels, as in a tuft of grass
        $floor->filledRectangle( 8 * $_ + $n, 0, 8 * $_ + 7, 0, $floor->colorAllocate( 0, 0, 0 ) ) for 0 .. 3;
        write_file( "$dir/tiles.png", $floor->png );
        $draw->( $floor, 4, 2, [ 24, 16, 31, 31 ] );
        my $res = mapgen( $dir, @STD, 'tiles.png', 'map.png' );
        is( $res->{'status'}, 0, "hotzone on a floor with $n green pixels: exit 0" ) or diag( $res->{'all'} );
        like( gdata( $dir, 'map/AutoScreen_000_000.gdata' ), qr/^\s*HOTZONE\s+NAME=\S+\s+X=24 Y=16 PIX_WIDTH=8 PIX_HEIGHT=16$/m,
            "hotzone on a floor with $n green pixels: its size as drawn" );
        unlike( $res->{'err'}, qr/WARNING/, "hotzone on a floor with $n green pixels: no warning" );
    }

    # an 8x8 hotzone to the right of a wall whose last column is green in 6 rows of each cell
    my $wall = $green_btile->( [ 31, 0, 31, 5 ], [ 31, 8, 31, 13 ] );
    $draw->( $wall, 2, 0, [ 32, 16, 39, 23 ] );
    my $res = mapgen( $dir, @STD, 'tiles.png', 'map.png' );
    is( $res->{'status'}, 0, 'hotzone beside a wall with green pixels: exit 0' ) or diag( $res->{'all'} );
    like( gdata( $dir, 'map/AutoScreen_000_000.gdata' ), qr/^\s*HOTZONE\s+NAME=\S+\s+X=32 Y=16 PIX_WIDTH=8 PIX_HEIGHT=8$/m,
        'hotzone beside a wall with green pixels: its size as drawn' );

    # a BTILE with a green area of 32x8 pixels: no hotzone over it, only the drawn one
    my $grass = $green_btile->( [ 0, 4, 31, 11 ] );
    $draw->( $grass, 2, 1, [ 40, 16, 47, 31 ] );
    $res = mapgen( $dir, @STD, 'tiles.png', 'map.png' );
    is( $res->{'status'}, 0, 'hotzone beside a BTILE with a green area: exit 0' ) or diag( $res->{'all'} );
    my @hz = gdata( $dir, 'map/AutoScreen_000_000.gdata' ) =~ /^\s*HOTZONE\s+NAME=\S+\s+(.*)$/mg;
    is( "@hz", 'X=40 Y=16 PIX_WIDTH=8 PIX_HEIGHT=16', 'hotzone beside a BTILE with a green area: the drawn hotzone only' );
    unlike( $res->{'err'}, qr/WARNING/, 'hotzone beside a BTILE with a green area, no cell filled: no warning' );

    # a hotzone of 3x3 pixels at the left of that green area, with one of 8x16
    # at the right of it: still an error
    my $img = GD::Image->new( 64, 48, 1 );
    $img->copy( $grass, 8, 16, 0, 0, 32, 16 );
    fill_rect( "$dir/map.png", $img, 40, 16, 47, 31, '00FF00' );
    fill_rect( "$dir/map.png", $img, 5, 21, 7, 23, '00FF00' );
    fails( 'hotzone of 3x3 pixels joined to another one by green graphics', mapgen( $dir, @STD, 'tiles.png', 'map.png' ),
        qr/too small for a HOTZONE.*Cell \(2,0\) \(pixel x=5,y=21\)/s );
}

# hotzone cells equal to a green cell of the tileset are taken as that BTILE:
# one warning for the BTILE, not one for each cell
{
    my $dir = new_dir();
    my $green = GD::Image->new( 40, 16, 1 );	# the tileset and a green cell at 0,4
    $green->copy( $tiles, 0, 0, 0, 0, 32, 16 );
    $green->filledRectangle( 32, 0, 39, 7, $green->colorAllocate( 0, 255, 0 ) );
    write_file( "$dir/tiles.png", $green->png );
    my $img = draw_map( "$dir/map.png", 64, 48, [ 0, 0, 0, 0, 4, 2 ] );
    fill_rect( "$dir/map.png", $img, 24, 24, 47, 39, '00FF00' );
    for my $opt ( [], [ '--coalesce-tiny-btiles' ] ) {
        my $res = mapgen( $dir, @STD, @$opt, 'tiles.png', 'map.png' );
        is( $res->{'status'}, 0, "hotzone equal to a BTILE @$opt: exit 0" ) or diag( $res->{'all'} );
        my @warnings = grep { /WARNING/ } split( /\n/, $res->{'err'} );
        is( scalar( @warnings ), 1, "hotzone equal to a BTILE @$opt: one warning" );
        like( $warnings[0] // '', qr/BTILE tiles_r0_cell_r000c004, first found at cell \(3,3\) \(pixel x=24,y=24\), has cells filled with the HOTZONE color.*--hotzone-color/,
            "hotzone equal to a BTILE @$opt: the BTILE and the cell" );
    }
}

# two drawn hotzones that touch, of 8x8 and 5x8 pixels, are matched as one:
# what is left of them is no error
{
    my $dir = new_dir();
    my $img = draw_map( "$dir/map.png", 64, 48, [ 1, 1, 0, 0, 4, 2 ] );
    fill_rect( "$dir/map.png", $img, 40, 24, 47, 31, '00FF00' );
    fill_rect( "$dir/map.png", $img, 40, 32, 44, 39, '00FF00' );
    my $res = mapgen( $dir, @STD, 'tiles.png', 'map.png' );
    is( $res->{'status'}, 0, 'two hotzones that touch: exit 0' ) or diag( $res->{'all'} );
}

######## automatic hotzones and the obstacles (#550)

# Two screens of 16x12 cells side by side, hero of 16x16, 8-pixel hotzones.
# Each map is drawn with the left and right screens as text, a character for
# each cell: '#' wall, 'P' obstacle with 4 black lines, 't' decoration with no
# black line, 'i' item, 'c' crumb, 'h' harmful, '.' nothing.
{
    my %cell = ( '#' => [ 0, 0 ], 'P' => [ 2, 0 ], 't' => [ 2, 1 ], 'i' => [ 2, 2 ], 'h' => [ 2, 3 ], 'c' => [ 3, 0 ] );
    my $sheet = GD::Image->new( 32, 32, 1 );
    my ( $black, $red ) = ( $sheet->colorAllocate( 0, 0, 0 ), $sheet->colorAllocate( 255, 0, 0 ) );
    $sheet->filledRectangle( 0, 0, 31, 31, $black );
    $sheet->copy( $tiles, 0, 0, 0, 0, 32, 16 );
    $sheet->filledRectangle( 0, 16, 7, 19, $red );				# P
    $sheet->setPixel( 8 + $_, 16 + $_, $red ) for 0 .. 7;			# t
    $sheet->filledRectangle( 18, 18, 21, 21, $red );				# i
    $sheet->filledRectangle( 24, 17, 31, 18, $red );				# h
    $sheet->filledRectangle( 3, 24, 4, 31, $red );				# c
    my $tiledef = $TILEDEF . "plat 2 0 1 1 obstacle\ntex 2 1 1 1 decoration\nitem 2 2 1 1 item\n" .
        "lava 2 3 1 1 harmful\ncrumb 3 0 1 1 crumb type=dot\n";
    my $game = "BEGIN_GAME_CONFIG\n\tCRUMB_TYPE NAME=dot BTILE=dot\nEND_GAME_CONFIG\n";

    # door_map( $args, \@left, \@right ): runs mapgen and returns its result, with
    # 'hz' => the hotzones of the two screens, "left Y+HEIGHT ... / right ..."
    my $door_map = sub {
        my ( $args, $left, $right, $drawn ) = @_;
        my $dir = tempdir( CLEANUP => 1 );
        write_file( "$dir/tiles.png", $sheet->png );
        write_file( "$dir/tiles.tiledef", $tiledef );
        write_file( "$dir/gd/game_config/Game.gdata", $game );
        my $img = GD::Image->new( 256, 8 * @$left, 1 );
        $img->filledRectangle( 0, 0, 255, 8 * @$left - 1, $img->colorAllocate( 0, 0, 0 ) );
        for my $r ( 0 .. $#{ $left } ) {
            my @line = split( //, $left->[ $r ] . $right->[ $r ] );
            for my $c ( grep { $line[ $_ ] ne '.' } 0 .. $#line ) {
                $img->copy( $sheet, 8 * $c, 8 * $r, 8 * $cell{ $line[ $c ] }[1], 8 * $cell{ $line[ $c ] }[0], 8, 8 );
            }
        }
        $img->filledRectangle( @$drawn, $img->colorAllocate( 0, 255, 0 ) ) if $drawn;
        write_file( "$dir/map.png", $img->png );
        my $res = mapgen( $dir, '--screen-cols', 16, '--screen-rows', scalar( @$left ), '--game-data-dir', 'gd',
            '--game-area-top', 0, '--game-area-left', 0, '--hero-sprite-width', 16, '--hero-sprite-height', 16,
            @$args, 'tiles.png', 'map.png' );
        $res->{'hz'} = join( ' / ', map {
            join( ' ', map { join( '+', @$_ ) } sort { $a->[0] <=> $b->[0] } map { [ /Y=(\d+) PIX_WIDTH=\d+ PIX_HEIGHT=(\d+)/ ] }
                grep { /^\s*HOTZONE\s/ } split( /\n/, gdata( $dir, "map/AutoScreen_000_00$_.gdata" ) ) ) } 0, 1 );
        $res->{'rules'} = join( ' / ', map { scalar( () = gdata( $dir, "flow/AutoScreen_000_00$_.gdata" ) =~ /WARP_TO_SCREEN/g ) } 0, 1 );
        return $res;
    };
    # rows( $border, $rest ): 12 rows of a screen: walls at the top and bottom
    # rows, and the 10 characters of $border, from top to bottom, at the column
    # next to the border of the left (side 0) or right (side 1) screen
    my $rows = sub {
        my ( $side, $column, $depth ) = @_;
        $depth //= 1;
        my @r = ( '#' x 16 );
        push @r, ( $side ? ( $_ x $depth ) . ( '.' x ( 15 - $depth ) ) . '#' : '#' . ( '.' x ( 15 - $depth ) ) . ( $_ x $depth ) ) for split( //, $column );
        return [ @r, '#' x 16 ];
    };
    my $auto = [ '--auto-hotzones' ];
    my $open = '.' x 10;
    my $check = sub {
        my ( $name, $res, $hz, $err ) = @_;
        is( $res->{'status'}, 0, "$name: exit 0" ) or diag( $res->{'all'} );
        is( $res->{'hz'}, $hz, "$name: hotzones" );
        ref( $err ) ? like( $res->{'err'}, $err, "$name: warning" ) : is( $res->{'err'}, $err // '', "$name: no message" );
    };

    $check->( 'open border', $door_map->( $auto, $rows->( 0, $open ), $rows->( 1, $open ) ), '8+80 / 8+80' );
    $check->( 'wall with black lines at one side', $door_map->( $auto, $rows->( 0, $open ), $rows->( 1, 'P' x 10 ) ), ' / ' );
    $check->( 'decorated floor', $door_map->( $auto, $rows->( 0, 't' x 10, 4 ), $rows->( 1, 't' x 10, 4 ) ), '8+80 / 8+80' );
    $check->( 'items and crumbs in the hole', $door_map->( $auto, $rows->( 0, '...i......' ), $rows->( 1, '......c...' ) ), '8+80 / 8+80' );

    # a passage of 2 cells at the top corner of the screens, walls on both sides
    {
        my ( $l, $r ) = ( $rows->( 0, '.#########', 2 ), $rows->( 1, '.#########', 2 ) );
        ( $l->[0], $r->[0] ) = ( '#' . '.' x 15, '.' x 15 . '#' );
        $check->( 'passage at a corner', $door_map->( $auto, $l, $r ), '0+16 / 0+16' );
        $check->( 'passage at a corner, width 16', $door_map->( [ @$auto, '--auto-hotzone-width', 16 ], $l, $r ), '0+16 / 0+16' );
    }

    # a hole of 4 cells (y 32-63) in the wall of the right screen only.  From the
    # left the hero can be at any y: the rule must fire only with him at y 32 to
    # 48, and it fires with y + 11 >= top and y + 4 <= bottom of the hotzone.
    # From the right the wall keeps him in the hole
    {
        my $res = $door_map->( $auto, $rows->( 0, $open ), $rows->( 1, '###....###' ) );
        $check->( 'wall at the other side only', $res, '43+10 / 32+32' );
        my ( $y, $h ) = $res->{'hz'} =~ /^(\d+)\+(\d+)/;
        is( join( ' ', grep { ( $_ + 11 >= $y ) && ( $_ + 4 <= $y + $h - 1 ) } 8 .. 72 ), join( ' ', 32 .. 48 ),
            'wall at the other side only: the rule fires where the hero fits in the hole, and nowhere else' );
    }
    $check->( 'walls at both sides of a narrow hole', $door_map->( $auto, $rows->( 0, '####..####' ), $rows->( 1, '####..####' ) ), '40+16 / 40+16' );
    $check->( 'hole of 3 cells, wall at the other side only', $door_map->( $auto, $rows->( 0, $open ), $rows->( 1, '####...###' ) ), '51+2 / 40+24' );
    {
        my $res = $door_map->( $auto, $rows->( 0, $open ), $rows->( 1, '####..####' ) );
        is( $res->{'rules'}, '1 / 1', 'hole of 2 cells, wall at the other side only: a door' );
        like( $res->{'err'}, qr/^\*\* WARNING: The hero can go through a wall or land on an obstacle or harmful BTILE when he goes from screen \(0,0\) to \(0,1\), at pixels y=40\.\.55 of the map: make the hole 24 pixels or more, or put a wall at the side he comes from\n\z/,
            'hole of 2 cells, wall at the other side only: one warning' );
    }

    # a block two cells behind the border, at the rows of the lower half of the
    # hole: he can land at the upper half only
    {
        my $r = $rows->( 1, $open );
        substr( $r->[ $_ ], 2, 1 ) = '#' for 6 .. 10;
        $check->( 'obstacle where the hero would land', $door_map->( $auto, $rows->( 0, $open ), $r ), '8+29 / 8+80' );
        substr( $r->[ $_ ], 2, 1 ) = '#' for 1 .. 5;
        $check->( 'obstacle all along the landing', $door_map->( $auto, $rows->( 0, $open ), $r ), ' / 8+80',
            qr/^\*\* WARNING: No automatic HOTZONE from screen \(0,0\) to \(0,1\), at pixels y=8\.\.87 of the map: an obstacle or harmful BTILE is less than 24 pixels away from the border, and the hero needs that space\n\z/ );
        substr( $r->[ $_ ], 2, 1 ) = 'h' for 1 .. 10;
        $check->( 'harmful all along the landing', $door_map->( $auto, $rows->( 0, $open ), $r ), ' / 8+80', qr/^\*\* WARNING: No automatic HOTZONE from screen \(0,0\) to \(0,1\),[^\n]*\n\z/ );
    }

    # an obstacle inside a wide hotzone, not at the border itself: on the side
    # where he goes, and then (from the right) on the side he comes from
    {
        my $r = $rows->( 1, $open );
        substr( $r->[ $_ ], 1, 1 ) = '#' for 1 .. 10;
        my $res = $door_map->( [ @$auto, '--auto-hotzone-width', 16 ], $rows->( 0, $open ), $r );
        $check->( 'obstacle inside a wide hotzone', $res, ' / ',
            qr/^\*\* WARNING: No automatic HOTZONE from screen \(0,0\) to \(0,1\), at pixels y=8\.\.87 of the map: an obstacle or harmful BTILE is less than 32 pixels away from the border, and the hero needs that space\n\z/ );
        my $l = $rows->( 0, $open );
        substr( $l->[ $_ ], 14, 1 ) = '#' for 5 .. 10;
        $res = $door_map->( [ @$auto, '--auto-hotzone-width', 16 ], $l, $rows->( 1, $open ) );
        is( $res->{'hz'}, '8+32 / 8+21', 'obstacle inside a wide hotzone, on part of the hole: a door in the rest' );
    }

    # a hole that is not wanted for its colour is no wall: no warning
    {
        my ( $l, $r ) = map { $rows->( $_, 't' . $open =~ s/^.//r ) } 0, 1;
        $check->( '--auto-hotzone-bgcolor, decoration next to a hole', $door_map->( [ @$auto, '--auto-hotzone-bgcolor', '000000' ], $l, $r ), '16+72 / 16+72' );
        ( $l, $r ) = map { $rows->( $_, '.t..t.....' ) } 0, 1;
        $check->( '--auto-hotzone-bgcolor, hole of 2 cells between decorations', $door_map->( [ @$auto, '--auto-hotzone-bgcolor', '000000' ], $l, $r ), '24+16 48+40 / 24+16 48+40' );
    }

    # --auto-hotzone-width: 5 pixels or more, and the hero must fit next to it
    {
        my @map = ( $rows->( 0, $open ), $rows->( 1, $open ) );
        fails( "--auto-hotzone-width $_", $door_map->( [ @$auto, '--auto-hotzone-width', $_ ], @map ), qr/^--auto-hotzone-width must be 5 or more/m ) for -4, 0, 4;
        fails( '--auto-hotzone-width 113', $door_map->( [ @$auto, '--auto-hotzone-width', 113 ], @map ), qr/^--auto-hotzone-width must be 112 or less/m );
        is( $door_map->( [ @$auto, '--auto-hotzone-width', 5 ], @map )->{'hz'}, '8+80 / 8+80', '--auto-hotzone-width 5: accepted' );
    }

    # drawn hotzones (x_min, y_min, x_max, y_max of the map)
    $check->( 'drawn hotzone', $door_map->( [], $rows->( 0, $open ), $rows->( 1, $open ), [ 120, 40, 135, 55 ] ), '40+16 / 40+16' );
    $check->( 'drawn hotzone, 4 pixels at a side', $door_map->( [], $rows->( 0, $open ), $rows->( 1, $open ), [ 124, 40, 135, 55 ] ), '40+16 / 40+16',
        qr/^\*\* WARNING: Hotzone \(124,40\)-\(127,55\) has only 4 pixels at a side of the border, and the hero is not over it with less than 5: he cannot go from screen \(0,0\) to \(0,1\), at pixels y=40\.\.55 of the map\n\z/ );
    $check->( 'drawn hotzone, wall at the other side only', $door_map->( [], $rows->( 0, $open ), $rows->( 1, '####..####' ), [ 120, 40, 135, 55 ] ), '40+16 / 40+16',
        qr/^\*\* WARNING: The hero can go through a wall or land on an obstacle or harmful BTILE when he goes from screen \(0,0\) to \(0,1\), at pixels y=40\.\.55 of the map, with the hotzone that is drawn there\n\z/ );

    # an automatic door is not added where the user has drawn one
    $check->( 'drawn hotzone in an open border', $door_map->( $auto, $rows->( 0, '####..####' ), $rows->( 1, '####..####' ), [ 120, 40, 135, 55 ] ), '40+16 / 40+16' );
}

######## hotzones on screens without BTILEs (#544)

# three screens side by side, BTILEs on the first one only
{
    my $dir = new_dir();
    my $img = draw_map( "$dir/map.png", 192, 48, [ 1, 1, 0, 0, 4, 2 ] );
    my $res = mapgen( $dir, @STD, '--auto-hotzones', 'tiles.png', 'map.png' );
    is( $res->{'status'}, 0, 'automatic hotzones on empty screens: exit 0' ) or diag( $res->{'all'} );
    is( $res->{'err'}, '', 'automatic hotzones on empty screens: no message' );

    fill_rect( "$dir/map.png", $img, @$_, '00FF00' ) for [ 40, 32, 47, 39 ], [ 56, 16, 71, 31 ], [ 80, 16, 87, 23 ], [ 120, 16, 135, 31 ];
    $res = mapgen( $dir, @STD, 'tiles.png', 'map.png' );
    is( $res->{'status'}, 0, 'drawn hotzones on empty screens: exit 0' ) or diag( $res->{'all'} );
    is( $res->{'err'},
        "** WARNING: Hotzone (56,16)-(71,31) left out: no BTILEs in screen (0,1)\n" .
        "** WARNING: Hotzone (80,16)-(87,23) left out: no BTILEs in screen (0,1)\n" .
        "** WARNING: Hotzone (120,16)-(135,31) left out: no BTILEs in screen (0,1) nor (0,2)\n",
        'drawn hotzones on empty screens: a warning for each one, with its screens' );
    my @hz = gdata( $dir, 'map/AutoScreen_000_000.gdata' ) =~ /^\s*HOTZONE\s+NAME=\S+\s+(.*)$/mg;
    is( "@hz", 'X=40 Y=32 PIX_WIDTH=8 PIX_HEIGHT=8', 'drawn hotzones on empty screens: the one on the first screen is written' );
    ok( !-e "$dir/gd/map/AutoScreen_000_001.gdata", 'drawn hotzones on empty screens: the empty screen is not written' );
}

######## the defaults shown by the usage text are the ones used (#493)

{
    my $dir = new_dir();
    my $usage = mapgen( $dir )->{'all'};
    my ( $width ) = $usage =~ /^\s*--auto-hotzone-width\s.*\(default: (\d+)\)$/m;
    my ( $color ) = $usage =~ /^\s*--hotzone-color\s.*\(default: ([0-9A-F]{6})\)$/m;
    my ( $cache ) = $usage =~ /^\s*--tileset-cache-file\s.*\(default: (\S+)\)$/m;
    ok( defined( $width ) && defined( $color ) && defined( $cache ), 'usage: defaults of --auto-hotzone-width, --hotzone-color, --tileset-cache-file' )
        or diag( $usage );
    $width //= 0; $color //= '000000'; $cache //= '';

    # two screens, the shared border open (as above)
    my @walls = ( ( map { [ 0, $_, @WALL ], [ 5, $_, @WALL ] } 0 .. 15 ), ( map { [ $_, 0, @WALL ], [ $_, 15, @WALL ] } 1 .. 4 ) );
    my $img = draw_map( "$dir/map.png", 128, 48, @walls );
    my $res = mapgen( $dir, @STD, '--auto-hotzones', 'tiles.png', 'map.png' );
    is( $res->{'status'}, 0, 'default --auto-hotzone-width: exit 0' ) or diag( $res->{'all'} );
    my @hz = gdata( $dir, 'map/AutoScreen_000_001.gdata' ) =~ /^\s*HOTZONE\s+NAME=\S+\s+X=0 Y=\d+ PIX_WIDTH=(\d+)/mg;
    is( "@hz", $width, "default --auto-hotzone-width: hotzones $width pixels wide, as the usage says" );

    # a rectangle in the usage's default colour across the border, no --hotzone-color
    fill_rect( "$dir/map.png", $img, 56, 16, 71, 31, $color );
    $res = mapgen( $dir, @STD, 'tiles.png', 'map.png' );
    is( $res->{'status'}, 0, 'default --hotzone-color: exit 0' ) or diag( $res->{'all'} );
    like( gdata( $dir, 'map/AutoScreen_000_000.gdata' ), qr/^\s*HOTZONE\s+NAME=\S+\s+X=56 Y=16 PIX_WIDTH=8 PIX_HEIGHT=16\b/m,
        "default --hotzone-color: a $color rectangle is a hotzone, as the usage says" );

    # --update-tileset-cache with no --tileset-cache-file writes the usage's default file
    $res = mapgen( $dir, @STD, '--update-tileset-cache', 'tiles.png', 'map.png' );
    is( $res->{'status'}, 0, 'default --tileset-cache-file: exit 0' ) or diag( $res->{'all'} );
    ok( $cache ne '' && -s "$dir/$cache", "default --tileset-cache-file: $cache written, as the usage says" );
}

######## --coalesce-tiny-btiles on a map whose file name has a hyphen (#494)

# a 3x2 block of 1x1 wall cells is coalesced into one synthetic BTILE, named
# after the map: its name must be one datagen accepts (NAME\s+(\w+), as
# lib/RAGE/Datagen/Parser.pm reads it), and the screen must place it by it
{
    my $dir = new_dir();
    draw_map( "$dir/my-map.v2.png", 64, 48, map { my $r = $_; map { [ $r, $_, @WALL ] } 2 .. 4 } 1 .. 2 );
    my $res = mapgen( $dir, @STD, '--coalesce-tiny-btiles', 'tiles.png', 'my-map.v2.png' );
    is( $res->{'status'}, 0, 'coalesce, hyphenated map name: exit 0' ) or diag( $res->{'all'} );
    like( $res->{'out'}, qr/^-- 6 tiny BTILEs coalesced into 1 synthethic BTILEs$/m, 'coalesce, hyphenated map name: 6 cells into 1 BTILE' );
    my ( $name ) = gdata( $dir, 'map/AutoScreen_000_000.gdata' ) =~ /^\s*OBSTACLE\s+NAME=\S+\s+BTILE=(synth_\S+)\s+ROW=1 COL=2\b/m;
    is( $name, 'synth_my_map_v2_00001', 'coalesce, hyphenated map name: the screen places synth_my_map_v2_00001' );
    my $btile = gdata( $dir, "btiles/auto_" . ( $name // '' ) . ".gdata" );
    like( $btile, qr/^\s*NAME\s+(\w+)$/m, 'coalesce, hyphenated map name: a BTILE NAME datagen accepts' );
}

# a tileset whose file name has characters other than [A-Za-z0-9_-.]: its
# BTILE names (prefix taken from the file name) must be valid too
{
    my $dir = new_dir();
    rename( "$dir/tiles.png", "$dir/my+tiles.png" ) or die $!;
    rename( "$dir/tiles.tiledef", "$dir/my+tiles.tiledef" ) or die $!;
    draw_map( "$dir/map.png", 64, 48, [ 1, 1, 0, 0, 4, 2 ], [ 4, 6, @WALL ] );	# wall_4x2 and a 1x1 cell
    my $res = mapgen( $dir, @STD, 'my+tiles.png', 'map.png' );
    is( $res->{'status'}, 0, 'tileset name with +: exit 0' ) or diag( $res->{'all'} );
    my @names = gdata( $dir, 'map/AutoScreen_000_000.gdata' ) =~ /^\s*OBSTACLE\s+NAME=\S+\s+BTILE=(\S+)/mg;
    is( "@names", 'my_tiles_r0_wall_4x2 my_tiles_r0_cell_r000c000', 'tileset name with +: BTILE names with + turned into _' );
    my @bad = grep { gdata( $dir, "btiles/auto_$_.gdata" ) !~ /^\s*NAME\s+(\w+)$/m } @names;
    is( "@bad", '', 'tileset name with +: BTILE NAMEs datagen accepts' );
}

######## a per-screen matched line for every screen with BTILEs, even 1x1 only (#495)

# three screens side by side: a whole wall_4x2 on the first, three separate
# 1x1 wall cells on the second, nothing on the third
{
    my $dir = new_dir();
    draw_map( "$dir/map.png", 192, 48, [ 1, 1, 0, 0, 4, 2 ], [ 1, 9, @WALL ], [ 3, 11, @WALL ], [ 4, 13, @WALL ] );
    my $res = mapgen( $dir, @STD, 'tiles.png', 'map.png' );
    is( $res->{'status'}, 0, 'per-screen lines: exit 0' ) or diag( $res->{'all'} );
    my @lines = $res->{'out'} =~ /^(-- Screen \(\d+,\d+\): matched .*)$/mg;
    is_deeply( \@lines, [ '-- Screen (0,0): matched 1 BTILEs, 0 tiny 1x1 BTILEs', '-- Screen (0,1): matched 0 BTILEs, 3 tiny 1x1 BTILEs' ],
        'per-screen lines: one for the whole BTILE screen and one for the 1x1-only screen, none for the empty one' );
    ok( -f "$dir/gd/map/AutoScreen_000_001.gdata" && !-e "$dir/gd/map/AutoScreen_000_002.gdata",
        'per-screen lines: the screens with a line are the screens generated' );
}

######## decorations, items, crumbs and harmful BTILEs smaller than 6 cells (#498)

# a tileset with a 2x2 item, a 1x1 crumb, a 1x1 harmful, a 1x1 wall and a
# 1x2 decoration, cut from the games/mapgen one (candy, redpill, the top
# left cell of spot_1, wall_1x1 and the left column of candy_holder)
{
    my $small = GD::Image->new( 48, 16, 1 );
    $small->copy( $full, 0, 0, 0, 0, 16, 16 );	# candy, cells 0,0-1,1
    $small->copy( $full, 16, 0, 72, 32, 8, 8 );	# redpill, cell 0,2
    $small->copy( $full, 24, 0, 32, 0, 8, 8 );	# spike, cell 0,3
    $small->copy( $full, 32, 0, 40, 32, 8, 8 );	# wall, cell 0,4
    $small->copy( $full, 40, 0, 16, 0, 8, 16 );	# post, cells 0,5-1,5
    my $dir = tempdir( CLEANUP => 1 );
    write_file( "$dir/small.png", $small->png );
    write_file( "$dir/small.tiledef",
        "candy 0 0 2 2 item\nredpill 0 2 1 1 crumb type=RedPill\nspike 0 3 1 1 harmful\nwall 0 4 1 1 obstacle\npost 0 5 1 2 decoration\n" );

    # draw_small( $file, [ map_row, map_col, tile_row, tile_col, cells_w, cells_h ]... ): a black 8x6-cell map
    my $draw_small = sub {
        my ( $file, @copies ) = @_;
        my $img = GD::Image->new( 64, 48, 1 );
        $img->filledRectangle( 0, 0, 63, 47, $img->colorAllocate( 0, 0, 0 ) );
        $img->copy( $small, 8 * $_->[1], 8 * $_->[0], 8 * $_->[3], 8 * $_->[2], 8 * ( $_->[4] // 1 ), 8 * ( $_->[5] // 1 ) ) for @copies;
        write_file( $file, $img->png );
    };

    $draw_small->( "$dir/map.png", [ 1, 1, 0, 0, 2, 2 ], [ 1, 4, 0, 2 ], [ 3, 4, 0, 3 ], [ 4, 1, 0, 4 ], [ 1, 6, 0, 5, 1, 2 ] );
    my $res = mapgen( $dir, @STD, 'small.png', 'map.png' );
    is( $res->{'status'}, 0, 'small decoration, item, crumb, harmful: exit 0' ) or diag( $res->{'all'} );
    my @lines = sort grep { /^\t(OBSTACLE|DECORATION|ITEM|CRUMB|HARMFUL)\t/ } split( /\n/, gdata( $dir, 'map/AutoScreen_000_000.gdata' ) );
    s/\tNAME=GeneratedBTile_\d+/\tNAME=*/ for @lines;
    is_deeply( \@lines, [
            "\tCRUMB\tNAME=*\tTYPE=RedPill ROW=1 COL=4",
            "\tDECORATION\tNAME=*\tBTILE=small_r0_post\tROW=1 COL=6 ACTIVE=1 CAN_CHANGE_STATE=0",
            "\tHARMFUL\tNAME=*\tBTILE=small_r0_spike\tROW=3 COL=4 ACTIVE=1 CAN_CHANGE_STATE=0",
            "\tITEM\tNAME=small_r0_candy\tBTILE=small_r0_candy\tROW=1 COL=1",
            "\tOBSTACLE\tNAME=*\tBTILE=small_r0_cell_r000c004\tROW=4 COL=1 ACTIVE=1 CAN_CHANGE_STATE=0",
        ], 'small decoration, item, crumb, harmful: placed whole with their types, the wall as a 1x1 obstacle cell' );
    like( $res->{'out'}, qr/^-- Screen \(0,0\): matched 4 BTILEs, 1 tiny 1x1 BTILEs$/m,
        'small decoration, item, crumb, harmful: counted as whole BTILEs, the wall as a tiny one' );

    # a 3x2 block of a crumb and 5 wall cells: --coalesce-tiny-btiles leaves the crumb alone
    $draw_small->( "$dir/map.png", [ 1, 1, 0, 2 ], [ 1, 2, 0, 4 ], [ 1, 3, 0, 4 ], [ 2, 1, 0, 4 ], [ 2, 2, 0, 4 ], [ 2, 3, 0, 4 ] );
    $res = mapgen( $dir, @STD, '--coalesce-tiny-btiles', 'small.png', 'map.png' );
    is( $res->{'status'}, 0, 'coalesce next to a crumb: exit 0' ) or diag( $res->{'all'} );
    my $map = gdata( $dir, 'map/AutoScreen_000_000.gdata' );
    like( $map, qr/^\tCRUMB\tNAME=\S+\tTYPE=RedPill ROW=1 COL=1$/m, 'coalesce next to a crumb: the crumb is on the map' );
    is( scalar( () = $map =~ /^\tOBSTACLE\tNAME=\S+\tBTILE=small_r0_cell_r000c004\t/mg ), 5,
        'coalesce next to a crumb: the 5 wall cells stay 1x1, too few to coalesce' );

    # a 3x2 block of a 1x2 decoration and 4 wall cells: --coalesce-tiny-btiles
    # leaves the decoration alone
    $draw_small->( "$dir/map.png", [ 1, 1, 0, 5, 1, 2 ], [ 1, 2, 0, 4 ], [ 1, 3, 0, 4 ], [ 2, 2, 0, 4 ], [ 2, 3, 0, 4 ] );
    $res = mapgen( $dir, @STD, '--coalesce-tiny-btiles', 'small.png', 'map.png' );
    is( $res->{'status'}, 0, 'coalesce next to a decoration: exit 0' ) or diag( $res->{'all'} );
    $map = gdata( $dir, 'map/AutoScreen_000_000.gdata' );
    like( $map, qr/^\tDECORATION\tNAME=\S+\tBTILE=small_r0_post\tROW=1 COL=1 /m, 'coalesce next to a decoration: the decoration is on the map, whole' );
    is( scalar( () = $map =~ /^\tOBSTACLE\tNAME=\S+\tBTILE=small_r0_cell_r000c004\t/mg ), 4,
        'coalesce next to a decoration: the 4 wall cells stay 1x1, too few to coalesce' );
    unlike( $map, qr/BTILE=synth_/, 'coalesce next to a decoration: no synthetic obstacle' );
}

######## more than 255 BTILEs placed on a screen (#499)

# one 32x16-cell screen with 256 1x1 wall cells in a chessboard pattern (no
# two side by side, so no whole wall_4x2): 256 placements, one more than 255
# and under the engine's limit of 65535
{
    my $dir = new_dir();
    my @cells = grep { ( $_->[0] + $_->[1] ) % 2 == 0 } map { my $r = $_; map { [ $r, $_, @WALL ] } 0 .. 31 } 0 .. 15;
    draw_map( "$dir/map.png", 256, 128, @cells );
    my @args = @STD;
    @args[ 1, 3 ] = ( 32, 16 );	# --screen-cols 32 --screen-rows 16
    my $res = mapgen( $dir, @args, 'tiles.png', 'map.png' );
    is( $res->{'status'}, 0, '256 BTILEs on a screen: exit 0' ) or diag( $res->{'all'} );
    like( $res->{'out'}, qr/^-- Screen \(0,0\): matched 0 BTILEs, 256 tiny 1x1 BTILEs$/m, '256 BTILEs on a screen: all 256 placed' );
    is( scalar( () = gdata( $dir, 'map/AutoScreen_000_000.gdata' ) =~ /^\tOBSTACLE\t/mg ), 256, '256 BTILEs on a screen: 256 OBSTACLE lines' );
}

######## KEY=VALUE values containing '='

# MAPDEF screen metadata
{
    my $dir = new_dir();
    draw_map( "$dir/map.png", 64, 48, [ 1, 1, 0, 0, 4, 2 ] );	# wall_4x2
    write_file( "$dir/map.mapdef", "0 0 title=a=b\n" );
    my $res = mapgen( $dir, @STD, 'tiles.png', 'map.png' );
    is( $res->{'status'}, 0, "MAPDEF title=a=b: exit 0" ) or diag( $res->{'all'} );
    like( gdata( $dir, 'map/AutoScreen_000_000.gdata' ), qr/^\tTITLE\t"a=b"$/m, "MAPDEF title=a=b: TITLE \"a=b\"" );
}

# GAME_CONFIG CRUMB_TYPE, checked against the crumbs found on the map
{
    my $dir = new_dir();
    write_file( "$dir/tiles.tiledef", "wall_4x2 0 0 4 2 crumb type=a=b\n" );
    draw_map( "$dir/map.png", 64, 48, [ 1, 1, 0, 0, 4, 2 ] );
    write_file( "$dir/gd/game_config/Game.gdata",
        "BEGIN_GAME_CONFIG\n\tCRUMB_TYPE\tNAME=a=b BTILE=tiles_r0_wall_4x2\nEND_GAME_CONFIG\n" );
    my $res = mapgen( $dir, @STD, 'tiles.png', 'map.png' );
    is( $res->{'status'}, 0, "CRUMB_TYPE NAME=a=b: exit 0" ) or diag( $res->{'all'} );
    like( gdata( $dir, 'map/AutoScreen_000_000.gdata' ), qr/^\tCRUMB\tNAME=\S+\tTYPE=a=b ROW=1 COL=1$/m, "CRUMB_TYPE NAME=a=b: crumb of type a=b on the map" );
    like( $res->{'out'}, qr/^-- All needed CRUMB_TYPE definitions are present in GAME_CONFIG$/m,
        "CRUMB_TYPE NAME=a=b: the definition matches the crumb" );
}

# in another file, in a patch, and in a line cut with '\' (#541)
foreach my $c ( [ 'game_config/Crumbs.gdata', 'BEGIN' ], [ 'patches/game_config/p.gdata', 'PATCH' ] ) {
    my ( $file, $begin ) = @$c;
    my $dir = new_dir();
    write_file( "$dir/tiles.tiledef", "wall_4x2 0 0 4 2 crumb type=Pill\n" );
    draw_map( "$dir/map.png", 64, 48, [ 1, 1, 0, 0, 4, 2 ] );
    write_file( "$dir/gd/game_config/Game.gdata", "BEGIN_GAME_CONFIG\nEND_GAME_CONFIG\n" ) if $begin eq 'PATCH';
    write_file( "$dir/gd/$file", "${begin}_GAME_CONFIG\n\tCRUMB_TYPE\tNAME=Pill \\\n\n\t\tBTILE=tiles_r0_wall_4x2 // a pill\nEND_GAME_CONFIG\n" );
    my $res = mapgen( $dir, @STD, 'tiles.png', 'map.png' );
    is( $res->{'status'}, 0, "CRUMB_TYPE in $file: exit 0" ) or diag( $res->{'all'} );
    like( $res->{'out'}, qr/^-- All needed CRUMB_TYPE definitions are present in GAME_CONFIG$/m, "CRUMB_TYPE in $file: found" );
    unlike( $res->{'all'}, qr/will not check/, "CRUMB_TYPE in $file: no warning" );
}
{
    my $dir = new_dir();
    write_file( "$dir/tiles.tiledef", "wall_4x2 0 0 4 2 crumb type=Pill\n" );
    draw_map( "$dir/map.png", 64, 48, [ 1, 1, 0, 0, 4, 2 ] );
    my $res = mapgen( $dir, @STD, 'tiles.png', 'map.png' );
    like( $res->{'all'}, qr{^\*\* There are no files \S*gd/game_config/\*\.gdata, will not check CRUMB_TYPE definitions!$}m, 'no GAME_CONFIG: a warning' );
}

# the CRUMB_TYPE is missing: the message names the file that mapgen reads (#540)
{
    my $dir = new_dir();
    write_file( "$dir/tiles.tiledef", "wall_4x2 0 0 4 2 crumb type=Pill\n" );
    draw_map( "$dir/map.png", 64, 48, [ 1, 1, 0, 0, 4, 2 ] );
    write_file( "$dir/gd/game_config/Game.gdata", "BEGIN_GAME_CONFIG\nEND_GAME_CONFIG\n" );
    my $res = mapgen( $dir, @STD, 'tiles.png', 'map.png' );
    is( $res->{'status'}, 0, 'CRUMB_TYPE missing: exit 0' ) or diag( $res->{'all'} );
    like( $res->{'out'}, qr{game_config/Game\.gdata file.*CRUMB_TYPE\tNAME=Pill BTILE=tiles_r0_wall_4x2}s, 'CRUMB_TYPE missing: the file and the line to add' );
}

done_testing();
