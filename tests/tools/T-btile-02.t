#!/usr/bin/env perl
# T-btile-02: TILEDEF parsing and tiledef rotate/mirror in
# lib/RAGE/BTileUtils.pm (doc/testing/TEST-PLAN.md §5.2).
#
# The TILEDEF format (doc/design/MAPGEN.md, doc/design/BTILEGEN.md): one btile per line,
# "name row col width height [type] [key=value...]", cell units, zero-based;
# type is obstacle (default), item, decoration, crumb or harmful; '#' starts a comment
# and blank lines (also whitespace-only or CRLF ones) are ignored.  Expected values below are read from those
# documents and from games/mapgen/game_data/png/test-tiles.tiledef.
#
# Transforms: mirror twice and rotate four times are the identity, and each
# tiledef transform must agree with the PNG transform mapgen applies with it
# (png_rotate is 90 degrees counter-clockwise, doc/design/DATAGEN.md): the cells
# of a btile in the transformed PNG, at its transformed tiledef, are the
# transformed cells of the btile in the original PNG.
#
# tools/tiledef-mirror.pl and tools/tiledef-rotate.pl: an indented data line
# is transformed like the unindented one (#290), and the type and metadata
# after its geometry are kept (#294).

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/../../lib";
use File::Temp qw( tempdir );
use Test::More;

require RAGE::BTileUtils;

my $root = "$FindBin::Bin/../..";
my $tmp  = tempdir( CLEANUP => 1 );

# writes <name>.tiledef in the temp dir and returns the matching PNG path
sub tiledef_file {
    my ( $name, $text ) = @_;
    open( my $fh, '>', "$tmp/$name.tiledef" ) or die "$tmp/$name.tiledef: $!";
    print $fh $text;
    close( $fh );
    return "$tmp/$name.png";
}

# parses, catching die and warnings
sub parse {
    my $png = shift;
    my @warnings;
    local $SIG{__WARN__} = sub { push @warnings, @_ };
    my $t = eval { btile_read_png_tiledefs( $png ) };
    return ( $t, $@, \@warnings );
}

sub geometry {
    my $t = shift;
    return [ map { [ @$_{ qw( name default_type cell_row cell_col cell_width cell_height
        pixel_pos_x pixel_pos_y pixel_width pixel_height ) } ] } @$t ];
}

######## the tiledef of games/mapgen

is( btile_get_png_tiledef_filename( 'a/b/tiles.png' ), 'a/b/tiles.tiledef', 'tiledef file name from .png' );
is( btile_get_png_tiledef_filename( 'a/b/tiles.PNG' ), 'a/b/tiles.tiledef', 'tiledef file name from .PNG' );

my ( $t, $err ) = parse( "$root/games/mapgen/game_data/png/test-tiles.png" );
is( $err, '', 'mapgen test-tiles.tiledef parses' );
is( scalar( @$t ), 22, 'mapgen test-tiles.tiledef: 22 btiles' );
my %by_name = map { $_->{'name'} => $_ } @$t;
is_deeply( [ @{ $by_name{'desk'} }{ qw( cell_row cell_col cell_width cell_height default_type ) } ],
    [ 0, 12, 4, 3, 'obstacle' ], 'desk: row 0, col 12, 4 wide, 3 high, obstacle' );
is_deeply( [ @{ $by_name{'desk'} }{ qw( pixel_pos_x pixel_pos_y pixel_width pixel_height ) } ],
    [ 96, 0, 32, 24 ], 'desk: pixel position and size are 8 x the cell values' );
is_deeply( [ @{ $by_name{'bed'} }{ qw( cell_row cell_col cell_width cell_height default_type ) } ],
    [ 4, 0, 5, 3, 'obstacle' ], 'bed: row 4, col 0, 5 wide, 3 high' );
is( $by_name{'candy'}{'default_type'}, 'item', 'candy: item' );
is( $by_name{'spot_1'}{'default_type'}, 'decoration', 'spot_1: decoration' );
is_deeply( [ @{ $by_name{'redpill'} }{ qw( cell_row cell_col default_type ) } ], [ 4, 9, 'crumb' ], 'redpill: crumb at 4,9' );
is_deeply( $by_name{'redpill'}{'metadata'}, { type => 'RedPill' }, 'redpill: metadata type=RedPill' );
like( $by_name{'redpill'}{'png_file'}, qr{test-tiles\.png$}, 'png_file recorded' );

