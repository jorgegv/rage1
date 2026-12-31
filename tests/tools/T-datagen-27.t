#!/usr/bin/env perl
# T-datagen-27: SOUND events on the CPC, built-in AY effects and CPC_SOUND_MAP
# (doc/design/DATAGEN.md; #358)
#
#   -cpc-default  on a CPC 464 game each SOUND event is the built-in AY effect
#                 of the kind of BEEPFX it names (BEEP for anything else):
#                 "#define SOUND_<KEY> ( (const void *) audio_cpc_sfx_<effect> )",
#                 one extern per effect used, and AUDIO_SFX_BACKEND_CPC_SOUND
#   -cpc-map      CPC_SOUND_MAP <EVENT>=<EFFECT> (any case) picks another effect
#                 for that event only, also from a PATCH_GAME_CONFIG (the
#                 per-platform overlay)
#   -cpc-silent   a CPC game without SOUND has no AUDIO_SFX_BACKEND_CPC_SOUND
#   -cpc6128      on a CPC 6128 game (#429: the effects are in bank 4) each
#                 SOUND event is the index of the same effect in the list of
#                 effects: "#define SOUND_<KEY> ( (void *) <index> )", no
#                 extern, AUDIO_SFX_BACKEND_CPC_SOUND; CPC_SOUND_MAP works the
#                 same; none without SOUND
#   -zx           CPC_SOUND_MAP on a ZX game changes nothing
#   -bad-effect   an effect that is not built in fails, naming the valid ones
#   -bad-event    a CPC_SOUND_MAP event without a SOUND fails
#   -engine       the effects datagen knows are the ones
#                 engine/src/audio_cpc_ay_sfx.c defines, and its bank 4 table
#                 (audio_cpc_sfx_table, cpc6128) lists them in datagen's order

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use lib "$FindBin::Bin/../../lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file write_file slurp features gen_diff );
use RAGE::Datagen::GameConfig qw( cpc_sound_effects );
use Test::More;

my $GC = 'game_config/Game.gdata';

