#!/usr/bin/env perl
# T-loader-08: the .nex of a game for the ZX Spectrum Next (BIN_TARGET nex),
# tools/loadertool.pl --nex (doc/testing/TEST-PLAN.md §5.3, #532,
# doc/design/BIN-TARGETS.md).
#
#   - the header: V1.2, the number of banks and which ones, the loading
#     screen and the border, SP at the start of the program and PC at the
#     loader; and a file of just that size;
#   - the banks in the file, 5, 2, 0 and on a 128K also 1, 3, 4, 6, 7, are the
#     memory as the tape loader leaves it before it runs the SUBs: the program,
#     the SUBs at their LOAD_ADDRESS (packed if COMPRESS=1), the banks, and the
#     screen, or without one an empty one with the colours of BASIC;
#   - the loader runs the SUBs with the same code as the tape's one;
#   - what does not fit stops it, with a message that says what: a bank over 16K
#     or one that has the program, the program or a SUB past 0xFFFF, a SUB in
#     the ROM, a loader that reaches the program.
#
# SKIP if z88dk-z80asm is absent.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use Test::More;
use BankTest qw( $ROOT make_loader_tree run_tool run_loadertool slurp write_file bytes );

plan skip_all => 'z88dk-z80asm not found' if not grep { -x "$_/z88dk-z80asm" } split( /:/, $ENV{'PATH'} );

my $screen = bytes( 7, 6912 );

# the tool on a tree of make_loader_tree's: its result, with the file in 'nex'
sub nex {
    my %o = @_;
    my $dir = make_loader_tree( %o );
    write_file( "$dir/build/generated/screen.scr", $screen ) if $o{'screen'};
    my $res = run_tool( cwd => $dir, cmd => [ $^X, "$ROOT/tools/loadertool.pl", '--nex', 'game.nex',
        '-i', 'build/generated', '-o', 'build/generated/asmloader', '-t', $o{'target'}, ( $o{'screen'} ? '-s' : () ) ] );
    $res->{'dir'} = $dir;
    $res->{'nex'} = slurp( "$dir/game.nex" ) if -f "$dir/game.nex";
    return $res;
}

# the banks of a .nex, by number, read as the Next does
sub banks {
    my $nex = shift;
    my @present = unpack( 'x18 C112', $nex );
    my $pos = 512 + ( ord( substr( $nex, 10, 1 ) ) ? 6912 : 0 );
    my %bank;
    foreach my $n ( 5, 2, 0, 1, 3, 4, 6, 7, 8 .. 111 ) {
        next if not $present[ $n ];
        $bank{ $n } = substr( $nex, $pos, 0x4000 );
        $pos += 0x4000;
    }
    is( $pos, length( $nex ), '  the size of the file is the one of its header' );
    return \%bank;
}

sub at {
    my ( $bank, $address, $size ) = @_;
    return substr( $bank->{ 5 } . $bank->{ 2 } . $bank->{ 0 }, $address - 0x4000, $size );
}

sub header { return [ unpack( 'a4 a4 C C C C v v v', shift ) ]; }

# 48K, without a screen
{
    my $res = nex( target => 48, main => 30000, subs => [
        { name => 'one', size => 200, load => '0xF000' }, { name => 'two', size => 700, zsize => 300, load => '0xE000', org => '0x5B00', compress => 1 } ] );
    is( $res->{'status'}, 0, '48K: exit 0' ) or diag( $res->{'err'} );
    is_deeply( header( $res->{'nex'} ), [ 'Next', 'V1.2', 0, 3, 0, 7, 0x5F00, 0x5E00, 0 ], '48K: header' );
    my $bank = banks( $res->{'nex'} );
    is_deeply( [ sort keys %$bank ], [ 0, 2, 5 ], '48K: banks 0, 2 and 5' );
    ok( at( $bank, 0x4000, 6912 ) eq "\0" x 6144 . "\x38" x 768, '48K: an empty screen' );
    my $loader = slurp( "$res->{'dir'}/build/generated/asmloader/nexloader.bin" );
    ok( length( $loader ) && at( $bank, 0x5E00, length( $loader ) ) eq $loader, '48K: the loader at 0x5E00' );
    ok( at( $bank, 0x5F00, 30000 ) eq bytes( 2, 30000 ), '48K: the program at 0x5F00' );
    ok( at( $bank, 0xF000, 200 ) eq bytes( 300, 200 ), '48K: a SUB at its LOAD_ADDRESS' );
    ok( at( $bank, 0xE000, 301 ) eq bytes( 301, 300 ) . "\0", '48K: a packed SUB, packed' );
    like( slurp( "$res->{'dir'}/build/generated/asmloader/nexloader.asm" ), qr/%10010001/, '48K: the timing of a 48K' );
}

