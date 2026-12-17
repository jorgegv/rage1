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

# tests/lib/cpc/ticksout.pl - the result of a CPC tier U program run under
# z88dk-ticks (doc/testing/TEST-PLAN.md §6a)
#
# usage: ticksout.pl --case <run case ID> --out <magic.out> <ticks.map> <ram.bin>
#
# <ram.bin> is what `z88dk-ticks -output ram.bin` writes when the program
# stops: the 64K of RAM, then the registers (PC at offset 0x10006).
# Writes the program's output lines, the NUL-terminated text in rt_out
# (tests/lib/rt/rt.c), to <magic.out>, and prints one line for the run
# case:
#
#   CASE <ID> PASS                 the program stopped at ticks_exit after
#                                  rt_done() wrote END, it called no
#                                  firmware entry and its output fit rt_out
#   CASE <ID> FAIL <reasons>       otherwise
#
# Exit status 0, also when the case fails; 2 on a usage or file error.

use strict;
use warnings;
use Getopt::Long;

my ( $case, $out );
GetOptions( 'case=s' => \$case, 'out=s' => \$out )
    and defined $case and defined $out and @ARGV == 2
    or die "usage: ticksout.pl --case <ID> --out <magic.out> <ticks.map> <ram.bin>\n";
my ( $map_file, $ram_file ) = @ARGV;

# symbol addresses from the z88dk map: "<name> = $XXXX ; ..."
my %sym;
open my $mf, '<', $map_file or do { print STDERR "ticksout.pl: $map_file: $!\n"; exit 2 };
while (<$mf>) {
    $sym{$1} = hex($2) if /^(\S+)\s*=\s*\$([0-9A-Fa-f]{1,4})\b/;
}
close $mf;
for my $s (qw( _rt_out ticks_exit ticks_fw_called )) {
    defined $sym{$s} or do { print STDERR "ticksout.pl: $map_file: no symbol $s\n"; exit 2 };
}

open my $rf, '<:raw', $ram_file or do { print STDERR "ticksout.pl: $ram_file: $!\n"; exit 2 };
my $ram = do { local $/; <$rf> };
close $rf;
length($ram) >= 0x10008 or do { print STDERR "ticksout.pl: $ram_file: too short\n"; exit 2 };

my $rt_size = 2048;     # RT_OUT_SIZE, tests/lib/rt/rt.h
my $buf = substr( $ram, $sym{_rt_out}, $rt_size );
my $nul = index( $buf, "\0" );
my $text = $nul < 0 ? $buf : substr( $buf, 0, $nul );
open my $of, '>:raw', $out or do { print STDERR "ticksout.pl: $out: $!\n"; exit 2 };
print $of $text;
close $of;

my @why;
my $pc = unpack( 'v', substr( $ram, 0x10006, 2 ) );
if ( $pc != $sym{ticks_exit} ) {
    push @why, sprintf( 'stopped at PC 0x%04X, not at ticks_exit: the T-state bound (FRAMES) was reached', $pc );
}
push @why, 'a firmware entry was called (there is no firmware under z88dk-ticks)'
    if ord( substr( $ram, $sym{ticks_fw_called}, 1 ) );
push @why, "the output filled rt_out ($rt_size bytes): lines lost"
    if length($text) >= $rt_size - 1;
push @why, 'no END line: rt_done() was not reached'
    if $text !~ /(^|\n)END\n/;

print "CASE $case ", ( @why ? 'FAIL ' . join( '; ', @why ) : 'PASS' ), "\n";
exit 0;
