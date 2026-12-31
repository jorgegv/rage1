#!/usr/bin/env perl
# T-btile-04: the BTILEs of a dataset share their pointers to cells
# (doc/design/BTILE-DATA-DEDUPE.md, "The pointers"): overlap_lists in
# lib/RAGE/BTileUtils.pm, and what datagen writes with it
#   -lists   made cases: a list inside another, one that starts with the end of
#            another, equal ones, of one value, and none that share
#   -many    lists of 1 to 60 values, more than 255 different ones: each list
#            is in the pool where its offset says, and the pool is not longer
#            than the lists
#   -game    a CPC 6128 and a ZX 128 game with three datasets, with the block of
#            shared cells and without it: each frame of each BTILE has its
#            cells, read through the table of BTILEs; the pointers that are in
#            each dataset; what the build says
#   -cellmap a dataset that keeps no BTILE, with SCREEN_STORE CELLMAP, has no
#            array
#   -still   a BTILE with frames that no screen animates: the table of BTILEs, in
#            colour and in monochrome, has the pointers of its first frame
#   -seed    the same output with another hash seed

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib", "$FindBin::Bin/../../lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file write_file slurp gen_diff btile_pointers );
use Test::More;
require RAGE::BTileUtils;

# the lists that are not in the pool where their offsets say
sub lost {
    my ( $lists, $offsets, $pool ) = @_;
    return [ grep { my $l = $lists->[ $_ ]; my $o = $offsets->[ $_ ];
        $o < 0 or $o + @$l > @$pool or join( ' ', @$l ) ne join( ' ', @$pool[ $o .. $o + $#$l ] ) } 0 .. $#$lists ];
}

# -lists: each value is a word
foreach my $c (
    [ 'inside',		'e f g h',	'a b c d e f g h',	'c d',			'a b c d e f g h' ],
    [ 'overlap',	'a b c d',	'c d e',					'a b c d e' ],
    [ 'both sides',	'c d e',	'e f',		'a b c',		'a b c d e f' ],
    [ 'the longest',	'a b c',	'c x y z',	'b c d',		'a b c d c x y z' ],
    [ 'equal',		'a b',		'a b',		'a b',			'a b' ],
    [ 'one value',	'a',		'b',		'a',			'a b' ],
    [ 'repeated',	'a a a',	'a a',		'a a a a',		'a a a a' ],
    [ 'itself',		'a b a',							'a b a' ],
    [ 'a cycle',	'a b c',	'c d a',					'a b c d a' ],
    [ 'none share',	'a b',		'c',		'd e f',		'a b c d e f' ],
    [ 'like words',	'1 11',		'11 1',		'111',			'1 11 1 111' ],
) {
    my ( $name, @words ) = @$c;
    my $want = pop( @words );
    my @lists = map { [ split( / /, $_ ) ] } @words;
    my ( $offsets, $pool ) = overlap_lists( \@lists );
    is( join( ' ', @$pool ), $want, "-lists: $name: the pool" );
    is_deeply( lost( \@lists, $offsets, $pool ), [], "-lists: $name: each list is in it" );
}

# -many
{
    my $random = 7919;	# the same numbers in any perl
    my $rand = sub { $random = ( $random * 1103515245 + 12345 ) & 0x7fffffff; return ( $random >> 8 ) % $_[ 0 ] };
    my @string = map { $rand->( 700 ) } 1 .. 2000;
    my @lists = map { my $n = 1 + $rand->( 60 ); my $o = $rand->( 2000 - $n ); [ @string[ $o .. $o + $n - 1 ] ] } 1 .. 150;
    my ( $offsets, $pool ) = overlap_lists( \@lists );
    is_deeply( lost( \@lists, $offsets, $pool ), [], '-many: each list is in the pool' );
    cmp_ok( scalar( @$pool ), '<=', 2000, '-many: ' . scalar( map { @$_ } @lists ) . ' values in ' . scalar( @$pool ) );
}

# -game: the BTILEs, their columns and the cells of each frame; a cell is 8
# lines with the same byte
my %BYTE = map { $_ => 0x11 + 7 * ( ord( $_ ) - ord( 'a' ) ) } 'a' .. 'k';
my %TILE = ( House => [ 4, 'abcdefgh' ], Twin => [ 4, 'abcdefgh' ], Row => [ 4, 'efgh' ], Next => [ 3, 'ghi' ], One => [ 1, 'f' ],
    Anim => [ 2, 'ab', 'cd', 'ij' ], Alone => [ 2, 'jk' ], Mixed => [ 2, 'hj' ] );
my @SCREENS = ( [ 'Main', 0, qw( Row Next House Twin One Anim ) ], [ 'S1', 1, qw( Alone House Mixed ) ], [ 'S2', 2, 'One' ] );
# in 0, Next starts with the end of House; in 1, Mixed does, and Alone starts with the end of Mixed
my %POOL = ( 0 => 'abcdefghij', 1 => 'abcdefghjk', 2 => 'f' );

sub game {
    my ( $platform, $shared, $cellmap, $still ) = @_;
    my $t = make_game();
    edit_file( $t, 'game_config/Game.gdata', 'ZX_TARGET	48', "PLATFORM	$platform" . ( $platform eq 'cpc6128' ? "\n\tCPC_MODE	1_MONO" : '' ) );
    add_lines( $t, 'game_config/Game.gdata', 'END_GAME_CONFIG', "SHARED_BTILE_CELLS\tENABLED=1 SIZE=256" ) if $shared;
    add_lines( $t, 'game_config/Game.gdata', 'END_GAME_CONFIG', "SCREEN_STORE\tCELLMAP" ) if $cellmap;
    foreach my $name ( keys %TILE ) {
        my ( $cols, @frames ) = @{ $TILE{ $name } };
        my $rows = length( $frames[ 0 ] ) / $cols;
        my @cells = map { sprintf( '%08b', $BYTE{ $_ } ) =~ s/0/../gr =~ s/1/##/gr } split( //, join( '', @frames ) );
        my @lines = map { my $row = $_; ( join( '', @cells[ $row * $cols .. ( $row + 1 ) * $cols - 1 ] ) ) x 8 } 0 .. $rows * @frames - 1;
        write_file( $t, "btiles/$name.gdata", "BEGIN_BTILE\n\tNAME\t$name\n\tROWS\t$rows\n\tCOLS\t$cols\n"
            . ( @frames > 1 ? "\tFRAMES\t" . @frames . "\n\tSEQUENCE\tNAME=Run FRAMES=0,1,2\n" : '' )
            . join( '', map { "\tPIXELS\t$_\n" } @lines ) . "\tATTR\tINK_WHITE | PAPER_BLACK\n" x @cells . "END_BTILE\n" );
    }
    foreach my $s ( @SCREENS ) {
        my ( $name, $dataset, @tiles ) = @$s;
        my $row = 1;
        write_file( $t, "map/$name.gdata", "BEGIN_SCREEN\n\tNAME\t$name\n\tDATASET\t$dataset\n\tHERO\tSTARTUP_XPOS=16 STARTUP_YPOS=16\n"
            . join( '', map { sprintf( "\t%s\tNAME=D%s BTILE=%s ROW=%d COL=4%s\n", $dataset == 2 ? 'OBSTACLE' : 'DECORATION', $_, $_, 2 * $row++,
                $_ eq 'Anim' && ! $still ? ' ANIMATION_DELAY=5 SEQUENCE_DELAY=10 SEQUENCE=Run' : '' ) } @tiles ) . "END_SCREEN\n" );
    }
    return $t;
}

foreach my $platform ( qw( cpc6128 zx128 ) ) {
    foreach my $shared ( 0, 1 ) {
        my $name = "-game: $platform" . ( $shared ? ' with the block' : '' );
        my $t = game( $platform, $shared );
        my @args = $platform eq 'cpc6128' ? ( args => [ '-B', '0x0100' ] ) : ();
        my $r = run_datagen( $t, platform => $platform, @args );
        is( $r->{status}, 0, "$name: datagen exits 0" ) or diag( $r->{err} );
        my $block = $shared ? slurp( "$r->{gen}/shared_btile_cells.bin" ) : '';
        my ( $base ) = slurp( "$r->{gen}/game_data.h" ) =~ /^#define BUILD_SHARED_BTILE_CELLS_BASE\s+(\S+)$/m;
        foreach my $s ( @SCREENS ) {
            my ( undef, $dataset, @tiles ) = @$s;
            my $c = slurp( "$r->{gen}/datasets/dataset_$dataset.src/main.c" );
            my ( $arena ) = $c =~ /uint8_t all_dataset_btile_data\[ \d+ \] = \{(.*?)\};/s;
            $arena = pack( 'C*', map { hex } ( $arena // '' ) =~ /0x([0-9a-f]{2})/g );
            my ( $size, $pool ) = $c =~ /^uint8_t \*btile_tiles\[ (\d+) \] = \{\n(.*?)^\};/ms;
            my %cell = map { chr( $BYTE{ $_ } ) x 8 => $_ } keys %BYTE;
            my $cell = sub { my $p = $_[ 0 ] // '';
                return $cell{ $p =~ /^&all_dataset_btile_data\[ (\d+) \]$/ ? substr( $arena, $1, 8 ) :
                    $p =~ /^\(uint8_t \*\) (0x[0-9a-f]{4})$/ ? substr( $block, hex( $1 ) - hex( $base ), 8 ) : '' } // '?' };
            my $pointers = btile_pointers( $c );
            is_deeply( [ map { my $f = $_; join( '', map { $cell->( $_ ) } @$f ) } @{ $pointers->{ $_ } } ],
                [ @{ $TILE{ $_ } }[ 1 .. $#{ $TILE{ $_ } } ] ], "$name: dataset $dataset: the cells of $_" ) foreach @tiles;
            my @pool = $pool =~ /^\t(.*?),\t/mg;
            is( scalar( @pool ), $size, "$name: dataset $dataset: the size of the array" );
            is( scalar( @pool ), length( $POOL{ $dataset } ), "$name: dataset $dataset: the pointers are shared" );
            is( scalar( grep { /^\(/ } @pool ) ? 1 : 0, $shared, "$name: dataset $dataset: pointers to the block" );
            is( scalar( grep { /^&/ } @pool ) ? 1 : 0, $shared && $dataset == 2 ? 0 : 1, "$name: dataset $dataset: pointers to its own cells" );
        }
        like( $r->{out}, qr/^  pointers of the BTILEs: 88 bytes without sharing them, 44 shared$/m, "$name: what the build says" );
        next if not $shared;
        my $other = run_datagen( game( $platform, $shared ), platform => $platform, @args, seed => 12345 );
        is( gen_diff( $r->{gen}, $other->{gen} ), undef, "-seed: $platform: the same output with another hash seed" );
    }
}

# -cellmap
{
    my $r = run_datagen( game( 'cpc6128', 0, 1 ), platform => 'cpc6128' );
    is( $r->{status}, 0, '-cellmap: datagen exits 0' ) or diag( $r->{err} );
    unlike( slurp( "$r->{gen}/datasets/dataset_2.src/main.c" ), qr/btile_tiles/, '-cellmap: no array in dataset 2' );
}

# -still
foreach my $color ( 'FULL', 'MONO GAMEAREA_ATTR=INK_WHITE|PAPER_BLACK' ) {
    my $t = game( 'zx128', 0, 0, 1 );
    add_lines( $t, 'game_config/Game.gdata', 'END_GAME_CONFIG', "COLOR\tMODE=$color" );
    my $r = run_datagen( $t, platform => 'zx128' );
    my $name = '-still: ' . substr( $color, 0, 4 );
    is( $r->{status}, 0, "$name: datagen exits 0" ) or diag( $r->{err} );
    my $c = slurp( "$r->{gen}/datasets/dataset_0.src/main.c" );
    my ( $first ) = $c =~ /^\/\/ Start of Big tile 'Anim'\n\n\/\/ Frame 0: pointers (\d+) to/m;
    my ( $line ) = grep { /\bbtile_Anim_|\/\/ Anim$/ } split( /\n/, ( $c =~ /^struct btile_s all_btiles\[ \d+ \] = \{\n(.*?)^\};/ms )[ 0 ] );
    like( $line, qr/^\t\{ 1, 2, &btile_tiles\[ $first \]/, "$name: the table has the first frame of Anim" );
}

done_testing();
