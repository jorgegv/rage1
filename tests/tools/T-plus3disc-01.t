#!/usr/bin/env perl
# T-plus3disc-01: tools/plus3disc.pl, the +3DOS disc of BIN_TARGET p3dsk, and
# RAGE::DSK, the container of its image (doc/testing/TEST-PLAN.md §5.3,
# doc/design/BIN-TARGETS.md, #532).  The image is read back here from its sectors and
# its directory, as +3DOS does: 40 tracks of 9 sectors of 512 bytes, one
# reserved, blocks of 1K, two of them the directory.  Checks:
#   - every file has its name, its size and its bytes after a right header of
#     +3DOS: the type, the address, and the start line of a BASIC program;
#   - files whose size with the header is just below, at and above 16K, where an
#     entry of the directory ends, and no entry without a name;
#   - no block is used twice; the free entries are 0xE5;
#   - each track has its 9 sectors once, and the ones that follow each other are
#     three places apart;
#   - what does not fit in the disc, and a wrong name, are errors that leave no
#     disc; a full disc is not.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib", "$FindBin::Bin/../../lib";
use Test::More;
use File::Temp qw( tempdir );
use BankTest qw( $ROOT run_tool slurp write_file );
use RAGE::DSK qw( dsk_image );

my $dir = tempdir( 'plus3disc-XXXXXX', TMPDIR => 1, CLEANUP => 1 );

sub disc {
    my @list = @_;
    write_file( "$dir/files.txt", join( '', map { "$_\n" } @list ) );
    unlink( "$dir/out.dsk" );
    return run_tool( cwd => $dir, cmd => [ $^X, "$ROOT/tools/plus3disc.pl", 'files.txt', 'out.dsk' ] );
}

# the contents of an image, in the order of the tracks and of the numbers of the
# sectors, and the order of the sectors around each track
sub sectors {
    my ( $image ) = @_;
    my ( $data, @order ) = ( '' );
    length( $image ) == 256 + 40 * ( 256 + 4608 ) or return;
    foreach my $track ( 0 .. 39 ) {
        my $info = substr( $image, 256 + $track * 4864, 256 );
        substr( $info, 0, 12 ) eq "Track-Info\r\n" or return;
        my @ids = map { [ unpack( 'C4', substr( $info, 0x18 + 8 * $_, 8 ) ) ] } 0 .. 8;
        return if grep { $_->[0] != $track or $_->[1] != 0 or $_->[3] != 2 } @ids;
        my %place = map { ( $ids[ $_ ][2] => $_ ) } 0 .. 8;
        join( ' ', sort keys %place ) eq '1 2 3 4 5 6 7 8 9' or return;
        $data .= substr( $image, 256 + $track * 4864 + 256 + 512 * $place{ $_ }, 512 ) foreach 1 .. 9;
        push @order, [ map { $_->[2] } @ids ];
    }
    return ( $data, \@order );
}