# 128K, with a screen, banks and SUBs of each kind
{
    my %game = ( target => 128, main => 20000, banks => { 1 => 16384, 3 => 700, 7 => 1 }, subs => [
        { name => 'plain', size => 4096, load => '0x6000' },
        { name => 'swap', size => 500, load => '0x7000', org => '0xD200' },
        { name => 'zx0', size => 600, zsize => 100, load => '0x7300', org => '0xD500', compress => 1 } ] );
    my $res = nex( %game, screen => 1 );
    is( $res->{'status'}, 0, '128K: exit 0' ) or diag( $res->{'err'} );
    is_deeply( header( $res->{'nex'} ), [ 'Next', 'V1.2', 0, 8, 0x82, 0, 0x8184, 0x8000, 0 ], '128K: header, with a screen without a palette' );
    ok( substr( $res->{'nex'}, 512, 6912 ) eq $screen, '128K: the screen, before the banks' );
    my $bank = banks( $res->{'nex'} );
    is_deeply( [ sort keys %$bank ], [ 0 .. 7 ], '128K: the 8 banks' );
    ok( at( $bank, 0x4000, 6912 ) eq $screen, '128K: the screen, in memory too' );
    ok( at( $bank, 0x8184, 20000 ) eq bytes( 2, 20000 ), '128K: the program at 0x8184' );
    ok( at( $bank, 0x6000, 0x1000 ) eq bytes( 300, 4096 ) && at( $bank, 0x7000, 500 ) eq bytes( 300, 500 )
        && at( $bank, 0x7300, 100 ) eq bytes( 301, 100 ), '128K: the SUBs at their LOAD_ADDRESS' );
    foreach my $n ( 1, 3, 7 ) {
        my $size = $game{'banks'}{ $n };
        ok( $bank->{ $n } eq pack( 'a16384', bytes( 400 + $n, $size ) ), "128K: bank $n, $size bytes" );
    }
    ok( $bank->{ $_ } eq "\0" x 0x4000, "128K: bank $_, empty" ) foreach 4, 6;

    # from the first SUB to the jump, and the functions after it, against the tape's
    my $asm = slurp( "$res->{'dir'}/build/generated/asmloader/nexloader.asm" );
    my $tape = run_loadertool( make_loader_tree( %game ), 128 );
    is( $tape->{'status'}, 0, 'the tape loader of the same game' ) or diag( $tape->{'err'} );
    my $tape_asm = $tape->{'asm'} // '';
    foreach my $part ( [ 'run SUB', 'Start execution' ], [ 'memswap:', 'ret' ], [ 'dzx0_standard:', 'dzx0s_elias_backtrack:' ] ) {
        my ( $from, $to ) = @$part;
        my ( $a, $b ) = map { s/;(?!; (?:run SUB|Start)).*//gr } map { /(\Q$from\E.*?\n\s*(?:;; )?\Q$to\E)/si ? $1 : '' } $asm, $tape_asm;
        ok( length( $a ) && $a eq $b, "the code from '$from' to '$to' is the tape loader's" ) or diag( "nex:\n$a\ntape:\n$b" );
    }
    like( $asm, qr/%10100010/, '128K: the timing of a 128K' );
}

sub rejected {
    my ( $name, $message, %game ) = @_;
    my $res = nex( main => 1000, %game );
    isnt( $res->{'status'}, 0, "$name: rejected" );
    like( $res->{'err'}, $message, "$name: message" );
    ok( !defined( $res->{'nex'} ), "$name: no file" );
}
rejected( 'a bank over 16K', qr/bank_3\.bin has 16385 bytes, 1 more/, target => 128, banks => { 3 => 16385 } );
rejected( 'a bank with the program', qr/bank_2\.bin/, target => 128, banks => { 2 => 10 } );
rejected( 'the program past 0xFFFF', qr/main_CODE\.bin, at 0x5F00, has 41217 bytes, 1 more/, target => 48, main => 0x10000 - 0x5F00 + 1 );
rejected( 'a SUB past 0xFFFF', qr/SUB 'high' at 0xFFF0-0x10000/, target => 48, subs => [ { name => 'high', size => 17, load => '0xFFF0' } ] );
rejected( 'a SUB in the ROM', qr/SUB 'low' at 0x3FFF-0x4007/, target => 48, subs => [ { name => 'low', size => 9, load => '0x3FFF' } ] );
rejected( 'a loader that reaches the program', qr/does not fit below the main binary/, target => 48,
    subs => [ map { { name => "s$_", size => 1, load => 0x7000 + $_ } } 1 .. 60 ] );
is( nex( target => 48, main => 0x10000 - 0x5F00 )->{'status'}, 0, 'the program up to 0xFFFF: accepted' );

done_testing();