######## synthetic tiledefs

( $t, $err ) = parse( tiledef_file( 'syntax', <<'EOF' ) );
# a comment line

one 1 2 3 4
two	0	0	1	1	ITEM	# type is case-insensitive; trailing comment
three 5 6 1 2 decoration name=x.y gfx.frames=3 sound.fx=12
EOF
is( $err, '', 'comments, blank lines, tabs: parses' );
is_deeply( geometry( $t ), [
    [ 'one',   'obstacle',   1, 2, 3, 4, 16,  8, 24, 32 ],
    [ 'two',   'item',       0, 0, 1, 1,  0,  0,  8,  8 ],
    [ 'three', 'decoration', 5, 6, 1, 2, 48, 40,  8, 16 ],
], 'fields in file order; default type obstacle; pixel values 8 x cells' );
is( $t->[0]{'metadata'}, undef, 'no metadata: undef' );
is_deeply( $t->[2]{'metadata'}, { name => 'x.y', gfx => { frames => 3 }, sound => { fx => 12 } },
    'metadata: key=value, and section.param=value nested' );

my %bad = (
    'duplicate name'     => [ "a 0 0 1 1\nb 0 1 1 1\na 1 0 1 1\n", qr/:3: BTILE name 'a' is duplicated \(previous: line 1\)/ ],
    'row not integer'    => [ "a x 0 1 1\n", qr/:1: row must be an integer/ ],
    'column not integer' => [ "a 0 -1 1 1\n", qr/:1: column must be an integer/ ],
    'width not integer'  => [ "a 0 0 1.5 1\n", qr/:1: width must be an integer/ ],
    'height missing'     => [ "a 0 0 1\n", qr/:1: height must be an integer/ ],
    'metadata no value'  => [ "a 0 0 1 1 item flag\n", qr/:1: metadata syntax error/ ],
);
foreach my $case ( sort keys %bad ) {
    my ( $text, $re ) = @{ $bad{ $case } };
    ( my $file = $case ) =~ s/\W/_/g;
    ( $t, $err ) = parse( tiledef_file( $file, $text ) );
    like( $err, qr/\Q$tmp\/$file.tiledef\E$re/, "$case: dies with file, line and reason" );
}
( $t, $err ) = parse( "$tmp/missing.png" );
like( $err, qr/Could not open .*missing\.tiledef/, 'missing tiledef file: dies naming it' );

# D-38 (#179): only the five documented types are accepted
( $t, $err ) = parse( tiledef_file( 'badtype', "a 0 0 1 1 obstacle\nb 0 1 1 1 Wall\n" ) );
like( $err, qr/\Q$tmp\/badtype.tiledef\E:2: 'Wall' is not a valid BTILE type/,
    'invalid type: dies with file, line and the type' );
foreach my $type ( qw( obstacle item decoration crumb harmful ) ) {
    foreach my $spelling ( $type, uc( $type ), ucfirst( $type ) ) {
        ( $t, $err ) = parse( tiledef_file( "type_$spelling", "a 0 0 1 1 $spelling\n" ) );
        is( $err, '', "type '$spelling': accepted" );
        is( $t && $t->[0]{'default_type'}, $type, "type '$spelling': default type $type" );
    }
}
# D-39 (#180): whitespace-only lines are ignored like blank ones
my $plain = "a 0 0 1 1\nb 0 1 1 1 item k=v\n";
my ( $want ) = parse( tiledef_file( 'plain', $plain ) );
my %blank = (
    'whitespace-only line'          => "a 0 0 1 1\n  \t \nb 0 1 1 1 item k=v\n",
    'CRLF blank line'               => "a 0 0 1 1\n\r\nb 0 1 1 1 item k=v\n",
    'indented comment, trailing ws' => "a 0 0 1 1\n \t# a comment  \t\nb 0 1 1 1 item k=v\n",
    'CRLF file with a blank line'   => "a 0 0 1 1\r\n\r\nb 0 1 1 1 item k=v\r\n",
);
foreach my $case ( sort keys %blank ) {
    ( my $file = $case ) =~ s/\W/_/g;
    my $warnings;
    ( $t, $err, $warnings ) = parse( tiledef_file( $file, $blank{ $case } ) );
    $t ||= [];
    is( $err, '', "$case: parses" );
    is( scalar( @$warnings ), 0, "$case: no warnings" );
    is_deeply( [ geometry( $t ), [ map { $_->{'metadata'} } @$t ] ],
        [ geometry( $want ), [ map { $_->{'metadata'} } @$want ] ],
        "$case: same btiles as the file without it" );
}
# #276: a data line indented with spaces or tabs parses as the unindented one
( $t, $err ) = parse( tiledef_file( 'indented', "  a 0 0 1 1\n\t \tb 0 1 1 1 item k=v\n" ) );
$t ||= [];
is( $err, '', 'indented data lines: parse' );
is_deeply( [ geometry( $t ), [ map { $_->{'metadata'} } @$t ], [ map { $_->{'tiledef_line'} } @$t ] ],
    [ geometry( $want ), [ map { $_->{'metadata'} } @$want ], [ map { $_->{'tiledef_line'} } @$want ] ],
    'indented data lines: same btiles and tiledef lines as the unindented file' );

