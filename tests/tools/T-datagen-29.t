#!/usr/bin/env perl
# T-datagen-29: CPC_MODE 0, 16-colour mode 0 on the CPC (doc/design/DATAGEN.md;
# #431): the 16-colour palette (CPC_PALETTE, or datagen's choice), the 4 bpp
# cells of BTiles, sprites and custom charset glyphs, and CPC art only
#
# The base fixture says ZX_TARGET 48: DEFAULT_BG_ATTR white on black, BTile
# Block, sprite Hero.  The cases replace ZX_TARGET with PLATFORM cpc464, add
# CPC_MODE 0, narrow GAME_AREA to mode 0's 20 columns and give Block and
# Hero CPC_PNG_DATA art (patches):
#   -feature     features.h defines CPC_MODE_0 and no other mode, and the
#                16 gate array inks of CPC_PALETTE
#   -btile       a BTile cell in 16 pens is 32 bytes, 4 byte columns of 8
#                lines, each byte two pixels in the gate array's bit order
#                (left pixel pen bits 0-3 in bits 7, 3, 5, 1; right pixel
#                one bit lower)
#   -sprite      a masked sprite frame: 8 blank (mask, graph) pre-rows, then
#                each byte column's 8 lines and 8 blank lines; MASKCOLOR
#                pixels transparent (all the pixel's mask bits set)
#   -auto        without CPC_PALETTE: pen 0 DEFAULT_BG_ATTR's paper, pen 1
#                its ink, then the art's colours by cells (the lower
#                firmware number on a tie), the other pens pen 0's colour
#   -png-only    a BTile or sprite without CPC_PNG_DATA fails, naming it
#   -palette     CPC_PALETTE of 4 colours in CPC_MODE 0, or of 16 in
#                CPC_MODE 1, fails with file and line, whichever comes
#                first; one of 5 colours fails where it is read
#   -charset     CUSTOM_CHARSET glyphs are 32 bytes, in the text pens
#   -geometry    20x25 cells: the game is as wide as the screen, so
#                CPC_SCREEN_POSITION LEFT is 0 (LEFT=1 fails with file and
#                line; TOP=1 goes to features.h), and an area's RIGHT is
#                0..19 (20 fails)
#   -imask       CPC_MODE 0_IMASK (#432): features.h defines CPC_MODE_0_IMASK
#                and no other mode, and the palette of 0; BTiles and glyphs
#                as in 0; graph-only sprites: 8 blank pre-rows, then each
#                byte column's 8 lines and 8 blank lines, one graph byte a
#                line, MASKCOLOR and pen 0 pixels both 0 (transparent), the
#                pen 0 pixels warned (#441); and
#                the rules of 0: CPC art only, 16 colours, 20 columns

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file write_file slurp features );
use GD;
use Test::More;

my $GC = 'game_config/Game.gdata';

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

# firmware colour -> 'rrggbb' (levels 00, 80, ff; fw = 9 G + 3 R + B)
sub rgb_of_fw {
    my $fw = shift;
    my @l = ( 0, 0x80, 0xff );
    return ( $l[ int( $fw / 3 ) % 3 ], $l[ int( $fw / 9 ) ], $l[ $fw % 3 ] );
}

# a PNG from rows of firmware colours (undef: magenta ff00ff, the mask)
sub png {
    my ( $t, $file, @rows ) = @_;
    my $img = GD::Image->new( scalar( @{ $rows[0] } ), scalar( @rows ), 1 );
    foreach my $y ( 0 .. $#rows ) {
        foreach my $x ( 0 .. $#{ $rows[ $y ] } ) {
            my $fw = $rows[ $y ][ $x ];
            $img->setPixel( $x, $y, $img->colorAllocate( defined( $fw ) ? rgb_of_fw( $fw ) : ( 0xff, 0, 0xff ) ) );
        }
    }
    write_file( $t, $file, $img->png );
}

