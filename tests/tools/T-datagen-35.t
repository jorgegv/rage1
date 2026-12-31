#!/usr/bin/env perl
# T-datagen-35: the cell maps (#530, doc/design/CELL-MAPS.md; SCREEN_STORE CELLMAP)
#
# A PLATFORM cpc6128 game with three screens in two datasets, but where it says another.  The reference is
# the output without it: each screen is painted from its list of BTILEs and the
# pointers of their cells, and with it from the grid, the table and the cells,
# as the engine reads them, and then the BTILEs that stay on top.
#   -mono, -mode1
#             the pictures and the tile types are the same, with all the BTILEs
#             with state shown and with none, in cells of 8 and 16 bytes (those
#             of 32, in T-datagen-36); a cell upside down or mirrored is stored
#             once; a blank cell of an obstacle has a number
#   -packing  the same pictures with the cells packed with each algorithm, and
#             what the build says of each one, for the cell maps, each dataset
#             and the game
#   -zx128, -zx128-mono, -zx48, -zx48-mono
#             the same on the ZX, with SP1 and with JSP: with COLOR MODE=FULL the
#             attribute of each cell too, and with MODE=MONO no attributes; on the
#             ZX 48 the cells are in the program, one after another
#   -cpc464-mono, -cpc464-mode1
#             the same on the CPC 464, with the cells in the program
#   -zx48-many  more than 255 cells on the ZX 48, and more than 256 in a screen
#   -zx48-255, -zx48-256
#             the most cells with numbers of one byte on the ZX 48, and one more
#   -attr     an attribute that cannot be read is an error, that names the BTILE
#   -stay     the BTILEs that stay are the ones with state, animated, of
#             another type, named in ENABLE_BTILE or DISABLE_BTILE, or over
#             another that stays; the others are not in the dataset
#   -rules    a rule shared by two screens names the same BTILE in each one
#             after the numbers change, and the other rules do not change
#   -groups   more than 255 cells: numbers of 2 bytes, the cells of the most
#             screens below 256
#   -seed     the same output for any Perl hash seed, also with new rules in
#             several tables of a screen
#   -low      CELL_MAP_LOW_SIZE is the low memory that the loader uses
#   -none     a game without plain obstacles: the output without it
#   -default  SCREEN_STORE BTILE gives the output without it, on any platform; the
#             last SCREEN_STORE wins
#   -big      a screen with 256 different cells is drawn, and one with 257 is an
#             error
#   -events   ENABLE_BTILE in a rule of the game events is an error
#   -bad      another value is an error

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file write_file slurp gen_diff cell_map_cells btile_pointers );
use Test::More;

my ( $TOP, $LEFT, $ROWS, $COLS ) = ( 1, 1, 21, 30 );	# GAME_AREA of the fixture

# the lines of a cell of 8x8 pixels, as 8 bytes in hex
my %CELL = ( A => '80c0a0f088840201', B => '0103070f1f3f7fff', C => '1122448811224488', X => 'ffffffffffffffff',
    L => 'f0e0c08000000000', '.' => '0000000000000000' );
sub flip { return join( '', reverse( $_[0] =~ /../g ) ) }
sub mirror { return join( '', map { unpack( 'H2', pack( 'b8', unpack( 'B8', pack( 'H2', $_ ) ) ) ) } $_[0] =~ /../g ) }
@CELL{ qw( Av Ah Ahv ) } = ( flip( $CELL{A} ), mirror( $CELL{A} ), flip( mirror( $CELL{A} ) ) );

# the BTILEs: their rows of cells
my %TILE = (
    Wall => [ [ qw( A B ) ], [ qw( . C ) ] ], Flip => [ [ qw( Av Ah Ahv ) ] ], Post => [ [ 'X' ], [ 'L' ], [ 'X' ] ],
    Dot => [ [ 'C' ] ], Only2 => [ [ qw( B L ) ] ],
);

# the attributes of the cells of a BTILE, different ones: as written, and their bytes
my %BYTE = ( ( map { my $n = $_; my $c = ( qw( BLACK BLUE RED MAGENTA GREEN CYAN YELLOW WHITE ) )[ $n ]; ( "INK_$c" => $n, "PAPER_$c" => 8 * $n ) } 0 .. 7 ),
    BRIGHT => 64, FLASH => 128 );
