#!/usr/bin/env perl
# T-datagen-02: feature derivation, table-driven (doc/testing/TEST-PLAN.md §5.1)
#
# Each row adds one keyword/option to the base fixture
# (tests/tools/fixtures/datagen/base) and lists the BUILD_FEATURE_* names it
# adds to, and removes from, the base set; features.h must contain exactly
# that set.  The dependency rules are rows too: CRUMBS removes
# BTILE_2BIT_TYPE_MAP, a 48K target replaces CODESETS with CODESETS_48.  The
# last case checks that a 128K game forced to 48K (-t 48) maps its dataset
# and codeset assets to the home bank. A TRACKER on 48K (an AY add-on, #107)
# gets the ZX AY music backend, and its songs and songs table go to
# generated/banked/common/, which the 48K build links into the main binary.
#
# Every ZX game also gets the platform and backend features (PLATFORM_ZX48/128,
# GFX_BACKEND_SP1/JSP, INPUT_BACKEND_ZX, AUDIO_SFX_BACKEND_ZX_BEEPER; with a
# TRACKER, the AUDIO_MUSIC* and AUDIO_SFX_* ones): they follow the target,
# the sprite engine and the tracker rows.
#
# The hero's COLOR and its BULLET's COLOR (#510) add HERO_SPRITE_COLOR and
# HERO_BULLET_COLOR, and their #defines in game_data.h; none without them,
# and a PATCH_HERO may give them.
#
# A TRACKER_SONG with an ADDRESS (#517, zx128 and cpc6128) adds
# TRACKER_PACKED_SONGS: the song's ZX0 stream instead of the song, its address
# in all_songs[], the table of the streams and the memory they unpack to.
#
# BULLET INITIALLY_ENABLED=1 without a WEAPON_ITEM is the default, a hero that
# shoots from the start (#538: it did not compile).
#
# The default FX_VOLUME is there also when TRACKER comes after TRACKER_SONG or
# TRACKER_FXTABLE (#538), and TRACKER_IN_GAME_SONG only with an IN_GAME_SONG.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file write_file slurp features gen_files );
use Test::More;

my @base = qw( AUDIO_SFX_BACKEND_ZX_BEEPER BTILE_2BIT_TYPE_MAP GAMEAREA_COLOR_FULL GAME_TIME GFX_BACKEND_SP1 INPUT_BACKEND_ZX
    PLATFORM_ZX48 SCREEN_AREA_GAME_AREA SPRITE_ENGINE_SP1 ZX_TARGET_48 );

my $ROOT = "$FindBin::Bin/../..";
my $GC   = 'game_config/Game.gdata';
my $SCR  = 'map/Main.gdata';
my $HERO = 'heroes/Hero.gdata';

sub gc     { my ( $t, @l ) = @_; add_lines( $t, $GC,   'END_GAME_CONFIG', @l ) }
sub screen { my ( $t, @l ) = @_; add_lines( $t, $SCR,  'END_SCREEN',      @l ) }
sub hero   { my ( $t, @l ) = @_; add_lines( $t, $HERO, 'END_HERO',        @l ) }
sub zx128  { edit_file( $_[0], $GC, qr/^\tZX_TARGET\t48$/m, "\tZX_TARGET\t128" ) }
sub rule {
    my ( $t, @lines ) = @_;
    write_file( $t, 'flow/Rule.gdata', join( '', "BEGIN_RULE\n", map( { "\t$_\n" } 'SCREEN Main', 'WHEN GAME_LOOP', @lines ), "END_RULE\n" ) );
}
my $bullet = 'BULLET SPRITE=Hero DX=1 DY=1 DELAY=0 MAX_BULLETS=1 RELOAD_DELAY=1';
my $song   = sub { write_file( $_[0], 'music/song.asm', "_tracker_song_s:\n" ) };
my $fxtable = sub { write_file( $_[0], 'music/fx.asm', "; sound effects stub\nSoundEffects:\n\tdw SoundEffects_Sound1\n" ); 'TRACKER_FXTABLE FILE=game_data/music/fx.asm' };

