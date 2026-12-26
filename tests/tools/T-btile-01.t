#!/usr/bin/env perl
# T-btile-01: btile cell-data deduplication in lib/RAGE/BTileUtils.pm
# (doc/testing/TEST-PLAN.md §5.2).
#
# Properties, checked on btile_deduplicate_arena_best (what datagen uses) and
# on the three algorithms it picks from (algo2, jigsaw, greedy):
#   - one offset per input cell, and for every cell i the 8 bytes of the
#     arena at off[i] are the cell's original bytes;
#   - the arena is never larger than the input; for best, algo2 and greedy it
#     also holds at most 8 bytes per distinct cell (a duplicate cell costs
#     nothing; jigsaw alone does not promise that: on 10 identical cells it
#     keeps a 15-byte arena, and best then picks 8 bytes);
#   - best's arena is the smallest of the three;
#   - the result is the same for any Perl hash seed (D-02, fixed in #217).
#
# Inputs: synthetic cell sets, and the cells of every btile of the two
# datagen state dumps in misc/experiments/cbd_compress/ (copied, as 8 hex bytes per cell,
# into fixtures/btile/<game>.cells; see the first line of each file).
#
# 16-byte cells (CPC mode 1, #351): the same properties with the cell size
# given (16 bytes per cell read and per distinct cell), on synthetic 16-byte
# sets and on the fixtures' cells packed as mode 1 cells by RAGE::CPCGfx (as
# datagen's mode 1 backend packs a 2-colour btile).  The cell size given as 8
# gives the same result as no cell size (ZX and mode 1 mono).  And 32-byte
# cells (CPC mode 0), on synthetic sets.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/../../lib";
use File::Temp qw( tempdir );
use Test::More;

require RAGE::BTileUtils;
use RAGE::CPCGfx;

my $lib    = "$FindBin::Bin/../../lib";
my $fixdir = "$FindBin::Bin/fixtures/btile";

sub load_cells {
    my $file = shift;
    open( my $fh, '<', $file ) or die "$file: $!";
    my @cells;
    while ( my $line = <$fh> ) {
        next if $line =~ /^#/;
        my @bytes = map { hex } split( ' ', $line );
        die "$file:$.: not 8 bytes\n" if @bytes != 8;
        push @cells, \@bytes;
    }
    close( $fh );
    return \@cells;
}

# the uncompressed layout datagen builds: cells back to back, offsets 0, 8, 16...
sub layout {
    my $cells = shift;
    my ( @offsets, @arena );
    foreach my $c ( @$cells ) {
        push @offsets, scalar( @arena );
        push @arena, @$c;
    }
    return ( \@offsets, \@arena );
}

sub key { join( ',', @_ ) }

my %algo = (
    best   => \&btile_deduplicate_arena_best,
    algo2  => \&btile_deduplicate_arena_algo2,
    jigsaw => \&btile_deduplicate_arena_jigsaw,
    greedy => \&btile_deduplicate_arena_greedy,
);

# checks the properties for one algorithm on one cell set of $cs-byte cells
# (the cell size is passed to the algorithm only when it is not 8); returns
# the arena size
sub check_dedupe {
    my ( $set, $name, $cells, $cs ) = @_;
    $cs //= 8;
    my ( $offsets, $arena ) = layout( $cells );
    my ( $off, $comp ) = $algo{ $name }->( [ @$offsets ], [ @$arena ], ( $cs != 8 ? $cs : () ) );
    my %distinct = map { key( @$_ ) => 1 } @$cells;
    my $last = $cs - 1;

    is( scalar( @$off ), scalar( @$cells ), "$set/$name: one offset per cell" );
    my @bad = grep {
        my $o = $off->[ $_ ];
        not( defined( $o ) and $o =~ /^\d+$/ and $o + $last <= $#$comp
            and key( @$comp[ $o .. $o + $last ] ) eq key( @{ $cells->[ $_ ] } ) )
    } 0 .. $#$cells;
    is_deeply( \@bad, [], "$set/$name: arena[off[i]..off[i]+$last] equals cell i for every cell" );
    cmp_ok( scalar( @$comp ), '<=', scalar( @$arena ), "$set/$name: arena not larger than the input" );
    cmp_ok( scalar( @$comp ), '<=', $cs * keys( %distinct ), "$set/$name: arena at most $cs bytes per distinct cell" )
        if $name ne 'jigsaw';
    return scalar( @$comp );
}

