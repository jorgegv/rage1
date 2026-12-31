#!/usr/bin/perl

use strict;
use warnings;
use utf8;

use Getopt::Long qw(:config no_ignore_case);
use Data::Dumper;

# B3-1: parameterise the lowmem threshold so non-ZX128 platforms with a
# different swap-window address can reuse this check. Default 0xC000
# preserves historical ZX 128 behaviour exactly (every symbol linked at
# or above this address is flagged as a lowmem violation).
my $map_file   = 'main.map';
my $verbose;
my $opt_b;
my $threshold_raw = '0xC000';

GetOptions(
    'm=s'         => \$map_file,
    'v'           => \$verbose,
    'threshold=s' => \$threshold_raw,
    'b=s'         => \$opt_b,
) or die "** Usage: $0 [-m <map_file>] [-v] [--threshold <addr>] [-b \"<map> ...\"] <symbol> ...\n";

# Accept 0xNNNN or decimal forms.
my $threshold = ( $threshold_raw =~ /^0[xX]/ )
    ? oct( $threshold_raw )
    : $threshold_raw + 0;

my @symbols = @ARGV;

open my $map, "<", $map_file or
    die "** Could not open $map_file for reading\n";

# first parse the map file and get a symbol table
my %symbol_address;
while ( my $line = <$map> ) {
    chomp $line;
    if ( $line =~ /^(_?[\w]+)\s+=\s+\$([A-Fa-f\d]+)\s+; addr/ ) {
        $symbol_address{ $1 } = hex( $2 );
    }
}

# then match each symbol against the symbol table
print "Checking LOWMEM symbols...";

my $errors;
my $highest = 0;
foreach my $sym ( @symbols ) {
    my $addr = 0;
    if ( defined( $symbol_address{ $sym } ) ) {
        $addr = $symbol_address{ $sym };
    }
    if ( defined( $symbol_address{ '_' . $sym } ) ) {
        $addr = $symbol_address{ '_' . $sym };
    }
    if ( $addr >= $threshold ) {
        $errors++;
        $highest = $addr if $addr > $highest;
        printf( "\n** Warning: symbol '%s' linked at address \$%X", $sym, $addr );
    } else {
        if ( $verbose ) {
            printf( "Symbol '%s' linked at address \$%X [OK]\n", $sym, $addr );
        }
    }
}

print ( $errors ? "\n" : "OK\n" );
# the bytes over the last address allowed, $threshold - 1.  The code of the cell
# maps (#530) is in this memory
printf( "** Error: these symbols must be below \$%X, and the highest starts %d bytes over it: reduce the program size%s\n",
    $threshold, $highest - $threshold + 1, defined( $symbol_address{'_cell_map_draw'} ) ? ', or try SCREEN_STORE BTILE (doc/design/SCREEN-STORE.md)' : '' )
    if $errors;

# -b "<map> ...": maps of code linked on its own to run in a bank paged in
# at 0xC000 (CODESETs, banked code).  Such code gets its own copy of every
# library function it calls, and SP1's copy works on SP1's data at fixed
# addresses in bank 0 (0xD1ED-0xFFFF), which are not there while the bank
# is paged in: SP1 code in one of these maps fails the build.  SP1 library
# code is in section code_temp_sp1, from modules under temp/sp1/ (checked
# in the maps of z88dk v22110 and v23854); either one is a match.
# JSP is the same (its tables are at 0xE840-0xFFFF), but it is not a library:
# a call to it from a bank does not link.  Its code gets into a bank only when
# the game's sources have a copy of it there: its symbols, wherever their file
# is, begin with jsp_.
my $bank_errors = 0;
if ( defined( $opt_b ) ) {
    print "Checking banked maps for SP1 and JSP code...";
    foreach my $bank_map ( split( ' ', $opt_b ) ) {
        open my $bm, "<", $bank_map or
            die "\n** Could not open $bank_map for reading\n";
        my @lib_syms;
        while ( my $line = <$bm> ) {
            chomp $line;
            # <name> = $<addr> ; addr, <scope>, , <module>, <section>, <file>:<line>
            if ( $line =~ /^(\S+)\s+=\s+\$[A-Fa-f\d]+\s+;\s*addr,\s*(\w+),[^,]*,\s*([^,]*),\s*([^,]*),\s*(\S*)/ ) {
                my ( $sym, $scope, $section, $file ) = ( $1, $2, $4, $5 );
                my $lib = ( $section =~ /_temp_sp1$/ or $file =~ m{^temp/sp1/} ) ? 'SP1' : $sym =~ /^_?jsp_/ ? 'JSP' : next;
                push @lib_syms, { name => $sym, lib => $lib, public => ( $scope eq 'public' ) };
            }
        }
        close $bm;
        next if not @lib_syms;
        # name the public symbols (the local labels add nothing)
        my @named = grep { $_->{'public'} } @lib_syms;
        @named = ( $lib_syms[0] ) if not @named;
        foreach my $s ( @named ) {
            $bank_errors++;
            printf( "\n** Error: %s: %s symbol '%s' linked into a bank: %s must not be used from a CODESET or banked code (its data are at %s-0xFFFF in bank 0)",
                $bank_map, $s->{'lib'}, $s->{'name'}, $s->{'lib'}, $s->{'lib'} eq 'SP1' ? '0xD1ED' : '0xE840' );
        }
    }
    print ( $bank_errors ? "\n" : "OK\n" );
}

# a symbol above 0xC000, or SP1 or JSP code in a bank, fails the build
exit( ( $errors or $bank_errors ) ? 1 : 0 );