######## validation against the PNG size

my $png8x4 = [ map { [ ( '000000' ) x 64 ] } 1 .. 32 ];    # 8 cells wide, 4 high
( $t ) = parse( tiledef_file( 'fit', "a 0 0 8 4\nb 3 7 1 1\n" ) );
is( btile_validate_png_tiledefs( $png8x4, $t ), 1, 'validate: btiles inside the PNG pass' );
foreach my $case ( [ 'too wide', "a 0 1 8 1\n" ], [ 'too high', "a 1 0 1 4\n" ], [ 'outside', "a 4 0 1 1\n" ] ) {
    ( $t ) = parse( tiledef_file( 'nofit', $case->[1] ) );
    my @warnings;
    local $SIG{__WARN__} = sub { push @warnings, @_ };
    is( btile_validate_png_tiledefs( $png8x4, $t ), undef, "validate: $case->[0] fails" );
    like( join( '', @warnings ), qr/not compatible with PNG/, "validate: $case->[0] warns" );
}

######## rotate / mirror

# a 5x3-cell PNG (40x24 pixels) whose pixels are all different
my ( $WC, $HC ) = ( 5, 3 );
my $png = [ map { my $y = $_; [ map { sprintf( '%02x%02x00', $y, $_ ) } 0 .. 8 * $WC - 1 ] } 0 .. 8 * $HC - 1 ];
( $t, $err ) = parse( tiledef_file( 'xform', "a 0 0 1 1\nb 0 1 3 2 item k=v\nc 2 4 1 1\nd 1 0 2 2\n" ) );
is( $err, '', 'transform tiledef parses' );
is( btile_validate_png_tiledefs( $png, $t ), 1, 'transform tiledef fits the 5x3-cell PNG' );

sub region {
    my ( $p, $td ) = @_;
    return [ map { [ @{ $p->[ $_ ] }[ $td->{'pixel_pos_x'} .. $td->{'pixel_pos_x'} + $td->{'pixel_width'} - 1 ] ] }
        $td->{'pixel_pos_y'} .. $td->{'pixel_pos_y'} + $td->{'pixel_height'} - 1 ];
}

is_deeply( geometry( btile_hmirror_tiledefs( btile_hmirror_tiledefs( $t, $WC, $HC ), $WC, $HC ) ), geometry( $t ),
    'hmirror twice is the identity' );
is_deeply( geometry( btile_vmirror_tiledefs( btile_vmirror_tiledefs( $t, $WC, $HC ), $WC, $HC ) ), geometry( $t ),
    'vmirror twice is the identity' );
is_deeply( geometry( btile_rotate_tiledefs( $t, $WC, $HC, 4 ) ), geometry( $t ), 'rotate 4 times is the identity' );
is_deeply( geometry( btile_rotate_tiledefs( btile_rotate_tiledefs( $t, $WC, $HC, 1 ), $HC, $WC, 3 ) ), geometry( $t ),
    'rotate 1 then 3 is the identity' );
