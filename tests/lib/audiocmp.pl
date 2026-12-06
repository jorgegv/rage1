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

# audiocmp.pl - audio sections of a JNEXT run against a reference
# (TEST-PLAN.md 3.8). A library (package AudioCmp, loaded with require by a
# program's POSTCHECK) and a small command line:
#
#   audiocmp.pl --write-ref OUT --kind beeper|ay --csv audio.csv --log run.log
#
# writes every section of a run as a reference file (the reference
# generators of tests/units/sound/refgen/).
#
# Inputs:
#
# - the --audio-log CSV of the run (header frame,line,hc,tstate,cycle,pc,
#   source,target,chip,reg,value,prev,flags,reason,port): AY register writes
#   (target "ay") and port 0xFE writes (target "beeper"); only applied writes
#   (reason "none") are used;
# - the run.log lines the test script logs, "AUD <word> ...", each with the
#   JNEXT prefix "[jds F:<frame> C:<cycle>]". Its <cycle> is the 64-bit master
#   cycle count, the CSV's "cycle" column (TEST-PLAN.md Appendix A), so the
#   script's events and the CSV rows are ordered exactly, without frames or
#   T-states:
#     AUD BEGIN <tag> [k=v ...]   a section starts (the anchor); fields kept
#     AUD END                     the open section ends
#     AUD TICK                    a player tick starts (an ISR entry)
#     AUD INT                     an interrupt was taken (beeper sections)
#     AUD MARK <name> [k=v ...]   any other event, kept for the caller
#
# Beeper sections (BEGIN ... END): the EAR edges are the port 0xFE writes that
# change bit 4 (value XOR prev; MIC-only and border-only writes are ignored).
# The intervals between consecutive edges are in T-states (master cycles / 8);
# an interval that contains an AUD INT is dropped: the ISR stretches whichever
# interval it lands in (bit_beepfx runs with interrupts enabled).
#
# AY sections: tick 0 holds the writes between BEGIN and the first TICK after
# it, tick k (k >= 1) those from the k-th TICK to the next TICK or the next
# BEGIN, whichever comes first (the end of the run for the last one). Ticks
# are delimited by the ISR entries the script logs, not by frames, so a missed
# interrupt does not shift them. A tick is written "RR=VV ..." in write order
# (hex register and value; "c:RR=VV" for AY chip c > 0).
#
# Reference file: "#" comment lines, then one line per beeper section,
# "BEEPER <tag> <edges> <interval>...", and one per AY tick, "AY <tag> <k>
# <write>...". A tag may appear once per kind.

package AudioCmp;

use strict;
use warnings;

# Interval tolerance of cmp_beeper (T-states): an OUT to port 0xFE is delayed
# by ULA contention up to 6 T-states, and the BeepFX player (z88dk
# sound/bit/z80/asm_bit_beepfx.asm) does one OUT per loop iteration of at least
# 76 T-states (tone 79, noise 76), so an interval may move by up to 6/76 = 7.9 %
# of its length, plus 6 T-states for the OUT that ends it. Its code and data
# are in uncontended memory or ROM on both targets.
our $TOL_PCT = 8;
our $TOL_ABS = 6;

