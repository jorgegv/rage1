#!/usr/bin/env perl
# T-file-01: file_to_compressed_bytes in lib/RAGE/FileUtils.pm
# (doc/testing/TEST-PLAN.md §5.2), as datagen uses it for BINARY_DATA with
# COMPRESS=1 (and optional OFFSET/SIZE).
#
#  - ZX0 round trip: the returned bytes, decompressed with z88dk-dzx0, are the
#    input file (or its OFFSET/SIZE slice);
#  - a compressor that exits non-zero, or is missing, makes it die with a
#    message naming the compressor: XFAIL D-14 for the message and for the
#    case where the failing compressor leaves an output file;
#  - no temporary files are left behind: XFAIL D-14.
#
# Needs z88dk-zx0 and z88dk-dzx0 on PATH (the build needs them too).

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/../../lib";
use File::Temp qw( tempdir );
use Test::More;

require RAGE::FileUtils;

my $tmp = tempdir( CLEANUP => 1 );

sub write_file {
    my ( $file, @bytes ) = @_;
    open( my $fh, '>', $file ) or die "$file: $!";
    binmode( $fh );
    print $fh pack( 'C*', @bytes );
    close( $fh );
}

sub read_file {
    my $file = shift;
    open( my $fh, '<', $file ) or die "$file: $!";
    binmode( $fh );
    my $data = do { local $/; <$fh> } // '';
    close( $fh );
    return unpack( 'C*', $data );
}

sub dir_entries {
    my $dir = shift;
    opendir( my $dh, $dir ) or die "$dir: $!";
    my @e = sort grep { !/^\.\.?$/ } readdir( $dh );
    closedir( $dh );
    return @e;
}

# runs a command with stdout and stderr to /dev/null (list form, no shell); returns its exit status
sub quiet_system {
    my $pid = fork() // die "fork: $!";
    if ( $pid == 0 ) {
        open( STDOUT, '>', '/dev/null' ) or die;
        open( STDERR, '>', '/dev/null' ) or die;
        exec( @_ ) or exit( 127 );
    }
    waitpid( $pid, 0 );
    return $?;
}

# decompresses a list of ZX0 bytes with z88dk-dzx0
my $n = 0;
sub unzx0 {
    my @bytes = @_;
    $n++;
    write_file( "$tmp/rt$n.zx0", @bytes );
    quiet_system( 'z88dk-dzx0', '-f', "$tmp/rt$n.zx0", "$tmp/rt$n.out" ) == 0 or return 'dzx0 failed';
    return [ read_file( "$tmp/rt$n.out" ) ];
}

# 1000 bytes: a repetitive half that compresses well and a random half that does not
srand( 7 );
my @input = map { $_ < 500 ? $_ % 7 : int( rand( 256 ) ) } 0 .. 999;
my $file = "$tmp/input.bin";
write_file( $file, @input );

# run every call with a private TMPDIR, to see the temporary files
my $tmpd = "$tmp/tmpdir";
mkdir( $tmpd ) or die "$tmpd: $!";

{
    local $ENV{TMPDIR} = $tmpd;
    my @c = file_to_compressed_bytes( $file );
    ok( @c > 0 && @c < @input, 'whole file: compressed is shorter than the input' );
    is_deeply( unzx0( @c ), \@input, 'whole file: ZX0 round trip gives the input' );

    @c = file_to_compressed_bytes( $file, 400, 300 );
    is_deeply( unzx0( @c ), [ @input[ 400 .. 699 ] ], 'OFFSET=400 SIZE=300: round trip gives that slice' );

    @c = file_to_compressed_bytes( $file, 0, 1 );
    is_deeply( unzx0( @c ), [ $input[0] ], 'OFFSET=0 SIZE=1: round trip gives the first byte' );

    @c = file_to_compressed_bytes( $file, 999, 1 );
    is_deeply( unzx0( @c ), [ $input[999] ], 'OFFSET=999 SIZE=1: round trip gives the last byte' );

    ok( !eval { file_to_compressed_bytes( $file, 900, 101 ); 1 }, 'slice past the end of the file: dies' );
    like( $@, qr/could not read 101 bytes from .*input\.bin, offset 900/, 'slice past the end: message names size, file and offset' );

    ok( !eval { file_to_compressed_bytes( "$tmp/missing.bin" ); 1 }, 'missing input file: dies' );
    like( $@, qr/Could not open .*missing\.bin/, 'missing input file: message names it' );
}

TODO: {
    local $TODO = 'D-14: file_to_compressed_bytes leaves temporary files';
    is( join( ' ', dir_entries( $tmpd ) ), '', 'no temporary files left' );
}

# fake compressors
my $bin = "$tmp/bin";
mkdir( $bin ) or die "$bin: $!";
sub fake {
    my ( $name, $body ) = @_;
    mkdir( "$bin/$name" ) or die;
    open( my $fh, '>', "$bin/$name/z88dk-zx0" ) or die;
    print $fh "#!/bin/sh\n$body\n";
    close( $fh );
    chmod( 0755, "$bin/$name/z88dk-zx0" ) or die;
    return "$bin/$name";
}
# argument 2 is the input file (z88dk-zx0 -f <file>)
my $fails_no_output   = fake( 'fail', 'exit 1' );
my $fails_with_output = fake( 'fail-output', 'printf "\\377\\377" > "$2.zx0"; exit 1' );
my $empty_path        = "$bin/none";
mkdir( $empty_path ) or die;

foreach my $case (
    [ 'compressor exits 1 without output', $fails_no_output,   undef ],
    [ 'compressor exits 1 leaving output', $fails_with_output, 'D-14: a failing compressor that leaves output goes unnoticed' ],
    [ 'compressor missing from PATH',      $empty_path,        undef ],
) {
    my ( $what, $path, $todo_dies ) = @$case;
    local $ENV{TMPDIR} = $tmpd;
    local $ENV{PATH} = $path;
    my $ok = eval { file_to_compressed_bytes( $file ); 1 };
    my $err = $@;
    TODO: {
        local $TODO = $todo_dies;
        ok( !$ok, "$what: dies" );
    }
    TODO: {
        local $TODO = 'D-14: the message does not name the compressor';
        like( $err, qr/z88dk-zx0/, "$what: message names z88dk-zx0" );
    }
}

done_testing();
