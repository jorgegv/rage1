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

# T-lib-04 (TEST-PLAN.md 5.6): tests/lib/audiocmp.pl - anchors, tick
# delimiting by ISR entries, beeper interval dropping, the comparisons and
# the reference files. Synthetic run.log / audio.csv inputs are made here,
# each with its negative case: writes before an anchor, a tick boundary that
# is not a frame boundary, MIC-only and border writes, an interval holding an
# interrupt, a mismatch just outside each tolerance.

use strict;
use warnings;

use Test::More;
use File::Temp qw( tempdir );
use FindBin;

my $audiocmp = "$FindBin::Bin/../lib/audiocmp.pl";
require $audiocmp;
my $tmp = tempdir( CLEANUP => 1 );

sub write_file {
    my ( $f, $c ) = @_;
    open( my $fh, '>', $f ) or die "$f: $!";
    print $fh $c;
    close $fh;
    return $f;
}

# run.log lines: [ cycle, "AUD ..." ] (frame derived from the cycle, as JNEXT)
sub mklog {
    my ( $name, @l ) = @_;
    return write_file( "$tmp/$name.log", join( '',
        "[00:00:00.000] [emulator] [info] jnext 1.5.1\n",
        map { sprintf( "[00:00:01.000] [debugger] [info] [jds F:%d C:%d] %s [client 2]\n", int( $_->[ 0 ] / 567264 ), @$_ ) } @l ) );
}

my $HEAD = "frame,line,hc,tstate,cycle,pc,source,target,chip,reg,value,prev,flags,reason,port\n";

# CSV rows: [ cycle, target, chip, reg, value, prev, reason ]
sub mkcsv {
    my ( $name, @r ) = @_;
    return write_file( "$tmp/$name.csv", $HEAD . join( '', map {
        my ( $c, $t, $chip, $reg, $v, $p, $why ) = @$_;
        sprintf( "%d,0,0,%d,%d,0x8000,cpu,%s,%d,%d,0x%02X,0x%02X,0,%s,0x%s\n",
            int( $c / 567264 ), int( ( $c % 567264 ) / 8 ), $c, $t, $chip, $reg, $v, $p, $why // 'none',
            $t eq 'ay' ? 'BFFD' : '00FE' )
    } @r ) );
}