# the files of a disc, by name, and what is wrong in its directory
sub files {
    my ( $data ) = @_;
    my ( %files, %used, @wrong );
    foreach my $n ( 0 .. 63 ) {
        my $entry = substr( $data, 4608 + 32 * $n, 32 );
        next if $entry eq "\xE5" x 32;
        my ( $user, $name, $type, $extent, $records, $blocks ) = unpack( 'C A8 A3 C x2 C a16', $entry );
        push @wrong, "entry $n: user $user, name '$name', type '$type'" if $user != 0 or $name !~ /^\w+$/ or $type ne '';
        push @wrong, "$name: extent $extent" if $extent * 16384 != length( $files{ $name } // '' );
        my $bytes = '';
        foreach my $block ( grep { $_ } unpack( 'C16', $blocks ) ) {
            push @wrong, "$name: block $block" if $used{ $block }++ or $block < 2 or $block > 174;
            $bytes .= substr( $data, 4608 + 1024 * $block, 1024 );
        }
        push @wrong, "$name: $records records" if $records < 1 or $records > 128 or length( $bytes ) != 1024 * int( ( $records + 7 ) / 8 );
        $files{ $name } .= substr( $bytes, 0, 128 * $records );
    }
    return ( \%files, \@wrong );
}

# the header of +3DOS and the data of a file
sub header {
    my ( $file ) = @_;
    my ( $sign, $eof, $issue, $total, $type, $size, $param1, $param2 ) = unpack( 'a8 C C x V C v v v', $file );
    ( $sign eq 'PLUS3DOS' and $eof == 0x1A and $issue == 1 and $total == $size + 128 ) or return 'no header';
    unpack( '%8C127', $file ) == ord( substr( $file, 127, 1 ) ) or return 'wrong checksum';
    return ( $type, $param1, $param2, substr( $file, 128, $size ) );
}

# the sizes around the end of an entry of the directory, and small ones
my %size = ( MAIN => 3000, ONE => 1, BELOW => 16383 - 128, JUST => 16384 - 128, ABOVE => 16385 - 128, BANK7 => 16384 );
srand( 532 );
my %data = map { ( $_ => pack( 'C*', map { int( rand( 256 ) ) } 1 .. $size{ $_ } ) ) } sort keys %size;
write_file( "$dir/$_", $data{ $_ } ) foreach keys %data;
my $program = "\x00\x0A\x05\x00\xEA1234\r";
write_file( "$dir/disk.tap", pack( 'v C C A10 v v v C', 19, 0, 0, 'DISK', length( $program ), 10, length( $program ), 0 )
    . pack( 'v C', length( $program ) + 2, 0xFF ) . $program . "\0" );
my $res = disc( 'DISK basic disk.tap', map { "$_ 0x" . sprintf( '%04x', 0x8000 + $size{ $_ } % 1000 ) . " $_" } sort keys %size );
is( $res->{'status'}, 0, 'a disc' ) or diag( $res->{'err'} );
my ( $sectors, $order ) = sectors( slurp( "$dir/out.dsk" ) );
ok( defined( $sectors ), 'an image of 40 tracks with its 9 sectors' );
is( $order->[0][ ( 3 * $_ + int( $_ / 3 ) ) % 9 ], $_ + 1, 'sector ' . ( $_ + 1 ) . ' of track 0' ) foreach 0 .. 8;
my ( $files, $wrong ) = files( $sectors );
is_deeply( $wrong, [], 'the directory' );
is_deeply( [ sort keys %$files ], [ sort 'DISK', keys %size ], 'the names' );
is_deeply( [ header( $files->{'DISK'} ) ], [ 0, 10, length( $program ), $program ], 'DISK: a BASIC program that starts in its line 10' );
foreach my $name ( sort keys %size ) {
    my ( $type, $address, undef, $bytes ) = header( $files->{ $name } );
    ok( ( $type // -1 ) == 3 && $address == 0x8000 + $size{ $name } % 1000 && $bytes eq $data{ $name }, "$name: $size{ $name } bytes with their address" );
}

# 173K free: ten of 17K and three of 1K
write_file( "$dir/big", 'x' x 17000 );
my @full = ( ( map { "BIG$_ 0x4000 big" } 0 .. 9 ), map { "SMALL$_ 0x4000 ONE" } 1 .. 3 );
is( disc( @full )->{'status'}, 0, 'a full disc' );
$res = disc( @full, 'MORE 0x4000 MAIN' );
isnt( $res->{'status'}, 0, 'more than a disc: rejected' );
is( $res->{'err'}, "** Error: the files do not fit in the disc: they take 177K and it has 173K, 4K too many\n", 'more than a disc: how much' );
ok( !-e "$dir/out.dsk", 'more than a disc: no file' );
isnt( disc( 'TOOLONGNAME 0x4000 ONE' )->{'status'}, 0, 'a name of more than 8 letters: rejected' );

# RAGE::DSK without an order: 1 to 9, and the rest of the disc 0xE5
( $sectors, $order ) = sectors( dsk_image( 'abc' ) );
is_deeply( $order, [ ( [ 1 .. 9 ] ) x 40 ], 'dsk_image: the sectors in order' );
ok( $sectors eq 'abc' . "\xE5" x ( 184320 - 3 ), 'dsk_image: the contents' );
ok( !defined( eval { dsk_image( 'x' x 184321 ) } ), 'dsk_image: too long' );

done_testing();