sub attr_of { my $v = 0; $v |= $BYTE{ $_ } // ( /^0x/ ? hex( $_ ) : $_ ) foreach $_[0] =~ /\w+/g; return $v }
sub attrs {
    my ( $name, $n ) = @_;
    my @a = ( 'INK_RED | PAPER_BLACK', 'INK_GREEN|PAPER_BLUE|BRIGHT', '( INK_WHITE | PAPER_CYAN )', 'FLASH | INK_MAGENTA', '0x47', '35' );
    return map { $a[ ( ord( $name ) + $_ ) % @a ] } 0 .. $n - 1;
}

sub write_tile {
    my ( $t, $name, $rows, $extra, $attrs ) = @_;
    my ( $nrows, $ncols ) = ( scalar( @$rows ), scalar( @{ $rows->[ 0 ] } ) );
    my @lines = map { my $row = $_; map { my $l = $_;
        join( '', map { unpack( 'B8', pack( 'H2', substr( $CELL{ $_ } // $_, 2 * $l, 2 ) ) ) =~ s/0/../gr =~ s/1/##/gr } @$row ) } 0 .. 7 } @$rows;
    write_file( $t, "btiles/$name.gdata", "BEGIN_BTILE\n\tNAME\t$name\n\tROWS\t$nrows\n\tCOLS\t$ncols\n" . ( $extra // '' )
        . join( '', map { "\tPIXELS\t$_\n" } @lines ) . join( '', map { "\tATTR\t$_\n" } $attrs ? attrs( $name, $nrows * $ncols ) : ( 'INK_WHITE | PAPER_BLACK' ) x ( $nrows * $ncols ) ) . "END_BTILE\n" );
}

# the screens: their placements, "<type> NAME=<n> BTILE=<b> ROW=<r> COL=<c> ..."
my @SCREENS = (
    [ 'Main', 0,
        'OBSTACLE NAME=W1 BTILE=Wall ROW=2 COL=2',
        'OBSTACLE NAME=Door BTILE=Post ROW=5 COL=5 ACTIVE=1 CAN_CHANGE_STATE=1',
        'OBSTACLE NAME=W2 BTILE=Wall ROW=6 COL=4',		# over Door: stays
        'OBSTACLE NAME=W3 BTILE=Wall ROW=8 COL=4',		# touches W2, not over it
        'OBSTACLE NAME=Up BTILE=Dot ROW=4 COL=5',		# touches Door from above
        'OBSTACLE NAME=W4 BTILE=Flip ROW=9 COL=4',		# over W3, that is in the grid
        'DECORATION NAME=D1 BTILE=Dot ROW=12 COL=12',
        'OBSTACLE NAME=W5 BTILE=Wall ROW=7 COL=5',		# over W2, that stays: stays
        'HARMFUL NAME=H1 BTILE=Dot ROW=14 COL=12',
        'OBSTACLE NAME=Named BTILE=Dot ROW=16 COL=12',		# in a rule: stays
        'OBSTACLE NAME=Out BTILE=Post ROW=20 COL=30',		# its last row is out of the game area
    ],
    [ 'S1', 0,
        'OBSTACLE NAME=W1 BTILE=Flip ROW=3 COL=3',
        'OBSTACLE NAME=Gate BTILE=Dot ROW=10 COL=10 ACTIVE=0 CAN_CHANGE_STATE=1',
        'OBSTACLE NAME=W2 BTILE=Dot ROW=4 COL=3',
        'OBSTACLE NAME=Fire BTILE=Spin ROW=12 COL=10 SEQUENCE=Run ANIMATION_DELAY=5 SEQUENCE_DELAY=2',
    ],
    [ 'S2', 1,
        'OBSTACLE NAME=Door BTILE=Post ROW=5 COL=5 ACTIVE=1 CAN_CHANGE_STATE=1',
        'OBSTACLE NAME=Gate BTILE=Only2 ROW=9 COL=5 ACTIVE=1 CAN_CHANGE_STATE=1',
        'OBSTACLE NAME=W1 BTILE=Wall ROW=2 COL=2',
        'OBSTACLE NAME=W2 BTILE=Only2 ROW=2 COL=8',
    ],
);
my @STAY = ( [ qw( Door W2 D1 W5 H1 Named ) ], [ qw( Gate Fire ) ], [ qw( Door Gate ) ] );

sub rule {	# without a screen, one of the events
    my ( $screen, @lines ) = @_;
    return "BEGIN_RULE\n" . ( defined( $screen ) ? "\tSCREEN\t$screen\n\tWHEN\tenter_screen\n" : "\tWHEN\tGAME_EVENT ANY\n" )
        . join( '', map { "\t$_\n" } @lines ) . "END_RULE\n";
}
# number 1 is Door in Main and Gate in S1 and S2, so the second rule is one for
# the two of them
my $RULES = rule( 'Main', 'CHECK USER_FLAG_IS_SET 1', 'DO DISABLE_BTILE Door' )
    . rule( 'S1', 'CHECK USER_FLAG_IS_SET 1', 'DO DISABLE_BTILE Gate' )
    . rule( 'S2', 'CHECK USER_FLAG_IS_SET 1', 'DO DISABLE_BTILE Gate' )
    . rule( 'Main', 'CHECK USER_FLAG_IS_SET 2', 'DO SET_USER_FLAG 3', 'DO ENABLE_BTILE Named' )
    . rule( 'S2', 'CHECK USER_FLAG_IS_SET 4', 'DO SET_USER_FLAG 5' );

sub game {
    my ( %o ) = @_;
    my $t = make_game();
    my $mode = $o{mode} // '1_MONO';
    edit_file( $t, 'game_config/Game.gdata', 'ZX_TARGET	48', $o{config} // "PLATFORM	cpc6128\n\tCPC_MODE	$mode"
        . ( $mode eq '1_MONO' ? '' : "\n\tCPC_PALETTE	0,26,6,24" ) );
    add_lines( $t, 'game_config/Game.gdata', 'END_GAME_CONFIG', map { "SCREEN_STORE	$_" } @{ $o{store} // [] } );
    write_tile( $t, $_, $TILE{ $_ }, undef, $o{attrs} ) foreach keys %TILE;
    write_tile( $t, 'Spin', [ [ 'X' ], [ 'L' ] ], "\tFRAMES\t2\n\tSEQUENCE\tNAME=Run FRAMES=0,1\n", $o{attrs} );
    edit_file( $t, 'btiles/Spin.gdata', "ROWS\t2", "ROWS\t1" );
    write_tile( $t, $_, $o{tiles}{ $_ }, undef, $o{attrs} ) foreach keys %{ $o{tiles} // {} };
    foreach my $s ( @{ $o{screens} // \@SCREENS } ) {
        my ( $name, $dataset, @btiles ) = @$s;
        write_file( $t, "map/$name.gdata", "BEGIN_SCREEN\n\tNAME\t$name\n\tDATASET\t$dataset\n\tHERO\tSTARTUP_XPOS=16 STARTUP_YPOS=16\n"
            . join( '', map { "\t$_\n" } @btiles ) . "END_SCREEN\n" );
    }
    write_file( $t, 'flow/Rules.gdata', $o{rules} // $RULES );
    return $t;
}

sub run_game {
    my ( $name, $maps, %o ) = @_;
    my $t = game( %o, $maps ? ( store => [ 'CELLMAP' ] ) : () );
    my $r = run_datagen( $t, platform => $o{platform} // 'cpc6128', seed => $o{seed} );
    is( $r->{status}, 0, "$name: datagen exits 0" ) or diag( $r->{err} );
    $r->{tree} = $t;	# keeps the temporary directory
    return $r;
}

# the BTILEs of each screen of a dataset, in their order: type, row, column,
# state, rows, columns and cells, read through the tables of the dataset (all are
# in the program on the ZX 48 and the CPC 464).  A cell is its bytes, and its attribute if it has one
sub placements {
    my ( $r, $dataset, $size, %dims ) = @_;
    my $c = slurp( $r->{resident} ? "$r->{gen}/game_data.c" : "$r->{gen}/datasets/dataset_$dataset.src/main.c" );
    my ( $own ) = $c =~ /uint8_t all_dataset_btile_data\[ \d+ \] = \{(.*?)\};/s;
    $own = pack( 'C*', map { hex } ( $own // '' ) =~ /0x([0-9a-f]{2})/g );
    my %cells;
    my $pointers = btile_pointers( $c );
    foreach my $name ( keys %$pointers ) {
        $cells{ $name } = [ map { /^&all_dataset_btile_data\[ (\d+) \]$/ ? substr( $own, $1, $size ) : '' } @{ $pointers->{ $name }[ 0 ] } ];
        next if not $r->{attrs};
        my ( $attrs ) = $c =~ /uint8_t btile_${name}_frame_0_attrs\[ \d+ \] = \{(.*?)\};/s;
        my @a = split( /,/, $attrs );
        $_ .= chr( attr_of( shift( @a ) ) ) foreach @{ $cells{ $name } };
    }
    my @btiles = map { [ $dims{ $_ }[ 0 ], $dims{ $_ }[ 1 ], $cells{ $_ } ] } $c =~ /^\/\/ Start of Big tile '(\w+)'$/mg;
    my %screens;
    while ( $c =~ /struct btile_pos_s screen_(\w+)_btile_pos\[ \d+ \] = \{(.*?)\};/sg ) {
        my ( $name, $list ) = ( $1, $2 );
        push @{ $screens{ $name } }, [ $1, $2, $3, $5, @{ $btiles[ $4 ] } ]
            while $list =~ /\.type = TT_(\w+), \.row = (\d+), \.col = (\d+), \.btile_id = (\d+), \.state_index = (\w+)/g;
    }
    return ( \%screens, scalar( keys %cells ) );
}

# paints BTILEs over a picture; with $state 0, not the ones with state
sub paint {
    my ( $picture, $btiles, $state ) = @_;
    foreach my $b ( grep { $state or $_->[ 3 ] eq 'ASSET_NO_STATE' } @$btiles ) {
        my ( $type, $row, $col, undef, $rows, $cols, $cells ) = @$b;
        foreach my $i ( 0 .. $rows * $cols - 1 ) {
            my ( $y, $x ) = ( $row + int( $i / $cols ) - $TOP, $col + $i % $cols - $LEFT );
            $picture->[ $y * $COLS + $x ] = $type . ' ' . unpack( 'H*', $cells->[ $i ] ) if $y < $ROWS and $x < $COLS;
        }
    }
    return [ map { $picture->[ $_ ] // 'none' } 0 .. $ROWS * $COLS - 1 ];
}

# the cell of each number, from the table and the bytes; the length of the bytes,
# and how many of them are used, or the segments of the Chain
sub cells {
    my ( $r, $size ) = @_;
    my ( $bytes, $table ) = map { slurp( "$r->{gen}/cell_maps/cells.$_" ) } qw( bin tab );
    my $chain = slurp( "$r->{gen}/features.h" ) =~ /^#define BUILD_FEATURE_CELL_MAPS_CHAIN$/m;
    my ( $cells, $end ) = cell_map_cells( $bytes, $table, $size, $chain );
    return ( $cells, length( $bytes ), $end );
}

# the numbers of a grid, and its attributes
sub grid {
    my ( $r, $dataset, $index, $bytes ) = ( @_, 2 );
    my @b = unpack( 'C*', slurp( "$r->{gen}/cell_maps/grid_${dataset}$index.bin" ) );
    is( scalar( @b ), ( $bytes + ( $r->{attrs} ? 1 : 0 ) ) * $ROWS * $COLS, "grid ${dataset}$index: its bytes for each cell of the game area" );
    return ( [ map { $b[ $_ ] + ( $bytes == 2 ? 256 * $b[ $_ + $ROWS * $COLS ] : 0 ) } 0 .. $ROWS * $COLS - 1 ],
        [ splice( @b, $bytes * $ROWS * $COLS ) ] );
}

# the same pictures with and without the cell maps; returns the run with them
sub same_pictures {
    my ( $name, $size, %o ) = @_;
    my %dims = ( Block => [ 1, 1 ], Spin => [ 1, 1 ], map { my $t = $o{tiles}{ $_ } // $TILE{ $_ }; $_ => [ scalar( @$t ), scalar( @{ $t->[ 0 ] } ) ] } keys %TILE, keys %{ $o{tiles} // {} } );
    my ( $off, $on ) = map { run_game( "$name, " . ( $_ ? 'maps' : 'no maps' ), $_, %o ) } 0, 1;
    $_->{attrs} = $o{attrs}, $_->{resident} = ( $o{platform} // '' ) =~ /^(?:zx48|cpc464)$/ foreach $off, $on;
    my ( $cells ) = $on->{resident} ? [ undef, unpack( "(a$size)*", slurp( "$on->{gen}/cell_maps/cells.bin" ) ) ] : cells( $on, $size );
    my @names = sort map { $_->[ 0 ] } @{ $o{screens} // \@SCREENS };
    my %home_index = map { $names[ $_ ] => $_ } 0 .. $#names;
    my %index;
    foreach my $s ( sort { $a->[ 1 ] <=> $b->[ 1 ] } @{ $o{screens} // \@SCREENS } ) {
        my ( $screen, $dataset ) = @$s;
        my ( $grid, $attrs ) = $on->{resident} ? grid( $on, '', $home_index{ $screen }, @$cells > 256 ? 2 : 1 ) :
            grid( $on, "${dataset}_", $index{ $dataset }++ );
        my ( $before ) = placements( $off, $dataset, $size, %dims );
        my ( $after ) = placements( $on, $dataset, $size, %dims );
        foreach my $state ( 1, 0 ) {
            my @from_grid = map { $grid->[ $_ ] ? 'OBSTACLE ' . unpack( 'H*', ( $cells->[ $grid->[ $_ ] ] // '' ) . ( $o{attrs} ? chr( $attrs->[ $_ ] ) : '' ) ) : undef } 0 .. $#$grid;
            is_deeply( paint( \@from_grid, $after->{ $screen } // [], $state ), paint( [], $before->{ $screen }, $state ),
                "$name: screen $screen, the BTILEs with state " . ( $state ? 'shown' : 'hidden' ) . ': the same picture and types' );
        }
    }
    return ( $on, $cells, $off );
}

# the cells of the grids of @SCREENS: A, B, blank, C, the 3 forms of A, X and L;
# 6 of them are not another one upside down or mirrored
foreach my $m ( [ '-mono', 8, '1_MONO' ], [ '-mode1', 16, 1 ] ) {
    my ( $name, $size, $mode ) = @$m;
    my ( $r, $cells ) = same_pictures( $name, $size, mode => $mode );
    is( scalar( @$cells ) - 1, 9, "$name: a number for each different cell" );
    my ( undef, $stored, $end ) = cells( $r, $size );
    is( $stored, $end, "$name: the last cell ends where the bytes end" );
    ok( $stored <= 6 * $size, "$name: the mirrored cells are stored once ($stored bytes)" );
}

# the ZX: the 3 forms of A are not mirrored ones on the 48
foreach my $p ( qw( zx128 zx48 ) ) {
    foreach my $m ( [ '', 1, '' ], [ '-mono', 0, "\n\tGFX_BACKEND\tJSP\n\tCOLOR\tMODE=MONO GAMEAREA_ATTR=INK_WHITE|PAPER_BLACK" ] ) {
        my ( $name, $attrs, $config ) = ( "-$p$m->[ 0 ]", @$m[ 1, 2 ] );
        my ( $r, $cells ) = same_pictures( $name, 8, platform => $p, config => "PLATFORM	$p$config", attrs => $attrs );
        is( scalar( @$cells ) - 1, 9, "$name: a number for each different cell" );
        my %def = slurp( "$r->{gen}/game_data.h" ) =~ /^#define (CELL_MAP_\w+)\s+(\d+)$/mg;
        is_deeply( \%def, { CELL_MAP_CELL_SIZE => 8, CELL_MAP_NUM_CELLS => 9, CELL_MAP_GRID_CELLS => $ROWS * $COLS,
            $p eq 'zx48' ? () : ( CELL_MAP_MAX_CELLS => 9, CELL_MAP_LOW_SIZE => 9 * 8 + ( $attrs ? 3 : 2 ) * $ROWS * $COLS + 10 ) }, "$name: the sizes in game_data.h" );
        next if $p ne 'zx48';
        is( slurp( "$r->{gen}/cell_maps.asm" ), join( "\n", 'section rodata_compiler', 'PUBLIC _cell_map_cells', '_cell_map_cells:', "\tBINARY \"cell_maps/cells.bin\"",
            'PUBLIC _cell_map_grids', '_cell_map_grids:', ( map { "\tdefw grid_$_" } 0 .. 2 ), ( map { ( "grid_$_:", "\tBINARY \"cell_maps/grid_$_.zx0\"" ) } 0 .. 2 ), '' ),
            "$name: cell_maps.asm" );
        like( $r->{out}, qr/^  packing of the cell maps: none, the cells are used where they are in the program$/m, "$name: what the build says" );
    }
}

foreach my $m ( [ '-cpc464-mono', 8, '1_MONO' ], [ '-cpc464-mode1', 16, 1 ] ) {
    my ( $name, $size, $mode ) = @$m;
    my ( $r, $cells ) = same_pictures( $name, $size, mode => $mode, platform => 'cpc464',
        config => "PLATFORM	cpc464\n\tCPC_MODE	$mode" . ( $mode eq '1_MONO' ? '' : "\n\tCPC_PALETTE	0,26,6,24" ) );
    is( scalar( @$cells ) - 1, 9, "$name: a number for each different cell" );
    like( slurp( "$r->{gen}/game_data.h" ), qr/^#define CELL_MAP_CELL_SIZE\s+$size$/m, "$name: the size of a cell in game_data.h" );
}

# -stay, -rules, -low
{
    my $t = game( store => [ 'CELLMAP' ] );
    my $r = run_datagen( $t, platform => 'cpc6128', dump => 1 );
    is( $r->{status}, 0, '-stay: datagen exits 0' ) or diag( $r->{err} );
    my $all_state;
    eval( slurp( "$r->{gen}/internal_state.dmp" ) =~ s/^\$all_state/\$all_state/r );
    my %screen = map { $_->{'name'} => $_ } @{ $all_state->{'screens'} };
    is_deeply( [ map { [ map { $_->{'name'} } @{ $screen{ $_->[ 0 ] }{'btiles'} } ] } @SCREENS ], \@STAY, '-stay: the BTILEs that stay' );
    unlike( slurp( "$r->{gen}/datasets/dataset_0.src/main.c" ), qr/btile_Flip_/, '-stay: a BTILE that is only in grids is not in the dataset' );
    like( slurp( "$r->{gen}/datasets/dataset_0.src/main.c" ), qr/btile_Wall_/, '-stay: one that is also a BTILE that stays, is' );

    my @do = map { my $s = $screen{ $_->[ 0 ] };
        [ map { @{ $all_state->{'all_rules'}[ $_ ]{'do'} } } @{ $s->{'rules'}{'enter_screen'} } ] } @SCREENS;
    is_deeply( \@do, [ [ "DISABLE_BTILE\t0", "SET_USER_FLAG\t3", "ENABLE_BTILE\t5" ], [ "DISABLE_BTILE\t0" ], [ "DISABLE_BTILE\t1", "SET_USER_FLAG\t5" ] ],
        '-rules: the number of each BTILE in its screen' );

    my %def = slurp( "$r->{gen}/game_data.h" ) =~ /^#define (CELL_MAP_\w+)\s+(\d+)$/mg;
    is_deeply( \%def, { CELL_MAP_CELL_SIZE => 8, CELL_MAP_NUM_CELLS => 9, CELL_MAP_MAX_CELLS => 9, CELL_MAP_GRID_CELLS => $ROWS * $COLS,
        CELL_MAP_LOW_SIZE => 9 * 8 + 2 * $ROWS * $COLS + 10 }, '-low: the sizes in game_data.h' );
    like( slurp( "$r->{gen}/features.h" ), qr/^#define BUILD_FEATURE_CELL_MAPS$/m, '-low: BUILD_FEATURE_CELL_MAPS' );
}

# -groups: 3 screens of 200 cells of their own, and one BTILE, drawn last, that
# is in all of them
my $n = 0;
my %many = map { my $s = $_; ( "Many$s" => [ map { [ map { $n++; sprintf( '%04x%04x%02x%02x%02x7e', $n * 7919 % 65536, $n * 104729 % 65536, $n % 251, $n % 13, $s ) } 1 .. 20 ] } 1 .. 10 ] ) } 1 .. 3;
my @many_screens = map { [ $_ == 1 ? 'Main' : "S$_", $_ - 1, "OBSTACLE NAME=M BTILE=Many$_ ROW=1 COL=1", 'OBSTACLE NAME=P BTILE=Post ROW=15 COL=3' ] } 1 .. 3;
{
    my ( $r, $cells ) = same_pictures( '-groups', 8, tiles => \%many, screens => \@many_screens, rules => '' );
    is( scalar( @$cells ) - 1, 602, '-groups: 602 cells' );
    my @post = map { ( grid( $r, "${_}_", 0 ) )[ 0 ][ 14 * $COLS + 2 ] } 0 .. 2;
    ok( ( $post[ 0 ] < 256 and $post[ 0 ] == $post[ 1 ] and $post[ 1 ] == $post[ 2 ] ), '-groups: a cell of all the screens has a number below 256' );

    my $other = run_game( '-seed', 1, tiles => \%many, screens => \@many_screens, rules => '', seed => 12345 );
    is( gen_diff( $r->{gen}, $other->{gen} ), undef, '-seed: the same output with another hash seed' );
}

# -packing, on -groups
foreach my $algorithm ( qw( Jigsaw Greedy Chain ) ) {
    local $ENV{'RAGE1_TEST_PACKING'} = $algorithm;
    my ( $r, $cells ) = same_pictures( "-packing ($algorithm)", 8, tiles => \%many, screens => \@many_screens, rules => '' );
    is( scalar( @$cells ) - 1, 602, "-packing ($algorithm): 602 cells" );
    is( ( slurp( "$r->{gen}/features.h" ) =~ /^#define BUILD_FEATURE_CELL_MAPS_CHAIN$/m ) ? 1 : 0, $algorithm eq 'Chain' ? 1 : 0,
        "-packing ($algorithm): BUILD_FEATURE_CELL_MAPS_CHAIN" );
    my ( $lines ) = $r->{out} =~ /^(  packing of .*?\n)Writing/ms;
    like( $lines // '', qr/^  packing of the cell maps: Jigsaw [\d,]+, Greedy [\d,]+, Chain [\d,]+ bytes: $algorithm selected by RAGE1_TEST_PACKING$/m, "-packing ($algorithm): the line of the cell maps" );
}
{
    my $t = game( store => [ 'CELLMAP' ] );
    my $r = run_datagen( $t, platform => 'cpc6128' );
    my ( $lines ) = $r->{out} =~ /^(  packing of .*?\n)Writing/ms;
    is( $lines, join( '', map { "  packing of $_\n" }
        'the BTILEs in the program: Jigsaw 8, Greedy 8 bytes: Jigsaw selected',
        'the cell maps: Jigsaw 53, Greedy 52, Chain 57 bytes: Greedy selected',
        'dataset_0: Jigsaw 46, Greedy 42 bytes: Greedy selected',
        'dataset_1: Jigsaw 23, Greedy 23 bytes: Jigsaw selected',
        'the game: Greedy for the cell maps, 1 dataset; Jigsaw for the BTILEs in the program, 1 dataset: 125 bytes' ) . "  pointers of the BTILEs: 32 bytes without sharing them, 26 shared\n",
        '-packing: what the build says' );
    is( slurp( "$r->{gen}/packing.txt" ) =~ s/^/  /gmr, ( $lines =~ /^(  packing of the game: .*)/ms )[ 0 ], '-packing: the lines for make mem' );
}

# -zx48-many
{
    my @screens = map { [ @{ $many_screens[ $_ ] }, $_ == 2 ? ( 'OBSTACLE NAME=N BTILE=Many1 ROW=11 COL=11' ) : () ] } 0 .. 2;
    my ( $r, $cells ) = same_pictures( '-zx48-many', 8, tiles => \%many, screens => \@screens, rules => '', attrs => 1, platform => 'zx48', config => 'PLATFORM	zx48' );
    is( scalar( @$cells ) - 1, 602, '-zx48-many: 602 cells' );
    my %n = map { $_ => 1 } grep { $_ } @{ ( grid( $r, '', 2 ) )[ 0 ] };
    cmp_ok( scalar( keys %n ), '>', 256, '-zx48-many: a screen with more than 256' );
}

# -zx48-255, -zx48-256: grid(), in same_pictures(), checks the bytes of a number
foreach my $c ( [ 255, 5, 11 ], [ 256, 4, 14 ] ) {
    my ( $cells, $rows, $cols ) = @$c;	# 200 of Many1, and the rest
    my ( undef, $got ) = same_pictures( "-zx48-$cells", 8, platform => 'zx48', config => 'PLATFORM	zx48', attrs => 1, rules => '',
        tiles => { Many1 => $many{'Many1'}, Fill => [ map { [ @$_[ 0 .. $cols - 1 ] ] } @{ $many{'Many2'} }[ 0 .. $rows - 1 ] ] },
        screens => [ [ 'Main', 0, 'OBSTACLE NAME=M1 BTILE=Many1 ROW=1 COL=1', 'OBSTACLE NAME=M2 BTILE=Fill ROW=11 COL=1' ] ] );
    is( scalar( @$got ) - 1, $cells, "-zx48-$cells: $cells cells" );
}

# -seed: Named has another number, so each of these is a new rule
{
    my $rules = join( '', map { rule( 'Main', "CHECK USER_FLAG_IS_SET $_->[ 1 ]", 'DO ENABLE_BTILE Named' ) =~ s/enter_screen/$_->[ 0 ]/r }
        [ enter_screen => 1 ], [ exit_screen => 2 ], [ game_loop => 3 ] );
    my ( $r, @others ) = map { run_game( '-seed', 1, rules => $rules, seed => $_ ) } 0 .. 4;
    is( gen_diff( $r->{gen}, $_->{gen} ), undef, '-seed: the same output with new rules in three tables' ) foreach @others;
}

# -none
{
    my @screens = ( [ 'Main', 0, 'DECORATION NAME=D1 BTILE=Dot ROW=12 COL=12' ] );
    my ( $off, $on ) = map { run_game( '-none', $_, screens => \@screens, rules => '' ) } 0, 1;
    unlink( "$_->{gen}/screen_store" ) foreach $off, $on;	# the SCREEN_STORE of the game, if it has one: they differ in that
    is( gen_diff( $off->{gen}, $on->{gen} ), undef, '-none: no plain obstacles: the output without it' );
}

# -default
foreach my $platform ( qw( cpc6128 cpc464 zx48 zx128 ) ) {
    my %o = ( platform => $platform, config => "PLATFORM	$platform", rules => '' );
    my ( $off, $on ) = map { run_game( "-default ($platform)", 0, %o, store => $_ ) } [], [ 'BTILE' ];
    unlink( "$_->{gen}/screen_store" ) foreach $off, $on;	# the SCREEN_STORE of the game, if it has one: they differ in that
    is( gen_diff( $off->{gen}, $on->{gen} ), undef, "-default ($platform): BTILE is the output without it" );
}
{
    my ( $maps, $last ) = map { run_game( '-default', 0, store => $_ ) } [ 'CELLMAP' ], [ 'BTILE', 'CELLMAP' ];
    is( gen_diff( $maps->{gen}, $last->{gen} ), undef, '-default: the last SCREEN_STORE wins' );
}

# the errors
sub error_is {
    my ( $name, $re, %o ) = @_;
    my $r = run_datagen( game( store => [ 'CELLMAP' ], %o ), platform => $o{platform} // 'cpc6128' );
    isnt( $r->{status}, 0, "$name: datagen fails" );
    like( $r->{err}, $re, "$name: the message" );
}
# -big: 256 cells, and one more
{
    my @full = ( 'Main', 0, 'OBSTACLE NAME=M1 BTILE=Many1 ROW=1 COL=1', 'OBSTACLE NAME=M2 BTILE=Fill ROW=11 COL=1' );
    my %o = ( tiles => { Many1 => $many{'Many1'}, Fill => [ map { [ @$_[ 0 .. 13 ] ] } @{ $many{'Many2'} }[ 0 .. 3 ] ] }, rules => '' );
    same_pictures( '-big', 8, %o, screens => [ \@full ] );
    error_is( '-big', qr/Screen 'Main': the grid of its cell map has 257 different cells, and the most is 256/, %o,
        screens => [ [ @full, 'OBSTACLE NAME=D BTILE=Dot ROW=15 COL=1' ] ] );
}
error_is( '-events', qr/^RULE: .*: DO DISABLE_BTILE can't be in a rule with WHEN GAME_EVENT/m,
    rules => rule( undef, 'CHECK USER_FLAG_IS_SET 1', 'DO DISABLE_BTILE Door' ) );
{
    my $t = game( store => [ 'CELLMAP' ], config => 'PLATFORM	zx128' );
    edit_file( $t, 'btiles/Wall.gdata', 'INK_WHITE \| PAPER_BLACK', 'INK_WHITE + PAPER_BLACK' );
    my $r = run_datagen( $t, platform => 'zx128' );
    isnt( $r->{status}, 0, '-attr: datagen fails' );
    like( $r->{err}, qr/^SCREEN_STORE CELLMAP: Btile 'Wall': cannot read the attribute 'INK_WHITE \+ PAPER_BLACK' \('INK_WHITE\+PAPER_BLACK'\)$/m, '-attr: the message' );
}
error_is( '-bad', qr{^SCREEN_STORE: .*Game\.gdata, line \d+: SCREEN_STORE must be BTILE or CELLMAP$}m, store => [ 'CELLS' ] );

done_testing();
