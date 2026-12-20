#!/usr/bin/env perl
# T-cpcgfx-01: datagen's CPC packer (lib/RAGE/CPCGfx.pm, through the mode 1
# backend lib/RAGE/AssetBackend/CPCMode1.pm) gives the same bytes as JSP's
# asset tool, external/jsp/tools/gfxgen.pl --platform cpc, on the same art
# (plan decision D7; #350).  The format is external/jsp/doc/CPC-ASSETS-FORMAT.md.
#
# Each piece of art is a grid of per-pixel states, given to RAGE1 as datagen's
# ASCII rows (2 characters per pixel, '..' = clear, anything else = set; a set
# MASK pixel is transparent) or as a pen grid, and to gfxgen.pl as a PNG.  gfxgen.pl's 2-colour colours
# are its defaults: foreground FFFFFF (pen 1), background 000000 (pen 0), mask
# FF0000 (transparent).  gfxgen.pl takes about 0.15 s a run, so the pieces of
# one case go in one PNG: stacked vertically for tiles (a tile's cells are
# row-major, so the stack's bytes are the pieces' bytes one after another),
# side by side for sprites (a sprite is column-major, so the stack's bytes are
# the 8 pre-rows once, then each piece's columns).  Each piece's bytes are
# compared with its own slice of gfxgen.pl's output.
#
#   -btile     CPCMode1 btile_cell_bytes == -g tile (16-byte column-major
#              cells), several widths and heights, 1-2 frames
#   -sprite    CPCMode1 sprite_frame_data == -g sprite_mask --extra-top-rows
#              --extra-bottom-row, frame by frame; each frame offset points
#              past the frame's 8 pre-rows
#   -sprite-imask  the same, CPC_MODE 1_IMASK (#399): the backend's graph-only
#              sprites == -g sprite_imask, offsets past 8 one-byte pre-rows
#   -load      CPCGfx sprite_frame_bytes without mask == -g sprite_load, with
#              and without each padding option
#   -imask     CPCGfx sprite_frame_bytes without mask, with transparent pixels
#              == -g sprite_imask (transparent = pen 0)
#   -mode0     the 2-colour tiles and masked sprites in mode 0 (32-byte cells)
#   -mode0-imask  the backend's graph-only sprites in CPC_MODE 0_IMASK (#432)
#              == -g sprite_imask --mode 0
#   -multi     CPCGfx with pens 0-3 (mode 1) and 0-15 (mode 0) == --multicolor,
#              tiles and masked sprites: the plane bits of every pen
#   -m0-pens   a mode 0 tile with pens 1-8 on one line == the gate array's
#              bit order worked out by hand (JSP v0.4.3, jsp#32), and
#              == --multicolor
#
# Art: all clear, all set, all transparent, pixel checkerboard, 2x2 blocks
# (many nibble values on both byte columns), one set pixel at each position of
# the first cell's first line, and seeded random art.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/../../lib";
use File::Temp qw( tempdir );
use GD;
use Test::More;

use RAGE::CPCGfx;
use RAGE::AssetBackend::CPCMode1;

my $GFXGEN = "$FindBin::Bin/../../external/jsp/tools/gfxgen.pl";
my $tmp    = tempdir( CLEANUP => 1 );

ok( -f $GFXGEN, "T-cpcgfx-01: JSP's gfxgen.pl is at $GFXGEN" ) or do { done_testing(); exit };

# 2-colour states: B = background (pen 0), F = foreground (pen 1), T = transparent
my %rgb2 = ( B => [ 0, 0, 0 ], F => [ 255, 255, 255 ], T => [ 255, 0, 0 ] );

# multicolour: pen => a CPC ink's exact RGB, so each colour snaps to its own
# ink; pen 0 = black = gfxgen.pl's default background; T stays bright red, the
# default mask colour, which no pen uses
my @pen_rgb = (
    [ 0, 0, 0 ], [ 255, 255, 255 ], [ 255, 255, 0 ], [ 0, 255, 255 ],
    [ 0, 0, 128 ], [ 0, 128, 0 ], [ 128, 0, 0 ], [ 128, 128, 128 ],
    [ 255, 128, 0 ], [ 0, 255, 0 ], [ 128, 0, 255 ], [ 255, 0, 255 ],
    [ 0, 0, 255 ], [ 128, 255, 128 ], [ 255, 128, 255 ], [ 128, 255, 255 ],
);