# the base game, for CPC 464 if $cpc (CPC 6128 if it is 'cpc6128'), with
# @lines added to its GAME_CONFIG
sub game {
    my ( $cpc, @lines ) = @_;
    my $t = make_game();
    my $platform = ( $cpc && $cpc eq 'cpc6128' ) ? 'cpc6128' : 'cpc464';
    edit_file( $t, $GC, qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\t$platform\n\tGFX_BACKEND\tJSP" ) if $cpc;
    add_lines( $t, $GC, 'END_GAME_CONFIG', @lines ) if @lines;
    return $t;
}
sub run_ok {
    my ( $name, $t, @opt ) = @_;
    my $r = run_datagen( $t, @opt );
    is( $r->{status}, 0, "$name: datagen exits 0" ) or diag( $r->{err} );
    return $r;
}
sub sound_lines {
    my $r = shift;
    return [ grep { /SOUND_|audio_cpc_sfx_/ } split( /\n/, slurp( "$r->{gen}/game_data.h" ) ) ];
}
sub has_feature {
    my ( $r, $f ) = @_;
    return scalar( grep { $_ eq $f } @{ features( $r ) } );
}

# event => [ SOUND value, default effect ]
my %sounds = (
    A_SHOT => [ 'BEEPFX_SHOT_2', 'shot' ],     B_HIT  => [ 'BEEPFX_HIT_3', 'hit' ],
    C_BOOM => [ 'BEEPFX_JET_BURST', 'boom' ],  D_JUMP => [ 'BEEPFX_JUMP_2', 'jump' ],
    E_ITEM => [ 'BEEPFX_ITEM_3', 'item' ],     F_NOPE => [ 'BEEPFX_NOPE', 'nope' ],
    G_ALARM => [ 'BEEPFX_ALARM_1', 'alarm' ],  H_SELECT => [ 'BEEPFX_SELECT_7', 'beep' ],
    I_NUMBER => [ '5', 'beep' ],               J_CLANG => [ 'BEEPFX_CLANG', 'hit' ],
);
my @sound_lines = map { "SOUND $_=$sounds{ $_ }[0]" } sort keys %sounds;

# the expected SOUND lines of game_data.h for event => effect
sub expected {
    my %fx = @_;
    my %used = map { $_ => 1 } values %fx;
    return [ ( map { "extern const uint8_t audio_cpc_sfx_$_\[\];" } sort keys %used ),
             ( map { "#define SOUND_$_ ( (const void *) audio_cpc_sfx_$fx{ $_ } )" } sort keys %fx ) ];
}
my %default = map { $_ => $sounds{ $_ }[1] } keys %sounds;

{
    my $name = 'T-datagen-27-cpc-default';
    my $r = run_ok( $name, game( 1, @sound_lines ) );
    is_deeply( sound_lines( $r ), expected( %default ), "$name: one effect per event, by the kind of BEEPFX" );
    ok( has_feature( $r, 'AUDIO_SFX_BACKEND_CPC_SOUND' ), "$name: features.h defines AUDIO_SFX_BACKEND_CPC_SOUND" );
}

{
    my $name = 'T-datagen-27-cpc-map';
    my $r = run_ok( $name, game( 1, @sound_lines, 'CPC_SOUND_MAP a_shot=boom H_SELECT=Alarm' ) );
    is_deeply( sound_lines( $r ), expected( %default, A_SHOT => 'boom', H_SELECT => 'alarm' ),
        "$name: CPC_SOUND_MAP changes those events only" );

    my $t = game( 1, @sound_lines );
    write_file( $t, 'patches/game_config/cpc464.gdata',
        "PATCH_GAME_CONFIG\n\tCPC_SOUND_MAP\tA_SHOT=BOOM\n\tCPC_SOUND_MAP\tH_SELECT=ALARM\nEND_GAME_CONFIG\n" );
    my $p = run_ok( "$name (PATCH_GAME_CONFIG)", $t );
    my $diff = gen_diff( $r->{gen}, $p->{gen} );
    ok( !defined( $diff ), "$name: from a PATCH_GAME_CONFIG, the same output" ) or diag( $diff );
}

{
    my $name = 'T-datagen-27-cpc-silent';
    my $r = run_ok( $name, game( 1 ) );
    ok( !has_feature( $r, 'AUDIO_SFX_BACKEND_CPC_SOUND' ), "$name: no AUDIO_SFX_BACKEND_CPC_SOUND" );
}

{
    my $name = 'T-datagen-27-cpc6128';
    my @fx = map { lc } cpc_sound_effects();
    my %index = map { $fx[ $_ ] => $_ } 0 .. $#fx;
    my $expected6128 = sub {
        my %fx = @_;
        return [ map { sprintf( "#define SOUND_%s ( (void *) %d )\t// %s", $_, $index{ $fx{ $_ } }, uc( $fx{ $_ } ) ) } sort keys %fx ];
    };
    my $r = run_ok( $name, game( 'cpc6128', @sound_lines ), platform => 'cpc6128' );
    is_deeply( sound_lines( $r ), $expected6128->( %default ), "$name: each event is the index of its effect, no extern" );
    ok( has_feature( $r, 'AUDIO_SFX_BACKEND_CPC_SOUND' ), "$name: features.h defines AUDIO_SFX_BACKEND_CPC_SOUND" );
    my $m = run_ok( "$name (CPC_SOUND_MAP)", game( 'cpc6128', @sound_lines, 'CPC_SOUND_MAP a_shot=boom H_SELECT=Alarm' ), platform => 'cpc6128' );
    is_deeply( sound_lines( $m ), $expected6128->( %default, A_SHOT => 'boom', H_SELECT => 'alarm' ),
        "$name: CPC_SOUND_MAP changes those events only" );
    my $s = run_ok( "$name (no SOUND)", game( 'cpc6128' ), platform => 'cpc6128' );
    ok( !has_feature( $s, 'AUDIO_SFX_BACKEND_CPC_SOUND' ), "$name: no AUDIO_SFX_BACKEND_CPC_SOUND without SOUND" );
}

{
    my $name = 'T-datagen-27-zx';
    my $zx = run_ok( "$name (no CPC_SOUND_MAP)", game( 0, @sound_lines ) );
    my $map = run_ok( "$name (CPC_SOUND_MAP)", game( 0, @sound_lines, 'CPC_SOUND_MAP A_SHOT=BOOM' ) );
    my $diff = gen_diff( $zx->{gen}, $map->{gen} );
    ok( !defined( $diff ), "$name: same output as no CPC_SOUND_MAP" ) or diag( $diff );
    ok( scalar( grep { $_ eq '#define SOUND_A_SHOT BEEPFX_SHOT_2' } @{ sound_lines( $zx ) } ),
        "$name: the ZX define is the SOUND value" );
}

{
    my $r = run_datagen( game( 1, @sound_lines, 'CPC_SOUND_MAP A_SHOT=PEW' ) );
    isnt( $r->{status}, 0, 'T-datagen-27-bad-effect: an unknown effect fails' );
    like( $r->{err}, qr{CPC_SOUND_MAP: A_SHOT=PEW: unknown effect, valid effects are SHOT HIT BOOM JUMP ITEM BEEP NOPE ALARM},
        'T-datagen-27-bad-effect: message names the valid effects' );
}

{
    my $r = run_datagen( game( 1, @sound_lines, 'CPC_SOUND_MAP NO_SUCH_EVENT=SHOT' ) );
    isnt( $r->{status}, 0, 'T-datagen-27-bad-event: an event without SOUND fails' );
    like( $r->{err}, qr{CPC_SOUND_MAP: event NO_SUCH_EVENT has no SOUND}, 'T-datagen-27-bad-event: message names the event' );
}

{
    my $src = slurp( "$FindBin::Bin/../../engine/src/audio_cpc_ay_sfx.c" );
    my @engine = sort map { uc } ( $src =~ /^const uint8_t audio_cpc_sfx_(\w+)\[/mg );
    is_deeply( \@engine, [ sort( cpc_sound_effects() ) ], 'T-datagen-27-engine: datagen and the engine know the same effects' );
    my ( $table ) = ( $src =~ /audio_cpc_sfx_table\[\]\s*=\s*\{(.*?)\}/s );
    my @order = map { uc } ( ( $table // '' ) =~ /audio_cpc_sfx_(\w+)/g );
    is_deeply( \@order, [ cpc_sound_effects() ], 'T-datagen-27-engine: the bank 4 table lists the effects in datagen\'s order' );
}

done_testing();
