#!/usr/bin/env perl
# T-datagen-23: PNG assets on a CPC 1_MONO game (lib/RAGE/Datagen/PngDispatch.pm;
# doc/design/DATAGEN.md; #343, #348)
#
# On a CPC platform with CPC_MODE 1_MONO, PNG assets take the ZX route of the
# PNG dispatcher: the 1 bpp cells are the ZX ones.  The base fixture's
# ZX_TARGET 48 is replaced with PLATFORM cpc464 and CPC_MODE 1_MONO (not the
# default since #403) for the CPC runs, and both games say GFX_BACKEND JSP
# (the CPC sprite engine, #391):
#   -btile    a btile read from a PNG (PNG_DATA, with PNG_HMIRROR=1 and
#             PNG_ROTATE=2 at a time) gives the ZX game's output but for
#             features.h
#   -sprite   a sprite read from a PNG (PNG_DATA and PNG_MASK, mirrored at
#             a time) gives the ZX game's output but for features.h
# Control for each: on the CPC another image gives another output, so the
# PNG is really read there.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file write_file gen_diff );
use GD;
use Test::More;

my $GC = 'game_config/Game.gdata';

# An image is a list of rows of '.' (black), 'W' (white) and 'R' (red);
# png() writes it to the game as game_data/png/<name>.png
sub png {
    my ( $t, $name, @rows ) = @_;
    my $img = GD::Image->new( length( $rows[0] ), scalar( @rows ), 1 );
    my %c = ( '.' => $img->colorAllocate( 0, 0, 0 ), W => $img->colorAllocate( 255, 255, 255 ), R => $img->colorAllocate( 255, 0, 0 ) );
    for my $y ( 0 .. $#rows ) { $img->setPixel( $_, $y, $c{ substr( $rows[ $y ], $_, 1 ) } ) for 0 .. length( $rows[ $y ] ) - 1 }
    write_file( $t, "png/$name.png", $img->png );
}

# runs datagen on a game made by $setup->( $t ) (for CPC 464 if $cpc);
# returns the generated directory, with features.h removed
sub gen {
    my ( $name, $cpc, $setup ) = @_;
    my $t = make_game();
    # JSP, the CPC sprite engine (#391), on both, so that the outputs compare
    add_lines( $t, $GC, 'END_GAME_CONFIG', 'GFX_BACKEND JSP' );
    edit_file( $t, $GC, qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\tcpc464\n\tCPC_MODE\t1_MONO" ) if $cpc;
    $setup->( $t );
    my $r = run_datagen( $t );
    is( $r->{status}, 0, "$name: datagen exits 0" ) or diag( $r->{err} );
    unlink( "$r->{gen}/features.h" ) or die "unlink features.h: $!\n";
    return $r->{gen};
}

# compares the ZX and CPC outputs of a game, and the CPC output of the
# control game (another image) with the CPC one
sub same_as_zx {
    my ( $name, $setup, $control ) = @_;
    my $zx   = gen( "$name (ZX)", 0, $setup );
    my $cpc  = gen( "$name (CPC 1_MONO)", 1, $setup );
    my $ctrl = gen( "$name (CPC 1_MONO, control)", 1, $control );
    my $diff = gen_diff( $zx, $cpc );
    ok( !defined( $diff ), "$name: same output as the ZX game but for features.h" ) or diag( $diff );
    ok( defined( gen_diff( $cpc, $ctrl ) ), "$name: control: another image gives another output" );
}

# btile: 16x8, a white F in the left cell and a red mark in the right one
my @tile = (
    'WWWWWWWWR.......', 'W.......RR......', 'W.......R.R.....', 'WWWWWW..R..R....',
    'W...............', 'W...............', 'W...............', '................' );
my @other = map { tr/W./.W/r } @tile;
for my $opt ( 'PNG_HMIRROR=1', 'PNG_ROTATE=2' ) {
    my $btile = sub {
        my @img = @_;
        return sub {
            my $t = shift;
            png( $t, 'Tile', @img );
            write_file( $t, 'btiles/Png.gdata', join( '', "BEGIN_BTILE\n", map( { "\t$_\n" } 'NAME Png', 'ROWS 1', 'COLS 2',
                "PNG_DATA FILE=game_data/png/Tile.png XPOS=0 YPOS=0 WIDTH=16 HEIGHT=8 $opt" ), "END_BTILE\n" ) );
            add_lines( $t, 'map/Main.gdata', 'END_SCREEN', 'DECORATION NAME=P BTILE=Png ROW=8 COL=8' );
        };
    };
    same_as_zx( "T-datagen-23-btile $opt", $btile->( @tile ), $btile->( @other ) );
}

# sprite: 8x8, white pixels (FGCOLOR) and red pixels (MASKCOLOR)
my @spr    = ( 'WWWWWWWW', 'W.......', 'W.......', 'WWWWWW..', 'W.......', 'W..R.RR.', 'W...R...', '.....RRR' );
my @spr2   = ( 'WWWWWWWW', 'W.......', 'W.......', 'WWW.....', 'W.......', 'W..RRRR.', 'W...R...', '...RRRRR' );
my $enemy  = 'COLOR=INK_RED MOVEMENT=LINEAR XMIN=8 YMIN=8 XMAX=100 YMAX=8 INITX=8 INITY=8 DX=1 DY=0 SPEED_DELAY=1 ANIMATION_DELAY=2 SEQUENCE_DELAY=1';
for my $opt ( '', ' HMIRROR=1' ) {
    my $sprite = sub {
        my @img = @_;
        return sub {
            my $t = shift;
            png( $t, 'Spr', @img );
            write_file( $t, 'sprites/Png.gdata', join( '', "BEGIN_SPRITE\n", map( { "\t$_\n" } 'NAME Png', 'ROWS 1', 'COLS 1', 'FRAMES 1',
                "PNG_DATA FILE=game_data/png/Spr.png XPOS=0 YPOS=0 WIDTH=8 HEIGHT=8 FGCOLOR=FFFFFF$opt",
                "PNG_MASK FILE=game_data/png/Spr.png XPOS=0 YPOS=0 WIDTH=8 HEIGHT=8 MASKCOLOR=FF0000$opt" ), "END_SPRITE\n" ) );
            add_lines( $t, 'map/Main.gdata', 'END_SCREEN', "ENEMY NAME=E SPRITE=Png $enemy" );
        };
    };
    same_as_zx( "T-datagen-23-sprite PNG_DATA/PNG_MASK$opt", $sprite->( @spr ), $sprite->( @spr2 ) );
}

done_testing();
