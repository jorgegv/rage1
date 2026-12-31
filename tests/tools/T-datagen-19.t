#!/usr/bin/env perl
# T-datagen-19: PLATFORM and GFX_BACKEND, and their aliases ZX_TARGET and
# SPRITE_ENGINE (doc/design/DATAGEN.md; #330)
#
# PLATFORM zx48|zx128 is the GAME_CONFIG directive, ZX_TARGET 48|128 its
# permanent alias; GFX_BACKEND SP1|JSP likewise, with SPRITE_ENGINE as alias.
# The base fixture says ZX_TARGET 48:
#   -platform-zx48/zx128   PLATFORM zx48 (zx128) gives the same output as
#                          ZX_TARGET 48 (128), and defines PLATFORM_ZX48
#                          (ZX128) and ZX_TARGET_48 (128)
#   -platform-forced       PLATFORM zx128 forced to 48 (-t 48) gives the same
#                          output as ZX_TARGET 128 forced to 48
#   -platform-bad          an unknown PLATFORM fails with file and line
#   -gfx-sp1/jsp           GFX_BACKEND SP1 (JSP) gives the same output as
#                          SPRITE_ENGINE SP1 (JSP), and defines GFX_BACKEND_SP1
#                          (JSP) and SPRITE_ENGINE_SP1 (JSP); JSP's output
#                          differs from SP1's
#   -gfx-bad               an unknown GFX_BACKEND fails with file and line

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file features gen_diff );
use Test::More;

my $GC = 'game_config/Game.gdata';

# the base game with its ZX_TARGET 48 line replaced by $line
sub target_game {
    my $line = shift;
    my $t = make_game();
    edit_file( $t, $GC, qr/^\tZX_TARGET\t48$/m, "\t$line" );
    return $t;
}
# the base game with a sprite engine line
sub gfx_game {
    my $line = shift;
    my $t = make_game();
    add_lines( $t, $GC, 'END_GAME_CONFIG', $line );
    return $t;
}
sub run_ok {
    my ( $name, $t, %opt ) = @_;
    my $r = run_datagen( $t, %opt );
    is( $r->{status}, 0, "$name: datagen exits 0" ) or diag( $r->{err} );
    return $r;
}
sub has_features {
    my ( $name, $r, @want ) = @_;
    my %f = map { $_ => 1 } @{ features( $r ) };
    is_deeply( [ grep { !$f{ $_ } } @want ], [], "$name: features.h defines @want" );
}

for my $zx ( 48, 128 ) {
    my $name = "T-datagen-19-platform-zx$zx";
    my $alias    = run_ok( "$name (ZX_TARGET $zx)", target_game( "ZX_TARGET\t$zx" ) );
    my $platform = run_ok( "$name (PLATFORM zx$zx)", target_game( "PLATFORM\tzx$zx" ) );
    my $diff = gen_diff( $alias->{gen}, $platform->{gen} );
    ok( !defined( $diff ), "$name: same output as ZX_TARGET $zx" ) or diag( $diff );
    has_features( $name, $platform, "PLATFORM_ZX$zx", "ZX_TARGET_$zx" );
}

{
    my $name = 'T-datagen-19-platform-forced';
    my $alias    = run_ok( "$name (ZX_TARGET 128, -t 48)", target_game( "ZX_TARGET\t128" ), target => 48 );
    my $platform = run_ok( "$name (PLATFORM zx128, -t 48)", target_game( "PLATFORM\tzx128" ), target => 48 );
    my $diff = gen_diff( $alias->{gen}, $platform->{gen} );
    ok( !defined( $diff ), "$name: same output as ZX_TARGET 128 forced to 48" ) or diag( $diff );
    has_features( $name, $platform, 'PLATFORM_ZX48', 'ZX_TARGET_48' );
}

{
    my $r = run_datagen( target_game( "PLATFORM\tzx64" ) );
    isnt( $r->{status}, 0, 'T-datagen-19-platform-bad: PLATFORM zx64 fails' );
    like( $r->{err}, qr{PLATFORM: build/game_data/game_config/Game\.gdata, line 3: PLATFORM must be one of},
        'T-datagen-19-platform-bad: message names the file and line' );
}

my %gen;
for my $engine ( qw( SP1 JSP ) ) {
    my $name = 'T-datagen-19-gfx-' . lc( $engine );
    my $alias   = run_ok( "$name (SPRITE_ENGINE $engine)", gfx_game( "SPRITE_ENGINE $engine" ) );
    my $backend = run_ok( "$name (GFX_BACKEND $engine)", gfx_game( "GFX_BACKEND $engine" ) );
    my $diff = gen_diff( $alias->{gen}, $backend->{gen} );
    ok( !defined( $diff ), "$name: same output as SPRITE_ENGINE $engine" ) or diag( $diff );
    has_features( $name, $backend, "GFX_BACKEND_$engine", "SPRITE_ENGINE_$engine" );
    $gen{ $engine } = $backend->{gen};
}
ok( defined( gen_diff( $gen{'SP1'}, $gen{'JSP'} ) ), 'T-datagen-19-gfx-jsp: GFX_BACKEND JSP changes the output' );

{
    my $r = run_datagen( gfx_game( 'GFX_BACKEND ALT' ) );
    isnt( $r->{status}, 0, 'T-datagen-19-gfx-bad: GFX_BACKEND ALT fails' );
    like( $r->{err}, qr{GFX_BACKEND: build/game_data/game_config/Game\.gdata, line \d+: must be 'SP1' or 'JSP'},
        'T-datagen-19-gfx-bad: message names the file and line' );
}

done_testing();
