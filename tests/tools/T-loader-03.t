#!/usr/bin/env perl
# T-loader-03: the asm loader fits below the main binary
# (doc/testing/TEST-PLAN.md §5.3, D-124, #273).
#
# The loader runs from its ORG (0x5E00 on 48K, 0x8000 on 128K), sets SP to
# the main start (#275) and loads the main binary right after itself (0x5F00
# on 48K, base_code_address of interrupts_128 in etc/rage1-config.yml on
# 128K), so its code plus the stack it uses below the main start must fit in
# [loader ORG, main start).  The stack reserve is 6 bytes on 48K and 128K:
# the loader runs with interrupts disabled, so only its own call frames use
# it (D-128, #297; tools/loadertool.pl gives the derivation).  The build
# (Makefile-48/-128) runs "loadertool.pl -c asmloader.bin -t <48|128>" after
# assembling the loader: a loader that does not fit exits non-zero with a
# message giving the loader size, the stack reserve, the main start and the
# bytes over; one that fits exits 0 without output.  A 48K loader with
# enough SUBs does not fit (D-125, #281).

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use File::Temp qw( tempdir );
use Test::More;
use BankTest qw( $ROOT make_loader_tree run_loadertool run_tool slurp write_file );

# 128K main binary address: base_code_address of the active interrupts.zx128
# block (interrupts_128 is a YAML alias of it)
my $base_128;
{
    my ( $top, $sub ) = ( '', '' );
    for ( split( /\n/, slurp( "$ROOT/etc/rage1-config.yml" ) ) ) {
        next if /^\s*#/;
        ( $top, $sub ) = ( $1, '' ), next if /^(\S[^:]*):/;
        $sub = $1, next if /^  (\S[^:]*):/;
        $base_128 = hex( $1 ) if $top eq 'interrupts' and $sub eq 'zx128' and /^\s+base_code_address:\s*0x([0-9a-f]+)/i;
    }
    defined $base_128 or die "no interrupts.zx128 base_code_address in etc/rage1-config.yml";
}

my %org   = ( 48 => 0x5E00, 128 => 0x8000 );
my %main  = ( 48 => 0x5F00, 128 => $base_128 );
my %stack = ( 48 => 6,      128 => 6 );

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
# (Makefile-zx48/-zx128; Makefile-48/-128 are stubs that include them)
for my $t ( 48, 128 ) {
    like( slurp( "$ROOT/Makefile-zx$t" ), qr/^\$\(ASMLOADER_BIN\):\n(?:\t.*\n)*?\t\$\(ZCC\)[^\n]*-o \$\(ASMLOADER_BIN\)\n\t\.\/tools\/loadertool\.pl -c \$\(ASMLOADER_BIN\) -t $t /m,
        "Makefile-zx$t: the loader size is checked right after it is assembled" );
}

# 48K with many SUBs (D-125, #281): each SUB adds a load and a call to the
# loader, so enough of them take it past 0x5F00 - 0x5E00 bytes minus the
# stack reserve.  For 1 to 14 SUBs (loaded at 0xC000 or above, datagen's
# 48K rule), the generated loader is assembled and checked: it is accepted
# exactly when its size plus the stack reserve fit in 256 bytes, the
# message gives its size, and both verdicts occur
my $z80asm = grep { -x "$_/z88dk-z80asm" } split( /:/, $ENV{'PATH'} );
SKIP: {
    skip( 'z88dk-z80asm not on PATH', 3 ) if not $z80asm;
    my ( %seen, @wrong, $last_fit );
    my $reserve = $stack{48};
    for my $n ( 1 .. 14 ) {
        my $dir = make_loader_tree( target => 48, main => 20000,
            subs => [ map { { name => "s$_", size => 16, load => sprintf( '0x%04X', 0xC000 + 0x100 * $_ ) } } 1 .. $n ] );
        my $gen = run_loadertool( $dir, 48 );
        $gen->{'status'} == 0 or BAIL_OUT( "$n SUBs: loadertool failed: $gen->{err}" );
        my $a = run_tool( cwd => "$dir/build/generated/asmloader", cmd => [ 'z88dk-z80asm', '-b', 'asmloader.asm' ] );
        $a->{'status'} == 0 or BAIL_OUT( "$n SUBs: loader does not assemble: $a->{out}$a->{err}" );
        my $size = -s "$dir/build/generated/asmloader/asmloader.bin";
        my $res = run_tool( cwd => "$dir/build/generated/asmloader",
            cmd => [ $^X, "$ROOT/tools/loadertool.pl", '-c', 'asmloader.bin', '-t', 48 ] );
        my $fits = ( $size + $stack{48} <= 256 );
        $seen{ $fits }++;
        $last_fit = $n if $fits;
        push @wrong, "$n SUBs ($size bytes): exit $res->{status}" if ( $res->{'status'} == 0 ) != $fits;
        push @wrong, "$n SUBs ($size bytes): no message with the sizes"
            if not $fits and $res->{'err'} !~ /$size bytes of loader at 0x5E00 plus $reserve bytes of stack/;
    }
    is_deeply( \@wrong, [], "48K, 1 to 14 SUBs: accepted exactly when loader + $stack{48} bytes fit in 256 bytes" );
    ok( $seen{ 1 }, '48K: some SUB counts fit' . ( defined $last_fit ? " (up to $last_fit)" : '' ) );
    ok( $seen{ '' }, '48K: enough SUBs do not fit' );
}

done_testing();
