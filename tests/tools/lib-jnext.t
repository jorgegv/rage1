#!/usr/bin/env perl
#
# T-lib-01 (runner part): tests/lib/jnext.sh with a fake jnext
# (fixtures/jnext/bin/jnext): exit status pass-through, command line,
# per-run JNEXT_CONFIG_DIR and card hard link, binary and card discovery,
# SHA-256 pin, version warning, wall-clock timeout, setup errors (exit 2).

use strict;
use warnings;
use Test::More;
use File::Temp qw( tempdir );
use File::Path qw( make_path );
use FindBin;

my $runner = "$FindBin::Bin/../lib/jnext.sh";
my $fakebin = "$FindBin::Bin/fixtures/jnext/bin";
my $tmp = tempdir( CLEANUP => 1 );

sub write_file {
    my ( $path, $text ) = @_;
    open my $fh, '>', $path or die "$path: $!";
    print $fh $text;
    close $fh;
}

sub read_file {
    my $path = shift;
    open my $fh, '<', $path or return '';
    local $/;
    my $text = <$fh>;
    close $fh;
    return $text;
}

write_file( "$tmp/game.tap", "tap" );
write_file( "$tmp/main.map", "map" );
write_file( "$tmp/test.jds", "jds" );
write_file( "$tmp/card.img", "card" );

my %base_env = (
    JNEXT         => "$fakebin/jnext",
    JNEXT_SD_CARD => "$tmp/card.img",
    PATH          => $ENV{PATH},
    HOME          => $ENV{HOME},
);

my $run_no = 0;

# run( { env overrides }, [ extra runner args ] ) -> ( status, out dir, stdout )
sub run {
    my ( $env, $args ) = @_;
    my $out = "$tmp/run" . $run_no++;
    my @cmd = ( $runner, '--out', $out, '--machine', '48k', '--tap', "$tmp/game.tap",
        '--map', "$tmp/main.map", '--script', "$tmp/test.jds", '--frames', '500' );
    if ( $args && $args->{replace} ) {
        @cmd = ( $runner, @{ $args->{replace} } );
        $out = $args->{replace}[1];
    }
    push @cmd, @{ $args->{extra} } if $args && $args->{extra};
    local %ENV = ( %base_env, WAYLAND_DISPLAY => 'wayland-test', %$env );
    delete @ENV{ grep { !defined $ENV{$_} } keys %ENV };
    my $pid = open my $fh, '-|';
    die "fork: $!" unless defined $pid;
    if ( !$pid ) {
        open STDERR, '>&', \*STDOUT;
        exec @cmd or die "exec: $!";
    }
    local $/;
    my $stdout = <$fh> // '';
    close $fh;
    return ( $? >> 8, $out, $stdout );
}

