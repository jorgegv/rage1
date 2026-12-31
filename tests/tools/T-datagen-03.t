#!/usr/bin/env perl
# T-datagen-03: flow CHECK/ACTION names (doc/testing/TEST-PLAN.md §5.1)
#
# One rule on the base fixture's screen uses every CHECK (28) and every DO
# action (29) documented in doc/design/DATAGEN.md (FLOWGEN) plus GAME_EVENT_HAPPENED,
# but CPC_SET_INK (CPC only, below).
# Each name must produce its FLOW_RULE_CHECK_<name> / FLOW_RULE_ACTION_<name>
# feature and its entry, in order, in the rule's check/action table, with the
# argument converted as the engine expects.  Names that datagen resolves
# (hotzone, btile, enemy, screen) refer to the second element of their kind
# (index 1), so an unresolved name (which becomes 0) cannot pass; the
# TRACKER_SELECT_SONG song is the third one (index 2).
#
# Hexadecimal values of the LIVES_*/ENEMIES_* checks, TRACKER_PLAY_FX and the
# WARP_TO_SCREEN hero position must reach the tables as written (D-64, #206).
#
# An unknown CHECK or DO name, in a screen rule or a game events (WHEN
# GAME_EVENT) rule, must be rejected by datagen with the file and line (D-13, fixed by
# #228: datagen accepted it and the C compiler failed later).
#
# WHEN GAME_EVENT (#543): its events are the first check of the rule, joined by
# '|', and with ANY there is none; the rule is in the table of the events, also
# when it is in a patch, and it can be one with a rule of a screen.
#
# TRACKER_SELECT_SONG by NAME gives the index of a song of a patch too, from a
# rule in flow/ or in patches/flow/, both read before patches/game_config/
# (#537); a number and a C name go to the table as they are; without a
# TRACKER it is an error.
#
# CPC_SET_INK (#433, #441) on a CPC 6128: its table entries and feature; its
# PEN must be one of the CPC_MODE's pens, or BORDER, which fails with the
# file and line otherwise; on ZX it generates nothing: no feature, no table
# entry, and a rule left without actions has none (.actions NULL).
#
# The functions of CALL_CUSTOM_FUNCTION always have a uint8_t argument in their
# game_data.h declarations, also without PARAM (#538: a DO without PARAM did not
# compile).

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file write_file slurp features gen_files );
use Test::More;

my @checks = (
    [ 'GAME_FLAG_IS_SET F_GAME_GOT_ALL_ITEMS',	'.data.flag_state.flag = F_GAME_GOT_ALL_ITEMS' ],
    [ 'GAME_FLAG_IS_RESET 0x04',		'.data.flag_state.flag = 0x04' ],
    [ 'LOOP_FLAG_IS_SET 0x08',			'.data.flag_state.flag = 0x08' ],
    [ 'LOOP_FLAG_IS_RESET 0x10',		'.data.flag_state.flag = 0x10' ],
    [ 'USER_FLAG_IS_SET 0x20',			'.data.flag_state.flag = 0x20' ],
    [ 'USER_FLAG_IS_RESET 0x40',		'.data.flag_state.flag = 0x40' ],
    [ 'ITEM_IS_OWNED 0x0001',			'.data.item.item_id = 0x0001' ],
    [ 'ITEM_IS_NOT_OWNED 0x0002',		'.data.item.item_id = 0x0002' ],
    [ 'LIVES_EQUAL 1',				'.data.lives.count = 1' ],
    [ 'LIVES_MORE_THAN 2',			'.data.lives.count = 2' ],
    [ 'LIVES_LESS_THAN 3',			'.data.lives.count = 3' ],
    [ 'ENEMIES_ALIVE_EQUAL 4',			'.data.enemies.count = 4' ],
    [ 'ENEMIES_ALIVE_MORE_THAN 5',		'.data.enemies.count = 5' ],
    [ 'ENEMIES_ALIVE_LESS_THAN 6',		'.data.enemies.count = 6' ],
    [ 'ENEMIES_KILLED_EQUAL 7',			'.data.enemies.count = 7' ],
    [ 'ENEMIES_KILLED_MORE_THAN 8',		'.data.enemies.count = 8' ],
    [ 'ENEMIES_KILLED_LESS_THAN 9',		'.data.enemies.count = 9' ],
    [ 'CALL_CUSTOM_FUNCTION NAME=my_check PARAM=11', '.data.custom = { .function_id = 0, .param = 11 }' ],
    [ 'HERO_OVER_HOTZONE Target',		'.data.hotzone.num_hotzone = 1' ],
    [ 'SCREEN_FLAG_IS_SET 0x01',		'.data.flag_state.flag = 0x01' ],
    [ 'SCREEN_FLAG_IS_RESET 0x02',		'.data.flag_state.flag = 0x02' ],
    [ 'FLOW_VAR_EQUAL VAR_ID=1 VALUE=10',	'.data.flow_var = { .var_id = 1, .value = 10 }' ],
    [ 'FLOW_VAR_MORE_THAN VAR_ID=2 VALUE=20',	'.data.flow_var = { .var_id = 2, .value = 20 }' ],
    [ 'FLOW_VAR_LESS_THAN VAR_ID=3 VALUE=30',	'.data.flow_var = { .var_id = 3, .value = 30 }' ],
    [ 'GAME_TIME_EQUAL 12',			'.data.game_time.seconds = 12' ],
    [ 'GAME_TIME_MORE_THAN 13',			'.data.game_time.seconds = 13' ],
    [ 'GAME_TIME_LESS_THAN 14',			'.data.game_time.seconds = 14' ],
    # an event of the game's own (0x40, 0x80): a rule of a screen can see it (#539)
    [ 'GAME_EVENT_HAPPENED 0x40',		'.data.game_event.event = 0x40' ],
);

