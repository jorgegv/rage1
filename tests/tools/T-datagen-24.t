#!/usr/bin/env perl
# T-datagen-24: CPC_MODE 1, 4-colour mode 1 on the CPC: the palette
# (CPC_PALETTE, or datagen's choice), the ZX colour map (CPC_COLOR_MAP), the
# pens of BTile cells and sprites, 16-byte glyphs of a custom charset, and CPC
# art in PNG (CPC_PNG_DATA) (doc/design/DATAGEN.md; #352, #353, #354)
#
# The base fixture says ZX_TARGET 48: DEFAULT_BG_ATTR white on black, BTile
# Block yellow on black, sprite Hero (no enemy uses it).  The CPC cases
# replace ZX_TARGET with PLATFORM cpc464 and add CPC_MODE 1:
#   -auto        palette: pen 0 black (paper), 1 white (ink), 2 yellow
#                (Block), 3 = pen 0; Block's set pixels in pen 2, clear in 0;
#                Hero's set pixels in pen 1 (DEFAULT_BG_ATTR's ink); text pens
#                1 on 0
#   -enemy       a sprite takes the colour most of its enemies have
#   -hero-color  the hero's COLOR and its bullets' (#510) count as one more
#                enemy each of their sprite; on CPC they add no feature and
#                no #define (the engine does not set them)
#   -placed      a BTile's colours count once per placement on the screens
#                (#474): DECORATIONs, the BACKGROUND positions times their
#                chance, ITEMs and CRUMBs
#   -palette     CPC_PALETTE gives the palette; a colour not in it takes the
#                nearest pen (the lower one on a tie)
#   -same-pen    a cell whose ink and paper fall on the same pen draws its ink
#                in the nearest pen of another colour
#   -map         CPC_COLOR_MAP changes the CPC colour of a ZX colour, and so
#                the palette datagen chooses
#   -bad         CPC_PALETTE that is not 4 colours 0..26, a CPC_COLOR_MAP with
#                a name that is not a ZX colour or a value that is not 0..26,
#                the old BEGIN_CPC_COLOR_MAP block: fail with file and line
#   -charset     CUSTOM_CHARSET glyphs are 16 bytes, in the text pens
#   -png-btile   CPC_PNG_DATA in a PATCH_BTILE: the pens of the art's colours,
#                which also count for the palette
#   -png-sprite  CPC_PNG_DATA in a PATCH_SPRITE: MASKCOLOR transparent
#   -png-bad     art of the wrong size, a missing MASKCOLOR or argument: fail
#   -png-palette art in a colour that is not in the palette (CPC_PALETTE, or
#                datagen's when the colour did not fit): fail, naming the
#                BTile or sprite, the file, the colour and the palette
#   -png-level   a colour off the CPC levels: a warning, then the nearest
#   -png-transparent transparent pixels (#548) are read as black, whatever
#                colour they have under the transparency (the MASKCOLOR too):
#                RGBA, palette, and RGB with a transparent colour
#   -one-colour  a palette of one colour only: a warning
#   -imask       CPC_MODE 1_IMASK (#399): the palette and BTiles of 1, the
#                feature CPC_MODE_1_IMASK, and graph-only sprites: 8 blank
#                pre-rows, each byte column's 8 lines and 8 blank lines
#   -ignored     ZX ignores CPC_PALETTE, CPC_COLOR_MAP and CPC_PNG_DATA, CPC_MODE
#                1_MONO and 2 (#430) CPC_COLOR_MAP and CPC_PNG_DATA: the same
#                output as without them
#   -mono-palette CPC_PALETTE in CPC_MODE 2 (#441), whose 2 colours
#                are DEFAULT_BG_ATTR's: fails, naming the file and line, also
#                with CPC_MODE after it
#   -mono-pens   CPC_PALETTE in CPC_MODE 1_MONO (#514): the 4 inks and the pen
#                (1 to 3) of each ZX colour, and the hero's and bullets'
#                COLOR, in features.h and game_data.h; the graphics are those
#                without it; other than 4 colours fails
#   -imask-pen0  CPC_MODE 1_IMASK (#441): a CPC art sprite's opaque pixels
#                in pen 0 (black in the art) warn, naming the sprite, the
#                frame, how many and the first; none in CPC_MODE 1, nor for
#                ZX art (#448), also with a MASK outline (opaque pixels
#                PIXELS leaves clear, pen 0)
#   -png-only    a BTile and a sprite with CPC_PNG_DATA and no ZX art (#440):
#                in CPC_MODE 1, 1_IMASK, 0 and 0_IMASK the BTile and sprite
#                bytes and features.h of the game with the ZX art too, the
#                BTile's attributes 0; ZX, 1_MONO and 2 draw the ZX art: fail,
#                naming the BTile, the sprite and what they lack

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file write_file gen_diff slurp );
use GD;
use Test::More;

my $GC = 'game_config/Game.gdata';