# [ name, edit sub, added features, removed features, run options ]
my @rows = (
    [ 'base game', sub { }, [], [] ],
    [ 'ZX_TARGET 128', sub { zx128( $_[0] ) }, [ 'ZX_TARGET_128', 'PLATFORM_ZX128' ], [ 'ZX_TARGET_48', 'PLATFORM_ZX48' ] ],
    [ 'ZX_TARGET 128 forced to 48 (-t 48)', sub { zx128( $_[0] ) }, [], [], { target => 48 } ],
    [ 'ZX_TARGET 48 forced to 128 (-t 128)', sub { }, [ 'ZX_TARGET_128', 'PLATFORM_ZX128' ], [ 'ZX_TARGET_48', 'PLATFORM_ZX48' ], { target => 128 } ],
    [ 'SPRITE_ENGINE JSP', sub { gc( $_[0], 'SPRITE_ENGINE JSP' ) }, [ 'SPRITE_ENGINE_JSP', 'GFX_BACKEND_JSP' ], [ 'SPRITE_ENGINE_SP1', 'GFX_BACKEND_SP1' ] ],
    [ 'SPRITE_ENGINE SP1', sub { gc( $_[0], 'SPRITE_ENGINE SP1' ) }, [], [] ],
    [ 'LIVES_AREA', sub { gc( $_[0], 'LIVES_AREA TOP=23 LEFT=1 BOTTOM=23 RIGHT=10' ) }, [ 'SCREEN_AREA_LIVES_AREA' ], [] ],
    [ 'DEBUG_AREA', sub { gc( $_[0], 'DEBUG_AREA TOP=0 LEFT=1 BOTTOM=0 RIGHT=15' ) }, [ 'SCREEN_AREA_DEBUG_AREA' ], [] ],
    [ 'INVENTORY_AREA', sub { gc( $_[0], 'INVENTORY_AREA TOP=23 LEFT=21 BOTTOM=23 RIGHT=30' ) }, [ 'SCREEN_AREA_INVENTORY_AREA' ], [] ],
    [ 'TITLE_AREA', sub { gc( $_[0], 'TITLE_AREA TOP=0 LEFT=10 BOTTOM=0 RIGHT=19' ) }, [ 'SCREEN_AREA_TITLE_AREA' ], [] ],
    [ 'screen TITLE (with TITLE_AREA)',
        sub { gc( $_[0], 'TITLE_AREA TOP=0 LEFT=10 BOTTOM=0 RIGHT=19' ); screen( $_[0], 'TITLE "Hall"' ) },
        [ 'SCREEN_AREA_TITLE_AREA', 'SCREEN_TITLES' ], [] ],
    [ 'screen ITEM (with INVENTORY_AREA)',
        sub { gc( $_[0], 'INVENTORY_AREA TOP=23 LEFT=21 BOTTOM=23 RIGHT=30' ); screen( $_[0], 'ITEM NAME=Key BTILE=Block ROW=8 COL=8' ) },
        [ 'SCREEN_AREA_INVENTORY_AREA', 'INVENTORY', 'HERO_CHECK_TILES_BELOW' ], [] ],
    [ 'screen CRUMB (removes BTILE_2BIT_TYPE_MAP)',
        sub { gc( $_[0], 'CRUMB_TYPE NAME=Pill BTILE=Block' ); screen( $_[0], 'CRUMB NAME=C1 TYPE=Pill ROW=8 COL=8' ) },
        [ 'CRUMBS', 'HERO_CHECK_TILES_BELOW' ], [ 'BTILE_2BIT_TYPE_MAP' ] ],
    [ 'screen HARMFUL', sub { screen( $_[0], 'HARMFUL NAME=Spikes BTILE=Block ROW=8 COL=8' ) },
        [ 'HARMFUL_BTILES', 'HERO_CHECK_TILES_BELOW' ], [] ],
    [ 'screen OBSTACLE', sub { screen( $_[0], 'OBSTACLE NAME=Wall BTILE=Block ROW=8 COL=8' ) }, [], [] ],
    [ 'screen HOTZONE', sub { screen( $_[0], 'HOTZONE NAME=Zone ROW=8 COL=8 WIDTH=1 HEIGHT=1' ) }, [], [] ],
    [ 'animated btile',
        sub { add_lines( $_[0], 'btiles/Block.gdata', 'END_BTILE', 'SEQUENCE NAME=Still FRAMES=0' );
              screen( $_[0], 'DECORATION NAME=Anim BTILE=Block ROW=8 COL=8 ANIMATION_DELAY=2 SEQUENCE_DELAY=2 SEQUENCE=Still' ) },
        [ 'ANIMATED_BTILES' ], [] ],
    [ 'hero DAMAGE_MODE', sub { hero( $_[0], 'DAMAGE_MODE HEALTH_MAX=3' ) }, [ 'HERO_ADVANCED_DAMAGE_MODE' ], [] ],
    [ 'hero DAMAGE_MODE HEALTH_DISPLAY_FUNCTION', sub { hero( $_[0], 'DAMAGE_MODE HEALTH_MAX=3 HEALTH_DISPLAY_FUNCTION=show' ) },
        [ 'HERO_ADVANCED_DAMAGE_MODE', 'HERO_ADVANCED_DAMAGE_MODE_USE_HEALTH_DISPLAY_FUNCTION' ], [] ],
    [ 'hero BULLET', sub { hero( $_[0], $bullet ) }, [ 'HERO_HAS_WEAPON', 'HERO_WEAPON_ALWAYS_ENABLED' ], [] ],
    [ 'hero BULLET AUTOFIRE=1', sub { hero( $_[0], "$bullet AUTOFIRE=1" ) },
        [ 'HERO_HAS_WEAPON', 'HERO_WEAPON_ALWAYS_ENABLED', 'HERO_WEAPON_AUTOFIRE' ], [] ],
    [ 'hero BULLET INITIALLY_ENABLED=1 (#538: as BULLET)', sub { hero( $_[0], "$bullet INITIALLY_ENABLED=1" ) },
        [ 'HERO_HAS_WEAPON', 'HERO_WEAPON_ALWAYS_ENABLED' ], [] ],
    ( map { my $enabled = $_;
        [ "hero BULLET INITIALLY_ENABLED=$enabled WEAPON_ITEM (with INVENTORY_AREA)",
        sub { gc( $_[0], 'INVENTORY_AREA TOP=23 LEFT=21 BOTTOM=23 RIGHT=30' ); screen( $_[0], 'ITEM NAME=Gun BTILE=Block ROW=8 COL=8' );
              hero( $_[0], "$bullet INITIALLY_ENABLED=$enabled WEAPON_ITEM=Gun" ) },
        [ 'HERO_HAS_WEAPON', 'INVENTORY', 'SCREEN_AREA_INVENTORY_AREA', 'HERO_CHECK_TILES_BELOW' ], [] ] } ( 0, 1 ) ),
    [ 'hero COLOR (#510)', sub { hero( $_[0], 'COLOR INK_WHITE' ) }, [ 'HERO_SPRITE_COLOR' ], [] ],
    [ 'hero BULLET COLOR (#510)', sub { hero( $_[0], "$bullet COLOR=INK_RED" ) },
        [ 'HERO_HAS_WEAPON', 'HERO_WEAPON_ALWAYS_ENABLED', 'HERO_BULLET_COLOR' ], [] ],
    [ 'LOADING_SCREEN', sub { gc( $_[0], 'LOADING_SCREEN SCR=game_data/x.scr' ) }, [ 'LOADING_SCREEN' ], [] ],
    [ 'LOADING_SCREEN WAIT_ANY_KEY=1', sub { gc( $_[0], 'LOADING_SCREEN PNG=game_data/x.png WAIT_ANY_KEY=1' ) },
        [ 'LOADING_SCREEN', 'LOADING_SCREEN_WAIT_ANY_KEY' ], [] ],
    [ 'LOADING_SCREEN WAIT_ANY_KEY=0', sub { gc( $_[0], 'LOADING_SCREEN SCR=game_data/x.scr WAIT_ANY_KEY=0' ) }, [ 'LOADING_SCREEN' ], [] ],
    [ 'CUSTOM_CHARSET', sub { write_file( $_[0], 'font.ch8', "\0" x 768 ); gc( $_[0], 'CUSTOM_CHARSET FILE=game_data/font.ch8' ) },
        [ 'CUSTOM_CHARSET' ], [] ],
    [ 'CUSTOM_STATE_DATA', sub { gc( $_[0], 'CUSTOM_STATE_DATA SIZE=4' ) }, [ 'CUSTOM_STATE_DATA' ], [] ],
    [ 'SINGLE_USE_BLOB', sub { gc( $_[0], 'SINGLE_USE_BLOB NAME=s1 LOAD_ADDRESS=0xC000' ) }, [ 'SINGLE_USE_BLOB' ], [] ],
    [ 'BINARY_DATA', sub { write_file( $_[0], 'b.dat', 'abcd' ); gc( $_[0], 'BINARY_DATA FILE=game_data/b.dat SYMBOL=b' ) }, [], [] ],
    [ 'SOUND', sub { gc( $_[0], 'SOUND ENEMY_KILLED=1' ) }, [], [] ],
    [ 'COLOR MODE=MONO', sub { gc( $_[0], 'COLOR MODE=MONO GAMEAREA_ATTR=INK_WHITE' ) }, [ 'GAMEAREA_COLOR_MONO' ], [ 'GAMEAREA_COLOR_FULL' ] ],
    [ 'COLOR MODE=FULL', sub { gc( $_[0], 'COLOR MODE=FULL' ) }, [], [] ],
    [ 'TRACKER arkos2 (128K)',
        sub { zx128( $_[0] ); $song->( $_[0] ); gc( $_[0], 'TRACKER TYPE=arkos2', 'TRACKER_SONG NAME=s FILE=game_data/music/song.asm' ) },
        [ 'ZX_TARGET_128', 'PLATFORM_ZX128', 'TRACKER', 'TRACKER_ARKOS2',
            'AUDIO_MUSIC', 'AUDIO_MUSIC_ARKOS2', 'AUDIO_MUSIC_BACKEND_ZX_AY' ], [ 'ZX_TARGET_48', 'PLATFORM_ZX48' ] ],
    [ 'TRACKER arkos2 FX_CHANNEL (128K)',
        sub { zx128( $_[0] ); $song->( $_[0] ); gc( $_[0], 'TRACKER TYPE=arkos2 FX_CHANNEL=2', 'TRACKER_SONG NAME=s FILE=game_data/music/song.asm', $fxtable->( $_[0] ) ) },
        [ 'ZX_TARGET_128', 'PLATFORM_ZX128', 'TRACKER', 'TRACKER_ARKOS2', 'TRACKER_SOUNDFX',
            'AUDIO_MUSIC', 'AUDIO_MUSIC_ARKOS2', 'AUDIO_MUSIC_BACKEND_ZX_AY', 'AUDIO_SFX_TRACKER', 'AUDIO_SFX_BACKEND_ZX_AY' ], [ 'ZX_TARGET_48', 'PLATFORM_ZX48' ] ],
    [ 'TRACKER vortex2 (128K)',
        sub { zx128( $_[0] ); write_file( $_[0], 'music/song.pt3', 'PT3' );
              gc( $_[0], 'TRACKER TYPE=vortex2', 'TRACKER_SONG NAME=s FILE=game_data/music/song.pt3' ) },
        [ 'ZX_TARGET_128', 'PLATFORM_ZX128', 'TRACKER', 'TRACKER_VORTEX2',
            'AUDIO_MUSIC', 'AUDIO_MUSIC_VORTEX2', 'AUDIO_MUSIC_BACKEND_ZX_AY' ], [ 'ZX_TARGET_48', 'PLATFORM_ZX48' ] ],
    [ 'TRACKER arkos2 FX_CHANNEL (48K, #107)',
        sub { $song->( $_[0] ); gc( $_[0], 'TRACKER TYPE=arkos2 FX_CHANNEL=2', 'TRACKER_SONG NAME=s FILE=game_data/music/song.asm', $fxtable->( $_[0] ) ) },
        [ 'TRACKER', 'TRACKER_ARKOS2', 'TRACKER_SOUNDFX',
            'AUDIO_MUSIC', 'AUDIO_MUSIC_ARKOS2', 'AUDIO_MUSIC_BACKEND_ZX_AY', 'AUDIO_SFX_TRACKER', 'AUDIO_SFX_BACKEND_ZX_AY' ], [] ],
    [ 'TRACKER vortex2 (48K, #107)',
        sub { write_file( $_[0], 'music/song.pt3', 'PT3' );
              gc( $_[0], 'TRACKER TYPE=vortex2', 'TRACKER_SONG NAME=s FILE=game_data/music/song.pt3' ) },
        [ 'TRACKER', 'TRACKER_VORTEX2', 'AUDIO_MUSIC', 'AUDIO_MUSIC_VORTEX2', 'AUDIO_MUSIC_BACKEND_ZX_AY' ], [] ],
    [ 'GAME_FUNCTION in home (128K)', sub { zx128( $_[0] ); gc( $_[0], 'GAME_FUNCTION TYPE=MENU NAME=menu' ) },
        [ 'ZX_TARGET_128', 'PLATFORM_ZX128' ], [ 'ZX_TARGET_48', 'PLATFORM_ZX48' ] ],
    [ 'GAME_FUNCTION CODESET=0 (128K)', sub { zx128( $_[0] ); gc( $_[0], 'GAME_FUNCTION TYPE=MENU NAME=menu CODESET=0' ) },
        [ 'ZX_TARGET_128', 'PLATFORM_ZX128', 'CODESETS' ], [ 'ZX_TARGET_48', 'PLATFORM_ZX48' ] ],
    [ 'GAME_FUNCTION CODESET=0 (48K: CODESETS_48, no CODESETS)', sub { gc( $_[0], 'GAME_FUNCTION TYPE=MENU NAME=menu CODESET=0' ) },
        [ 'CODESETS_48' ], [] ],
    [ 'GAME_FUNCTION CODESET=0 (128K forced to 48: CODESETS_48, no CODESETS)',
        sub { zx128( $_[0] ); gc( $_[0], 'GAME_FUNCTION TYPE=MENU NAME=menu CODESET=0' ) }, [ 'CODESETS_48' ], [], { target => 48 } ],
    [ 'flow FLOW_VAR check and action', sub { rule( $_[0], 'CHECK FLOW_VAR_EQUAL VAR_ID=1 VALUE=2', 'DO FLOW_VAR_STORE VAR_ID=1 VALUE=3' ) },
        [ 'FLOW_VARS', 'FLOW_RULE_CHECK_FLOW_VAR_EQUAL', 'FLOW_RULE_ACTION_FLOW_VAR_STORE' ], [] ],
    [ 'flow GAME_TIME check', sub { rule( $_[0], 'CHECK GAME_TIME_MORE_THAN 10', 'DO END_OF_GAME' ) },
        [ 'FLOW_RULE_CHECK_GAME_TIME_MORE_THAN', 'FLOW_RULE_ACTION_END_OF_GAME' ], [] ],
);

