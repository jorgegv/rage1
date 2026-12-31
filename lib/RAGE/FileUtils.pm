#!/usr/bin/env perl

################################################################################
##
## RAGE1 - Retro Adventure Game Engine, release 1
## (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
## 
## This code is published under a GNU GPL license version 3 or later.  See
## LICENSE file in the distribution for details.
## 
################################################################################

use File::Temp;

# reads a file and returns its bytes as a list of values 0-255.  Optionally,
# an offset and size can be specified and the data extarcted from the file
# will only be in that range
# returns: list of bytes with file data
sub file_to_bytes {
    my ( $f, $offset, $size ) = @_;

    open DATA, $f or
        die "Could not open $f for reading\n";
    binmode DATA;
    my $data;

    if ( defined( $offset ) or defined( $size ) ) {
        # without an offset, from the start; without a size, up to the end
        $offset //= 0;
        $size //= ( ( -s DATA ) > $offset ? ( -s DATA ) - $offset : 1 );
        seek( DATA, $offset, 0 );
        if ( read( DATA, $data, $size ) != $size ) {
            die "Error: could not read $size bytes from $f, offset $offset\n";
        }
    } else {
        { local $/; $data = <DATA>; }
    }

    close DATA;
    return unpack('C*', $data );
}

# reads a file, compresses its bytes with ZX0 and returns them as a list of
# values 0-255.  Optionally, an offset and size can be specified and the
# data extracted from the file will only be in that range
# returns: list of bytes with compressed file data in ZX0 format
sub file_to_compressed_bytes {
    my ( $f, $offset, $size ) = @_;

    # get the bytes and write them to a file in a temporary directory, which
    # is removed with all its files when $tmpdir goes out of scope (also on die)
    my @bytes = file_to_bytes( $f, $offset, $size );
    my $tmpdir = File::Temp->newdir();
    my $filename = "$tmpdir/data.bin";
    open( DATA, ">$filename" ) or
        die "Error: could not open temporary $filename for writing\n";
    binmode DATA;
    print DATA pack( "C*", @bytes );
    close DATA;

    # compress the temporary without a shell (stdout to /dev/null, stderr to
    # a file shown on failure), then return the compressed bytes
    open( my $saved_stdout, '>&', \*STDOUT ) or die "Error: could not dup STDOUT\n";
    open( my $saved_stderr, '>&', \*STDERR ) or die "Error: could not dup STDERR\n";
    open( STDOUT, '>', '/dev/null' ) or die "Error: could not redirect STDOUT\n";
    open( STDERR, '>', "$filename.err" ) or die "Error: could not redirect STDERR\n";
    system( 'z88dk-zx0', '-f', $filename );
    my ( $status, $error ) = ( $?, $! );
    open( STDOUT, '>&', $saved_stdout ) or die "Error: could not restore STDOUT\n";
    open( STDERR, '>&', $saved_stderr ) or die "Error: could not restore STDERR\n";

    if ( $status == -1 ) {
        die "Error: could not execute z88dk-zx0: $error\n";
    } elsif ( $status & 127 ) {
        die sprintf( "Error: z88dk-zx0 killed by signal %d\n", $status & 127 );
    } elsif ( $status ) {
        die sprintf( "Error: z88dk-zx0 failed with exit status %d\n%s",
            $status >> 8, pack( 'C*', file_to_bytes( "$filename.err" ) ) );
    }
    return file_to_bytes( "$filename.zx0" );
}

# reads a full file and returns a C data declaration of a byte array
# containing the binary image of the file
sub file_to_c_data {
    my ( $f, $symbol ) = @_;
    my @bytes = file_to_bytes( $f );
    my $size = scalar( @bytes );
    my @byte_groups;
    push @byte_groups, [ splice( @bytes, 0, 16 ) ] while @bytes;
    return (
        sprintf( "uint8_t %s[ %d ] = {\n", $symbol, $size ),
        ( map { "\t" . join( ", ",
                map { 
                    sprintf( "0x%02x", $_ ) 
                } @$_
            ) . ",\n" 
        } @byte_groups ),
        "};\n",
    );
}

# reads a full file and returns an ASM data declaration of a byte array
# containing the binary image of the file
sub file_to_asm_data {
    my ( $f, $symbol ) = @_;
    my @bytes = file_to_bytes( $f );
    my @byte_groups;
    push @byte_groups, [ splice( @bytes, 0, 16 ) ] while @bytes;
    return (
        sprintf( "public %s\n", $symbol ),
        sprintf( "%s:\n", $symbol ),
        map { "\tdefb " . join( ",", 
                map { 
                    sprintf( "0x%02x", $_ ) 
                } @$_
            ) . "\n" 
        } @byte_groups,
    );
}

1;
