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

# tests/perf/check.pl - judges one tier P run (TEST-PLAN.md 8)
#
# usage: check.pl --game G --log run.log --budgets budgets.txt --heap-size N
#                 [--toolchain "zcc ..."] [--report FILE] [--measured FILE]
#
# Reads the PERF lines of tests/perf/perf.jds from run.log and prints the CASE
# lines of P-01-G, P-02-G and P-06-G; appends the game's figures to --report
# and its budgets.txt line to --measured.
#
#   P-01  engine work per game-loop iteration (time halted waiting for the
#         next frame excluded). FAIL if the worst or the average is more
#         than the threshold above the game's budget, or the game has no
#         budget, or the loop ran more iterations than the window had
#         frames (a busy loop: the loop halts until the next frame, #214);
#         also FAIL when the D-54 probe shows a miscompiled
#         RUN_ONLY_ONCE_PER_FRAME (mismatches in more than half of its checks:
#         a regression of the #199 workaround), whose figures are not comparable.
#         Over the threshold on a build of another toolchain than the
#         budgets' (--toolchain's last word is not budgets.txt's "toolchain"
#         line: a host build, #265) is SKIP, not FAIL: the budgets come from
#         the pinned container, and code layout alone moves the host's
#         figures. Without --toolchain (or an empty one) the build is
#         judged as the budgets'
#   P-02  recorded only (U-sound-06 owns the ISR budget): PASS when ISRs
#         were measured
#   P-06  FAIL on an allocation failure, or a high-water mark past the
#         heap's end marker (BUILD_MAX_HEAP_SPRITE_USAGE bytes from the
#         heap start, the last 2 bytes being the marker)
#
# A run that did not reach "PERF END" fails all three cases.

use strict;
use warnings;
use Getopt::Long;

my ( $game, $log, $budgets, $heap_size, $toolchain, $report, $measured );
GetOptions(
    'game=s'      => \$game,
    'log=s'       => \$log,
    'budgets=s'   => \$budgets,
    'heap-size=i' => \$heap_size,
    'toolchain=s' => \$toolchain,
    'report=s'    => \$report,
    'measured=s'  => \$measured,
) or die "check.pl: bad arguments\n";
defined( $_ ) or die "check.pl: --game, --log, --budgets and --heap-size are required\n"
    foreach ( $game, $log, $budgets, $heap_size );

