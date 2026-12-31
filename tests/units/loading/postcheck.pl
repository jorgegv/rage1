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
# postcheck.pl <variant> <target> <run dir> - POSTCHECK of the tier U program
# "loading" (doc/testing/TEST-PLAN.md 3.3, 6.16). Variants sub48 and sub128
# only (the others report nothing here): reads what the script logged
# (variants/<variant>/test.jds) and prints the CASE lines of U-loading-01
# (and, in sub128, U-loading-02).
#
# Expected values come from the data: the SINGLE_USE_BLOB lines of the
# staged Game.gdata (defaults of doc/design/DATAGEN.md: ORG_ADDRESS = LOAD_ADDRESS,
# RUN_ADDRESS = ORG_ADDRESS, COMPRESS = 0) and the SUB binaries assembled
# from game_src/sub_<name>/ (build/generated/sub_<name>.bin; a COMPRESS=1
# SUB is loaded as sub_<name>.bin.zx0, the block the build puts on the tape).
#
# U-loading-01, one check per property (the first failed one is reported,
# with the number of failed checks):
#   1  the script saw the asm loader's entry and main's
#   2  every SUB was entered once (at main: entries = SUBs), in GAME_CONFIG order
#   3  each entry is at the SUB's RUN_ADDRESS
#   4  with interrupts disabled (IFF1 = 0)
#   5  after the previous SUB's key was pressed (each SUB waits for a key;
#      at main, the last SUB's key was pressed)
#   6  no SUB with RUN_ADDRESS > ORG_ADDRESS was executed at its ORG bytes
#   7  at the first SUB entry (every SUB loaded), the bytes at each LOAD_ADDRESS
#      are the SUB's tape block
#   8  at each SUB's entry, the bytes at its ORG_ADDRESS are the SUB binary
#      (decompressed for COMPRESS=1)
#   9  a swapped SUB (LOAD_ADDRESS != ORG_ADDRESS, not compressed) is swapped
#      back: at main, LOAD_ADDRESS holds the SUB again and ORG_ADDRESS what it
#      held at the first SUB entry (all SUBs loaded, none swapped in yet)
#  10  the loader's stack is between its end and the main start (D-112,
#      #275): at each tape load of the loader (the ROM's LD_BYTES at
#      0x0562, where the loader enters it, D-128, #297; at least one per SUB
#      and one for main) and at each SUB entry, the return address
#      [SP, SP + 2) is inside [loader ORG + asmloader.bin size, main start);
#      and the lowest byte the loader wrote below main start, from its first
#      tape load to main's start (its stack and the SUBs'),
#      is in that range too; main start is 0x5F00 (48K) or base_code_address
#      of interrupts_128 in etc/rage1-config.yml (128K), the loader ORG
#      0x5E00 or 0x8000
# U-loading-02 (sub128): the SUB at 0x5B00 is loaded first, and every load
# after it works:
#   1  a SUB with LOAD_ADDRESS 0x5B00 is the first of GAME_CONFIG
#   2  every SUB's bytes at LOAD_ADDRESS are its tape block (check 7 above)
#   3  it runs at 0x5B00 with its bytes there (checks 3 and 8 above)
#   4  the game starts after the SUBs: main and rt_done are reached

use strict;
use warnings;
use FindBin;

my ( $variant, $target, $dir ) = @ARGV;
defined( $dir ) or die "usage: $0 <variant> <target> <run dir>\n";
exit 0 if ( $variant ne 'sub48' and $variant ne 'sub128' );

sub slurp_bytes {
    my $f = shift;
    open( my $fh, '<:raw', $f ) or return undef;
    local $/;
    my $data = <$fh>;
    close( $fh );
    return [ unpack( 'C*', $data ) ];
}

sub num {
    my $v = shift;
    return hex( $1 ) if ( $v =~ /^(?:0x|\$)([0-9a-f]+)$/i );
    return $v;
}

