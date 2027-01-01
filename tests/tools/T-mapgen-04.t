#!/usr/bin/env perl
# T-mapgen-04: tools/mapgen.pl --cpc-colors, maps and tilesets in the colours
# of the CPC (#551, doc/testing/TEST-PLAN.md §5.4).
#
# The tileset has tiles with any number of colours in each cell, and pairs of
# tiles that are the same one in ZX colours.  A map of two screens is drawn
# with them, and:
#  - the map drawn again from the files written (each BTILE placed, with the
#    piece of the tileset of its CPC_PNG_DATA) equals the map, and each BTILE
#    has the type of its tile; without the option the pairs are confused;
#  - a rotated or a mirrored tile is an error that names its cell, until the
#    tileset that tileset-rotate.sh or tileset-mirror.sh makes is given, also
#    if it is drawn only in the hotzone colour and black;
#  - a colour that is not exact goes to the nearest one of the CPC, with one
#    warning for each file and colour;
#  - the colour options take the 27 CPC colours; --coalesce-tiny-btiles is an
#    error; --auto-tileset-btiles works; a tileset cache made without the
#    option is not used with it, nor the other way round;
#  - datagen builds the game in CPC_MODE 0 and 1, and the BTILE data has the
#    pens of the pixels.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use File::Temp qw( tempdir );
use GD;
use Test::More;
use BankTest qw( $ROOT run_tool slurp write_file );
use DatagenTest qw( make_game run_datagen edit_file btile_pointers );

# the 27 colours of the CPC
my @CPC = map { my $g = $_; map { my $r = $_; map { "$r$g$_" } qw( 00 80 FF ) } qw( 00 80 FF ) } qw( 00 80 FF );

sub new_image {
    my ( $w, $h ) = @_;
    my $img = GD::Image->new( $w, $h, 1 );
    $img->filledRectangle( 0, 0, $w - 1, $h - 1, $img->colorAllocate( 0, 0, 0 ) );
    return $img;
}
sub set { my ( $img, $x, $y, $rgb ) = @_; $img->setPixel( $x, $y, $img->colorAllocate( map { hex } $rgb =~ /(..)(..)(..)/ ) ) }
sub rgb { my ( $img, $x, $y ) = @_; return sprintf( '%02X%02X%02X', $img->rgb( $img->getPixel( $x, $y ) ) ) }

# The tileset, 8x3 cells.  Row 0: stone and sand, one shape in two pairs of
# colours that are the same in ZX colours; an arrow with no symmetry, in 5
# colours; lava as sand with another colour.  Rows 1-2: a wall of 4x2 cells
# with the 27 colours, and a flower of 2x2 in 8 colours.
my @PALETTE = qw( 000000 FF8000 808000 80FF00 FFFF00 0000FF 800000 FFFFFF );
my $tiles = new_image( 64, 24 );
for my $y ( 0 .. 7 ) {
    for my $x ( 0 .. 7 ) {
        my $on = ( $x + $y ) % 3;
        set( $tiles, $x, $y, $on ? 'FF8000' : '000000' );		# stone
        set( $tiles, 8 + $x, $y, $on ? '808000' : '000000' );		# sand
        set( $tiles, 16 + $x, $y, $x + $y < 5 ? $PALETTE[ 1 + $x ] : $y == 0 ? 'FFFFFF' : '000000' );	# arrow
        set( $tiles, 24 + $x, $y, $on ? '80FF00' : '000000' );		# lava
    }
}
for my $y ( 0 .. 15 ) {
    set( $tiles, $_, 8 + $y, $CPC[ ( $_ + 5 * $y ) % 27 ] ) for 0 .. 31;	# wall
    set( $tiles, 32 + $_, 8 + $y, $PALETTE[ ( $_ * $y + $y ) % 8 ] ) for 0 .. 15;	# flower
}
my $TILEDEF = "stone 0 0 1 1 obstacle\nsand 0 1 1 1 decoration\narrow 0 2 1 1 decoration\nlava 0 3 1 1 harmful\n" .
    "wall 1 0 4 2 obstacle\nflower 1 4 2 2 item\n";
