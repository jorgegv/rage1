#!/usr/bin/env perl
# T-aytrace-01: tools/aytrace.pl and tools/ay-music-check.sh (#359)
#
#   -zx          a synthetic trace with Spectrum port writes (0xFFFD select,
#                0xBFFD data, out (c),r and out (n),a forms) gives the writes,
#                cut into frames at the frame mark; writes before the first
#                mark are not printed; other ports are ignored
#   -cpc         a synthetic trace with CPC PPI writes as the Arkos2 player
#                makes them (select at 0xF6C0, port A changes while selecting,
#                0xF680 write, out (c),0) gives the same writes
#   -r7          R7 is masked to bits 0-5 unless -m says otherwise
#   -block       a block OUT (outi) stops the decoder with an error
#   -music       ay-music-check.sh on the two songs of games/default (500
#                frames): PERIODS OK, WRITES IDENTICAL
#   -music-diff  a different song on the CPC: WRITES DIFFERS, exit 1
#   -music-periods  the player with the Spectrum note periods on the CPC (as
#                before #359): PERIODS WRONG, exit 1
#
# The -music cases need z88dk-z80asm and z88dk-ticks; they are skipped
# without them.

use strict;
use warnings;
use FindBin;
use Cwd qw( realpath );
use File::Basename qw( dirname );
use File::Temp qw( tempdir );
use IPC::Open3;
use Test::More;

my $root   = "$FindBin::Bin/../..";
my $trace  = "$root/tools/aytrace.pl";
my $check  = "$root/tools/ay-music-check.sh";
my $music  = "$root/games/default/game_data/music";
my $tmp    = tempdir( CLEANUP => 1 );