# the base game, for CPC 464 if $cpc, with @lines added to its GAME_CONFIG
sub game {
    my ( $cpc, @lines ) = @_;
    my $t = make_game();
    edit_file( $t, $GC, qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\tcpc464\n\tGFX_BACKEND\tJSP" ) if $cpc;
    add_lines( $t, $GC, 'END_GAME_CONFIG', @lines ) if @lines;
    return $t;
}
sub run_ok {
    my ( $name, $t ) = @_;
    my $r = run_datagen( $t );
    is( $r->{status}, 0, "$name: datagen exits 0" ) or diag( $r->{err} );
    return $r;
}
sub run_bad {
    my ( $name, $t, $re ) = @_;
    my $r = run_datagen( $t );
    isnt( $r->{status}, 0, "$name: datagen fails" );
    like( $r->{err}, $re, "$name: message" );
}

# ( palette firmware colours, text ink pen, text paper pen ) from features.h
sub palette {
    my $r = shift;
    my $f = slurp( "$r->{gen}/features.h" );
    my ( $fw )  = $f =~ /^\/\/ CPC_MODE 1 palette: firmware colours ([\d,]+)$/m;
    my ( $ink ) = $f =~ /^#define CPC_TEXT_INK_PEN\s+(\d+)$/m;
    my ( $pap ) = $f =~ /^#define CPC_TEXT_PAPER_PEN\s+(\d+)$/m;
    return ( $fw, $ink, $pap );
}
sub inks {
    my $r = shift;
    my ( $i ) = slurp( "$r->{gen}/features.h" ) =~ /^#define CPC_PALETTE_INKS\s+(\S+)$/m;
    return $i;
}
# the bytes of a C array in game_data.c
sub array {
    my ( $r, $re ) = @_;
    my ( $body ) = slurp( "$r->{gen}/game_data.c" ) =~ /$re[^{]*\{([^}]*)\}/;
    defined( $body ) or return undef;
    return [ map { hex } $body =~ /0x([0-9a-f]{2})/gi ];
}
sub btile_bytes  { return array( shift, qr/all_dataset_btile_data\[/ ); }
sub sprite_bytes { return array( shift, qr/sprite_Hero_data\[\]/ ); }

# An independent mode 1 encoder: a byte holds 4 pixels, the leftmost pixel's
# pen bit 0 in bit 7 and bit 1 in bit 3.  $g->[y][x] is a pen, or undef for
# a transparent pixel (the mask bits of both its planes set)
sub m1_byte {
    my ( $g, $y, $x0 ) = @_;
    my ( $gr, $m ) = ( 0, 0 );
    foreach my $i ( 0 .. 3 ) {
        my $p = $g->[ $y ][ $x0 + $i ];
        if ( defined( $p ) ) { $gr |= ( ( $p & 1 ) << ( 7 - $i ) ) | ( ( ( $p >> 1 ) & 1 ) << ( 3 - $i ) ); }
        else                 { $m  |= ( 1 << ( 7 - $i ) ) | ( 1 << ( 3 - $i ) ); }
    }
    return ( $gr, $m );
}
# an 8x8 tile: 16 bytes, left byte column then right
sub m1_tile {
    my $g = shift;
    return [ map { my $x0 = $_; map { ( m1_byte( $g, $_, $x0 ) )[0] } 0 .. 7 } ( 0, 4 ) ];
}
# a 1x1 masked sprite frame as JSP takes it: 8 blank (mask, graph) pre-rows,
# then each byte column's 8 lines and 8 blank lines
sub m1_sprite {
    my $g = shift;
    my @b = ( 0xff, 0 ) x 8;
    foreach my $x0 ( 0, 4 ) {
        push @b, map { my ( $gr, $m ) = m1_byte( $g, $_, $x0 ); ( $m, $gr ) } 0 .. 7;
        push @b, ( 0xff, 0 ) x 8;
    }
    return \@b;
}
# the same frame in CPC_MODE 1_IMASK: graph bytes only, the blanks 0
sub m1_imask_sprite {
    my $g = shift;
    my @b = ( 0 ) x 8;
    foreach my $x0 ( 0, 4 ) {
        push @b, map { ( m1_byte( $g, $_, $x0 ) )[0] } 0 .. 7;
        push @b, ( 0 ) x 8;
    }
    return \@b;
}
# a pen grid from ASCII rows: '#' = $on, '.' = $off, ' ' = transparent
sub grid {
    my ( $on, $off, @rows ) = @_;
    return [ map { [ map { $_ eq '#' ? $on : ( $_ eq '.' ? $off : undef ) } split( //, $_ ) ] } @rows ];
}

my @block = ( '########', '#......#', '#.####.#', '#.#..#.#', '#.#..#.#', '#.####.#', '#......#', '########' );
my @hero  = ( '   ##   ', '  ####  ', ' ###### ', '########', '########', ' ###### ', '  ####  ', '   ##   ' );

{
    my $name = 'T-datagen-24-auto';
    my $r = run_ok( $name, game( 1, 'CPC_MODE 1' ) );
    is_deeply( [ palette( $r ) ], [ '0,13,12,0', 1, 0 ], "$name: palette black, white, yellow, black; text pen 1 on 0" );
    is( inks( $r ), '0x14,0x00,0x1e,0x14', "$name: gate array inks of the palette" );
    is_deeply( btile_bytes( $r ), m1_tile( grid( 2, 0, @block ) ), "$name: Block in pen 2 on pen 0" );
    is_deeply( sprite_bytes( $r ), m1_sprite( grid( 1, 0, @hero ) ), "$name: Hero in pen 1" );
}

{
    my $name = 'T-datagen-24-imask';
    my $r = run_ok( $name, game( 1, 'CPC_MODE 1_IMASK' ) );
    like( slurp( "$r->{gen}/features.h" ), qr/^#define BUILD_FEATURE_CPC_MODE_1_IMASK$/m, "$name: features.h defines CPC_MODE_1_IMASK" );
    is_deeply( [ palette( $r ) ], [ '0,13,12,0', 1, 0 ], "$name: the palette of CPC_MODE 1" );
    is_deeply( btile_bytes( $r ), m1_tile( grid( 2, 0, @block ) ), "$name: Block as in CPC_MODE 1" );
    is_deeply( sprite_bytes( $r ), m1_imask_sprite( grid( 1, 0, @hero ) ), "$name: Hero in pen 1, graph bytes only" );
}

{
    my $name = 'T-datagen-24-enemy';
    my $t = game( 1, 'CPC_MODE 1' );
    add_lines( $t, 'map/Main.gdata', 'END_SCREEN',
        map { "ENEMY NAME=E$_->[0] SPRITE=Hero MOVEMENT=LINEAR XMIN=8 YMIN=8 XMAX=100 YMAX=100 INITX=50 INITY=50 DX=1 DY=0 SPEED_DELAY=1 ANIMATION_DELAY=1 COLOR=$_->[1] BOUNCE=1" }
        ( [ 1, 'INK_GREEN' ], [ 2, 'INK_RED' ], [ 3, 'INK_RED' ] ) );
    my $r = run_ok( $name, $t );
    is_deeply( [ palette( $r ) ], [ '0,13,3,12', 1, 0 ], "$name: Hero red (2 enemies of 3), then yellow (Block): 1 cell each, the lower number first" );
    is_deeply( sprite_bytes( $r ), m1_sprite( grid( 2, 0, @hero ) ), "$name: Hero in pen 2, red" );
}

{
    my $name = 'T-datagen-24-hero-color';
    my $bullet = 'BULLET SPRITE=Hero DX=1 DY=1 DELAY=0 MAX_BULLETS=1 RELOAD_DELAY=1';
    foreach my $c ( [ 'hero', 'COLOR INK_RED', $bullet ], [ 'bullet', "$bullet COLOR=INK_RED" ] ) {
        my ( $what, @lines ) = @$c;
        my $t = game( 1, 'CPC_MODE 1' );
        add_lines( $t, 'heroes/Hero.gdata', 'END_HERO', @lines );
        my $r = run_ok( "$name ($what)", $t );
        is_deeply( [ palette( $r ) ], [ '0,13,3,12', 1, 0 ], "$name ($what): Hero red, then yellow (Block)" );
        is_deeply( sprite_bytes( $r ), m1_sprite( grid( 2, 0, @hero ) ), "$name ($what): Hero in pen 2, red" );
        unlike( slurp( "$r->{gen}/features.h" ), qr/HERO_(SPRITE|BULLET)_COLOR/, "$name ($what): no colour feature" );
        unlike( slurp( "$r->{gen}/game_data.h" ), qr/_SPRITE_COLOR/, "$name ($what): no colour #define" );
    }
    # an enemy of another colour and the hero's COLOR: one each, the
    # enemy's first
    my $t = game( 1, 'CPC_MODE 1' );
    add_lines( $t, 'heroes/Hero.gdata', 'END_HERO', 'COLOR INK_RED' );
    add_lines( $t, 'map/Main.gdata', 'END_SCREEN',
        'ENEMY NAME=E1 SPRITE=Hero MOVEMENT=LINEAR XMIN=8 YMIN=8 XMAX=100 YMAX=100 INITX=50 INITY=50 DX=1 DY=0 SPEED_DELAY=1 ANIMATION_DELAY=1 COLOR=INK_GREEN BOUNCE=1' );
    my $r = run_ok( "$name (tie)", $t );
    is_deeply( sprite_bytes( $r ), m1_sprite( grid( 2, 0, @hero ) ), "$name (tie): Hero in pen 2, the enemy's green" );
    is_deeply( [ palette( $r ) ], [ '0,13,9,12', 1, 0 ], "$name (tie): green, then yellow" );
}

# the base game in CPC_MODE 1 with BTiles Red and Green (1x1, INK_RED and
# INK_GREEN on black) and Block placed 3 times; @lines added to its screen
sub placed_game {
    my @lines = @_;
    my $t = game( 1, 'CPC_MODE 1' );
    write_file( $t, "btiles/$_->[0].gdata", join( '', "BEGIN_BTILE\n\tNAME\t$_->[0]\n\tROWS\t1\n\tCOLS\t1\n",
        map( { "\tPIXELS\t$_\n" } ( '################' ) x 8 ), "\tATTR\t$_->[1] | PAPER_BLACK\nEND_BTILE\n" ) )
        foreach ( [ 'Red', 'INK_RED' ], [ 'Green', 'INK_GREEN' ] );
    add_lines( $t, 'map/Main.gdata', 'END_SCREEN', 'DECORATION NAME=Deco2 BTILE=Block ROW=4 COL=6',
        'DECORATION NAME=Deco3 BTILE=Block ROW=4 COL=8', @lines );
    return $t;
}
{
    # the colours of a BTile count once per placement on the screens (#474):
    # yellow (Block, 3 placements) wins over red and green (1 each), which
    # it lost to on the lower firmware number when each BTile counted once
    my $name = 'T-datagen-24-placed';
    my $r = run_ok( $name, placed_game( 'DECORATION NAME=R1 BTILE=Red ROW=6 COL=4', 'DECORATION NAME=G1 BTILE=Green ROW=6 COL=6' ) );
    is_deeply( [ palette( $r ) ], [ '0,13,12,3', 1, 0 ], "$name: yellow (3 placements), then red (1, the lower number)" );

    # a BACKGROUND counts its positions times the chance of each: Green in
    # 4x2 positions, 8 when every one is drawn, 2 with PROBABILITY=63
    $r = run_ok( "$name (background)", placed_game( 'BACKGROUND BTILE=Green ROW=10 COL=4 WIDTH=4 HEIGHT=2' ) );
    is_deeply( [ palette( $r ) ], [ '0,13,9,12', 1, 0 ], "$name (background): green (8 positions), then yellow (3)" );
    $r = run_ok( "$name (background 63)", placed_game( 'BACKGROUND BTILE=Green ROW=10 COL=4 WIDTH=4 HEIGHT=2 PROBABILITY=63' ) );
    is_deeply( [ palette( $r ) ], [ '0,13,12,9', 1, 0 ], "$name (background 63): yellow (3), then green (8 x 64/256)" );

    # ITEMs and CRUMBs are placements too: Green 2 items and 2 crumbs
    my $t = placed_game( 'ITEM NAME=I1 BTILE=Green ROW=8 COL=4', 'ITEM NAME=I2 BTILE=Green ROW=8 COL=6',
        'CRUMB NAME=C1 TYPE=Pill ROW=8 COL=8', 'CRUMB NAME=C2 TYPE=Pill ROW=8 COL=10' );
    add_lines( $t, $GC, 'END_GAME_CONFIG', 'INVENTORY_AREA TOP=23 LEFT=21 BOTTOM=23 RIGHT=30', 'CRUMB_TYPE NAME=Pill BTILE=Green' );
    $r = run_ok( "$name (items, crumbs)", $t );
    is_deeply( [ palette( $r ) ], [ '0,13,9,12', 1, 0 ], "$name (items, crumbs): green (4), then yellow (3)" );
}

{
    my $name = 'T-datagen-24-palette';
    my $r = run_ok( $name, game( 1, 'CPC_MODE 1', 'CPC_PALETTE 1, 24,20,6' ) );
    # white and black text both nearest blue (pen 0): white takes the
    # nearest pen of another colour, the lowest of 3 as near
    is_deeply( [ palette( $r ) ], [ '1,24,20,6', 1, 0 ], "$name: CPC_PALETTE; text pen 1 on pen 0" );
    is( inks( $r ), '0x04,0x0a,0x13,0x0c', "$name: gate array inks" );
    # yellow (12): bright yellow (24) and bright red (6) are as near, pen 1 wins
    is_deeply( btile_bytes( $r ), m1_tile( grid( 1, 0, @block ) ), "$name: Block in pen 1 on pen 0" );
}

{
    my $name = 'T-datagen-24-same-pen';
    # Block's yellow is nearest black, its paper: it takes blue, the
    # nearest pen of another colour; white text is nearest blue already
    my $r = run_ok( $name, game( 1, 'CPC_MODE 1', 'CPC_PALETTE 0,0,1,0' ) );
    is_deeply( [ palette( $r ) ], [ '0,0,1,0', 2, 0 ], "$name: text pen 2 on 0" );
    is_deeply( btile_bytes( $r ), m1_tile( grid( 2, 0, @block ) ), "$name: Block in pen 2 on pen 0" );
}

{
    my $name = 'T-datagen-24-map';
    my $r = run_ok( $name, game( 1, 'CPC_MODE 1', 'CPC_COLOR_MAP YELLOW=15 WHITE=26' ) );
    is_deeply( [ palette( $r ) ], [ '0,26,15,0', 1, 0 ], "$name: white is 26, yellow is 15" );
    # several lines add up, in any case, and the last value of a colour counts
    $r = run_ok( "$name (lines)", game( 1, 'CPC_MODE 1', 'CPC_COLOR_MAP yellow=3 WHITE=26', 'CPC_COLOR_MAP YELLOW=15' ) );
    is_deeply( [ palette( $r ) ], [ '0,26,15,0', 1, 0 ], "$name: the same in two lines" );
}

{
    my $name = 'T-datagen-24-bad';
    my $msg = qr{CPC_PALETTE: build/game_data/game_config/Game\.gdata, line \d+: CPC_PALETTE must be 4 CPC firmware colours 0\.\.26};
    run_bad( "$name (3 colours)", game( 1, 'CPC_PALETTE 0,1,2' ), $msg );
    run_bad( "$name (colour 27)", game( 1, 'CPC_PALETTE 0,1,2,27' ), $msg );
    my $map = qr{CPC_COLOR_MAP: build/game_data/game_config/Game\.gdata, line \d+};
    run_bad( "$name (map key)", game( 1, 'CPC_COLOR_MAP RED=6 PURPLE=7' ), qr{$map: unknown argument PURPLE} );
    run_bad( "$name (map RED=$_)", game( 1, "CPC_COLOR_MAP RED=$_" ), qr{$map: RED must be a number from 0 to 26, not '$_'$}m ) foreach '27', 'x';
    run_bad( "$name (map $_)", game( 1, "CPC_COLOR_MAP $_" ), qr{$map: '$_' is not ARGUMENT=value} ) foreach 'RED=', 'RED';
    run_bad( "$name (map block)", game( 1, 'BEGIN_CPC_COLOR_MAP', 'RED FW=6', 'END_CPC_COLOR_MAP' ),
        qr{Syntax error: build/game_data/game_config/Game\.gdata, line \d+: 'BEGIN_CPC_COLOR_MAP' not recognized} );
}

# a charset file for chars 32..65, 'A' (65) a frame
sub charset_game {
    my @lines = @_;
    my $t = game( 1, @lines, 'CUSTOM_CHARSET FILE=game_data/chars.bin RANGE=65-65' );
    write_file( $t, 'chars.bin', pack( 'C*', ( 0 ) x ( 33 * 8 ), 0xff, 0x81, 0xbd, 0xa5, 0xa5, 0xbd, 0x81, 0xff ) );
    return $t;
}
{
    my $name = 'T-datagen-24-charset';
    my $r = run_ok( $name, charset_game( 'CPC_MODE 1', 'CPC_PALETTE 0,1,2,3' ) );
    like( slurp( "$r->{gen}/game_data.c" ), qr{custom_charset\[ \( CUSTOM_CHARSET_MAX_CHAR - CUSTOM_CHARSET_MIN_CHAR \+ 1 \) \* 16 \]},
        "$name: 16 bytes per glyph" );
    my ( undef, $ink, $pap ) = palette( $r );
    is_deeply( array( $r, qr/custom_charset\[/ ), m1_tile( grid( $ink, $pap, @block ) ), "$name: 'A' in the text pens ($ink on $pap)" );
    my $mono = run_ok( "$name (1_MONO)", charset_game( 'CPC_MODE 1_MONO' ) );
    like( slurp( "$mono->{gen}/game_data.c" ), qr{CUSTOM_CHARSET_MIN_CHAR \+ 1 \) \* 8 \]}, "$name: 1_MONO: 8 bytes per glyph" );
}

# a PNG of an ASCII picture, one char per pixel, colours from %rgb
my %rgb = ( 'K' => [ 0, 0, 0 ], 'W' => [ 128, 128, 128 ], 'R' => [ 255, 0, 0 ], 'C' => [ 0, 255, 255 ],
            'Y' => [ 255, 255, 0 ], 'M' => [ 255, 0, 255 ], 'O' => [ 255, 128, 0 ], 'G' => [ 64, 64, 64 ] );
sub png {
    my ( $t, $file, @rows ) = @_;
    my $img = GD::Image->new( length( $rows[0] ), scalar( @rows ), 1 );
    foreach my $y ( 0 .. $#rows ) {
        my @c = split( //, $rows[ $y ] );
        $img->setPixel( $_, $y, $img->colorAllocate( @{ $rgb{ $c[ $_ ] } } ) ) foreach 0 .. $#c;
    }
    write_file( $t, $file, $img->png );
}
# 16x8: an 8x8 picture in K, W, R, C left, one in K, W, R and the mask
# colour M right (CPC colours 0, 13, 6, 20; M is 8)
my @art = ( 'KWWWWWWKMMMRRMMM', 'WRRRRRRWMMRRRRMM', 'WRCCCCRWMRRWWRRM', 'WRCKKCRWRRWKKWRR',
            'WRCKKCRWRRWKKWRR', 'WRCCCCRWMRRWWRRM', 'WRRRRRRWMMRRRRMM', 'KWWWWWWKMMMRRMMM' );
sub art_pens {
    my ( $x0, %pen ) = @_;
    return [ map { [ map { $pen{ $_ } } ( split( //, $_ ) )[ $x0 .. $x0 + 7 ] ] } @art ];
}
# a CPC game with the art in game_data/png/art.png (@art, or $opt{art}) and
# the GAME_CONFIG lines in $opt{lines}, patching Block and Hero with it
sub png_game {
    my ( $cpc_mode, $btile_args, $sprite_args, %opt ) = @_;
    my $t = game( 1, $cpc_mode ? ( "CPC_MODE $cpc_mode" ) : (), @{ $opt{'lines'} || [] } );
    png( $t, 'png/art.png', @{ $opt{'art'} || \@art } );
    write_file( $t, 'patches/btiles/art.gdata', "PATCH_BTILE NAME=Block\n\tCPC_PNG_DATA\t$btile_args\nEND_BTILE\n" ) if defined $btile_args;
    write_file( $t, 'patches/sprites/art.gdata', "PATCH_SPRITE NAME=Hero\n\tCPC_PNG_DATA\t$sprite_args\nEND_SPRITE\n" ) if defined $sprite_args;
    return $t;
}
my $BT = 'FILE=game_data/png/art.png XPOS=0 YPOS=0 WIDTH=8 HEIGHT=8';
my $SP = 'FILE=game_data/png/art.png XPOS=8 YPOS=0 WIDTH=8 HEIGHT=8 MASKCOLOR=FF00FF';

{
    my $name = 'T-datagen-24-png-btile';
    my $r = run_ok( $name, png_game( 1, $BT ) );
    # the art's colours count for the palette: black, white (DEFAULT_BG_ATTR),
    # then bright red and bright cyan (1 cell each: the lower numbers first)
    is_deeply( [ palette( $r ) ], [ '0,13,6,20', 1, 0 ], "$name: palette black, white, bright red, bright cyan" );
    is_deeply( btile_bytes( $r ), m1_tile( art_pens( 0, K => 0, W => 1, R => 2, C => 3 ) ), "$name: Block in the art's 4 pens" );
}

{
    my $name = 'T-datagen-24-png-sprite';
    my $r = run_ok( $name, png_game( 1, undef, $SP ) );
    is_deeply( [ palette( $r ) ], [ '0,13,6,12', 1, 0 ], "$name: palette black, white, bright red, yellow (Block)" );
    is_deeply( sprite_bytes( $r ), m1_sprite( art_pens( 8, K => 0, W => 1, R => 2, M => undef ) ), "$name: Hero in the art's pens, magenta transparent" );
}

{
    my $name = 'T-datagen-24-png-bad';
    run_bad( "$name (size)", png_game( 1, 'FILE=game_data/png/art.png XPOS=0 YPOS=0 WIDTH=16 HEIGHT=8' ),
        qr{BTile 'Block': CPC_PNG_DATA gives 16x8 pixels, it needs 8x8} );
    run_bad( "$name (MASKCOLOR)", png_game( 1, undef, $BT ),
        qr{CPC_PNG_DATA: build/game_data/patches/sprites/art\.gdata, line \d+: missing MASKCOLOR argument} );
    run_bad( "$name (argument)", png_game( 1, "$BT FGCOLOR=000000" ),
        qr{CPC_PNG_DATA: build/game_data/patches/btiles/art\.gdata, line \d+: unknown argument FGCOLOR} );
    run_bad( "$name (region)", png_game( 1, 'FILE=game_data/png/art.png XPOS=12 YPOS=0 WIDTH=8 HEIGHT=8' ),
        qr{CPC_PNG_DATA: build/game_data/patches/btiles/art\.gdata, line \d+: PNG file .* does not fit} );
}

{
    my $name = 'T-datagen-24-png-palette';
    # a fifth colour, bright yellow: datagen's palette keeps bright red and
    # bright cyan, the lower numbers of the 3 extra colours
    my @art5 = @art;
    $art5[3] =~ s/^WRCKKCRW/WRCYYCRW/;
    run_bad( "$name (datagen's palette)", png_game( 1, $BT, undef, art => \@art5 ),
        qr{BTile 'Block': CPC_PNG_DATA game_data/png/art\.png: colour ffff00 \(firmware colour 24\) is not in the palette \(firmware colours 0,13,6,20\), chosen by datagen: give a CPC_PALETTE with it} );
    my @art_o = @art;
    $art_o[3] =~ s/RRWKKWRR$/RROKKWRR/;
    run_bad( "$name (CPC_PALETTE)", png_game( 1, undef, $SP, art => \@art_o, lines => [ 'CPC_PALETTE 0,13,6,20' ] ),
        qr{Sprite 'Hero': CPC_PNG_DATA game_data/png/art\.png: colour ff8000 \(firmware colour 15\) is not in the palette \(firmware colours 0,13,6,20\)\n} );
}

{
    my $name = 'T-datagen-24-png-level';
    my @art_g = @art;
    $art_g[0] =~ s/^KWW/KGW/;
    my $r = run_ok( $name, png_game( 1, $BT, undef, art => \@art_g ) );
    like( $r->{err}, qr{CPC_PNG_DATA: build/game_data/patches/btiles/art\.gdata, line \d+: game_data/png/art\.png: colour 404040 is not a CPC colour \(each component 00, 80 or FF\), taken as firmware colour 13},
        "$name: warning names the file and the colour" );
    unlike( $r->{err}, qr{colour (?!404040)\w+ is not a CPC colour}, "$name: no warning for the CPC colours" );
    # @art, where the grey pixel is white: the same bytes
    is_deeply( btile_bytes( $r ), m1_tile( art_pens( 0, K => 0, W => 1, R => 2, C => 3 ) ), "$name: grey in white's pen" );
}

{
    my $name = 'T-datagen-24-png-transparent';
    # @art with its black pixels transparent, magenta (the MASKCOLOR) under the
    # transparency; orange in the RGB image, where every pixel of the colour is
    foreach my $kind ( 'RGBA', 'palette', 'RGB with a transparent colour' ) {
        my $img = GD::Image->new( 16, 8, $kind ne 'palette' );
        $img->alphaBlending( 0 );
        my %index = map { $_ => $img->colorAllocate( @{ $rgb{ $_ } } ) } qw( W R C M );
        if ( $kind eq 'RGBA' ) {
            $index{'K'} = $img->colorAllocateAlpha( @{ $rgb{'M'} }, 127 );
            $img->saveAlpha( 1 );
        } else {
            $index{'K'} = $img->colorAllocate( @{ $rgb{ $kind eq 'palette' ? 'M' : 'O' } } );
            $img->transparent( $index{'K'} );
        }
        foreach my $y ( 0 .. $#art ) { $img->setPixel( $_, $y, $index{ substr( $art[ $y ], $_, 1 ) } ) foreach 0 .. 15 }
        my $t = png_game( 1, $BT, $SP, lines => [ 'CPC_PALETTE 0,13,6,20' ] );
        write_file( $t, 'png/art.png', $img->png );
        my $r = run_ok( "$name: $kind", $t );
        is_deeply( btile_bytes( $r ), m1_tile( art_pens( 0, K => 0, W => 1, R => 2, C => 3 ) ), "$name: $kind: Block, black" );
        is_deeply( sprite_bytes( $r ), m1_sprite( art_pens( 8, K => 0, W => 1, R => 2, M => undef ) ), "$name: $kind: Hero, black, not the mask" );
    }
}

{
    my $name = 'T-datagen-24-one-colour';
    my $r = run_ok( $name, game( 1, 'CPC_MODE 1', 'CPC_PALETTE 0,0,0,0' ) );
    like( $r->{err}, qr{CPC_MODE 1: every pen of the palette is firmware colour 0, nothing drawn will show}, "$name: warning" );
    my $ok = run_ok( "$name (two colours)", game( 1, 'CPC_MODE 1', 'CPC_PALETTE 0,0,0,13' ) );
    unlike( $ok->{err}, qr{every pen of the palette}, "$name: no warning with two colours" );
}

{
    my $name = 'T-datagen-24-ignored';
    my @map = ( 'CPC_COLOR_MAP YELLOW=15' );
    foreach my $c ( [ 'ZX', 0, undef ], [ 'CPC 1_MONO', 1, '1_MONO' ], [ 'CPC 2', 1, '2' ] ) {
        my ( $what, $cpc, $mode ) = @$c;
        my @mode = defined( $mode ) ? ( "CPC_MODE $mode" ) : ();
        my $plain = run_ok( "$name: $what", game( $cpc, @mode ) );
        # CPC_PALETTE fails in 2 (#441: -mono-palette)
        my $t = game( $cpc, @mode, ( $cpc ? () : ( 'CPC_PALETTE 1,2,3,4' ) ), @map );
        png( $t, 'png/art.png', @art );
        write_file( $t, 'patches/btiles/art.gdata', "PATCH_BTILE NAME=Block\n\tCPC_PNG_DATA\t$BT\nEND_BTILE\n" );
        write_file( $t, 'patches/sprites/art.gdata', "PATCH_SPRITE NAME=Hero\n\tCPC_PNG_DATA\t$SP\nEND_SPRITE\n" );
        my $r = run_ok( "$name: $what with CPC colours and art", $t );
        my $diff = gen_diff( $plain->{gen}, $r->{gen} );
        ok( !defined( $diff ), "$name: $what: the same output" ) or diag( $diff );
    }
}

{
    my $name = 'T-datagen-24-imask-pen0';
    my $r = run_ok( $name, png_game( '1_IMASK', undef, $SP ) );
    like( $r->{err}, qr{^Sprite 'Hero': frame 0: 4 opaque pixels in pen 0, which CPC_MODE 1_IMASK draws transparent \(the first at row 3, column 3\)$}m,
        "$name: warning" );
    my $m1 = run_ok( "$name (CPC_MODE 1)", png_game( 1, undef, $SP ) );
    unlike( $m1->{err}, qr{opaque pixel}, "$name: no warning in CPC_MODE 1" );
    # Hero's ZX art with a MASK outline: row 0, columns 2 and 5 opaque, and
    # clear in PIXELS, so pen 0 (#448)
    my $t = game( 1, 'CPC_MODE 1_IMASK' );
    edit_file( $t, 'sprites/Hero.gdata', qr/^\tMASK\t######\.\.\.\.######$/m, "\tMASK\t####........####" );
    my $zx = run_ok( "$name (ZX art)", $t );
    unlike( $zx->{err}, qr{opaque pixel}, "$name: no warning for Hero's ZX art with a MASK outline in pen 0" );
}

{
    my $name = 'T-datagen-24-mono-palette';
    foreach my $mode ( qw( 2 ) ) {
        my $msg = qr{^CPC_PALETTE: build/game_data/game_config/Game\.gdata, line \d+: CPC_MODE $mode takes its 2 colours from DEFAULT_BG_ATTR \(pen 0 its paper, pen 1 its ink\), not from CPC_PALETTE: remove it$}m;
        run_bad( "$name ($mode)", game( 1, "CPC_MODE $mode", 'CPC_PALETTE 0,13,0,13' ), $msg );
        run_bad( "$name ($mode after it)", game( 1, 'CPC_PALETTE 1,2,3,4', "CPC_MODE $mode" ), $msg );
    }
}

{
    my $name = 'T-datagen-24-mono-pens';
    my @hero_lines = ( 'COLOR INK_WHITE', 'BULLET SPRITE=Hero DX=1 DY=1 DELAY=0 MAX_BULLETS=1 RELOAD_DELAY=1 COLOR=INK_RED' );
    my ( $r, $plain ) = map {
        my $t = game( 1, 'CPC_MODE 1_MONO', @$_ );
        add_lines( $t, 'heroes/Hero.gdata', 'END_HERO', @hero_lines );
        run_ok( $name, $t );
    } ( [ 'CPC_PALETTE 0,20,26,6' ], [] );
    my $f = slurp( "$r->{gen}/features.h" );
    like( $f, qr/^#define BUILD_FEATURE_CPC_MONO_SPRITE_PENS$/m, "$name: feature" );
    is( inks( $r ), '0x14,0x13,0x0b,0x0c', "$name: the inks of black, bright cyan, bright white and bright red" );
    # BLACK, BLUE, RED, MAGENTA, GREEN, CYAN, YELLOW, WHITE, then with BRIGHT
    # (the nearest colour of pens 1 to 3; the lower pen on a tie)
    my ( $pens ) = $f =~ /^#define CPC_MONO_SPRITE_PENS\s+(\S+)$/m;
    my @pens = split( /,/, $pens // '' );
    is( scalar( @pens ), 16, "$name: a pen for each ZX colour" );
    is_deeply( [ @pens[ 10, 13, 15 ] ], [ 3, 1, 2 ], "$name: BRIGHT_RED, BRIGHT_CYAN and BRIGHT_WHITE in the pens of those colours" );
    is_deeply( [ @pens[ 2, 5 ] ], [ 3, 1 ], "$name: RED and CYAN, not in the palette, in the nearest pens" );
    is( scalar( grep { $_ !~ /^[123]$/ } @pens ), 0, "$name: no sprite in pen 0, not even a BLACK one" );
    like( slurp( "$r->{gen}/game_data.h" ), qr/^#define\t\w+_COLOR\t\tINK_$_$/m, "$name: #define of $_" ) foreach qw( WHITE RED );
    is_deeply( [ @{ btile_bytes( $r ) }, @{ sprite_bytes( $r ) } ], [ @{ btile_bytes( $plain ) }, @{ sprite_bytes( $plain ) } ], "$name: the graphics are those without CPC_PALETTE" );
    unlike( slurp( "$plain->{gen}/features.h" ), qr/MONO_SPRITE_PENS|HERO_(SPRITE|BULLET)_COLOR|CPC_PALETTE_INKS/, "$name: none of it without CPC_PALETTE" );
    run_bad( "$name (16 colours)", game( 1, 'CPC_MODE 1_MONO', 'CPC_PALETTE ' . join( ',', 0 .. 15 ) ), qr/CPC_MODE 1_MONO needs 4 colours, CPC_PALETTE gives 16/ );
}

# Block and Hero with the art and no ZX art (#440)
sub png_only_game {
    my ( $cpc, @lines ) = @_;
    my $t = game( $cpc, @lines );
    png( $t, 'png/art.png', @art );
    write_file( $t, 'btiles/Block.gdata', "BEGIN_BTILE\n\tNAME\tBlock\n\tROWS\t1\n\tCOLS\t1\n\tCPC_PNG_DATA\t$BT\nEND_BTILE\n" );
    write_file( $t, 'sprites/Hero.gdata', "BEGIN_SPRITE\n\tNAME\tHero\n\tROWS\t1\n\tCOLS\t1\n\tFRAMES\t1\n\tCPC_PNG_DATA\t$SP\nEND_SPRITE\n" );
    return $t;
}
{
    my $name = 'T-datagen-24-png-only';
    foreach my $mode ( qw( 1 1_IMASK 0 0_IMASK ) ) {
        my @lines = ( "CPC_MODE $mode" );
        my $with = png_game( undef, $BT, $SP, lines => \@lines );
        my $t = png_only_game( 1, @lines );
        if ( $mode =~ /^0/ ) {     # mode 0's 20 columns
            edit_file( $_, $GC, qr/RIGHT=30$/m, 'RIGHT=18' ) foreach $with, $t;
        }
        my $w = run_ok( "$name: $mode, with ZX art", $with );
        my $r = run_ok( "$name: $mode", $t );
        is_deeply( btile_bytes( $r ), btile_bytes( $w ), "$name: $mode: Block's bytes" );
        is_deeply( sprite_bytes( $r ), sprite_bytes( $w ), "$name: $mode: Hero's bytes" );
        is( slurp( "$r->{gen}/features.h" ), slurp( "$w->{gen}/features.h" ), "$name: $mode: features.h" );
        like( slurp( "$r->{gen}/game_data.c" ), qr/btile_Block_frame_0_attrs\[ 1 \] = \{\s*0\s*\}/, "$name: $mode: Block's attribute 0" );
    }
    foreach my $c ( [ 'ZX', 0, undef, 'a ZX game' ], [ '1_MONO', 1, '1_MONO', 'CPC_MODE 1_MONO' ], [ '2', 1, '2', 'CPC_MODE 2' ] ) {
        my ( $what, $cpc, $mode, $drawer ) = @$c;
        my $r = run_datagen( png_only_game( $cpc, defined( $mode ) ? ( "CPC_MODE $mode" ) : () ) );
        isnt( $r->{status}, 0, "$name: $what: datagen fails" );
        like( $r->{err}, qr{Btile 'Block' has no PIXELS and ATTR: \Q$drawer\E draws the ZX art, its CPC_PNG_DATA is drawn only on a CPC in CPC_MODE 1, 1_IMASK, 0 and 0_IMASK\n},
            "$name: $what: Block's message" );
        like( $r->{err}, qr{Sprite 'Hero' has no PIXELS and MASK: \Q$drawer\E draws the ZX art}, "$name: $what: Hero's message" );
    }
}

done_testing();