my %AT = ( stone => [ 0, 0, 1, 1 ], sand => [ 0, 1, 1, 1 ], arrow => [ 0, 2, 1, 1 ], lava => [ 0, 3, 1, 1 ], wall => [ 1, 0, 4, 2 ], flower => [ 1, 4, 2, 2 ] );

# two screens of 10x8 cells: [ tile, row, col ]
my ( $C, $R ) = ( 10, 8 );
my @PLACED = ( ( map { [ 'stone', 0, $_ ], [ 'stone', 7, $_ ] } 0 .. 19 ), [ 'wall', 1, 1 ], [ 'sand', 4, 9 ], [ 'sand', 5, 10 ],
    [ 'arrow', 4, 3 ], [ 'lava', 5, 5 ], [ 'flower', 2, 14 ], [ 'wall', 5, 15 ], [ 'arrow', 1, 19 ] );

sub draw_map {
    my $img = new_image( 16 * $C, 8 * $R );
    for ( @PLACED ) {
        my ( $row, $col, $w, $h ) = @{ $AT{ $_->[0] } };
        $img->copy( $tiles, 8 * $_->[2], 8 * $_->[1], 8 * $col, 8 * $row, 8 * $w, 8 * $h );
    }
    return $img;
}

sub new_dir {
    my $dir = tempdir( CLEANUP => 1 );
    write_file( "$dir/game_data/png/tiles.png", $tiles->png );
    write_file( "$dir/game_data/png/tiles.tiledef", $TILEDEF );
    write_file( "$dir/game_data/png/map.png", draw_map()->png );
    return $dir;
}
my @STD = ( '--screen-cols', $C, '--screen-rows', $R, qw( --game-data-dir game_data --game-area-top 1 --game-area-left 2
    --hero-sprite-width 16 --hero-sprite-height 16 ) );
my @PNG = qw( game_data/png/tiles.png game_data/png/map.png );
sub mapgen {
    my ( $dir, @args ) = @_;
    my $res = run_tool( cwd => $dir, timeout => 60, cmd => [ $^X, "$ROOT/tools/mapgen.pl", @STD, @args ] );
    $res->{'all'} = $res->{'out'} . $res->{'err'};
    return $res;
}