# a trace line pair: registers, then the instruction
sub st {
    my ( $pc, %r ) = @_;
    return sprintf( "pc=%04X, [pc]=00,    bc=%04X,  de=%04X,  hl=%04X,  af=%04X, ix=0000, iy=0000\n"
        . "sp=0000, [sp]=0000, bc'=0000, de'=0000, hl'=0000, af'=0040\n"
        . "f: S=0 Z=1 H=0 P/V=0 N=0 C=0 (8085: K=0)\n",
        $pc, $r{bc} // 0, $r{de} // 0, $r{hl} // 0, $r{af} // 0 );
}
sub ins { return sprintf( "                    %-9s %-29s ;[0000] 00\n", @_ ); }

# run aytrace.pl with @args on $input: ( exit status, stdout, stderr )
sub run_trace {
    my ( $input, @args ) = @_;
    my $pid = open3( my $in, my $out, my $err = Symbol::gensym(), $^X, $trace, @args );
    print $in $input;
    close( $in );
    local $/;
    my $o = <$out> // '';
    my $e = <$err> // '';
    waitpid( $pid, 0 );
    return ( $? >> 8, $o, $e );
}
use Symbol ();

{
    my $name = 'T-aytrace-01-zx';
    my $t = '';
    # before the first frame: not printed
    $t .= st( 0x100, bc => 0xfffd, af => 0x0100 ) . ins( 'out', '(c),a' );
    $t .= st( 0x102, bc => 0xbffd, af => 0x5500 ) . ins( 'out', '(c),a' );
    # frame 0: R8 = 0x0F via out (c),r forms, R1 = 0 via out (c),0
    $t .= st( 0x200 );
    $t .= st( 0x202, bc => 0xfffd, hl => 0x0008 ) . ins( 'out', '(c),l' );
    $t .= st( 0x204, bc => 0xbffd, de => 0x0f00 ) . ins( 'out', '(c),d' );
    $t .= st( 0x206, bc => 0xfffd, af => 0x0100 ) . ins( 'out', '(c),a' );
    $t .= st( 0x208, bc => 0xbffd ) . ins( 'out', '(c),0' );
    # a border write: ignored
    $t .= st( 0x20a, af => 0x0700 ) . ins( 'out', '($fe),a' );
    # frame 1: out (n),a: port 0xFF FD = select R2, port 0xBF FD = data 0xBF
    $t .= st( 0x200 );
    $t .= st( 0x20c, af => 0xff00 ) . ins( 'out', '($fd),a' );
    $t .= st( 0x20e, af => 0xbf00 ) . ins( 'out', '($fd),a' );
    my ( $rc, $out, $err ) = run_trace( $t, '-h', 'zx', '-f', '200' );
    is( $rc, 0, "$name: exits 0" ) or diag( $err );
    is( $out, "F0 8=0F 1=00\nF1 15=BF\n", "$name: the writes, by frame" );
}

{
    my $name = 'T-aytrace-01-cpc';
    my $t = st( 0x200 );
    # the Arkos2 CPC sequence for R0 = 0x34, R1 = 0x12
    $t .= st( 0x202, bc => 0xf680, de => 0x00c0 ) . ins( 'out', '(c),e' );    # select
    $t .= st( 0x204, bc => 0xf401 ) . ins( 'out', '(c),0' );                    # port A = R0
    $t .= st( 0x206, bc => 0xf680 ) . ins( 'out', '(c),0' );                    # inactive
    $t .= st( 0x208, bc => 0xf401, hl => 0x1234 ) . ins( 'out', '(c),l' );    # port A = value
    $t .= st( 0x20a, bc => 0xf680 ) . ins( 'out', '(c),c' );                    # write
    $t .= st( 0x20c, bc => 0xf680, de => 0x00c0 ) . ins( 'out', '(c),e' );    # select
    $t .= st( 0x20e, bc => 0xf401 ) . ins( 'out', '(c),c' );                    # port A = R1
    $t .= st( 0x210, bc => 0xf680 ) . ins( 'out', '(c),0' );                    # inactive
    $t .= st( 0x212, bc => 0xf401, hl => 0x1234 ) . ins( 'out', '(c),h' );    # port A = value
    $t .= st( 0x214, bc => 0xf680 ) . ins( 'out', '(c),c' );                    # write
    $t .= st( 0x216, bc => 0xf6c0 ) . ins( 'out', '(c),c' );                    # select
    # a PPI control write and a gate array write: ignored
    $t .= st( 0x218, bc => 0xf782 ) . ins( 'out', '(c),c' );
    $t .= st( 0x21a, bc => 0x7f10 ) . ins( 'out', '(c),c' );
    my ( $rc, $out, $err ) = run_trace( $t, '-h', 'cpc', '-f', '200' );
    is( $rc, 0, "$name: exits 0" ) or diag( $err );
    is( $out, "F0 0=34 1=12\n", "$name: the writes" );
}

{
    my $name = 'T-aytrace-01-r7';
    my $t = st( 0x200 )
        . st( 0x202, bc => 0xfffd, af => 0x0700 ) . ins( 'out', '(c),a' )
        . st( 0x204, bc => 0xbffd, af => 0xff00 ) . ins( 'out', '(c),a' );
    my ( $rc, $out ) = run_trace( $t, '-h', 'zx', '-f', '200' );
    is( $out, "F0 7=3F\n", "$name: R7 bits 6-7 masked" );
    ( $rc, $out ) = run_trace( $t, '-h', 'zx', '-f', '200', '-m', 'ff' );
    is( $out, "F0 7=FF\n", "$name: -m ff keeps them" );
}

{
    my $name = 'T-aytrace-01-block';
    my ( $rc, $out, $err ) = run_trace( st( 0x200 ) . st( 0x202, bc => 0xfffd ) . ins( 'outi', '' ), '-h', 'zx', '-f', '200' );
    isnt( $rc, 0, "$name: fails" );
    like( $err, qr{block OUT 'outi' at pc 0202 cannot be decoded}, "$name: message names the instruction" );
}

SKIP: {
    my @missing = grep { system( "command -v $_ >/dev/null 2>&1" ) != 0 } qw( z88dk-z80asm z88dk-ticks );
    skip( "no @missing", 9 ) if @missing;

    for my $song ( qw( music1 music2 ) ) {
        my $out = `'$check' -n 500 '$music/$song.asm' 2>&1`;
        is( $? >> 8, 0, "T-aytrace-01-music: $song exits 0" ) or diag( $out );
        like( $out, qr{^PERIODS: OK$}m, "T-aytrace-01-music: $song PERIODS OK" );
        like( $out, qr{^WRITES: IDENTICAL: 500 frames, \d+ register writes$}m, "T-aytrace-01-music: $song WRITES IDENTICAL" );
    }

    my $out = `'$check' -n 100 '$music/music1.asm' '$music/music2.asm' 2>&1`;
    is( $? >> 8, 1, 'T-aytrace-01-music-diff: exits 1' );
    like( $out, qr{^WRITES: DIFFERS}m, 'T-aytrace-01-music-diff: WRITES DIFFERS' );

    # the player as before #359: z88dk's CPC player (#398, the one
    # ay-music-check.sh plays) with the period table of its ZX player
    my $asm = `command -v z88dk-z80asm`;
    chomp( $asm );
    my $z88dk = ( $ENV{ZCCCFG} || dirname( realpath( $asm ) ) . '/../lib/config/' ) . '/../..';
    my %player;
    foreach my $hw ( [ zx => 'zx/sound/ay/asm_arkos_zx_smc.asm' ], [ cpc => 'cpc/psg/asm_arkos_cpc_smc.asm' ] ) {
        open( my $fh, '<', "$z88dk/libsrc/target/$hw->[1]" ) or die $!;
        $player{ $hw->[0] } = do { local $/; <$fh> };
        close( $fh );
    }
    my ( $zx_table ) = $player{zx} =~ /^(PLY_AKG_PERIODTABLE:\n.*)\z/ms or die "no period table in the ZX player\n";
    $player{cpc} =~ s/^PLY_AKG_PERIODTABLE:\n.*\z/$zx_table/ms or die "no period table in the CPC player\n";
    open( my $fh, '>', "$tmp/player.asm" ) or die $!;
    print $fh $player{cpc};
    close( $fh );
    $out = `AY_MUSIC_CHECK_CPC_PLAYER='$tmp/player.asm' '$check' -n 50 '$music/music1.asm' 2>&1`;
    is( $? >> 8, 1, 'T-aytrace-01-music-periods: exits 1' );
    like( $out, qr{^PERIODS: WRONG note period table for the PSG clock: CPC \(1000000 Hz\); first notes: Spectrum 6778 6398 6039, CPC 6778 6398 6039$}m,
        'T-aytrace-01-music-periods: PERIODS WRONG for the CPC' );
}

done_testing();
