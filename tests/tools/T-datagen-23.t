#!/usr/bin/env perl
# T-datagen-23: CPC_MODE 1, 4-colour mode 1 on the CPC: the palette
# (CPC_PALETTE, or datagen's choice), the ZX colour map (CPC_COLOR_MAP), the
# pens of BTile cells and sprites, 16-byte glyphs of a custom charset
# (doc/DATAGEN.md; #352, #353)
#
# The base fixture says ZX_TARGET 48: DEFAULT_BG_ATTR white on black, BTile
# Block yellow on black, sprite Hero (no enemy uses it).  The CPC cases
# replace ZX_TARGET with PLATFORM cpc464 and add CPC_MODE 1:
#   -auto        palette: pen 0 black (paper), 1 white (ink), 2 yellow
#                (Block), 3 = pen 0; Block's set pixels in pen 2, clear in 0;
#                Hero's set pixels in pen 1 (DEFAULT_BG_ATTR's ink); text pens
#                1 on 0
#   -enemy       a sprite takes the colour most of its enemies have
#   -palette     CPC_PALETTE gives the palette; a colour not in it takes the
#                nearest pen (the lower one on a tie)
#   -same-pen    a cell whose ink and paper fall on the same pen draws its ink
#                in the nearest pen of another colour
#   -map         CPC_COLOR_MAP changes the CPC colour of a ZX colour, and so
#                the palette datagen chooses
#   -bad         CPC_PALETTE that is not 4 colours 0..26, a CPC_COLOR_MAP key
#                that is not a ZX colour: fail with file and line
#   -charset     CUSTOM_CHARSET glyphs are 16 bytes, in the text pens
#   -ignored     ZX and CPC_MODE 1_MONO ignore CPC_PALETTE and CPC_COLOR_MAP:
#                the same output as without them

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file write_file gen_diff slurp );
use Test::More;

my $GC = 'game_config/Game.gdata';