# SUBs, in GAME_CONFIG order
my @subs;
my $gdata = "$dir/game/game_data/game_config/Game.gdata";
open( my $gfh, '<', $gdata ) or die "$gdata: $!\n";
while ( my $line = <$gfh> ) {
    $line =~ s{//.*$}{};
    next unless ( $line =~ /^\s*SINGLE_USE_BLOB\s+(.*?)\s*$/ );
    my %a = map { my ( $k, $v ) = split( /=/, $_, 2 ); ( lc( $k ), $v ) } split( /\s+/, $1 );
    my $s = { name => $a{'name'}, load => num( $a{'load_address'} ) };
    $s->{'org'} = defined( $a{'org_address'} ) ? num( $a{'org_address'} ) : $s->{'load'};
    $s->{'run'} = defined( $a{'run_address'} ) ? num( $a{'run_address'} ) : $s->{'org'};
    $s->{'compress'} = $a{'compress'} || 0;
    $s->{'bin'} = slurp_bytes( "$dir/build/generated/sub_$s->{'name'}.bin" );
    $s->{'block'} = $s->{'compress'} ? slurp_bytes( "$dir/build/generated/sub_$s->{'name'}.bin.zx0" ) : $s->{'bin'};
    push @subs, $s;
}
close( $gfh );

# the loader's stack range: [loader end, main start)
my $main_start = 0x5F00;
if ( $target =~ /^128/ ) {
    # through YAML: interrupts_128 is an alias of interrupts.zx128
    require YAML;
    my $cfg = "$FindBin::Bin/../../../etc/rage1-config.yml";
    my $yml = eval { YAML::LoadFile( $cfg ) } or die "$cfg: $@\n";
    my $bca = $yml->{'interrupts_128'}{'base_code_address'} // die "$cfg: no interrupts_128.base_code_address\n";
    $main_start = ( $bca =~ /^0x/i ? hex( $bca ) : $bca );
}
my $loader_end = ( $target =~ /^128/ ? 0x8000 : 0x5E00 ) + ( ( -s "$dir/build/generated/asmloader/asmloader.bin" ) // 0x10000 );

# what the script logged: facts and dumps
my ( %entries, @entry_order, %org_exec, %dumps, %seen, @ld_sp );
my ( $main_n, $main_key, $stk_low );
my $dump;
open( my $lfh, '<', "$dir/run.log" ) or die "$dir/run.log: $!\n";
while ( my $line = <$lfh> ) {
    next unless ( $line =~ /\[jds F:\d+ C:\d+\] (.*?)(?: \[client \d+\])?\s*$/ );
    my $msg = $1;
    if ( $msg =~ /^([0-9A-F]{4}): ((?:[0-9A-F]{2} ?)+)$/ and defined( $dump ) ) {
        my ( $addr, @b ) = ( hex( $1 ), map { hex } split( ' ', $2 ) );
        $dump->{'start'} //= $addr;
        push @{ $dump->{'bytes'} }, @b if ( $addr == $dump->{'start'} + scalar( @{ $dump->{'bytes'} } ) );
        next;
    }
    $dump = undef;
    if ( $msg =~ /^DUMP (\w+) (\w+) (0x[0-9A-F]+)$/i ) {
        $dump = $dumps{"$1 $2 " . hex( $3 )} = { bytes => [] };
    } elsif ( $msg =~ /^SUB (\w+) entry n=(\d+) pc=([0-9A-F]+) iff1=(\d+) key=(\d+) sp=([0-9A-F]+)$/i ) {
        push @{ $entries{ $1 } }, { n => $2, pc => hex( $3 ), iff1 => $4, key => $5, sp => hex( $6 ) };
        push @entry_order, $1;
    } elsif ( $msg =~ /^STACK low=([0-9A-F]+)$/i ) {
        $stk_low = hex( $1 );
    } elsif ( $msg =~ /^LD_BYTES sp=([0-9A-F]+)$/i ) {
        push @ld_sp, hex( $1 );
    } elsif ( $msg =~ /^SUB (\w+) ORG executed/ ) {
        $org_exec{ $1 }++;
    } elsif ( $msg =~ /^MAIN entry n=(\d+) key=(\d+)$/ ) {
        ( $main_n, $main_key ) = ( $1, $2 );
    } elsif ( $msg =~ /^(LOADER entry|rt_done)/ ) {
        $seen{ $1 } = 1;
    }
}
close( $lfh );

# a dump of the script compared with the expected bytes: '' if equal, else why
sub dump_differs {
    my ( $tag, $name, $addr, $want ) = @_;
    my $d = $dumps{"$tag $name $addr"};
    return sprintf( "no dump '%s %s 0x%04X'", $tag, $name, $addr ) if ( not defined( $d ) );
    return "no expected bytes for $tag $name" if ( not defined( $want ) or not @$want );
    return sprintf( "dump '%s %s' has %d bytes, want %d", $tag, $name, scalar( @{ $d->{'bytes'} } ), scalar( @$want ) )
        if ( @{ $d->{'bytes'} } < @$want );
    foreach my $i ( 0 .. $#$want ) {
        return sprintf( "%s %s: byte at 0x%04X is 0x%02X, want 0x%02X", $tag, $name, $addr + $i, $d->{'bytes'}[ $i ], $want->[ $i ] )
            if ( $d->{'bytes'}[ $i ] != $want->[ $i ] );
    }
    return '';
}

# case accounting, as rt does: the first failed check and the number of failures
sub report {
    my ( $id, $fails ) = @_;
    if ( not @$fails ) {
        print "CASE $id PASS\n";
    } else {
        printf "CASE %s FAIL check=%d %s fails=%d\n", $id, $fails->[0][0], $fails->[0][1], scalar( @$fails );
    }
}

my @f1;
my $chk = sub { my ( $list, $n, $ok, $why ) = @_; push @$list, [ $n, $why ] if ( not $ok ); return $ok; };

$chk->( \@f1, 1, scalar( @subs ), 'no SINGLE_USE_BLOB in the staged Game.gdata' );
$chk->( \@f1, 1, $seen{'LOADER entry'}, 'the asm loader entry was not seen' );
$chk->( \@f1, 1, defined( $main_n ), 'main was not reached' );
$chk->( \@f1, 2, ( defined( $main_n ) and $main_n == scalar( @subs ) ), sprintf( 'SUB entries at main: %s, want %d', $main_n // 'none', scalar( @subs ) ) );
$chk->( \@f1, 2, join( ' ', @entry_order ) eq join( ' ', map { $_->{'name'} } @subs ),
    sprintf( "SUB entry order '%s', want '%s'", join( ' ', @entry_order ), join( ' ', map { $_->{'name'} } @subs ) ) );
foreach my $i ( 0 .. $#subs ) {
    my $s = $subs[ $i ];
    my $e = $entries{ $s->{'name'} } // [];
    $chk->( \@f1, 2, scalar( @$e ) == 1, sprintf( 'SUB %s entered %d times, want 1', $s->{'name'}, scalar( @$e ) ) );
    if ( @$e ) {
        $chk->( \@f1, 3, $e->[0]{'pc'} == $s->{'run'}, sprintf( 'SUB %s entered at 0x%04X, want RUN_ADDRESS 0x%04X', $s->{'name'}, $e->[0]{'pc'}, $s->{'run'} ) );
        $chk->( \@f1, 4, $e->[0]{'iff1'} == 0, "SUB $s->{'name'} entered with interrupts enabled" );
        $chk->( \@f1, 5, ( $i == 0 or $e->[0]{'key'} == 2 ), "SUB $s->{'name'} entered before the key of the previous SUB was pressed" );
    }
    $chk->( \@f1, 6, not( $org_exec{ $s->{'name'} } ), "SUB $s->{'name'} executed at its ORG bytes" );
}
$chk->( \@f1, 5, ( defined( $main_key ) and $main_key == 2 ), 'main reached before the key of the last SUB was pressed' );
my $load_ok = 1;
foreach my $s ( @subs ) {
    my $why = dump_differs( 'load', $s->{'name'}, $s->{'load'}, $s->{'block'} );
    $chk->( \@f1, 7, $why eq '', $why ) or $load_ok = 0;
}
foreach my $s ( @subs ) {
    my $why = dump_differs( 'run', $s->{'name'}, $s->{'org'}, $s->{'bin'} );
    $chk->( \@f1, 8, $why eq '', $why );
}
foreach my $s ( grep { not $_->{'compress'} and $_->{'load'} != $_->{'org'} } @subs ) {
    my $why = dump_differs( 'main', $s->{'name'}, $s->{'load'}, $s->{'bin'} );
    $chk->( \@f1, 9, $why eq '', $why );
    my $pre = $dumps{"pre $s->{'name'} $s->{'org'}"};
    $why = $pre ? dump_differs( 'main', $s->{'name'}, $s->{'org'}, [ @{ $pre->{'bytes'} }[ 0 .. scalar( @{ $s->{'bin'} // [] } ) - 1 ] ] )
                : sprintf( "no dump 'pre %s 0x%04X'", $s->{'name'}, $s->{'org'} );
    $chk->( \@f1, 9, $why eq '', $why );
}
my $in_stack = sub { my $sp = shift; return ( $sp >= $loader_end and $sp + 2 <= $main_start ); };
$chk->( \@f1, 10, scalar( @ld_sp ) >= scalar( @subs ) + 1, sprintf( '%d loader tape loads seen, want at least %d', scalar( @ld_sp ), scalar( @subs ) + 1 ) );
foreach my $sp ( @ld_sp ) {
    $chk->( \@f1, 10, $in_stack->( $sp ), sprintf( 'LD_BYTES called with SP 0x%04X, outside [0x%04X, 0x%04X)', $sp, $loader_end, $main_start ) );
}
$chk->( \@f1, 10, ( defined( $stk_low ) and $stk_low >= $loader_end and $stk_low < $main_start ),
    sprintf( 'lowest loader stack byte %s, outside [0x%04X, 0x%04X)', defined( $stk_low ) ? sprintf( '0x%04X', $stk_low ) : 'not logged', $loader_end, $main_start ) );
foreach my $s ( @subs ) {
    foreach my $e ( @{ $entries{ $s->{'name'} } // [] } ) {
        $chk->( \@f1, 10, $in_stack->( $e->{'sp'} ), sprintf( 'SUB %s entered with SP 0x%04X, outside [0x%04X, 0x%04X)', $s->{'name'}, $e->{'sp'}, $loader_end, $main_start ) );
    }
}
report( 'U-loading-01', \@f1 );

if ( $variant eq 'sub128' ) {
    my @f2;
    my $first = $subs[0];
    if ( $chk->( \@f2, 1, ( $first and $first->{'load'} == 0x5B00 ), 'the first SUB of GAME_CONFIG is not loaded at 0x5B00' ) ) {
        $chk->( \@f2, 2, $load_ok, 'a SUB block is wrong after the load at 0x5B00 (U-loading-01 check 7)' );
        my $e = $entries{ $first->{'name'} } // [];
        $chk->( \@f2, 3, ( @$e == 1 and $e->[0]{'pc'} == 0x5B00 and dump_differs( 'run', $first->{'name'}, 0x5B00, $first->{'bin'} ) eq '' ),
            "SUB $first->{'name'} did not run at 0x5B00 with its bytes there" );
    }
    $chk->( \@f2, 4, ( defined( $main_n ) and $seen{'rt_done'} ), 'main or rt_done not reached after the SUBs' );
    report( 'U-loading-02', \@f2 );
}
