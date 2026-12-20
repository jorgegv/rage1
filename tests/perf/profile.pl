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

# tests/perf/profile.pl - P-03 per-function profile of one game (TEST-PLAN.md 8)
#
# usage: profile.pl --game G --target 48|128 --profile FULL.dat --base BASE.dat
#                   --map main.map [--banked-map FILE] [--codeset-map N=FILE ...]
#                   [--bank-bins bank_bins.cfg] [--toolchain "zcc ..."]
#                   [--top N] --out FILE
#
# FULL.dat and BASE.dat are JNEXT --profile outputs ("<phys> <logical> <T>"
# per line; the key is the 8K page and the PC's offset in it, the logical
# column the last PC seen there) of two runs that are identical up to @main,
# where BASE stops. BASE is subtracted key by key: that removes the loader,
# the SUBs and the ROM time before main (ROM pages share the page numbers 0-7
# with RAM banks 0-3, so ROM and RAM time can share a key). A key with less
# time in FULL than in BASE means the two runs were not identical: an error.
#
# What is left is attributed by page (the bank table) to a map: RAM below
# 0xC000 and bank 0 to main.map; on 128K, the engine's code bank
# (ENGINE_CODE_MEMORY_BANK, engine/include/rage1/memory.h) to the banked code
# map and a codeset's bank (bank_bins.cfg) to its map. A key whose last PC is
# below 0x4000 is ROM. In a map, an address belongs to the closest code label
# at or below it (type addr, a code or smc section, a public label or an
# underscore-prefixed one; smc_user holds JSP's self-modifying redraw code,
# #450); time below the map's first code label is one entry. Writes the
# functions by T-states, highest first (all of them, or the --top N), to
# --out.

use strict;
use warnings;
use Getopt::Long;
use FindBin;
use File::Spec;

my ( $game, $target, $full_file, $base_file, $main_map, $banked_map, @cs_args, $bank_bins, $toolchain, $top, $out );
GetOptions(
    'game=s'        => \$game,
    'target=s'      => \$target,
    'profile=s'     => \$full_file,
    'base=s'        => \$base_file,
    'map=s'         => \$main_map,
    'banked-map=s'  => \$banked_map,
    'codeset-map=s' => \@cs_args,
    'bank-bins=s'   => \$bank_bins,
    'toolchain=s'   => \$toolchain,
    'top=i'         => \$top,
    'out=s'         => \$out,
) or die "profile.pl: bad arguments\n";
defined( $_ ) or die "profile.pl: --game, --target, --profile, --base, --map and --out are required\n"
    foreach ( $game, $target, $full_file, $base_file, $main_map, $out );
$target eq '48' or $target eq '128' or die "profile.pl: --target must be 48 or 128\n";

