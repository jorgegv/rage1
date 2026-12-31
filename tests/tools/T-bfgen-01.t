#!/usr/bin/env perl
# T-bfgen-01: tools/generate_banked_function_defs.pl
# (doc/testing/TEST-PLAN.md §5.3).
#
# The script takes no arguments: it reads etc/rage1-config.yml and
# build/generated/features.h relative to its own directory and writes the
# files named in the config (relative to its working directory).  So each run
# works in a temporary copy of the tree: tools/<script>, lib/RAGE/Config.pm,
# lib/RAGE/BuildFeatures.pm, etc/rage1-config.yml, and a features.h written
# by the test.
#
# Expected values come from the "banked_functions:" entries of
# etc/rage1-config.yml, read here line by line, and from
# doc/design/BANKED-FUNCTIONS.md: a function is generated if it has no
# build_dependency or its BUILD_FEATURE_* is in features.h; IDs are 0, 1, ...
# in config order; the table at 0xC000 lists the functions in ID order;
# BANKED_FUNCTION_MAX_ID is the last ID; a function without signature gets
# "f()" calling memory_call_banked_function(ID), one with signature S gets
# one argument per aNN component (a8: uint8_t, a16: uint16_t) and calls
# memory_call_banked_function_S.  Supported signatures are those with a
# trampoline in engine/include/rage1/memory.h; an unsupported one is
# rejected at generation time, even for a function whose build_dependency is
# not met (D-35, fixed in #250).

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use File::Path qw( make_path );
use File::Temp qw( tempdir );
use Test::More;
use BankTest qw( $ROOT run_tool slurp write_file );

my $config = "$ROOT/etc/rage1-config.yml";
my $asm_file = 'build/generated/banked/128/00banked_function_table.asm';
my $h_file = 'build/generated/banked_function_defs.h';