my @actions = (
    [ 'SET_USER_FLAG 0x01',			'.data.user_flag.flag = 0x01' ],
    [ 'RESET_USER_FLAG 0x02',			'.data.user_flag.flag = 0x02' ],
    [ 'INC_LIVES 2',				'.data.lives.count = 2' ],
    [ 'PLAY_SOUND 5',				'.data.play_sound.sound_id = 5' ],
    [ 'CALL_CUSTOM_FUNCTION NAME=my_action PARAM=7', '.data.custom = { .function_id = 0, .param = 7 }' ],
    [ 'END_OF_GAME',				'.data.unused = 0' ],
    [ 'WARP_TO_SCREEN DEST_SCREEN=Other DEST_HERO_X=40 DEST_HERO_Y=50',
        '.data.warp_to_screen = { .num_screen = 1, .hero_x = 40, .hero_y = 50, .flags = 0 }' ],
    [ 'ENABLE_HOTZONE Target',			'.data.hotzone.num_hotzone = 1' ],
    [ 'DISABLE_HOTZONE Target',			'.data.hotzone.num_hotzone = 1' ],
    [ 'ENABLE_BTILE Gate',			'.data.btile.num_btile = 1' ],
    [ 'DISABLE_BTILE Gate',			'.data.btile.num_btile = 1' ],
    [ 'ADD_TO_INVENTORY 0x0004',		'.data.item.item_id = 0x0004' ],
    [ 'REMOVE_FROM_INVENTORY 0x0008',		'.data.item.item_id = 0x0008' ],
    [ 'SET_SCREEN_FLAG SCREEN=Other FLAG=0x10',	'.data.screen_flag = { .num_screen = 1, .flag = 0x10 }' ],
    [ 'RESET_SCREEN_FLAG SCREEN=Other FLAG=0x20', '.data.screen_flag = { .num_screen = 1, .flag = 0x20 }' ],
    [ 'FLOW_VAR_STORE VAR_ID=4 VALUE=40',	'.data.flow_var = { .var_id = 4, .value = 40 }' ],
    [ 'FLOW_VAR_INC VAR_ID=5',			'.data.flow_var = { .var_id = 5, .value = 0 }' ],
    [ 'FLOW_VAR_ADD VAR_ID=6 VALUE=60',		'.data.flow_var = { .var_id = 6, .value = 60 }' ],
    [ 'FLOW_VAR_DEC VAR_ID=7',			'.data.flow_var = { .var_id = 7, .value = 0 }' ],
    [ 'FLOW_VAR_SUB VAR_ID=8 VALUE=80',		'.data.flow_var = { .var_id = 8, .value = 80 }' ],
    [ 'TRACKER_SELECT_SONG third',		'.data.tracker_song.num_song = 2' ],
    [ 'TRACKER_MUSIC_STOP',			'.data.unused = 0' ],
    [ 'TRACKER_MUSIC_START',			'.data.unused = 0' ],
    [ 'TRACKER_PLAY_FX 3',			'.data.tracker_fx.num_effect = 3' ],
    [ 'HERO_ENABLE_WEAPON',			'.data.unused = 0' ],
    [ 'HERO_DISABLE_WEAPON',			'.data.unused = 0' ],
    [ 'ENABLE_ENEMY Foe',			'.data.enemy.num_enemy = 1' ],
    [ 'DISABLE_ENEMY Foe',			'.data.enemy.num_enemy = 1' ],
);

