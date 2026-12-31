#!/usr/bin/env perl
# T-loader-01: the asm loader tools/loadertool.pl generates for synthetic
# bank and SUB sets (doc/testing/TEST-PLAN.md §5.3).
#
# The generated asmloader.asm is read as a program: its main flow (up to the
# jump to the main binary) is interpreted into a trace of bank switches, tape
# loads, SUB swaps, decompressions and calls, with the register values each
# call gets.  The expected trace comes from the inputs and the contract:
#
#  - the loader is assembled at 0x8000 (128K) or 0x5E00 (48K), where the
#    BASIC loaders (engine/loader*/loader.bas) call it;
#  - its first acts, after "di", save the BASIC stack pointer in to_basic_sp
#    and set SP to the main binary's start, so the stack lives between the
#    loader and main, where no SUB may be loaded (D-112, #275); to_basic
#    restores the saved SP before returning to BASIC;
#  - tape blocks are loaded in the order of the final TAP (Makefile-128/-48
#    TAPS): bank_N.bin in $(wildcard) order (sorted names), each with bank N
#    paged in and loaded at 0xC000 with its file size; then bank 0 is paged
#    back (128K); then main_CODE.bin at base_code_address of interrupts_128
#    in etc/rage1-config.yml (128K) or 0x5F00 (48K); then the SUBs in
#    GAME_CONFIG order (doc/design/SINGLE-USE-BLOBS.md), at LOAD_ADDRESS, with the
#    size of the .zx0 file when COMPRESS=1; every load is a call to the
#    loader's own LD_BYTES routine with A=0xFF and carry set, followed by
#    "jp nc,to_basic";
#  - LD_BYTES is the ROM's LD_BYTES (0x0556) without its exit through
#    SA/LD-RET (0x053F), which enables interrupts: it runs the ROM prologue
#    (inc d, ex af,af', dec d, ld a,0x0f, out (0xfe),a) and jumps into the
#    ROM at 0x0562 through the symbol LD_BYTES_ROM (the only "jp 0xNNNN"
#    of the loader is the jump to main, which buildcheck B-06 reads), and
#    nothing calls 0x0556, so interrupts stay disabled from the loader's
#    first "di" to its jump to main (D-128, #297); no routine but to_basic
#    has an "ei", the helpers included (#300); the border is restored
#    from BORDCR (0x5C48) after the last load;
#  - then each SUB runs in GAME_CONFIG order, with interrupts disabled, at
#    RUN_ADDRESS (default ORG_ADDRESS, default LOAD_ADDRESS): a compressed
#    SUB is first decompressed from LOAD to ORG; an uncompressed SUB with
#    ORG != LOAD is swapped from LOAD to ORG before and back after the call;
#    interrupts are disabled at every swap and decompression too, so the
#    ROM ISR cannot write the system variables into a SUB loaded over them
#    (128K: 0x5B00-0x5C7A) before it runs (D-126, #274: the first SUB's swap
#    or decompression ran with the interrupts the last load had enabled);
#  - finally a jump, with interrupts disabled, to the main binary;
#  - bswitch is present only on 128K, memswap only if a SUB is swapped,
#    dzx0_standard only if a SUB is compressed; to_basic always;
#  - the target is the -t option the Makefile passes (Makefile-48/-128), not
#    the gdata's ZX_TARGET: a forced build (build48/build128) of a game that
#    declares the other target gets the loader of the forced target (D-31,
#    #246); without a valid -t, loadertool exits with its usage message;
#  - a SINGLE_USE_BLOB KEY=VALUE value is split on the first '=' only, as
#    datagen does (#187, #272): a SUB named a=b is the one in sub_a=b.bin.
#
# The generated file must also assemble (z88dk-z80asm, as the build does
# through zcc); that part is SKIPped if z88dk-z80asm is not on PATH.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use Test::More;
use BankTest qw( $ROOT make_loader_tree run_loadertool run_tool slurp );