# the banked_functions entries of a config file: [ { name, signature, build_dependency } ]
sub entries {
    my @e;
    my $in = 0;
    for ( split( /\n/, slurp( shift ) ) ) {
        next if /^\s*(#|$)/;
        if ( /^banked_functions:/ ) { $in = 1; next }
        $in = 0 if /^\S/;
        next if not $in;
        if ( /^\s+- name:\s*(\w+)\s*$/ ) { push @e, { name => $1 } }
        elsif ( /^\s+(signature|build_dependency):\s*(\w+)\s*$/ ) { $e[-1]{ $1 } = $2 }
        else { die "unexpected banked_functions line: $_\n" }
    }
    return @e;
}

# signatures with a trampoline in memory.h
my %supported = map { $_ => 1 } slurp( "$ROOT/engine/include/rage1/memory.h" ) =~ /\bmemory_call_banked_function_(\w+)\s*\(/g;
my %ctype = ( a8 => 'uint8_t', a16 => 'uint16_t' );

# runs the script in a temporary tree with the given config file and features
# (BUILD_FEATURE_ prefix omitted; ZX_TARGET_128 is always there, as datagen
# always writes a ZX_TARGET feature)
sub generate {
    my ( $cfg, @features ) = @_;
    my $dir = tempdir( 'bfgen-XXXXXX', TMPDIR => 1, CLEANUP => 1 );
    make_path( "$dir/build/generated/banked/128" );
    write_file( "$dir/tools/generate_banked_function_defs.pl", slurp( "$ROOT/tools/generate_banked_function_defs.pl" ) );
    write_file( "$dir/lib/RAGE/$_", slurp( "$ROOT/lib/RAGE/$_" ) ) for qw( Config.pm BuildFeatures.pm );
    write_file( "$dir/etc/rage1-config.yml", slurp( $cfg ) );
    write_file( "$dir/build/generated/features.h", join( '', map { "#define BUILD_FEATURE_$_\n" } 'ZX_TARGET_128', @features ) );
    my $res = run_tool( cwd => $dir, cmd => [ $^X, 'tools/generate_banked_function_defs.pl' ] );
    $res->{'asm'} = -f "$dir/$asm_file" ? slurp( "$dir/$asm_file" ) : undef;
    $res->{'h'} = -f "$dir/$h_file" ? slurp( "$dir/$h_file" ) : undef;
    return $res;
}

my @entries = entries( $config );
ok( scalar( @entries ) > 0, 'etc/rage1-config.yml: banked_functions read' );
is_deeply( [ grep { defined $_->{'signature'} and !$supported{ $_->{'signature'} } } @entries ], [],
    'etc/rage1-config.yml: every signature has a trampoline in memory.h' );
my %deps = map { $_->{'build_dependency'} => 1 } grep { defined $_->{'build_dependency'} } @entries;

# expected macro line (without spaces) for an entry with ID $id
sub macro {
    my ( $e, $id ) = @_;
    my $uc = 'BANKED_FUNCTION_' . uc( $e->{'name'} );
    return "#define$e->{name}()(memory_call_banked_function($uc))" if not defined $e->{'signature'};
    my @args = grep { /^a\d+$/ } split( /_/, $e->{'signature'} );
    my @p = map { chr( 97 + $_ ) } 0 .. $#args;
    return sprintf( '#define%s(%s)(memory_call_banked_function_%s(%s,%s))', $e->{'name'}, join( ',', @p ),
        $e->{'signature'}, $uc, join( ',', map { "($ctype{ $args[$_] })($p[$_])" } 0 .. $#args ) );
}

for my $set ( [ 'no features' ], [ 'all build dependencies', sort keys %deps ], [ 'TRACKER only', 'BUILD_FEATURE_TRACKER' ] ) {
    my ( $name, @features ) = @$set;
    my %f = map { $_ => 1 } @features;
    my $res = generate( $config, map { s/^BUILD_FEATURE_//r } @features );
    my @sel = grep { not defined $_->{'build_dependency'} or $f{ $_->{'build_dependency'} } } @entries;
    is( $res->{'status'}, 0, "$name: exit 0" );
    is( $res->{'err'}, '', "$name: no warnings or errors" );
    ok( defined $res->{'asm'} && defined $res->{'h'}, "$name: table and header written" ) or next;

    # table: org 0xC000, an extern per function, then the dw entries in ID order
    my @asm = map { s/;.*//r =~ s/^\s+|\s+$//gr } split( /\n/, $res->{'asm'} );
    ok( ( grep { /^org\s+0xc000$/i } @asm ), "$name: table at 0xC000" );
    is_deeply( [ sort map { /^extern\s+_(\w+)$/ ? $1 : () } @asm ], [ sort map { $_->{'name'} } @sel ], "$name: externs" );
    my ( $label ) = grep { $asm[ $_ ] eq '_all_banked_functions:' } 0 .. $#asm;
    ok( defined $label && ( grep { /^public\s+_all_banked_functions$/ } @asm ), "$name: public _all_banked_functions" );
    is_deeply( [ map { /^dw\s+_(\w+)$/ ? $1 : () } @asm[ ( $label // $#asm ) + 1 .. $#asm ] ], [ map { $_->{'name'} } @sel ],
        "$name: table entries in ID order" );

    # header: IDs, max ID and call macros
    my @h = split( /\n/, $res->{'h'} );
    is_deeply( { map { /^#define\s+BANKED_FUNCTION_(\w+)\s+(\d+)\s*$/ ? ( $1 => $2 ) : () } @h },
        { MAX_ID => $#sel, map { ( uc( $sel[ $_ ]{'name'} ) => $_ ) } 0 .. $#sel }, "$name: IDs and BANKED_FUNCTION_MAX_ID" );
    is_deeply( [ map { s/\s+//gr } grep { /^#define\s+\w+\(/ } @h ], [ map { macro( $sel[ $_ ], $_ ) } 0 .. $#sel ],
        "$name: call macros" );
}

######## unsupported signature (fixture)

my $fixture = "$FindBin::Bin/fixtures/bfgen/unsupported-signature.yml";
my @fx = entries( $fixture );
ok( ( grep { defined $_->{'signature'} and !$supported{ $_->{'signature'} } } @fx ), 'fixture: has an unsupported signature' );

# the fixture with its signature replaced by $sig (and an optional
# build_dependency line added after it), as a temporary file
sub fixture_with {
    my ( $sig, $dep ) = @_;
    my $tmp = File::Temp->new( TMPDIR => 1 );
    my $line = "signature: $sig" . ( defined $dep ? "\n    build_dependency: $dep" : '' );
    print $tmp slurp( $fixture ) =~ s/signature: a16_a16_r8/$line/r;
    close( $tmp );
    return $tmp;
}

# every signature with a trampoline in memory.h is accepted
for my $sig ( sort keys %supported ) {
    my $res = generate( fixture_with( $sig ) );
    is( $res->{'status'}, 0, "fixture with $sig: accepted" );
    is( $res->{'err'}, '', "fixture with $sig: no warnings or errors" );
}

# an unsupported signature is rejected at generation time (D-35), with a
# message naming the function and the signature, and nothing is written
sub rejected {
    my ( $name, $res, $sig ) = @_;
    isnt( $res->{'status'}, 0, "$name: rejected at generation time" );
    like( $res->{'err'}, qr/two_args_function.*'\Q$sig\E'/, "$name: message names the function and the signature" );
    ok( !defined $res->{'asm'} && !defined $res->{'h'}, "$name: no table or header written" );
}
rejected( 'unsupported signature a16_a16_r8', generate( $fixture ), 'a16_a16_r8' );
rejected( "unsupported signature $_", generate( fixture_with( $_ ) ), $_ ) for qw( a8 a16_r8 a16_a8 r8 A16 );

# also when the function is not generated for this build (its
# build_dependency is not in features.h): the config is wrong either way
rejected( 'unsupported signature with an unmet build_dependency',
    generate( fixture_with( 'a16_a16_r8', 'BUILD_FEATURE_TRACKER' ) ), 'a16_a16_r8' );

done_testing();
