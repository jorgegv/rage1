#!/usr/bin/env perl
# T-cpcsync-01: tests/lib/cpcsync.pl gives the engine's clock the same value,
# zero, wherever in the CPC interrupt routine the snapshot was taken (#526;
# doc/testing/TEST-PLAN.md §7a, SYNC).
#
# The snapshots are written here, 64K ones with the interrupt routine
# (engine/src/cpc/rage1_cpc_isr_body.inc) and its 50 Hz body
# (rage1_50hz_tick() and do_timer_tick(), engine/src/interrupts.c) as a
# cpc6128 build has them, with periodic tasks that only return.  A small Z80
# interpreter runs an interrupt; before each of its instructions a snapshot
# is taken and given to cpcsync.pl, and the interpreter runs the result until
# the interrupted program goes on.  It must go on with all its registers, the
# interrupts on, and the clock, the divide-by-six counter and isr_busy at
# zero.

use strict;
use warnings;
use FindBin;
use File::Temp qw( tempdir );
use Test::More;

my $CPCSYNC = "$FindBin::Bin/../lib/cpcsync.pl";
my $tmp     = tempdir( CLEANUP => 1 );

my ( $MAIN, $STACK ) = ( 0xA131, 0x00F0 );
my ( $TIME, $TASKS, $DIV, $BUSY ) = ( 0x8110, 0x8118, 0x8121, 0x8122 );
my %CODE = (
    0x0038 => 'c32381',
    0x003E => '5aa5',                                                           # the stack guard
    0x8123 => 'f53a21813cfe063006322181f1fbc9'                                  # the count to six
            . 'af3221813a2281b7202a3e01322281'                                  # the 50 Hz tick
            . 'c5d5e5dde5fde5d908f5c5d5e5d9fbcd5a9cf3d9e1d1c1f108d9fde1dde1e1d1c1af322281'
            . 'f1fbc9',                                                         # the exit
    0x9C06 => 'ed4b14812a16810c200404200123ed4314812216812113817e3c77fe32c0'    # do_timer_tick()
            . '36002112817e3c77fe3cc036002111817e3c77fe3cc0360021108134c9',
    0x9C41 => 'c9',                                                             # the periodic tasks
    0x9C5A => '2a3e00115aa5bfed522803cd4f9ccd069c3a1881b7c2419cc9',             # rage1_50hz_tick()
);
# as in that build's main.map, with the labels inside the functions
my %SYM = ( _current_time => $TIME, _periodic_tasks_enabled => $TASKS, _cpc_isr_div_counter => $DIV, _isr_busy => $BUSY,
    _rage1_cpc_isr => 0x8123, _rage1_cpc_isr_tick => 0x8132, _rage1_cpc_isr_exit => 0x8166,
    _do_timer_tick => 0x9C06, l_do_timer_tick_00133 => 0x9C14, _do_periodic_isr_tasks => 0x9C41,
    _interrupt_enable_periodic_isr_tasks => 0x9C4A, _cpc_stack_overflow => 0x9C4F,
    _rage1_50hz_tick => 0x9C5A, l_rage1_50hz_tick_00102 => 0x9C68, _init_interrupts => 0x9C73 );
# the registers: at their offsets in a snapshot
my %REG = ( af => 0x11, bc => 0x13, de => 0x15, hl => 0x17, ix => 0x1D, iy => 0x1F, sp => 0x21, pc => 0x23,
    af2 => 0x26, bc2 => 0x28, de2 => 0x2A, hl2 => 0x2C );
my %AT_MAIN = ( af => 0x5A81, bc => 0x0102, de => 0x0304, hl => 0x0506, ix => 0x0708, iy => 0x090A,
    af2 => 0x0B0C, bc2 => 0x0D0E, de2 => 0x0F10, hl2 => 0x1112 );

sub spew { my ( $f, $c ) = @_; open( my $h, '>:raw', "$tmp/$f" ) or die "$f: $!"; print $h $c; close( $h ) or die "$f: $!"; }
sub slurp { my $f = shift; open( my $h, '<:raw', "$tmp/$f" ) or die "$f: $!"; local $/; return scalar( <$h> ); }

spew( 'main.map', join( '', map { sprintf( "%-32s= \$%04X ; addr, %s, , x, x, x:1\n", $_, $SYM{ $_ }, /^l_|^_rage1_cpc_isr_|^_cpc_stack/ ? 'local' : 'public' ) } sort( keys( %SYM ) ) ) );