my $png_count = 0;

# writes a PNG of a state grid ([y][x] of 'B'/'F'/'T' or a pen number)
sub write_png {
    my $grid = shift;
    my ( $h, $w ) = ( scalar( @$grid ), scalar( @{ $grid->[0] } ) );
    my $img = GD::Image->new( $w, $h, 1 );
    foreach my $y ( 0 .. $h - 1 ) {
        foreach my $x ( 0 .. $w - 1 ) {
            my $s = $grid->[$y][$x];
            my $rgb = ( $s =~ /^\d+$/ ) ? $pen_rgb[$s] : $rgb2{$s};
            $img->setPixel( $x, $y, $img->colorAllocate( @$rgb ) );
        }
    }
    my $file = sprintf( '%s/art%03d.png', $tmp, $png_count++ );
    open( my $fh, '>', $file ) or die "$file: $!";
    binmode( $fh );
    print $fh $img->png;
    close( $fh );
    return $file;
}

# runs gfxgen.pl --platform cpc on a region of $png; returns its db bytes, in order
sub gfxgen {
    my ( $png, $x, $y, $w, $h, @opts ) = @_;
    my @cmd = ( $^X, $GFXGEN, '--platform', 'cpc', '-i', $png, '-x', $x, '-y', $y,
        '--width', $w, '--height', $h, '-s', 'sym', @opts );
    open( my $out, '-|', @cmd ) or die "gfxgen.pl: $!";
    my @bytes;
    while ( my $line = <$out> ) {
        next unless $line =~ /^\s*db\s+([^;]*?)\s*(?:;|$)/;
        push @bytes, map { /^\$([0-9a-f]{2})$/i ? hex( $1 ) : die "gfxgen.pl: bad db value '$_'\n" }
            split( /\s*,\s*/, $1 );
    }
    close( $out );
    $? == 0 or die "gfxgen.pl failed ($?): @cmd\n";
    return \@bytes;
}

