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
# Fails (a message on stderr, exit status not 0) if a symbol is missing, the snapshot
# is not one, a ROM is enabled or the clock has not run (the game does not
# own the machine yet, or has not set up its interrupts: its load has not
# ended) or the snapshot was taken inside the ISR's 50 Hz body (isr_busy
# set: the body would move the clock on after it is set) or inside the ISR
# itself (PC from _rage1_cpc_isr to the first symbol after
# _rage1_cpc_isr_exit: between the read and the write-back of the counter,
# or before isr_busy is set, the ISR would undo the zeroing).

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
for ( qw( _current_time _cpc_isr_div_counter _isr_busy _rage1_cpc_isr _rage1_cpc_isr_exit ) ) {
    defined( $sym{ $_ } ) or die "cpcsync.pl: $map: no symbol $_\n";
}
# the ISR's end: the first symbol after its exit path
my ( $isr_end ) = sort { $a <=> $b } grep { $_ > $sym{ _rage1_cpc_isr_exit } } values( %sym );
defined( $isr_end ) or die "cpcsync.pl: $map: no symbol after _rage1_cpc_isr_exit\n";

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

my $pc = unpack( 'v', substr( $d, 0x23, 2 ) );
( $pc < $sym{ _rage1_cpc_isr } or $pc >= $isr_end )
    or die sprintf( "cpcsync.pl: %s: taken inside the ISR (PC 0x%04X, _rage1_cpc_isr 0x%04X-0x%04X)\n", $in, $pc, $sym{ _rage1_cpc_isr }, $isr_end - 1 );
ord( substr( $d, offset( $sym{ _isr_busy } ), 1 ) ) == 0
    or die "cpcsync.pl: $in: taken inside the ISR's 50 Hz body (isr_busy set)\n";
join( '', map { substr( $d, offset( $sym{ _current_time } + $_ ), 1 ) } 4 .. 7 ) ne "\0" x 4
    or die "cpcsync.pl: $in: the clock has not run (current_time.ticks is 0): the game has not set up its interrupts yet\n";
substr( $d, offset( $sym{ _current_time } + $_ ), 1 ) = "\0" for 0 .. 7;
substr( $d, offset( $sym{ _cpc_isr_div_counter } ), 1 ) = "\0";

open( $fh, '>:raw', $out ) or die "cpcsync.pl: $out: $!\n";
print $fh $d;
close( $fh ) or die "cpcsync.pl: $out: $!\n";