# budgets.txt: "threshold <percent>", "toolchain <zcc version>" (the last
# word of the zcc version line of the budgets' builds),
# "<game> <worst> <average>", # comments
my ( $threshold, $btoolchain, %budget );
open( my $bf, '<', $budgets ) or die "check.pl: cannot open $budgets: $!\n";
while ( my $line = <$bf> ) {
    $line =~ s/#.*//;
    next if $line =~ /^\s*$/;
    if ( $line =~ /^\s*threshold\s+(\d+)\s*$/ ) { $threshold = $1; next }
    if ( $line =~ /^\s*toolchain\s+(\S+)\s*$/ ) { $btoolchain = $1; next }
    if ( $line =~ /^\s*(\w+)\s+(\d+)\s+(\d+)\s*$/ ) { $budget{ $1 } = [ $2, $3 ]; next }
    die "check.pl: $budgets:$.: malformed line: $line";
}
close $bf;
defined( $threshold ) or die "check.pl: $budgets: no threshold line\n";
defined( $btoolchain ) or die "check.pl: $budgets: no toolchain line\n";
# a build of another toolchain than the budgets' (#265)
my $tc = ( split( ' ', $toolchain // '' ) )[-1] // $btoolchain;
my $other_tc = ( $tc ne $btoolchain );

# PERF lines
my ( $n, $sum, $max, $frames, $halts, $d54n, $d54bad, %isr, @heap, $end ) = ( 0, 0 );
open( my $lf, '<', $log ) or die "check.pl: cannot open $log: $!\n";
while ( my $line = <$lf> ) {
    $line =~ s/^.*\[jds F:\d+ C:\d+\] //;
    $line =~ s/ \[client \d+\]\s*$//;
    $line =~ s/\s+$//;
    if    ( $line =~ /^PERF P01 PART (\d+) (\d+)$/ )   { $n += $1; $sum += $2 }
    elsif ( $line =~ /^PERF P01 MAX (\d+)$/ )          { $max = $1 }
    elsif ( $line =~ /^PERF P01 LOOP (\d+) (\d+)$/ )   { ( $frames, $halts ) = ( $1, $2 ) }
    elsif ( $line =~ /^PERF P01 D54 (\d+) (\d+)$/ )    { ( $d54n, $d54bad ) = ( $1, $2 ) }
    elsif ( $line =~ /^PERF P02 (TRK|NOTRK) (\d+) (\d+) (\d+)$/ ) { $isr{ $1 } = [ $2, $3, $4 ] }
    elsif ( $line =~ /^PERF P06 HEAP (\d+) (\d+) (\d+) (\d+)$/ )  { @heap = ( $1, $2, $3, $4 ) }
    elsif ( $line =~ /^PERF END (\d+)$/ )              { $end = $1 }
}
close $lf;

my @ids = map { "P-$_-$game" } qw( 01 02 06 );
if ( not defined $end or not defined $max or not defined $frames or not defined $d54n or scalar( keys %isr ) != 2 or not @heap ) {
    print "CASE $_ FAIL incomplete run: no PERF END line or PERF lines missing in $log\n" foreach @ids;
    exit 0;
}

# P-01
my $avg = $n ? int( $sum / $n ) : 0;
my $d54 = ( $d54n and $d54bad * 2 > $d54n ) ? 1 : 0;
my $p01 = sprintf( "worst=%d avg=%d iterations=%d halts=%d frames=%d d54probe=%d/%d",
    $max, $avg, $n, $halts, $frames, $d54bad, $d54n );
if ( not $n or not $d54n ) {
    print "CASE $ids[0] FAIL no iteration or no D-54 probe measured ($p01)\n";
} elsif ( $n > $frames ) {
    print "CASE $ids[0] FAIL busy loop: more iterations than frames ($p01)\n";
} elsif ( $d54 ) {
    # RUN_ONLY_ONCE_PER_FRAME is miscompiled again (D-54): the guarded steps
    # run in most iterations, so the figures are not comparable
    print "CASE $ids[0] FAIL D-54 (#199) regression: the per-frame guard stores the wrong value ($p01)\n";
} elsif ( not $budget{ $game } ) {
    print "CASE $ids[0] FAIL no budget for $game in $budgets ($p01)\n";
} else {
    my ( $bw, $ba ) = @{ $budget{ $game } };
    my ( @over, @under );
    foreach my $f ( [ 'worst', $max, $bw ], [ 'avg', $avg, $ba ] ) {
        my ( $what, $got, $want ) = @$f;
        my $pct = sprintf( "%s %+.1f%%", $what, 100 * ( $got - $want ) / $want );
        push @over, $pct if $got > $want * ( 100 + $threshold ) / 100;
        push @under, $pct if $got < $want * ( 100 - $threshold ) / 100;
    }
    if ( @over and $other_tc ) {
        print "CASE $ids[0] SKIP not judged, toolchain $tc is not the budgets' $btoolchain (#265): over $threshold%: "
            . join( ', ', @over ) . " ($p01; budget worst=$bw avg=$ba)\n";
    } elsif ( @over ) {
        print "CASE $ids[0] FAIL regression over $threshold%: " . join( ', ', @over ) . " ($p01; budget worst=$bw avg=$ba)\n";
    } else {
        print "CASE $ids[0] PASS $p01 (budget worst=$bw avg=$ba"
            . ( @under ? '; ' . join( ', ', @under ) . ': under budget' : '' ) . ")\n";
    }
}

# P-02
my $p02 = join( ' ', map {
    my ( $c, $s, $m ) = @{ $isr{ $_ } };
    lc( $_ ) . ( $c ? sprintf( " n=%d avg=%d worst=%d", $c, $s / $c, $m ) : " n=0" )
} qw( TRK NOTRK ) );
if ( $isr{TRK}[0] + $isr{NOTRK}[0] ) {
    print "CASE $ids[1] PASS $p02\n";
} else {
    print "CASE $ids[1] FAIL no ISR measured\n";
}

# P-06
my ( $hstart, $htop, $hallocs, $hfails ) = @heap;
my $used = $htop ? $htop - $hstart : 0;
my $p06 = $heap_size ? sprintf( "used=%d of %d (%.0f%%) allocations=%d failures=%d",
    $used, $heap_size, 100 * $used / $heap_size, $hallocs, $hfails ) : "no heap, allocations=$hallocs";
if ( not $heap_size ) {
    print "CASE $ids[2] " . ( $hallocs ? 'FAIL' : 'PASS' ) . " $p06\n";
} elsif ( $hfails ) {
    print "CASE $ids[2] FAIL allocation failed: $p06\n";
} elsif ( $used > $heap_size - 2 ) {
    print "CASE $ids[2] FAIL past the heap end: $p06\n";
} else {
    print "CASE $ids[2] PASS $p06\n";
}

if ( defined $report ) {
    open( my $rf, '>>', $report ) or die "check.pl: cannot open $report: $!\n";
    printf $rf "%-12s P-01 %s | P-02 %s | P-06 %s | %s\n", $game, $p01, $p02, $p06, $toolchain // '';
    close $rf;
}
if ( defined $measured ) {
    open( my $mf, '>>', $measured ) or die "check.pl: cannot open $measured: $!\n";
    printf $mf "%-12s %7d %7d\n", $game, $max, $avg;
    close $mf;
}
