#!/usr/bin/env perl
# T-loader-03: the asm loader fits below the main binary
# (doc/testing/TEST-PLAN.md §5.3, D-124, #273).
#
# The loader runs from its ORG (0x5E00 on 48K, 0x8000 on 128K), sets SP to
# the main start (#275) and loads the main binary right after itself (0x5F00
# on 48K, base_code_address of interrupts_128 in etc/rage1-config.yml on
# 128K), so its code plus the stack it uses below the main start must fit in
# [loader ORG, main start).  The stack reserve is 20 bytes on 48K and 38 on
# 128K (tools/loadertool.pl, with its derivation from the ROM).  The build
# (Makefile-48/-128) runs "loadertool.pl -c asmloader.bin -t <48|128>" after
# assembling the loader: a loader that does not fit exits non-zero with a
# message giving the loader size, the stack reserve, the main start and the
# bytes over; one that fits exits 0 without output.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use File::Temp qw( tempdir );
use Test::More;
use BankTest qw( $ROOT make_loader_tree run_loadertool run_tool slurp write_file );

# 128K main binary address: base_code_address of the active interrupts_128 block
my $base_128;
{
    my $in = 0;
    for ( split( /\n/, slurp( "$ROOT/etc/rage1-config.yml" ) ) ) {
        $in = 1, next if /^interrupts_128:/;
        $in = 0 if /^\S/;
        $base_128 = hex( $1 ) if $in and /^\s+base_code_address:\s*0x([0-9a-f]+)/i;
    }
    defined $base_128 or die "no interrupts_128 base_code_address in etc/rage1-config.yml";
}

my %org   = ( 48 => 0x5E00, 128 => 0x8000 );
my %main  = ( 48 => 0x5F00, 128 => $base_128 );
my %stack = ( 48 => 20,     128 => 38 );

# runs the check on a file of $size bytes
sub check_size {
    my ( $target, $size ) = @_;
    my $dir = tempdir( 'loadercheck-XXXXXX', TMPDIR => 1, CLEANUP => 1 );
    write_file( "$dir/asmloader.bin", "\0" x $size );
    return run_tool( cwd => $dir, cmd => [ $^X, "$ROOT/tools/loadertool.pl", '-c', 'asmloader.bin', '-t', $target ] );
}

for my $t ( 48, 128 ) {
    my $max = $main{ $t } - $org{ $t } - $stack{ $t };
    my $res = check_size( $t, $max );
    is( $res->{'status'}, 0, "${t}K: loader of $max bytes (+ $stack{$t} of stack) fits: accepted" );
    is( $res->{'out'} . $res->{'err'}, '', "${t}K: loader of $max bytes: no output" );
    $res = check_size( $t, $max + 1 );
    isnt( $res->{'status'}, 0, "${t}K: loader of " . ( $max + 1 ) . " bytes: rejected" );
    my $sizes = sprintf( '%d bytes of loader at 0x%04X plus %d bytes of stack need %d bytes, but the main binary starts at 0x%04X, %d bytes after the loader ORG \(1 bytes over\)',
        $max + 1, $org{ $t }, $stack{ $t }, $max + 1 + $stack{ $t }, $main{ $t }, $main{ $t } - $org{ $t } );
    like( $res->{'err'}, qr/does not fit below the main binary: $sizes/, "${t}K: message gives the sizes" );
}

{
    my $res = run_tool( cwd => $ROOT, cmd => [ $^X, "$ROOT/tools/loadertool.pl", '-c', '/nonexistent/asmloader.bin', '-t', 48 ] );
    isnt( $res->{'status'}, 0, 'missing loader binary: rejected' );
    like( $res->{'err'}, qr/could not stat/, 'missing loader binary: message' );
    $res = run_tool( cwd => $ROOT, cmd => [ $^X, "$ROOT/tools/loadertool.pl", '-c', 'asmloader.bin' ] );
    like( $res->{'err'}, qr/^usage: .* -t <48\|128>/m, '-c without -t: usage message' );
}

# the build runs the check after assembling the loader, in both Makefiles
for my $t ( 48, 128 ) {
    like( slurp( "$ROOT/Makefile-$t" ), qr/^\$\(ASMLOADER_BIN\):\n(?:\t.*\n)*?\t\$\(ZCC\)[^\n]*-o \$\(ASMLOADER_BIN\)\n\t\.\/tools\/loadertool\.pl -c \$\(ASMLOADER_BIN\) -t $t /m,
        "Makefile-$t: the loader size is checked right after it is assembled" );
}

done_testing();
