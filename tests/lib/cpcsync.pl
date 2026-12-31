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

# cpcsync.pl - set the engine's clock of a Caprice32 snapshot, for tier C's
# SYNC (doc/testing/TEST-PLAN.md §7a, #482)
#
#   cpcsync.pl <in.sna> <main.map> <out.sna>
#
# Writes <in.sna> to <out.sna> with the engine's clock at zero:
# current_time (hour, min, sec, frame and the 32-bit ticks) and the ISR's
# divide-by-six counter (cpc_isr_div_counter), at the addresses main.map
# (the build's map file) gives them.  The clock counts from the moment the
# game set up its interrupts, at the end of its load, so a game run from
# <out.sna> on does not depend on how long the load took: the seed of the
# PRNG (taken from the clock when the game starts) and the frame boundary
# of the game loop (every 6th of the gate array's interrupts) are the same.
#
# The address is in the RAM the CPU sees: the snapshot's RAM is physical
# (SNA version 1 or later: a 256-byte header, then the RAM), so it is
# translated with the gate array's RAM configuration at SNA offset 0x41
# (the 6128's configurations 0-7; no expansion RAM).
#
# A snapshot taken inside the ISR (#526) gives the same clock: zero once the
# ISR has ended.
# - In its short part, with at most AF on the stack (the count to six, up to
#   the 50 Hz body, and the exit), the ISR is ended in the snapshot: AF and PC
#   are taken from the stack, and the interrupts are on.
# - In its 50 Hz body (isr_busy set) the counter is zero already.  If
#   do_timer_tick() has not ended yet, it is run from its start with the clock
#   one tick before zero (it has no arguments and nothing on the stack).
#
# Fails (a message on stderr, exit status not 0) if a symbol is missing, the
# snapshot is not one, the code of the ISR or of its body is not as described
# here, a ROM is enabled or the clock has not run (the game does not own the
# machine yet, or has not set up its interrupts: its load has not ended).

use strict;
use warnings;

my %BLOCKS = (    # RAM configuration => the 16K blocks at 0x0000, 0x4000, 0x8000, 0xC000
    0 => [ 0, 1, 2, 3 ], 1 => [ 0, 1, 2, 7 ], 2 => [ 4, 5, 6, 7 ], 3 => [ 0, 3, 2, 7 ],
    4 => [ 0, 4, 2, 3 ], 5 => [ 0, 5, 2, 3 ], 6 => [ 0, 6, 2, 3 ], 7 => [ 0, 7, 2, 3 ],
);

@ARGV == 3 or die "usage: cpcsync.pl <in.sna> <main.map> <out.sna>\n";
my ( $in, $map, $out ) = @ARGV;

my %sym;
open( my $mf, '<', $map ) or die "cpcsync.pl: $map: $!\n";
while ( <$mf> ) {
    my @f = split;
    $sym{ $f[0] } = hex( substr( $f[2], 1 ) ) if @f > 4 and $f[1] eq '=' and $f[2] =~ /^\$[0-9A-Fa-f]{1,4}$/ and $f[4] eq 'addr,';
}
close( $mf );
for ( qw( _current_time _cpc_isr_div_counter _isr_busy _rage1_cpc_isr _rage1_cpc_isr_exit _rage1_50hz_tick _do_timer_tick ) ) {
    defined( $sym{ $_ } ) or die "cpcsync.pl: $map: no symbol $_\n";
}
# the end of do_timer_tick(): the next C function (_name).  The map also has
# the labels inside a function (l_name_00133)
my ( $timer_end ) = sort { $a <=> $b } grep { $_ > $sym{ _do_timer_tick } } map { $sym{ $_ } } grep { /^_/ } keys( %sym );
defined( $timer_end ) or die "cpcsync.pl: $map: no function after _do_timer_tick\n";

open( my $fh, '<:raw', $in ) or die "cpcsync.pl: $in: $!\n";
my $d = do { local $/; <$fh> };
close( $fh );
substr( $d, 0, 8 ) eq 'MV - SNA' or die "cpcsync.pl: $in: not an SNA snapshot\n";
my $ram_kb = unpack( 'v', substr( $d, 0x6B, 2 ) );
length( $d ) >= 0x100 + $ram_kb * 1024 or die "cpcsync.pl: $in: short snapshot\n";
my $rom = ord( substr( $d, 0x40, 1 ) );
( $rom & 12 ) == 12 or die "cpcsync.pl: $in: a ROM is enabled (gate array ROM/mode register $rom): the game does not own the machine yet\n";
my $cfg = ord( substr( $d, 0x41, 1 ) ) & 0x3F;    # the low 6 bits of the RAM configuration register
$cfg < 8 or die "cpcsync.pl: $in: RAM configuration $cfg (expansion RAM) not handled\n";