sub ay { my ( $c, $reg, $v, $chip ) = @_; return [ $c, 'ay', $chip // 0, $reg, $v, 0 ] }
sub fe { my ( $c, $v, $p ) = @_; return [ $c, 'beeper', 0, 0, $v, $p ] }

# --- read_log ---------------------------------------------------------------

{
    my $f = mklog( 'log1', [ 100, 'AUD BEGIN 7 HL=60EA FX=60EA' ], [ 200, 'AUD TICK' ],
        [ 250, 'AUD INT' ], [ 300, 'AUD MARK fx A=2 C=1 B=6' ], [ 400, 'AUD END' ], [ 500, 'CASE U-x PASS' ] );
    my $l = AudioCmp::read_log( $f );
    is( scalar @{ $l->{ sections } }, 1, 'read_log: one section' );
    is_deeply( $l->{ sections }[ 0 ], { tag => 7, begin => 100, end => 400, fields => { HL => '60EA', FX => '60EA' } },
        'read_log: BEGIN tag, anchor cycle, fields, END' );
    is_deeply( $l->{ ticks }, [ 200 ], 'read_log: TICK' );
    is_deeply( $l->{ ints }, [ 250 ], 'read_log: INT' );
    is_deeply( $l->{ marks }, [ { name => 'fx', cycle => 300, fields => { A => 2, C => 1, B => 6 } } ], 'read_log: MARK' );
    # cycles above 32 bits (the 64-bit log prefix, never ${CYCLE})
    my $big = mklog( 'log2', [ 5_000_000_000, 'AUD BEGIN 1' ] );
    is( AudioCmp::read_log( $big )->{ sections }[ 0 ]{ begin }, 5_000_000_000, 'read_log: 64-bit cycle' );
    for my $bad ( [ 'AUD END', 'END without a section' ], [ 'AUD FOO', 'unknown AUD line' ],
        [ 'AUD BEGIN', 'without a name' ], [ 'AUD BEGIN 1 HL', 'bad field' ] ) {
        my $f = mklog( 'bad', [ 1, $bad->[ 0 ] ] );
        ok( !eval { AudioCmp::read_log( $f ); 1 } && $@ =~ /\Q$bad->[1]\E/, "read_log rejects '$bad->[0]'" );
    }
}

# --- read_csv ---------------------------------------------------------------

{
    # columns found by name, in any order; only applied writes; DAC ignored
    my $f = write_file( "$tmp/cols.csv", "value,target,cycle,chip,reg,prev,reason\n"
        . "0x1F,beeper,10,0,0,0x00,none\n0x05,ay,20,1,8,0x00,none\n0x07,ay,30,0,8,0x00,dropped\n0x40,dac,40,0,0,0x00,none\n" );
    my $c = AudioCmp::read_csv( $f );
    is_deeply( $c->{ beeper }, [ [ 10, 0x1F, 0 ] ], 'read_csv: beeper row' );
    is_deeply( $c->{ ay }, [ [ 20, 1, 8, 5 ] ], 'read_csv: applied AY rows only (chip kept), DAC ignored' );
    my $g = write_file( "$tmp/nocol.csv", "frame,cycle,target\n1,2,ay\n" );
    ok( !eval { AudioCmp::read_csv( $g ); 1 } && $@ =~ /no 'chip' column/, 'read_csv: missing column rejected' );
}

# --- AY: anchors and ticks --------------------------------------------------

{
    # a write before the anchor (ROM AY setup), tick 0 (the anchoring call's
    # own writes), ticks delimited by TICK lines; tick 2 spans a frame
    # boundary (567264) and a missed interrupt: it is one tick, not two
    my $csv = AudioCmp::read_csv( mkcsv( 'ay1',
        ay( 50, 7, 0xFF ), ay( 120, 7, 0x3F ), ay( 210, 0, 1 ), ay( 220, 1, 2, 1 ),
        ay( 310, 0, 3 ), ay( 567300, 0, 4 ), ay( 1_200_000, 0, 5 ), ay( 1_300_000, 0, 6 ) ) );
    my $log = AudioCmp::read_log( mklog( 'ay1', [ 100, 'AUD BEGIN 1' ], [ 200, 'AUD TICK' ],
        [ 300, 'AUD TICK' ], [ 1_190_000, 'AUD TICK' ], [ 1_250_000, 'AUD BEGIN 2' ], [ 1_280_000, 'AUD TICK' ] ) );
    my ( $s1, $s2 ) = @{ $log->{ sections } };
    my $t = AudioCmp::ay_section( $csv, $log, $s1 );
    is_deeply( $t, [ '07=3F', '00=01 1:01=02', '00=03 00=04', '00=05' ],
        'ay_section: anchor drops earlier writes; ticks by ISR entry, not frame; chip prefix; ends at the next BEGIN' );
    is_deeply( AudioCmp::ay_section( $csv, $log, $s2 ), [ '', '00=06' ], 'ay_section: next section, its own ticks' );
    my ( $next, @ticks ) = AudioCmp::section_ticks( $log, $s1 );
    is( $next, 1_250_000, 'section_ticks: ends at the next BEGIN' );
    is_deeply( \@ticks, [ 200, 300, 1_190_000 ], 'section_ticks: the section\'s ticks' );
    is_deeply( AudioCmp::ay_state( $csv, 300 ), { 7 => 0x3F, 0 => 1 }, 'ay_state: chip 0 registers before a cycle' );

    # cmp_ticks
    is( AudioCmp::cmp_ticks( $t, [ @$t ], 1, 3 ), undef, 'cmp_ticks: equal' );
    like( AudioCmp::cmp_ticks( $t, [ @$t[ 0, 1 ], '00=03', $t->[ 3 ] ], 1, 3 ), qr/^tick 2: got '00=03'/,
        'cmp_ticks: a missing write fails' );
    like( AudioCmp::cmp_ticks( $t, [ @$t[ 0 .. 2 ] ], 1, 3 ), qr/^run ended at tick 2/, 'cmp_ticks: a short run fails' );
    like( AudioCmp::cmp_ticks( [ @$t[ 0 .. 1 ] ], $t, 1, 3 ), qr/^reference ends/, 'cmp_ticks: a short reference fails' );
    is( AudioCmp::cmp_ticks( $t, [ 'x', @$t[ 1 .. 3 ] ], 1, 3 ), undef, 'cmp_ticks: ticks outside the range ignored' );
}

# --- beeper: edges and intervals ------------------------------------------

my ( $bcsv, $blog );
{
    # edges: bit 4 changes only; 0x08 (MIC) and border writes are not edges;
    # an edge before BEGIN and one after END are outside the section
    $bcsv = AudioCmp::read_csv( mkcsv( 'bp1',
        fe( 50, 0x10, 0x00 ), fe( 1000, 0x00, 0x10 ), fe( 1800, 0x08, 0x00 ), fe( 1900, 0x02, 0x08 ),
        fe( 9000, 0x10, 0x00 ), fe( 17000, 0x00, 0x10 ), fe( 25000, 0x10, 0x00 ), fe( 40000, 0x00, 0x10 ),
        fe( 48000, 0x10, 0x00 ), fe( 60000, 0x00, 0x10 ) ) );
    # the interrupt at 25000 is on an edge: it ends interval (17000, 25000]
    $blog = AudioCmp::read_log( mklog( 'bp1', [ 900, 'AUD BEGIN 4' ], [ 25000, 'AUD INT' ], [ 50000, 'AUD END' ] ) );
    my $b = AudioCmp::beeper_section( $bcsv, $blog, $blog->{ sections }[ 0 ] );
    is( $b->{ edges }, 6, 'beeper_section: EAR edges only, within BEGIN..END' );
    is_deeply( $b->{ iv }, [ [ 1000, 0 ], [ 1000, 0 ], [ 1000, 1 ], [ 1875, 0 ], [ 1000, 0 ] ],
        'beeper_section: intervals in T-states (cycles / 8), the one holding the interrupt dropped' );
    my $nolog = AudioCmp::read_log( mklog( 'bp2', [ 900, 'AUD BEGIN 4' ] ) );
    ok( !eval { AudioCmp::beeper_section( $bcsv, $nolog, $nolog->{ sections }[ 0 ] ); 1 } && $@ =~ /no AUD END/,
        'beeper_section: a section without END rejected' );

    my $ref = { edges => 6, iv => [ 1000, 1000, 1500, 1875, 1000 ] };
    is( AudioCmp::cmp_intervals( $ref, $b ), undef, 'cmp_intervals: a dropped interval is not compared' );
    # tolerance 8 % + 6: 1000 -> 86
    my $c = { edges => 6, iv => [ [ 1086, 0 ], [ 914, 0 ], [ 1000, 1 ], [ 1875, 0 ], [ 1000, 0 ] ] };
    is( AudioCmp::cmp_intervals( $ref, $c ), undef, 'cmp_intervals: at the tolerance' );
    $c->{ iv }[ 1 ][ 0 ] = 913;
    like( AudioCmp::cmp_intervals( $ref, $c ), qr/^interval 1: got=913 want=1000\+-86/, 'cmp_intervals: just outside it fails' );
    like( AudioCmp::cmp_intervals( $ref, { %$b, edges => 7 } ), qr/^edges=7 want=6/, 'cmp_intervals: another edge count fails' );
    my $most = { edges => 6, iv => [ map { [ 1000, $_ < 3 ? 1 : 0 ] } 0 .. 4 ] };
    like( AudioCmp::cmp_intervals( { edges => 6, iv => [ (1000) x 5 ] }, $most ), qr/^only 2 of 5 intervals compared/,
        'cmp_intervals: most intervals dropped fails' );

    is( AudioCmp::cmp_edges( { edges => 100 }, { edges => 110 }, 10 ), undef, 'cmp_edges: +10 % passes' );
    is( AudioCmp::cmp_edges( { edges => 100 }, { edges => 90 }, 10 ), undef, 'cmp_edges: -10 % passes' );
    like( AudioCmp::cmp_edges( { edges => 100 }, { edges => 111 }, 10 ), qr/^edges=111 want=100\+-10%/, 'cmp_edges: +11 % fails' );
    like( AudioCmp::cmp_edges( { edges => 100 }, { edges => 89 }, 10 ), qr/^edges=89/, 'cmp_edges: -11 % fails' );
}

# --- reference files ------------------------------------------------------

{
    # a beeper reference holds every section's edges and intervals
    my $csv = AudioCmp::read_csv( mkcsv( 'r1', fe( 1000, 0x10, 0 ), fe( 9000, 0, 0x10 ), fe( 17000, 0x10, 0 ) ) );
    my $log = AudioCmp::read_log( mklog( 'r1', [ 900, 'AUD BEGIN 1' ], [ 20000, 'AUD END' ] ) );
    my $out = "$tmp/b.ref";
    AudioCmp::write_ref( $out, 'beeper', $csv, $log, "two\nlines" );
    open( my $fh, '<', $out ) or die;
    is( join( '', <$fh> ), "# two\n# lines\nBEEPER 1 3 1000 1000\n", 'write_ref beeper: comment and BEEPER line' );
    close $fh;
    is_deeply( AudioCmp::read_ref( $out )->{ beeper }{ 1 }, { edges => 3, iv => [ 1000, 1000 ] }, 'read_ref beeper' );

    # an interrupt in a reference section, or a tag twice, is refused
    my $ilog = AudioCmp::read_log( mklog( 'r2', [ 900, 'AUD BEGIN 1' ], [ 5000, 'AUD INT' ], [ 20000, 'AUD END' ] ) );
    ok( !eval { AudioCmp::write_ref( "$tmp/x.ref", 'beeper', $csv, $ilog, 'x' ); 1 } && $@ =~ /interrupt in a reference/,
        'write_ref: an interrupt in a beeper reference refused' );
    my $dlog = AudioCmp::read_log( mklog( 'r3', [ 900, 'AUD BEGIN 1' ], [ 1500, 'AUD END' ], [ 1600, 'AUD BEGIN 1' ], [ 2000, 'AUD END' ] ) );
    ok( !eval { AudioCmp::write_ref( "$tmp/x.ref", 'beeper', $csv, $dlog, 'x' ); 1 } && $@ =~ /twice/,
        'write_ref: a tag twice refused' );

    # AY: one line per tick, empty ticks too
    my $acsv = AudioCmp::read_csv( mkcsv( 'r4', ay( 150, 8, 0 ), ay( 250, 0, 0xA8 ), ay( 260, 7, 0x3D ) ) );
    my $alog = AudioCmp::read_log( mklog( 'r4', [ 100, 'AUD BEGIN 3' ], [ 200, 'AUD TICK' ], [ 300, 'AUD TICK' ] ) );
    AudioCmp::write_ref( "$tmp/a.ref", 'ay', $acsv, $alog, 'ay' );
    open( $fh, '<', "$tmp/a.ref" ) or die;
    is( join( '', <$fh> ), "# ay\nAY 3 0 08=00\nAY 3 1 00=A8 07=3D\nAY 3 2\n", 'write_ref ay: one line per tick' );
    close $fh;
    is_deeply( AudioCmp::read_ref( "$tmp/a.ref" )->{ ay }{ 3 }, [ '08=00', '00=A8 07=3D', '' ], 'read_ref ay' );
    ok( !eval { AudioCmp::write_ref( "$tmp/x.ref", 'psg', $acsv, $alog, 'x' ); 1 } && $@ =~ /unknown kind/,
        'write_ref: unknown kind refused' );
    write_file( "$tmp/bad.ref", "# c\nAY 3 x 00=01\n" );
    ok( !eval { AudioCmp::read_ref( "$tmp/bad.ref" ); 1 } && $@ =~ /bad line/, 'read_ref: malformed line refused' );

    # command line
    my $lf = mklog( 'cli', [ 100, 'AUD BEGIN 3' ], [ 200, 'AUD TICK' ], [ 300, 'AUD TICK' ] );
    my $cf = mkcsv( 'cli', ay( 150, 8, 0 ), ay( 250, 0, 0xA8 ), ay( 260, 7, 0x3D ) );
    is( system( 'perl', $audiocmp, '--write-ref', "$tmp/cli.ref", '--kind', 'ay', '--csv', $cf, '--log', $lf, '--comment', 'ay' ), 0,
        'command line --write-ref' );
    is_deeply( AudioCmp::read_ref( "$tmp/cli.ref" ), AudioCmp::read_ref( "$tmp/a.ref" ), 'command line: same reference' );
    is( system( "perl '$audiocmp' --kind ay 2>/dev/null" ) >> 8, 2, 'command line: usage error exits 2' );
}

done_testing();
