#!/usr/bin/env perl
# T-png-01: lib/RAGE/PNGFileUtils.pm (doc/testing/TEST-PLAN.md §5.2):
# attribute and pixel extraction, mono and colour cells, sprite masks, and
# the PNG_HMIRROR / PNG_VMIRROR / PNG_ROTATE transforms.
#
# Inputs:
#  - fixtures/png/test.png: a copy of misc/experiments/test.png, the image of
#    the old experiment misc/experiments/test_attr_extract.pl (whose one call
#    is repeated below; both were in tests/ until task 10 moved them).  It is
#    80x96 pixels, black and grey (C5C7C5, mapped to the ZX white C0C0C0);
#    which cells are all black was read from the image (grid below).
#  - a synthetic PNG drawn here with GD, cell by cell, so every expected
#    value follows from how it was drawn.
#
# A cell's attribute + bitmap are checked by rendering them: each pixel must
# show the ZX colour it had in the image (bit set = INK, clear = PAPER).  That
# is the format's contract, and it holds whichever of two colours becomes INK.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/../../lib";
use File::Temp qw( tempdir );
use GD;
use Test::More;

require RAGE::PNGFileUtils;

my $tmp      = tempdir( CLEANUP => 1 );
my $test_png = "$FindBin::Bin/fixtures/png/test.png";

my %name_of = (
    '000000' => 'BLACK', '0000C0' => 'BLUE', 'C00000' => 'RED', 'C000C0' => 'MAGENTA',
    '00C000' => 'GREEN', '00C0C0' => 'CYAN', 'C0C000' => 'YELLOW', 'C0C0C0' => 'WHITE',
    '0000FF' => 'BLUE', 'FF0000' => 'RED', 'FF00FF' => 'MAGENTA', '00FF00' => 'GREEN',
    '00FFFF' => 'CYAN', 'FFFF00' => 'YELLOW', 'FFFFFF' => 'WHITE',
);