sub check_best {
    my ( $set, $size ) = @_;
    my ( $min ) = sort { $a <=> $b } map { $size->{ $_ } } grep { $_ ne 'best' } keys %$size;
    is( $size->{'best'}, $min, "$set: best is the smallest of the algorithms" );
}

# synthetic sets
my %sets;
$sets{'one-cell'} = [ [ 1 .. 8 ] ];
$sets{'identical'} = [ map { [ 0x18, 0x3c, 0x7e, 0xff, 0xff, 0x7e, 0x3c, 0x18 ] } 1 .. 10 ];
# no suffix of any cell equals a prefix of another: the arena must be 8 bytes per cell
$sets{'no-overlap'} = [ map { [ 0x80 + $_, ( 1 ) x 6, 0x40 + $_ ] } 0 .. 15 ];
# cell k = bytes k..k+7: consecutive cells overlap by 7 bytes, so 20 cells fit in 27 bytes
$sets{'chain'} = [ map { [ $_ .. $_ + 7 ] } 0 .. 19 ];
# chain cells mixed with repeats of earlier cells
$sets{'chain-repeats'} = [ map { [ $_ % 7 .. $_ % 7 + 7 ] } 0 .. 29 ];
# two-symbol alphabet: many partial overlaps and duplicates (fixed seed)
srand( 1 );
$sets{'binary-random'} = [ map { [ map { int( rand( 2 ) ) } 1 .. 8 ] } 1 .. 200 ];
# four strings of 14 bytes, in three cells each, the second and the third one
# starting 3 bytes after the one before.  Every cell starts and ends with 1, so
# any two can be joined by 1 byte.  The most that can be shared is 5 bytes in the two
# joins of each string, and 1 between strings: 12 * 8 - 8 * 5 - 3 = 53 bytes
my @strings = map { my $n = 16 * $_; [ 1, $n + 1, $n + 2, 1, $n + 3, $n + 4, 1, 1, $n + 5, $n + 6, 1, $n + 7, $n + 8, 1 ] } 1 .. 4;
$sets{'strings'} = [ map { my $k = $_ * 3; map { [ @$_[ $k .. $k + 7 ] ] } @strings } 0 .. 2 ];
srand( 2 );
$sets{'random'} = [ map { [ map { int( rand( 256 ) ) } 1 .. 8 ] } 1 .. 50 ];
foreach my $game ( qw( default mapgen ) ) {
    $sets{ $game } = load_cells( "$fixdir/$game.cells" );
}
is( scalar( @{ $sets{'default'} } ), 67, 'default.cells: 67 cells' );
is( scalar( @{ $sets{'mapgen'} } ), 102, 'mapgen.cells: 102 cells' );

my %size;
foreach my $set ( sort keys %sets ) {
    foreach my $name ( sort keys %algo ) {
        $size{ $set }{ $name } = check_dedupe( $set, $name, $sets{ $set } );
    }
    check_best( $set, $size{ $set } );
}

# exact sizes that follow from the input
is( $size{'identical'}{'best'}, 8, 'identical: best stores the cell once (8 bytes)' );
is( $size{'no-overlap'}{'best'}, 8 * 16, 'no-overlap: best stores 16 full cells' );
is( $size{'chain'}{'algo2'}, 27, 'chain: algo2 overlaps each cell by 7 bytes (27 bytes)' );
is( $size{'chain'}{'best'}, 27, 'chain: best is the 27-byte minimum' );

is( $size{'strings'}{'best'}, 53, 'strings: best is the 53-byte minimum' );
# from the output, not from the input: greedy's; jigsaw gives 454 and 630
is( $size{'default'}{'best'}, 448, 'default: best gives 448 bytes' );
is( $size{'mapgen'}{'best'}, 596, 'mapgen: best gives 596 bytes' );