is( btile_rotate_tiledefs( $t, $WC, $HC, 0 ), $t, 'rotate 0 returns the tiledefs unchanged' );

# b (row 0, col 1, 3x2) by hand: rotated 90 CCW in a 5x3 grid it is at row 5-1-3=1, col 0, 2 wide, 3 high
my %rot = map { $_->{'name'} => $_ } @{ btile_rotate_tiledefs( $t, $WC, $HC, 1 ) };
is_deeply( [ @{ $rot{'b'} }{ qw( cell_row cell_col cell_width cell_height ) } ], [ 1, 0, 2, 3 ], 'rotate 1: b by hand' );
my %hm = map { $_->{'name'} => $_ } @{ btile_hmirror_tiledefs( $t, $WC, $HC ) };
is_deeply( [ @{ $hm{'b'} }{ qw( cell_row cell_col cell_width cell_height ) } ], [ 0, 1, 3, 2 ], 'hmirror: b by hand' );
is_deeply( [ @{ $hm{'c'} }{ qw( cell_row cell_col ) } ], [ 2, 0 ], 'hmirror: c by hand' );
my %vm = map { $_->{'name'} => $_ } @{ btile_vmirror_tiledefs( $t, $WC, $HC ) };
is_deeply( [ @{ $vm{'c'} }{ qw( cell_row cell_col ) } ], [ 0, 4 ], 'vmirror: c by hand' );
is_deeply( $rot{'b'}{'metadata'}, { k => 'v' }, 'rotate keeps the metadata' );
is_deeply( $hm{'b'}{'metadata'}, { k => 'v' }, 'hmirror keeps the metadata' );

# each tiledef transform agrees with the PNG transform
my @xforms = (
    [ 'hmirror',  sub { png_hmirror( $_[0] ) },   btile_hmirror_tiledefs( $t, $WC, $HC ) ],
    [ 'vmirror',  sub { png_vmirror( $_[0] ) },   btile_vmirror_tiledefs( $t, $WC, $HC ) ],
    map { my $n = $_; [ "rotate $n", sub { png_rotate( $_[0], $n ) }, btile_rotate_tiledefs( $t, $WC, $HC, $n ) ] } 1 .. 3,
);
foreach my $x ( @xforms ) {
    my ( $what, $pngx, $tx ) = @$x;
    my $png_t = $pngx->( $png );
    foreach my $i ( 0 .. $#$t ) {
        is_deeply( region( $png_t, $tx->[ $i ] ), $pngx->( region( $png, $t->[ $i ] ) ),
            "$what: btile $t->[ $i ]{'name'} at its new tiledef is the transformed btile" );
    }
}

######## tools/tiledef-mirror.pl and tools/tiledef-rotate.pl

# #290: an indented data line is transformed like the unindented one (as
# BTileUtils parses it since #276)
sub run_tiledef_tool {
    my ( $tool, $opt, $text ) = @_;
    my $file = "$tmp/tool-in.tiledef";
    open( my $fh, '>', $file ) or die "$file: $!";
    print $fh $text;
    close( $fh );
    open( my $out, '-|', $^X, "$root/tools/$tool", $opt, '-W', $WC, '-H', $HC, $file ) or die "$tool: $!";
    local $/;
    my $res = <$out>;
    close( $out );
    return $res;
}
foreach my $x ( [ 'tiledef-mirror.pl', '-h' ], [ 'tiledef-mirror.pl', '-v' ], [ 'tiledef-rotate.pl', '-l' ], [ 'tiledef-rotate.pl', '-r' ] ) {
    my $plain_out = run_tiledef_tool( @$x, "a 0 0 1 1\nb 0 1 3 2\n" );
    is( run_tiledef_tool( @$x, "  a 0 0 1 1\n\t \tb 0 1 3 2\n" ), $plain_out,
        "$x->[0] $x->[1]: indented data lines give the output of the unindented ones" );
    # #294: the type and metadata after the geometry are kept
    my @plain = split( /\n/, $plain_out );
    is( run_tiledef_tool( @$x, "a 0 0 1 1 decoration\nb 0 1 3 2\titem k=v\n" ), "$plain[0] decoration\n$plain[1]\titem k=v\n",
        "$x->[0] $x->[1]: the type and metadata of a data line are kept" );
}

done_testing();