# checks that attr text + 8 bytes render the (palette-mapped) cell at x,y of $png
sub renders_as {
    my ( $png, $x, $y, $attr, $bytes, $what ) = @_;
    my ( $ink )   = $attr =~ /INK_(\w+)/;
    my ( $paper ) = $attr =~ /PAPER_(\w+)/;
    my @wrong;
    my $any_bright = 0;
    foreach my $r ( 0 .. 7 ) {
        foreach my $c ( 0 .. 7 ) {
            my $pixel = $png->[ $y + $r ][ $x + $c ];
            $any_bright = 1 if $pixel =~ /FF/;
            my $shown = ( $bytes->[ $r ] >> ( 7 - $c ) ) & 1 ? $ink : $paper;
            push @wrong, "$r,$c" if $shown ne ( $name_of{ $pixel } // "?$pixel" );
        }
    }
    is( join( ' ', @wrong ), '', "$what: attribute and bitmap render the cell's colours" );
    is( ( $attr =~ /\| BRIGHT$/ ? 1 : 0 ), $any_bright, "$what: BRIGHT set iff a bright colour is present" );
}

######## test.png

my $png = load_png_file( $test_png );
ok( defined( $png ), 'test.png loads' );
is( png_get_width_pixels( $png ), 80, 'test.png: 80 pixels wide' );
is( png_get_height_pixels( $png ), 96, 'test.png: 96 pixels high' );
is( png_get_width_cells( $png ), 10, 'test.png: 10 cells wide' );
is( png_get_height_cells( $png ), 12, 'test.png: 12 cells high' );
is( load_png_file( $test_png ), $png, 'a second load returns the cached data' );

# the call of misc/experiments/test_attr_extract.pl: cell (row 8, col 5) is all black
is_deeply( pick_pixel_data_by_color_from_png( $png, 5 * 8, 8 * 8, 8, 8, '000000', 0, 0 ), [ ( '#' x 16 ) x 8 ],
    'test_attr_extract.pl call: an all-black cell picked by black is all set' );

map_png_colors_to_zx_colors( $png );
my %colours = map { $_ => 1 } map { @$_ } @$png;
is_deeply( [ sort keys %colours ], [ '000000', 'C0C0C0' ], 'test.png maps to ZX black and white only' );

# W = cell has grey pixels, K = all black (read from the image)
my @grid = qw( WWKWWWWWWW WWWWWWWWWW WWWWWWWWWW WWWWWWWWWW WWWWWWWWWW WWWWWWWWWW WWWWWWWWWW
               WWWWWWWWWK WWWWWKKKKK WWWWWKKKKK WWWWWKKKKK WWWKKKKKKK );
my %attr_of = ( W => 'INK_WHITE | PAPER_BLACK', K => 'INK_BLACK | PAPER_BLACK' );
is_deeply( attr_data_from_png( $png, 0, 0, 80, 96 ), [ map { @attr_of{ split // } } @grid ],
    'test.png: attributes of all 120 cells, left to right, top to bottom' );

# bitmaps: a bit is set iff the pixel is not black (GD read, independent of the module)
my $gd = GD::Image->newFromPng( $test_png, 1 ) or die "GD: $test_png";
my $cells = png_get_all_cell_data( $png );
is( scalar( @$cells ), 12, 'png_get_all_cell_data: 12 rows' );
my @wrong;
foreach my $r ( 0 .. 11 ) {
    foreach my $c ( 0 .. 9 ) {
        my @expected = map {
            my $y = 8 * $r + $_;
            my $byte = 0;
            $byte = ( $byte << 1 ) | ( ( join( '', $gd->rgb( $gd->getPixel( 8 * $c + $_, $y ) ) ) eq '000' ) ? 0 : 1 ) for 0 .. 7;
            $byte;
        } 0 .. 7;
        my $cell = $cells->[ $r ][ $c ];
        my $attr = substr( $grid[ $r ], $c, 1 ) eq 'W' ? 7 : 0;
        push @wrong, "$r,$c" unless "@{ $cell->{'bytes'} } $cell->{'attr'}" eq "@expected $attr"
            and $cell->{'hexdump'} eq join( '', map { sprintf( '%02X', $_ ) } @expected, $attr );
    }
}
is( "@wrong", '', 'test.png: bytes, attr and hexdump of every cell' );

######## synthetic PNG: 6 x 2 cells, drawn cell by cell

my %draw = (
    # [ row, col ] => sub( x, y ) returning the colour of pixel x,y of the cell
    '0,0' => sub { $_[1] < 3 ? 'C00000' : '0000C0' },                 # red rows 0-2 on blue
    '0,1' => sub { ( $_[0] + $_[1] ) % 2 ? '000000' : 'FF0000' },     # bright red checkerboard on black
    '0,2' => sub { '00C000' },                                        # mono green
    '0,3' => sub { '000000' },                                        # all black
    '0,4' => sub { $_[0] < 4 ? 'D01818' : '000000' },                 # off-palette red, left half
    '0,5' => sub { my $i = 8 * $_[1] + $_[0]; $i < 40 ? '0000C0' : $i < 56 ? 'C00000' : '00C000' },  # 40/16/8
    '1,0' => sub { $_[0] <= $_[1] ? 'C0C0C0' : 'C00000' },            # sprite: white lower-left, red mask
    '1,1' => sub { $_[0] < 4 ? '00C0C0' : 'C0C000' },                 # 32 cyan / 32 yellow
    '1,3' => sub { 'C000C0' },                                        # mono magenta
    '1,4' => sub { 'C0C000' },                                        # mono yellow
);
my $img = GD::Image->new( 48, 16, 1 );
foreach my $y ( 0 .. 15 ) {
    foreach my $x ( 0 .. 47 ) {
        my $f = $draw{ int( $y / 8 ) . ',' . int( $x / 8 ) } // sub { '000000' };
        my ( $r, $g, $b ) = map { hex } ( $f->( $x % 8, $y % 8 ) =~ /(..)(..)(..)/ );
        $img->setPixel( $x, $y, $img->colorResolve( $r, $g, $b ) );
    }
}
open( my $fh, '>', "$tmp/synth.png" ) or die "$tmp/synth.png: $!";
binmode( $fh );
print $fh $img->png;
close( $fh );

my $syn = load_png_file( "$tmp/synth.png" );
map_png_colors_to_zx_colors( $syn );
is( $syn->[0][32], 'C00000', 'off-palette D01818 maps to the nearest ZX colour, red C00000' );

my %expected_attr = (
    '0,1' => [ 'INK_RED | PAPER_BLACK | BRIGHT', 2 + 64, [ ( 0xAA, 0x55 ) x 4 ] ],
    '0,2' => [ 'INK_GREEN | PAPER_BLACK', 4, [ ( 0xFF ) x 8 ] ],
    '0,3' => [ 'INK_BLACK | PAPER_BLACK', 0, [ ( 0x00 ) x 8 ] ],
    '0,4' => [ 'INK_RED | PAPER_BLACK', 2, [ ( 0xF0 ) x 8 ] ],
);
foreach my $cell ( sort keys %expected_attr ) {
    my ( $r, $c ) = split( /,/, $cell );
    my ( $text, $value, $bytes ) = @{ $expected_attr{ $cell } };
    my $attrs = attr_data_from_png( $syn, 8 * $c, 8 * $r, 8, 8 );
    is_deeply( $attrs, [ $text ], "cell $cell: attribute '$text' (black is preferred as PAPER)" );
    is( numeric_attr_value( $text ), $value, "cell $cell: numeric value $value" );
    my $data = png_get_cell_data_at( $syn, $r, $c );
    is_deeply( [ $data->{'bytes'}, $data->{'attr'} ], [ $bytes, $value ], "cell $cell: bytes and attr" );
}

# rendering (in cells 0,0 and 1,1, without black, either colour may be INK)
foreach my $cell ( '0,0', '0,1', '0,2', '0,3', '0,4', '1,1' ) {
    my ( $r, $c ) = split( /,/, $cell );
    my $p = png_to_pixels_and_attrs( $syn, 8 * $c, 8 * $r, 8, 8 );
    my @bytes = map { compile_pixel_line( $_ ) } @{ $p->{'pixels'} };
    renders_as( $syn, 8 * $c, 8 * $r, $p->{'attrs'}[0], \@bytes, "cell $cell" );
}
# two non-black colours with equal counts (D-40, #181): the colours were
# sorted by count with no tie-break, so their order followed the hash order,
# and the bitmap and the attribute were chosen by two separate calls: the
# cell could render with INK and PAPER swapped, differently on each build.
# Now equal counts are ordered by colour value and the pair is chosen once.
# The tries run in fresh perls with fixed seeds and deterministic key order,
# so the result does not depend on the environment (the old sort gave 5+4+3+7
# inversions of the cyan/yellow cell for seeds 0-3 on Perl 5.44)
{
    my $child = <<'CHILD';
use strict; use warnings;
require RAGE::PNGFileUtils;
my %name = ( 'C00000' => 'RED', '0000C0' => 'BLUE', '00C0C0' => 'CYAN', 'C0C000' => 'YELLOW' );
my $inverted = 0;
my @results;
foreach my $pair ( [ 'C00000', '0000C0' ], [ '00C0C0', 'C0C000' ] ) {
    my $p = [ map { [ map { $_ < 4 ? $pair->[0] : $pair->[1] } 0 .. 7 ] } 0 .. 7 ];
    my %seen;
    foreach ( 1 .. 10 ) {
        my $d = png_to_pixels_and_attrs( $p, 0, 0, 8, 8 );
        my ( $ink ) = $d->{'attrs'}[0] =~ /INK_(\w+)/;
        $inverted++ if $ink ne $name{ substr( $d->{'pixels'}[0], 0, 2 ) eq '##' ? $pair->[0] : $pair->[1] };
        $seen{ join( ',', @{ $d->{'pixels'} } ) . " $d->{'attrs'}[0]" }++;
    }
    push @results, join( ' / ', sort keys %seen );
}
print join( ';', $inverted, @results ), "\n";
CHILD
    my ( $inverted, %results ) = ( 0 );
    foreach my $seed ( 0 .. 3 ) {
        local $ENV{PERL_HASH_SEED} = $seed;
        local $ENV{PERL_PERTURB_KEYS} = 2;
        open( my $fh, '-|', $^X, "-I$FindBin::Bin/../../lib", '-e', $child ) or die "fork: $!";
        my $out = <$fh> // '';
        close( $fh );
        chomp( $out );
        like( $out, qr/^\d+;[^;]+;[^;]+$/, "tie cells: child perl with PERL_HASH_SEED=$seed runs" );
        my ( $inv, @res ) = split( /;/, $out );
        $inverted += $inv // 0;
        $results{ join( ';', @res ) }++;
    }
    is( $inverted, 0, 'tie cells (32 red / 32 blue, 32 cyan / 32 yellow): render right in 10 tries for each of seeds 0-3' );
    my ( $right, $left ) = map { join( ',', ( $_ ) x 8 ) } ( ( '..' x 4 ) . ( '##' x 4 ), ( '##' x 4 ) . ( '..' x 4 ) );
    is_deeply( [ keys %results ], [ "$right INK_BLUE | PAPER_RED;$left INK_CYAN | PAPER_YELLOW" ],
        'tie cells: the same bitmap and attribute in every try and for seeds 0-3 (the lower colour value is INK)' );
}

# palette mapping of colours at the same distance from several ZX colours (a
# component of 0x60 is halfway between 0x00 and 0xC0): the same for any hash
# seed (D-02, #217: the nearest colour was the first of the tie in hash order)
{
    my %results;
    foreach my $seed ( 0 .. 5 ) {
        local $ENV{PERL_HASH_SEED} = $seed;
        local $ENV{PERL_PERTURB_KEYS} = 2;
        open( my $fh, '-|', $^X, "-I$FindBin::Bin/../../lib", '-MRAGE::PNGFileUtils', '-e',
            'print join( " ", map { zx_colors_best_fit( $_ ) } qw( 600000 606060 006000 000060 ) ), "\n"' ) or die "fork: $!";
        my $out = <$fh> // '';
        close( $fh );
        like( $out, qr/^(\w{6} ){3}\w{6}$/, "best fit ties: child perl with PERL_HASH_SEED=$seed runs" );
        $results{ $out }++;
    }
    is( scalar( keys %results ), 1, 'best fit ties: the same ZX colours for hash seeds 0-5' );
}
like( attr_data_from_png( $syn, 0, 0, 8, 8 )->[0], qr/^INK_(BLUE \| PAPER_RED|RED \| PAPER_BLUE)$/, 'cell 0,0: blue and red' );

# a region of several cells: pixel lines join the cells of a cell row; attributes left-right, top-bottom
my $p = png_to_pixels_and_attrs( $syn, 8, 0, 16, 16 );
is( scalar( @{ $p->{'pixels'} } ), 16, 'region 2x2 cells: 16 pixel lines' );
is( $p->{'pixels'}[0], ( '##..' x 4 ) . ( '##' x 8 ), 'region: line 0 is cell 0,1 row 0 then cell 0,2 row 0' );
like( $p->{'pixels'}[9], qr/^((##){4}(\.\.){4}|(\.\.){4}(##){4})(\.\.){8}$/, 'region: line 9 is cell 1,1 row 1 then cell 1,2 row 1' );
is( scalar( @{ $p->{'attrs'} } ), 4, 'region: 4 attributes' );
is_deeply( [ @{ $p->{'attrs'} }[ 0, 1, 3 ] ], [ 'INK_RED | PAPER_BLACK | BRIGHT', 'INK_GREEN | PAPER_BLACK', 'INK_BLACK | PAPER_BLACK' ],
    'region: attributes in cell order' );
# mirrored attributes, on cells 0,3 0,4 / 1,3 1,4 (four different attributes, no tie cell)
my @k_r_m_y = ( 'INK_BLACK | PAPER_BLACK', 'INK_RED | PAPER_BLACK', 'INK_MAGENTA | PAPER_BLACK', 'INK_YELLOW | PAPER_BLACK' );
is_deeply( attr_data_from_png( $syn, 24, 0, 16, 16 ), \@k_r_m_y, 'region 0,3-1,4: attributes in cell order' );
# D-41 (#182): the mirrors keep the row-major order (hmirror reverses the
# columns of each row, vmirror the rows), as png_hmirror/png_vmirror do
is_deeply( attr_data_from_png( $syn, 24, 0, 16, 16, 1, 0 ), [ @k_r_m_y[ 1, 0, 3, 2 ] ], 'attributes, hmirror' );
is_deeply( attr_data_from_png( $syn, 24, 0, 16, 16, 0, 1 ), [ @k_r_m_y[ 2, 3, 0, 1 ] ], 'attributes, vmirror' );
is_deeply( attr_data_from_png( $syn, 24, 0, 16, 16, 1, 1 ), [ @k_r_m_y[ 3, 2, 1, 0 ] ], 'attributes, hmirror and vmirror' );

# more than 2 colours: the two most frequent are kept, the third is reported
{
    my @warnings;
    local $SIG{__WARN__} = sub { push @warnings, @_ };
    my $col = extract_colors_from_cell( $syn, 40, 0 );
    is( scalar( @warnings ), 1, '3 colours: one warning' );
    is_deeply( [ sort values %$col ], [ '0000C0', 'C00000' ], '3 colours: blue (40) and red (16) kept' );
    like( $warnings[0] // '', qr/#00C000 \(GREEN\)\s+detected but ignored/, '3 colours: green (8) reported as ignored' );
}

# sprite data and mask by colour (datagen PNG_DATA FGCOLOR / PNG_MASK MASKCOLOR, HMIRROR, VMIRROR)
my @white = map { ( '##' x ( $_ + 1 ) ) . ( '..' x ( 7 - $_ ) ) } 0 .. 7;    # x <= y
my @mask  = map { ( '..' x ( $_ + 1 ) ) . ( '##' x ( 7 - $_ ) ) } 0 .. 7;    # x > y
is_deeply( pick_pixel_data_by_color_from_png( $syn, 0, 8, 8, 8, 'C0C0C0', 0, 0 ), \@white, 'sprite pixels by colour' );
is_deeply( pick_pixel_data_by_color_from_png( $syn, 0, 8, 8, 8, 'C00000', 0, 0 ), \@mask, 'sprite mask by colour' );
is_deeply( pick_pixel_data_by_color_from_png( $syn, 0, 8, 8, 8, 'C0C0C0', 1, 0 ), [ map { scalar reverse } @white ], 'sprite pixels, hmirror' );
is_deeply( pick_pixel_data_by_color_from_png( $syn, 0, 8, 8, 8, 'C00000', 0, 1 ), [ reverse @mask ], 'sprite mask, vmirror' );
is_deeply( pick_pixel_data_by_color_from_png( $syn, 0, 8, 8, 8, 'C0C0C0', 1, 1 ), [ reverse map { scalar reverse } @white ], 'sprite pixels, both mirrors' );
is_deeply( pick_pixel_data_by_color_from_png( $syn, 0, 0, 16, 2, 'C00000', 0, 0 ), [ ( '##' x 8 ) . ( '..' x 8 ), ( '##' x 8 ) . ( '..' x 8 ) ],
    'pixels by colour over two cells' );
is_deeply( pick_pixel_data_by_background_from_png( $syn, 0, 8, 8, 8, 'C00000', 0, 0 ), \@white, 'pixels by background' );
is_deeply( pick_pixel_data_by_background_from_png( $syn, 0, 8, 8, 8, 'C00000', 1, 1 ), [ reverse map { scalar reverse } @white ],
    'pixels by background, both mirrors' );
is_deeply( [ compile_pixel_line( '##' . '..' x 7 . '..' x 7 . '##' . '##..' x 4 ) ], [ 0x80, 0x01, 0xAA ], 'compile_pixel_line' );
is( numeric_attr_value( 'INK_WHITE | PAPER_BLUE | BRIGHT' ), 7 + 8 + 64, 'numeric_attr_value: ink + paper + bright' );

######## transparent pixels (#547): black, whatever colour they have under the
# transparency; the partly transparent ones have their own colour

{
    # 4 pixels: transparent, black, orange and red, the colour under the transparency of the first
    my @rgb = ( [ 255, 0, 0 ], [ 0, 0, 0 ], [ 255, 128, 0 ], [ 255, 0, 0 ] );
    my $draw = sub {
        my ( $truecolor, @alpha ) = @_;
        my $img = GD::Image->new( 4, 1, $truecolor );
        $img->alphaBlending( 0 );
        $img->setPixel( $_, 0, $img->colorAllocateAlpha( @{ $rgb[ $_ ] }, $alpha[ $_ ] // 0 ) ) for 0 .. 3;
        return $img;
    };
    my %image;
    ( $image{'RGBA'} = $draw->( 1, 127 ) )->saveAlpha( 1 );
    ( $image{'RGBA, the others partly transparent'} = $draw->( 1, 127, 1, 64, 126 ) )->saveAlpha( 1 );
    $image{'palette'} = $draw->( 0, 127 );
    ( $image{'palette, transparent colour'} = $draw->( 0 ) )->transparent( 0 );
    foreach my $kind ( sort keys %image ) {
        my $file = "$tmp/transparent.$kind.png";
        open( my $fh, '>', $file ) or die "$file: $!";
        binmode( $fh );
        print $fh $image{ $kind }->png;
        close( $fh );
        is( join( ' ', @{ load_png_file( $file )->[0] } ), '000000 000000 ff8000 ff0000', "transparent pixel, $kind: black" );
    }
    # without alpha, one colour of the image is the transparent one (tRNS chunk): both red pixels
    my $rgb = $draw->( 1 );
    $rgb->transparent( $rgb->getPixel( 0, 0 ) );
    open( my $fh, '>', "$tmp/rgb.png" ) or die "$tmp/rgb.png: $!";
    binmode( $fh );
    print $fh $rgb->png;
    close( $fh );
    is( join( ' ', @{ load_png_file( "$tmp/rgb.png" )->[0] } ), '000000 000000 ff8000 000000', 'transparent colour of an RGB image: black' );
}

######## PNG_HMIRROR / PNG_VMIRROR / PNG_ROTATE (rotation is counter-clockwise, doc/design/DATAGEN.md)

my $abc = [ [qw( a b c )], [qw( d e f )] ];
is_deeply( png_hmirror( $abc ), [ [qw( c b a )], [qw( f e d )] ], 'png_hmirror by hand' );
is_deeply( png_vmirror( $abc ), [ [qw( d e f )], [qw( a b c )] ], 'png_vmirror by hand' );
is_deeply( png_rotate( $abc, 1 ), [ [qw( c f )], [qw( b e )], [qw( a d )] ], 'png_rotate 1 (90 CCW) by hand' );
is_deeply( png_rotate( $abc, 2 ), [ [qw( f e d )], [qw( c b a )] ], 'png_rotate 2 by hand' );
is_deeply( png_rotate( $abc, 3 ), [ [qw( d a )], [qw( e b )], [qw( f c )] ], 'png_rotate 3 by hand' );
is( png_rotate( $abc, 0 ), $abc, 'png_rotate 0 returns the PNG unchanged' );
ok( !eval { png_rotate( $abc, 4 ); 1 }, 'png_rotate 4: dies' );
like( $@, qr/Invalid rotation count '4'/, 'png_rotate 4: names the count' );

is_deeply( png_hmirror( png_hmirror( $png ) ), $png, 'test.png: hmirror twice is the identity' );
is_deeply( png_vmirror( png_vmirror( $png ) ), $png, 'test.png: vmirror twice is the identity' );
my $r4 = $png;
$r4 = png_rotate( $r4, 1 ) for 1 .. 4;
is_deeply( $r4, $png, 'test.png: rotate 1 four times is the identity' );
is_deeply( png_rotate( $png, 2 ), png_hmirror( png_vmirror( $png ) ), 'test.png: rotate 2 is hmirror + vmirror' );
my $rot = png_rotate( $png, 1 );
is( png_get_width_cells( $rot ) . 'x' . png_get_height_cells( $rot ), '12x10', 'test.png rotated: 12x10 cells' );
# the attribute grid of the rotated image is the rotated grid
my @rgrid = map { my $i = $_; join( '', map { substr( $grid[ $_ ], 9 - $i, 1 ) } 0 .. 11 ) } 0 .. 9;
is_deeply( attr_data_from_png( $rot, 0, 0, 96, 80 ), [ map { @attr_of{ split // } } @rgrid ], 'test.png rotated: attribute grid rotated' );

done_testing();