# the cell size given as 8 is the default: same offsets and arena
foreach my $game ( qw( default mapgen ) ) {
    my ( $offsets, $arena ) = layout( $sets{ $game } );
    is_deeply( [ btile_deduplicate_arena_best( [ @$offsets ], [ @$arena ], 8 ) ],
        [ btile_deduplicate_arena_best( [ @$offsets ], [ @$arena ] ) ],
        "$game: best with cell size 8 = best without a cell size" );
}

# 16-byte cells (CPC mode 1, #351)
my %sets16;
$sets16{'one-cell'} = [ [ 1 .. 16 ] ];
$sets16{'identical'} = [ map { [ ( 0xf0 ) x 8, ( 0x30 ) x 8 ] } 1 .. 10 ];
# no suffix of any cell equals a prefix of another: 16 bytes per cell
$sets16{'no-overlap'} = [ map { [ 0x80 + $_, ( 1 ) x 14, 0x40 + $_ ] } 0 .. 15 ];
# cell k = bytes k..k+15: consecutive cells overlap by 15 bytes, 20 cells in 35 bytes
$sets16{'chain'} = [ map { [ $_ .. $_ + 15 ] } 0 .. 19 ];
$sets16{'chain-repeats'} = [ map { [ $_ % 7 .. $_ % 7 + 15 ] } 0 .. 29 ];
# cells whose 8-byte halves repeat other cells' halves: an 8-byte dedupe of
# these would point cells at the wrong second half
$sets16{'shared-halves'} = [ map { my ( $a, $b ) = ( $_ % 3, int( $_ / 3 ) ); [ ( 0x10 + $a ) x 8, ( 0x20 + $b ) x 8 ] } 0 .. 8 ];
srand( 3 );
$sets16{'binary-random'} = [ map { [ map { int( rand( 2 ) ) } 1 .. 16 ] } 1 .. 60 ];   # 200 as for 8 bytes takes jigsaw 4 s
srand( 4 );
$sets16{'random'} = [ map { [ map { int( rand( 256 ) ) } 1 .. 16 ] } 1 .. 50 ];
# the fixtures' 1 bpp cells as RAGE::CPCGfx packs them for a 2-colour mode 1 btile
foreach my $game ( qw( default mapgen ) ) {
    $sets16{"$game-mode1"} = [ map {
        my $cell = $_;
        my @pen = map { my $b = $_; [ map { ( $b >> ( 7 - $_ ) ) & 1 } 0 .. 7 ] } @$cell;
        my @transp = map { [ ( 0 ) x 8 ] } 1 .. 8;
        RAGE::CPCGfx::tile_bytes( \@pen, \@transp, 1, 1, 1 );
    } @{ $sets{ $game } } ];
}
is( scalar( grep { @$_ != 16 } map { @{ $sets16{ $_ } } } keys %sets16 ), 0, '16-byte sets: every cell is 16 bytes' );

my %size16;
foreach my $set ( sort keys %sets16 ) {
    foreach my $name ( sort keys %algo ) {
        $size16{ $set }{ $name } = check_dedupe( "$set/16", $name, $sets16{ $set }, 16 );
    }
    check_best( "$set/16", $size16{ $set } );
}
is( $size16{'identical'}{'best'}, 16, 'identical/16: best stores the cell once (16 bytes)' );
is( $size16{'no-overlap'}{'best'}, 16 * 16, 'no-overlap/16: best stores 16 full cells' );
is( $size16{'chain'}{'algo2'}, 35, 'chain/16: algo2 overlaps each cell by 15 bytes (35 bytes)' );
is( $size16{'chain'}{'best'}, 35, 'chain/16: best is the 35-byte minimum' );
foreach my $game ( qw( default mapgen ) ) {
    cmp_ok( $size16{"$game-mode1"}{'best'}, '<', 16 * scalar( @{ $sets{ $game } } ),
        "$game-mode1/16: best stores fewer bytes than the cells" );
}