# 128K main binary address: base_code_address of the active interrupts.zx128
# block (interrupts_128 is a YAML alias of it)
my $base_128;
{
    my ( $top, $sub ) = ( '', '' );
    for ( split( /\n/, slurp( "$ROOT/etc/rage1-config.yml" ) ) ) {
        next if /^\s*#/;
        ( $top, $sub ) = ( $1, '' ), next if /^(\S[^:]*):/;
        $sub = $1, next if /^  (\S[^:]*):/;
        $base_128 = hex( $1 ) if $top eq 'interrupts' and $sub eq 'zx128' and /^\s+base_code_address:\s*0x([0-9a-f]+)/i;
    }
    defined $base_128 or die "no interrupts.zx128 base_code_address in etc/rage1-config.yml";
}

sub num {
    my $v = lc( shift );
    return $v =~ /^0x([0-9a-f]+)$/ ? hex( $1 ) : $v =~ /^\$([0-9a-f]+)$/ ? hex( $1 ) : $v =~ /^\d+$/ ? $v + 0 : $v;
}

# interprets the loader's main flow; returns ( org, \@trace, \%labels )
sub trace {
    my $asm = shift;
    my ( $org, %r, %labels, @t );
    my ( $carry, $di, $check, $done ) = ( 0, 0, 0, 0 );
    my ( $ld_bytes, @border );
    for my $line ( split( /\n/, $asm ) ) {
        $line =~ s/;.*//;
        $line =~ s/^\s+|\s+$//g;
        next if $line eq '';
        $line = lc( $line );
        $line =~ s/\s*,\s*/,/g;
        $line =~ s/\s+/ /g;
        if ( $line =~ /^(\w+):$/ ) {
            $labels{ $1 } = 1;
            next;
        }
        next if $done;
        if ( $check ) {
            push @t, [ 'no jp nc,to_basic after LD_BYTES' ] if $line ne 'jp nc,to_basic';
            $check = 0;
            next if $line eq 'jp nc,to_basic';
        }
        if    ( $line =~ /^org (\S+)$/ )                 { $org = num( $1 ) }
        elsif ( $line =~ /^defc ld_bytes ?= ?(\S+)$/ )   { $ld_bytes = num( $1 ) }
        elsif ( $line eq 'ld a,(0x5c48)' )               { push @t, [ 'border' ]; @border = ( 'and 0x38', 'rrca', 'rrca', 'rrca', 'out (0xfe),a' ) }
        elsif ( @border and $line eq $border[0] )        { shift @border }
        elsif ( $line =~ /^ld (a|bc|de|hl|ix),(\S+)$/ )  { $r{ $1 } = num( $2 ) }
        elsif ( $line =~ /^ld \((\w+)\),sp$/ )           { push @t, [ 'save sp', $1 ] }
        elsif ( $line =~ /^ld sp,([^(]\S*)$/ )           { push @t, [ 'sp', num( $1 ) ] }
        elsif ( $line eq 'xor a' )                       { $r{'a'} = 0; $carry = 0 }
        elsif ( $line eq 'scf' )                         { $carry = 1 }
        elsif ( $line eq 'di' )                          { $di = 1 }
        elsif ( $line eq 'ei' )                          { $di = 0; push @t, [ 'ei' ] }
        elsif ( $line eq 'call bswitch' )                { push @t, [ 'bank', $r{'a'} ] }
        elsif ( $line eq 'call ld_bytes' ) {
            push @t, [ 'load', $r{'de'}, $r{'ix'}, $r{'a'}, $carry ];
            $check = 1;
            $di = 0 if defined $ld_bytes;	# the ROM's LD_BYTES returns with interrupts enabled
        }
        elsif ( $line eq 'call memswap' )                { push @t, [ 'swap', $r{'hl'}, $r{'de'}, $r{'bc'}, $di ] }
        elsif ( $line eq 'call dzx0_standard' )          { push @t, [ 'dzx0', $r{'hl'}, $r{'de'}, $di ] }
        elsif ( $line =~ /^call (\S+)$/ )                { push @t, [ 'run', num( $1 ), $di ] }
        elsif ( $line =~ /^jp (\S+)$/ )                  { push @t, [ 'jp', num( $1 ), $di ]; $done = 1 }
        else                                             { push @t, [ 'unexpected', $line ] }
        # a called routine leaves no register value behind
        %r = () if $line =~ /^call /;
    }
    push @t, [ 'border restore incomplete' ] if @border;
    return ( $org, \@t, \%labels );
}

# the expected trace for a case
sub expected {
    my %o = @_;
    my @t;
    my $main = $o{'target'} == 128 ? $base_128 : 0x5F00;
    push @t, [ 'save sp', 'to_basic_sp' ], [ 'sp', $main ];
    if ( $o{'target'} == 128 ) {
        for my $f ( sort map { "bank_$_.bin" } keys %{ $o{'banks'} } ) {	# $(wildcard) order
            my ( $n ) = $f =~ /(\d+)/;
            push @t, [ 'bank', $n ], [ 'load', $o{'banks'}{ $n }, 0xC000, 0xFF, 1 ];
        }
        push @t, [ 'bank', 0 ];
    }
    push @t, [ 'load', $o{'main'}, $main, 0xFF, 1 ];
    my @subs = @{ $o{'subs'} || [] };
    push @t, [ 'load', ( $_->{'compress'} ? $_->{'zsize'} : $_->{'size'} ), num( $_->{'load'} ), 0xFF, 1 ] for @subs;
    push @t, [ 'border' ];
    for my $s ( @subs ) {
        my $load = num( $s->{'load'} );
        my $org = num( $s->{'org'} // $s->{'load'} );
        my $run = num( $s->{'run'} // $s->{'org'} // $s->{'load'} );
        if ( $s->{'compress'} ) {
            push @t, [ 'dzx0', $load, $org, 1 ], [ 'run', $run, 1 ];
        } elsif ( $load != $org ) {
            push @t, [ 'swap', $load, $org, $s->{'size'}, 1 ], [ 'run', $run, 1 ], [ 'swap', $load, $org, $s->{'size'}, 1 ];
        } else {
            push @t, [ 'run', $run, 1 ];
        }
    }
    push @t, [ 'jp', $main, 1 ];
    return \@t;
}

my $z80asm = grep { -x "$_/z88dk-z80asm" } split( /:/, $ENV{'PATH'} );

sub loader_ok {
    my ( $name, %o ) = @_;
    my $dir = make_loader_tree( %o );
    my $res = run_loadertool( $dir, $o{'target'} );
    is( $res->{'status'}, 0, "$name: exit 0" );
    is( $res->{'err'}, '', "$name: no warnings or errors" );
    ok( defined $res->{'asm'}, "$name: asmloader.asm written" ) or return;
    my ( $org, $trace, $labels ) = trace( $res->{'asm'} );
    is( $org, $o{'target'} == 128 ? 0x8000 : 0x5E00, "$name: org" );
    is_deeply( $trace, expected( %o ), "$name: load order, sizes, addresses and SUB code paths" );
    is_deeply( [ grep { $_->[0] =~ /^(?:swap|dzx0|run)$/ and not $_->[-1] } @$trace ], [],
        "$name: interrupts disabled at every swap, decompression and SUB call (D-126, #274)" );
    my @subs = @{ $o{'subs'} || [] };
    my %want = (
        bswitch		=> $o{'target'} == 128,
        memswap		=> scalar( grep { !$_->{'compress'} and num( $_->{'org'} // $_->{'load'} ) != num( $_->{'load'} ) } @subs ),
        dzx0_standard	=> scalar( grep { $_->{'compress'} } @subs ),
        to_basic	=> 1,
        ld_bytes	=> 1,
    );
    is_deeply( { map { $_ => !!$labels->{ $_ } } keys %want }, { map { $_ => !!$want{ $_ } } keys %want },
        "$name: helper routines present only when needed" );
    like( $res->{'asm'}, qr/^LD_BYTES:\s*\n\s*inc\s+d\s*\n\s*ex\s+af,af'\s*\n\s*dec\s+d\s*\n\s*ld\s+a,0x0f\s*\n\s*out\s+\(0xfe\),a\s*\n\s*jp\s+LD_BYTES_ROM\s*$/mi,
        "$name: LD_BYTES runs the ROM prologue and enters the ROM at 0x0562, past SA/LD-RET" );
    like( $res->{'asm'}, qr/^\s*defc\s+LD_BYTES_ROM\s*=\s*0x0562\b/mi, "$name: LD_BYTES_ROM is 0x0562" );
    unlike( $res->{'asm'}, qr/^[^;\n]*\b(?:1366|0x0556)\b/mi, "$name: nothing refers to the ROM's LD_BYTES entry 0x0556" );
    like( $res->{'asm'}, qr/^\s*org\s+\S+\s*\n(?:\s*(?:;[^\n]*)?\n)*\s*di\s*$/mi, "$name: the first instruction is di" );
    # the trace stops at the jump to main: an "ei" in a helper it calls
    # (bswitch, memswap, dzx0_standard, LD_BYTES) is found by label; to_basic,
    # the exit to BASIC on a load error, is the only routine with one (#300)
    my ( $label, @ei ) = ( '' );
    for ( split( /\n/, $res->{'asm'} ) ) {
        s/;.*//;
        $label = lc( $1 ) if /^\s*(\w+):/;
        push @ei, $label if /^\s*(?:\w+:)?\s*ei\s*$/i;
    }
    is_deeply( \@ei, [ 'to_basic' ], "$name: no ei but to_basic's, in the main flow and the helper routines" );
    like( $res->{'asm'}, qr/^to_basic:\s*\n\s*ld\s+sp,\(to_basic_sp\)\s*\n\s*ei\s*\n\s*ret\s*\n\s*to_basic_sp:\s*\n\s*defw\s+0\s*$/mi,
        "$name: to_basic restores the BASIC stack pointer" );
    SKIP: {
        skip( 'z88dk-z80asm not on PATH', 1 ) if not $z80asm;
        my $a = run_tool( cwd => "$dir/build/generated/asmloader", cmd => [ 'z88dk-z80asm', '-b', 'asmloader.asm' ] );
        is( $a->{'status'}, 0, "$name: assembles" ) or diag( $a->{'out'} . $a->{'err'} );
    }
}

loader_ok( '128K, banks and every SUB kind',
    target => 128, main => 18000,
    banks => { 1 => 16384, 3 => 9000, 4 => 12000, 6 => 3000, 7 => 500 },
    subs => [
        { name => 'zplain',  size => 300,  load => '0xD1ED' },
        { name => 'swapper', size => 1000, load => '24576', org => '$D200' },
        { name => 'mid_zx',  size => 2000, zsize => 700, load => '0x6500', org => '0xD200', run => '0xD210', compress => 1 },
        { name => 'aplain',  size => 200,  load => '0x5B00', run => '0x5B10' },
    ] );
loader_ok( '128K, no SUBs', target => 128, main => 1000, banks => { 1 => 100 } );
loader_ok( '128K, swapped SUB only', target => 128, main => 1000, banks => { 1 => 100, 4 => 200 },
    subs => [ { name => 'sw', size => 500, load => '0x6000', org => '0xD200' } ] );
loader_ok( '128K, compressed SUB only', target => 128, main => 1000, banks => { 4 => 200 },
    subs => [ { name => 'zx', size => 900, zsize => 400, load => '0x6000', org => '0xD200', compress => 1 } ] );
loader_ok( '48K', target => 48, main => 20000,
    subs => [ { name => 'sp1buf', size => 700, load => '0xD1ED' } ] );
loader_ok( "SUB NAME containing '='", target => 128, main => 1000, banks => { 1 => 100 },
    subs => [ { name => 'a=b', size => 500, load => '0x6000' } ] );
loader_ok( 'forced 128K, gdata 48K', target => 128, gdata_target => 48, main => 1000, banks => { 1 => 100, 3 => 200 },
    subs => [ { name => 'sp1buf', size => 700, load => '0xD1ED' } ] );
loader_ok( 'forced 48K, gdata 128K', target => 48, gdata_target => 128, main => 20000,
    subs => [ { name => 'sp1buf', size => 700, load => '0xD1ED' } ] );

for my $t ( undef, '64' ) {
    my $name = 'target ' . ( $t // 'missing' );
    my $res = run_loadertool( make_loader_tree( target => 48, main => 1000 ), $t );
    isnt( $res->{'status'}, 0, "$name: rejected" );
    like( $res->{'err'}, qr/^usage: .* -t <48\|128>/m, "$name: usage message" );
}

done_testing();