# read_log( $file ) -> { sections => [ { tag, begin, end, fields } ],
#   ticks => [ cycle ... ], ints => [ cycle ... ], marks => [ { name, cycle,
#   fields } ] }; dies on an unreadable file or a malformed AUD line
sub read_log {
    my $file = shift;
    my %log = ( sections => [], ticks => [], ints => [], marks => [] );
    my $open;
    open( my $fh, '<', $file ) or die "audiocmp: $file: $!\n";
    while ( my $line = <$fh> ) {
        next if $line !~ /\[jds F:\d+ C:(\d+)\] AUD (\w+)(.*)$/;
        my ( $cycle, $word, $rest ) = ( $1, $2, $3 );
        $rest =~ s/\s*\[client \d+\]\s*$//;
        $rest =~ s/^\s+//;
        my @args = split( /\s+/, $rest );
        if ( $word eq 'BEGIN' or $word eq 'MARK' ) {
            my $name = shift @args;
            defined( $name ) or die "audiocmp: $file:$.: AUD $word without a name\n";
            my %fields;
            for my $a ( @args ) {
                $a =~ /^(\w+)=(\S*)$/ or die "audiocmp: $file:$.: bad field '$a'\n";
                $fields{ $1 } = $2;
            }
            if ( $word eq 'BEGIN' ) {
                $open = { tag => $name, begin => $cycle, end => undef, fields => \%fields };
                push @{ $log{ sections } }, $open;
            } else {
                push @{ $log{ marks } }, { name => $name, cycle => $cycle, fields => \%fields };
            }
        } elsif ( $word eq 'END' ) {
            defined( $open ) or die "audiocmp: $file:$.: AUD END without a section\n";
            $open->{ end } = $cycle;
            undef $open;
        } elsif ( $word eq 'TICK' ) {
            push @{ $log{ ticks } }, $cycle;
        } elsif ( $word eq 'INT' ) {
            push @{ $log{ ints } }, $cycle;
        } else {
            die "audiocmp: $file:$.: unknown AUD line '$word'\n";
        }
    }
    close $fh;
    return \%log;
}

# read_csv( $file ) -> { beeper => [ [ cycle, value, prev ] ... ],
#   ay => [ [ cycle, chip, reg, value ] ... ] }, applied writes only
sub read_csv {
    my $file = shift;
    my %csv = ( beeper => [], ay => [] );
    open( my $fh, '<', $file ) or die "audiocmp: $file: $!\n";
    my $head = <$fh>;
    defined( $head ) or die "audiocmp: $file: empty\n";
    chomp $head;
    my @names = split( /,/, $head );
    my %col = map { $names[ $_ ] => $_ } 0 .. $#names;
    for my $n ( qw( cycle target chip reg value prev reason ) ) {
        defined( $col{ $n } ) or die "audiocmp: $file: no '$n' column\n";
    }
    while ( my $line = <$fh> ) {
        chomp $line;
        my @f = split( /,/, $line );
        next if $f[ $col{ reason } ] ne 'none';
        my $t = $f[ $col{ target } ];
        if ( $t eq 'beeper' ) {
            push @{ $csv{ beeper } }, [ $f[ $col{ cycle } ], hex( $f[ $col{ value } ] ), hex( $f[ $col{ prev } ] ) ];
        } elsif ( $t eq 'ay' ) {
            push @{ $csv{ ay } }, [ $f[ $col{ cycle } ], $f[ $col{ chip } ], $f[ $col{ reg } ], hex( $f[ $col{ value } ] ) ];
        }
    }
    close $fh;
    return \%csv;
}

# beeper_section( $csv, $log, $section ) -> { edges => N, iv => [ [ T, dropped ] ... ] }
sub beeper_section {
    my ( $csv, $log, $s ) = @_;
    defined( $s->{ end } ) or die "audiocmp: beeper section '$s->{tag}' has no AUD END\n";
    my @e = map { $_->[ 0 ] }
        grep { $_->[ 0 ] >= $s->{ begin } && $_->[ 0 ] <= $s->{ end } && ( ( $_->[ 1 ] ^ $_->[ 2 ] ) & 0x10 ) }
        @{ $csv->{ beeper } };
    my @iv;
    for my $i ( 1 .. $#e ) {
        my $dropped = grep { $_ > $e[ $i - 1 ] && $_ <= $e[ $i ] } @{ $log->{ ints } };
        push @iv, [ int( ( $e[ $i ] - $e[ $i - 1 ] ) / 8 + 0.5 ), $dropped ? 1 : 0 ];
    }
    return { edges => scalar( @e ), iv => \@iv };
}