# base fixture as a 128K game with a tracker and three songs (the TRACKER_*
# actions need one), a second screen and a second hotzone, btile and enemy on
# Main; the rules land in dataset 0
sub flow_game {
    my $tmp = make_game();
    edit_file( $tmp, 'game_config/Game.gdata', qr/^\tZX_TARGET\t48$/m, "\tZX_TARGET\t128" );
    add_lines( $tmp, 'game_config/Game.gdata', 'END_GAME_CONFIG', 'TRACKER TYPE=arkos2',
        map { write_file( $tmp, "music/$_.asm", "_tracker_song_$_:\n" ); "TRACKER_SONG NAME=$_ FILE=game_data/music/$_.asm" } qw( first second third ) );
    my $enemy = 'SPRITE=Hero COLOR=INK_RED MOVEMENT=LINEAR XMIN=8 YMIN=8 XMAX=100 YMAX=8 INITX=8 INITY=8 DX=1 DY=0 SPEED_DELAY=1 ANIMATION_DELAY=2 SEQUENCE_DELAY=1';
    add_lines( $tmp, 'map/Main.gdata', 'END_SCREEN',
        'OBSTACLE NAME=Gate BTILE=Block ROW=8 COL=8 CAN_CHANGE_STATE=1 ACTIVE=1',
        'HOTZONE NAME=First ROW=2 COL=2 WIDTH=1 HEIGHT=1',
        'HOTZONE NAME=Target ROW=10 COL=10 WIDTH=1 HEIGHT=1 ACTIVE=1 CAN_CHANGE_STATE=1',
        "ENEMY NAME=First $enemy", "ENEMY NAME=Foe $enemy" );
    write_file( $tmp, 'map/Other.gdata', join( '', "BEGIN_SCREEN\n", map( { "\t$_\n" }
        'NAME Other', 'DATASET 0', 'HERO STARTUP_XPOS=16 STARTUP_YPOS=16', 'DECORATION NAME=D BTILE=Block ROW=2 COL=2' ), "END_SCREEN\n" ) );
    return $tmp;
}

sub rule_text {
    return join( '', "BEGIN_RULE\n", map( { "\t$_\n" } 'SCREEN Main', 'WHEN GAME_LOOP', @_ ), "END_RULE\n" );
}

