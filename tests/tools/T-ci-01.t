#!/usr/bin/env perl
# T-ci-01: the shards of the nightly jobs leave nothing out
# (.github/workflows/test-full.yaml; doc/testing/TEST-PLAN.md §9; #445)
#
# The cpc job of test-full.yaml is a matrix: each entry's 'vars' are the make
# variables of its 'make test-cpc' (CPC_PLATFORM, CPC_MEDIA, CPC_TAPE, SHARD).  For
# each entry, tests/cpc/run.sh with those variables and CPC_LIST=1 lists the
# scenarios it would run; every scenario of tests/cpc/ (a directory with a
# test.conf) must be in exactly one list, and no list may name anything else.
# Also checked: fail-fast is off, the job's make step uses the entry's vars
# and its results artifact is named after the shard.
#
# The build and soak jobs: the build matrix runs every tier with builds, with
# both PARTs of tier B, and wherever SHARD=i/n is used all of 1/n to n/n are.

use strict;
use warnings;
use FindBin;
use File::Spec;
use Test::More;
use YAML qw( LoadFile );

my $root = File::Spec->rel2abs( "$FindBin::Bin/../.." );
my $wf   = LoadFile( "$root/.github/workflows/test-full.yaml" );
my $job  = $wf->{jobs}{cpc};
ok( $job, 'test-full.yaml has a cpc job' ) or BAIL_OUT( 'no cpc job' );

is( $job->{strategy}{'fail-fast'}, 'false', 'fail-fast is off: every shard runs' );
my @shards = @{ $job->{strategy}{matrix}{include} // [] };
ok( scalar @shards >= 2, 'the cpc job is a matrix of shards' );

my @steps = @{ $job->{steps} // [] };
ok( ( grep { ( $_->{run} // '' ) =~ /^make test-cpc \$\{\{ matrix\.vars \}\}\s*$/ } @steps ) == 1,
    'one step runs make test-cpc with the shard\'s vars' );
ok( ( grep { ( $_->{with}{name} // '' ) =~ /\$\{\{ matrix\.shard \}\}/ } @steps ) == 1,
    'the results artifact is named after the shard' );

# every tier C scenario
opendir( my $dh, "$root/tests/cpc" ) or die "tests/cpc: $!";
my @all = sort map { "C-$_" } grep { -f "$root/tests/cpc/$_/test.conf" } readdir( $dh );
closedir( $dh );
ok( scalar @all > 0, 'tier C scenarios found' );
my %where = map { $_ => [] } @all;

for my $s ( @shards ) {
    my $name = $s->{shard} // '(no name)';
    my %env;
    for my $kv ( split ' ', $s->{vars} // '' ) {
        my ( $k, $v ) = $kv =~ /^([A-Z_]+)=(.*)$/ or do { fail( "$name: bad vars entry '$kv'" ); next };
        $env{$k} = $v;
    }
    # only the shard's own variables reach run.sh
    local %ENV = %ENV;
    delete @ENV{qw( ONLY CPC_TAPE CPC_PLATFORM CPC_MEDIA SHARD )};
    @ENV{ keys %env } = values %env;
    $ENV{CPC_LIST} = 1;
    my @ids = `'$root/tests/cpc/run.sh' 2>&1`;
    is( $?, 0, "$name: run.sh lists its scenarios" ) or diag( @ids );
    chomp( @ids );
    for my $id ( @ids ) {
        if ( exists $where{$id} ) { push @{ $where{$id} }, $name }
        else                      { fail( "$name: lists '$id', not a tier C scenario" ) }
    }
}

my @none = grep { !@{ $where{$_} } } @all;
my @more = grep { @{ $where{$_} } > 1 } @all;
ok( !@none, 'every scenario is in a shard' ) or diag( "in no shard: @none" );
ok( !@more, 'no scenario is in two shards' )
    or diag( join( "\n", map { "$_ in: @{ $where{$_} }" } @more ) );

# the build job: each tier -> the variables it runs with
my $build = $wf->{jobs}{build};
is( $build->{strategy}{'fail-fast'}, 'false', 'build: fail-fast is off' );
ok( ( grep { ( $_->{run} // '' ) =~ /^for t in \$\{\{ matrix\.tiers \}\}; do \$\{\{ matrix\.vars \}\} make "\$t" \|\| rc=1; done$/m } @{ $build->{steps} } ) == 1,
    'build: one step runs the shard\'s tiers' );
my %goal;
for my $s ( @{ $build->{strategy}{matrix}{include} // [] } ) {
    my %v = map { split /=/, $_, 2 } split ' ', $s->{vars} // '';
    push @{ $goal{$_} }, \%v for split ' ', $s->{tiers} // '';
}
is( join( ' ', sort keys %goal ), 'test-build test-integration test-perf test-soak test-tools test-units',
    'build: every tier is in a shard' );
my %part;
push @{ $part{ $_->{PART} // '(all)' } }, $_->{SHARD} // '1/1' for @{ $goal{'test-build'} // [] };
is( join( ' ', sort keys %part ), 'native variants', 'build: both parts of tier B' );
ok( !( grep { $_->{PART} eq 'variants' && !( $_->{FULL} && $_->{BUILD_ONLY} ) } @{ $goal{'test-build'} // [] } ),
    'build: tier B has the forced builds (B-21), booted in emu' );
ok( !( grep { !$_->{BUILD_ONLY} } map { @{ $goal{$_} // [] } } qw( test-units test-integration test-perf test-soak ) ),
    'build: tiers U, I and P only build' );
ok( !( grep { !$_->{FULL} } @{ $goal{'test-units'} // [] } ), 'build: tier U is the full matrix' );

# the soak job: its step's SHARD=<matrix.shard>/n
my $soak = $wf->{jobs}{soak};
is( $soak->{strategy}{'fail-fast'}, 'false', 'soak: fail-fast is off' );
my ( $of ) = map { ( $_->{run} // '' ) =~ m{make test-soak SHARD=\$\{\{ matrix\.shard \}\}/(\d+)} } @{ $soak->{steps} };

# all of 1/n to n/n, once
sub whole {
    my ( $name, @shards ) = @_;
    my ( $n ) = ( $shards[0] // '' ) =~ m{/(\d+)$};
    is( join( ' ', sort @shards ), join( ' ', sort map { "$_/$n" } 1 .. ( $n // 0 ) ), "$name: every SHARD, once" );
}
whole( "build, tier B, PART=$_", @{ $part{$_} } ) for sort keys %part;
whole( 'build, tier U', map { $_->{SHARD} // '(none)' } @{ $goal{'test-units'} // [] } );
whole( 'soak', map { "$_/" . ( $of // '?' ) } @{ $soak->{strategy}{matrix}{shard} // [] } );

done_testing();
