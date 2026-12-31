#!/usr/bin/env perl
# T-loader-09: the disc by tracks of a ZX 128 game for the +3 (BIN_TARGET
# vtdsk), tools/loadertool.pl --vtdsk (doc/testing/TEST-PLAN.md §5.3, #532,
# doc/design/BIN-TARGETS.md).
#
#   - the boot sector: the disc specification, and bytes that add up to 3;
#   - the loads of the generated loader, done here on the disc as its driver
#     does them, each block from sector 1 of the next track, leave in memory
#     the screen, the banks, the SUBs and the program, whole after the last
#     copy; with blocks of 1, 511, 512, 4608, 4609, 9216 and 16384 bytes;
#   - the SUBs run with the same code as the tape's loader;
#   - the start of the program waits in the lowest place above the screen that
#     nothing else uses; no such place is an error;
#   - a SUB loaded or run over the loader or the 96 bytes of its stack is
#     an error, the whole sectors of the load counted; one that touches them is not;
#   - 39 tracks of game are accepted and 40 refused, with the tracks of each block;
#   - a program shorter than the loader is refused.
#
# The driver (engine/loader-zx128/vtdsk.diskapi.asm) needs a +3: its reads and
# its errors were tried in JNEXT.  SKIP if z88dk-z80asm is absent.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use Test::More;
use BankTest qw( $ROOT make_loader_tree run_tool run_loadertool slurp write_file bytes );

plan skip_all => 'z88dk-z80asm not found' if not grep { -x "$_/z88dk-z80asm" } split( /:/, $ENV{'PATH'} );

my $TRACK = 9 * 512;
my $MAIN = 0x8184;
my $screen = bytes( 7, 6912 );

sub vtdsk {
    my %o = ( target => 128, main => 20000, @_ );
    my $dir = make_loader_tree( %o );
    write_file( "$dir/build/generated/screen.scr", $screen ) if $o{'screen'};
    my $res = run_tool( cwd => $dir, cmd => [ $^X, "$ROOT/tools/loadertool.pl", '--vtdsk', 'game.dsk',
        '-i', 'build/generated', '-o', 'build/generated/asmloader', '-t', 128, ( $o{'screen'} ? '-s' : () ) ] );
    $res->{'dsk'} = slurp( "$dir/game.dsk" ) if -f "$dir/game.dsk";
    my $gen = "$dir/build/generated/asmloader";
    $res->{'asm'} = slurp( "$gen/vtloader.asm" ) if -f "$gen/vtloader.asm";
    $res->{'loader'} = slurp( "$gen/vtloader.bin" ) if -f "$gen/vtloader.bin";
    return $res;
}

# the contents of the disc, without the headers of the .dsk file
sub contents { my $dsk = shift; return join( '', map { substr( $dsk, 256 + $_ * ( 256 + $TRACK ) + 256, $TRACK ) } 0 .. 39 ); }