{
    my $tmp = flow_game();
    write_file( $tmp, 'flow/Rules.gdata', rule_text( ( map { "CHECK $_->[0]" } @checks ), ( map { "DO $_->[0]" } @actions ) ) );
    my $res = run_datagen( $tmp );
    is( $res->{status}, 0, 'all names: datagen exits 0' ) or diag( $res->{err} );
    my %feat = map { $_ => 1 } @{ features( $res ) };
    my $c = slurp( "$res->{gen}/datasets/dataset_0.src/main.c" );
    my ( $ctab ) = $c =~ /^struct flow_rule_check_s flow_rule_checks_00000\[\d+\] = \{\n(.*?)^\};/ms;
    my ( $atab ) = $c =~ /^struct flow_rule_action_s flow_rule_actions_00000\[\d+\] = \{\n(.*?)^\};/ms;
    my @clines = split( /\n/, $ctab // '' );
    my @alines = split( /\n/, $atab // '' );
    is( scalar @clines, scalar @checks, 'check table has one entry per CHECK' );
    is( scalar @alines, scalar @actions, 'action table has one entry per DO' );
    for my $i ( 0 .. $#checks ) {
        my ( $name ) = $checks[ $i ][0] =~ /^(\w+)/;
        ok( $feat{ "FLOW_RULE_CHECK_$name" }, "CHECK $name: feature FLOW_RULE_CHECK_$name" );
        is( $clines[ $i ], "\t{ .type = RULE_CHECK_$name, $checks[ $i ][1] },", "CHECK $name: table entry" );
    }
    for my $i ( 0 .. $#actions ) {
        my ( $name ) = $actions[ $i ][0] =~ /^(\w+)/;
        ok( $feat{ "FLOW_RULE_ACTION_$name" }, "DO $name: feature FLOW_RULE_ACTION_$name" );
        is( $alines[ $i ], "\t{ .type = RULE_ACTION_$name, $actions[ $i ][1] },", "DO $name: table entry" );
    }
    like( $c, qr/^\t\{ \.num_checks = 28, \.checks = &flow_rule_checks_00000\[0\], \.num_actions = 28, \.actions = &flow_rule_actions_00000\[0\], \},$/m,
        'rule table entry' );
    like( $c, qr/^struct flow_rule_s \*screen_Main_game_loop_rules\[ 1 \] = \{\n\t&all_flow_rules\[ 0 \]\n\};$/m,
        'screen GAME_LOOP rule table points to the rule' );
}

# CALL_CUSTOM_FUNCTION without PARAM (#538)
{
    my $tmp = flow_game();
    write_file( $tmp, 'flow/Rules.gdata', rule_text( 'CHECK CALL_CUSTOM_FUNCTION NAME=my_check', 'DO CALL_CUSTOM_FUNCTION NAME=my_action' ) );
    my $res = run_datagen( $tmp );
    is( $res->{status}, 0, 'CALL_CUSTOM_FUNCTION without PARAM: datagen exits 0' ) or diag( $res->{err} );
    my $h = slurp( "$res->{gen}/game_data.h" );
    like( $h, qr/^uint8_t my_check\( uint8_t param \);$/m, 'CALL_CUSTOM_FUNCTION without PARAM: declaration of the CHECK function' );
    like( $h, qr/^void my_action\( uint8_t param \);$/m, 'CALL_CUSTOM_FUNCTION without PARAM: declaration of the DO function' );
}

# hexadecimal values of the LIVES_*/ENEMIES_* checks, TRACKER_PLAY_FX and the
# WARP_TO_SCREEN hero position are written as given (D-64, #206: a %d format
# compiled them as 0)
{
    my @hex_checks = map { [ "$_->[0] 0x$_->[1]", "$_->[2] = 0x$_->[1]" ] } (
        [ 'LIVES_EQUAL', '03', '.data.lives.count' ],
        [ 'LIVES_MORE_THAN', '0A', '.data.lives.count' ],
        [ 'LIVES_LESS_THAN', '0b', '.data.lives.count' ],
        [ 'ENEMIES_ALIVE_EQUAL', '04', '.data.enemies.count' ],
        [ 'ENEMIES_ALIVE_MORE_THAN', '05', '.data.enemies.count' ],
        [ 'ENEMIES_ALIVE_LESS_THAN', '06', '.data.enemies.count' ],
        [ 'ENEMIES_KILLED_EQUAL', '07', '.data.enemies.count' ],
        [ 'ENEMIES_KILLED_MORE_THAN', '08', '.data.enemies.count' ],
        [ 'ENEMIES_KILLED_LESS_THAN', '09', '.data.enemies.count' ],
    );
    my $tmp = flow_game();
    write_file( $tmp, 'flow/Rules.gdata', rule_text( ( map { "CHECK $_->[0]" } @hex_checks ), 'DO TRACKER_PLAY_FX 0x0C',
        'DO WARP_TO_SCREEN DEST_SCREEN=Other DEST_HERO_X=0x40 DEST_HERO_Y=0x20' ) );
    my $res = run_datagen( $tmp );
    is( $res->{status}, 0, 'hex values: datagen exits 0' ) or diag( $res->{err} );
    unlike( $res->{err}, qr/isn't numeric/, 'hex values: no "isn\'t numeric" warning' );
    my $c = slurp( "$res->{gen}/datasets/dataset_0.src/main.c" );
    my ( $ctab ) = $c =~ /^struct flow_rule_check_s flow_rule_checks_00000\[\d+\] = \{\n(.*?)^\};/ms;
    my ( $atab ) = $c =~ /^struct flow_rule_action_s flow_rule_actions_00000\[\d+\] = \{\n(.*?)^\};/ms;
    my @clines = split( /\n/, $ctab // '' );
    for my $i ( 0 .. $#hex_checks ) {
        my ( $name ) = $hex_checks[ $i ][0] =~ /^(\w+)/;
        is( $clines[ $i ], "\t{ .type = RULE_CHECK_$name, $hex_checks[ $i ][1] },", "CHECK $hex_checks[ $i ][0]: table entry" );
    }
    my @alines = split( /\n/, $atab // '' );
    is( $alines[0], "\t{ .type = RULE_ACTION_TRACKER_PLAY_FX, .data.tracker_fx.num_effect = 0x0C },", 'DO TRACKER_PLAY_FX 0x0C: table entry' );
    is( $alines[1], "\t{ .type = RULE_ACTION_WARP_TO_SCREEN, .data.warp_to_screen = { .num_screen = 1, .hero_x = 0x40, .hero_y = 0x20, .flags = 0 } },",
        'DO WARP_TO_SCREEN DEST_HERO_X=0x40 DEST_HERO_Y=0x20: table entry' );
    is( scalar @alines, 2, 'hex values: action table has two entries' );
}

# the base fixture on a CPC (PLATFORM $platform, the screen Main in
# dataset 0) with GAME_CONFIG lines @lines
sub cpc_game {
    my ( $platform, @lines ) = @_;
    my $tmp = make_game();
    edit_file( $tmp, 'game_config/Game.gdata', qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\t$platform\n\tGFX_BACKEND\tJSP" );
    add_lines( $tmp, 'game_config/Game.gdata', 'END_GAME_CONFIG', @lines ) if @lines;
    return $tmp;
}

# CPC_SET_INK (#433): PEN=BORDER is gate array pen 16; FW= takes a colour
# name of CPC_COLOR_MAP (any case), which becomes the game's CPC_COLOR_MAP
# colour, else the default one, also when the map is in a game_config patch,
# read after the flow rules
{
    my $tmp = cpc_game( 'cpc6128' );
    write_file( $tmp, 'flow/Rules.gdata', rule_text( 'DO CPC_SET_INK PEN=BORDER FW=BRIGHT_RED', 'DO CPC_SET_INK PEN=border FW=0',
        'DO CPC_SET_INK PEN=1 FW=green', 'DO CPC_SET_INK PEN=3 FW=RED', 'DO CPC_SET_INK PEN=2 FW=15' ) );
    write_file( $tmp, 'patches/game_config/Map.gdata', "PATCH_GAME_CONFIG\n\tCPC_COLOR_MAP\tRED=15\nEND_GAME_CONFIG\n" );
    my $res = run_datagen( $tmp, platform => 'cpc6128' );
    is( $res->{status}, 0, 'CPC_SET_INK border and names: datagen exits 0' ) or diag( $res->{err} );
    ok( ( grep { $_ eq 'FLOW_RULE_ACTION_CPC_SET_INK' } @{ features( $res ) } ), 'CPC_SET_INK: feature FLOW_RULE_ACTION_CPC_SET_INK' );
    my $c = slurp( "$res->{gen}/datasets/dataset_0.src/main.c" );
    my ( $atab ) = $c =~ /^struct flow_rule_action_s flow_rule_actions_00000\[\d+\] = \{\n(.*?)^\};/ms;
    my @alines = split( /\n/, $atab // '' );
    my @want = (
        [ 'PEN=BORDER FW=BRIGHT_RED', '{ .pen = 16, .hw_ink = 0x0c }' ],
        [ 'PEN=border FW=0', '{ .pen = 16, .hw_ink = 0x14 }' ],
        [ 'PEN=1 FW=green', '{ .pen = 1, .hw_ink = 0x16 }' ],
        [ 'PEN=3 FW=RED, CPC_COLOR_MAP RED=15 in a patch', '{ .pen = 3, .hw_ink = 0x0e }' ],
        [ 'PEN=2 FW=15', '{ .pen = 2, .hw_ink = 0x0e }' ],
    );
    is( scalar @alines, scalar @want, 'CPC_SET_INK border and names: one entry per DO' );
    for my $i ( 0 .. $#want ) {
        is( $alines[ $i ], "\t{ .type = RULE_ACTION_CPC_SET_INK, .data.cpc_ink = $want[ $i ][1] },", "DO CPC_SET_INK $want[ $i ][0]: table entry" );
    }
}

# CPC_SET_INK's PEN on a CPC (#441): 0..1 in CPC_MODE 1_MONO and 2, 0..3 in
# 1_MONO with a CPC_PALETTE (#514), 1 and 1_IMASK (0..15 in 0 and 0_IMASK, the limit of any PEN), or BORDER;
# one more fails with the file and line, also when CPC_MODE comes in a
# game_config patch, read after the rules
for my $m ( [ '1_MONO', 1 ], [ '1_MONO', 3, 'CPC_PALETTE 0,20,26,6' ], [ '2', 1 ], [ '1', 3 ], [ '1_IMASK', 3 ] ) {
    my ( $mode, $max, @palette ) = @$m;
    my $ok = cpc_game( 'cpc464', "CPC_MODE $mode", @palette );
    write_file( $ok, 'flow/Rules.gdata', rule_text( "DO CPC_SET_INK PEN=$max FW=1", 'DO CPC_SET_INK PEN=BORDER FW=2' ) );
    my $res = run_datagen( $ok );
    is( $res->{status}, 0, "CPC_SET_INK PEN=$max and BORDER in CPC_MODE $mode: datagen exits 0" ) or diag( $res->{err} );
    my $bad = cpc_game( 'cpc464', @palette );
    write_file( $bad, 'flow/Rules.gdata', rule_text( 'DO CPC_SET_INK PEN=BORDER FW=2', 'DO CPC_SET_INK PEN=' . ( $max + 1 ) . ' FW=1' ) );
    write_file( $bad, 'patches/game_config/Mode.gdata', "PATCH_GAME_CONFIG\n\tCPC_MODE\t$mode\nEND_GAME_CONFIG\n" );
    $res = run_datagen( $bad );
    isnt( $res->{status}, 0, "CPC_SET_INK PEN=" . ( $max + 1 ) . " in CPC_MODE $mode: datagen fails" );
    like( $res->{err}, qr{^RULE: \S*flow/Rules\.gdata, line 5: CPC_SET_INK: PEN=@{[ $max + 1 ]}, but CPC_MODE $mode has pens 0\.\.$max \(and BORDER\)$}m,
        "CPC_SET_INK PEN=" . ( $max + 1 ) . " in CPC_MODE $mode: message names the file, the line and the pens" );
}

# CPC_SET_INK on ZX (#441, #433: "nothing on ZX"): no feature, no table
# entry; the rule with another action keeps it, the rule with CPC_SET_INK
# only is left with no actions
{
    my $tmp = make_game();
    write_file( $tmp, 'flow/Rules.gdata', rule_text( 'DO CPC_SET_INK PEN=1 FW=2', 'DO SET_USER_FLAG 0x01' )
        . rule_text( 'CHECK USER_FLAG_IS_SET 0x01', 'DO CPC_SET_INK PEN=BORDER FW=0' ) );
    my $res = run_datagen( $tmp );
    is( $res->{status}, 0, 'CPC_SET_INK on ZX: datagen exits 0' ) or diag( $res->{err} );
    ok( !( grep { $_ eq 'FLOW_RULE_ACTION_CPC_SET_INK' } @{ features( $res ) } ), 'CPC_SET_INK on ZX: no feature FLOW_RULE_ACTION_CPC_SET_INK' );
    my $c = join( '', map { slurp( "$res->{gen}/$_" ) } grep { /\.c$/ } @{ gen_files( $res->{gen} ) } );
    unlike( $c, qr/CPC_SET_INK|cpc_ink/, 'CPC_SET_INK on ZX: no table entry' );
    like( $c, qr/^struct flow_rule_action_s flow_rule_actions_00000\[1\] = \{\n\t\{ \.type = RULE_ACTION_SET_USER_FLAG, \.data\.user_flag\.flag = 0x01 \},\n\};$/m,
        'CPC_SET_INK on ZX: the first rule keeps its SET_USER_FLAG' );
    unlike( $c, qr/flow_rule_actions_00001/, 'CPC_SET_INK on ZX: no action table for the second rule' );
    like( $c, qr/^\t\{ \.num_checks = 1, \.checks = &flow_rule_checks_00001\[0\], \.num_actions = 0, \.actions = NULL, \},$/m,
        'CPC_SET_INK on ZX: the second rule has no actions' );
}

# the rules of the events (#543; T-datagen-04 has GAME_EVENT_HAPPENED in the
# rules of a screen, where it is an error, #539), the last one in a patch.  A
# screen can be called __EVENTS__
{
    my $tmp = make_game();
    my $event_rule = sub { return join( '', "BEGIN_RULE\n", map( { "\t$_\n" } @_ ), "END_RULE\n" ) };
    write_file( $tmp, 'map/Events.gdata', slurp( "$tmp/build/game_data/map/Main.gdata" ) =~ s/^\tNAME\t+Main$/\tNAME\t__EVENTS__/mr );
    write_file( $tmp, 'flow/Rules.gdata', join( '',
        $event_rule->( 'WHEN GAME_EVENT E_HERO_DIED', 'DO SET_USER_FLAG 1' ),
        $event_rule->( "WHEN\tgame_event  E_ITEM_WAS_GRABBED  E_CRUMB_WAS_GRABBED\t0x40", 'DO SET_USER_FLAG 2' ),
        $event_rule->( 'WHEN GAME_EVENT ANY', 'DO SET_USER_FLAG 3' ),
        $event_rule->( 'WHEN GAME_EVENT any', 'CHECK LIVES_EQUAL 1', 'CHECK GAME_EVENT_HAPPENED E_HERO_DIED', 'DO SET_USER_FLAG 4' ),
        $event_rule->( 'CHECK LIVES_EQUAL 1', 'CHECK GAME_EVENT_HAPPENED 3', 'DO SET_USER_FLAG 5', 'WHEN GAME_EVENT E_HERO_WAS_HIT' ),
        $event_rule->( 'SCREEN __EVENTS__', 'WHEN GAME_LOOP', 'DO SET_USER_FLAG 3' ),
    ) );
    write_file( $tmp, 'patches/flow/Rules.gdata', $event_rule->( 'WHEN GAME_EVENT E_BULLET_WAS_SHOT', 'DO SET_USER_FLAG 6' ) );
    my $res = run_datagen( $tmp );
    is( $res->{status}, 0, 'WHEN GAME_EVENT: datagen exits 0' ) or diag( $res->{err} );
    is( $res->{err}, '', 'WHEN GAME_EVENT: no warnings' );
    my $c = slurp( "$res->{gen}/game_data.c" );
    my ( %checks, %flag );
    while ( $c =~ /^struct flow_rule_check_s flow_rule_checks_(\d+)\[\d+\] = \{\n(.*?)^\};/msg ) {
        my ( $n, $table ) = ( $1, $2 );
        $checks{ $n + 0 } = [ $table =~ /RULE_CHECK_(\w+), \.data\.\w+\.\w+ = ([^ ]+) \}/g ];
    }
    $flag{ $1 + 0 } = $2 while $c =~ /flow_rule_actions_(\d+)\[1\] = \{\n\t\{ \.type = RULE_ACTION_SET_USER_FLAG, \.data\.user_flag\.flag = (\d)/g;
    my ( $table ) = $c =~ /^struct flow_rule_s \*game_events_rule_table_rules\[ 6 \] = \{\n(.*?)^\};/ms;
    is_deeply( [ map { [ $flag{ $_ }, @{ $checks{ $_ } // [] } ] } ( $table // '' ) =~ /all_flow_rules\[ (\d+) \]/g ], [
        [ 1, GAME_EVENT_HAPPENED => 'E_HERO_DIED' ],
        [ 2, GAME_EVENT_HAPPENED => 'E_ITEM_WAS_GRABBED|E_CRUMB_WAS_GRABBED|0x40' ],
        [ 3 ],
        [ 4, LIVES_EQUAL => 1, GAME_EVENT_HAPPENED => 'E_HERO_DIED' ],
        [ 5, GAME_EVENT_HAPPENED => 'E_HERO_WAS_HIT', LIVES_EQUAL => 1, GAME_EVENT_HAPPENED => 3 ],
        [ 6, GAME_EVENT_HAPPENED => 'E_BULLET_WAS_SHOT' ],
    ], 'WHEN GAME_EVENT: the rules of the events, and their checks' );
    is( scalar( grep { $_ == 3 } values %flag ), 1, 'WHEN GAME_EVENT ANY: one rule with the same one of a screen' );
    like( $c, qr/^struct flow_rule_s \*screen___EVENTS___game_loop_rules\[ 1 \] = /m, 'the rule of a screen called __EVENTS__ is in the table of the screen' );
}

# unknown names: rejected with file and line (D-13, #228), in a screen rule and
# in a game events rule; the unknown name is on line 4 of the rule file
my @events = ( 'WHEN GAME_EVENT 1', 'CHECK LIVES_EQUAL 1' );
for my $case (
    [ 'screen', 'CHECK', 'NO_SUCH_CHECK', rule_text( 'CHECK NO_SUCH_CHECK 1', 'DO END_OF_GAME' ) ],
    [ 'screen', 'DO', 'NO_SUCH_ACTION', rule_text( 'DO NO_SUCH_ACTION 1' ) ],
    [ 'game events', 'CHECK', 'NO_SUCH_CHECK', join( '', "BEGIN_RULE\n", map( { "\t$_\n" } @events, 'CHECK NO_SUCH_CHECK 1', 'DO END_OF_GAME' ), "END_RULE\n" ) ],
    [ 'game events', 'DO', 'NO_SUCH_ACTION', join( '', "BEGIN_RULE\n", map( { "\t$_\n" } @events, 'DO NO_SUCH_ACTION 1' ), "END_RULE\n" ) ],
) {
    my ( $where, $keyword, $name, $text ) = @$case;
    my $tmp = flow_game();
    write_file( $tmp, 'flow/Rules.gdata', $text );
    my $res = run_datagen( $tmp );
    isnt( $res->{status}, 0, "unknown $keyword name in a $where rule: datagen fails" );
    like( $res->{err}, qr{^RULE: \S*flow/Rules\.gdata, line 4: unknown $keyword name '$name'$}m,
        "unknown $keyword name in a $where rule: message names it, the file and the line" );
    like( $res->{err}, qr/^\*\*\* 1 errors were found in configuration$/m, "unknown $keyword name in a $where rule: one error" );
}

# TRACKER_SELECT_SONG: the songs of the GAME_CONFIG and those of a patch (#537)
{
    my $rule = sub { return join( '', "BEGIN_RULE\n\tSCREEN\tMain\n\tWHEN\tENTER_SCREEN\n", ( map { "\tDO\tTRACKER_SELECT_SONG $_\n" } @_ ), "END_RULE\n" ) };
    my $song = sub { return "TRACKER_SONG NAME=$_[0] FILE=game_data/music/$_[0].asm" };
    my $tmp = make_game();
    write_file( $tmp, "music/$_.asm", "_tracker_song_$_:\n" ) for qw( first second third );
    add_lines( $tmp, 'game_config/Game.gdata', 'END_GAME_CONFIG', 'TRACKER TYPE=arkos2 IN_GAME_SONG=first', $song->( 'first' ) );
    write_file( $tmp, 'patches/game_config/Songs.gdata', join( "\n\t", 'PATCH_GAME_CONFIG', $song->( 'second' ), $song->( 'third' ) ) . "\nEND_GAME_CONFIG\n" );
    write_file( $tmp, 'flow/Songs.gdata', $rule->( 'second', 'first' ) );
    write_file( $tmp, 'patches/flow/Songs.gdata', $rule->( 'third', 1, 'TRACKER_SONG_THIRD', 'TRACKER_IN_GAME_SONG' ) );
    my $r = run_datagen( $tmp );
    is( $r->{status}, 0, 'songs of a patch: datagen exits 0' ) or diag( $r->{err} );
    is( $r->{err}, '', 'songs of a patch: no warnings' );
    is_deeply( [ slurp( "$r->{gen}/game_data.c" ) =~ /\.num_song = (\w+)/g ], [ qw( 1 0 2 1 TRACKER_SONG_THIRD TRACKER_IN_GAME_SONG ) ],
        'songs of a patch: a NAME is its index, also in a patch; a number and a C name stay' );

    # all the songs in the patch, and no IN_GAME_SONG (#538)
    $tmp = make_game();
    write_file( $tmp, 'music/only.asm', "_tracker_song_only:\n" );
    add_lines( $tmp, 'game_config/Game.gdata', 'END_GAME_CONFIG', 'TRACKER TYPE=arkos2' );
    write_file( $tmp, 'patches/game_config/Songs.gdata', "PATCH_GAME_CONFIG\n\t" . $song->( 'only' ) . "\nEND_GAME_CONFIG\n" );
    write_file( $tmp, 'flow/Songs.gdata', $rule->( 'only' ) );
    $r = run_datagen( $tmp );
    is( $r->{status}, 0, 'songs only in a patch: datagen exits 0' ) or diag( $r->{err} );
    like( slurp( "$r->{gen}/game_data.c" ), qr/\.num_song = 0\b/, 'songs only in a patch: the index of the NAME' );

    $tmp = make_game();
    write_file( $tmp, 'flow/Songs.gdata', $rule->( 'first' ) );
    $r = run_datagen( $tmp );
    isnt( $r->{status}, 0, 'TRACKER_SELECT_SONG without a TRACKER: datagen fails' );
    like( $r->{err}, qr/^RULE: .*, line 4: DO TRACKER_SELECT_SONG: it needs a TRACKER in the GAME_CONFIG$/m, 'TRACKER_SELECT_SONG without a TRACKER: the message' );
}

done_testing();