# the 16 colours of the palette of most cases, pens 0-15
my @PAL = ( 0, 13, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 14, 15 );
# Block's art: pen ( 8 y + x ) % 16, so every pen, each next to others
my @block_pens = map { my $y = $_; [ map { ( 8 * $y + $_ ) % 16 } 0 .. 7 ] } 0 .. 7;
# Hero's art: a ring of pens 2 and 5 around pen 11, transparent outside
my @hero_pens = (
    [ undef, undef, 2, 2, 2, 2, undef, undef ], [ undef, 2, 5, 5, 5, 5, 2, undef ],
    [ 2, 5, 11, 11, 11, 11, 5, 2 ], [ 2, 5, 11, 0, 0, 11, 5, 2 ],
    [ 2, 5, 11, 0, 0, 11, 5, 2 ], [ 2, 5, 11, 11, 11, 11, 5, 2 ],
    [ undef, 2, 5, 5, 5, 5, 2, undef ], [ undef, undef, 2, 2, 2, 2, undef, undef ],
);

# a CPC_MODE 0 game ($opt{mode}: that CPC_MODE), the GAME_CONFIG lines
# @lines added; its art in png/art.png: Block's left (from $opt{block}, pens
# of $opt{pal}), Hero's right; $opt{no_block}, $opt{no_hero}: without that
# patch
sub m0_game {
    my ( $opt, @lines ) = @_;
    my $pal = $opt->{'pal'} // \@PAL;
    my $t = make_game();
    edit_file( $t, $GC, qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\tcpc464\n\tGFX_BACKEND\tJSP\n\tCPC_MODE\t" . ( $opt->{'mode'} // '0' ) );
    edit_file( $t, $GC, qr/RIGHT=30$/m, 'RIGHT=18' );
    add_lines( $t, $GC, 'END_GAME_CONFIG', @lines ) if @lines;
    my $block = $opt->{'block'} // \@block_pens;
    png( $t, 'png/art.png', map { [ ( map { $pal->[ $_ ] } @{ $block->[ $_ ] } ), ( map { defined( $_ ) ? $pal->[ $_ ] : undef } @{ $hero_pens[ $_ ] } ) ] } 0 .. 7 );
    write_file( $t, 'patches/btiles/art.gdata', "PATCH_BTILE NAME=Block\n\tCPC_PNG_DATA\tFILE=game_data/png/art.png XPOS=0 YPOS=0 WIDTH=8 HEIGHT=8\nEND_BTILE\n" )
        unless $opt->{'no_block'};
    write_file( $t, 'patches/sprites/art.gdata', "PATCH_SPRITE NAME=Hero\n\tCPC_PNG_DATA\tFILE=game_data/png/art.png XPOS=8 YPOS=0 WIDTH=8 HEIGHT=8 MASKCOLOR=FF00FF\nEND_SPRITE\n" )
        unless $opt->{'no_hero'};
    return $t;
}
my $PALETTE = 'CPC_PALETTE ' . join( ',', @PAL );

# An independent mode 0 encoder: a byte holds 2 pixels, the left one's pen
# bits 0, 1, 2, 3 in bits 7, 3, 5, 1, the right one's in bits 6, 2, 4, 0.
# A pen of undef is a transparent pixel: its 4 mask bits set
sub m0_byte {
    my ( $l, $r ) = @_;
    my ( $g, $m ) = ( 0, 0 );
    foreach my $px ( [ $l, 0 ], [ $r, 1 ] ) {
        my ( $p, $shift ) = @$px;
        if ( defined( $p ) ) {
            $g |= ( ( ( $p & 1 ) << 7 ) | ( ( $p & 2 ) << 2 ) | ( ( $p & 4 ) << 3 ) | ( ( $p & 8 ) >> 2 ) ) >> $shift;
        } else {
            $m |= 0xAA >> $shift;
        }
    }
    return ( $g, $m );
}
# an 8x8 cell: 4 byte columns, 8 lines each
sub m0_tile {
    my $g = shift;
    return [ map { my $x = $_; map { ( m0_byte( $g->[ $_ ][ $x ], $g->[ $_ ][ $x + 1 ] ) )[0] } 0 .. 7 } ( 0, 2, 4, 6 ) ];
}
# a 1x1 masked sprite frame
sub m0_sprite {
    my $g = shift;
    my @b = ( 0xff, 0 ) x 8;
    foreach my $x ( 0, 2, 4, 6 ) {
        push @b, map { my ( $gr, $m ) = m0_byte( $g->[ $_ ][ $x ], $g->[ $_ ][ $x + 1 ] ); ( $m, $gr ) } 0 .. 7;
        push @b, ( 0xff, 0 ) x 8;
    }
    return \@b;
}

# a 1x1 graph-only sprite frame (CPC_MODE 0_IMASK): pen 0 and transparent
# pixels are both 0
sub m0_sprite_imask {
    my $g = shift;
    my @b = ( 0 ) x 8;
    foreach my $x ( 0, 2, 4, 6 ) {
        push @b, map { ( m0_byte( $g->[ $_ ][ $x ], $g->[ $_ ][ $x + 1 ] ) )[0] } 0 .. 7;
        push @b, ( 0 ) x 8;
    }
    return \@b;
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
# ( palette firmware colours, text ink pen, text paper pen ) from features.h
sub palette {
    my $r = shift;
    my $f = slurp( "$r->{gen}/features.h" );
    my ( $fw )  = $f =~ /^\/\/ CPC_MODE 0 palette: firmware colours ([\d,]+)$/m;
    my ( $ink ) = $f =~ /^#define CPC_TEXT_INK_PEN\s+(\d+)$/m;
    my ( $pap ) = $f =~ /^#define CPC_TEXT_PAPER_PEN\s+(\d+)$/m;
    return ( $fw, $ink, $pap );
}

{
    my $name = 'T-datagen-29-feature';
    my $r = run_ok( $name, m0_game( {}, $PALETTE ) );
    is_deeply( [ grep { /^CPC_MODE_/ } @{ features( $r ) } ], [ 'CPC_MODE_0' ], "$name: features.h defines CPC_MODE_0 and no other mode" );
    is_deeply( [ palette( $r ) ], [ join( ',', @PAL ), 1, 0 ], "$name: the 16 colours of CPC_PALETTE; text pen 1 (white) on 0 (black)" );
    my ( $inks ) = slurp( "$r->{gen}/features.h" ) =~ /^#define CPC_PALETTE_INKS\s+(\S+)$/m;
    is( $inks, '0x14,0x00,0x04,0x15,0x1c,0x18,0x1d,0x0c,0x05,0x0d,0x16,0x06,0x17,0x1e,0x1f,0x0e', "$name: the gate array inks of the 16 pens" );
}

{
    my $name = 'T-datagen-29-btile';
    my $r = run_ok( $name, m0_game( {}, $PALETTE ) );
    my $b = btile_bytes( $r );
    is( scalar( @{ $b // [] } ), 32, "$name: one 32-byte cell" );
    is_deeply( $b, m0_tile( \@block_pens ), "$name: Block in its 16 pens" );
}

{
    my $name = 'T-datagen-29-sprite';
    my $r = run_ok( $name, m0_game( {}, $PALETTE ) );
    is_deeply( sprite_bytes( $r ), m0_sprite( \@hero_pens ), "$name: Hero in pens 2, 5, 11 and 0, magenta transparent" );
}

{
    my $name = 'T-datagen-29-auto';
    # the art in black (paper), white (ink) and 4 more colours, one cell each:
    # bright red 6, bright cyan 20, bright yellow 24 in Block; orange 15 in Hero
    my @pal = ( 0, 13, 6, 20, 24, 15 );
    my @block = map { my $y = $_; [ map { ( $y + $_ ) % 5 } 0 .. 7 ] } 0 .. 7;
    my $t = m0_game( { pal => \@pal, block => \@block } );
    # Hero: its pens 2, 5 and 11 are 6, 15 and black here
    my @hp = map { [ map { defined( $_ ) ? { 2 => 2, 5 => 5, 11 => 0, 0 => 0 }->{ $_ } : undef } @$_ ] } @hero_pens;
    png( $t, 'png/art.png', map { [ ( map { $pal[ $_ ] } @{ $block[ $_ ] } ), ( map { defined( $_ ) ? $pal[ $_ ] : undef } @{ $hp[ $_ ] } ) ] } 0 .. 7 );
    my $r = run_ok( $name, $t );
    is_deeply( [ palette( $r ) ], [ join( ',', 0, 13, 6, 15, 20, 24, ( 0 ) x 10 ), 1, 0 ],
        "$name: black, white, then bright red (2 cells), orange, bright cyan, bright yellow; pens 6-15 black" );
    my %pen = ( 0 => 0, 1 => 1, 2 => 2, 3 => 4, 4 => 5, 5 => 3 );    # index in @pal -> pen
    is_deeply( btile_bytes( $r ), m0_tile( [ map { [ map { $pen{ $_ } } @$_ ] } @block ] ), "$name: Block in those pens" );
}

{
    my $name = 'T-datagen-29-png-only';
    run_bad( "$name (BTile)", m0_game( { no_block => 1 }, $PALETTE ),
        qr{BTile 'Block': CPC_MODE 0 draws CPC art only, and it has none: give it CPC_PNG_DATA} );
    run_bad( "$name (sprite)", m0_game( { no_hero => 1 }, $PALETTE ),
        qr{Sprite 'Hero': CPC_MODE 0 draws CPC art only, and it has none: give it CPC_PNG_DATA} );
}

{
    my $name = 'T-datagen-29-palette';
    run_bad( "$name (4 colours)", m0_game( {}, 'CPC_PALETTE 0,13,1,2' ),
        qr{CPC_PALETTE: build/game_data/game_config/Game\.gdata, line \d+: CPC_MODE 0 needs 16 colours, CPC_PALETTE gives 4} );
    # CPC_MODE 1 after a 16-colour CPC_PALETTE
    my $t = make_game();
    edit_file( $t, $GC, qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\tcpc464\n\tGFX_BACKEND\tJSP\n\t$PALETTE\n\tCPC_MODE\t1" );
    run_bad( "$name (16 colours, CPC_MODE 1)", $t,
        qr{CPC_PALETTE: build/game_data/game_config/Game\.gdata, line 5: CPC_MODE 1 needs 4 colours, CPC_PALETTE gives 16} );
    run_bad( "$name (5 colours)", m0_game( {}, 'CPC_PALETTE 0,13,1,2,3' ),
        qr{CPC_PALETTE: build/game_data/game_config/Game\.gdata, line \d+: CPC_PALETTE must be 4 CPC firmware colours 0\.\.26 \(16 in CPC_MODE 0 and 0_IMASK\)} );
}

{
    my $name = 'T-datagen-29-charset';
    my $t = m0_game( {}, $PALETTE, 'CUSTOM_CHARSET FILE=game_data/chars.bin RANGE=65-65' );
    my @glyph = ( 0xff, 0x81, 0xbd, 0xa5, 0xa5, 0xbd, 0x81, 0xff );
    write_file( $t, 'chars.bin', pack( 'C*', ( 0 ) x ( 33 * 8 ), @glyph ) );
    my $r = run_ok( $name, $t );
    like( slurp( "$r->{gen}/game_data.c" ), qr{custom_charset\[ \( CUSTOM_CHARSET_MAX_CHAR - CUSTOM_CHARSET_MIN_CHAR \+ 1 \) \* 32 \]},
        "$name: 32 bytes per glyph" );
    my ( undef, $ink, $pap ) = palette( $r );
    my @g = map { my $b = $_; [ map { ( $b >> ( 7 - $_ ) ) & 1 ? $ink : $pap } 0 .. 7 ] } @glyph;
    is_deeply( array( $r, qr/custom_charset\[/ ), m0_tile( \@g ), "$name: 'A' in the text pens ($ink on $pap)" );
}

{
    my $name = 'T-datagen-29-geometry';
    my $r = run_ok( "$name (TOP=1 LEFT=0)", m0_game( {}, $PALETTE, 'CPC_SCREEN_POSITION TOP=1 LEFT=0' ) );
    my $f = slurp( "$r->{gen}/features.h" );
    ok( $f =~ /^#define CPC_SCREEN_POSITION_TOP\t1$/m && $f =~ /^#define CPC_SCREEN_POSITION_LEFT\t0$/m, "$name: row 1, column 0" );
    run_bad( "$name (LEFT=1)", m0_game( {}, $PALETTE, 'CPC_SCREEN_POSITION LEFT=1' ),
        qr{CPC_SCREEN_POSITION: build/game_data/game_config/Game\.gdata, line \d+: LEFT must be 0\.\.0\n} );
    my $t = m0_game( {}, $PALETTE );
    edit_file( $t, $GC, qr/RIGHT=18$/m, 'RIGHT=19' );
    run_ok( "$name (GAME_AREA RIGHT=19)", $t );
    $t = m0_game( {}, $PALETTE );
    edit_file( $t, $GC, qr/RIGHT=18$/m, 'RIGHT=20' );
    run_bad( "$name (GAME_AREA RIGHT=20)", $t,
        qr{GAME_AREA: build/game_data/game_config/Game\.gdata, line \d+: RIGHT=20 does not fit on the CPC screen: with CPC_SCREEN_POSITION TOP=0 LEFT=0, RIGHT must be 0\.\.19} );
}

{
    my $name = 'T-datagen-29-imask';
    my $I = { mode => '0_IMASK' };
    my $t = m0_game( $I, $PALETTE, 'CUSTOM_CHARSET FILE=game_data/chars.bin RANGE=65-65' );
    my @glyph = ( 0xff, 0x81, 0xbd, 0xa5, 0xa5, 0xbd, 0x81, 0xff );
    write_file( $t, 'chars.bin', pack( 'C*', ( 0 ) x ( 33 * 8 ), @glyph ) );
    my $r = run_ok( $name, $t );
    is_deeply( [ grep { /^CPC_MODE_/ } @{ features( $r ) } ], [ 'CPC_MODE_0_IMASK' ], "$name: features.h defines CPC_MODE_0_IMASK and no other mode" );
    is_deeply( [ palette( $r ) ], [ join( ',', @PAL ), 1, 0 ], "$name: the 16 colours of CPC_PALETTE; text pen 1 (white) on 0 (black)" );
    is_deeply( btile_bytes( $r ), m0_tile( \@block_pens ), "$name: Block in its 16 pens, as in CPC_MODE 0" );
    is_deeply( sprite_bytes( $r ), m0_sprite_imask( \@hero_pens ), "$name: Hero graph-only, pens 2, 5 and 11; pen 0 and magenta both 0" );
    like( $r->{err}, qr{^Sprite 'Hero': frame 0: 4 opaque pixels in pen 0, which CPC_MODE 0_IMASK draws transparent \(the first at row 3, column 3\)$}m,
        "$name: Hero's 4 pen 0 pixels warned (#441)" );
    my ( undef, $ink, $pap ) = palette( $r );
    my @g = map { my $b = $_; [ map { ( $b >> ( 7 - $_ ) ) & 1 ? $ink : $pap } 0 .. 7 ] } @glyph;
    is_deeply( array( $r, qr/custom_charset\[/ ), m0_tile( \@g ), "$name: 32-byte glyph 'A' in the text pens, as in CPC_MODE 0" );

    run_bad( "$name (sprite without CPC_PNG_DATA)", m0_game( { %$I, no_hero => 1 }, $PALETTE ),
        qr{Sprite 'Hero': CPC_MODE 0_IMASK draws CPC art only, and it has none: give it CPC_PNG_DATA} );
    run_bad( "$name (4 colours)", m0_game( $I, 'CPC_PALETTE 0,13,1,2' ),
        qr{CPC_PALETTE: build/game_data/game_config/Game\.gdata, line \d+: CPC_MODE 0_IMASK needs 16 colours, CPC_PALETTE gives 4} );
    run_bad( "$name (LEFT=1)", m0_game( $I, $PALETTE, 'CPC_SCREEN_POSITION LEFT=1' ),
        qr{CPC_SCREEN_POSITION: build/game_data/game_config/Game\.gdata, line \d+: LEFT must be 0\.\.0\n} );
    $t = m0_game( $I, $PALETTE );
    edit_file( $t, $GC, qr/RIGHT=18$/m, 'RIGHT=20' );
    run_bad( "$name (GAME_AREA RIGHT=20)", $t,
        qr{GAME_AREA: build/game_data/game_config/Game\.gdata, line \d+: RIGHT=20 does not fit on the CPC screen: with CPC_SCREEN_POSITION TOP=0 LEFT=0, RIGHT must be 0\.\.19} );
}

done_testing();
