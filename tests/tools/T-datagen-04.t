#!/usr/bin/env perl
# T-datagen-04: negative tests, one or more per error class (doc/testing/TEST-PLAN.md §5.1)
#
# Each case breaks the base fixture (tests/tools/fixtures/datagen/base) in one
# way.  datagen must exit non-zero with a message naming the offending object;
# where datagen reports the file and line today (parse errors and most
# GAME_CONFIG option checks), the message must name them too.  Semantic and
# consistency errors that name neither today are not required to.
#
# No known defect is open here: D-26 (more than 16 items) was fixed by #241,
# D-34 (BINARY_DATA CODESET not validated) by #249.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file write_file slurp );
use GD;
use Test::More;

my $GC   = 'game_config/Game.gdata';
my $SCR  = 'map/Main.gdata';
my $HERO = 'heroes/Hero.gdata';

# lines added before END_GAME_CONFIG land on line 7 of Game.gdata, lines added
# before END_SCREEN on line 6 of Main.gdata (see the base fixture)
sub gc     { my ( $t, @l ) = @_; add_lines( $t, $GC,   'END_GAME_CONFIG', @l ) }
sub screen { my ( $t, @l ) = @_; add_lines( $t, $SCR,  'END_SCREEN',      @l ) }
sub hero   { my ( $t, @l ) = @_; add_lines( $t, $HERO, 'END_HERO',        @l ) }
sub zx128  { edit_file( $_[0], $GC, qr/^\tZX_TARGET\t48$/m, "\tZX_TARGET\t128" ) }
sub inventory { gc( $_[0], 'INVENTORY_AREA TOP=23 LEFT=21 BOTTOM=23 RIGHT=30' ) }
sub rule {
    my ( $t, @lines ) = @_;
    write_file( $t, 'flow/Rule.gdata', join( '', "BEGIN_RULE\n", map( { "\t$_\n" } @lines ), "END_RULE\n" ) );
}
sub song { write_file( $_[0], 'music/s.asm', "; song stub\n" ); 'TRACKER_SONG NAME=s FILE=game_data/music/s.asm' }
# Vortex 2 songs with these arguments; the IN_GAME_SONG is 's'
sub pt3 {
    my ( $t, @songs ) = @_;
    write_file( $t, 'music/s.pt3', 'PT3 song ' x 20 );
    gc( $t, 'TRACKER TYPE=vortex2 IN_GAME_SONG=s', map { "TRACKER_SONG FILE=game_data/music/s.pt3 NAME=$_" } @songs );
}
sub copy_of {	# copy_of( $tmp, $file, $new ): a second file with the same contents
    my ( $t, $file, $new ) = @_;
    system( 'cp', "$t/build/game_data/$file", "$t/build/game_data/$new" ) == 0 or die "cp $file\n";
}
my $enemy  = 'COLOR=INK_RED MOVEMENT=LINEAR XMIN=8 YMIN=8 XMAX=100 YMAX=8 INITX=8 INITY=8 DX=1 DY=0 SPEED_DELAY=1 ANIMATION_DELAY=2 SEQUENCE_DELAY=1';
my $bullet = 'BULLET DX=1 DY=1 DELAY=0 MAX_BULLETS=1 RELOAD_DELAY=1';
my $items  = sub { my ( $t, $n ) = @_; inventory( $t ); screen( $t, map { "ITEM NAME=I$_ BTILE=Block ROW=$_ COL=10" } 1 .. $n ) };
# #501: $n DECORATIONs after the base fixture's Deco (btile 0), so the next
# btile of the screen is number $n + 1; an animated one, or one an
# ENABLE_BTILE / DISABLE_BTILE names, must be among the first 256 (8-bit index)
sub fill { my $n = shift; map { sprintf( 'DECORATION NAME=F%d BTILE=Block ROW=%d COL=%d', $_, 8 + int( $_ / 30 ), 1 + $_ % 30 ) } 0 .. $n - 1 }
my $anim = sub {
    my ( $t, $n ) = @_;
    add_lines( $t, 'btiles/Block.gdata', 'END_BTILE', 'SEQUENCE NAME=Still FRAMES=0' );
    screen( $t, fill( $n ), 'DECORATION NAME=Anim BTILE=Block ROW=20 COL=1 ANIMATION_DELAY=2 SEQUENCE_DELAY=2 SEQUENCE=Still', 'DECORATION NAME=Last BTILE=Block ROW=20 COL=2' );
};
my $gate = sub {
    my ( $t, $n, $action ) = @_;
    screen( $t, fill( $n ), 'DECORATION NAME=Gate BTILE=Block ROW=20 COL=1 ACTIVE=0 CAN_CHANGE_STATE=1', 'DECORATION NAME=Last BTILE=Block ROW=20 COL=2' );
    rule( $t, 'SCREEN Main', 'WHEN GAME_LOOP', "DO $action Gate" );
};
# #504: a screen with $n asset states: the screen's own (0), an ENEMY, a
# HOTZONE and $n - 3 DECORATIONs with CAN_CHANGE_STATE=1; the state index
# is a uint8_t and 0xFF is ASSET_NO_STATE, so at most 255 (0..254)
my $states = sub {
    my ( $t, $n ) = @_;
    screen( $t, "ENEMY NAME=E SPRITE=Hero $enemy", 'HOTZONE NAME=H ROW=2 COL=2 WIDTH=1 HEIGHT=1 ACTIVE=0 CAN_CHANGE_STATE=1',
        map { sprintf( 'DECORATION NAME=S%d BTILE=Block ROW=%d COL=%d ACTIVE=0 CAN_CHANGE_STATE=1', $_, 8 + int( $_ / 30 ), 1 + $_ % 30 ) } 0 .. $n - 4 );
};
my $states_msg = qr/^Screen 'Main': 256 asset states, the maximum is 255:/m;