# the base game, for CPC 464 if $cpc, with @lines added to its GAME_CONFIG
sub game {
    my ( $cpc, @lines ) = @_;
    my $t = make_game();
    edit_file( $t, $GC, qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\tcpc464" ) if $cpc;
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
# a pen grid from ASCII rows: '#' = $on, '.' = $off, ' ' = transparent
sub grid {
    my ( $on, $off, @rows ) = @_;
    return [ map { [ map { $_ eq '#' ? $on : ( $_ eq '.' ? $off : undef ) } split( //, $_ ) ] } @rows ];
}

my @block = ( '########', '#......#', '#.####.#', '#.#..#.#', '#.#..#.#', '#.####.#', '#......#', '########' );
my @hero  = ( '   ##   ', '  ####  ', ' ###### ', '########', '########', ' ###### ', '  ####  ', '   ##   ' );

{
    my $name = 'T-datagen-23-auto';
    my $r = run_ok( $name, game( 1, 'CPC_MODE 1' ) );
    is_deeply( [ palette( $r ) ], [ '0,13,12,0', 1, 0 ], "$name: palette black, white, yellow, black; text pen 1 on 0" );
    is( inks( $r ), '0x14,0x00,0x1e,0x14', "$name: gate array inks of the palette" );
    is_deeply( btile_bytes( $r ), m1_tile( grid( 2, 0, @block ) ), "$name: Block in pen 2 on pen 0" );
    is_deeply( sprite_bytes( $r ), m1_sprite( grid( 1, 0, @hero ) ), "$name: Hero in pen 1" );
}

{
    my $name = 'T-datagen-23-enemy';
    my $t = game( 1, 'CPC_MODE 1' );
    add_lines( $t, 'map/Main.gdata', 'END_SCREEN',
        map { "ENEMY NAME=E$_->[0] SPRITE=Hero MOVEMENT=LINEAR XMIN=8 YMIN=8 XMAX=100 YMAX=100 INITX=50 INITY=50 DX=1 DY=0 SPEED_DELAY=1 ANIMATION_DELAY=1 COLOR=$_->[1] BOUNCE=1" }
        ( [ 1, 'INK_GREEN' ], [ 2, 'INK_RED' ], [ 3, 'INK_RED' ] ) );
    my $r = run_ok( $name, $t );
    is_deeply( [ palette( $r ) ], [ '0,13,3,12', 1, 0 ], "$name: Hero red (2 enemies of 3), then yellow (Block): 1 cell each, the lower number first" );
    is_deeply( sprite_bytes( $r ), m1_sprite( grid( 2, 0, @hero ) ), "$name: Hero in pen 2, red" );
}

{
    my $name = 'T-datagen-23-palette';
    my $r = run_ok( $name, game( 1, 'CPC_MODE 1', 'CPC_PALETTE 1, 24,20,6' ) );
    # white and black text both nearest blue (pen 0): white takes the
    # nearest pen of another colour, the lowest of 3 as near
    is_deeply( [ palette( $r ) ], [ '1,24,20,6', 1, 0 ], "$name: CPC_PALETTE; text pen 1 on pen 0" );
    is( inks( $r ), '0x04,0x0a,0x13,0x0c', "$name: gate array inks" );
    # yellow (12): bright yellow (24) and bright red (6) are as near, pen 1 wins
    is_deeply( btile_bytes( $r ), m1_tile( grid( 1, 0, @block ) ), "$name: Block in pen 1 on pen 0" );
}

{
    my $name = 'T-datagen-23-same-pen';
    # Block's yellow is nearest black, its paper: it takes blue, the
    # nearest pen of another colour; white text is nearest blue already
    my $r = run_ok( $name, game( 1, 'CPC_MODE 1', 'CPC_PALETTE 0,0,1,0' ) );
    is_deeply( [ palette( $r ) ], [ '0,0,1,0', 2, 0 ], "$name: text pen 2 on 0" );
    is_deeply( btile_bytes( $r ), m1_tile( grid( 2, 0, @block ) ), "$name: Block in pen 2 on pen 0" );
}

{
    my $name = 'T-datagen-23-map';
    my $r = run_ok( $name, game( 1, 'CPC_MODE 1', 'BEGIN_CPC_COLOR_MAP', 'YELLOW FW=15', 'WHITE FW=26', 'END_CPC_COLOR_MAP' ) );
    is_deeply( [ palette( $r ) ], [ '0,26,15,0', 1, 0 ], "$name: white is 26, yellow is 15" );
}

{
    my $name = 'T-datagen-23-bad';
    my $msg = qr{CPC_PALETTE: build/game_data/game_config/Game\.gdata, line \d+: CPC_PALETTE must be 4 CPC firmware colours 0\.\.26};
    run_bad( "$name (3 colours)", game( 1, 'CPC_PALETTE 0,1,2' ), $msg );
    run_bad( "$name (colour 27)", game( 1, 'CPC_PALETTE 0,1,2,27' ), $msg );
    run_bad( "$name (map key)", game( 1, 'BEGIN_CPC_COLOR_MAP', 'PURPLE FW=7', 'END_CPC_COLOR_MAP' ),
        qr{CPC_COLOR_MAP: build/game_data/game_config/Game\.gdata, line \d+: PURPLE is not a ZX colour} );
}

# a charset file for chars 32..65, 'A' (65) a frame
sub charset_game {
    my @lines = @_;
    my $t = game( 1, @lines, 'CUSTOM_CHARSET FILE=game_data/chars.bin RANGE=65-65' );
    write_file( $t, 'chars.bin', pack( 'C*', ( 0 ) x ( 33 * 8 ), 0xff, 0x81, 0xbd, 0xa5, 0xa5, 0xbd, 0x81, 0xff ) );
    return $t;
}
{
    my $name = 'T-datagen-23-charset';
    my $r = run_ok( $name, charset_game( 'CPC_MODE 1', 'CPC_PALETTE 0,1,2,3' ) );
    like( slurp( "$r->{gen}/game_data.c" ), qr{custom_charset\[ \( CUSTOM_CHARSET_MAX_CHAR - CUSTOM_CHARSET_MIN_CHAR \+ 1 \) \* 16 \]},
        "$name: 16 bytes per glyph" );
    my ( undef, $ink, $pap ) = palette( $r );
    is_deeply( array( $r, qr/custom_charset\[/ ), m1_tile( grid( $ink, $pap, @block ) ), "$name: 'A' in the text pens ($ink on $pap)" );
    my $mono = run_ok( "$name (1_MONO)", charset_game() );
    like( slurp( "$mono->{gen}/game_data.c" ), qr{CUSTOM_CHARSET_MIN_CHAR \+ 1 \) \* 8 \]}, "$name: 1_MONO: 8 bytes per glyph" );
}

{
    my $name = 'T-datagen-23-ignored';
    my @colour = ( 'CPC_PALETTE 1,2,3,4', 'BEGIN_CPC_COLOR_MAP', 'YELLOW FW=15', 'END_CPC_COLOR_MAP' );
    foreach my $c ( [ 'ZX', 0, undef ], [ 'CPC 1_MONO', 1, '1_MONO' ] ) {
        my ( $what, $cpc, $mode ) = @$c;
        my @mode = defined( $mode ) ? ( "CPC_MODE $mode" ) : ();
        my $plain = run_ok( "$name: $what", game( $cpc, @mode ) );
        my $r = run_ok( "$name: $what with CPC colours", game( $cpc, @mode, @colour ) );
        my $diff = gen_diff( $plain->{gen}, $r->{gen} );
        ok( !defined( $diff ), "$name: $what: the same output" ) or diag( $diff );
    }
}

done_testing();
