#!/usr/bin/env perl
# T-ci-01: the nightly tier C shards run every scenario once
# (.github/workflows/test-full.yaml, job cpc; doc/testing/TEST-PLAN.md §9; #445)
#
# The cpc job of test-full.yaml is a matrix: each entry's 'vars' are the make
# variables of its 'make test-cpc' (CPC_PLATFORM, CPC_MEDIA, CPC_TAPE).  For
# each entry, tests/cpc/run.sh with those variables and CPC_LIST=1 lists the
# scenarios it would run; every scenario of tests/cpc/ (a directory with a
# test.conf) must be in exactly one list, and no list may name anything else.
# Also checked: fail-fast is off, the job's make step uses the entry's vars
# and its results artifact is named after the shard.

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
    delete @ENV{qw( ONLY CPC_TAPE CPC_PLATFORM CPC_MEDIA )};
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

done_testing();