for my $row ( @rows ) {
    my ( $name, $edit, $add, $remove, $opt ) = @$row;
    my $tmp = make_game();
    $edit->( $tmp );
    my $res = run_datagen( $tmp, %{ $opt // {} } );
    is( $res->{status}, 0, "$name: datagen exits 0" ) or do { diag( $res->{err} ); next };
    my %want = map { $_ => 1 } @base, @$add;
    delete @want{ @$remove };
    is_deeply( features( $res ), [ sort keys %want ], "$name: feature set" );
}

# a 128K game with a second dataset, a codeset function and codeset binary
# data, forced to 48K: everything goes to the home bank
{
    my $tmp = make_game();
    zx128( $tmp );
    write_file( $tmp, 'b.dat', 'abcd' );
    gc( $tmp, 'GAME_FUNCTION TYPE=MENU NAME=menu_fn CODESET=0', 'BINARY_DATA FILE=game_data/b.dat SYMBOL=blob CODESET=0' );
    write_file( $tmp, 'map/Second.gdata', join( '', "BEGIN_SCREEN\n", map( { "\t$_\n" }
        'NAME Second', 'DATASET 1', 'HERO STARTUP_XPOS=16 STARTUP_YPOS=16', 'DECORATION NAME=D BTILE=Block ROW=2 COL=2' ), "END_SCREEN\n" ) );
    my $res = run_datagen( $tmp, target => 48 );
    is( $res->{status}, 0, 'forced 48K: datagen exits 0' ) or diag( $res->{err} );
    # (datagen still writes codesets/codeset_0.src and NUM_CODESETS 1, which
    # the 48K build ignores: CODESETS is not defined and Makefile-48 does not
    # compile codesets)
    is_deeply( [ grep { m{^(datasets|banked)/} } @{ gen_files( $res->{gen} ) } ], [], 'forced 48K: no dataset or banked sources' );
    my $h = slurp( "$res->{gen}/game_data.h" );
    my $c = slurp( "$res->{gen}/game_data.c" );
    like( $h, qr/^#define CALL_CODESET_FUNCTION_MENU_FN\(\)\s+\(menu_fn\(\)\)$/m, 'forced 48K: codeset function called directly' );
    # the codeset code's assets structure is home data pointing at the home
    # data, with no function table (#289)
    like( $h, qr/^extern struct codeset_assets_s all_codeset_assets;$/m, 'forced 48K: game_data.h declares all_codeset_assets' );
    like( $c, qr/^struct codeset_assets_s all_codeset_assets = \{\n\t\.game_state\t= &game_state,\n\t\.banked_assets\t= &all_assets_dataset_home,\n\t\.home_assets\t= &all_assets_dataset_home,\n\t\.num_functions\t= 0,\n\t\.functions\t= 0,\n\};$/m,
        'forced 48K: all_codeset_assets in game_data.c points at the home data' );
    like( $c, qr/^uint8_t blob\[ 4 \] = \{\n\t0x61, 0x62, 0x63, 0x64\n\};$/m, 'forced 48K: codeset binary data in game_data.c' );
    like( $c, qr/^struct map_screen_s all_screens\[ 2 \] = \{$/m, 'forced 48K: both screens in the home bank' );
}

# the hero's COLOR and its bullets' (#510): their #defines in game_data.h,
# none without them; also when a PATCH_HERO gives them
{
    my $tmp = make_game();
    hero( $tmp, 'COLOR INK_WHITE', "$bullet COLOR=INK_RED" );
    my $res = run_datagen( $tmp );
    is( $res->{status}, 0, 'hero COLOR: datagen exits 0' ) or diag( $res->{err} );
    my $h = slurp( "$res->{gen}/game_data.h" );
    like( $h, qr/^#define\tHERO_SPRITE_COLOR\t\tINK_WHITE$/m, 'hero COLOR: HERO_SPRITE_COLOR' );
    like( $h, qr/^#define\tBULLET_SPRITE_COLOR\t\tINK_RED$/m, 'hero COLOR: BULLET_SPRITE_COLOR' );

    $tmp = make_game();
    hero( $tmp, $bullet );
    $res = run_datagen( $tmp );
    is( $res->{status}, 0, 'no hero COLOR: datagen exits 0' ) or diag( $res->{err} );
    unlike( slurp( "$res->{gen}/game_data.h" ), qr/_SPRITE_COLOR/, 'no hero COLOR: no HERO_SPRITE_COLOR, no BULLET_SPRITE_COLOR' );

    $tmp = make_game();
    hero( $tmp, $bullet );
    write_file( $tmp, 'patches/heroes/Color.gdata', "PATCH_HERO NAME=Hero\n\tCOLOR\t\tINK_CYAN\n\t$bullet COLOR=INK_GREEN\nEND_HERO\n" );
    $res = run_datagen( $tmp );
    is( $res->{status}, 0, 'PATCH_HERO COLOR: datagen exits 0' ) or diag( $res->{err} );
    is_deeply( [ grep { /_COLOR$/ && !/^GAMEAREA/ } @{ features( $res ) } ], [ 'HERO_BULLET_COLOR', 'HERO_SPRITE_COLOR' ], 'PATCH_HERO COLOR: the features' );
    $h = slurp( "$res->{gen}/game_data.h" );
    like( $h, qr/^#define\tHERO_SPRITE_COLOR\t\tINK_CYAN$/m, 'PATCH_HERO COLOR: HERO_SPRITE_COLOR' );
    like( $h, qr/^#define\tBULLET_SPRITE_COLOR\t\tINK_GREEN$/m, 'PATCH_HERO COLOR: BULLET_SPRITE_COLOR' );
}

# a TRACKER on 48K (#107): the player is resident, so the songs table and the
# songs go to generated/banked/common/ (linked into the 48K main binary), not
# to banked/128
{
    my $tmp = make_game();
    $song->( $tmp );
    gc( $tmp, 'TRACKER TYPE=arkos2', 'TRACKER_SONG NAME=s FILE=game_data/music/song.asm' );
    my $res = run_datagen( $tmp );
    is( $res->{status}, 0, 'TRACKER 48K: datagen exits 0' ) or diag( $res->{err} );
    is_deeply( [ grep { m{^banked/} } @{ gen_files( $res->{gen} ) } ],
        [ 'banked/common/game_data_tracker_zx48.c', 'banked/common/song.asm' ],
        'TRACKER 48K: songs table and song in banked/common, nothing in banked/128' );
    like( slurp( "$res->{gen}/banked/common/game_data_tracker_zx48.c" ), qr/^uint8_t \*all_songs\[ 1 \] = \{\n\t&tracker_song_s\[0\],\n\};$/m,
        'TRACKER 48K: songs table' );

    $tmp = make_game();
    write_file( $tmp, 'music/song.pt3', 'PT3' );
    gc( $tmp, 'TRACKER TYPE=vortex2', 'TRACKER_SONG NAME=s FILE=game_data/music/song.pt3' );
    $res = run_datagen( $tmp );
    is( $res->{status}, 0, 'TRACKER vortex2 48K: datagen exits 0' ) or diag( $res->{err} );
    is_deeply( [ grep { m{^banked/} } @{ gen_files( $res->{gen} ) } ],
        [ 'banked/common/game_data_tracker_zx48.c', 'banked/common/song.pt3', 'banked/common/vortex2_song_tracker_song_s.asm' ],
        'TRACKER vortex2 48K: songs table, song and its asm shim in banked/common' );
}

# FX_CHANNEL without FX_VOLUME gives the default, 16, wherever the TRACKER line
# is (#538), and an FX_VOLUME of an earlier TRACKER line is kept
for my $case ( [ 'first', 16, 'TRACKER', 'SONG', 'FXTABLE' ], [ 'after TRACKER_SONG', 16, 'SONG', 'TRACKER', 'FXTABLE' ],
        [ 'after TRACKER_FXTABLE', 16, 'FXTABLE', 'TRACKER', 'SONG' ], [ 'after one with FX_VOLUME=5', 5, 'VOLUME5', 'TRACKER', 'SONG', 'FXTABLE' ] ) {
    my ( $name, $volume, @order ) = @$case;
    my $tmp = make_game();
    $song->( $tmp );
    my %line = ( TRACKER => 'TRACKER TYPE=arkos2 FX_CHANNEL=2', VOLUME5 => 'TRACKER TYPE=arkos2 FX_CHANNEL=1 FX_VOLUME=5',
        SONG => 'TRACKER_SONG NAME=s FILE=game_data/music/song.asm', FXTABLE => $fxtable->( $tmp ) );
    gc( $tmp, @line{ @order } );
    my $res = run_datagen( $tmp );
    is( $res->{status}, 0, "TRACKER line $name: datagen exits 0" ) or do { diag( $res->{err} ); next };
    my $h = slurp( "$res->{gen}/game_data.h" );
    is_deeply( [ $h =~ /^#define TRACKER_SOUNDFX_VOLUME (\d+)$/mg ], [ $volume ], "TRACKER line $name: FX_VOLUME $volume" );
    unlike( $h, qr/TRACKER_IN_GAME_SONG/, "TRACKER line $name: no IN_GAME_SONG, no TRACKER_IN_GAME_SONG" );
}

# packed songs (#517): the same files on zx128 and cpc6128
for my $platform ( qw( zx128 cpc6128 ) ) {
    # compressible and longer than its stream, as a real song
    my $pt3 = join( '', map { "PT3 line $_ " x 5 } 1 .. 40 );
    my $packed_game = sub {
        my $tmp = make_game();
        zx128( $tmp ) if $platform eq 'zx128';
        edit_file( $tmp, $GC, qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\tcpc6128\n\tGFX_BACKEND\tJSP" ) if $platform eq 'cpc6128';
        write_file( $tmp, 'music/song.pt3', $pt3 );
        gc( $tmp, 'TRACKER TYPE=vortex2 IN_GAME_SONG=a', map { "TRACKER_SONG FILE=game_data/music/song.pt3 NAME=$_" } @_ );
        my $res = run_datagen( $tmp, $platform eq 'cpc6128' ? ( platform => 'cpc6128' ) : () );
        is( $res->{status}, 0, "packed songs, $platform: datagen exits 0" ) or diag( $res->{err} );
        return $res;
    };
    # 'a' and 'd' are not packed, and use the same file as 'b' and 'c'
    my $res = $packed_game->( 'a', 'b ADDRESS=0x1E00', 'c ADDRESS=$1D00', 'd' );
    my $len = length( $pt3 );
    ok( scalar( grep { $_ eq 'TRACKER_PACKED_SONGS' } @{ features( $res ) } ), "packed songs, $platform: the feature" );
    my $dir = "$res->{gen}/banked/128";
    my ( $c ) = grep { /all_songs/ } map { slurp( $_ ) } glob( "$dir/*.c" );
    like( $c, qr/^uint8_t \*all_songs\[ 4 \] = \{\n\t&tracker_song_a\[0\],\n\t\(uint8_t \*\) 0x1E00,\n\t\(uint8_t \*\) 0x1D00,\n\t&tracker_song_d\[0\],\n\};$/m,
        "packed songs, $platform: songs table" );
    like( $c, qr/^uint8_t \*all_packed_songs\[ 4 \] = \{\n\tNULL,\n\t&tracker_song_b\[0\],\n\t&tracker_song_c\[0\],\n\tNULL,\n\};$/m,
        "packed songs, $platform: packed songs table" );
    like( slurp( "$dir/vortex2_song_tracker_song_a.asm" ), qr/^BINARY "song\.pt3"$/m, "packed songs, $platform: song a is the file" );
    like( slurp( "$dir/vortex2_song_tracker_song_b.asm" ), qr/^BINARY "song\.pt3\.zx0"$/m, "packed songs, $platform: song b is the ZX0 stream" );
    is( slurp( "$dir/song.pt3" ), $pt3, "packed songs, $platform: the song copied as it is" );
    cmp_ok( -s "$dir/song.pt3.zx0", '<', $len, "packed songs, $platform: the stream is shorter" );
    is( system( "z88dk-dzx0 -f $dir/song.pt3.zx0 $dir/out.pt3 > /dev/null" ), 0, "packed songs, $platform: the stream unpacks" );
    is( slurp( "$dir/out.pt3" ), $pt3, "packed songs, $platform: and gives the song" );
    my $h = slurp( "$res->{gen}/game_data.h" );
    like( $h, qr/^#define TRACKER_PACKED_SONGS_START\t0x1D00$/m, "packed songs, $platform: the lowest address" );
    like( $h, qr/^#define TRACKER_PACKED_SONGS_END\t@{[ sprintf( '0x%04X', 0x1E00 + $len ) ]}$/m, "packed songs, $platform: the highest end" );

    # none without ADDRESS
    $res = $packed_game->( 'a', 'b' );
    ok( !( grep { $_ eq 'TRACKER_PACKED_SONGS' } @{ features( $res ) } ), "no packed songs, $platform: no feature" );
    unlike( join( '', map { slurp( $_ ) } glob( "$res->{gen}/banked/128/*.c $res->{gen}/game_data.h" ) ), qr/PACKED/i, "no packed songs, $platform: no table, no addresses" );
    is_deeply( [ glob( "$res->{gen}/banked/128/*.zx0" ) ], [], "no packed songs, $platform: no ZX0 stream" );

    # the build stops if a packed song is not whole inside the dataset buffer
    # (#error in audio_zx_ay_vortex2.c): zx128 0x5B00 + BUILD_MAX_DATASET_SIZE,
    # cpc6128 0x0100 up to JSP's tables (0x30B3 in 1_MONO, etc/rage1-config.yml)
    my ( $max ) = $h =~ /^#define\s+BUILD_MAX_DATASET_SIZE\s+(\d+)$/m;
    my ( $base, $limit, @flags ) = $platform eq 'zx128' ? ( 0x5B00, 0x5B00 + $max, '+zx', '-clib=sdcc_iy' ) :
        ( 0x0100, 0x30B3, '+cpc', '-DBANKED_DATASET_BASE_ADDRESS=0x0100', '-DJSP_TARGET_CPC', '-DCPC_MODE1_MONO', '-DJSP_CELL_MODEL_PIXEL', '-DJSP_CPC_SCREEN_BASE=0x4000' );
    for my $case ( [ $base, '' ], [ $base - 1, 'below' ], [ $limit - $len, '' ], [ $limit - $len + 1, 'above' ] ) {
        my ( $address, $error ) = @$case;
        my $name = sprintf( "packed songs, %s: song at 0x%04X..0x%04X %s", $platform, $address, $address + $len, $error ? "is refused, $error the buffer" : 'is accepted' );
        $res = $packed_game->( 'a', "b ADDRESS=$address" );
        my $out = `cd $ROOT && LANG=C zcc @flags -compiler=sdcc -E -D_BANKED_CODE_BUILD -I$res->{gen} -Iengine/include -Iexternal/jsp/include engine/banked_code/audio/audio_zx_ay_vortex2.c -o $res->{gen}/song.i 2>&1`;
        if ( $error ) {
            isnt( $?, 0, $name );
            like( $out, qr/TRACKER_SONG: a packed song \w+ $error the dataset buffer/, "$name: the message" );
        } else {
            is( $?, 0, $name ) or diag( $out );
        }
    }
}

done_testing();
