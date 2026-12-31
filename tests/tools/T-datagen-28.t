#!/usr/bin/env perl
# T-datagen-28: the codeset banks of a CPC 6128 game (doc/design/DATAGEN.md; #378)
#
#   -cpc6128  datagen -p cpc6128 puts codeset N in the Nth bank of
#             banking.cpc-banked.codeset_valid_banks (etc/rage1-config.yml),
#             the banks banktool.pl -p cpc-banked lays the codesets out in:
#             CODESET_VALID_BANKS (game_data.h) is that list, so the engine
#             pages in the bank the codeset was loaded into (#378: it was the
#             zx128 list, bank 6, while banktool put codeset 0 in bank 5)
#   -zx128    a ZX 128K game keeps banking.zx128.codeset_valid_banks

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file slurp );
use Test::More;
use YAML qw( LoadFile );

my $GC  = 'game_config/Game.gdata';
my $cfg = LoadFile( "$FindBin::Bin/../../etc/rage1-config.yml" );

for my $c ( [ 'cpc6128', "\tPLATFORM\tcpc6128\n\tGFX_BACKEND\tJSP", 'cpc6128', 'cpc-banked' ],
            [ 'zx128', "\tZX_TARGET\t128", undef, 'zx128' ] ) {
    my ( $name, $platform_line, $p, $key ) = @$c;
    my $t = make_game();
    edit_file( $t, $GC, qr/^\tZX_TARGET\t48$/m, $platform_line );
    add_lines( $t, $GC, 'END_GAME_CONFIG', 'GAME_FUNCTION TYPE=CUSTOM NAME=cs_fn CODESET=0' );
    my $res = run_datagen( $t, defined $p ? ( platform => $p ) : () );
    is( $res->{status}, 0, "T-datagen-28-$name: datagen exits 0" ) or diag( $res->{err} );
    my $want = join( ', ', @{ $cfg->{'banking'}{ $key }{'codeset_valid_banks'} } );
    my ( $got ) = slurp( "$res->{gen}/game_data.h" ) =~ /^#define CODESET_VALID_BANKS\t\{ (.*) \}$/m;
    is( $got, $want, "T-datagen-28-$name: CODESET_VALID_BANKS is banking.$key.codeset_valid_banks" );
}

done_testing();