# [ case, edit, message regex, [ file, line ] or undef, TODO reason or undef ]
my @cases = (
    # syntax errors
    [ 'syntax-btile', sub { edit_file( $_[0], 'btiles/Block.gdata', qr/^\tCOLS\t1$/m, "\tCOLZ\t1" ) },
        qr/Syntax error: .*'COLZ\s+1' not recognized \(BTILE section\)/, [ 'btiles/Block.gdata', 4 ] ],
    [ 'syntax-global', sub { write_file( $_[0], 'map/Junk.gdata', "// junk\nGARBAGE\n" ) },
        qr/Syntax error: .*'GARBAGE' not recognized \(global section\)/, [ 'map/Junk.gdata', 2 ] ],
    [ 'syntax-hero', sub { hero( $_[0], 'JUMP 3' ) },
        qr/Syntax error: .*'JUMP 3' not recognized \(HERO section\)/, [ $HERO, 12 ] ],
    [ 'syntax-unterminated-block', sub { write_file( $_[0], 'flow/Rule.gdata', "// rule\nBEGIN_RULE\n\tSCREEN Main\n\tWHEN GAME_LOOP\n\tDO END_OF_GAME\n" ) },
        qr/RULE: .*BEGIN_RULE without END_RULE/, [ 'flow/Rule.gdata', 2 ] ],
    [ 'syntax-unterminated-block-not-last', sub { write_file( $_[0], 'btiles/Open.gdata', "// open\n\nBEGIN_BTILE\n\tNAME\tOpen\n" ) },
        qr/^BTILE: .*BEGIN_BTILE without END_BTILE$/m, [ 'btiles/Open.gdata', 3 ] ],
    # a '\' continuation left pending at the end of a file (#270)
    [ 'syntax-continuation-not-last', sub { write_file( $_[0], 'btiles/Cont.gdata', "// cont\nBEGIN_BTILE \\\n\n" ) },
        qr/^Syntax error: .*'\\' line continuation at the end of the file$/m, [ 'btiles/Cont.gdata', 2 ] ],
    [ 'syntax-continuation-last', sub { write_file( $_[0], 'flow/Rule.gdata', "// rule\nBEGIN_RULE \\\n" ) },
        qr/^Syntax error: .*'\\' line continuation at the end of the file$/m, [ 'flow/Rule.gdata', 2 ] ],

    # undefined references
    [ 'undef-screen-rule', sub { rule( $_[0], 'SCREEN Nope', 'WHEN GAME_LOOP', 'DO END_OF_GAME' ) },
        qr/Screen 'Nope' is not defined/ ],
    [ 'undef-btile-screen', sub { screen( $_[0], 'OBSTACLE NAME=Wall BTILE=Nope ROW=8 COL=8' ) },
        qr/Screen 'Main': undefined btile 'Nope'/ ],
    [ 'undef-btile-item', sub { inventory( $_[0] ); screen( $_[0], 'ITEM NAME=Key BTILE=Nope ROW=8 COL=8' ) },
        qr/undefined btile 'Nope' for item 'Key'/ ],
    [ 'undef-crumb-type', sub { screen( $_[0], 'CRUMB NAME=C1 TYPE=Nope ROW=8 COL=8' ) },
        qr/CRUMB: .*undefined crumb TYPE 'Nope'/, [ $SCR, 6 ] ],
    [ 'undef-sequence-enemy', sub { screen( $_[0], "ENEMY NAME=E1 SPRITE=Hero $enemy SEQUENCE_A=Nope" ) },
        qr/ENEMY E1: sequence specified with SEQUENCE_A is not defined/ ],
    # COLOR is mandatory: without it the C compiler stopped at the enemy's data
    [ 'missing-color-enemy', sub { screen( $_[0], "ENEMY NAME=E1 SPRITE=Hero " . $enemy =~ s/\s*COLOR=\S+//r ) },
        qr/^ENEMY: .*, line 6: missing COLOR argument\. ENEMY needs NAME, SPRITE, COLOR, /m, [ $SCR, 6 ] ],
    [ 'empty-color-enemy', sub { screen( $_[0], "ENEMY NAME=E1 SPRITE=Hero " . $enemy =~ s/COLOR=\S+/COLOR=/r ) },
        qr/^ENEMY: .*, line 6: 'COLOR=' is not ARGUMENT=value/m, [ $SCR, 6 ] ],
    [ 'undef-sprite-hero', sub { edit_file( $_[0], $HERO, qr/^\tSPRITE\t\tHero$/m, "\tSPRITE\t\tNope" ) },
        qr/Hero 'Hero': undefined SPRITE 'Nope'/ ],
    [ 'undef-sprite-enemy', sub { screen( $_[0], "ENEMY NAME=E1 SPRITE=Nope $enemy" ) },
        qr/Screen 'Main': undefined sprite 'Nope' for enemy 'E1'/ ],
    [ 'undef-sprite-enemy-sequence', sub { screen( $_[0], "ENEMY NAME=E1 SPRITE=Nope $enemy SEQUENCE_A=Walk" ) },
        qr/Screen 'Main': undefined sprite 'Nope' for enemy 'E1'/ ],
    [ 'undef-sprite-bullet', sub { hero( $_[0], "$bullet SPRITE=Nope" ) },
        qr/Hero 'Hero': BULLET: undefined SPRITE 'Nope'/ ],
    [ 'undef-sequence-hero', sub { edit_file( $_[0], $HERO, qr/^\tSEQUENCE_UP\tMain$/m, "\tSEQUENCE_UP\tNope" ) },
        qr/Hero 'Hero': SEQUENCE_UP: undefined sequence 'Nope' for sprite 'Hero'/ ],
    [ 'undef-sequence-hero-right', sub { edit_file( $_[0], $HERO, qr/^\tSEQUENCE_RIGHT\tMain$/m, "\tSEQUENCE_RIGHT\tNope" ) },
        qr/Hero 'Hero': SEQUENCE_RIGHT: undefined sequence 'Nope' for sprite 'Hero'/ ],
    [ 'undef-btile-lives', sub { edit_file( $_[0], $HERO, qr/BTILE=Block$/m, 'BTILE=Nope' ) },
        qr/Hero 'Hero': LIVES: undefined BTILE 'Nope'/ ],
    [ 'undef-item-weapon', sub { inventory( $_[0] ); hero( $_[0], "$bullet SPRITE=Hero INITIALLY_ENABLED=0 WEAPON_ITEM=Nope" ) },
        qr/Hero 'Hero': BULLET: undefined WEAPON_ITEM 'Nope'/ ],
    [ 'undef-screen-initial', sub { edit_file( $_[0], $GC, qr/INITIAL=Main/, 'INITIAL=Nope' ) },
        qr/SCREEN: undefined INITIAL screen 'Nope'/ ],
    [ 'undef-screen-warp', sub { rule( $_[0], 'SCREEN Main', 'WHEN GAME_LOOP', 'DO WARP_TO_SCREEN DEST_SCREEN=Nope' ) },
        qr/RULE: .*: DO WARP_TO_SCREEN: undefined DEST_SCREEN 'Nope'/, [ 'flow/Rule.gdata', 4 ] ],
    [ 'undef-hotzone-rule', sub { rule( $_[0], 'SCREEN Main', 'WHEN GAME_LOOP', 'CHECK HERO_OVER_HOTZONE Nope', 'DO END_OF_GAME' ) },
        qr/RULE: .*: CHECK HERO_OVER_HOTZONE: undefined hotzone 'Nope'/, [ 'flow/Rule.gdata', 4 ] ],
    [ 'undef-hotzone-action', sub { rule( $_[0], 'SCREEN Main', 'WHEN GAME_LOOP', 'DO ENABLE_HOTZONE Nope' ) },
        qr/RULE: .*: DO ENABLE_HOTZONE: undefined hotzone 'Nope'/, [ 'flow/Rule.gdata', 4 ] ],
    [ 'undef-btile-action', sub { rule( $_[0], 'SCREEN Main', 'WHEN GAME_LOOP', 'DO DISABLE_BTILE Nope' ) },
        qr/RULE: .*: DO DISABLE_BTILE: undefined btile 'Nope'/, [ 'flow/Rule.gdata', 4 ] ],
    [ 'undef-enemy-action', sub { rule( $_[0], 'SCREEN Main', 'WHEN GAME_LOOP', 'DO DISABLE_ENEMY Nope' ) },
        qr/RULE: .*: DO DISABLE_ENEMY: undefined enemy 'Nope'/, [ 'flow/Rule.gdata', 4 ] ],
    [ 'undef-screen-flag', sub { rule( $_[0], 'SCREEN Main', 'WHEN GAME_LOOP', 'DO SET_SCREEN_FLAG SCREEN=Nope FLAG=0x01' ) },
        qr/RULE: .*: DO SET_SCREEN_FLAG: undefined SCREEN 'Nope'/, [ 'flow/Rule.gdata', 4 ] ],
    [ 'undef-btile-background', sub { screen( $_[0], 'BACKGROUND BTILE=Nope ROW=1 COL=1 WIDTH=4 HEIGHT=4' ) },
        qr/Screen 'Main': undefined BACKGROUND btile 'Nope'/ ],
    [ 'undef-btile-crumb-type', sub { gc( $_[0], 'CRUMB_TYPE NAME=Pill BTILE=Nope' ) },
        qr/CRUMB_TYPE 'Pill': undefined BTILE 'Nope'/ ],

    # duplicate names
    [ 'dup-hero', sub { copy_of( $_[0], $HERO, 'heroes/Hero2.gdata' ) },
        qr/HERO: .*a HERO is already defined/, [ 'heroes/Hero2.gdata', 1 ] ],
    [ 'dup-game-config', sub { copy_of( $_[0], $GC, 'game_config/Game2.gdata' ) },
        qr/GAME_CONFIG: .*a GAME_CONFIG is already defined/, [ 'game_config/Game2.gdata', 1 ] ],
    [ 'dup-sub', sub { gc( $_[0], 'SINGLE_USE_BLOB NAME=s1 LOAD_ADDRESS=0xC000', 'SINGLE_USE_BLOB NAME=s1 LOAD_ADDRESS=0xD000' ) },
        qr/SINGLE_USE_BLOB: s1: duplicate SUB name/ ],
    [ 'dup-btile', sub { copy_of( $_[0], 'btiles/Block.gdata', 'btiles/Block2.gdata' ) },
        qr/BTILE: .*duplicate BTILE name 'Block'/, [ 'btiles/Block2.gdata', 2 ] ],
    [ 'dup-sprite', sub { copy_of( $_[0], 'sprites/Hero.gdata', 'sprites/Hero2.gdata' ) },
        qr/SPRITE: .*duplicate SPRITE name 'Hero'/, [ 'sprites/Hero2.gdata', 2 ] ],
    [ 'dup-screen', sub { copy_of( $_[0], $SCR, 'map/Main2.gdata' ) },
        qr/SCREEN: .*duplicate SCREEN name 'Main'/, [ 'map/Main2.gdata', 2 ] ],
    [ 'dup-item', sub { inventory( $_[0] ); screen( $_[0], 'ITEM NAME=Key BTILE=Block ROW=8 COL=8', 'ITEM NAME=Key BTILE=Block ROW=9 COL=9' ) },
        qr/ITEM: .*duplicate ITEM name 'Key'/, [ $SCR, 7 ] ],
    [ 'dup-crumb-type', sub { gc( $_[0], 'CRUMB_TYPE NAME=Pill BTILE=Block', 'CRUMB_TYPE NAME=Pill BTILE=Block' ) },
        qr/CRUMB_TYPE: .*duplicate CRUMB_TYPE name 'Pill'/, [ $GC, 8 ] ],
    [ 'dup-tracker-song', sub { zx128( $_[0] ); gc( $_[0], 'TRACKER TYPE=arkos2', song( $_[0] ), song( $_[0] ) ) },
        qr/TRACKER_SONG: .*duplicate TRACKER_SONG name 's'/, [ $GC, 9 ] ],

    # out-of-range values
    [ 'range-zx-target', sub { edit_file( $_[0], $GC, qr/^\tZX_TARGET\t48$/m, "\tZX_TARGET\t64" ) },
        qr/ZX_TARGET: .*ZX_TARGET must be either 48 or 128/, [ $GC, 3 ] ],
    [ 'range-sprite-engine', sub { gc( $_[0], 'SPRITE_ENGINE FOO' ) },
        qr/SPRITE_ENGINE: .*must be 'SP1' or 'JSP'/, [ $GC, 7 ] ],
    [ 'range-game-function-codeset', sub { gc( $_[0], 'GAME_FUNCTION TYPE=MENU NAME=menu CODESET=1' ) },
        qr/^CODESET: .*, line 7: invalid CODESET '1', it must be 'home' or in range 0\.\.0$/m, [ $GC, 7 ] ],
    [ 'range-crumb-codeset', sub { gc( $_[0], 'CRUMB_TYPE NAME=Pill BTILE=Block ACTION_FUNCTION=eat CODESET=1' ) },
        qr/^CRUMB_TYPE: .*, line 7: invalid CODESET '1', it must be 'home' or in range 0\.\.0$/m, [ $GC, 7 ] ],
    [ 'range-game-function-type', sub { gc( $_[0], 'GAME_FUNCTION TYPE=BOGUS NAME=f' ) },
        qr/GAME_FUNCTION: .*Invalid game function type: bogus/, [ $GC, 7 ] ],
    # the hero's and its bullets' COLOR: one of the 8 INK_* colours (#510)
    [ 'range-hero-color', sub { hero( $_[0], 'COLOR INK_PURPLE' ) },
        qr/^HERO: .*, line 12: COLOR must be one of INK_BLACK, .*, INK_WHITE, not 'INK_PURPLE'$/m, [ $HERO, 12 ] ],
    [ 'range-bullet-color', sub { hero( $_[0], "$bullet SPRITE=Hero COLOR=RED" ) },
        qr/^HERO: .*, line 12: BULLET COLOR must be one of INK_BLACK, .*, INK_WHITE, not 'RED'$/m, [ $HERO, 12 ] ],
    [ 'range-bullet-color-empty', sub { hero( $_[0], "$bullet SPRITE=Hero COLOR=" ) },
        qr/^BULLET: .*, line 12: 'COLOR=' is not ARGUMENT=value/m, [ $HERO, 12 ] ],
    # crumb actions are declared with CRUMB_TYPE ... ACTION_FUNCTION= (#298)
    [ 'range-game-function-crumb-action', sub { gc( $_[0], 'GAME_FUNCTION TYPE=CRUMB_ACTION NAME=f' ) },
        qr/^GAME_FUNCTION: .*, line 7: TYPE=CRUMB_ACTION is not a game function type, declare a crumb action with CRUMB_TYPE \.\.\. ACTION_FUNCTION=f$/m, [ $GC, 7 ] ],
    [ 'range-fx-channel', sub { zx128( $_[0] ); gc( $_[0], 'TRACKER TYPE=arkos2 FX_CHANNEL=3', song( $_[0] ) ) },
        qr/TRACKER: .*FX_CHANNEL must be a number from 0 to 2, not '3'/, [ $GC, 7 ] ],
    [ 'range-fx-volume', sub { zx128( $_[0] ); gc( $_[0], 'TRACKER TYPE=arkos2 FX_CHANNEL=1 FX_VOLUME=17', song( $_[0] ) ) },
        qr/TRACKER: .*FX_VOLUME must be a number from 0 to 16, not '17'/, [ $GC, 7 ] ],
    [ 'range-tracker-type', sub { zx128( $_[0] ); gc( $_[0], 'TRACKER TYPE=foo', song( $_[0] ) ) },
        qr/^TRACKER: .*, line 7: TYPE must be one of arkos2,vortex2, not 'foo'$/m, [ $GC, 7 ] ],
    [ 'range-color-mode', sub { gc( $_[0], 'COLOR MODE=SEPIA' ) },
        qr/COLOR: parameter MODE must be one of MONO, FULL/ ],
    [ 'range-charset-range', sub { gc( $_[0], 'CUSTOM_CHARSET FILE=game_data/f.ch8 RANGE=a-b' ) },
        qr/CUSTOM_CHARSET: .*RANGE option must be integers MM-NN/, [ $GC, 7 ] ],
    [ 'range-when', sub { rule( $_[0], 'SCREEN Main', 'WHEN NEVER', 'DO END_OF_GAME' ) },
        qr/WHEN must be one of ENTER_SCREEN, EXIT_SCREEN, GAME_LOOP/ ],
    [ 'range-screen-events-name', sub { screen( $_[0] ); edit_file( $_[0], $SCR, qr/^\tNAME\t\tMain$/m, "\tNAME\t\t__EVENTS__" );
          edit_file( $_[0], $GC, qr/INITIAL=Main/, 'INITIAL=__EVENTS__' ) },
        qr/The screen name __EVENTS__ is reserved/ ],
    # CPC_SET_INK (#433): a pen of the gate array, a firmware colour
    [ 'range-cpc-set-ink-pen', sub { rule( $_[0], 'SCREEN Main', 'WHEN GAME_LOOP', 'DO CPC_SET_INK PEN=16 FW=0' ) },
        qr/RULE: .*: DO CPC_SET_INK: PEN must be a pen 0\.\.15 or BORDER \(got '16'\)/, [ 'flow/Rule.gdata', 4 ] ],
    [ 'range-cpc-set-ink-pen-name', sub { rule( $_[0], 'SCREEN Main', 'WHEN GAME_LOOP', 'DO CPC_SET_INK PEN=PAPER FW=0' ) },
        qr/RULE: .*: DO CPC_SET_INK: PEN must be a pen 0\.\.15 or BORDER \(got 'PAPER'\)/, [ 'flow/Rule.gdata', 4 ] ],
    [ 'range-cpc-set-ink-colour-name', sub { rule( $_[0], 'SCREEN Main', 'WHEN GAME_LOOP', 'DO CPC_SET_INK PEN=1 FW=ORANGE' ) },
        qr/RULE: .*: DO CPC_SET_INK: FW must be a CPC firmware colour 0\.\.26 or a colour name \(BLACK, BLUE, RED, MAGENTA, GREEN, CYAN, YELLOW, WHITE, with or without BRIGHT_\) \(got 'ORANGE'\)/, [ 'flow/Rule.gdata', 4 ] ],
    [ 'range-cpc-set-ink-fw', sub { rule( $_[0], 'SCREEN Main', 'WHEN GAME_LOOP', 'DO CPC_SET_INK PEN=1 FW=27' ) },
        qr/RULE: .*: DO CPC_SET_INK: FW must be a CPC firmware colour 0\.\.26 or a colour name .* \(got '27'\)/, [ 'flow/Rule.gdata', 4 ] ],

    # GAME_EVENT_HAPPENED in a rule of a screen (#539): the events are
    # forgotten before those rules run, so it is never true
    [ 'event-game-loop', sub { rule( $_[0], 'SCREEN Main', 'WHEN GAME_LOOP', 'CHECK LIVES_EQUAL 1', 'CHECK GAME_EVENT_HAPPENED E_ENEMY_WAS_HIT', 'DO END_OF_GAME' ) },
        qr/^RULE: .*, line 5: GAME_EVENT_HAPPENED E_ENEMY_WAS_HIT is never true in a rule of a screen \('Main'\): write SCREEN __EVENTS__ .*USER_FLAG_IS_SET/m, [ 'flow/Rule.gdata', 5 ] ],
    [ 'event-enter-screen', sub { rule( $_[0], 'SCREEN Main', 'WHEN ENTER_SCREEN', 'CHECK GAME_EVENT_HAPPENED 0x01', 'DO END_OF_GAME' ) },
        qr/^RULE: .*, line 4: GAME_EVENT_HAPPENED 0x01 is never true in a rule of a screen/m, [ 'flow/Rule.gdata', 4 ] ],
    [ 'event-exit-screen', sub { rule( $_[0], 'SCREEN Main', 'WHEN EXIT_SCREEN', 'CHECK GAME_EVENT_HAPPENED 63', 'DO END_OF_GAME' ) },
        qr/^RULE: .*, line 4: GAME_EVENT_HAPPENED 63 is never true in a rule of a screen/m, [ 'flow/Rule.gdata', 4 ] ],
    [ 'event-before-screen', sub { rule( $_[0], 'CHECK GAME_EVENT_HAPPENED E_HERO_DIED', 'WHEN GAME_LOOP', 'DO END_OF_GAME', 'SCREEN Main' ) },
        qr/^RULE: .*, line 2: GAME_EVENT_HAPPENED E_HERO_DIED is never true in a rule of a screen/m, [ 'flow/Rule.gdata', 2 ] ],
    [ 'event-two-rules', sub { my $r = "BEGIN_RULE\n\tSCREEN Main\n\tWHEN GAME_LOOP\n\tCHECK GAME_EVENT_HAPPENED E_HERO_DIED\n\tDO END_OF_GAME\nEND_RULE\n"; write_file( $_[0], 'flow/Rule.gdata', $r x 2 ) },
        qr/^\*\*\* 2 errors were found in configuration$/m, [ 'flow/Rule.gdata', 10 ] ],

    # missing mandatory values
    [ 'missing-zx-target', sub { edit_file( $_[0], $GC, qr/^\tZX_TARGET\t48\n/m, '' ) },
        qr/Game Config: neither PLATFORM nor ZX_TARGET defined, set PLATFORM to zx48, zx128, cpc464 or cpc6128 \(or ZX_TARGET to 48 or 128\)/ ],
    [ 'missing-btile-rows', sub { edit_file( $_[0], 'btiles/Block.gdata', qr/^\tROWS\t1\n/m, '' ) },
        qr/Btile 'Block' has no ROWS/ ],
    [ 'missing-btile-pixels-count', sub { edit_file( $_[0], 'btiles/Block.gdata', qr/^\tPIXELS\t.*\n/m, '' ) },
        qr/Btile 'Block' should have 8 PIXELS elements/ ],
    [ 'missing-sprite-mask', sub { edit_file( $_[0], 'sprites/Hero.gdata', qr/(^\tMASK\t.*\n)+/m, '' ) },
        qr/Sprite 'Hero' has no MASK/ ],
    [ 'missing-hero-lives', sub { edit_file( $_[0], $HERO, qr/^\tLIVES\t.*\n/m, '' ) },
        qr/Hero has no LIVES/ ],
    [ 'missing-screen-hero', sub { edit_file( $_[0], $SCR, qr/^\tHERO\t.*\n/m, '' ) },
        qr/Screen 'Main' has no Hero/ ],
    [ 'missing-screen-btiles', sub { edit_file( $_[0], $SCR, qr/^\tDECORATION\t.*\n/m, '' ) },
        qr/Screen 'Main' has no Btiles/ ],
    [ 'missing-rule-when', sub { rule( $_[0], 'SCREEN Main', 'DO END_OF_GAME' ) },
        qr/Rule has no WHEN clause/ ],
    [ 'missing-rule-do', sub { rule( $_[0], 'SCREEN Main', 'WHEN GAME_LOOP', 'CHECK LIVES_EQUAL 1' ) },
        qr/At least one DO clause must be specified/ ],
    [ 'missing-custom-function-name', sub { rule( $_[0], 'SCREEN Main', 'WHEN GAME_LOOP', 'DO CALL_CUSTOM_FUNCTION PARAM=1' ) },
        qr/RULE: .*: DO CALL_CUSTOM_FUNCTION: missing NAME argument/, [ 'flow/Rule.gdata', 4 ] ],
    [ 'custom-function-check-and-do', sub { rule( $_[0], 'SCREEN Main', 'WHEN GAME_LOOP', 'CHECK CALL_CUSTOM_FUNCTION NAME=f', 'DO CALL_CUSTOM_FUNCTION NAME=f' ) },
        qr/^CALL_CUSTOM_FUNCTION: function 'f' is used in a CHECK and in a DO/m ],
    [ 'missing-cpc-set-ink-fw', sub { rule( $_[0], 'SCREEN Main', 'WHEN GAME_LOOP', 'DO CPC_SET_INK PEN=1' ) },
        qr/RULE: .*: DO CPC_SET_INK: missing FW argument\. CPC_SET_INK needs PEN, FW$/m, [ 'flow/Rule.gdata', 4 ] ],
    [ 'missing-animated-btile-args', sub { screen( $_[0], 'DECORATION NAME=A BTILE=Block ROW=8 COL=8 ANIMATION_DELAY=2' ) },
        qr/Animated BTILES must define SEQUENCE, ANIMATION_DELAY and SEQUENCE_DELAY/ ],
    [ 'missing-crumb-type-btile', sub { gc( $_[0], 'CRUMB_TYPE NAME=Pill' ) },
        qr/CRUMB_TYPE: .*missing BTILE argument/, [ $GC, 7 ] ],
    [ 'missing-tracker-song-file', sub { zx128( $_[0] ); gc( $_[0], 'TRACKER TYPE=arkos2', 'TRACKER_SONG NAME=s' ) },
        qr/TRACKER_SONG: .*missing FILE argument/, [ $GC, 8 ] ],
    [ 'missing-tracker-song', sub { gc( $_[0], 'TRACKER TYPE=arkos2' ) }, qr/^TRACKER: no music songs defined \(TRACKER_SONG directive\)$/m ],
    [ 'missing-tracker-fxtable', sub { gc( $_[0], 'TRACKER TYPE=arkos2 FX_CHANNEL=1', song( $_[0] ) ) },
        qr/^TRACKER: FX_CHANNEL needs the sound effects \(TRACKER_FXTABLE directive\)$/m ],
    # packed songs (#517)
    [ 'packed-song-address', sub { zx128( $_[0] ); pt3( $_[0], 's', 'p ADDRESS=high' ) },
        qr/TRACKER_SONG: .*ADDRESS must be a number from 0 to 65535/, [ $GC, 9 ] ],
    [ 'packed-song-address-range', sub { zx128( $_[0] ); pt3( $_[0], 's', 'p ADDRESS=0x10000' ) },
        qr/TRACKER_SONG: .*ADDRESS must be a number from 0 to 65535/, [ $GC, 9 ] ],
    [ 'packed-song-first', sub { zx128( $_[0] ); pt3( $_[0], 'p ADDRESS=0x7000', 's' ) },
        qr/^TRACKER_SONG: 'p': the first song can't have an ADDRESS/m ],
    [ 'packed-song-in-game', sub { zx128( $_[0] ); pt3( $_[0], 't', 's ADDRESS=0x7000' ) },
        qr/^TRACKER_SONG: 's': the IN_GAME_SONG can't have an ADDRESS/m ],
    [ 'packed-song-48k', sub { pt3( $_[0], 's', 'p ADDRESS=0x7000' ) },
        qr/^TRACKER_SONG: 'p': ADDRESS can only be used on zx128 and cpc6128/m ],
    [ 'packed-song-cpc464', sub { edit_file( $_[0], $GC, qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\tcpc464" ); pt3( $_[0], 's', 'p ADDRESS=0x7000' ) },
        qr/^TRACKER_SONG: 'p': ADDRESS can only be used on zx128 and cpc6128/m ],
    [ 'packed-song-arkos2', sub { zx128( $_[0] ); gc( $_[0], 'TRACKER TYPE=arkos2 IN_GAME_SONG=s', song( $_[0] ), 'TRACKER_SONG NAME=p FILE=game_data/music/s.asm ADDRESS=0x7000' ) },
        qr/^TRACKER_SONG: 'p': ADDRESS needs TYPE=vortex2/m ],
    [ 'missing-custom-state-size', sub { gc( $_[0], 'CUSTOM_STATE_DATA FOO=1' ) },
        qr/CUSTOM_STATE_DATA: .*missing SIZE argument/, [ $GC, 7 ] ],
    [ 'missing-binary-data-symbol', sub { gc( $_[0], 'BINARY_DATA FILE=game_data/b.dat' ) },
        qr/BINARY_DATA: .*missing SYMBOL argument/, [ $GC, 7 ] ],
    [ 'missing-loading-screen-file', sub { gc( $_[0], 'LOADING_SCREEN WAIT_ANY_KEY=1' ) },
        qr/LOADING_SCREEN: .*exactly one of PNG or SCR/, [ $GC, 7 ] ],
    [ 'missing-weapon-item', sub { inventory( $_[0] ); hero( $_[0], "$bullet SPRITE=Hero INITIALLY_ENABLED=0" ) },
        qr/When BULLET is INITIALLY_ENABLED=0, a WEAPON_ITEM is needed/ ],
    [ 'missing-inventory-area', sub { screen( $_[0], 'ITEM NAME=Key BTILE=Block ROW=8 COL=8' ) },
        qr/using INVENTORY feature, but no INVENTORY_AREA defined/ ],
    [ 'missing-title-area', sub { screen( $_[0], 'TITLE "Hall"' ) },
        qr/using SCREEN_TITLES feature, but no TITLE_AREA defined/ ],

    # SINGLE_USE_BLOB validation
    [ 'sub-missing-load-address', sub { gc( $_[0], 'SINGLE_USE_BLOB NAME=s1' ) },
        qr/SINGLE_USE_BLOB: .*missing LOAD_ADDRESS argument/, [ $GC, 7 ] ],
    [ 'sub-missing-name', sub { gc( $_[0], 'SINGLE_USE_BLOB LOAD_ADDRESS=0xC000' ) },
        qr/SINGLE_USE_BLOB: .*missing NAME argument/, [ $GC, 7 ] ],
    # the Makefile collects SUB names with NAME=\w+ (#291)
    [ 'sub-name-chars', sub { gc( $_[0], 'SINGLE_USE_BLOB NAME=my-sub LOAD_ADDRESS=0xC000' ) },
        qr/SINGLE_USE_BLOB: .*invalid NAME 'my-sub', only letters, digits and '_' are allowed/, [ $GC, 7 ] ],
    [ 'sub-low-address-48k', sub { gc( $_[0], 'SINGLE_USE_BLOB NAME=s1 LOAD_ADDRESS=0x8000' ) },
        qr/SINGLE_USE_BLOB: s1: LOAD_ADDRESS lower than 0xC000 can only be used in 128K mode games/ ],
    [ 'sub-compress-same-address', sub { zx128( $_[0] ); gc( $_[0], 'SINGLE_USE_BLOB NAME=s1 LOAD_ADDRESS=0xC000 COMPRESS=1' ) },
        qr/SINGLE_USE_BLOB: s1: LOAD_ADDRESS and ORG_ADDRESS can't be the same if COMPRESS=1/ ],

    # BINARY_DATA validation
    [ 'bindata-compress', sub { write_file( $_[0], 'b.dat', 'abcd' ); gc( $_[0], 'BINARY_DATA FILE=game_data/b.dat SYMBOL=b COMPRESS=2' ) },
        qr/BINARY_DATA: .*COMPRESS must be 0 or 1, not '2'/, [ $GC, 7 ] ],
    # CODESET: 'home' or a configured codeset, as for GAME_FUNCTION and CRUMB_TYPE (D-34, #249)
    [ 'bindata-codeset', sub { zx128( $_[0] ); write_file( $_[0], 'b.dat', 'abcd' ); gc( $_[0], 'BINARY_DATA FILE=game_data/b.dat SYMBOL=b CODESET=5' ) },
        qr/^BINARY_DATA: .*, line 7: SYMBOL 'b': invalid CODESET '5', it must be 'home' or in range 0\.\.0$/m, [ $GC, 7 ] ],
    [ 'bindata-codeset-nonnumeric', sub { zx128( $_[0] ); write_file( $_[0], 'b.dat', 'abcd' ); gc( $_[0], 'BINARY_DATA FILE=game_data/b.dat SYMBOL=b CODESET=foo' ) },
        qr/^BINARY_DATA: .*, line 7: SYMBOL 'b': invalid CODESET 'foo', it must be 'home' or in range 0\.\.0$/m, [ $GC, 7 ] ],
    [ 'bindata-codeset-48k', sub { write_file( $_[0], 'b.dat', 'abcd' ); gc( $_[0], 'BINARY_DATA FILE=game_data/b.dat SYMBOL=b CODESET=1' ) },
        qr/^BINARY_DATA: .*, line 7: SYMBOL 'b': invalid CODESET '1', it must be 'home' or in range 0\.\.0$/m, [ $GC, 7 ] ],

    # item limit
    [ 'items-17', sub { $items->( $_[0], 17 ) }, qr/^Items: 17 items defined, the maximum is 16$/m ],
    # the limit is game-wide: an item added by a PATCH_SCREEN counts too
    [ 'items-17-patch', sub { $items->( $_[0], 16 ); write_file( $_[0], 'patches/map/P.gdata', "PATCH_SCREEN NAME=Main\n\tITEM NAME=I17 BTILE=Block ROW=17 COL=12\nEND_SCREEN\n" ) },
        qr/^Items: 17 items defined, the maximum is 16$/m ],

    # 8-bit indexes into the screen's btile list (#501): btile number 256
    [ 'range-animated-btile-index', sub { $anim->( $_[0], 255 ) },
        qr/^Screen 'Main': animated btile 'Anim' is btile number 256 of the screen, but an animated btile must be one of the first 256 \(0\.\.255\)/m ],
    [ 'range-enable-btile-index', sub { $gate->( $_[0], 255, 'ENABLE_BTILE' ) },
        qr/^RULE: .*: DO ENABLE_BTILE: btile 'Gate' is btile number 256 of the screen, but ENABLE_BTILE can only reach the first 256 \(0\.\.255\)/m, [ 'flow/Rule.gdata', 4 ] ],
    [ 'range-disable-btile-index', sub { $gate->( $_[0], 255, 'DISABLE_BTILE' ) },
        qr/^RULE: .*: DO DISABLE_BTILE: btile 'Gate' is btile number 256 of the screen, but DISABLE_BTILE can only reach the first 256 \(0\.\.255\)/m, [ 'flow/Rule.gdata', 4 ] ],

    # 8-bit asset state index, 0xFF = ASSET_NO_STATE (#504): 256 states
    [ 'range-asset-states', sub { $states->( $_[0], 256 ) }, $states_msg ],
    # a state added by a PATCH_SCREEN counts too
    [ 'range-asset-states-patch', sub { $states->( $_[0], 255 );
        write_file( $_[0], 'patches/map/P.gdata', "PATCH_SCREEN NAME=Main\n\tHOTZONE NAME=P ROW=3 COL=3 WIDTH=1 HEIGHT=1 ACTIVE=0 CAN_CHANGE_STATE=1\nEND_SCREEN\n" ) },
        $states_msg ],
);

for my $case ( @cases ) {
    my ( $id, $edit, $msg, $where, $todo ) = @$case;
    my $tmp = make_game();
    $edit->( $tmp );
    my $res = run_datagen( $tmp );
    TODO: {
        local $TODO = $todo;
        isnt( $res->{status}, 0, "T-datagen-04-$id: datagen fails" );
        like( $res->{err}, $msg, "T-datagen-04-$id: message names the offending object" );
        like( $res->{err}, qr{\Q$where->[0]\E, line $where->[1]\b}, "T-datagen-04-$id: message names file and line" )
            if $where;
    }
}

# a block left open is reported against its own file, not the next one (D-45, #186)
{
    my $tmp = make_game();
    write_file( $tmp, 'btiles/Open.gdata', "BEGIN_BTILE\n\tNAME\tOpen\n" );
    my $res = run_datagen( $tmp );
    unlike( $res->{err}, qr{sprites/Hero\.gdata}, 'T-datagen-04-syntax-unterminated-block-not-last: the next file is not blamed' );
}

# a '\' continuation left at the end of a file is not joined to the next file;
# inside a block left open only the block is reported (#270)
{
    my $tmp = make_game();
    write_file( $tmp, 'btiles/Cont.gdata', "BEGIN_BTILE \\\n" );
    my $res = run_datagen( $tmp );
    unlike( $res->{err}, qr{sprites/Hero\.gdata}, 'T-datagen-04-syntax-continuation-not-last: the next file is not blamed' );
}
{
    my $tmp = make_game();
    write_file( $tmp, 'btiles/Open.gdata', "// open\nBEGIN_BTILE\n\tNAME\tOpen \\\n" );
    my $res = run_datagen( $tmp );
    my $id = 'T-datagen-04-syntax-continuation-in-block';
    isnt( $res->{status}, 0, "$id: datagen fails" );
    like( $res->{err}, qr{^BTILE: .*btiles/Open\.gdata, line 2: BEGIN_BTILE without END_BTILE$}m, "$id: the open block is reported" );
    like( $res->{err}, qr/^\*\*\* 1 errors were found/m, "$id: reported once" );
    unlike( $res->{err}, qr{line continuation|sprites/Hero\.gdata}, "$id: no second report" );
}

# positive controls: the limits just inside the rules above are accepted
my @accepted = (
    [ '16 items', sub { $items->( $_[0], 16 ) } ],
    # #501: btile number 255, with btile 256 after it (not animated, not named by a rule)
    [ 'animated btile number 255 of 257', sub { $anim->( $_[0], 254 ) } ],
    [ 'ENABLE_BTILE btile number 255 of 257', sub { $gate->( $_[0], 254, 'ENABLE_BTILE' ) } ],
    [ 'DISABLE_BTILE btile number 255 of 257', sub { $gate->( $_[0], 254, 'DISABLE_BTILE' ) } ],
    # #504: 255 asset states, indexes 0..254
    [ '255 asset states', sub { $states->( $_[0], 255 ) } ],
    [ 'SUB at 0xC000 (48K)', sub { gc( $_[0], 'SINGLE_USE_BLOB NAME=s1 LOAD_ADDRESS=0xC000' ) } ],
    [ 'SUB below 0xC000 (128K)', sub { zx128( $_[0] ); gc( $_[0], 'SINGLE_USE_BLOB NAME=s1 LOAD_ADDRESS=0x8000' ) } ],
    [ 'SUB COMPRESS=1 with ORG_ADDRESS (128K)', sub { zx128( $_[0] ); gc( $_[0], 'SINGLE_USE_BLOB NAME=s1 LOAD_ADDRESS=0xC000 ORG_ADDRESS=0xD000 COMPRESS=1' ) } ],
    [ 'BINARY_DATA CODESET=0 (128K)', sub { zx128( $_[0] ); write_file( $_[0], 'b.dat', 'abcd' ); gc( $_[0], 'BINARY_DATA FILE=game_data/b.dat SYMBOL=b CODESET=0' ) } ],
    [ 'BINARY_DATA CODESET=home (128K)', sub { zx128( $_[0] ); write_file( $_[0], 'b.dat', 'abcd' ); gc( $_[0], 'BINARY_DATA FILE=game_data/b.dat SYMBOL=b CODESET=home' ) } ],
    [ 'BINARY_DATA CODESET=0 (48K)', sub { write_file( $_[0], 'b.dat', 'abcd' ); gc( $_[0], 'BINARY_DATA FILE=game_data/b.dat SYMBOL=b CODESET=0' ) } ],
    [ 'packed TRACKER_SONG (128K, #517)', sub { zx128( $_[0] ); pt3( $_[0], 's', 'p ADDRESS=0x7000' ) } ],
    [ 'TRACKER FX_CHANNEL=2 FX_VOLUME=16', sub { zx128( $_[0] ); write_file( $_[0], 'music/fx.asm', "; sound effects stub\n" );
        gc( $_[0], 'TRACKER TYPE=arkos2 FX_CHANNEL=2 FX_VOLUME=16', song( $_[0] ), 'TRACKER_FXTABLE FILE=game_data/music/fx.asm' ) } ],
);
for my $case ( @accepted ) {
    my ( $name, $edit ) = @$case;
    my $tmp = make_game();
    $edit->( $tmp );
    my $res = run_datagen( $tmp );
    is( $res->{status}, 0, "accepted: $name" ) or diag( $res->{err} );
}

# #501: the accepted btile number 255 is the one written, in a 257-entry list
for my $case ( [ 'animated', sub { $anim->( $_[0], 254 ) }, qr/\.btile_pos_id = 255,/ ],
               [ 'ENABLE_BTILE', sub { $gate->( $_[0], 254, 'ENABLE_BTILE' ) }, qr/\.data\.btile\.num_btile = 255 \}/ ] ) {
    my ( $name, $edit, $re ) = @$case;
    my $tmp = make_game();
    $edit->( $tmp );
    my $res = run_datagen( $tmp );
    my $c = slurp( "$res->{gen}/game_data.c" );
    like( $c, qr/screen_Main_btile_pos\[ 257 \]/, "accepted: $name btile number 255: 257 btiles in the screen" );
    like( $c, $re, "accepted: $name btile number 255: index 255 written" );
}

# #504: the accepted 255 states are all written, the last at index 254
{
    my $tmp = make_game();
    $states->( $tmp, 255 );
    my $c = slurp( run_datagen( $tmp )->{gen} . '/game_data.c' );
    like( $c, qr/screen_Main_asset_state\[ 255 \]/, 'accepted: 255 asset states: 255 in the table' );
    like( $c, qr/\.num_states = 255, \.states = &screen_Main_asset_state\[0\]/, 'accepted: 255 asset states: num_states 255' );
    like( $c, qr/\.row = 16, \.col = 12, .*\.state_index = 254 \}/, 'accepted: 255 asset states: the last DECORATION has index 254' );
}

# a CPC SUB below 0xC000 (cpc-flat #364, cpc-banked #419, #422): loadertool checks
# its address, datagen accepts it
for my $platform ( qw( cpc464 cpc6128 ) ) {
    my $tmp = make_game();
    edit_file( $tmp, $GC, qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\t$platform\n\tGFX_BACKEND\tJSP" );
    gc( $tmp, 'SINGLE_USE_BLOB NAME=s1 LOAD_ADDRESS=0x1400' );
    my $res = run_datagen( $tmp, platform => $platform );
    is( $res->{status}, 0, "accepted: SUB below 0xC000 ($platform)" ) or diag( $res->{err} );
}

# COMPRESS=1 on the CPC (#422): the cpc6128 boot stage decompresses a SUB as
# the ZX 128 loader does, the cpc464 BASIC loader cannot
for my $platform ( qw( cpc464 cpc6128 ) ) {
    my $tmp = make_game();
    edit_file( $tmp, $GC, qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\t$platform\n\tGFX_BACKEND\tJSP" );
    gc( $tmp, 'SINGLE_USE_BLOB NAME=s1 LOAD_ADDRESS=0xA000 ORG_ADDRESS=0x8000 COMPRESS=1' );
    my $res = run_datagen( $tmp, platform => $platform );
    if ( $platform eq 'cpc6128' ) {
        is( $res->{status}, 0, "accepted: SUB COMPRESS=1 ($platform)" ) or diag( $res->{err} );
    } else {
        isnt( $res->{status}, 0, "rejected: SUB COMPRESS=1 ($platform)" );
        like( $res->{err}, qr/SINGLE_USE_BLOB: s1: COMPRESS=1 can only be used in 128K mode games/, "rejected: SUB COMPRESS=1 ($platform): message" );
    }
}

# SUBs and a LOADING_SCREEN (#441): the cpc464 boots through one or the
# other, not both yet (#381), and datagen fails, not the later make
# loadscreen step; the cpc6128 boot stage does both
for my $platform ( qw( cpc464 cpc6128 ) ) {
    my $tmp = make_game();
    edit_file( $tmp, $GC, qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\t$platform\n\tGFX_BACKEND\tJSP" );
    gc( $tmp, 'SINGLE_USE_BLOB NAME=s1 LOAD_ADDRESS=0x1400', 'LOADING_SCREEN PNG=game_data/png/ls.png' );
    my $img = GD::Image->new( 320, 200, 1 );
    $img->filledRectangle( 8, 8, 40, 40, $img->colorAllocate( 0, 255, 255 ) );
    write_file( $tmp, 'png/ls.png', $img->png );
    my $res = run_datagen( $tmp, platform => $platform );
    if ( $platform eq 'cpc6128' ) {
        is( $res->{status}, 0, "accepted: SUB and LOADING_SCREEN ($platform)" ) or diag( $res->{err} );
    } else {
        isnt( $res->{status}, 0, "rejected: SUB and LOADING_SCREEN ($platform)" );
        like( $res->{err}, qr/^Game Config: PLATFORM cpc464: a game with SUBs \(SINGLE_USE_BLOB\) cannot have a LOADING_SCREEN yet \(#381\): remove one of them, or build it for the cpc6128$/m,
            "rejected: SUB and LOADING_SCREEN ($platform): message" );
    }
}

done_testing();
