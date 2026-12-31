#!/usr/bin/env perl
# T-datagen-26: a sprite pixel set in both PIXELS and MASK on the CPC
# (doc/design/DATAGEN.md; #373)
#
# ZX draws such a pixel in ink: (background AND mask) OR graphic, both bits
# 1.  The base fixture's sprite Hero gets a second frame, the first one with
# MASK row 3, column 5 set too (PIXELS row 3 is all set there).  The CPC
# cases replace ZX_TARGET 48 with PLATFORM cpc464:
#   -mono     CPC_MODE 1_MONO packs it as ZX does (JSP's MONO kernels draw
#             (background AND mask) OR graphic): the same sprite bytes as the
#             ZX game, the pixel's mask and graphic bits both set
#   -mode1    CPC_MODE 1 fails, naming the sprite, frame, row and column
#             (the background pen OR the sprite pen would be a third colour),
#             in any frame; without the pixel it builds
#   -zx       the ZX game builds

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file write_file slurp );
use Test::More;

my $GC = 'game_config/Game.gdata';

# the base Hero art, 1x1 cell, 2 chars per pixel
my @PIX = ( '......####......', '....########....', '..############..', '################',
            '################', '..############..', '....########....', '......####......' );
my @MSK = ( '######....######', '####........####', '##............##', '................',
            '................', '##............##', '####........####', '######....######' );

# @frames: [ \@pixels, \@mask ] per frame
sub hero {
    my @frames = @_;
    return "BEGIN_SPRITE\n\tNAME\tHero\n\tROWS\t1\n\tCOLS\t1\n\tFRAMES\t" . scalar( @frames ) . "\n"
        . join( '', map { my $f = $_; ( map { "\tPIXELS\t$_\n" } @{ $f->[0] } ), ( map { "\tMASK\t$_\n" } @{ $f->[1] } ) } @frames )
        . "END_SPRITE\n";
}
# @rows with pixel ( $row, $col ) set
sub set_px {
    my ( $row, $col, @rows ) = @_;
    substr( $rows[ $row ], 2 * $col, 2 ) = '##';
    return @rows;
}
# Hero's two frames: the base art, and the base art with MASK row 3, column 5 set
my @BOTH = ( [ \@PIX, \@MSK ], [ \@PIX, [ set_px( 3, 5, @MSK ) ] ] );

# the base game with sprite Hero of @frames; for CPC 464 in CPC_MODE $mode if given
sub game {
    my ( $mode, @frames ) = @_;
    my $t = make_game();
    if ( defined( $mode ) ) {
        edit_file( $t, $GC, qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\tcpc464\n\tGFX_BACKEND\tJSP" );
        add_lines( $t, $GC, 'END_GAME_CONFIG', "CPC_MODE $mode" );
    }
    write_file( $t, 'sprites/Hero.gdata', hero( @frames ) );
    return $t;
}
sub run_ok {
    my ( $name, $t ) = @_;
    my $r = run_datagen( $t );
    is( $r->{status}, 0, "$name: datagen exits 0" ) or diag( $r->{err} );
    return $r;
}
# the bytes of sprite_Hero_data[] in game_data.c
sub sprite_bytes {
    my $r = shift;
    my ( $body ) = slurp( "$r->{gen}/game_data.c" ) =~ /sprite_Hero_data\[\][^{]*\{([^}]*)\}/;
    defined( $body ) or return undef;
    return [ map { hex } $body =~ /0x([0-9a-f]{2})/gi ];
}

my $zx = run_ok( 'T-datagen-26-zx', game( undef, @BOTH ) );

{
    my $name = 'T-datagen-26-mono';
    my $r = run_ok( $name, game( '1_MONO', @BOTH ) );
    my $bytes = sprite_bytes( $r );
    ok( defined( $bytes ), "$name: sprite_Hero_data found" );
    is_deeply( $bytes, sprite_bytes( $zx ), "$name: the ZX game's sprite bytes" );
    # ZX layout: (mask, graphic) pairs, 8 blank lines before each frame's
    # column, frames 32 bytes apart from offset 16: frame 1, line 3 at 54
    is_deeply( [ @{ $bytes || [] }[ 54, 55 ] ], [ 0x04, 0xff ],
        "$name: frame 1, row 3: mask bit of column 5 set, graphic byte all set" );
}

{
    my $name = 'T-datagen-26-mode1';
    my $imask = run_datagen( game( '1_IMASK', @BOTH ) );
    like( $imask->{err}, qr/pixel set in both PIXELS and MASK, which CPC_MODE 1_IMASK cannot draw/, "$name: the message names CPC_MODE 1_IMASK (#536)" );
    run_ok( "$name (no pixel in both)", game( '1', [ \@PIX, \@MSK ], [ \@PIX, \@MSK ] ) );
    foreach my $c ( [ 1, 3, 5, @BOTH ],
                    [ 0, 0, 0, [ [ set_px( 0, 0, @PIX ) ], \@MSK ], [ \@PIX, \@MSK ] ] ) {
        my ( $frame, $row, $col, @frames ) = @$c;
        my $r = run_datagen( game( '1', @frames ) );
        isnt( $r->{status}, 0, "$name: frame $frame, row $row, column $col: datagen fails" );
        like( $r->{err}, qr{^Sprite 'Hero': frame $frame, row $row, column $col: pixel set in both PIXELS and MASK, which CPC_MODE 1 cannot draw}m,
            "$name: frame $frame, row $row, column $col: message names sprite, frame, row and column" ) or diag( $r->{err} );
    }
}

done_testing();