# redraw( $dir ): the map drawn from the files of mapgen, and the "TYPE tile"
# of each thing placed
sub redraw {
    my $dir = shift;
    my ( %btile, %png );
    for my $f ( glob( "$dir/game_data/btiles/auto_*.gdata" ) ) {
        my $s = slurp( $f );
        my ( $name ) = $s =~ /^\s*NAME\s+(\S+)$/m;
        my @art = $s =~ /^\s*((?:\w+_DATA|PIXELS|ATTR|PNG_\w+)\b.*?)\s*$/mg;
        $btile{ $name } = ( @art == 1 and $art[0] =~ /^CPC_PNG_DATA\s+FILE=(\S+) XPOS=(\d+) YPOS=(\d+) WIDTH=(\d+) HEIGHT=(\d+)$/ ) ? [ $1, $2, $3, $4, $5 ] : undef;
    }
    my $img = new_image( 16 * $C, 8 * $R );
    my @types;
    for my $s ( 0, 1 ) {
        for ( split( /\n/, slurp( "$dir/game_data/map/AutoScreen_000_00$s.gdata" ) ) ) {
            my ( $type, $name, $row, $col ) = /^\t(OBSTACLE|DECORATION|HARMFUL|ITEM)\t.*BTILE=(\S+).*ROW=(\d+) COL=(\d+)/ or next;
            my $b = $btile{ $name } or do { push @types, "$name: no CPC_PNG_DATA"; next };
            my $png = $png{ $b->[0] } //= GD::Image->newFromPng( "$dir/$b->[0]", 1 );
            $img->copy( $png, 8 * ( $s * $C + $col - 2 ), 8 * ( $row - 1 ), @{ $b }[ 1 .. 4 ] );
            push @types, "$type " . ( $name =~ s/^tiles_r0_//r );
        }
    }
    return ( $img, join( ', ', sort keys %{ { map { $_ => 1 } @types } } ) );
}
# the number of pixels that are not the same in two images
sub different {
    my ( $a, $b ) = @_;
    return scalar( grep { my $y = $_; grep { rgb( $a, $_, $y ) ne rgb( $b, $_, $y ) } 0 .. 16 * $C - 1 } 0 .. 8 * $R - 1 );
}

######## the map, with and without the option

my $TYPES = 'DECORATION arrow, DECORATION sand, HARMFUL lava, ITEM flower, OBSTACLE cell_r000c000, OBSTACLE wall';
{
    my $dir = new_dir();
    my $res = mapgen( $dir, '--cpc-colors', @PNG );
    is( $res->{'status'}, 0, '--cpc-colors: exit 0' ) or diag( $res->{'all'} );
    is( $res->{'err'}, '', '--cpc-colors: no warning' );
    my ( $img, $types ) = redraw( $dir );
    is( $types, $TYPES, '--cpc-colors: each tile has its type' );
    is( different( $img, draw_map() ), 0, '--cpc-colors: the BTILEs placed draw the map' );

    # a proof of the tileset: in ZX colours stone, sand and lava are not all different
    my $zx = new_dir();
    $res = mapgen( $zx, @PNG );
    my $maps = join( '', map { slurp( $_ ) } glob( "$zx/game_data/map/*.gdata" ) );
    isnt( $res->{'status'} == 0 && join( ' ', sort keys %{ { map { $_ => 1 } $maps =~ /^\t([A-Z]+)\tNAME=\S+\tBTILE=tiles_r0_(?:sand|lava|cell_r000c000)\b/mg } } ),
        'DECORATION HARMFUL OBSTACLE', 'without the option, some of the tiles are taken as another one' );
}

######## rotated and mirrored graphics

for my $case ( [ 'rotated', 'copyRotate90', 'tileset-rotate.sh', '-r', 'tiles_rr' ], [ 'mirrored', 'copyFlipHorizontal', 'tileset-mirror.sh', '-h' ] ) {
    my ( $what, $method, $script, $flag ) = @$case;
    my $dir = new_dir();
    my $arrow = new_image( 8, 8 );
    $arrow->copy( $tiles, 0, 0, 16, 0, 8, 8 );
    my $img = draw_map();
    $img->copy( $arrow->$method, 8 * 6, 8 * 4, 0, 0, 8, 8 );
    write_file( "$dir/game_data/png/map.png", $img->png );
    my $res = mapgen( $dir, '--cpc-colors', @PNG );
    isnt( $res->{'status'}, 0, "$what graphic in no tileset: non-zero exit" );
    like( $res->{'err'}, qr/^\*\* Error: The following main map cells .*\n  Cell \(4,6\) \(pixel x=48,y=32\) matches no BTILE\nWith --cpc-colors, the rotated and mirrored graphics must be in a tileset too\b/m,
        "$what graphic in no tileset: the message has its cell only" );
    ok( !-e "$dir/game_data/map", "$what graphic in no tileset: nothing is written" );

    my $run = run_tool( cwd => "$dir/game_data/png", timeout => 30, cmd => [ "$ROOT/tools/$script", $flag, 'tiles.png' ] );
    is( $run->{'status'}, 0, "$script: exit 0" ) or diag( $run->{'err'} );
    my ( $new ) = grep { !m{/(?:tiles|map)\.png$} } glob( "$dir/game_data/png/*.png" );
    $new =~ s{^\Q$dir\E/}{};
    $res = mapgen( $dir, '--cpc-colors', $new, @PNG );
    is( $res->{'status'}, 0, "$what graphic in a tileset of $script: exit 0" ) or diag( $res->{'all'} );
    my ( $got ) = redraw( $dir );
    is( different( $got, $img ), 0, "$what graphic in a tileset of $script: the BTILEs placed draw the map" );
}

# a graphic of only the hotzone colour and black, in its 8 positions: only the
# first one is in the tileset, and the others are not hotzones
{
    my $dir = new_dir();
    my $set = new_image( 8, 8 );
    my $green = $set->colorAllocate( 0, 255, 0 );
    $set->filledRectangle( 0, 0, 7, 3, $green );
    $set->filledRectangle( 0, 4, 3, 7, $green );
    $set->filledRectangle( 0, 4, 1, 7, $set->colorAllocate( 0, 0, 0 ) );	# no symmetry
    write_file( "$dir/game_data/png/grass.png", $set->png );
    write_file( "$dir/game_data/png/grass.tiledef", "grass 0 0 1 1 obstacle\n" );
    my $img = draw_map();
    my $piece = $set;
    for ( 0 .. 7 ) {
        $piece = $piece->copyFlipHorizontal if $_ == 4;
        $img->copy( $piece, 8 * ( $_ < 4 ? 1 + 2 * $_ : 11 + 2 * ( $_ - 4 ) ), 8 * ( $_ < 4 ? 6 : 1 ), 0, 0, 8, 8 );
        $piece = $piece->copyRotate90;
    }
    write_file( "$dir/game_data/png/map.png", $img->png );
    my $res = mapgen( $dir, '--cpc-colors', 'game_data/png/grass.png', @PNG );
    isnt( $res->{'status'}, 0, 'turned graphics in the hotzone colour: non-zero exit' );
    is( join( ' ', $res->{'err'} =~ /^  Cell \((\d+,\d+)\) \(pixel x=\d+,y=\d+\) matches no BTILE, only a rotated or mirrored one\. If it is a HOTZONE, use a --hotzone-color/mg ),
        '1,11 1,13 1,15 1,17 6,3 6,5 6,7', 'turned graphics in the hotzone colour: all of them in the message, and not the one of the tileset' );

    # the one of the tileset, and a hotzone that is not equal to it
    $img = draw_map();
    $img->copy( $set, 8, 8 * 6, 0, 0, 8, 8 );
    $img->filledRectangle( 8 * 5, 8 * 6, 8 * 5 + 7, 8 * 6 + 7, $img->colorAllocate( 0, 255, 0 ) );
    write_file( "$dir/game_data/png/map.png", $img->png );
    $res = mapgen( $dir, '--cpc-colors', 'game_data/png/grass.png', @PNG );
    is( $res->{'status'}, 0, 'a graphic and a hotzone in the hotzone colour: exit 0' ) or diag( $res->{'all'} );
    my $s = slurp( "$dir/game_data/map/AutoScreen_000_000.gdata" );
    like( $s, qr/^\tOBSTACLE\t.*BTILE=grass_r0_\S+.*ROW=7 COL=3\b/m, 'a graphic in the hotzone colour: the obstacle' );
    is( join( ', ', $s =~ /^\tHOTZONE\t\S+\t(X=.*)$/mg ), 'X=56 Y=56 PIX_WIDTH=8 PIX_HEIGHT=8', 'a graphic in the hotzone colour: the hotzone only' );
}

######## colours that are not exact

{
    my $dir = new_dir();
    my $img = draw_map();
    for my $y ( 32 .. 39 ) { for my $x ( 72 .. 79 ) { set( $img, $x, $y, '7F7F10' ) if rgb( $img, $x, $y ) eq '808000' } }	# one sand
    set( $img, $_, 0, 'FF7F00' ) for grep { rgb( $img, $_, 0 ) eq 'FF8000' } 0 .. 7;	# 7F is as good as 80
    write_file( "$dir/game_data/png/map.png", $img->png );
    my $res = mapgen( $dir, '--cpc-colors', @PNG );
    is( $res->{'status'}, 0, 'a colour that is not exact: exit 0' ) or diag( $res->{'all'} );
    is( $res->{'err'}, "** WARNING: game_data/png/map.png: color 7F7F10 is not a CPC color (each component 00, 80 or FF), taken as 808000\n",
        'a colour that is not exact: one warning' );
    my ( $got ) = redraw( $dir );
    is( different( $got, draw_map() ), 0, 'a colour that is not exact: the BTILE of the nearest colour' );
}

######## options

{
    my $dir = new_dir();
    my $img = draw_map();
    $img->filledRectangle( 72, 24, 87, 39, $img->colorAllocate( 0x80, 0, 0x80 ) );
    $img->copy( $tiles, 72, 32, 8, 0, 8, 8 );	# the sand that was there
    $img->filledRectangle( 72, 32, 79, 39, $img->colorAllocate( 0x80, 0, 0x80 ) );
    write_file( "$dir/game_data/png/map.png", $img->png );
    my $res = mapgen( $dir, '--cpc-colors', '--hotzone-color', '800080', @PNG );
    is( $res->{'status'}, 0, '--hotzone-color 800080: exit 0' ) or diag( $res->{'all'} );
    like( slurp( "$dir/game_data/map/AutoScreen_000_000.gdata" ), qr/^\tHOTZONE\t\S+\tX=88 Y=32 PIX_WIDTH=8 PIX_HEIGHT=16$/m, '--hotzone-color 800080: the hotzone is found' );

    for my $opt ( '--hotzone-color', '--auto-hotzone-bgcolor' ) {
        for ( 'C00000', 'red', '8000800' ) {
            $res = mapgen( $dir, '--cpc-colors', $opt, $_, @PNG );
            isnt( $res->{'status'}, 0, "--cpc-colors $opt $_: non-zero exit" );
            like( $res->{'err'}, qr/^\Q$opt\E must be one of the 27 CPC colors/, "--cpc-colors $opt $_: message" );
        }
        $res = mapgen( $dir, $opt, '800080', @PNG );
        like( $res->{'err'}, qr/^\Q$opt\E must be one of the 15 ZX colors/, "$opt 800080 without --cpc-colors: message" );
    }
    $res = mapgen( $dir, '--cpc-colors', '--coalesce-tiny-btiles', @PNG );
    isnt( $res->{'status'}, 0, '--coalesce-tiny-btiles: non-zero exit' );
    like( $res->{'err'}, qr/^--coalesce-tiny-btiles can not be used with --cpc-colors: /, '--coalesce-tiny-btiles: message' );
}
{
    # a piece of 3x2 cells of the wall, on a map with the other things; and the doors
    my $dir = new_dir();
    my $img = draw_map();
    $img->copy( $tiles, 8 * 12, 8 * 5, 8, 8, 24, 16 );
    write_file( "$dir/game_data/png/map.png", $img->png );
    my $res = mapgen( $dir, '--cpc-colors', '--auto-tileset-btiles', '--auto-hotzones', @PNG );
    is( $res->{'status'}, 0, '--auto-tileset-btiles: exit 0' ) or diag( $res->{'all'} );
    my ( $got, $types ) = redraw( $dir );
    is( $types, $TYPES =~ s/(?=OBSTACLE wall)/OBSTACLE r001c001w003h002, /r, '--auto-tileset-btiles: the piece is one BTILE' );
    is( different( $got, $img ), 0, '--auto-tileset-btiles: the BTILEs placed draw the map' );
    like( slurp( "$dir/game_data/map/AutoScreen_000_001.gdata" ), qr/^\tHOTZONE\t\S+\tX=16 Y=16 PIX_WIDTH=8 /m, '--auto-hotzones: a door over the sand' );
}

######## the tileset cache

{
    my $dir = new_dir();
    my $files = sub { return join( '', map { $_ => slurp( $_ ) } glob( "$dir/game_data/{map,btiles}/*.gdata" ) ) };
    my $clean = sub { unlink( glob( "$dir/game_data/{map,btiles}/*.gdata" ) ) };
    my @cache = ( '--use-tileset-cache', '--update-tileset-cache' );
    my %want;
    for my $mode ( '', '--cpc-colors' ) {
        mapgen( $dir, ( $mode || () ), @PNG );
        $want{ $mode } = $files->();
        $clean->();
    }
    mapgen( $dir, '--update-tileset-cache', @PNG );
    $clean->();
    my $res = mapgen( $dir, '--cpc-colors', @cache, @PNG );
    like( $res->{'err'}, qr/^\*\* Warning: mapgen-tileset-cache\.gz was made without --cpc-colors, it is not used$/m, 'cache made without the option: warning' );
    is( $files->(), $want{'--cpc-colors'}, 'cache made without the option: the output is right' );
    $clean->();
    $res = mapgen( $dir, '--cpc-colors', '--use-tileset-cache', @PNG );
    is( $res->{'err'}, '', 'cache made with the option: no warning' );
    unlike( $res->{'out'}, qr/Generating BTILE data/, 'cache made with the option: it is used' );
    is( $files->(), $want{'--cpc-colors'}, 'cache made with the option: the output is right' );
    $clean->();
    $res = mapgen( $dir, '--use-tileset-cache', @PNG );
    like( $res->{'err'}, qr/^\*\* Warning: mapgen-tileset-cache\.gz was made with --cpc-colors, it is not used$/m, 'cache made with the option, used without it: warning' );
    is( $files->(), $want{''}, 'cache made with the option, used without it: the output is right' );
}

######## datagen

# the pen of each pixel of a cell, from its bytes: 2 bits of mode 1, 4 of mode 0
sub pens {
    my ( $mode, @bytes ) = @_;
    return map { my $b = $_; $mode ? map { ( $b >> ( 7 - $_ ) & 1 ) | ( $b >> ( 3 - $_ ) & 1 ) << 1 } 0 .. 3 :
        map { ( $b >> ( 7 - $_ ) & 1 ) | ( $b >> ( 3 - $_ ) & 1 ) << 1 | ( $b >> ( 5 - $_ ) & 1 ) << 2 | ( $b >> ( 1 - $_ ) & 1 ) << 3 } 0, 1 } @bytes;
}
for my $mode ( 0, 1 ) {
    my $root = make_game();
    my $dir = "$root/build";
    # the colours of the small tiles: firmware colours 0, 15, 12, 21, 24, 2, 3, 26
    my @fw = $mode ? ( 0, 15, 12, 21 ) : ( 0, 15, 12, 21, 24, 2, 3, 26, 0, 0, 0, 0, 0, 0, 0, 0 );
    my $img = new_image( 16 * $C, 8 * $R );
    my @use = grep { $_->[0] =~ ( $mode ? qr/^(?:stone|sand|lava)$/ : qr/^(?!wall)/ ) } @PLACED;
    for ( @use ) {
        my ( $row, $col, $w, $h ) = @{ $AT{ $_->[0] } };
        $img->copy( $tiles, 8 * $_->[2], 8 * $_->[1], 8 * $col, 8 * $row, 8 * $w, 8 * $h );
    }
    write_file( "$dir/game_data/png/tiles.png", $tiles->png );
    write_file( "$dir/game_data/png/tiles.tiledef", $TILEDEF );
    write_file( "$dir/game_data/png/map.png", $img->png );
    write_file( "$dir/game_data/png/map.mapdef", join( '', map { "0 $_ dataset=0 hero.startup_xpos=40 hero.startup_ypos=40\n" } 0, 1 ) );
    my $res = mapgen( $dir, '--cpc-colors', @PNG );
    is( $res->{'status'}, 0, "CPC_MODE $mode: mapgen: exit 0" ) or do { diag( $res->{'all'} ); next };
    unlink( "$dir/game_data/map/Main.gdata" ) or die $!;
    edit_file( $root, 'game_config/Game.gdata', qr/^\tSCREEN.*?^\tGAME_AREA[^\n]*$/ms,
        "\tSCREEN\tINITIAL=AutoScreen_000_000\n\tDEFAULT_BG_ATTR\tINK_WHITE | PAPER_BLACK\n\tINVENTORY_AREA\tTOP=0 LEFT=0 BOTTOM=0 RIGHT=9\n\tGAME_AREA\tTOP=1 LEFT=2 BOTTOM=8 RIGHT=11" );
    edit_file( $root, 'game_config/Game.gdata', qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\tcpc464\n\tGFX_BACKEND\tJSP\n\tCPC_MODE\t$mode\n\tCPC_PALETTE\t" . join( ',', @fw ) );
    for my $f ( $mode ? () : ( glob( "$dir/game_data/{btiles,sprites,heroes}/*.gdata" ) ) ) {	# mode 0: the other things need CPC art too
        next if $f =~ /auto_/;
        my $s = slurp( $f );
        my $n = 0;
        $s =~ s{^(BEGIN_(?:BTILE|SPRITE)\b.*?)^(END_(?:BTILE|SPRITE))}{
            my ( $body, $end ) = ( $1, $2 );
            my %v = $body =~ /^\s*(ROWS|COLS|FRAMES)\s+(\d+)/mg;
            my ( $w, $h ) = ( 8 * $v{'COLS'}, 8 * $v{'ROWS'} * ( $v{'FRAMES'} // 1 ) );
            my $file = "game_data/png/other" . $n++ . ( $f =~ m{([^/]+)\.gdata$} )[0] . '.png';
            write_file( "$dir/$file", new_image( $w, $h )->png );
            "$body\tCPC_PNG_DATA\tFILE=$file XPOS=0 YPOS=0 WIDTH=$w HEIGHT=$h" . ( $end =~ /SPRITE/ ? ' MASKCOLOR=ff00ff' : '' ) . "\n$end";
        }gmse;
        write_file( $f, $s );
    }
    $res = run_datagen( $root );
    is( $res->{'status'}, 0, "CPC_MODE $mode: datagen: exit 0" ) or do { diag( $res->{'err'} ); next };
    my $c = join( '', map { slurp( $_ ) } split( /\n/, `find $res->{'gen'} -name '*.[ch]'` ) );
    my ( $arena ) = $c =~ /^uint8_t all_dataset_btile_data\[ \d+ \] = \{\n(.*?)^\};/ms;
    my @arena = map { hex } ( $arena // '' ) =~ /\b0x([0-9a-fA-F]+)\b/g;
    my $pointers = btile_pointers( $c );
    my %fw_of = map { $CPC[ $_ ] => $_ } 0 .. 26;
    for my $tile ( $mode ? ( [ 'cell_r000c000', 'stone' ], [ 'sand', 'sand' ], [ 'lava', 'lava' ] ) : ( [ 'sand', 'sand' ], [ 'arrow', 'arrow' ], [ 'flower', 'flower' ] ) ) {
        my ( $row, $col ) = @{ $AT{ $tile->[1] } };
        my @want = map { my $y = $_; map { $fw_of{ rgb( $tiles, 8 * $col + $_, 8 * $row + $y ) } } 0 .. 7 } 0 .. 7;
        my ( $at ) = ( $pointers->{ "tiles_r0_$tile->[0]" }[0][0] // '' ) =~ /\[ (\d+) \]/;
        # a cell is strips of a byte of width, 8 lines each, left to right
        my $strips = $mode ? 2 : 4;
        my @got = defined( $at ) ? map { my $line = $_; map { $fw[ $_ ] } pens( $mode, map { $arena[ $at + 8 * $_ + $line ] } 0 .. $strips - 1 ) } 0 .. 7 : ();
        is( "@got", "@want", "CPC_MODE $mode: datagen: the colours of the first cell of $tile->[1]" );
    }
}

done_testing();