# the snapshot offset of a CPU address
sub offset {
    my $a = shift;
    my $off = 0x100 + $BLOCKS{ $cfg }[ $a >> 14 ] * 0x4000 + ( $a & 0x3FFF );
    $off < 0x100 + $ram_kb * 1024 or die "cpcsync.pl: $in: address $a is in RAM block beyond the snapshot's ${ram_kb}K\n";
    return $off;
}

join( '', map { substr( $d, offset( $sym{ _current_time } + $_ ), 1 ) } 4 .. 7 ) ne "\0" x 4
    or die "cpcsync.pl: $in: the clock has not run (current_time.ticks is 0): the game has not set up its interrupts yet\n";

# $n bytes of the CPU's memory, and a word
sub bytes { my ( $a, $n ) = @_; return join( '', map { substr( $d, offset( ( $a + $_ ) & 0xFFFF ), 1 ) } 0 .. $n - 1 ); }
sub word { return unpack( 'v', bytes( shift, 2 ) ); }

# the address of some code between two addresses
sub find {
    my ( $code, $from, $to, $what ) = @_;
    my $i = index( bytes( $from, $to - $from ), $code );
    $i >= 0 or die sprintf( "cpcsync.pl: %s: no %s from 0x%04X to 0x%04X: not the interrupt routine expected\n", $in, $what, $from, $to - 1 );
    return $from + $i;
}

my ( $isr, $exit, $body, $timer ) = @sym{ qw( _rage1_cpc_isr _rage1_cpc_isr_exit _rage1_50hz_tick _do_timer_tick ) };
bytes( $isr, 1 ) eq "\xF5" or die "cpcsync.pl: $in: no push af at _rage1_cpc_isr: not the interrupt routine expected\n";
my $count_exit = find( "\xF1\xFB\xC9", $isr, $exit, 'pop af, ei, ret' );              # after the count to six
my $save = find( "\xC5\xD5\xE5", $isr, $exit, 'push bc, de, hl' );                   # the 50 Hz body starts
my $call = find( pack( 'Cv', 0xCD, $body ), $save, $exit, 'call _rage1_50hz_tick' );
find( "\xF1\xFB\xC9", $exit, $exit + 3, 'pop af, ei, ret' );
my $timer_call = find( pack( 'Cv', 0xCD, $timer ), $body, $body + 32, 'call _do_timer_tick' );

my ( $sp, $pc ) = unpack( 'vv', substr( $d, 0x21, 4 ) );
# the short part of the ISR: end it
my $no_af = grep { $pc == $_ } 0x38, $isr, map { ( $_ + 1, $_ + 2 ) } $count_exit, $exit;
if ( $no_af or ( $pc > $isr and $pc < $save ) or $pc == $exit ) {
    if ( not $no_af ) {
        substr( $d, 0x11, 2 ) = bytes( $sp, 2 );
        $sp += 2;
    }
    $pc = word( $sp );
    $sp += 2;
    substr( $d, 0x1B, 2 ) = "\1\1";
}
# the 50 Hz body: is this tick still to be counted?
my $clock = "\0" x 8;
if ( ord( bytes( $sym{ _isr_busy }, 1 ) ) ) {
    my $in_timer = ( $pc >= $timer and $pc < $timer_end );
    if ( $in_timer ) {
        word( $sp ) == $timer_call + 3 or die "cpcsync.pl: $in: do_timer_tick() has something on the stack: not the interrupt routine expected\n";
        $pc = $timer;
    }
    if ( $in_timer or ( $pc >= $save and $pc <= $call ) or ( $pc >= $body and $pc <= $timer_call ) ) {
        $clock = pack( 'C4V', 255, 59, 59, 49, 0xFFFFFFFF );
    }
}
substr( $d, 0x21, 4 ) = pack( 'vv', $sp, $pc );
substr( $d, offset( $sym{ _current_time } + $_ ), 1 ) = substr( $clock, $_, 1 ) for 0 .. 7;
substr( $d, offset( $sym{ _cpc_isr_div_counter } ), 1 ) = "\0";

open( $fh, '>:raw', $out ) or die "cpcsync.pl: $out: $!\n";
print $fh $d;
close( $fh ) or die "cpcsync.pl: $out: $!\n";