# a machine: its registers and its 64K of RAM
sub rb { my ( $m, $a ) = @_; return ord( substr( $m->{ ram }, $a, 1 ) ); }
sub rw { my ( $m, $a ) = @_; return unpack( 'v', substr( $m->{ ram }, $a, 2 ) ); }
sub ww { my ( $m, $a, $v ) = @_; substr( $m->{ ram }, $a, 2 ) = pack( 'v', $v ); }
sub push_ { my ( $m, $v ) = @_; $m->{ sp } -= 2; ww( $m, $m->{ sp }, $v ); }
sub pop_ { my $m = shift; $m->{ sp } += 2; return rw( $m, $m->{ sp } - 2 ); }
sub accept_int { my $m = shift; push_( $m, $m->{ pc } ); @{ $m }{ qw( pc iff ) } = ( 0x38, 0 ); }

sub machine {
    my ( $div, @time ) = @_;
    my $m = { %AT_MAIN, pc => $MAIN, sp => $STACK, iff => 1, ram => "\0" x 0x10000 };
    substr( $m->{ ram }, $_, length( $CODE{ $_ } ) / 2 ) = pack( 'H*', $CODE{ $_ } ) for keys( %CODE );
    substr( $m->{ ram }, $TIME, 8 ) = pack( 'C4V', @time );
    substr( $m->{ ram }, $TASKS, 1 ) = "\1";
    substr( $m->{ ram }, $DIV, 1 ) = chr( $div );
    return $m;
}