# section_ticks( $log, $section ) -> ( $next, @ticks ): the cycle at which
# the section ends (its END, or the next BEGIN; undef for none) and the TICK
# cycles in it
sub section_ticks {
    my ( $log, $s ) = @_;
    my $next = $s->{ end };
    for my $o ( @{ $log->{ sections } } ) {
        $next = $o->{ begin } if $o->{ begin } > $s->{ begin } && ( !defined( $next ) || $o->{ begin } < $next );
    }
    return ( $next, grep { $_ > $s->{ begin } && ( !defined( $next ) || $_ < $next ) } @{ $log->{ ticks } } );
}

# ay_section( $csv, $log, $section ) -> [ tick0, tick1, ... ], every tick
# that starts before the next section
sub ay_section {
    my ( $csv, $log, $s ) = @_;
    my ( $next, @t ) = section_ticks( $log, $s );
    my @bounds = ( $s->{ begin }, @t );
    # the CSV rows are in cycle order: one pass from the first write of tick 0
    my $w = $csv->{ ay };
    my ( $lo, $hi ) = ( 0, scalar( @$w ) );
    while ( $lo < $hi ) {
        my $mid = int( ( $lo + $hi ) / 2 );
        if ( $w->[ $mid ][ 0 ] < $s->{ begin } ) { $lo = $mid + 1 } else { $hi = $mid }
    }
    my @ticks;
    for my $k ( 0 .. $#bounds ) {
        my $to = $k < $#bounds ? $bounds[ $k + 1 ] : $next;
        my @t;
        while ( $lo < @$w && ( !defined( $to ) || $w->[ $lo ][ 0 ] < $to ) ) {
            my $r = $w->[ $lo++ ];
            push @t, ( $r->[ 1 ] ? "$r->[1]:" : '' ) . sprintf( '%02X=%02X', $r->[ 2 ], $r->[ 3 ] );
        }
        push @ticks, join( ' ', @t );
    }
    return \@ticks;
}

# ay_state( $csv, $cycle ) -> { reg => value }: the registers of AY chip 0 as
# the writes before $cycle left them (registers never written are absent)
sub ay_state {
    my ( $csv, $cycle ) = @_;
    my %r;
    for my $w ( @{ $csv->{ ay } } ) {
        last if $w->[ 0 ] >= $cycle;
        $r{ $w->[ 2 ] } = $w->[ 3 ] if $w->[ 1 ] == 0;
    }
    return \%r;
}

# write_ref( $out, $kind, $csv, $log, $comment ): every section of the run
sub write_ref {
    my ( $out, $kind, $csv, $log, $comment ) = @_;
    my %seen;
    open( my $fh, '>', $out ) or die "audiocmp: $out: $!\n";
    print $fh "# $_\n" for split( /\n/, $comment );
    for my $s ( @{ $log->{ sections } } ) {
        die "audiocmp: section '$s->{tag}' twice\n" if $seen{ $s->{ tag } }++;
        if ( $kind eq 'beeper' ) {
            my $b = beeper_section( $csv, $log, $s );
            die "audiocmp: section '$s->{tag}': an interrupt in a reference\n" if grep { $_->[ 1 ] } @{ $b->{ iv } };
            print $fh join( ' ', 'BEEPER', $s->{ tag }, $b->{ edges }, map { $_->[ 0 ] } @{ $b->{ iv } } ), "\n";
        } elsif ( $kind eq 'ay' ) {
            my $t = ay_section( $csv, $log, $s );
            print $fh join( ' ', 'AY', $s->{ tag }, $_, $t->[ $_ ] eq '' ? () : $t->[ $_ ] ), "\n" for 0 .. $#$t;
        } else {
            die "audiocmp: unknown kind '$kind'\n";
        }
    }
    close $fh;
}