# does the loads of the loader's source and its last copy: the memory, by bank,
# where it left the start of the program, and the tracks used
sub load {
    my $res = shift;
    my $disc = contents( $res->{'dsk'} );
    my %def;
    my $value = sub {
        my $e = shift;
        $e =~ s/\b([A-Z]\w+)\b/$def{ $1 }/g;
        $e =~ s/0x([0-9a-f]+)/hex( $1 )/gei;
        return eval $e;
    };
    my ( $bank, $de, $ix, $track, $a, %mem ) = ( 0, undef, undef, 1, undef );
    my $ram = sub { my ( $b, $address ) = @_; my $n = { 1 => 5, 2 => 2, 3 => $b }->{ $address >> 14 }; $mem{ $n } //= "\0" x 0x4000; return \$mem{ $n }; };
    my $poke = sub { my ( $b, $address, $data ) = @_;
        substr( ${ $ram->( $b, $address + $_ ) }, ( $address + $_ ) & 0x3FFF, 1 ) = substr( $data, $_, 1 ) for 0 .. length( $data ) - 1; };
    foreach my $line ( split( /\n/, $res->{'asm'} ) ) {
        $line =~ s/;.*//;
        $def{ $1 } = $value->( $2 ) if $line =~ /^\s*defc\s+(MAIN_\w+)\s*=\s*(.*?)\s*$/;
        $a = $value->( $1 ) if $line =~ /^\s*ld a,(\d+)\s*$/;
        $a = 0 if $line =~ /^\s*xor a\s*$/;
        $bank = $a if $line =~ /^\s*call bswitch/;
        $de = $value->( $1 ) if $line =~ /^\s*ld de,(.*?)\s*$/ and $1 ne 'hl';
        $ix = $value->( $1 ) if $line =~ /^\s*ld ix,(.*?)\s*$/;
        if ( $line =~ /^\s*call LD_BYTES/ ) {
            $poke->( $bank, $ix, substr( $disc, $track * $TRACK, $de ) );
            $track += int( ( $de + $TRACK - 1 ) / $TRACK );
        }
        last if $line =~ /^\s*jp start_game/;
    }
    my $peek = sub { my ( $address, $size ) = @_; return join( '', map { substr( ${ $ram->( 0, $_ ) }, $_ & 0x3FFF, 1 ) } $address .. $address + $size - 1 ); };
    $poke->( 0, $def{'MAIN_ADDR'}, $peek->( $def{'MAIN_HEAD_BUFFER'}, $def{'MAIN_HEAD_SIZE'} ) );
    return { mem => \%mem, peek => $peek, buffer => $def{'MAIN_HEAD_BUFFER'}, head => $def{'MAIN_HEAD_SIZE'}, tracks => $track };
}

sub accepted {
    my ( $name, %o ) = @_;
    my $res = vtdsk( %o );
    is( $res->{'status'}, 0, "$name: exit 0" ) or diag( $res->{'err'} );
    my $l = load( $res );
    ok( $l->{'peek'}->( $MAIN, $o{'main'} // 20000 ) eq bytes( 2, $o{'main'} // 20000 ), "$name: the program is whole" );
    foreach my $sub ( @{ $o{'subs'} // [] } ) {
        my $data = $sub->{'compress'} ? bytes( 301, $sub->{'zsize'} ) : bytes( 300, $sub->{'size'} );
        ok( $l->{'peek'}->( number( $sub->{'load'} ), length( $data ) ) eq $data, "$name: SUB '$sub->{name}' is whole" );
    }
    foreach my $n ( sort keys %{ $o{'banks'} // {} } ) {
        my $data = bytes( 400 + $n, $o{'banks'}{ $n } );
        ok( substr( $l->{'mem'}{ $n }, 0, length( $data ) ) eq $data, "$name: bank $n, " . length( $data ) . ' bytes, is whole' );
    }
    return ( $res, $l );
}
sub number { my $n = shift; return $n =~ /^0x/ ? hex( $n ) : $n; }

sub rejected {
    my ( $name, $message, %o ) = @_;
    my $res = vtdsk( %o );
    isnt( $res->{'status'}, 0, "$name: rejected" );
    like( $res->{'err'} . $res->{'out'}, $message, "$name: message" );
    ok( !defined( $res->{'dsk'} ), "$name: no disc" );
}

my $STACK = 0x8000 - 96;
my ( $loader_size, $head );

# the program alone
{
    my ( $res, $l ) = accepted( 'program alone' );
    ( $loader_size, $head ) = ( length( $res->{'loader'} ), $l->{'head'} );
    is( length( $res->{'dsk'} ), 256 + 40 * ( 256 + $TRACK ), 'a disc of 40 tracks' );
    my $boot = substr( contents( $res->{'dsk'} ), 0, 512 );
    is_deeply( [ unpack( 'C15', $boot ) ], [ 0, 0, 40, 9, 2, 1, 3, 2, 0x2A, 0x52, 0, 0, 0, 0, 0 ], 'boot sector: the specification of the disc' );
    is( unpack( '%32C*', $boot ) % 256, 3, 'boot sector: its bytes add up to 3' );
    ok( substr( contents( $res->{'dsk'} ), 512, $loader_size ) eq $res->{'loader'}, 'the loader is after the boot sector' );
    is( $l->{'buffer'}, 0x5B00, 'the start of the program waits right above the screen' );
    ok( $head <= $loader_size && $MAIN + $head >= 0x8000 + $loader_size, 'it covers all that the loader is over' );
    unlike( $res->{'asm'}, qr/6912/, 'no loading screen, no load of it' );
}

# everything, with the sizes at the edges of a sector and a track
{
    my %game = ( main => 16384 + $head, screen => 1,
        banks => { 1 => 16384, 3 => 9216, 4 => 4609, 6 => 4608, 7 => 512 }, subs => [
        { name => 'plain', size => 1, load => '0x7000' },
        { name => 'swap', size => 511, load => '0x6000', org => '0xD200' },
        { name => 'zx0', size => 6000, zsize => 513, load => '0x6200', org => '0xE000', compress => 1 } ] );
    my ( $res, $l ) = accepted( 'everything', %game );
    ok( $l->{'peek'}->( 0x4000, 6912 ) eq $screen, 'everything: the screen' );
    is( $l->{'tracks'}, 1 + 2 + 4 + 2 + 2 + 1 + 1 + 1 + 4 + 3, 'everything: each block starts in a new track' );
    like( $res->{'out'}, qr/: 21 tracks of 40 used/, 'everything: the tool says how many' );
    my $tape = run_loadertool( make_loader_tree( target => 128, %game ), 128 );
    foreach my $part ( [ 'run SUB', 'Start execution' ], [ 'memswap:', 'ret' ], [ 'dzx0_standard:', 'dzx0s_elias_backtrack:' ] ) {
        my ( $from, $to ) = @$part;
        my ( $a, $b ) = map { s/;(?!; (?:run SUB|Start)).*//gr } map { /(\Q$from\E.*?\n\s*(?:;; )?\Q$to\E)/si ? $1 : '' } $res->{'asm'}, $tape->{'asm'};
        ok( length( $a ) && $a eq $b, "the code from '$from' to '$to' is the tape loader's" ) or diag( "disc:\n$a\ntape:\n$b" );
    }
}

# where the start of the program waits
{
    my ( $res, $l ) = accepted( 'a SUB at 0x5B00', subs => [ { name => 'a', size => 100, load => '0x5B00' } ] );
    is( $l->{'buffer'}, 0x5B00 + 100, 'a SUB at 0x5B00: it waits after it' );
    ( $res, $l ) = accepted( 'a hole too small', subs => [ { name => 'a', size => 100, load => 0x5B00 + $head - 1 } ] );
    is( $l->{'buffer'}, 0x5B00 + $head + 99, 'a hole too small: it waits in the next one' );
    ( $res, $l ) = accepted( 'a hole just as big', subs => [ { name => 'a', size => 100, load => 0x5B00 + $head } ] );
    is( $l->{'buffer'}, 0x5B00, 'a hole just as big: it waits there' );
    ( $res, $l ) = accepted( 'where a SUB runs', subs => [ { name => 'a', size => 100, load => '0xF000', org => '0x5B00' } ] );
    is( $l->{'buffer'}, 0x5B00 + 100, 'where a SUB runs is not free either' );
    my $low = { name => 'low', size => $STACK - 0x5B00 & ~511, load => '0x5B00' };
    ( $res, $l ) = accepted( 'nothing free below the loader', subs => [ $low ] );
    is( $l->{'buffer'}, $MAIN + 20000, 'nothing free below the loader: it waits after the program' );
    rejected( 'nothing free at all', qr/the first $head bytes of the program have no place to wait/, main => 0x10000 - $MAIN - $head + 1, subs => [ $low ] );
    accepted( 'the last hole', main => 0x10000 - $MAIN - $head, subs => [ $low ] );
}

# a start that is not whole sectors: the rest of its last one cannot be over the stack
{
    my @subs = ( { name => 'zx0', size => 100, zsize => 50, load => '0xE000', org => '0xE100', compress => 1 },
        { name => 'swap', size => 100, load => '0xE200', org => '0xE300' } );
    my %game = ( screen => 1, banks => { map { $_ => 100 } 1, 3, 4, 6, 7 } );
    my ( $res, $l ) = accepted( 'a bigger loader', %game, subs => \@subs );
    my $big = $l->{'head'};
    is( $big % 512, 256, 'a bigger loader: its start of the program is not whole sectors' );
    my $low = { name => 'low', size => $STACK - $big - 256 - 0x5B00, load => '0x5B00' };
    ( $res, $l ) = accepted( 'room for its whole sectors', %game, subs => [ @subs, $low ] );
    is( $l->{'buffer'}, $STACK - $big - 256, 'room for its whole sectors: it waits below the stack' );
    ( $res, $l ) = accepted( 'no room for them', %game, subs => [ @subs, { %$low, size => $low->{'size'} + 1 } ] );
    is( $l->{'buffer'}, $MAIN + 20000, 'no room for them: it waits after the program' );
}

# the loader and its stack
{
    my $over = qr/SUB 'a' loaded at .* overlaps the loader of the disc/;
    accepted( 'a SUB up to the stack', subs => [ { name => 'a', size => 1024, load => $STACK - 1024 } ] );
    rejected( 'a SUB in the stack', $over, subs => [ { name => 'a', size => 1024, load => $STACK - 1023 } ] );
    accepted( 'the sectors of a SUB up to the stack', subs => [ { name => 'a', size => 1000, load => $STACK - 1024 } ] );
    rejected( 'the sectors of a SUB in the stack', $over, subs => [ { name => 'a', size => 1000, load => $STACK - 1023 } ] );
    rejected( 'a SUB that runs in the stack', qr/SUB 'a' run at .* overlaps the loader of the disc/,
        subs => [ { name => 'a', size => 100, load => '0x6000', org => $STACK - 99 } ] );
    accepted( 'a SUB that runs up to the stack', subs => [ { name => 'a', size => 100, load => '0x6000', org => $STACK - 100 } ] );
}

# how much fits: track 0, the start of the program and 38 tracks more
{
    my %game = ( main => 0x10000 - $MAIN, banks => { map { $_ => 16384 } 1, 3, 4, 6, 7 } );	# 5 * 4 + 1 + 7 = 28 tracks
    my ( $res, $l ) = accepted( 'a full disc', %game, subs => [ map { { name => "s$_", size => 1, load => 0x7000 + $_ } } 1 .. 11 ] );
    is( $l->{'tracks'}, 40, 'a full disc: 40 tracks' );
    rejected( 'a disc too full', qr/bank_1\.bin.*needs 41 tracks, and the disc has 40/s, %game, subs => [ map { { name => "s$_", size => 1, load => 0x7000 + $_ } } 1 .. 12 ] );
}

accepted( 'a program one byte longer than its start', main => $head + 1 );
rejected( 'a program as short as its start', qr/the loader, $loader_size bytes at 0x8000, does not fit over the first $head bytes of the program/, main => $head );

done_testing();
