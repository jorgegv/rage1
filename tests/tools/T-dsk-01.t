#!/usr/bin/env perl
# T-dsk-01: tools/dsk-interleave.pl puts the sectors of a CPC disc image in
# the order of the CPC's own discs, each track two places later (doc/testing/TEST-PLAN.md §5.4,
# doc/design/CPC-LOADERS.md).
#
#   - a disc image written here, each sector with its own data: in every
#     track the sectors are 1 6 2 7 3 8 4 9 5, two places later than in the
#     one before it, each with its number, its size and its data; the headers are the same; a second run changes nothing;
#   - a disc made with z88dk-appmake as the build does (SKIP if absent): the
#     files, read as AMSDOS does (the directory, the blocks of each file, the
#     sectors by their number), are the same bytes before and after, and the
#     directory has an entry for each 16 blocks of each file and nothing else:
#     the empty ones that z88dk-appmake adds, all zeros, are free;
#   - what is not a disc image, or is one cut at the end, is refused, and
#     left as it was;
#   - both CPC Makefiles run it on every disc they make, and remove the disc
#     if it fails.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use Test::More;
use File::Temp qw( tempdir );
use BankTest qw( $ROOT run_tool slurp write_file );

my $dir = tempdir( 'dsk01-XXXXXX', TMPDIR => 1, CLEANUP => 1 );

sub interleave { return run_tool( cwd => $dir, cmd => [ $^X, "$ROOT/tools/dsk-interleave.pl", @_ ] ); }

# the tracks of an image, each a list of [ sector number, its 8 header bytes, its data ]
sub tracks {
    my $dsk = shift;
    my ( $pos, @tracks ) = ( 256 );
    foreach my $t ( 0 .. ord( substr( $dsk, 0x30, 1 ) ) - 1 ) {
        push @tracks, [ map {
            my $h = substr( $dsk, $pos + 0x18 + 8 * $_, 8 );
            [ ord( substr( $h, 2, 1 ) ), $h, substr( $dsk, $pos + 256 + 512 * $_, 512 ) ] }
            0 .. ord( substr( $dsk, $pos + 0x15, 1 ) ) - 1 ];
        $pos += 256 * ord( substr( $dsk, 0x34 + $t, 1 ) );
    }
    return @tracks;
}
sub by_number { return [ map { [ sort { $a->[0] <=> $b->[0] } @$_ ] } tracks( shift ) ]; }
sub orders { return [ map { join( '', map { $_->[0] & 0x0F } @$_ ) } tracks( shift ) ]; }

# a block of the disc: 1K, after 2 reserved tracks
sub block {
    my ( $dsk, $n ) = @_;
    my @sectors = map { $_->[2] } map { @$_ } @{ by_number( $dsk ) };
    return $sectors[ 18 + 2 * $n ] . $sectors[ 19 + 2 * $n ];
}
# the directory is in blocks 0 and 1: its 64 entries
sub directory { my $d = block( $_[0], 0 ) . block( $_[0], 1 ); return map { substr( $d, 32 * $_, 32 ) } 0 .. 63; }

# a file of the disc, as AMSDOS reads it
sub disc_file {
    my ( $dsk, $name ) = @_;
    my $block = sub { return block( $dsk, $_[0] ); };
    my %extent;
    foreach my $e ( directory( $dsk ) ) {
        next unless substr( $e, 0, 12 ) eq "\0" . pack( 'A8 A3', split( /\./, $name ), '' );
        $extent{ ord( substr( $e, 12, 1 ) ) } = substr( join( '', map { $_ ? $block->( $_ ) : '' } unpack( 'x16 C16', $e ) ), 0, 128 * ord( substr( $e, 15, 1 ) ) );
    }
    return join( '', map { $extent{ $_ } } sort { $a <=> $b } keys %extent );
}

{
    my $dsk = pack( 'a34 a14 C C v', "EXTENDED CPC DSK File\r\nDisk-Info\r\n", 'test', 40, 1, 0 ) . chr( 0x13 ) x 40;
    $dsk .= "\0" x ( 256 - length( $dsk ) );
    foreach my $t ( 0 .. 39 ) {
        my $track = pack( 'a16 C8', "Track-Info\r\n", $t, 0, 0, 0, 2, 9, 0x2A, 0xE5 ) . join( '', map { pack( 'C8', $t, 0, 0x40 + $_, 2, 0, 0, 0, 2 ) } 1 .. 9 );
        $dsk .= $track . "\0" x ( 256 - length( $track ) ) . join( '', map { pack( 'C2', $t, $_ ) x 256 } 1 .. 9 );
    }
    write_file( "$dir/a.dsk", $dsk );
    my $res = interleave( 'a.dsk' );
    is( $res->{'status'}, 0, 'a disc: exit 0' ) or diag( $res->{'err'} );
    my $new = slurp( "$dir/a.dsk" );
    is_deeply( orders( $dsk ), [ ( '123456789' ) x 40 ], 'a disc: in order before' );
    my @turn = qw( 162738495 951627384 849516273 738495162 627384951 516273849 495162738 384951627 273849516 );
    is_deeply( orders( $new ), [ map { $turn[ $_ % 9 ] } 0 .. 39 ], 'a disc: the order of the CPC, two places later in each track' );
    is_deeply( by_number( $new ), by_number( $dsk ), 'a disc: each sector keeps its number, its size and its data' );
    ok( substr( $new, 0, 256 ) eq substr( $dsk, 0, 256 ) && length( $new ) == length( $dsk ), 'a disc: the same header and size' );
    interleave( 'a.dsk' );
    ok( slurp( "$dir/a.dsk" ) eq $new, 'a disc: a second run changes nothing' );
    # cut at the end: inside the last sector, the one before it, the last
    # track's header, and a whole track less
    foreach my $cut ( 1, 600, 9 * 512 + 100, 256 + 9 * 512 ) {
        my $short = substr( $dsk, 0, length( $dsk ) - $cut );
        write_file( "$dir/cut.dsk", $short );
        $res = interleave( 'cut.dsk' );
        ok( $res->{'status'} != 0 && $res->{'err'} =~ /^cut\.dsk: track 39: the image is cut/, "a disc with $cut bytes less: refused" ) or diag( $res->{'err'} );
        ok( slurp( "$dir/cut.dsk" ) eq $short, "a disc with $cut bytes less: left as it was" );
    }
}

