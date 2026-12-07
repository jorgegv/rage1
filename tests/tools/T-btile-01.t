#!/usr/bin/env perl
# T-btile-01: btile cell-data deduplication in lib/RAGE/BTileUtils.pm
# (doc/testing/TEST-PLAN.md §5.2).
#
# Properties, checked on btile_deduplicate_arena_best (what datagen uses) and
# on the two algorithms it picks from (algo2, jigsaw):
#   - one offset per input cell, and for every cell i the 8 bytes of the
#     arena at off[i] are the cell's original bytes;
#   - the arena is never larger than the input; for best and algo2 it also
#     holds at most 8 bytes per distinct cell (a duplicate cell costs
#     nothing; jigsaw alone does not promise that: on 10 identical cells it
#     keeps a 15-byte arena, and best then picks algo2's 8 bytes);
#   - the result is the same for any Perl hash seed: XFAIL D-02.
#
# Inputs: synthetic cell sets, and the cells of every btile of the two
# datagen state dumps in misc/experiments/cbd_compress/ (copied, as 8 hex bytes per cell,
# into fixtures/btile/<game>.cells; see the first line of each file).

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/../../lib";
use Test::More;

require RAGE::BTileUtils;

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
);

# checks the properties for one algorithm on one cell set; returns the arena size
sub check_dedupe {
    my ( $set, $name, $cells ) = @_;
    my ( $offsets, $arena ) = layout( $cells );
    my ( $off, $comp ) = $algo{ $name }->( [ @$offsets ], [ @$arena ] );
    my %distinct = map { key( @$_ ) => 1 } @$cells;

    is( scalar( @$off ), scalar( @$cells ), "$set/$name: one offset per cell" );
    my @bad = grep {
        my $o = $off->[ $_ ];
        not( defined( $o ) and $o =~ /^\d+$/ and $o + 7 <= $#$comp
            and key( @$comp[ $o .. $o + 7 ] ) eq key( @{ $cells->[ $_ ] } ) )
    } 0 .. $#$cells;
    is_deeply( \@bad, [], "$set/$name: arena[off[i]..off[i]+7] equals cell i for every cell" );
    cmp_ok( scalar( @$comp ), '<=', scalar( @$arena ), "$set/$name: arena not larger than the input" );
    cmp_ok( scalar( @$comp ), '<=', 8 * keys( %distinct ), "$set/$name: arena at most 8 bytes per distinct cell" )
        if $name ne 'jigsaw';
    return scalar( @$comp );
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
}

# exact sizes that follow from the input
is( $size{'identical'}{'best'}, 8, 'identical: best stores the cell once (8 bytes)' );
is( $size{'no-overlap'}{'best'}, 8 * 16, 'no-overlap: best stores 16 full cells' );
is( $size{'chain'}{'algo2'}, 27, 'chain: algo2 overlaps each cell by 7 bytes (27 bytes)' );
is( $size{'chain'}{'best'}, 27, 'chain: best is the 27-byte minimum' );

# same result for any hash seed (D-02): best is run in fresh perls with fixed
# seeds and deterministic key order (PERL_PERTURB_KEYS=2), so the outcome does
# not depend on the environment.  On Perl 5.44 seeds 0-3 already give 4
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
my ( $o, $a ) = btile_deduplicate_arena_best( \@offsets, \@arena );
print join( ',', @$o ), ';', join( ',', @$a ), "\n";
EOF
foreach my $game ( qw( default mapgen ) ) {
    my %results;
    foreach my $seed ( 0 .. 5 ) {
        local $ENV{PERL_HASH_SEED} = $seed;
        local $ENV{PERL_PERTURB_KEYS} = 2;
        open( my $fh, '-|', $^X, "-I$lib", '-e', $child, "$fixdir/$game.cells" ) or die "fork: $!";
        my $out = do { local $/; <$fh> } // '';
        close( $fh );
        is( $?, 0, "$game: best runs with PERL_HASH_SEED=$seed" );
        $results{ $out }++;
    }
    TODO: {
        local $TODO = 'D-02: dedupe output depends on Perl hash order';
        is( scalar( keys %results ), 1, "$game: best gives the same offsets and arena for hash seeds 0-5" );
    }
}

done_testing();
