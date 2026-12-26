#!/usr/bin/env perl
# T-datagen-31: the block of BTile cells shared by the datasets of a CPC 6128
# or ZX 128 game (#516; datagen.pl -S <base>,<size>, from
# memory_map.<cpc-banked|zx128>.shared_btile_cells_base and _size)
#
# A PLATFORM cpc6128 game with three datasets, whose BTiles are made of cells
# of one repeated byte: 11 and 22 in the three datasets, 33 in datasets 0 and
# 1, 44 only in 0, 55 only in 1, and the base fixture's Block in dataset 0
# and home (the hero's lives).
#   -block    shared_btile_cells.bin has the cells of two or more datasets,
#             those of the most datasets first; every BTile of every dataset,
#             read through its pointers (into the block, or into the
#             dataset's own cells), has its cells; a dataset does not store
#             the cells of the block, and has no array of its own if all its
#             cells are there; home points only to its own
#   -mode1    the same in CPC_MODE 1, with cells of 16 bytes
#   -zx128    the same on the ZX 128, with cells of 8 bytes
#   -full     no more cells than fit whole in the size
#   -overlap  the cells overlap in the block, so more of them fit, and their
#             addresses are any byte; the one that does not fit is in the
#             datasets; the same block and pointers for any Perl hash seed
#   -off      size 0: the output without -S, no block
#   -one      a game with one dataset: no block, the output without -S
#   -zx48     a ZX 48K game ignores -S

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen edit_file write_file slurp gen_diff );
use Test::More;

my $BASE = 0x0100;
# the BTiles: their cells, a hex byte repeated in the 8 lines of each, or the 8
# bytes of the lines
my %TILE = ( Common => [ '11', '22' ], Two => [ '33' ], Own0 => [ '44' ], Own1 => [ '55', '11' ], Mix => [ '22', '22', '11' ] );
my @SCREENS = ( [ 'Main', 0, qw( Common Two Own0 Block ) ], [ 'S1', 1, qw( Common Two Own1 ) ], [ 'S2', 2, qw( Mix Common ) ] );