SKIP: {
    skip( 'z88dk-appmake not on PATH', 13 ) unless grep { -x "$_/z88dk-appmake" } split( /:/, $ENV{'PATH'} // '' );
    # SCREEN is 16K and a header: two directory entries.  GAME.B5 is 16 blocks,
    # one entry: z88dk-appmake adds an empty one after it.  GAME and GAME.B4
    # have runs of zeros, in track 2 and after it: not directory entries
    my %files = ( 'GAME.B5' => join( '', map { chr( $_ % 249 ) } 1 .. 16149 ), 'GAME' => "\0" x 124, 'SCREEN' => join( '', map { pack( 'v', $_ * 40503 & 0xFFFF ) } 1 .. 0x2040 ), 'GAME.B4' => join( '', map { chr( $_ % 251 ) } 1 .. 4999 ) . "\0" x 5000 );
    write_file( "$dir/$_", $files{ $_ } ) for keys %files;
    my $res = run_tool( cwd => $dir, cmd => [ qw( z88dk-appmake +cpmdisk -f cpcsystem --container dsk --no-com-file -b GAME --add-file SCREEN --add-file GAME.B5 --add-file GAME.B4 -o b.dsk ) ] );
    is( $res->{'status'}, 0, 'the disc of a build: made' ) or diag( $res->{'err'} );
    my $dsk = slurp( "$dir/b.dsk" );
    $res = interleave( 'b.dsk' );
    is( $res->{'status'}, 0, 'the disc of a build: exit 0' ) or diag( $res->{'err'} );
    my $new = slurp( "$dir/b.dsk" );
    foreach my $name ( sort keys %files ) {
        # the records of 128 bytes that hold it
        ok( substr( disc_file( $new, $name ), 0, length( $files{ $name } ) ) eq $files{ $name }, "the disc of a build: $name is whole" );
        ok( disc_file( $new, $name ) eq disc_file( $dsk, $name ), "the disc of a build: and $name as before" );
    }
    my @used = grep { $_ ne "\xE5" x 32 } directory( $new );
    is_deeply( [ map { substr( $_, 0, 13 ) } @used ], [ map { pack( 'x A8 A3 C', @$_ ) } [ 'GAME', '', 0 ], [ 'SCREEN', '', 0 ], [ 'SCREEN', '', 1 ], [ 'GAME', 'B5', 0 ], [ 'GAME', 'B4', 0 ] ],
        'the disc of a build: the directory has the files and nothing else' );
    is_deeply( \@used, [ grep { $_ ne "\xE5" x 32 && $_ ne "\0" x 32 } directory( $dsk ) ], 'the disc of a build: and their entries as before' );
    # only the directory changes
    my ( $before, $after ) = map { join( '', map { $_->[2] } map { @$_ } @{ by_number( $_ ) } ) } $dsk, $new;
    substr( $_, 18 * 512, 2048 ) = '' for $before, $after;
    ok( $after eq $before, 'the disc of a build: the rest of the sectors as before' );
}

{
    my $bad = 'MV - CPC' . "\0" x 1000;
    write_file( "$dir/bad.dsk", $bad );
    my $res = interleave( 'bad.dsk' );
    ok( $res->{'status'} != 0 && $res->{'err'} =~ /^bad\.dsk: not a disc image/, 'another file: refused' );
    ok( slurp( "$dir/bad.dsk" ) eq $bad, 'another file: left as it was' );
    isnt( interleave( 'missing.dsk' )->{'status'}, 0, 'a missing file: error' );
    like( interleave()->{'err'}, qr/^usage/, 'no file: the usage message' );
}

# the discs that the Makefiles make: zcc -create-app ($(ZCC_DSK), copied) or
# z88dk-appmake writes $(DSK_FILE), and the next command is the tool, which removes the disc if it
# fails: it would stay as a good one, newer than its sources
foreach my $case ( [ 'Makefile-cpc-banked', 1 ], [ 'Makefile-cpc-flat', 3 ] ) {
    my ( $makefile, $discs ) = @$case;
    my $text = slurp( "$ROOT/$makefile" ) =~ s/^#.*\n//mgr;
    is( scalar( () = $text =~ /-create-app -subtype=dsk|\+cpmdisk/g ), $discs, "$makefile: discs made" );
    is( scalar( () = $text =~ /(?:cp \$\(ZCC_DSK\) \$\(DSK_FILE\)|-o \$\(DSK_FILE\)[^\n]*)\n\t+\.\/tools\/dsk-interleave\.pl \$\(DSK_FILE\) \|\| \{ rm -f \$\(DSK_FILE\); exit 1; \}/g ), $discs, "$makefile: the tool after each one, no disc if it fails" );
}

done_testing();
