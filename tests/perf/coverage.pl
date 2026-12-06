#!/usr/bin/env perl
################################################################################
##
## RAGE1 - Retro Adventure Game Engine, release 1
## (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
##
## This code is published under a GNU GPL license version 3 or later.  See
## LICENSE file in the distribution for details.
##
################################################################################

# tests/perf/coverage.pl - P-04 engine code coverage report (TEST-PLAN.md 8)
#
# usage: coverage.pl [--results DIR] [--out FILE]
#
# Reads every tier U and tier I run of the results tree (default
# tests/results) that has a coverage/ directory, the skoolkit control files
# JNEXT exports at exit when tests/lib/jnext.sh runs with JNEXT_COVERAGE=1:
#   tier U  DIR/<program>/<variant>@<target>/coverage/
#   tier I  DIR/integration/I-<name>/coverage/
# (the other trees under DIR, integration/<game> caches, perf/ and build/,
# are not U or I runs). The run's build is the directory of the game.tap the
# run loaded (the "JNEXT command:" line of its jnext.out): its main.map and,
# on 128K, engine/banked_code/banked_code.map, in bank
# ENGINE_CODE_MEMORY_BANK (engine/include/rage1/memory.h).
#
# Engine functions: the code_compiler symbols with a leading underscore whose
# source is under engine/; one ends where the next code_compiler function
# starts (or at __code_compiler_tail). A function is covered in a run when a
# "c" (executed) block of its page overlaps it: home addresses 0x4000-0x7FFF
# are pages 10-11, 0x8000-0xBFFF pages 4-5, 0xC000-0xFFFF pages 0-1 (bank
# 0); banked code is in pages 2N, 2N+1 of its bank N.
#
# Coverage counts from power-on, so the loader (build/generated/asmloader,
# its map's __head..__tail) and every SUB, which run before main at home
# addresses the engine may use later, are excluded by address range:
# executed blocks inside them do not count. A SUB runs at its ORG_ADDRESS
# (else its LOAD_ADDRESS), for the size of build/generated/sub_<name>.bin;
# both addresses are read from the loader tools/loadertool.pl generates
# (asmloader.asm: "Load SUB '<name>'" ... "ld ix,<load>", "Run SUB
# '<name>'" ... "ld de,<org>" before the first call), because SUBs are
# built without a map. A function whose only executed bytes are in such a range is listed
# as not covered, marked "loader/SUB range only".
#
# The report (--out, default DIR/coverage/report.txt) lists the runs and the
# engine functions not covered in any run that has them. A report, not a
# verdict: exit 0, or 1 when no run has coverage or an input is unreadable.

use strict;
use warnings;
use Getopt::Long;
use FindBin;
use File::Basename;
use File::Path qw( make_path );
use File::Spec;

my ( $results, $out ) = ( 'tests/results', undef );
GetOptions( 'results=s' => \$results, 'out=s' => \$out ) or die "coverage.pl: bad arguments\n";
$out //= "$results/coverage/report.txt";

sub fatal { die "coverage.pl: $_[0]\n" }