# 32-byte cells (CPC mode 0)
my %sets32;
$sets32{'one-cell'} = [ [ 1 .. 32 ] ];
$sets32{'identical'} = [ map { [ ( 0xf0 ) x 16, ( 0x30 ) x 16 ] } 1 .. 10 ];
$sets32{'no-overlap'} = [ map { [ 0x80 + $_, ( 1 ) x 30, 0x40 + $_ ] } 0 .. 15 ];
# as 'strings': three cells every 3 bytes of 38, 29 bytes shared in each join
@strings = map { my $n = 64 * $_; my @s = map { $n + $_ } 0 .. 37; $s[ $_ ] = 1 foreach 0, 3, 6, 31, 34, 37; [ @s ] } 1 .. 3;
$sets32{'strings'} = [ map { my $k = $_ * 3; map { [ @$_[ $k .. $k + 31 ] ] } @strings } 0 .. 2 ];
srand( 5 );
$sets32{'binary-random'} = [ map { [ map { int( rand( 2 ) ) } 1 .. 32 ] } 1 .. 20 ];
my %size32;
foreach my $set ( sort keys %sets32 ) {
    $size32{ $set }{ $_ } = check_dedupe( "$set/32", $_, $sets32{ $set }, 32 ) foreach sort keys %algo;
    check_best( "$set/32", $size32{ $set } );
}
is( $size32{'identical'}{'best'}, 32, 'identical/32: best stores the cell once (32 bytes)' );
is( $size32{'no-overlap'}{'best'}, 32 * 16, 'no-overlap/32: best stores 16 full cells' );
is( $size32{'strings'}{'best'}, 9 * 32 - 6 * 29 - 2, 'strings/32: best is the 112-byte minimum' );

# same result for any hash seed (D-02): best is run in fresh perls with fixed
# seeds and deterministic key order (PERL_PERTURB_KEYS=2), so the outcome does
# not depend on the environment.  Before #217, on Perl 5.44 seeds 0-3 gave 4
# different results for each fixture; seeds 0-5 leave a margin for other Perl
# versions, where a different hash function could make some seeds agree
my $child = <<'EOF';
use strict; use warnings;
require RAGE::BTileUtils;
my ( @offsets, @arena );
open( my $fh, '<', $ARGV[0] ) or die "$ARGV[0]: $!";
while ( <$fh> ) {
    next if /^#/;
    push @offsets, scalar( @arena );
    push @arena, map { hex } split;
}
my ( $o, $a ) = btile_deduplicate_arena_best( \@offsets, \@arena, $ARGV[1] );
print join( ',', @$o ), ';', join( ',', @$a ), "\n";
EOF
# and with 16-byte cells, on default's mode 1 cells (one cell per line in a
# temporary file; mapgen's are left out: about 1.5 s a run)
my $tmp = tempdir( CLEANUP => 1 );
open( my $fh16, '>', "$tmp/default-mode1.cells" ) or die "$tmp/default-mode1.cells: $!";
print $fh16 map { join( ' ', map { sprintf( '%02x', $_ ) } @$_ ) . "\n" } @{ $sets16{'default-mode1'} };
close( $fh16 );
foreach my $case ( [ 'default', "$fixdir/default.cells" ], [ 'mapgen', "$fixdir/mapgen.cells" ],
                   [ 'default-mode1/16', "$tmp/default-mode1.cells", 16 ] ) {
    my ( $game, $file, @cs ) = @$case;
    my %results;
    foreach my $seed ( 0 .. 5 ) {
        local $ENV{PERL_HASH_SEED} = $seed;
        local $ENV{PERL_PERTURB_KEYS} = 2;
        open( my $fh, '-|', $^X, "-I$lib", '-e', $child, $file, @cs ) or die "fork: $!";
        my $out = do { local $/; <$fh> } // '';
        close( $fh );
        is( $?, 0, "$game: best runs with PERL_HASH_SEED=$seed" );
        $results{ $out }++;
    }
    is( scalar( keys %results ), 1, "$game: best gives the same offsets and arena for hash seeds 0-5" );
}

done_testing();
