#!/usr/bin/env perl
# T-datagen-31: the block of BTile cells shared by the datasets of a CPC 6128
# or ZX 128 game (#516; SHARED_BTILE_CELLS in GAME_CONFIG)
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
#   -ties     where Jigsaw and the Greedy take the same, the block has the bytes
#             of the Greedy, and a dataset those of Iteration 2 (here the same as
#             the Greedy's), as always: another order would change the games
#   -place    where the block goes, in game_data.h, and the dataset buffer: on
#             the CPC 6128 at 0x0100, and the buffer (datagen -B) goes up to
#             its end, or stays if it is above; on the ZX 128 it ends where
#             the data of the sprite library start, with SP1 and with JSP;
#             2048 bytes without SIZE
#   -off      ENABLED=0, also in a PATCH_GAME_CONFIG after an ENABLED=1: the
#             output without the line, no block
#   -one      a game with one dataset: no block, the output without the line
#   -flat     a ZX 48K and a CPC 464 game ignore it
#   -bad      wrong values and options: datagen stops, with the line

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file write_file slurp gen_diff btile_pointers );
use Test::More;

# the BTiles: their cells, a hex byte repeated in the 8 lines of each, or the 8
# bytes of the lines
my %TILE = ( Common => [ '11', '22' ], Two => [ '33' ], Own0 => [ '44' ], Own1 => [ '55', '11' ], Mix => [ '22', '22', '11' ] );
my @SCREENS = ( [ 'Main', 0, qw( Common Two Own0 Block ) ], [ 'S1', 1, qw( Common Two Own1 ) ], [ 'S2', 2, qw( Mix Common ) ] );