sub game {
    my ( %o ) = @_;
    my $t = make_game();
    edit_file( $t, 'game_config/Game.gdata', 'ZX_TARGET	48', $o{config} // "PLATFORM	cpc6128\n\tCPC_MODE	1_MONO" );
    foreach my $name ( keys %TILE ) {
        my @lines = map { my $l = $_; join( '', map { sprintf( '%08b', hex( substr( $_ x ( 16 / length( $_ ) ), 2 * $l, 2 ) ) ) =~ s/0/../gr =~ s/1/##/gr } @{ $TILE{ $name } } ) } 0 .. 7;
        my $cols = scalar( @{ $TILE{ $name } } );
        write_file( $t, "btiles/$name.gdata", "BEGIN_BTILE\n\tNAME\t$name\n\tROWS\t1\n\tCOLS\t$cols\n"
            . join( '', map { "\tPIXELS\t$_\n" } @lines ) . "\tATTR\tINK_WHITE | PAPER_BLACK\n" x $cols . "END_BTILE\n" );
    }
    foreach my $s ( @{ $o{screens} // \@SCREENS } ) {
        my ( $name, $dataset, @tiles ) = @$s;
        my $row = 2;
        write_file( $t, "map/$name.gdata", "BEGIN_SCREEN\n\tNAME\t$name\n\tDATASET\t" . ( $o{one} ? 0 : $dataset )
            . "\n\tHERO\tSTARTUP_XPOS=16 STARTUP_YPOS=16\n"
            . join( '', map { sprintf( "\tDECORATION\tNAME=D%s BTILE=%s ROW=%d COL=4\n", $_, $_, $row++ ) } @tiles ) . "END_SCREEN\n" );
    }
    return $t;
}

# runs datagen in a new game; $shared: the value of -S, or undef
sub run_game {
    my ( $name, $shared, %o ) = @_;
    my $t = game( %o );
    my $r = run_datagen( $t, platform => $o{platform} // 'cpc6128', seed => $o{seed}, args => [ defined( $shared ) ? ( '-S', $shared ) : () ] );
    is( $r->{status}, 0, "$name: datagen exits 0" ) or diag( $r->{err} );
    $r->{tree} = $t;	# keeps the temporary directory
    my $bin = "$r->{gen}/shared_btile_cells.bin";
    $r->{block} = -e $bin ? slurp( $bin ) : undef;
    return $r;
}

# the cells of each BTile of a dataset, in hex, read as the engine does
# through the pointers of btile_<name>_frame_0_tiles; and the size of the
# dataset's own cells, undef without them
sub cells {
    my ( $r, $dataset, $size ) = @_;
    my $c = slurp( "$r->{gen}/" . ( $dataset eq 'home' ? 'game_data.c' : "datasets/dataset_$dataset.src/main.c" ) );
    my ( $own ) = $c =~ /uint8_t all_dataset_btile_data\[ \d+ \] = \{(.*?)\};/s;
    $own = pack( 'C*', map { hex } $own =~ /0x([0-9a-f]{2})/g ) if defined( $own );
    my %cells;
    while ( $c =~ /uint8_t \*btile_(\w+)_frame_0_tiles\[ \d+ \] = \{(.*?)\};/sg ) {
        my ( $name, $list ) = ( $1, $2 );
        $cells{ $name } = [ map {
                /^&all_dataset_btile_data\[ (\d+) \]$/ ? unpack( 'H*', substr( $own // '', $1, $size ) ) :
                /^\(uint8_t \*\) 0x([0-9a-f]{4})$/ ? unpack( 'H*', substr( $r->{block} // '', hex( $1 ) - $BASE, $size ) ) : "?$_"
            } map { s/^\s+|\s+$//gr } split( /,/, $list ) ];
    }
    return ( \%cells, defined( $own ) ? length( $own ) : undef, $c );
}

# the bytes of a cell of a BTile, in hex: $enc gives those of one line
my %ENC = (
    '1_MONO'	=> sub { return $_[0] },
    zx128	=> sub { return $_[0] },
    # mode 1, white (pen 1) on black (pen 0): a byte for each 4 pixels, the
    # low bit of the pen in bits 7-4
    1		=> sub { return join( '', map { $_ . '0' } split( //, $_[0] ) ) },
);

foreach my $mode ( '1_MONO', 1, 'zx128' ) {
    my $name = { 1 => '-mode1', zx128 => '-zx128' }->{ $mode } // '-block';
    my $size = ( $mode eq 1 ? 16 : 8 );
    my $cell = sub { return $ENC{ $mode }->( $_[0] ) x 8 };
    my @platform = $mode eq 'zx128' ? ( platform => $mode, config => "PLATFORM	$mode" ) :
        ( config => "PLATFORM	cpc6128\n\tCPC_MODE	$mode" . ( $mode eq 1 ? "\n\tCPC_PALETTE	0,26,6,24" : '' ) );
    my $r = run_game( $name, sprintf( '0x%04X,0x800', $BASE ), @platform );
    is( unpack( 'H*', $r->{block} // '' ), join( '', map { $cell->( $_ ) } qw( 11 22 33 ) ),
        "$name: the block: the cells of 3 datasets, then the one of 2" );
    my %own = ( 0 => 2 * $size, 1 => $size, 2 => undef );
    foreach my $s ( @SCREENS ) {
        my ( undef, $dataset, @tiles ) = @$s;
        my ( $cells, $own ) = cells( $r, $dataset, $size );
        is_deeply( $cells->{ $_ }, [ map { $cell->( $_ ) } @{ $TILE{ $_ } } ], "$name: dataset $dataset: the cells of $_" )
            foreach grep { $_ ne 'Block' } @tiles;
        is( $own, $own{ $dataset }, "$name: dataset $dataset: only its other cells are stored in it" );
    }
    my ( $cells, $own, $c ) = cells( $r, 'home', $size );
    unlike( $c, qr/\(uint8_t \*\) 0x/, "$name: home does not point to the block" );
}

{
    my $r = run_game( '-full', sprintf( '0x%04X,23', $BASE ) );
    is( unpack( 'H*', $r->{block} // '' ), '11' x 8 . '22' x 8, '-full: 23 bytes: two cells' );
    my ( $cells, $own ) = cells( $r, 1, 8 );
    is_deeply( $cells->{Two}, [ '33' x 8 ], '-full: the cell left out is in the dataset' );
}
{
    # five cells of the bytes 1 to 8, 2 to 9, ... 5 to 12, in datasets 0 and
    # 1: they fit in 12 bytes, and the four first ones in 11
    my @run = map { my $k = $_; unpack( 'H*', pack( 'C*', $k .. $k + 7 ) ) } 1 .. 5;
    local $TILE{Run} = [ reverse( @run ) ];
    my @o = ( screens => [ [ 'Main', 0, 'Run' ], [ 'S1', 1, 'Run' ] ] );
    foreach my $case ( [ 12, 5, undef ], [ 11, 4, 8 ] ) {
        my ( $size, $in, $own_size ) = @$case;
        my $name = "-overlap, $size bytes";
        my $r = run_game( $name, sprintf( '0x%04X,%d', $BASE, $size ), @o );
        is( unpack( 'H*', $r->{block} // '' ), unpack( 'H*', pack( 'C*', 1 .. $size ) ), "$name: the block: $in cells" );
        foreach my $dataset ( 0, 1 ) {
            my ( $cells, $own, $c ) = cells( $r, $dataset, 8 );
            is_deeply( $cells->{Run}, [ reverse( @run ) ], "$name: dataset $dataset: the cells of Run" );
            is( $own, $own_size, "$name: dataset $dataset: only its other cells are stored in it" );
            is_deeply( [ $c =~ /\(uint8_t \*\) (0x[0-9a-f]{4})/g ], [ map { sprintf( '0x%04x', $BASE + $_ ) } reverse( 0 .. $in - 1 ) ],
                "$name: dataset $dataset: the addresses in the block" );
        }
    }
    my @gen = map { run_game( "-overlap, hash seed $_", sprintf( '0x%04X,11', $BASE ), @o, seed => $_ ) } 0 .. 3;
    is( gen_diff( $gen[0]{gen}, $gen[ $_ ]{gen} ), undef, "-overlap: hash seed $_: the output of hash seed 0" ) foreach 1 .. 3;
}
{
    my $plain = run_game( '-off, without -S', undef );
    my $r = run_game( '-off', '0x0100,0' );
    ok( !defined( $r->{block} ), '-off: no block' );
    is( gen_diff( $plain->{gen}, $r->{gen} ), undef, '-off: the output without -S' );
}
{
    my $plain = run_game( '-one, without -S', undef, one => 1 );
    my $r = run_game( '-one', '0x0100,0x800', one => 1 );
    ok( !defined( $r->{block} ), '-one: no block' );
    is( gen_diff( $plain->{gen}, $r->{gen} ), undef, '-one: the output without -S' );
}
{
    my @zx = ( config => 'PLATFORM	zx48', platform => 'zx48' );
    my $plain = run_game( '-zx48, without -S', undef, @zx );
    my $r = run_game( '-zx48', '0x0100,0x800', @zx );
    is( gen_diff( $plain->{gen}, $r->{gen} ), undef, '-zx48: the output without -S' );
}

done_testing();