# read_ref( $file ) -> { beeper => { tag => { edges, iv => [ T ... ] } },
#   ay => { tag => [ tick0, tick1, ... ] } }
sub read_ref {
    my $file = shift;
    my %ref = ( beeper => {}, ay => {} );
    open( my $fh, '<', $file ) or die "audiocmp: $file: $!\n";
    while ( my $line = <$fh> ) {
        chomp $line;
        next if $line =~ /^\s*(#|$)/;
        my @f = split( /\s+/, $line );
        if ( $f[ 0 ] eq 'BEEPER' and @f >= 3 and $f[ 2 ] =~ /^\d+$/ ) {
            $ref{ beeper }{ $f[ 1 ] } = { edges => $f[ 2 ], iv => [ @f[ 3 .. $#f ] ] };
        } elsif ( $f[ 0 ] eq 'AY' and @f >= 3 and $f[ 2 ] =~ /^\d+$/ ) {
            $ref{ ay }{ $f[ 1 ] }[ $f[ 2 ] ] = join( ' ', @f[ 3 .. $#f ] );
        } else {
            die "audiocmp: $file:$.: bad line\n";
        }
    }
    close $fh;
    return \%ref;
}

# cmp_edges( $ref, $run, $pct ) -> undef if the run's edge count is within
# $pct % of the reference's, else the reason
sub cmp_edges {
    my ( $ref, $run, $pct ) = @_;
    return undef if abs( $run->{ edges } - $ref->{ edges } ) * 100 <= $pct * $ref->{ edges };
    return "edges=$run->{edges} want=$ref->{edges}+-$pct%";
}

# cmp_intervals( $ref, $run ) -> undef if the run has the reference's edges
# and every interval not dropped is within the tolerance of the reference's,
# else the reason; at least half of the intervals must be compared
sub cmp_intervals {
    my ( $ref, $run ) = @_;
    return "edges=$run->{edges} want=$ref->{edges}" if $run->{ edges } != $ref->{ edges };
    my $n = 0;
    for my $i ( 0 .. $#{ $run->{ iv } } ) {
        my ( $t, $dropped ) = @{ $run->{ iv }[ $i ] };
        next if $dropped;
        my $w = $ref->{ iv }[ $i ];
        my $tol = int( $w * $TOL_PCT / 100 ) + $TOL_ABS;
        return "interval $i: got=$t want=$w+-$tol" if abs( $t - $w ) > $tol;
        $n++;
    }
    return "only $n of " . scalar( @{ $run->{ iv } } ) . " intervals compared" if 2 * $n < @{ $run->{ iv } };
    return undef;
}

# cmp_ticks( $ref, $run, $from, $to ) -> undef if ticks $from..$to are equal
sub cmp_ticks {
    my ( $ref, $run, $from, $to ) = @_;
    for my $k ( $from .. $to ) {
        return "run ended at tick " . $#$run . " of $to" if $k > $#$run;
        return "reference ends at tick " . $#$ref . " of $to" if $k > $#$ref;
        return "tick $k: got '$run->[$k]' want '$ref->[$k]'" if $run->[ $k ] ne $ref->[ $k ];
    }
    return undef;
}

sub main {
    require Getopt::Long;
    my ( $out, $kind, $csv, $log, $comment ) = ( undef, undef, undef, undef, 'audiocmp.pl reference' );
    Getopt::Long::GetOptions(
        'write-ref=s' => \$out,
        'kind=s'      => \$kind,
        'csv=s'       => \$csv,
        'log=s'       => \$log,
        'comment=s'   => \$comment,
    ) or usage();
    usage() if !defined( $out ) || !defined( $kind ) || !defined( $csv ) || !defined( $log ) || @ARGV;
    write_ref( $out, $kind, read_csv( $csv ), read_log( $log ), $comment );
    return 0;
}

sub usage {
    print STDERR "usage: audiocmp.pl --write-ref OUT --kind beeper|ay --csv audio.csv --log run.log [--comment TEXT]\n";
    exit 2;
}

exit( main() ) unless caller;

1;
