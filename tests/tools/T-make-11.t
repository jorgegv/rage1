#!/usr/bin/env perl
# T-make-11: the run goals load the file of the last build (#532,
# doc/design/BIN-TARGETS.md; doc/testing/TEST-PLAN.md §5.3)
#
# Makefile.common in a directory with what a build leaves (features.h,
# bin_targets, the files), and emulators that print their command line:
#   -run      make run, run-jnext and run-fuse: the first of the BIN_TARGETs
#             that the emulator loads, with its machine; make run
#             BIN_TARGETS=<target> loads that one
#   -none     an emulator that loads none of them, no build, or no file: a
#             message that says so, and no emulator

use strict;
use warnings;
use FindBin;
use Cwd qw( abs_path );
use File::Path qw( make_path );
use File::Temp qw( tempdir );
use Test::More;

my $root = abs_path( "$FindBin::Bin/../.." );
my $tmp  = abs_path( tempdir( 'make11-XXXXXX', TMPDIR => 1, CLEANUP => 1 ) );

sub write_file {
    my ( $f, $content ) = @_;
    open( my $fh, '>', $f ) or die "$f: $!\n";
    print $fh $content;
    close( $fh );
}

symlink( "$root/$_", "$tmp/$_" ) or die "symlink $_: $!\n" for qw( Makefile.common etc );
make_path( "$tmp/build/generated", "$tmp/bin" );
foreach my $emulator ( qw( jnext fuse cap32 ) ) {
    write_file( "$tmp/bin/$emulator", "#!/bin/sh\necho RUN $emulator \"\$\@\"\n" );
    chmod( 0755, "$tmp/bin/$emulator" );
}

my %FEATURE = ( zx48 => 'ZX_TARGET_48', zx128 => 'ZX_TARGET_128', cpc464 => 'PLATFORM_CPC464', cpc6128 => 'PLATFORM_CPC6128' );

# make <goal> after a build of <platform> with the BIN_TARGETs <targets> that
# left the files <files>: (exit status, output)
sub run_goal {
    my ( $goal, $platform, $targets, @files ) = @_;
    unlink( glob( "$tmp/game-*" ), glob( "$tmp/build/generated/*" ) );
    write_file( "$tmp/build/generated/features.h", "#define BUILD_FEATURE_$FEATURE{ $platform }\n" ) if $platform;
    write_file( "$tmp/build/generated/bin_targets", "$targets\n" ) if $targets;
    write_file( "$tmp/$_", "$_\n" ) for @files;
    local %ENV = %ENV;
    delete @ENV{ qw( MAKEFLAGS MFLAGS MAKELEVEL PLATFORM JNEXT_SD_CARD ) };
    $ENV{'LANG'} = 'C';
    $ENV{'PATH'} = "$tmp/bin:$ENV{'PATH'}";
    my $out = `cd '$tmp' && make -s -f Makefile.common JNEXT=jnext CAP32=cap32 CAP32DIR=/c $goal 2>&1`;
    return ( $?, $out );
}

my @ZX128 = qw( game-zx128.tap game-zx128.nex game-zx128-vtdsk.dsk game-zx128-p3dsk.dsk );
my $CAP32 = 'cap32 -c /c/cap32.cfg -O system.model';
foreach my $c (
    [ 'run', 'zx48', '', [ 'game-zx48.tap' ], 'jnext --machine 48k game-zx48.tap' ],
    [ 'run', 'zx128', '', [ 'game-zx128.tap' ], 'jnext --machine 128k game-zx128.tap' ],
    [ 'run-jnext', 'zx128', 'tap vtdsk nex', \@ZX128, 'jnext --machine 128k game-zx128.tap' ],
    [ 'run', 'zx128', 'nex tap', \@ZX128, 'jnext --machine next game-zx128.nex' ],
    [ 'run', 'zx128', 'vtdsk', \@ZX128, 'jnext --machine plus3 --board issue5 --disk-a game-zx128-vtdsk.dsk' ],
    [ 'run', 'zx128', 'p3dsk', \@ZX128, 'jnext --machine plus3 --board issue5 --disk-a game-zx128-p3dsk.dsk' ],
    [ 'run BIN_TARGETS=nex', 'zx128', 'tap vtdsk nex', \@ZX128, 'jnext --machine next game-zx128.nex' ],
    [ 'run-fuse', 'zx48', 'nex tap', [ qw( game-zx48.nex game-zx48.tap ) ], 'fuse --machine 48 game-zx48.tap --debugger-command ' ],
    [ 'run-fuse', 'zx128', 'nex vtdsk', \@ZX128, 'fuse --machine plus3 game-zx128-vtdsk.dsk --debugger-command ' ],
    [ 'run', 'cpc464', 'dsk cdt', [ qw( game-cpc464.dsk game-cpc464.cdt ) ],
        "$CAP32=0 -O system.ram_size=64 -O system.limit_speed=1 -O rom.slot07=amsdos.rom -a run\"GAME. game-cpc464.dsk" ],
    [ 'run', 'cpc464', '', [ 'game-cpc464.cdt' ],
        "$CAP32=0 -O system.ram_size=64 -O system.limit_speed=1 -O rom.slot07=DEFAULT -a run\" -a CAP32_TAPEPLAY game-cpc464.cdt" ],
    [ 'run', 'cpc6128', '', [ 'game-cpc6128.dsk' ],
        "$CAP32=2 -O system.ram_size=128 -O system.limit_speed=1 -O rom.slot07=amsdos.rom -a run\"GAME. game-cpc6128.dsk" ],
    [ 'run', 'cpc6128', 'cdt', [ 'game-cpc6128.cdt' ],
        "$CAP32=2 -O system.ram_size=128 -O system.limit_speed=1 -O rom.slot07=DEFAULT -a |tape -a run\" -a CAP32_TAPEPLAY game-cpc6128.cdt" ],
) {
    my ( $goal, $platform, $targets, $files, $want ) = @$c;
    my ( $st, $out ) = run_goal( $goal, $platform, $targets, @$files );
    my ( $cmd ) = $out =~ /^RUN (.*)$/m;
    is( $cmd, $want, "T-make-11-run: make $goal, $platform '$targets'" ) or diag( $out );
    is( $st, 0, "T-make-11-run: make $goal, $platform '$targets': exit 0" );
}

foreach my $c (
    [ 'run-fuse', 'zx128', 'nex', \@ZX128, qr/FUSE cannot load what the last build makes \(nex, for zx128\)/ ],
    [ 'run-jnext', 'cpc464', 'dsk', [ 'game-cpc464.dsk' ], qr/JNEXT cannot load what the last build makes \(dsk, for cpc464\)/ ],
    [ 'run', 'zx128', 'nex', [ 'game-zx128.tap' ], qr/there is no game-zx128\.nex: run 'make build' first/ ],
    [ 'run', 'cpc6128', '', [], qr/there is no game-cpc6128\.dsk: run 'make build' first/ ],
    [ 'run', '', '', [], qr/there is no build to run: run 'make build' first/ ],
    [ 'run-fuse', '', '', [], qr/there is no build to run: run 'make build' first/ ],
) {
    my ( $goal, $platform, $targets, $files, $want ) = @$c;
    my ( $st, $out ) = run_goal( $goal, $platform, $targets, @$files );
    ok( $st != 0 && $out =~ $want && $out !~ /^RUN /m, "T-make-11-none: make $goal, '$platform' '$targets': the message, and no emulator" ) or diag( $out );
}

done_testing();