# datagen's ASCII rows for a state grid: PIXELS (set = foreground) and MASK
# (set = transparent).  A pixel is clear if it is '..' and set otherwise, as
# on ZX; the set pixels are written '##', '#.' or '.#' by column (games use
# all three)
my @set = ( '##', '#.', '.#' );
sub ascii {
    my $grid = shift;
    my ( @pix, @msk );
    foreach my $row ( @$grid ) {
        push @pix, join( '', map { $row->[$_] eq 'F' ? $set[ $_ % 3 ] : '..' } 0 .. $#$row );
        push @msk, join( '', map { $row->[$_] eq 'T' ? $set[ $_ % 3 ] : '..' } 0 .. $#$row );
    }
    return ( \@pix, \@msk );
}

# pen and transparency grids for RAGE::CPCGfx from a state grid
sub pen_grids {
    my $grid = shift;
    my ( @pen, @transp );
    foreach my $y ( 0 .. $#$grid ) {
        foreach my $x ( 0 .. $#{ $grid->[$y] } ) {
            my $s = $grid->[$y][$x];
            $transp[$y][$x] = ( $s eq 'T' ) ? 1 : 0;
            $pen[$y][$x] = ( $s =~ /^\d+$/ ) ? $s : ( $s eq 'F' ) ? 1 : 0;
        }
    }
    return ( \@pen, \@transp );
}

# a grid of $w x $h pixels of one kind of art, from @states (clear, set, ...)
sub art {
    my ( $kind, $w, $h, $seed, @states ) = @_;
    srand( $seed );
    my @g;
    foreach my $y ( 0 .. $h - 1 ) {
        foreach my $x ( 0 .. $w - 1 ) {
            my $s;
            if    ( $kind eq 'clear' )  { $s = $states[0] }
            elsif ( $kind eq 'set' )    { $s = $states[1] }
            elsif ( $kind eq 'transp' ) { $s = $states[-1] }
            elsif ( $kind eq 'check' )  { $s = $states[ ( $x + $y ) % @states ] }
            elsif ( $kind eq 'blocks' ) { $s = $states[ ( int( $x / 2 ) + int( $y / 2 ) ) % @states ] }
            elsif ( $kind eq 'dot' )    { $s = ( $y == 0 and $x == $seed ) ? $states[1] : $states[0] }
            else                        { $s = $states[ int( rand( scalar( @states ) ) ) ] }
            $g[$y][$x] = $s;
        }
    }
    return \@g;
}

# the pieces of art for one case: [ name, grid ]
sub art_list {
    my ( $w, $h, @states ) = @_;
    my @list = map { [ $_, art( $_, $w, $h, 1, @states ) ] } qw( clear set check blocks );
    push @list, [ 'transp', art( 'transp', $w, $h, 1, @states ) ] if $states[-1] eq 'T';
    push @list, map { [ "dot$_", art( 'dot', $w, $h, $_, @states ) ] } 0 .. 7;
    push @list, map { [ "random$_", art( 'random', $w, $h, $_, @states ) ] } 1 .. 3;
    return @list;
}

sub vstack { return [ map { @$_ } @_ ] }
sub hstack {
    my @g = @_;
    return [ map { my $y = $_; [ map { @{ $_->[$y] } } @g ] } 0 .. $#{ $g[0] } ];
}

# names of the pieces whose bytes differ from their slice of $ref.  Vertical
# stack: the slices follow each other.  Side by side: $ref starts with $pre
# bytes, which each piece's bytes also start with, then come the pieces'
# bodies one after another.
sub mismatches {
    my ( $names, $ours, $ref, $pre ) = @_;
    my @bad;
    my $pos = 0;
    if ( $pre ) {
        $pos = $pre;
        foreach my $i ( 0 .. $#$ours ) {
            push @bad, "$names->[$i] (pre-rows)"
                if join( ',', @{ $ours->[$i] }[ 0 .. $pre - 1 ] ) ne join( ',', @$ref[ 0 .. $pre - 1 ] );
        }
    }
    foreach my $i ( 0 .. $#$ours ) {
        my @body = @{ $ours->[$i] }[ $pre .. $#{ $ours->[$i] } ];
        my $end = $pos + @body - 1;
        push @bad, $names->[$i] if $end > $#$ref or join( ',', @body ) ne join( ',', @$ref[ $pos .. $end ] );
        $pos = $end + 1;
    }
    push @bad, sprintf( 'length: ours %d, gfxgen.pl %d', $pos, scalar( @$ref ) ) if $pos != @$ref;
    return \@bad;
}

# sizes in cells: cols x rows
my @sizes = ( [ 1, 1 ], [ 2, 1 ], [ 1, 2 ], [ 2, 2 ], [ 3, 2 ], [ 4, 3 ] );

my $be = RAGE::AssetBackend::CPCMode1->new( mode => 1 );
is( $be->bytes_per_cell(), 16, 'T-cpcgfx-01: mode 1 cell = 16 bytes' );

# -btile: 2-colour btiles through the mode 1 backend; a btile's frames are
# stacked vertically in its PIXELS, like the pieces
foreach my $size ( @sizes ) {
    my ( $cols, $rows ) = @$size;
    foreach my $frames ( 1, 2 ) {
        next if $frames == 2 and $cols * $rows > 4;
        my @arts = art_list( 8 * $cols, 8 * $rows * $frames, 'B', 'F' );
        my ( @ours, $badsize );
        foreach my $a ( @arts ) {
            my ( $pix ) = ascii( $a->[1] );
            my $cells = $be->btile_cell_bytes( { rows => $rows, cols => $cols, frames => $frames, pixels => $pix } );
            $badsize++ if @$cells != $rows * $cols * $frames or grep { @$_ != 16 } @$cells;
            push @ours, [ map { @$_ } @$cells ];
        }
        my $stack = vstack( map { $_->[1] } @arts );
        my $ref = gfxgen( write_png( $stack ), 0, 0, 8 * $cols, scalar( @$stack ), '-g', 'tile', '--mode', 1 );
        ok( !$badsize, "T-cpcgfx-01-btile: ${cols}x$rows cells, $frames frame(s): one 16-byte array per cell" );
        is_deeply( mismatches( [ map { $_->[0] } @arts ], \@ours, $ref, 0 ), [],
            "T-cpcgfx-01-btile: ${cols}x$rows cells, $frames frame(s): same bytes as gfxgen.pl -g tile" );
    }
}

# -sprite: masked sprites through the mode 1 backend, frame by frame;
# -sprite-imask: the same in CPC_MODE 1_IMASK, graph-only (#399)
foreach my $kind ( [ 'sprite', $be, 'sprite_mask', 2 ],
                   [ 'sprite-imask', RAGE::AssetBackend::CPCMode1->new( mode => 1, cpc_mode => '1_IMASK' ), 'sprite_imask', 1 ] ) {
my ( $id, $bk, $gtype, $bpl ) = @$kind;   # $bpl: bytes a line, graph (+ mask)
foreach my $size ( @sizes ) {
    my ( $cols, $rows ) = @$size;
    foreach my $frames ( 1, 3 ) {
        next if $frames == 3 and $cols * $rows > 4;
        my @arts = art_list( 8 * $cols, 8 * $rows * $frames, 'B', 'F', 'T' );
        my ( @data, $badoff );
        my $pre = 8 * $bpl;
        my $frame_bytes = $pre + 2 * $cols * ( $rows + 1 ) * 8 * $bpl;   # pre-rows + 2 mode 1 columns per cell
        foreach my $a ( @arts ) {
            my ( $pix, $msk ) = ascii( $a->[1] );
            my ( $data, $offsets ) = $bk->sprite_frame_data(
                { rows => $rows, cols => $cols, frames => $frames, pixels => $pix, mask => $msk } );
            push @data, $data;
            $badoff++ if join( ',', @$offsets ) ne join( ',', map { $_ * $frame_bytes + $pre } 0 .. $frames - 1 );
        }
        ok( !$badoff, "T-cpcgfx-01-$id: ${cols}x$rows cells, $frames frame(s): frame f at f x $frame_bytes + $pre" );
        my $png = write_png( hstack( map { $_->[1] } @arts ) );
        my @bad;
        foreach my $f ( 0 .. $frames - 1 ) {
            my $ref = gfxgen( $png, 0, 8 * $rows * $f, 8 * $cols * @arts, 8 * $rows,
                '-g', $gtype, '--extra-top-rows', '--extra-bottom-row', '--mode', 1 );
            my @ours = map { [ @$_[ $f * $frame_bytes .. ( $f + 1 ) * $frame_bytes - 1 ] ] } @data;
            push @bad, map { "frame $f: $_" } @{ mismatches( [ map { $_->[0] } @arts ], \@ours, $ref, $pre ) };
        }
        is_deeply( \@bad, [], "T-cpcgfx-01-$id: ${cols}x$rows cells, $frames frame(s): same bytes as gfxgen.pl -g $gtype" );
    }
}
}

# -load, -imask, -mode0: RAGE::CPCGfx directly, and the backend in mode 0
my $be0 = RAGE::AssetBackend::CPCMode1->new( mode => 0 );
my $be0i = RAGE::AssetBackend::CPCMode1->new( mode => 0, cpc_mode => '0_IMASK' );
is( $be0->bytes_per_cell(), 32, 'T-cpcgfx-01-mode0: mode 0 cell = 32 bytes' );
foreach my $size ( [ 1, 1 ], [ 2, 2 ], [ 3, 1 ] ) {
    my ( $cols, $rows ) = @$size;
    my @arts  = art_list( 8 * $cols, 8 * $rows, 'B', 'F', 'T' );
    my @names = map { $_->[0] } @arts;
    my $hpng  = write_png( hstack( map { $_->[1] } @arts ) );
    my @region = ( 0, 0, 8 * $cols * @arts, 8 * $rows );

    # sprite_load: the art without transparency (gfxgen.pl's sprite_load reads
    # mask-coloured pixels as pen 0)
    my @bad;
    foreach my $top ( 0, 1 ) {
        foreach my $bottom ( 0, 1 ) {
            my @ours = map {
                my ( $pen ) = pen_grids( $_->[1] );
                my $none = [ map { [ ( 0 ) x ( 8 * $cols ) ] } 1 .. 8 * $rows ];
                RAGE::CPCGfx::sprite_frame_bytes( $pen, $none, $cols, $rows, 1,
                    mask => 0, extra_top => $top, extra_bottom => $bottom );
            } @arts;
            my $ref = gfxgen( $hpng, @region, '-g', 'sprite_load', '--mode', 1,
                ( $top ? '--extra-top-rows' : () ), ( $bottom ? '--extra-bottom-row' : () ) );
            push @bad, map { "top=$top bottom=$bottom: $_" } @{ mismatches( \@names, \@ours, $ref, $top ? 8 : 0 ) };
        }
    }
    is_deeply( \@bad, [], "T-cpcgfx-01-load: ${cols}x$rows cells: same bytes as gfxgen.pl -g sprite_load, with and without each padding" );

    my @ours = map {
        my ( $pen, $transp ) = pen_grids( $_->[1] );
        RAGE::CPCGfx::sprite_frame_bytes( $pen, $transp, $cols, $rows, 1, mask => 0, extra_top => 1, extra_bottom => 1 );
    } @arts;
    my $ref = gfxgen( $hpng, @region, '-g', 'sprite_imask', '--mode', 1, '--extra-top-rows', '--extra-bottom-row' );
    is_deeply( mismatches( \@names, \@ours, $ref, 8 ), [], "T-cpcgfx-01-imask: ${cols}x$rows cells: same bytes as gfxgen.pl -g sprite_imask" );

    @ours = map {
        my ( $pix, $msk ) = ascii( $_->[1] );
        ( $be0->sprite_frame_data( { rows => $rows, cols => $cols, frames => 1, pixels => $pix, mask => $msk } ) )[0];
    } @arts;
    $ref = gfxgen( $hpng, @region, '-g', 'sprite_mask', '--mode', 0, '--extra-top-rows', '--extra-bottom-row' );
    is_deeply( mismatches( \@names, \@ours, $ref, 16 ), [], "T-cpcgfx-01-mode0: ${cols}x$rows cells: masked sprite, same bytes as gfxgen.pl --mode 0" );

    @ours = map {
        my ( $pix, $msk ) = ascii( $_->[1] );
        ( $be0i->sprite_frame_data( { rows => $rows, cols => $cols, frames => 1, pixels => $pix, mask => $msk } ) )[0];
    } @arts;
    $ref = gfxgen( $hpng, @region, '-g', 'sprite_imask', '--mode', 0, '--extra-top-rows', '--extra-bottom-row' );
    is_deeply( mismatches( \@names, \@ours, $ref, 8 ), [], "T-cpcgfx-01-mode0-imask: ${cols}x$rows cells: graph-only sprite, same bytes as gfxgen.pl -g sprite_imask --mode 0" );

    @arts  = art_list( 8 * $cols, 8 * $rows, 'B', 'F' );
    my $stack = vstack( map { $_->[1] } @arts );
    @ours = map {
        my ( $pix ) = ascii( $_->[1] );
        [ map { @$_ } @{ $be0->btile_cell_bytes( { rows => $rows, cols => $cols, frames => 1, pixels => $pix } ) } ];
    } @arts;
    $ref = gfxgen( write_png( $stack ), 0, 0, 8 * $cols, scalar( @$stack ), '-g', 'tile', '--mode', 0 );
    is_deeply( mismatches( [ map { $_->[0] } @arts ], \@ours, $ref, 0 ), [], "T-cpcgfx-01-mode0: ${cols}x$rows cells: tile, same bytes as gfxgen.pl --mode 0" );
}

# -multi: pens 0-3 (mode 1) and 0-15 (mode 0).  gfxgen.pl --multicolor gives
# pen 0 to the background colour and the other pens in order of first
# appearance, row by row over the whole image, so the stack is renumbered that
# way before RAGE1 packs its pieces.
sub first_appearance {
    my $grid = shift;
    my %new = ( 0 => 0 );
    my $next = 1;
    foreach my $s ( map { @$_ } @$grid ) {
        $new{$s} //= $next++ if $s =~ /^\d+$/;
    }
    return [ map { [ map { /^\d+$/ ? $new{$_} : $_ } @$_ ] } @$grid ];
}
foreach my $mode ( 1, 0 ) {
    my @pens = ( 0 .. ( $mode == 1 ? 3 : 15 ) );
    foreach my $size ( [ 1, 1 ], [ 2, 2 ], [ 3, 1 ] ) {
        my ( $cols, $rows ) = @$size;
        my ( $w, $h ) = ( 8 * $cols, 8 * $rows );

        # masked sprites, side by side: pens only, pens and transparency, and
        # one piece in the highest pen
        my @arts = ( art_list( $w, $h, @pens ), art_list( $w, $h, @pens, 'T' ),
            [ 'only-max-pen', art( 'set', $w, $h, 1, 0, $pens[-1] ) ] );
        my $stack = first_appearance( hstack( map { $_->[1] } @arts ) );
        my @ours = map {
            my $i = $_;
            my $piece = [ map { [ @$_[ $i * $w .. ( $i + 1 ) * $w - 1 ] ] } @$stack ];
            my ( $pen, $transp ) = pen_grids( $piece );
            RAGE::CPCGfx::sprite_frame_bytes( $pen, $transp, $cols, $rows, $mode, mask => 1, extra_top => 1, extra_bottom => 1 );
        } 0 .. $#arts;
        my $ref = gfxgen( write_png( $stack ), 0, 0, $w * @arts, $h, '-g', 'sprite_mask', '--mode', $mode,
            '--multicolor', '--extra-top-rows', '--extra-bottom-row' );
        is_deeply( mismatches( [ map { $_->[0] } @arts ], \@ours, $ref, 16 ), [],
            "T-cpcgfx-01-multi: mode $mode, ${cols}x$rows cells, pens 0-$pens[-1]: masked sprite, same bytes as gfxgen.pl --multicolor" );

        # tiles, stacked vertically (no transparency)
        @arts = ( art_list( $w, $h, @pens ), [ 'only-max-pen', art( 'set', $w, $h, 1, 0, $pens[-1] ) ] );
        $stack = first_appearance( vstack( map { $_->[1] } @arts ) );
        @ours = map {
            my ( $pen, $transp ) = pen_grids( [ @$stack[ $_ * $h .. ( $_ + 1 ) * $h - 1 ] ] );
            RAGE::CPCGfx::tile_bytes( $pen, $transp, $cols, $rows, $mode );
        } 0 .. $#arts;
        $ref = gfxgen( write_png( $stack ), 0, 0, $w, scalar( @$stack ), '-g', 'tile', '--mode', $mode, '--multicolor' );
        is_deeply( mismatches( [ map { $_->[0] } @arts ], \@ours, $ref, 0 ), [],
            "T-cpcgfx-01-multi: mode $mode, ${cols}x$rows cells, pens 0-$pens[-1]: tile, same bytes as gfxgen.pl --multicolor" );
    }
}

# -m0-pens: a mode 0 tile whose first line holds pens 1-8, the rest pen 0,
# against the gate array's order worked out by hand (pixel 0 pen bits 0-3 at
# bits 7, 3, 5, 1; pixel 1 at 6, 2, 4, 0), as JSP's
# tests/cpc/gfxgen_mode0_test.pl: pens 1|2 = 0x84, 3|4 = 0x98, 5|6 = 0xB4,
# 7|8 = 0xA9, on line 0 of byte columns 0-3; and against gfxgen.pl
{
    my $grid = [ [ 1 .. 8 ], map { [ ( 0 ) x 8 ] } 1 .. 7 ];
    my ( $pen, $transp ) = pen_grids( $grid );
    my $ours = RAGE::CPCGfx::tile_bytes( $pen, $transp, 1, 1, 0 );
    my @want = ( 0 ) x 32;
    @want[ 0, 8, 16, 24 ] = ( 0x84, 0x98, 0xB4, 0xA9 );
    is_deeply( $ours, \@want, 'T-cpcgfx-01-m0-pens: mode 0 tile, pens 1-8 on one line: the gate array order' );
    my $ref = gfxgen( write_png( $grid ), 0, 0, 8, 8, '-g', 'tile', '--mode', 0, '--multicolor' );
    is_deeply( $ours, $ref, 'T-cpcgfx-01-m0-pens: mode 0 tile, pens 1-8 on one line: same bytes as gfxgen.pl --multicolor' );
}

done_testing();