# exit status pass-through and artifacts
for my $st ( 0, 1, 3, 7 ) {
    my ( $rc, $out ) = run( { FAKE_JNEXT_EXIT => $st, FAKE_JNEXT_LOG => "log $st\n",
            FAKE_JNEXT_STDERR => "CASE X-01 PASS\n" } );
    is( $rc, $st, "JNEXT exit $st is passed through" );
    like( read_file("$out/jnext.out"), qr/^JNEXT exit: $st \(/m, "jnext.out reports exit $st" );
    is( read_file("$out/run.log"), "log $st\n", "run.log written (exit $st)" );
    is( read_file("$out/magic.out"), "CASE X-01 PASS\n", "stderr lands in magic.out (exit $st)" );
}

# command line, working directory, environment, card hard link
{
    my ( $rc, $out ) = run( {}, { extra => [ '--', '--audio-log', 'audio.csv' ] } );
    is( $rc, 0, 'clean run' );
    my $rec = read_file("$out/fake-run.txt");
    my @args = $rec =~ /^arg=(.*)$/mg;
    my $argv = join ' ', @args;
    like( $argv, qr/^--headless --sdcard-readonly --sdcard \Q$out\E\/jnext\/sdcard\.img --machine 48k --load \Q$tmp\E\/game\.tap --map \Q$out\E\/test-main\.map --script \Q$tmp\E\/test\.jds --delayed-automatic-exit-frames 500 --log-file \Q$out\E\/run\.log --magic-port 0xCAFF --magic-port-mode line --audio-log audio\.csv$/,
        'command line shape' );
    like( $rec, qr/^cwd=\Q$out\E$/m, 'JNEXT runs in the run directory' );
    like( $rec, qr/^config=\Q$out\E\/jnext$/m, 'per-run JNEXT_CONFIG_DIR' );
    like( $rec, qr/^wayland=$/m, 'WAYLAND_DISPLAY is unset' );
    my ($inode) = $rec =~ /^card_inode=(\d+)$/m;
    is( $inode, ( stat "$tmp/card.img" )[1], 'JNEXT mounts a hard link of the card' );
    ok( !-e "$out/jnext/sdcard.img", 'card hard link removed after the run' );
    is( read_file("$out/test-main.map"), 'map', 'map copied as test-main.map' );
    like( read_file("$out/jnext.out"), qr/^JNEXT binary: .*\(jnext 1\.5\.1\)$/m, 'binary and version reported' );
}

# binary discovery on PATH
{
    my ( $rc, $out ) = run( { JNEXT => undef, PATH => "$fakebin:$ENV{PATH}" } );
    is( $rc, 0, 'jnext found on PATH' );
    like( read_file("$out/jnext.out"), qr/^JNEXT binary: \Q$fakebin\E\/jnext /m, 'PATH binary used' );
}

# default card discovery under ~/.jnext/sdcard/, jnext-sdcard.img first
{
    my $home = "$tmp/home";
    make_path("$home/.jnext/sdcard");
    write_file( "$home/.jnext/sdcard/cspect-next-1gb-fixed.img", "cspect" );
    my ( $rc, $out ) = run( { JNEXT_SD_CARD => undef, HOME => $home } );
    is( $rc, 0, 'default card found' );
    like( read_file("$out/jnext.out"), qr/^JNEXT card: \Q$home\E\/\.jnext\/sdcard\/cspect-next-1gb-fixed\.img/m,
        'cspect-next-1gb-fixed.img used when it is the only one' );
    write_file( "$home/.jnext/sdcard/jnext-sdcard.img", "jnext" );
    ( $rc, $out ) = run( { JNEXT_SD_CARD => undef, HOME => $home } );
    like( read_file("$out/jnext.out"), qr/^JNEXT card: \Q$home\E\/\.jnext\/sdcard\/jnext-sdcard\.img/m,
        'jnext-sdcard.img preferred' );
}

# SHA-256 pin: sha256("card") as computed by the host
{
    my ($sum) = split ' ', `sha256sum "$tmp/card.img"`;
    my ( $rc, $out ) = run( { JNEXT_SD_SHA256 => uc $sum } );
    is( $rc, 0, 'matching SHA-256 pin (case-insensitive)' );
    like( read_file("$out/jnext.out"), qr/\(SHA-256 checked\)/, 'pin check reported' );
    my $stdout;
    ( $rc, $out, $stdout ) = run( { JNEXT_SD_SHA256 => '0' x 64 } );
    is( $rc, 2, 'mismatching SHA-256 pin: exit 2' );
    like( $stdout, qr/has SHA-256 \Q$sum\E, expected 0{64}/, 'mismatch names both sums' );
    ok( !-e "$out/fake-run.txt", 'JNEXT not started on a pin mismatch' );
}

# version warning
{
    my ( $rc, $out ) = run( { JNEXT_VERSION => '9.9.9' } );
    is( $rc, 0, 'version mismatch does not fail the run' );
    like( read_file("$out/jnext.out"), qr/^WARNING: jnext 1\.5\.1 is not the pinned version 9\.9\.9/m,
        'version mismatch warning' );
    ( $rc, $out ) = run( { JNEXT_VERSION => '1.5.1' } );
    unlike( read_file("$out/jnext.out"), qr/^WARNING/m, 'no warning on the pinned version' );
}

# wall-clock timeout
{
    my ( $rc, $out ) = run( { FAKE_JNEXT_SLEEP => 30, JNEXT_TIMEOUT => 1 } );
    is( $rc, 124, 'wall-clock timeout: exit 124' );
    like( read_file("$out/jnext.out"), qr/^JNEXT exit: 124 \(wall-clock timeout/m, 'timeout reported' );
    ok( !-e "$out/jnext/sdcard.img", 'card hard link removed after a timeout' );
}

# setup errors: exit 2, JNEXT not started
{
    my @common = ( '--machine', '48k', '--tap', "$tmp/game.tap", '--map', "$tmp/main.map",
        '--script', "$tmp/test.jds" );
    my %cases = (
        'missing binary'  => [ { JNEXT => "$tmp/nonexistent" }, undef ],
        'missing card'    => [ { JNEXT_SD_CARD => "$tmp/nonexistent.img" }, undef ],
        'no default card' => [ { JNEXT_SD_CARD => undef, HOME => "$tmp/emptyhome" }, undef ],
        'bad machine'     => [ {}, { replace => [ '--out', "$tmp/bad1", @common[ 2 .. 7 ], '--machine', 'next', '--frames', '5' ] } ],
        'bad frames'      => [ {}, { replace => [ '--out', "$tmp/bad2", @common, '--frames', '0' ] } ],
        'missing frames'  => [ {}, { replace => [ '--out', "$tmp/bad3", @common ] } ],
        'missing tap'     => [ {}, { replace => [ '--out', "$tmp/bad4", @common[ 0, 1 ], '--tap', "$tmp/none.tap", @common[ 4 .. 7 ], '--frames', '5' ] } ],
    );
    for my $name ( sort keys %cases ) {
        my ( $rc, $out ) = run( @{ $cases{$name} } );
        is( $rc, 2, "$name: exit 2" );
        ok( !-e "$out/fake-run.txt", "$name: JNEXT not started" );
    }
}

done_testing();