sub game {
    my ( %o ) = @_;
    my $t = make_game();
    add_lines( $t, 'game_config/Game.gdata', 'END_GAME_CONFIG', "SHARED_BTILE_CELLS\t$o{shared}" ) if defined( $o{shared} );
    write_file( $t, 'patches/game_config/Shared.gdata', "PATCH_GAME_CONFIG\n\tSHARED_BTILE_CELLS\t$o{patch}\nEND_GAME_CONFIG\n" ) if defined( $o{patch} );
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

# runs datagen in a new game; $shared: its SHARED_BTILE_CELLS, or undef
sub run_game {
    my ( $name, $shared, %o ) = @_;
    my $t = game( %o, shared => $shared );
    my $r = run_datagen( $t, platform => $o{platform} // 'cpc6128', seed => $o{seed}, args => $o{args} // [ '-B', '0x0100' ] );
    is( $r->{status}, 0, "$name: datagen exits 0" ) or diag( $r->{err} );
    $r->{tree} = $t;	# keeps the temporary directory
    my $bin = "$r->{gen}/shared_btile_cells.bin";
    $r->{block} = -e $bin ? slurp( $bin ) : undef;
    my %define = slurp( "$r->{gen}/game_data.h" ) =~ /^#define BUILD_(SHARED_BTILE_CELLS_\w+|DATASET_BASE_ADDRESS)\s+(\S+)$/mg;
    $r->{define} = \%define;
    return $r;
}

# the cells of each BTile of a dataset, in hex, read as the engine does
# through the table of BTiles and btile_tiles; and the size of the
# dataset's own cells, undef without them
sub cells {
    my ( $r, $dataset, $size ) = @_;
    my $c = slurp( "$r->{gen}/" . ( $dataset eq 'home' ? 'game_data.c' : "datasets/dataset_$dataset.src/main.c" ) );
    my ( $own ) = $c =~ /uint8_t all_dataset_btile_data\[ \d+ \] = \{(.*?)\};/s;
    $own = pack( 'C*', map { hex } $own =~ /0x([0-9a-f]{2})/g ) if defined( $own );
    my %cells;
    my $pointers = btile_pointers( $c );
    foreach my $name ( keys %$pointers ) {
        $cells{ $name } = [ map {
                /^&all_dataset_btile_data\[ (\d+) \]$/ ? unpack( 'H*', substr( $own // '', $1, $size ) ) :
                /^\(uint8_t \*\) 0x([0-9a-f]{4})$/ ? unpack( 'H*', substr( $r->{block} // '', hex( $1 ) - hex( $r->{define}{SHARED_BTILE_CELLS_BASE} ), $size ) ) : "?$_"
            } map { $_ // '' } @{ $pointers->{ $name }[ 0 ] } ];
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
    my $r = run_game( $name, 'ENABLED=1 SIZE=0x800', @platform );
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
    my $r = run_game( '-full', 'ENABLED=1 SIZE=23' );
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
        my $r = run_game( $name, "SIZE=$size ENABLED=1", @o );
        is( unpack( 'H*', $r->{block} // '' ), unpack( 'H*', pack( 'C*', 1 .. $size ) ), "$name: the block: $in cells" );
        foreach my $dataset ( 0, 1 ) {
            my ( $cells, $own, $c ) = cells( $r, $dataset, 8 );
            is_deeply( $cells->{Run}, [ reverse( @run ) ], "$name: dataset $dataset: the cells of Run" );
            is( $own, $own_size, "$name: dataset $dataset: only its other cells are stored in it" );
            is_deeply( [ $c =~ /\(uint8_t \*\) (0x[0-9a-f]{4})/g ], [ map { sprintf( '0x%04x', 0x0100 + $_ ) } reverse( 0 .. $in - 1 ) ],
                "$name: dataset $dataset: the addresses in the block" );
        }
    }
    my @gen = map { run_game( "-overlap, hash seed $_", 'ENABLED=1 SIZE=11', @o, seed => $_ ) } 0 .. 3;
    is( gen_diff( $gen[0]{gen}, $gen[ $_ ]{gen} ), undef, "-overlap: hash seed $_: the output of hash seed 0" ) foreach 1 .. 3;
}
{
    # two pairs of cells: in each one, the end of any of the two is the start of the
    # other. Jigsaw puts the second one first
    local @TILE{ qw( Pair PairOwn ) } = ( [ qw( 0102020302010202 0203030203030201 ) ], [ qw( 0405050605040505 0506060506060504 ) ] );
    my $r = run_game( '-ties', 'ENABLED=1', screens => [ [ 'Main', 0, 'Pair', 'PairOwn' ], [ 'S1', 1, 'Pair' ] ] );
    is( unpack( 'H*', $r->{block} // '' ), '010202030201020203030203030201', '-ties: the block' );
    my ( $cells, undef, $c ) = cells( $r, 0, 8 );
    is_deeply( $cells->{ $_ }, $TILE{ $_ }, "-ties: the cells of $_" ) foreach qw( Pair PairOwn );
    my ( $own ) = $c =~ /uint8_t all_dataset_btile_data\[ \d+ \] = \{(.*?)\};/s;
    is( join( '', ( $own // '' ) =~ /0x([0-9a-f]{2})/g ), '040505060504050506060506060504', '-ties: the cells of the dataset' );
}
my %JSP = ( config => "PLATFORM\tzx128\n\tGFX_BACKEND\tJSP", platform => 'zx128' );
my %SP1 = ( config => "PLATFORM\tzx128", platform => 'zx128' );
foreach my $c (	# name, SHARED_BTILE_CELLS, options, the defines, the ORG of the datasets
    [ 'cpc6128', 'ENABLED=1 SIZE=1000', {}, { SHARED_BTILE_CELLS_BASE => '0x0100', SHARED_BTILE_CELLS_MAXSIZE => 1000, DATASET_BASE_ADDRESS => '0x04E8' }, 0x04E8 ],
    [ 'cpc6128, no SIZE', 'ENABLED=1', {}, { SHARED_BTILE_CELLS_BASE => '0x0100', SHARED_BTILE_CELLS_MAXSIZE => 2048, DATASET_BASE_ADDRESS => '0x0900' }, 0x0900 ],
    [ 'cpc6128, a buffer above', 'ENABLED=1', { args => [ '-B', '0x0A00' ] }, { SHARED_BTILE_CELLS_BASE => '0x0100', SHARED_BTILE_CELLS_MAXSIZE => 2048, DATASET_BASE_ADDRESS => '0x0A00' }, 0x0A00 ],
    [ 'zx128, SP1', 'ENABLED=1 SIZE=512', \%SP1, { SHARED_BTILE_CELLS_BASE => '0xCFED', SHARED_BTILE_CELLS_MAXSIZE => 512 }, 0x5B00 ],
    [ 'zx128, JSP', 'ENABLED=1', \%JSP, { SHARED_BTILE_CELLS_BASE => '0xE040', SHARED_BTILE_CELLS_MAXSIZE => 2048 }, 0x5B00 ],
) {
    my ( $case, $shared, $o, $define, $org ) = @$c;
    my $r = run_game( "-place, $case", $shared, %$o );
    is_deeply( $r->{define}, $define, "-place, $case: the addresses in game_data.h" );
    like( slurp( "$r->{gen}/datasets/dataset_0.src/dataset_data.asm" ), qr/^\s+org\t$org$/m, "-place, $case: the ORG of the datasets" );
}

# the output is the one without the line
foreach my $c (	# name, SHARED_BTILE_CELLS, options
    [ '-off', 'ENABLED=0' ],
    [ '-off, by a patch', 'ENABLED=1 SIZE=2048', patch => 'ENABLED=0' ],
    [ '-one', 'ENABLED=1 SIZE=2048', one => 1 ],
    [ '-flat, zx48', 'ENABLED=1 SIZE=2048', config => 'PLATFORM	zx48', platform => 'zx48' ],
    [ '-flat, cpc464', 'ENABLED=1 SIZE=2048', config => "PLATFORM	cpc464\n\tCPC_MODE	1_MONO", platform => 'cpc464' ],
) {
    my ( $name, $shared, %o ) = @$c;
    my $plain = run_game( "$name, without the line", undef, %o, patch => undef );
    my $r = run_game( $name, $shared, %o );
    ok( !defined( $r->{block} ), "$name: no block" );
    is( gen_diff( $plain->{gen}, $r->{gen} ), undef, "$name: the output without the line" );
}
{
    my $r = run_game( '-off, a patch that turns it on', 'ENABLED=0', patch => 'ENABLED=1 SIZE=100' );
    is( $r->{define}{SHARED_BTILE_CELLS_MAXSIZE}, 100, '-off, a patch that turns it on: the last line counts' );
}

foreach my $c (
    [ 'SIZE=2048', 'missing ENABLED argument. SHARED_BTILE_CELLS needs ENABLED, and can have SIZE' ],
    [ 'ENABLED=yes', "ENABLED must be 0 or 1, not 'yes'" ],
    [ 'ENABLED=1 SIZE=2K', "SIZE must be a number from 1 to 16384, not '2K'" ],
    [ 'ENABLED=1 SIZE', "'SIZE' is not ARGUMENT=value (there can't be blanks around '=' nor inside a value). SHARED_BTILE_CELLS needs ENABLED, and can have SIZE" ],
    [ 'ENABLED=1 SIZE=0', "SIZE must be a number from 1 to 16384, not '0'" ],
    [ 'ENABLED=1 SIZE=16385', "SIZE must be a number from 1 to 16384, not '16385'" ],
    [ 'ENABLED=1 BASE=0x0100', 'unknown argument BASE. SHARED_BTILE_CELLS needs ENABLED, and can have SIZE' ],
) {
    my ( $shared, $msg ) = @$c;
    my $r = run_datagen( game( shared => $shared ), platform => 'cpc6128' );
    isnt( $r->{status}, 0, "-bad, $shared: datagen fails" );
    like( $r->{err}, qr/^SHARED_BTILE_CELLS: \S+Game\.gdata, line \d+: \Q$msg\E$/m, "-bad, $shared: the message" );
}

done_testing();