# a z88dk map line: "_name = $ABCD ; addr, public, , module, section, file:line"
sub read_labels {
    my $file = shift;
    open( my $fh, '<', $file ) or die "profile.pl: cannot open $file: $!\n";
    my %at;
    while ( my $line = <$fh> ) {
        $line =~ /^(\S+)\s*=\s*\$([0-9A-Fa-f]{1,8})\s*;\s*(.*)$/ or next;
        my ( $name, $addr ) = ( $1, hex( $2 ) );
        my @f = map { s/^\s+|\s+$//gr } split( /,/, $3, -1 );
        my ( $type, $scope, $section ) = ( $f[0] // '', $f[1] // '', $f[4] // '' );
        next unless ( $type eq 'addr' and $section =~ /^(code|smc)/i and ( $scope eq 'public' or $name =~ /^_/ ) );
        # several labels at one address: the C name (leading underscore) wins
        $at{ $addr } = $name if ( not defined( $at{ $addr } ) or ( $name =~ /^_/ and $at{ $addr } !~ /^_/ ) );
    }
    close $fh;
    %at or die "profile.pl: no code labels in $file\n";
    my @addrs = sort { $a <=> $b } keys %at;
    return { file => $file, addrs => \@addrs, names => [ map { $at{ $_ } } @addrs ] };
}

sub label_of {
    my ( $map, $addr ) = @_;
    my ( $a, $lo, $hi ) = ( $map->{addrs}, 0, $#{ $map->{addrs} } );
    return undef if ( $addr < $a->[0] );
    while ( $lo < $hi ) {
        my $mid = int( ( $lo + $hi + 1 ) / 2 );
        if ( $a->[ $mid ] <= $addr ) { $lo = $mid } else { $hi = $mid - 1 }
    }
    return $map->{names}[ $lo ];
}

# bank table: bank number => [ map tag, map ]
my %bank_map;
my $home = read_labels( $main_map );
if ( $target eq '128' ) {
    if ( defined $banked_map ) {
        my $h = File::Spec->catfile( $FindBin::Bin, '..', '..', 'engine', 'include', 'rage1', 'memory.h' );
        open( my $fh, '<', $h ) or die "profile.pl: cannot open $h: $!\n";
        my ( $bank ) = map { /^\s*#\s*define\s+ENGINE_CODE_MEMORY_BANK\s+(\d+)/ ? $1 : () } <$fh>;
        close $fh;
        defined( $bank ) or die "profile.pl: ENGINE_CODE_MEMORY_BANK not found in $h\n";
        $bank_map{ $bank } = [ 'banked', read_labels( $banked_map ) ];
    }
    if ( @cs_args ) {
        defined( $bank_bins ) or die "profile.pl: --codeset-map needs --bank-bins\n";
        my %cs_bank;
        open( my $fh, '<', $bank_bins ) or die "profile.pl: cannot open $bank_bins: $!\n";
        while ( my $line = <$fh> ) {
            next if ( $line =~ /^\s*(#|$)/ );
            my ( $type, $bank, $path, @items ) = split( ' ', $line );
            next unless ( defined( $type ) and $type eq 'codeset' );
            $cs_bank{ $_ } = $bank foreach @items;
        }
        close $fh;
        foreach my $arg ( @cs_args ) {
            $arg =~ /^(\d+)=(.+)$/ or die "profile.pl: --codeset-map must be N=FILE, not '$arg'\n";
            defined( $cs_bank{ $1 } ) or die "profile.pl: codeset $1 is not in $bank_bins\n";
            $bank_map{ $cs_bank{ $1 } } = [ "codeset$1", read_labels( $2 ) ];
        }
    }
}

# "<phys> <logical> <T-states>"
sub read_profile {
    my $file = shift;
    open( my $fh, '<', $file ) or die "profile.pl: cannot open $file: $!\n";
    my %p;
    while ( my $line = <$fh> ) {
        next if ( $line =~ /^\s*$/ );
        $line =~ /^([0-9A-Fa-f]+)\s+([0-9A-Fa-f]+)\s+(\d+)\s*$/
            or die "profile.pl: $file:$.: malformed line: $line";
        $p{ hex( $1 ) } = [ $3, hex( $2 ) ];
    }
    close $fh;
    return \%p;
}

my $full = read_profile( $full_file );
my $base = read_profile( $base_file );

my %t;
my ( $total_full, $total_base, $rom, $neg_keys, $neg_t ) = ( 0, 0, 0, 0, 0 );
$total_base += $_->[0] foreach values %$base;
foreach my $key ( keys %$full ) {
    my ( $tf, $pc ) = @{ $full->{ $key } };
    $total_full += $tf;
    my $d = $tf - ( exists( $base->{ $key } ) ? $base->{ $key }[0] : 0 );
    if ( $d < 0 ) { $neg_keys++; $neg_t -= $d; next }
    next if ( $d == 0 );
    my $bank = ( $key >> 13 ) >> 1;
    my ( $tag, $map ) = ( 'main', $home );
    if ( $pc < 0x4000 ) {
        $tag = 'rom';
        $map = undef;
    } elsif ( $pc >= 0xC000 and $target eq '128' and $bank != 0 ) {
        ( $tag, $map ) = defined( $bank_map{ $bank } ) ? @{ $bank_map{ $bank } } : ( "bank$bank", undef );
    }
    my $name = defined( $map ) ? label_of( $map, $pc ) : undef;
    # below the first code label: code in data, e.g. the code SP1 keeps in
    # its sprite structures on the heap
    $name //= $tag eq 'rom' ? '(ROM)' : '(below the first code label)';
    $t{ "$tag $name" } += $d;
    $rom += $d if ( $tag eq 'rom' );
}
foreach my $key ( keys %$base ) {
    next if ( exists $full->{ $key } );
    $neg_keys++;
    $neg_t += $base->{ $key }[0];
}

my $after = $total_full - $total_base;
open( my $fh, '>', $out ) or die "profile.pl: cannot write $out: $!\n";
print $fh "# P-03 profile of games/$game (target $target), JNEXT --profile, after \@main\n";
print $fh "# toolchain: " . ( $toolchain // 'unknown' ) . "\n";
printf $fh "# T-states: run %d, up to main (subtracted) %d, after main %d, ROM after main %d\n",
    $total_full, $total_base, $after, $rom;
printf $fh "# %-12s %7s  %-8s %s\n", 'T-states', '%', 'map', 'function';
my @rows = sort { $t{ $b } <=> $t{ $a } or $a cmp $b } keys %t;
splice( @rows, $top ) if ( defined( $top ) and @rows > $top );
foreach my $k ( @rows ) {
    my ( $tag, $name ) = split( / /, $k, 2 );
    printf $fh "  %-12d %6.2f%%  %-8s %s\n", $t{ $k }, $after ? 100 * $t{ $k } / $after : 0, $tag, $name;
}
close $fh;
if ( $neg_keys ) {
    print STDERR "profile.pl: $neg_keys key(s), $neg_t T-states, have less time in $full_file than in $base_file: the runs are not identical up to main\n";
    exit 1;
}
exit 0;