# runs one instruction: those of the code above, of the flags only Z and C
sub step {
    my $m  = shift;
    my $ei = delete( $m->{ ei } );
    my $op = rb( $m, $m->{ pc }++ );
    my $n  = sub { return rb( $m, $m->{ pc }++ ); };
    my $nn = sub { $m->{ pc } += 2; return rw( $m, $m->{ pc } - 2 ); };
    my $a  = sub { $m->{ af } = $m->{ af } & 0xFF | $_[0] << 8 if @_; return $m->{ af } >> 8; };
    my $fl = sub { my ( $z, $c ) = @_; $m->{ af } = $m->{ af } & 0xFFBE | ( $z ? 0x40 : 0 ) | ( $c ? 1 : 0 ); };
    my ( $z, $c ) = ( $m->{ af } & 0x40, $m->{ af } & 1 );
    my $jr = sub { my $e = $n->(); $m->{ pc } += $e if $_[0]; };
    my %pair = ( 0xC => 'bc', 0xD => 'de', 0xE => 'hl', 0xF => 'af' );
    if ( ( $op & 0xCF ) == 0xC5 ) { push_( $m, $m->{ $pair{ $op >> 4 } } ) }
    elsif ( ( $op & 0xCF ) == 0xC1 ) { $m->{ $pair{ $op >> 4 } } = pop_( $m ) }
    elsif ( $op == 0xDD or $op == 0xFD ) {
        my $r = $op == 0xDD ? 'ix' : 'iy';
        my $o = $n->();
        if    ( $o == 0xE5 ) { push_( $m, $m->{ $r } ) }
        elsif ( $o == 0xE1 ) { $m->{ $r } = pop_( $m ) }
        else                 { die sprintf( "opcode %02X %02X\n", $op, $o ) }
    }
    elsif ( $op == 0xED ) {
        my $o = $n->();
        if    ( $o == 0x4B ) { $m->{ bc } = rw( $m, $nn->() ) }
        elsif ( $o == 0x43 ) { ww( $m, $nn->(), $m->{ bc } ) }
        elsif ( $o == 0x52 ) { $m->{ hl } = ( $m->{ hl } - $m->{ de } ) & 0xFFFF; $fl->( !$m->{ hl }, 0 ) }
        else                 { die sprintf( "opcode ED %02X\n", $o ) }
    }
    elsif ( $op == 0xD9 ) { @{ $m }{ qw( bc de hl bc2 de2 hl2 ) } = @{ $m }{ qw( bc2 de2 hl2 bc de hl ) } }
    elsif ( $op == 0x08 ) { @{ $m }{ qw( af af2 ) } = @{ $m }{ qw( af2 af ) } }
    elsif ( $op == 0xC3 ) { $m->{ pc } = $nn->() }
    elsif ( $op == 0xC2 ) { my $t = $nn->(); $m->{ pc } = $t if !$z }
    elsif ( $op == 0xCD ) { my $t = $nn->(); push_( $m, $m->{ pc } ); $m->{ pc } = $t }
    elsif ( $op == 0xC9 ) { $m->{ pc } = pop_( $m ) }
    elsif ( $op == 0xC0 ) { $m->{ pc } = pop_( $m ) if !$z }
    elsif ( $op == 0x28 ) { $jr->( $z ) }
    elsif ( $op == 0x20 ) { $jr->( !$z ) }
    elsif ( $op == 0x30 ) { $jr->( !$c ) }
    elsif ( $op == 0x3A ) { $a->( rb( $m, $nn->() ) ) }
    elsif ( $op == 0x32 ) { substr( $m->{ ram }, $nn->(), 1 ) = chr( $a->() ) }
    elsif ( $op == 0x2A ) { $m->{ hl } = rw( $m, $nn->() ) }
    elsif ( $op == 0x22 ) { ww( $m, $nn->(), $m->{ hl } ) }
    elsif ( $op == 0x21 ) { $m->{ hl } = $nn->() }
    elsif ( $op == 0x11 ) { $m->{ de } = $nn->() }
    elsif ( $op == 0x3E ) { $a->( $n->() ) }
    elsif ( $op == 0x36 ) { substr( $m->{ ram }, $m->{ hl }, 1 ) = chr( $n->() ) }
    elsif ( $op == 0x7E ) { $a->( rb( $m, $m->{ hl } ) ) }
    elsif ( $op == 0x77 ) { substr( $m->{ ram }, $m->{ hl }, 1 ) = chr( $a->() ) }
    elsif ( $op == 0x34 ) { my $v = ( rb( $m, $m->{ hl } ) + 1 ) & 0xFF; substr( $m->{ ram }, $m->{ hl }, 1 ) = chr( $v ); $fl->( !$v, $c ) }
    elsif ( $op == 0x3C ) { $a->( ( $a->() + 1 ) & 0xFF ); $fl->( !$a->(), $c ) }
    elsif ( $op == 0x0C ) { $m->{ bc } = $m->{ bc } & 0xFF00 | ( $m->{ bc } + 1 ) & 0xFF; $fl->( !( $m->{ bc } & 0xFF ), $c ) }
    elsif ( $op == 0x04 ) { $m->{ bc } = ( $m->{ bc } + 0x100 ) & 0xFFFF; $fl->( !( $m->{ bc } >> 8 ), $c ) }
    elsif ( $op == 0x23 ) { $m->{ hl } = ( $m->{ hl } + 1 ) & 0xFFFF }
    elsif ( $op == 0xFE ) { my $v = $n->(); $fl->( $a->() == $v, $a->() < $v ) }
    elsif ( $op == 0xAF ) { $a->( 0 ); $fl->( 1, 0 ) }
    elsif ( $op == 0xB7 ) { $fl->( !$a->(), 0 ) }
    elsif ( $op == 0xBF ) { $fl->( 1, 0 ) }
    elsif ( $op == 0xF3 ) { $m->{ iff } = 0 }
    elsif ( $op == 0xFB ) { $m->{ ei } = 1 }    # on after the next instruction
    else                  { die sprintf( "opcode %02X at %04X\n", $op, $m->{ pc } - 1 ) }
    $m->{ iff } = 1 if $ei;
}

# the snapshot of a machine, and back; like one of Caprice32, it does not
# tell that the last instruction was an EI
sub save {
    my $m = shift;
    my $h = "MV - SNA" . "\0" x 0xF8;
    substr( $h, 0x10, 1 ) = "\3";
    substr( $h, $REG{ $_ }, 2 ) = pack( 'v', $m->{ $_ } ) for keys( %REG );
    substr( $h, 0x1B, 2 ) = chr( $m->{ iff } ) x 2;
    substr( $h, 0x40, 2 ) = pack( 'CC', 0x8D, 0xC0 );
    substr( $h, 0x6B, 2 ) = pack( 'v', 64 );
    spew( 'in.sna', $h . $m->{ ram } );
}
sub load {
    my $d = slurp( 'out.sna' );
    return { ram => substr( $d, 0x100 ), iff => ord( substr( $d, 0x1B, 1 ) ), map { $_ => unpack( 'v', substr( $d, $REG{ $_ }, 2 ) ) } keys( %REG ) };
}

