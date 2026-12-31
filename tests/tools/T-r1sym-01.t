#!/usr/bin/env perl
# T-r1sym-01: tools/r1sym.pl, which puts the addresses of a map file in the
# script of 'make debug' (#541; doc/design/FUSE-DEBUG.md, doc/testing/TEST-PLAN.md §5.3)
#
#   -forms     {sym}, {sym+N}, {sym-N}, N in decimal, 0x or $, several in a
#              line; comments and empty lines go away, the rest stays
#   -unknown   a symbol that is not in the map, with an offset or not, or that
#              is there but not public: an error that names it, with its line
#              and the map
#   -syntax    an offset that is not a number: an error
#   -nomap     a map that does not exist: an error

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use File::Temp qw( tempdir );
use Test::More;
use BankTest qw( $ROOT run_tool write_file );

my $tmp = tempdir( 'r1sym-XXXXXX', TMPDIR => 1, CLEANUP => 1 );
write_file( "$tmp/main.map", <<'MAP' );
_init_program                   = $7B27 ; addr, public, , main_c, code_compiler, engine/src/main.c:73
_main                           = $7B42 ; addr, public, , main_c, code_compiler, engine/src/main.c:100
_low                            = $0012 ; addr, public, , main_c, code_compiler, engine/src/main.c:120
l_main_00102                    = $7B50 ; addr, local, , main_c, code_compiler, engine/src/main.c:104
_CONSTANT                       = $0010 ; const, public, def, , ,
MAP

sub r1sym {
    my ( $script, $map ) = @_;
    write_file( "$tmp/script", $script );
    return run_tool( cwd => $tmp, cmd => [ 'sh', '-c', "'$^X' '$ROOT/tools/r1sym.pl' -m '" . ( $map // 'main.map' ) . "' <script" ] );
}

foreach my $c (
    [ 'br {_main}', 'br $7b42' ],
    [ 'br {_main+12}', 'br $7b4e' ],
    [ 'br {_main+0x0c}', 'br $7b4e' ],
    [ 'br {_main-$2f}', 'br $7b13' ],
    [ 'br {_low}', 'br $0012' ],
    [ 'br {_main} if a == {_low}', 'br $7b42 if a == $0012' ],
    [ 'br w $c028', 'br w $c028' ],
    [ 'br 32768		# a comment with {_nope}', 'br 32768		' ],
) {
    my ( $line, $want ) = @$c;
    my $r = r1sym( "# a comment\n\n$line\n" );
    is( $r->{'out'}, "$want\n", "T-r1sym-01-forms: $line" ) or diag( $r->{'err'} );
    is( $r->{'status'}, 0, "T-r1sym-01-forms: $line: exits 0" );
}

foreach my $c ( [ '{_nope}', '_nope' ], [ '{_nope+12}', '_nope' ], [ '{_nope-1}', '_nope' ], [ '{l_main_00102}', 'l_main_00102' ] ) {
    my ( $expr, $sym ) = @$c;
    my $r = r1sym( "# a comment\nbr {_main}\nbr $expr\n" );
    isnt( $r->{'status'}, 0, "T-r1sym-01-unknown: $expr: fails" );
    is( $r->{'err'}, "** Error: line 3 of the script: there is no public symbol '$sym' in main.map\n", "T-r1sym-01-unknown: $expr: the message" );
}

{
    my $r = r1sym( "br {_main+1x}\n" );
    isnt( $r->{'status'}, 0, 'T-r1sym-01-syntax: {_main+1x}: fails' );
    like( $r->{'err'}, qr/^\*\* Invalid syntax: '_main\+1x'$/m, 'T-r1sym-01-syntax: {_main+1x}: the message' );
    $r = r1sym( "br {_main}\n", 'none.map' );
    isnt( $r->{'status'}, 0, 'T-r1sym-01-nomap: fails' );
    like( $r->{'err'}, qr/could not open none\.map/, 'T-r1sym-01-nomap: the message' );
}

done_testing();