my $engine_bank = do {
    my $h = File::Spec->catfile( $FindBin::Bin, '..', '..', 'engine', 'include', 'rage1', 'memory.h' );
    open( my $fh, '<', $h ) or fatal( "cannot open $h: $!" );
    my ( $b ) = map { /^\s*#\s*define\s+ENGINE_CODE_MEMORY_BANK\s+(\d+)/ ? $1 : () } <$fh>;
    close $fh;
    $b // fatal( "ENGINE_CODE_MEMORY_BANK not found in $h" );
};

# map: (functions [ addr, end, name, file ] of the engine, constants)
sub read_map {
    my $file = shift;
    open( my $fh, '<', $file ) or fatal( "cannot open $file: $!" );
    my ( @f, %const );
    while ( my $line = <$fh> ) {
        $line =~ /^(\S+)\s*=\s*\$([0-9A-Fa-f]{1,8})\s*;\s*(.*)$/ or next;
        my ( $name, $addr ) = ( $1, hex( $2 ) );
        my @c = map { s/^\s+|\s+$//gr } split( /,/, $3, -1 );
        $const{ $name } = $addr if ( ( $c[0] // '' ) eq 'const' );
        next unless ( ( $c[0] // '' ) eq 'addr' and ( $c[4] // '' ) eq 'code_compiler' and $name =~ /^_/ );
        push @f, [ $addr, undef, $name, ( $c[5] // '' ) =~ s/:\d+$//r ];
    }
    close $fh;
    @f = sort { $a->[0] <=> $b->[0] } @f;
    for my $i ( 0 .. $#f ) {
        $f[ $i ][1] = $i < $#f ? $f[ $i + 1 ][0] : ( $const{ '__code_compiler_tail' } // fatal( "no __code_compiler_tail in $file" ) );
    }
    return ( [ grep { $_->[3] =~ m{^engine/} } @f ], \%const );
}

# address range [lo, hi) of a map's __head..__tail
sub map_range {
    my $file = shift;
    open( my $fh, '<', $file ) or fatal( "cannot open $file: $!" );
    my %c;
    while ( my $line = <$fh> ) {
        $c{ $1 } = hex( $2 ) if ( $line =~ /^(__head|__tail)\s*=\s*\$([0-9A-Fa-f]{1,8})\s*;/ );
    }
    close $fh;
    defined( $c{'__head'} ) and defined( $c{'__tail'} ) or fatal( "no __head/__tail in $file" );
    return [ $c{'__head'}, $c{'__tail'} ];
}

# the [lo, hi) ranges where the SUBs of a build run (see the header)
sub sub_ranges {
    my $gen = shift;
    my $asm = "$gen/asmloader/asmloader.asm";
    return () unless -f $asm;
    open( my $fh, '<', $asm ) or fatal( "cannot open $asm: $!" );
    my ( %load, %org, $sec, $name, @r );
    while ( my $line = <$fh> ) {
        if ( $line =~ /;;\s*(Load|Run) SUB '([^']+)'/ ) { ( $sec, $name ) = ( $1, $2 ); next }
        next unless defined $sec;
        if ( $sec eq 'Load' and $line =~ /^\s*ld\s+ix,(0x[0-9a-fA-F]+)/ ) { $load{ $name } = hex( $1 ); undef $sec }
        elsif ( $sec eq 'Run' and $line =~ /^\s*ld\s+de,(0x[0-9a-fA-F]+)/ ) { $org{ $name } = hex( $1 ) }
        elsif ( $sec eq 'Run' and $line =~ /^\s*call\b/ ) { undef $sec }
    }
    close $fh;
    foreach my $n ( sort keys %load ) {
        my $size = -s "$gen/sub_$n.bin" or fatal( "SUB '$n' in $asm has no $gen/sub_$n.bin" );
        my $a = $org{ $n } // $load{ $n };
        push @r, [ $a, $a + $size ];
    }
    return @r;
}

# executed intervals [lo, hi) by page number, from the WWWW-Pnn.ctl files
sub read_coverage {
    my $dir = shift;
    my %x;
    foreach my $ctl ( glob( "$dir/*.ctl" ) ) {
        basename( $ctl ) =~ /^([0-9A-F]{4})-P([0-9A-F]{2})\.ctl$/ or next;    # ROMs and 0CPU: not engine
        my ( $base, $page ) = ( hex( $1 ), hex( $2 ) );
        open( my $fh, '<', $ctl ) or fatal( "cannot open $ctl: $!" );
        my @d;
        while ( my $line = <$fh> ) {
            push @d, [ $1, hex( $2 ) ] if ( $line =~ /^([a-z]) \$([0-9A-Fa-f]{4})\b/ );
        }
        close $fh;
        for my $i ( 0 .. $#d ) {
            next unless ( $d[ $i ][0] eq 'c' );
            push @{ $x{ $page } }, [ $d[ $i ][1], $i < $#d ? $d[ $i + 1 ][1] : $base + 0x2000 ];
        }
    }
    return \%x;
}

sub home_page {
    my $a = shift;
    return $a < 0x8000 ? 10 + ( $a >= 0x6000 ) : $a < 0xC000 ? 4 + ( $a >= 0xA000 ) : ( $a >= 0xE000 ) ? 1 : 0;
}

sub overlaps {
    my ( $lo, $hi, $list ) = @_;
    foreach my $r ( @$list ) {
        return 1 if ( $r->[0] < $hi and $lo < $r->[1] );
    }
    return 0;
}

# intervals minus the excluded ranges
sub minus {
    my ( $list, $excl ) = @_;
    my @r = @$list;
    foreach my $e ( @$excl ) {
        @r = map { my ( $lo, $hi ) = @$_;
                   ( $e->[1] <= $lo or $hi <= $e->[0] ) ? [ $lo, $hi ]
                   : ( ( $lo < $e->[0] ? [ $lo, $e->[0] ] : () ), ( $e->[1] < $hi ? [ $e->[1], $hi ] : () ) ) } @r;
    }
    return \@r;
}

# runs: tier U and tier I run directories (jnext.out), with or without coverage/
sub tier_of {
    my $run = shift;
    my ( $top ) = split( m{/}, File::Spec->abs2rel( $run, $results ) );
    return 'I' if ( $top eq 'integration' and basename( $run ) =~ /^I-/ );
    return ( grep { $_ eq $top } qw( integration perf build coverage ) ) ? undef : 'U';
}
my ( @runs, $no_cov );
$no_cov = 0;
foreach my $run ( map { dirname( $_ ) } sort( glob( "$results/*/*\@*/jnext.out" ) ), sort( glob( "$results/integration/I-*/jnext.out" ) ) ) {
    my $tier = tier_of( $run ) // next;
    if ( -d "$run/coverage" ) {
        push @runs, [ $tier, File::Spec->abs2rel( $run, $results ), $run ];
    } else {
        $no_cov++;
    }
}
@runs or fatal( "no tier U or I run with a coverage/ directory under $results: run the tiers with JNEXT_COVERAGE=1" );

my ( %fn, %toolchains, @lines, $n_excl_blocks, $n_excl_runs );
( $n_excl_blocks, $n_excl_runs ) = ( 0, 0 );
foreach my $r ( @runs ) {
    my ( $tier, $rel, $run ) = @$r;
    open( my $jo, '<', "$run/jnext.out" ) or fatal( "cannot open $run/jnext.out: $!" );
    my ( $tap ) = map { /^JNEXT command:.*\s--load\s+(\S+)/ ? $1 : () } <$jo>;
    close $jo;
    defined( $tap ) or fatal( "no --load in $run/jnext.out" );
    my $build = dirname( $tap );
    open( my $ff, '<', "$build/build/generated/features.h" ) or fatal( "cannot open $build/build/generated/features.h: $!" );
    my $target = ( grep { /^#define BUILD_FEATURE_ZX_TARGET_128\b/ } <$ff> ) ? 128 : 48;
    close $ff;
    my $tc = 'unknown';
    if ( open( my $tf, '<', "$build/toolchain" ) ) { chomp( $tc = <$tf> // 'unknown' ); close $tf }
    $toolchains{ $tc }{ $tier }++;

    my @excl;
    push @excl, map_range( "$build/build/generated/asmloader/asmloader.map" ) if ( -f "$build/build/generated/asmloader/asmloader.map" );
    push @excl, sub_ranges( "$build/build/generated" );

    my $x = read_coverage( "$run/coverage" );
    my %xe = %$x;    # the same, minus the excluded ranges on the home pages
    my $excl_blocks = 0;
    foreach my $p ( 0, 1, 4, 5, 10, 11 ) {
        next unless $x->{ $p };
        my $after = minus( $x->{ $p }, \@excl );
        foreach my $b ( @{ $x->{ $p } } ) {
            $excl_blocks++ if ( not overlaps( $b->[0], $b->[1], $after ) );
        }
        $xe{ $p } = $after;
    }
    if ( $excl_blocks ) { $n_excl_blocks += $excl_blocks; $n_excl_runs++ }

    my ( $home ) = read_map( "$build/main.map" );
    my @sets = map { [ $_, \&home_page ] } @$home;
    if ( $target == 128 && -f "$build/engine/banked_code/banked_code.map" ) {
        my ( $banked ) = read_map( "$build/engine/banked_code/banked_code.map" );
        push @sets, map { [ $_, sub { 2 * $engine_bank + ( $_[0] >= 0xE000 ) } ] } @$banked;
    }
    my ( $n, $cov ) = ( 0, 0 );
    foreach my $s ( @sets ) {
        my ( $f, $page_of ) = @$s;
        my ( $lo, $hi, $name, $file ) = @$f;
        my ( $hit, $raw ) = ( 0, 0 );
        # a function may cross a page boundary: check each page's part
        my $a = $lo;
        while ( $a < $hi ) {
            my $p = $page_of->( $a );
            my $end = ( $a | 0x1FFF ) + 1;
            $end = $hi if ( $hi < $end );
            $hit ||= overlaps( $a, $end, $xe{ $p } // [] );
            $raw ||= overlaps( $a, $end, $x->{ $p } // [] );
            $a = $end;
        }
        my $k = "$file $name";
        $fn{ $k }{ runs }++;
        $fn{ $k }{ covered }++ if $hit;
        $fn{ $k }{ excluded }++ if ( $raw and not $hit );
        $n++;
        $cov++ if $hit;
    }
    push @lines, sprintf( "  %s %-40s %3dK  functions %3d, covered %3d%s", $tier, $rel, $target, $n, $cov,
        $excl_blocks ? ", $excl_blocks executed block(s) excluded (loader/SUB)" : '' );
}

my @unc = sort grep { !$fn{ $_ }{ covered } } keys %fn;
my %ntier;
$ntier{ $_->[0] }++ foreach @runs;
make_path( dirname( $out ) );
open( my $fh, '>', $out ) or fatal( "cannot write $out: $!" );
print $fh "# P-04 engine code coverage: JNEXT --coverage, skoolkit export (tests/perf/coverage.pl)\n";
printf $fh "# runs: %d (tier U %d, tier I %d)%s\n", scalar( @runs ), $ntier{U} // 0, $ntier{I} // 0,
    $no_cov ? "; $no_cov U/I run(s) without coverage/ not counted" : '';
foreach my $tc ( sort keys %toolchains ) {
    printf $fh "# toolchain: %s (%s)\n", $tc, join( ', ', map { "$toolchains{ $tc }{ $_ } $_" } sort keys %{ $toolchains{ $tc } } );
}
printf $fh "# engine functions: %d in the builds, %d covered, %d not covered\n", scalar( keys %fn ), scalar( keys %fn ) - scalar( @unc ), scalar( @unc );
printf $fh "# loader/SUB exclusion: %d executed block(s) dropped in %d run(s)\n", $n_excl_blocks, $n_excl_runs;
print $fh "\n## runs\n", map { "$_\n" } @lines;
printf $fh "\n## engine functions with no executed block in any run (%d)\n", scalar( @unc );
foreach my $k ( @unc ) {
    my ( $file, $name ) = split( / /, $k, 2 );
    printf $fh "  %-45s %-40s in %d run(s)%s\n", $file, $name, $fn{ $k }{ runs },
        $fn{ $k }{ excluded } ? ', loader/SUB range only' : '';
}
close $fh;
print "coverage.pl: $out: ", scalar( @runs ), " runs, ", scalar( keys %fn ), " engine functions, ", scalar( @unc ), " not covered\n";
exit 0;