# cpcsync.pl on the snapshot of a machine: ( exit status, stderr )
sub cpcsync {
    save( shift );
    unlink( "$tmp/out.sna" );
    system( "'$^X' '$CPCSYNC' '$tmp/in.sna' '$tmp/main.map' '$tmp/out.sna' 2>'$tmp/err'" );
    return ( $?, slurp( 'err' ) );
}

sub state {
    my $m = shift;
    return join( ' ', ( map { sprintf( '%s=%04X', $_, $m->{ $_ } ) } sort( keys( %REG ) ) ), "iff=$m->{ iff }",
        'time=' . unpack( 'H16', substr( $m->{ ram }, $TIME, 8 ) ), 'div=' . rb( $m, $DIV ), 'busy=' . rb( $m, $BUSY ) );
}
my $WANT = state( machine( 0, 0, 0, 0, 0, 0 ) );

# what is wrong after cpcsync.pl on the snapshot of a machine, if anything
sub wrong {
    my $m = shift;
    my ( $rc, $err ) = cpcsync( $m );
    return sprintf( "%04X: exit status %d: %s", $m->{ pc }, $rc >> 8, $err ) if $rc != 0;
    my $r = load();
    my $n = 0;
    while ( $r->{ pc } != $MAIN ) {
        return sprintf( "%04X: %s", $m->{ pc }, $@ || "does not end\n" ) if $n++ > 200 or not eval { step( $r ); 1 };
    }
    my $got = state( $r );
    return $got eq $WANT ? () : sprintf( "%04X: %s, expected %s\n", $m->{ pc }, $got, $WANT );
}

sub copy { return { %{ $_[0] } }; }

for my $c (    # name, the counter at the interrupt, the clock
    [ 'count', 2, 0, 0, 3, 7, 157 ], [ 'tick', 5, 0, 0, 3, 7, 157 ], [ 'tick-hour', 5, 1, 59, 59, 49, 0x57E3F ]
) {
    my ( $name, @c ) = @{ $c };
    my $m = machine( @c );
    accept_int( $m );
    my ( $n, @bad ) = ( 0 );
    while ( $m->{ pc } != $MAIN ) {
        push( @bad, wrong( $m ) );
        $n++;
        step( $m );
    }
    ok( ( !@bad and $n >= 10 ), "T-cpcsync-01-$name: $n snapshots" ) or diag( @bad );
}

# an interrupt at each instruction of the 50 Hz body, and a snapshot before
# each of the interrupt's own; it only counts, or is a 50 Hz one, which is
# dropped
for my $c ( [ 'count-in-body', 0 ], [ 'tick-in-body', 5 ] ) {
    my ( $name, $div ) = @{ $c };
    my $m = machine( 5, 0, 0, 3, 7, 157 );
    accept_int( $m );
    my ( $n, @bad ) = ( 0 );
    while ( $m->{ pc } != $MAIN ) {
        if ( $m->{ iff } and rb( $m, $BUSY ) ) {
            my $i = copy( $m );
            my $sp = $i->{ sp };
            substr( $i->{ ram }, $DIV, 1 ) = chr( $div );
            accept_int( $i );
            while ( $i->{ sp } != $sp ) {
                push( @bad, wrong( $i ) );
                $n++;
                step( $i );
            }
        }
        step( $m );
    }
    ok( ( !@bad and $n >= 200 ), "T-cpcsync-01-$name: $n snapshots" ) or diag( @bad );
}

# what is refused
sub refused {
    my ( $name, $re, $m ) = @_;
    my ( $rc, $err ) = cpcsync( $m );
    ok( ( $rc != 0 and $err =~ $re and not -e "$tmp/out.sna" ), "T-cpcsync-01-$name" ) or diag( "exit status $rc: $err" );
}
refused( 'not-run', qr/the clock has not run/, machine( 2, 0, 0, 0, 0, 0 ) );
my $m = machine( 2, 0, 0, 3, 7, 157 );
substr( $m->{ ram }, 0x8166, 1 ) = "\xE1";
refused( 'other-isr', qr/not the interrupt routine expected/, $m );

done_testing();
