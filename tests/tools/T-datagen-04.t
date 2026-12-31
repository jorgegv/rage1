#!/usr/bin/env perl
# T-datagen-04: negative tests, one or more per error class (doc/testing/TEST-PLAN.md §5.1)
#
# Each case breaks the base fixture (tests/tools/fixtures/datagen/base) in one
# way.  datagen must exit non-zero with a message naming the offending object;
# the message must name the file and the line too, but for what is missing in
# the whole game.  The arguments of the directives are in T-datagen-39.
#
# No known defect is open here: D-26 (more than 16 items) was fixed by #241,
# D-34 (BINARY_DATA CODESET not validated) by #249.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib", "$FindBin::Bin/../../lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file write_file slurp );
use RAGE::Datagen::FlowRules;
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
sub game_area { my ( $t, $bottom, $right ) = @_; edit_file( $t, $GC, qr/(GAME_AREA\s).*/, "GAME_AREA TOP=0 LEFT=0 BOTTOM=$bottom RIGHT=$right" ) }
sub inventory { gc( $_[0], 'INVENTORY_AREA TOP=23 LEFT=21 BOTTOM=23 RIGHT=30' ) }
sub rule {
    my ( $t, @lines ) = @_;
    write_file( $t, 'flow/Rule.gdata', join( '', "BEGIN_RULE\n", map( { "\t$_\n" } @lines ), "END_RULE\n" ) );
}
sub song { write_file( $_[0], 'music/s.asm', "_tracker_song_s:\n" ); 'TRACKER_SONG NAME=s FILE=game_data/music/s.asm' }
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
my $states_msg = qr/^SCREEN: .*, line 1: Screen 'Main': 256 asset states, the maximum is 255:/m;

# #536
my $RULE = 'flow/Rule.gdata';
my $BT   = 'btiles/Block.gdata';
my $SPR  = 'sprites/Hero.gdata';
sub main_rule { my ( $t, @l ) = @_; rule( $t, 'SCREEN Main', 'WHEN GAME_LOOP', @l ) }	# the first of @l is line 4
sub events    { my ( $t, @l ) = @_; rule( $t, 'WHEN GAME_EVENT ANY', @l ) }		# and here line 3
sub patch     { my ( $t, $what, $end, @l ) = @_; write_file( $t, 'patches/map/P.gdata', join( '', "PATCH_$what\n", map( { "\t$_\n" } @l ), "END_$end\n" ) ) }
sub png {	# a 16x8 image, with white and red on black
    my $img = GD::Image->new( 16, 8, 1 );
    $img->filledRectangle( 2, 2, 5, 5, $img->colorAllocate( 255, 255, 255 ) );
    $img->filledRectangle( 10, 2, 12, 5, $img->colorAllocate( 255, 0, 0 ) );
    write_file( $_[0], 'png/a.png', $img->png );
}
my $region = 'FILE=game_data/png/a.png XPOS=0 YPOS=0 WIDTH=8 HEIGHT=8';
sub sprite_png { my ( $t, @l ) = @_; png( $t ); edit_file( $t, $SPR, qr/(^\tPIXELS\t.*\n)+/m, join( '', map { "\t$_\n" } @l ) ) }
sub btile_png  { my ( $t, @l ) = @_; png( $t ); edit_file( $t, $BT, qr/(^\tPIXELS\t.*\n)+\tATTR\t.*\n/m, join( '', map { "\t$_\n" } @l ) ) }
my $wall = 'OBSTACLE NAME=Wall BTILE=Block ROW=%d COL=%d ACTIVE=1 CAN_CHANGE_STATE=1';
sub enemy_with { my ( $what, $value ) = @_; "ENEMY NAME=E1 SPRITE=Hero " . $enemy =~ s/\b$what=\S+/$what=$value/r }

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
        qr/SCREEN: .*, line 4: undefined INITIAL screen 'Nope'/, [ $GC, 4 ] ],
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
        qr/SINGLE_USE_BLOB: .*, line 8: s1: duplicate SUB name/, [ $GC, 8 ] ],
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
        qr/^COLOR: .*, line 12: the value must be one of INK_BLACK, .*, INK_WHITE, not 'INK_PURPLE'$/m, [ $HERO, 12 ] ],
    [ 'range-bullet-color', sub { hero( $_[0], "$bullet SPRITE=Hero COLOR=RED" ) },
        qr/^BULLET: .*, line 12: COLOR must be one of INK_BLACK, .*, INK_WHITE, not 'RED'$/m, [ $HERO, 12 ] ],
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
        qr/COLOR: .*, line 7: MODE must be one of MONO, FULL, not 'SEPIA'$/m, [ $GC, 7 ] ],
    [ 'range-charset-range', sub { gc( $_[0], 'CUSTOM_CHARSET FILE=game_data/f.ch8 RANGE=a-b' ) },
        qr/CUSTOM_CHARSET: .*RANGE option must be integers MM-NN/, [ $GC, 7 ] ],
    [ 'range-when', sub { rule( $_[0], 'SCREEN Main', 'WHEN NEVER', 'DO END_OF_GAME' ) },
        qr/WHEN must be one of ENTER_SCREEN, EXIT_SCREEN, GAME_LOOP, GAME_EVENT <event>$/m ],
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
        qr/^RULE: .*, line 5: GAME_EVENT_HAPPENED E_ENEMY_WAS_HIT is never true in a rule of a screen \('Main'\): write WHEN GAME_EVENT E_ENEMY_WAS_HIT in place of the SCREEN, .*USER_FLAG_IS_SET/m, [ 'flow/Rule.gdata', 5 ] ],
    [ 'event-enter-screen', sub { rule( $_[0], 'SCREEN Main', 'WHEN ENTER_SCREEN', 'CHECK GAME_EVENT_HAPPENED 0x01', 'DO END_OF_GAME' ) },
        qr/^RULE: .*, line 4: GAME_EVENT_HAPPENED 0x01 is never true in a rule of a screen/m, [ 'flow/Rule.gdata', 4 ] ],
    [ 'event-exit-screen', sub { rule( $_[0], 'SCREEN Main', 'WHEN EXIT_SCREEN', 'CHECK GAME_EVENT_HAPPENED 63', 'DO END_OF_GAME' ) },
        qr/^RULE: .*, line 4: GAME_EVENT_HAPPENED 63 is never true in a rule of a screen/m, [ 'flow/Rule.gdata', 4 ] ],
    [ 'event-before-screen', sub { rule( $_[0], 'CHECK GAME_EVENT_HAPPENED E_HERO_DIED', 'WHEN GAME_LOOP', 'DO END_OF_GAME', 'SCREEN Main' ) },
        qr/^RULE: .*, line 2: GAME_EVENT_HAPPENED E_HERO_DIED is never true in a rule of a screen/m, [ 'flow/Rule.gdata', 2 ] ],
    [ 'event-two-rules', sub { my $r = "BEGIN_RULE\n\tSCREEN Main\n\tWHEN GAME_LOOP\n\tCHECK GAME_EVENT_HAPPENED E_HERO_DIED\n\tDO END_OF_GAME\nEND_RULE\n"; write_file( $_[0], 'flow/Rule.gdata', $r x 2 ) },
        qr/^\*\*\* 2 errors were found in configuration$/m, [ 'flow/Rule.gdata', 10 ] ],

    # WHEN GAME_EVENT (#543): its events
    [ 'when-event-none', sub { rule( $_[0], 'WHEN GAME_EVENT', 'DO END_OF_GAME' ) }, qr/^RULE: .*, line 2: WHEN GAME_EVENT: GAME_EVENT needs a value$/m, [ $RULE, 2 ] ],
    ( map { my ( $case, $value ) = @$_; [ "when-event-$case", sub { rule( $_[0], "WHEN GAME_EVENT $value", 'DO END_OF_GAME' ) },
            qr/^RULE: .*, line 2: WHEN GAME_EVENT: the value must be one event, or several separated by blanks \(.*\), or ANY alone, not '\Q$value\E'$/m, [ $RULE, 2 ] ] }
        [ 'any-first', 'ANY E_HERO_DIED' ], [ 'any-last', 'E_HERO_DIED any' ], [ 'any-two', 'ANY ANY' ], [ 'bar', 'E_HERO_DIED|E_HERO_WAS_HIT' ], [ 'bar-blanks', 'E_HERO_DIED | E_HERO_WAS_HIT' ],
        [ 'comma', 'E_HERO_DIED, E_HERO_WAS_HIT' ], [ 'zero', '0x00' ], [ 'high', '256' ], [ 'digit', '3E' ] ),
    [ 'when-event-unknown', sub { rule( $_[0], 'WHEN GAME_EVENT E_HERO_DIED E_NOPE', 'DO END_OF_GAME' ) },
        qr/^RULE: .*, line 2: WHEN GAME_EVENT: unknown event 'E_NOPE': use E_HERO_WAS_HIT, /m, [ $RULE, 2 ] ],
    [ 'when-event-small', sub { rule( $_[0], 'WHEN GAME_EVENT e_hero_died', 'DO END_OF_GAME' ) }, qr/^RULE: .*, line 2: WHEN GAME_EVENT: unknown event 'e_hero_died'/m, [ $RULE, 2 ] ],
    [ 'when-loop-event', sub { rule( $_[0], 'SCREEN Main', 'WHEN GAME_LOOP E_HERO_DIED', 'DO END_OF_GAME' ) }, qr/^Syntax error: .*'WHEN GAME_LOOP E_HERO_DIED' not recognized \(RULE section\)/m, [ $RULE, 3 ] ],
    ( map { my ( $case, @when ) = @$_; [ "when-event-two-$case", sub { rule( $_[0], ( map { "WHEN $_" } @when ), 'DO END_OF_GAME' ) },
            qr/^RULE: .*, line 3: a rule with WHEN GAME_EVENT can't have another WHEN: take one out\. .*add CHECK GAME_EVENT_HAPPENED$/m, [ $RULE, 3 ] ] }
        [ 'events', 'GAME_EVENT E_HERO_DIED', 'GAME_EVENT E_HERO_WAS_HIT' ], [ 'event-first', 'GAME_EVENT ANY', 'GAME_LOOP' ], [ 'event-last', 'GAME_LOOP', 'GAME_EVENT ANY' ] ),
    # it has no screen, in any order
    [ 'when-event-screen', sub { rule( $_[0], 'WHEN GAME_EVENT E_HERO_DIED', 'SCREEN Main', 'DO END_OF_GAME' ) },
        qr/^RULE: .*, line 3: a rule with WHEN GAME_EVENT works in the whole game and can't have a SCREEN: take out the line SCREEN Main\. .*USER_FLAG_IS_SET/m, [ $RULE, 3 ] ],
    [ 'when-event-screen-first', sub { rule( $_[0], 'SCREEN Main', 'CHECK LIVES_EQUAL 1', 'WHEN GAME_EVENT ANY', 'DO END_OF_GAME' ) },
        qr/^RULE: .*, line 2: a rule with WHEN GAME_EVENT works in the whole game/m, [ $RULE, 2 ] ],
    [ 'when-event-screen-events', sub { rule( $_[0], 'SCREEN __EVENTS__', 'WHEN GAME_EVENT ANY', 'DO END_OF_GAME' ) },
        qr/^RULE: .*, line 2: a rule with WHEN GAME_EVENT .* take out the line SCREEN __EVENTS__\./m, [ $RULE, 2 ] ],
    # how they were written before it
    ( map { my ( $case, $new, @lines ) = @$_; [ "old-events-$case", sub { rule( $_[0], 'SCREEN __EVENTS__', @lines, 'DO END_OF_GAME' ) },
            qr/^RULE: .*, line 2: there is no SCREEN __EVENTS__: write WHEN GAME_EVENT \Q$new\E$/m, [ $RULE, 2 ] ] }
        [ 'one', 'E_HERO_DIED in place of this line and of CHECK GAME_EVENT_HAPPENED E_HERO_DIED', 'CHECK LIVES_EQUAL 1', 'CHECK GAME_EVENT_HAPPENED E_HERO_DIED' ],
        [ 'several', 'E_HERO_DIED E_HERO_WAS_HIT in place of this line and of CHECK GAME_EVENT_HAPPENED (E_HERO_DIED | E_HERO_WAS_HIT)', 'CHECK GAME_EVENT_HAPPENED (E_HERO_DIED | E_HERO_WAS_HIT)' ],
        [ 'expression', 'ANY in place of this line', 'CHECK GAME_EVENT_HAPPENED (1<<6)' ], [ 'when', 'ANY in place of this line and of WHEN GAME_LOOP', 'WHEN GAME_LOOP' ],
        [ 'when-one', 'E_HERO_DIED in place of this line, of WHEN GAME_LOOP and of CHECK GAME_EVENT_HAPPENED E_HERO_DIED', 'WHEN GAME_LOOP', 'CHECK GAME_EVENT_HAPPENED E_HERO_DIED' ], [ 'none', 'ANY in place of this line' ] ),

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
    [ 'missing-tracker-song', sub { gc( $_[0], 'TRACKER TYPE=arkos2' ) }, qr/^TRACKER: .*, line 7: no music songs defined \(TRACKER_SONG directive\)$/m, [ $GC, 7 ] ],
    [ 'missing-tracker-fxtable', sub { gc( $_[0], 'TRACKER TYPE=arkos2 FX_CHANNEL=1', song( $_[0] ) ) },
        qr/^TRACKER: .*, line 7: FX_CHANNEL needs the sound effects \(TRACKER_FXTABLE directive\)$/m, [ $GC, 7 ] ],
    # packed songs (#517)
    [ 'packed-song-address', sub { zx128( $_[0] ); pt3( $_[0], 's', 'p ADDRESS=high' ) },
        qr/TRACKER_SONG: .*ADDRESS must be a number from 0 to 65535/, [ $GC, 9 ] ],
    [ 'packed-song-address-range', sub { zx128( $_[0] ); pt3( $_[0], 's', 'p ADDRESS=0x10000' ) },
        qr/TRACKER_SONG: .*ADDRESS must be a number from 0 to 65535/, [ $GC, 9 ] ],
    [ 'packed-song-first', sub { zx128( $_[0] ); pt3( $_[0], 'p ADDRESS=0x7000', 's' ) },
        qr/^TRACKER_SONG: .*, line \d+: 'p': the first song can't have an ADDRESS/m ],
    [ 'packed-song-in-game', sub { zx128( $_[0] ); pt3( $_[0], 't', 's ADDRESS=0x7000' ) },
        qr/^TRACKER_SONG: .*, line \d+: 's': the IN_GAME_SONG can't have an ADDRESS/m ],
    [ 'packed-song-48k', sub { pt3( $_[0], 's', 'p ADDRESS=0x7000' ) },
        qr/^TRACKER_SONG: .*, line \d+: 'p': ADDRESS can only be used on zx128 and cpc6128/m ],
    [ 'packed-song-cpc464', sub { edit_file( $_[0], $GC, qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\tcpc464" ); pt3( $_[0], 's', 'p ADDRESS=0x7000' ) },
        qr/^TRACKER_SONG: .*, line \d+: 'p': ADDRESS can only be used on zx128 and cpc6128/m ],
    [ 'packed-song-arkos2', sub { zx128( $_[0] ); gc( $_[0], 'TRACKER TYPE=arkos2 IN_GAME_SONG=s', song( $_[0] ), 'TRACKER_SONG NAME=p FILE=game_data/music/s.asm ADDRESS=0x7000' ) },
        qr/^TRACKER_SONG: .*, line \d+: 'p': ADDRESS needs TYPE=vortex2/m ],
    [ 'missing-custom-state-size', sub { gc( $_[0], 'CUSTOM_STATE_DATA FOO=1' ) },
        qr/CUSTOM_STATE_DATA: .*missing SIZE argument/, [ $GC, 7 ] ],
    [ 'missing-binary-data-symbol', sub { gc( $_[0], 'BINARY_DATA FILE=game_data/b.dat' ) },
        qr/BINARY_DATA: .*missing SYMBOL argument/, [ $GC, 7 ] ],
    [ 'missing-loading-screen-file', sub { gc( $_[0], 'LOADING_SCREEN WAIT_ANY_KEY=1' ) },
        qr/LOADING_SCREEN: .*exactly one of PNG or SCR/, [ $GC, 7 ] ],
    [ 'missing-weapon-item', sub { inventory( $_[0] ); hero( $_[0], "$bullet SPRITE=Hero INITIALLY_ENABLED=0" ) },
        qr/^BULLET: .*, line 12: INITIALLY_ENABLED=0 needs a WEAPON_ITEM/m, [ $HERO, 12 ] ],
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
        qr/SINGLE_USE_BLOB: .*NAME must be a name of letters, digits and '_', not 'my-sub'/, [ $GC, 7 ] ],
    [ 'sub-low-address-48k', sub { gc( $_[0], 'SINGLE_USE_BLOB NAME=s1 LOAD_ADDRESS=0x8000' ) },
        qr/SINGLE_USE_BLOB: .*, line 7: s1: LOAD_ADDRESS lower than 0xC000 can only be used in 128K mode games/ ],
    [ 'sub-compress-same-address', sub { zx128( $_[0] ); gc( $_[0], 'SINGLE_USE_BLOB NAME=s1 LOAD_ADDRESS=0xC000 COMPRESS=1' ) },
        qr/SINGLE_USE_BLOB: .*, line 7: s1: LOAD_ADDRESS and ORG_ADDRESS can't be the same if COMPRESS=1/ ],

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
    [ 'items-17', sub { $items->( $_[0], 17 ) }, qr/^ITEM: .*, line \d+: 17 items defined, the maximum is 16$/m ],
    # the limit is game-wide: an item added by a PATCH_SCREEN counts too
    [ 'items-17-patch', sub { $items->( $_[0], 16 ); write_file( $_[0], 'patches/map/P.gdata', "PATCH_SCREEN NAME=Main\n\tITEM NAME=I17 BTILE=Block ROW=17 COL=12\nEND_SCREEN\n" ) },
        qr/^ITEM: .*, line \d+: 17 items defined, the maximum is 16$/m ],

    # 8-bit indexes into the screen's btile list (#501): btile number 256
    [ 'range-animated-btile-index', sub { $anim->( $_[0], 255 ) },
        qr/^DECORATION: .*, line 261: Screen 'Main': animated btile 'Anim' is btile number 256 of the screen, but an animated btile must be one of the first 256 \(0\.\.255\)/m ],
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

    #### values and names that nothing checked (#536)

    # a rule of the events is run in all the screens, and these names are of one
    ( map { my $c = $_; [ 'events-' . lc( $c =~ s/ .*//r ), sub { events( $_[0], $c =~ /^HERO/ ? ( "CHECK $c", 'DO END_OF_GAME' ) : "DO $c" ) },
            qr/^RULE: .*, line 3: \w+ \w+ can't be in a rule with WHEN GAME_EVENT, which runs in all the screens: a \w+ belongs to one screen\. .*USER_FLAG_IS_SET/m, [ $RULE, 3 ] ] }
        'HERO_OVER_HOTZONE H', map { ( "ENABLE_$_ Deco", "DISABLE_$_ Deco" ) } qw( HOTZONE BTILE ENEMY ) ),

    # what a game needs
    [ 'no-game-area', sub { edit_file( $_[0], $GC, qr/^\tGAME_AREA.*\n/m, '' ) }, qr/^Game Config: GAME_CONFIG has no GAME_AREA: /m ],
    [ 'no-game-area-screen-data', sub { edit_file( $_[0], $GC, qr/^\tGAME_AREA.*\n/m, '' ); screen( $_[0], 'SCREEN_DATA "    "' ) },
        qr/^SCREEN: .*, line 1: Screen 'Main': SCREEN_DATA needs the GAME_AREA of the GAME_CONFIG/m, [ $SCR, 1 ] ],
    [ 'no-screen-initial', sub { edit_file( $_[0], $GC, qr/^\tSCREEN.*\n/m, '' ) }, qr/^Game Config: GAME_CONFIG has no SCREEN INITIAL=<screen>: /m ],
    [ 'no-default-bg-attr', sub { edit_file( $_[0], $GC, qr/^\tDEFAULT_BG_ATTR.*\n/m, '' ) }, qr/^Game Config: GAME_CONFIG has no DEFAULT_BG_ATTR: /m ],
    [ 'no-hero', sub { write_file( $_[0], $HERO, "// none\n" ) }, qr/^Game Config: the game has no hero: it needs a BEGIN_HERO \.\.\. END_HERO block\n(?!.*uninitialized)/m ],

    # areas and positions
    [ 'area-top-bottom', sub { edit_file( $_[0], $GC, qr/TOP=1 LEFT=1 BOTTOM=21/, 'TOP=21 LEFT=1 BOTTOM=1' ); screen( $_[0], 'SCREEN_DATA "    "' ) },
        qr/^GAME_AREA: .*, line 6: TOP=21 is greater than BOTTOM=1$/m, [ $GC, 6 ] ],
    [ 'area-left-right', sub { gc( $_[0], 'LIVES_AREA TOP=0 LEFT=10 BOTTOM=0 RIGHT=9' ) },
        qr/^LIVES_AREA: .*, line 7: LEFT=10 is greater than RIGHT=9$/m, [ $GC, 7 ] ],
    [ 'area-patch', sub { patch( $_[0], 'GAME_CONFIG', 'GAME_CONFIG', 'GAME_AREA TOP=9 LEFT=1 BOTTOM=8 RIGHT=30' ) },
        qr/^GAME_AREA: .*, line 2: TOP=9 is greater than BOTTOM=8$/m, [ 'patches/map/P.gdata', 2 ] ],
    [ 'position-row', sub { screen( $_[0], sprintf( $wall, 24, 1 ) ) },
        qr/^OBSTACLE: .*, line 6: 'Wall': ROW=24 is out of the screen, ROW must be 0\.\.23$/m, [ $SCR, 6 ] ],
    [ 'position-col', sub { screen( $_[0], sprintf( $wall, 1, 32 ) ) },
        qr/^OBSTACLE: .*, line 6: 'Wall': COL=32 is out of the screen, COL must be 0\.\.31$/m, [ $SCR, 6 ] ],
    # the hero must be in the GAME_AREA, rows 1..21 and columns 1..30 (he is one cell)
    [ 'position-area-hero', sub { edit_file( $_[0], $SCR, qr/STARTUP_YPOS=16/, 'STARTUP_YPOS=176' ) },
        qr/^HERO: .*: STARTUP_YPOS=176 puts the hero out of the GAME_AREA, rows 1\.\.21$/m, [ $SCR, 4 ] ],
    [ 'position-area-warp', sub { main_rule( $_[0], 'DO WARP_TO_SCREEN DEST_SCREEN=Main DEST_HERO_X=0' ) },
        qr/^RULE: .*, line 4: DO WARP_TO_SCREEN: DEST_HERO_X=0 puts the hero out of the GAME_AREA, columns 1\.\.30$/m, [ $RULE, 4 ] ],
    [ 'position-patch', sub { patch( $_[0], 'SCREEN NAME=Main', 'SCREEN', 'DECORATION NAME=D BTILE=Block ROW=40 COL=1' ) },
        qr/^DECORATION: .*, line 2: 'D': ROW=40 is out of the screen/m, [ 'patches/map/P.gdata', 2 ] ],
    [ 'position-item', sub { inventory( $_[0] ); screen( $_[0], 'ITEM NAME=Key BTILE=Block ROW=40 COL=1' ) },
        qr/^ITEM: .*, line 6: 'Key': ROW=40 is out of the screen/m, [ $SCR, 6 ] ],
    [ 'position-crumb', sub { gc( $_[0], 'CRUMB_TYPE NAME=Pill BTILE=Block' ); screen( $_[0], 'CRUMB NAME=C1 TYPE=Pill ROW=1 COL=99' ) },
        qr/^CRUMB: .*, line 6: 'C1': COL=99 is out of the screen/m, [ $SCR, 6 ] ],
    [ 'position-hero-x', sub { edit_file( $_[0], $SCR, qr/STARTUP_XPOS=16/, 'STARTUP_XPOS=256' ) },
        qr/^HERO: .*, line 4: STARTUP_XPOS=256 is out of the screen, STARTUP_XPOS must be 0\.\.255$/m, [ $SCR, 4 ] ],
    [ 'position-hero-y', sub { edit_file( $_[0], $SCR, qr/STARTUP_YPOS=16/, 'STARTUP_YPOS=192' ) },
        qr/^HERO: .*, line 4: STARTUP_YPOS=192 is out of the screen, STARTUP_YPOS must be 0\.\.191$/m, [ $SCR, 4 ] ],
    [ 'position-warp', sub { main_rule( $_[0], 'DO WARP_TO_SCREEN DEST_SCREEN=Main DEST_HERO_X=256' ) },
        qr/^RULE: .*, line 4: DO WARP_TO_SCREEN: DEST_HERO_X=256 is out of the screen/m, [ $RULE, 4 ] ],
    # what a pos_int_t can't hold: on the ZX, more than 255
    ( map { my $arg = $_; [ 'position-enemy-' . lc( $arg ), sub { screen( $_[0], enemy_with( $arg, 256 ) ) },
            qr/^ENEMY: .*, line 6: 'E1': $arg=256 is too big, $arg must be 0\.\.255$/m, [ $SCR, 6 ] ] } qw( XMAX INITX ) ),
    [ 'position-enemy-ymax', sub { screen( $_[0], enemy_with( 'YMAX', 256 ) ) }, qr/^ENEMY: .*, line 6: YMAX must be a number from 0 to 255, not '256'/m, [ $SCR, 6 ] ],
    [ 'position-enemy-box', sub { screen( $_[0], enemy_with( 'YMIN', 192 ) =~ s/YMAX=\d+/YMAX=200/r ) },
        qr/^ENEMY: .*, line 6: 'E1': its box is out of the screen: YMIN=192, and the last pixel is Y=191$/m, [ $SCR, 6 ] ],
    [ 'enemy-xmin-xmax', sub { screen( $_[0], enemy_with( 'XMIN', 101 ) ) }, qr/^ENEMY: .*, line 6: 'E1': XMIN=101 is greater than XMAX=100$/m, [ $SCR, 6 ] ],
    [ 'enemy-ymin-ymax', sub { screen( $_[0], enemy_with( 'YMIN', 9 ) ) }, qr/^ENEMY: .*, line 6: 'E1': YMIN=9 is greater than YMAX=8$/m, [ $SCR, 6 ] ],
    [ 'position-hotzone', sub { screen( $_[0], 'HOTZONE NAME=H X=250 Y=8 PIX_WIDTH=7 PIX_HEIGHT=8' ) },
        qr/^HOTZONE: .*, line 6: 'H' is too big: it ends at pixel X=256 Y=15, and it can't go past 255$/m, [ $SCR, 6 ] ],
    [ 'position-hotzone-cells', sub { screen( $_[0], 'HOTZONE NAME=H ROW=20 COL=1 WIDTH=1 HEIGHT=13' ) },
        qr/^HOTZONE: .*, line 6: 'H' is too big: it ends at pixel X=15 Y=263, and it can't go past 255$/m, [ $SCR, 6 ] ],
    [ 'position-hotzone-cpc', sub { screen( $_[0], 'HOTZONE NAME=H X=312 Y=8 PIX_WIDTH=8 PIX_HEIGHT=8' ) },	# column 39, in a map for 40
        qr/^HOTZONE: .*, line 6: 'H' is out of the screen: it starts at pixel X=312 Y=8, and the last one is X=255 Y=191$/m, [ $SCR, 6 ] ],
    [ 'position-hotzone-below', sub { screen( $_[0], 'HOTZONE NAME=H X=8 Y=192 PIX_WIDTH=8 PIX_HEIGHT=8' ) },
        qr/^HOTZONE: .*, line 6: 'H' is out of the screen: it starts at pixel X=8 Y=192/m, [ $SCR, 6 ] ],
    ( map { my ( $id, $args ) = @$_; [ "position-background-$id", sub { screen( $_[0], "BACKGROUND BTILE=Block $args" ) },
            qr/^BACKGROUND: .*, line 6: its rows \d+\.\.\d+ and columns \d+\.\.\d+ go out of the GAME_AREA, rows 1\.\.21 and columns 1\.\.30$/m, [ $SCR, 6 ] ] }
        [ 'top', 'ROW=0 COL=1 WIDTH=1 HEIGHT=1' ], [ 'left', 'ROW=1 COL=0 WIDTH=1 HEIGHT=1' ],
        [ 'bottom', 'ROW=1 COL=1 WIDTH=1 HEIGHT=22' ], [ 'right', 'ROW=1 COL=1 WIDTH=31 HEIGHT=1' ] ),

    # frames and sequences
    [ 'frames-btile-sequence', sub { add_lines( $_[0], $BT, 'END_BTILE', 'SEQUENCE NAME=S FRAMES=0,1' ) },
        qr/^SEQUENCE: .*, line 14: 'S': there is no frame 1: with FRAMES 1 they are 0\.\.0$/m, [ $BT, 14 ] ],
    [ 'frames-sprite-sequence', sub { add_lines( $_[0], $SPR, 'END_SPRITE', 'SEQUENCE NAME=S FRAMES=3' ) },
        qr/^SEQUENCE: .*, line 22: 'S': there is no frame 3: with FRAMES 1/m, [ $SPR, 22 ] ],
    [ 'frames-patch', sub { patch( $_[0], 'BTILE NAME=Block', 'BTILE', 'SEQUENCE NAME=S FRAMES=2' ) },
        qr/^SEQUENCE: .*, line 2: 'S': there is no frame 2/m, [ 'patches/map/P.gdata', 2 ] ],
    [ 'frames-list', sub { add_lines( $_[0], $SPR, 'END_SPRITE', 'SEQUENCE NAME=S FRAMES=0;0' ) },
        qr/^SEQUENCE: .*, line 22: FRAMES must be numbers of frames separated by commas, not '0;0'$/m, [ $SPR, 22 ] ],
    [ 'frames-steady', sub { hero( $_[0], 'STEADY_FRAMES UP=0 DOWN=1' ) },
        qr/^STEADY_FRAMES: .*, line 12: DOWN=1: sprite 'Hero' has only the frames 0\.\.0$/m, [ $HERO, 12 ] ],
    [ 'frames-steady-patch', sub { patch( $_[0], 'HERO NAME=Hero', 'HERO', 'STEADY_FRAMES LEFT=5' ) },
        qr/^STEADY_FRAMES: .*, line 2: LEFT=5: sprite 'Hero' has only/m, [ 'patches/map/P.gdata', 2 ] ],
    [ 'frames-bullet', sub { hero( $_[0], "$bullet SPRITE=Hero SPRITE_FRAME_RIGHT=1" ) },
        qr/^BULLET: .*, line 12: SPRITE_FRAME_RIGHT=1: sprite 'Hero' has only the frames 0\.\.0$/m, [ $HERO, 12 ] ],
    [ 'undef-sequence-btile', sub { $anim->( $_[0], 0 ); edit_file( $_[0], $SCR, qr/SEQUENCE=Still/, 'SEQUENCE=Stil' ) },
        qr/^DECORATION: .*, line 6: Screen 'Main': undefined SEQUENCE 'Stil': btile 'Block' has Still$/m, [ $SCR, 6 ] ],
    [ 'undef-sequence-btile-none', sub { screen( $_[0], 'OBSTACLE NAME=A BTILE=Block ROW=2 COL=2 ANIMATION_DELAY=2 SEQUENCE_DELAY=2 SEQUENCE=S' ) },
        qr/^OBSTACLE: .*, line 6: Screen 'Main': undefined SEQUENCE 'S': btile 'Block' has none$/m, [ $SCR, 6 ] ],

    # the DATASET of a BTILE
    ( map { my $d = $_; [ "btile-dataset-$d", sub { zx128( $_[0] ); add_lines( $_[0], $BT, 'ROWS', "DATASET $d" ) },
            qr/^DATASET: .*, line 3: the value must be a number or 'home', not '$d'$/m, [ $BT, 3 ] ] } qw( HOME foo ) ),

    # limits
    [ 'crumb-types-17', sub { gc( $_[0], map { "CRUMB_TYPE NAME=T$_ BTILE=Block" } 1 .. 17 ) },
        qr/^CRUMB_TYPE: .*, line 23: 17 crumb types in the game, the maximum is 16$/m, [ $GC, 23 ] ],
    [ 'hotzones-256', sub { screen( $_[0], ( 'HOTZONE NAME=H ROW=1 COL=1 WIDTH=1 HEIGHT=1' ) x 256 ) },
        qr/^HOTZONE: .*, line 261: 256 hotzones in screen 'Main', the maximum is 255$/m, [ $SCR, 261 ] ],
    [ 'screens-256', sub { my $s = slurp( "$_[0]/build/game_data/$SCR" ); write_file( $_[0], 'map/More.gdata', join( '', map { $s =~ s/Main/S$_/r } 1 .. 255 ) ) },
        qr/^SCREEN: .*, line 1525: 256 screens in the game, the maximum is 255$/m, [ 'map/More.gdata', 1525 ] ],

    # two elements with the name that a rule uses
    [ 'same-name-btile', sub { screen( $_[0], sprintf( $wall, 2, 2 ), sprintf( $wall, 3, 3 ) ); main_rule( $_[0], 'DO DISABLE_BTILE Wall' ) },
        qr/^RULE: .*, line 4: DO DISABLE_BTILE: screen 'Main' has 2 btiles with the name 'Wall', and the rule would reach only the last one/m, [ $RULE, 4 ] ],
    [ 'same-name-hotzone', sub { screen( $_[0], ( 'HOTZONE NAME=H ROW=1 COL=1 WIDTH=1 HEIGHT=1' ) x 2 ); main_rule( $_[0], 'CHECK HERO_OVER_HOTZONE H', 'DO END_OF_GAME' ) },
        qr/^RULE: .*, line 4: CHECK HERO_OVER_HOTZONE: screen 'Main' has 2 hotzones with the name 'H'/m, [ $RULE, 4 ] ],
    [ 'same-name-enemy', sub { screen( $_[0], ( "ENEMY NAME=E SPRITE=Hero $enemy" ) x 3 ); main_rule( $_[0], 'DO ENABLE_ENEMY E' ) },
        qr/^RULE: .*, line 4: DO ENABLE_ENEMY: screen 'Main' has 3 enemies with the name 'E'/m, [ $RULE, 4 ] ],

    # images
    [ 'png-fgcolor', sub { sprite_png( $_[0], "PNG_DATA $region FGCOLOR=FEFEFE" ) },
        qr/^PNG_DATA: .*, line 6: FGCOLOR must be a colour of the ZX, RRGGBB in hexadecimal: .*, not 'FEFEFE'$/m, [ $SPR, 6 ] ],
    [ 'png-fgcolor-mixed', sub { sprite_png( $_[0], "PNG_DATA $region FGCOLOR=C0FF00" ) }, qr/^PNG_DATA: .*, line 6: FGCOLOR must be a colour of the ZX/m, [ $SPR, 6 ] ],
    [ 'png-sprite-region', sub { sprite_png( $_[0], 'PNG_DATA ' . $region =~ s/XPOS=0/XPOS=9/r . ' FGCOLOR=FFFFFF' ) },
        qr{^PNG_DATA: .*, line 6: PNG file game_data/png/a\.png is 16x8, the region 8x8 at 9,0 does not fit$}m, [ $SPR, 6 ] ],
    [ 'png-mask-region', sub { png( $_[0] ); add_lines( $_[0], $SPR, 'ROWS', 'PNG_MASK ' . $region =~ s/HEIGHT=8/HEIGHT=9/r . ' MASKCOLOR=ff0000' ) },
        qr{^PNG_MASK: .*, line 3: PNG file game_data/png/a\.png is 16x8, the region 8x9 at 0,0 does not fit$}m, [ $SPR, 3 ] ],
    [ 'png-btile-file', sub { btile_png( $_[0], 'PNG_DATA ' . $region =~ s/FILE=\S+/FILE=game_data\/png\/No.png/r ) },
        qr{^PNG_DATA: .*, line \d+: could not load PNG file \S*game_data/png/No\.png$}m, [ $BT, 5 ] ],
    [ 'png-sprite-file', sub { sprite_png( $_[0], 'PNG_DATA ' . $region =~ s/FILE=\S+/FILE=game_data\/png\/No.png/r . ' FGCOLOR=FFFFFF' ) },
        qr{^PNG_DATA: .*, line 6: could not load PNG file \S*game_data/png/No\.png$}m, [ $SPR, 6 ] ],
    [ 'png-mask-file', sub { png( $_[0] ); add_lines( $_[0], $SPR, 'ROWS', 'PNG_MASK ' . $region =~ s/FILE=\S+/FILE=game_data\/png\/No.png/r . ' MASKCOLOR=ff0000' ) },
        qr{^PNG_MASK: .*, line 3: could not load PNG file \S*game_data/png/No\.png$}m, [ $SPR, 3 ] ],
    [ 'png-btile-region', sub { btile_png( $_[0], 'PNG_DATA ' . $region =~ s/XPOS=0/XPOS=16/r ) },
        qr{^PNG_DATA: .*, line 5: PNG file game_data/png/a\.png is 16x8, the region 8x8 at 16,0 does not fit$}m, [ $BT, 5 ] ],
    [ 'png-btile-region-rotated', sub { btile_png( $_[0], 'PNG_DATA ' . $region =~ s/XPOS=0/XPOS=8/r . ' PNG_ROTATE=1' ) },
        qr{^PNG_DATA: .*, line 5: PNG file game_data/png/a\.png is 8x16 when rotated, the region 8x8 at 8,0 does not fit$}m, [ $BT, 5 ] ],

    # names in the rules that the game does not have
    [ 'name-game-flag', sub { main_rule( $_[0], 'CHECK GAME_FLAG_IS_SET F_NOPE', 'DO END_OF_GAME' ) },
        qr/^RULE: .*, line 4: CHECK GAME_FLAG_IS_SET: unknown game flag 'F_NOPE': use F_GAME_OVER, .* or a number$/m, [ $RULE, 4 ] ],
    [ 'name-loop-flag', sub { main_rule( $_[0], 'CHECK LOOP_FLAG_IS_RESET F_GAME_OVER', 'DO END_OF_GAME' ) },
        qr/^RULE: .*, line 4: CHECK LOOP_FLAG_IS_RESET: unknown loop flag 'F_GAME_OVER': use F_LOOP_REDRAW_HERO, /m, [ $RULE, 4 ] ],
    [ 'name-event', sub { events( $_[0], 'CHECK GAME_EVENT_HAPPENED (E_HERO_DIED|E_NOPE)', 'DO END_OF_GAME' ) },
        qr/^RULE: .*, line 3: CHECK GAME_EVENT_HAPPENED: unknown event 'E_NOPE': use E_HERO_WAS_HIT, /m, [ $RULE, 3 ] ],
    [ 'name-item', sub { inventory( $_[0] ); screen( $_[0], 'ITEM NAME=Heart BTILE=Block ROW=2 COL=2' ); main_rule( $_[0], 'CHECK ITEM_IS_OWNED Heart', 'DO END_OF_GAME' ) },
        qr/^RULE: .*, line 4: CHECK ITEM_IS_OWNED: unknown item 'Heart': use INVENTORY_ITEM_HEART, INVENTORY_ALL_ITEMS_MASK or a number$/m, [ $RULE, 4 ] ],
    ( map { my ( $case, $value, $name ) = @$_; [ "name-item-hyphen-$case", sub { inventory( $_[0] ); screen( $_[0], 'ITEM NAME=my-key BTILE=Block ROW=2 COL=2', 'ITEM NAME=Ball BTILE=Block ROW=2 COL=4' ); main_rule( $_[0], "DO ADD_TO_INVENTORY $value" ) },
        qr/^RULE: .*, line 4: DO ADD_TO_INVENTORY: unknown item '$name': use INVENTORY_ITEM_BALL, INVENTORY_ALL_ITEMS_MASK or a number\. To be used here, the name of an item can't have a hyphen, .*: change 'my-key'$/m, [ $RULE, 4 ] ] }
        [ 'same', 'INVENTORY_ITEM_MY-KEY', 'INVENTORY_ITEM_MY' ], [ 'underscore', 'INVENTORY_ITEM_MY_KEY', 'INVENTORY_ITEM_MY_KEY' ] ),
    [ 'name-item-num', sub { inventory( $_[0] ); screen( $_[0], 'ITEM NAME=Heart BTILE=Block ROW=2 COL=2' ); main_rule( $_[0], 'DO ADD_TO_INVENTORY INVENTORY_ITEM_HEART_NUM' ) },
        qr/^RULE: .*, line 4: DO ADD_TO_INVENTORY: unknown item 'INVENTORY_ITEM_HEART_NUM'/m, [ $RULE, 4 ] ],
    [ 'name-item-none', sub { main_rule( $_[0], 'DO REMOVE_FROM_INVENTORY INVENTORY_ITEM_NOPE' ) },
        qr/^RULE: .*, line 4: DO REMOVE_FROM_INVENTORY: unknown item 'INVENTORY_ITEM_NOPE': the game has no items$/m, [ $RULE, 4 ] ],
    [ 'name-item-crumb', sub { gc( $_[0], 'CRUMB_TYPE NAME=Pill BTILE=Block REQUIRED_ITEMS=INVENTORY_ITEM_NOPE' ) },
        qr/^CRUMB_TYPE: .*, line 7: REQUIRED_ITEMS: unknown item 'INVENTORY_ITEM_NOPE'/m, [ $GC, 7 ] ],
    # (an event misspelt in the SOUND line is found here too)
    [ 'name-sound', sub { gc( $_[0], 'SOUND ENEMY_KILED=BEEPFX_HIT_1' ); events( $_[0], 'DO PLAY_SOUND SOUND_ENEMY_KILLED' ) },
        qr/^RULE: .*, line 3: DO PLAY_SOUND: unknown sound 'SOUND_ENEMY_KILLED': use SOUND_ENEMY_KILED or a number$/m, [ $RULE, 3 ] ],
    [ 'name-sound-none', sub { events( $_[0], 'DO PLAY_SOUND SOUND_NOPE' ) },
        qr/^RULE: .*, line 3: DO PLAY_SOUND: unknown sound 'SOUND_NOPE': the game has no sounds$/m, [ $RULE, 3 ] ],
    [ 'name-sound-event', sub { gc( $_[0], 'SOUND ENEMY-KILLED=BEEPFX_HIT_1' ) },
        qr/^SOUND: .*, line 7: ENEMY-KILLED must be a name of letters, digits and '_'$/m, [ $GC, 7 ] ],
    [ 'name-song', sub { zx128( $_[0] ); gc( $_[0], 'TRACKER TYPE=arkos2', song( $_[0] ) ); main_rule( $_[0], 'DO TRACKER_SELECT_SONG nope' ) },
        qr/^RULE: .*, line 4: DO TRACKER_SELECT_SONG: unknown song 'nope': use s or a number$/m, [ $RULE, 4 ] ],
    [ 'name-song-in-game', sub { zx128( $_[0] ); gc( $_[0], 'TRACKER TYPE=arkos2 IN_GAME_SONG=nope', song( $_[0] ) ) },
        qr/^TRACKER: .*, line 7: IN_GAME_SONG: unknown song 'nope'$/m, [ $GC, 7 ] ],
    [ 'name-song-label', sub { zx128( $_[0] ); gc( $_[0], 'TRACKER TYPE=arkos2', song( $_[0] ) =~ s/NAME=s/NAME=tune/r ) },
        qr{^TRACKER_SONG: .*, line 8: file game_data/music/s\.asm has no label '_tracker_song_tune'}m, [ $GC, 8 ] ],
    ( map { my ( $directive, $args ) = @$_; [ 'name-chars-' . lc( $directive ), sub { gc( $_[0], "$directive NAME=my-name $args" ) },
            qr/^$directive: .*, line 7: NAME must be a name of letters, digits and '_'.*, not 'my-name'$/m, [ $GC, 7 ] ] }
        [ 'GAME_FUNCTION', 'TYPE=MENU' ], [ 'TRACKER_SONG', 'FILE=a.asm' ], [ 'CRUMB_TYPE', 'BTILE=Block' ] ),
    [ 'name-chars-function', sub { main_rule( $_[0], 'DO CALL_CUSTOM_FUNCTION NAME=1st' ) },
        qr/^RULE: .*, line 4: DO CALL_CUSTOM_FUNCTION: NAME must be a name of letters, digits and '_', and can't start with a digit, not '1st'$/m, [ $RULE, 4 ] ],

    # colours, and lists of words
    [ 'colour-attr', sub { edit_file( $_[0], $BT, qr/INK_YELLOW/, 'INK_YELOW' ) },
        qr/^ATTR: .*, line 13: the value must be a number, or names joined by '\|': .* The colours are BLACK, .*; it is 'INK_YELOW \| PAPER_BLACK'$/m, [ $BT, 13 ] ],
    [ 'colour-attr-fg', sub { edit_file( $_[0], $BT, qr/INK_YELLOW/, 'FG_YELLOW' ) }, qr/^ATTR: .*, line 13: the value must be a number, or names/m, [ $BT, 13 ] ],
    [ 'colour-enemy', sub { screen( $_[0], enemy_with( 'COLOR', 'RED' ) ) }, qr/^ENEMY: .*, line 6: COLOR must be a number, or names joined by '\|': INK_<colour>, .*; it is 'RED'$/m, [ $SCR, 6 ] ],
    [ 'colour-default-bg', sub { edit_file( $_[0], $GC, qr/PAPER_BLACK/, 'PAPR_BLACK' ) },
        qr/^DEFAULT_BG_ATTR: .*, line 5: the value must be a number, or names joined by '\|': .*BG_BRIGHT_<colour>\. The colours are/m, [ $GC, 5 ] ],
    [ 'colour-default-bg-no-bar', sub { edit_file( $_[0], $GC, qr/ \| PAPER_BLACK/, ' PAPER_BLACK' ) }, qr/^DEFAULT_BG_ATTR: .*, line 5: the value must be/m, [ $GC, 5 ] ],
    [ 'colour-gamearea', sub { gc( $_[0], 'COLOR MODE=MONO GAMEAREA_ATTR=INK_NOPE' ) }, qr/^COLOR: .*, line 7: GAMEAREA_ATTR must be a number, or names/m, [ $GC, 7 ] ],
    [ 'word-movement', sub { screen( $_[0], enemy_with( 'MOVEMENT', 'FOO' ) ) }, qr/^ENEMY: .*, line 6: MOVEMENT must be LINEAR, not 'FOO'$/m, [ $SCR, 6 ] ],
    [ 'word-define-type', sub { screen( $_[0], 'DEFINE NAME=W DIGRAPH=WW BTILE=Block TYPE=FOO' ) },
        qr/^DEFINE: .*, line 6: TYPE must be one of DECORATION, OBSTACLE, HARMFUL, not 'FOO'$/m, [ $SCR, 6 ] ],

    # 1 row of 3 columns: lines of 48
    [ 'length-btile-pixels', sub { edit_file( $_[0], $BT, qr/COLS\t1/, "COLS\t3" ); add_lines( $_[0], $BT, 'END_BTILE', ( 'ATTR INK_RED' ) x 2 ) },
        qr/^BTILE: .*, line 1: Btile 'Block': PIXELS lines should be of length 48 \(COLS x 16\), not 16$/m, [ $BT, 1 ] ],
    [ 'length-sprite-pixels', sub { edit_file( $_[0], $SPR, qr/COLS\t1/, "COLS\t3" ) },
        qr/^SPRITE: .*, line 1: Sprite 'Hero': PIXELS lines should be of length 48 \(COLS x 16\), not 16$/m, [ $SPR, 1 ] ],
    [ 'length-sprite-mask', sub { edit_file( $_[0], $SPR, qr/MASK\t######\.\.\.\.######/, "MASK\t####" ) },
        qr/^SPRITE: .*, line 1: Sprite 'Hero': MASK lines should be of length 16 \(COLS x 16\), not 4$/m, [ $SPR, 1 ] ],
    [ 'count-sprite-pixels', sub { edit_file( $_[0], $SPR, qr/^\tPIXELS\t.*\n/m, '' ) },
        qr/^SPRITE: .*, line 1: Sprite 'Hero' should have 8 PIXELS elements$/m, [ $SPR, 1 ] ],

    # a patch can't change the name of a BTile or a screen
    ( map { my ( $what, $name ) = @$_; [ 'patch-name-' . lc( $what ), sub { patch( $_[0], "$what NAME=$name", $what, 'NAME Other' ) },
            qr/^PATCH_$what: .*, line 2: a patch can't change the NAME of \L$what\E '$name' to 'Other'$/m, [ 'patches/map/P.gdata', 2 ] ] }
        [ 'BTILE', 'Block' ], [ 'SCREEN', 'Main' ] ),
);

# what is missing in the whole game has no line
my %NO_LINE = map { $_ => 1 } qw( missing-zx-target missing-inventory-area missing-title-area custom-function-check-and-do
    no-game-area no-screen-initial no-default-bg-attr no-hero );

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
        like( $res->{err}, qr/^\w+: \S+, line \d+: /m, "T-datagen-04-$id: message names a file and a line" )
            if not $where and not $NO_LINE{ $id };
        unlike( $res->{err}, qr/\.p[lm] line \d+/, "T-datagen-04-$id: no message of Perl" );
    }
}

# on cpc6128 a SCREEN without DATASET is an error, as on zx128 (#536); and
# BEEPFX_* are of the ZX
for my $case ( [ 'cpc6128-no-dataset', 'cpc6128', sub { edit_file( $_[0], $SCR, qr/^\tDATASET.*\n/m, '' ) },
                 qr/^SCREEN: .*Main\.gdata, line 1: screen 'Main' has no numeric DATASET \('home'\): on zx128 and cpc6128 every SCREEN needs DATASET <n>/m ],
               [ 'cpc464-no-dataset', 'cpc464', sub { edit_file( $_[0], $SCR, qr/^\tDATASET.*\n/m, '' ) } ],
               [ 'cpc-position-col', 'cpc464', sub { screen( $_[0], sprintf( $wall, 24, 40 ) ) }, qr/^OBSTACLE: .*, line 6: 'Wall': COL=40 is out of the screen, COL must be 0\.\.39$/m ],
               [ 'cpc-position', 'cpc464', sub { game_area( $_[0], 24, 39 ); screen( $_[0], sprintf( $wall, 24, 39 ), enemy_with( 'XMAX', 330 ), 'HOTZONE NAME=H X=312 Y=192 PIX_WIDTH=16 PIX_HEIGHT=100' ) } ],	# the ends don't fit in the ZX's type
               [ 'cpc-beepfx', 'cpc464', sub { events( $_[0], 'DO PLAY_SOUND BEEPFX_SHOT_1' ) }, qr/^RULE: .*, line 3: DO PLAY_SOUND: unknown sound 'BEEPFX_SHOT_1'/m ] ) {
    my ( $id, $platform, $edit, $msg ) = @$case;
    my $tmp = make_game();
    edit_file( $tmp, $GC, qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\t$platform" );
    $edit->( $tmp );
    my $res = run_datagen( $tmp, platform => $platform );
    if ( defined( $msg ) ) {
        isnt( $res->{status}, 0, "T-datagen-04-$id: datagen fails" );
        like( $res->{err}, $msg, "T-datagen-04-$id: the message" );
    } else {
        is( $res->{status}, 0, "accepted: $id" ) or diag( $res->{err} );
    }
}

# the names of the engine's flags and events are those of its header (#536)
{
    my $h = slurp( "$FindBin::Bin/../../engine/include/rage1/game_state.h" );
    for my $c ( [ 'game flag', 'F_GAME_' ], [ 'loop flag', 'F_LOOP_' ], [ 'event', 'E_' ] ) {
        my ( $kind, $prefix ) = @$c;
        is_deeply( $RAGE::Datagen::FlowRules::ENGINE_NAMES{ $kind }, [ $h =~ /^#define\s+($prefix\w+)/mg ], "the names of a $kind" );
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
    # #536
    [ 'the edges of the screen', sub { game_area( $_[0], 23, 31 ); screen( $_[0], sprintf( $wall, 23, 31 ), sprintf( $wall, 0, 0 ), 'HOTZONE NAME=H X=248 Y=184 PIX_WIDTH=8 PIX_HEIGHT=8',
        'BACKGROUND BTILE=Block ROW=1 COL=1 WIDTH=30 HEIGHT=21', "ENEMY NAME=E SPRITE=Hero $enemy" =~ s/XMAX=100 YMAX=8/XMAX=255 YMAX=191/r ) } ],
    [ 'only a part in the GAME_AREA', sub { screen( $_[0], 'HOTZONE NAME=H X=247 Y=175 PIX_WIDTH=9 PIX_HEIGHT=9', 'HOTZONE NAME=L X=0 Y=0 PIX_WIDTH=9 PIX_HEIGHT=9',
        "ENEMY NAME=E SPRITE=Hero $enemy" =~ s/XMAX=100/XMAX=255/r, "ENEMY NAME=L SPRITE=Hero $enemy" =~ s/XMIN=\d+/XMIN=0/r ) } ],
    # games have these: SP1 cuts the enemy, and the ends fit in a pos_int_t
    [ 'an enemy and hotzones that end out of the screen', sub { screen( $_[0], enemy_with( 'YMAX', 192 ), enemy_with( 'YMAX', 255 ) =~ s/XMAX=100/XMAX=255/r,
        'HOTZONE NAME=H X=80 Y=168 PIX_WIDTH=16 PIX_HEIGHT=32', 'HOTZONE NAME=L ROW=20 COL=31 WIDTH=1 HEIGHT=12' ) } ],
    ( map { my ( $id, $asm ) = @$_; [ "the label of a song: $id", sub { zx128( $_[0] ); my $song = song( $_[0] ); write_file( $_[0], 'music/s.asm', $asm ); gc( $_[0], 'TRACKER TYPE=arkos2', $song ) } ] }
        [ 'defc', "public _tracker_song_s\ndefc _tracker_song_s = Start\nStart:\n" ], [ 'equ', "public _tracker_song_s\n_tracker_song_s equ Start\nStart:\n" ], [ 'include', "\tinclude \"other.asm\"\n" ] ),
    [ 'an area of one cell', sub { gc( $_[0], 'LIVES_AREA TOP=0 LEFT=9 BOTTOM=0 RIGHT=9' ) } ],
    [ '16 crumb types', sub { gc( $_[0], map { "CRUMB_TYPE NAME=T$_ BTILE=Block" } 1 .. 16 ) } ],
    [ '255 hotzones', sub { screen( $_[0], ( 'HOTZONE NAME=H ROW=1 COL=1 WIDTH=1 HEIGHT=1' ) x 255 ) } ],
    [ 'a screen called __EVENTS__', sub { edit_file( $_[0], $SCR, qr/^\tNAME\t\tMain$/m, "\tNAME\t\t__EVENTS__" ); edit_file( $_[0], $GC, qr/INITIAL=Main/, 'INITIAL=__EVENTS__' );
        patch( $_[0], 'SCREEN NAME=__EVENTS__', 'SCREEN', 'HOTZONE NAME=H ROW=2 COL=2 WIDTH=1 HEIGHT=1' ) } ],
    [ '255 screens', sub { my $s = slurp( "$_[0]/build/game_data/$SCR" ); write_file( $_[0], 'map/More.gdata', join( '', map { $s =~ s/Main/S$_/r } 1 .. 254 ) ) } ],
    [ 'two btiles with a name that no rule uses', sub { screen( $_[0], sprintf( $wall, 2, 2 ), sprintf( $wall, 3, 3 ) ); main_rule( $_[0], 'DO END_OF_GAME' ) } ],
    [ 'BTILE DATASET (128K)', sub { zx128( $_[0] ); add_lines( $_[0], $BT, 'ROWS', 'DATASET home' ) } ],
    [ 'the frames of a sequence, STEADY_FRAMES and BULLET', sub { add_lines( $_[0], $SPR, 'END_SPRITE', 'SEQUENCE NAME=S FRAMES=0,0' ); hero( $_[0], 'STEADY_FRAMES UP=0', "$bullet SPRITE=Hero SPRITE_FRAME_UP=0" ) } ],
    [ 'the region of a rotated image', sub { btile_png( $_[0], 'PNG_DATA ' . $region =~ s/YPOS=0/YPOS=8/r . ' PNG_ROTATE=1' ) } ],
    [ 'the colours of an image', sub { sprite_png( $_[0], "PNG_DATA $region FGCOLOR=ffFFff" ) } ],
    [ 'names, numbers and expressions in the rules', sub {
        gc( $_[0], 'SOUND hero_hit=BEEPFX_HIT_1 ENEMY_KILLED=3' );
        inventory( $_[0] );
        screen( $_[0], 'ITEM NAME=Key BTILE=Block ROW=2 COL=2' );
        hero( $_[0], "$bullet SPRITE=Hero WEAPON_ITEM=Key INITIALLY_ENABLED=0" );
        events( $_[0], 'CHECK GAME_EVENT_HAPPENED E_HERO_DIED | 0x40', 'CHECK GAME_FLAG_IS_SET (F_GAME_OVER|F_GAME_END)', 'CHECK LOOP_FLAG_IS_SET 0x02', 'CHECK ITEM_IS_OWNED WEAPON_ITEM',
            'CHECK ITEM_IS_NOT_OWNED INVENTORY_ITEM_KEY|0x0002U', 'CHECK ITEM_IS_OWNED (1<<INVENTORY_ITEM_KEY_NUM)', 'DO PLAY_SOUND SOUND_HERO_HIT', 'DO PLAY_SOUND BEEPFX_SHOT_1', 'DO PLAY_SOUND 3', 'DO ADD_TO_INVENTORY INVENTORY_ALL_ITEMS_MASK' ) } ],
    [ 'the colours of ATTR and DEFAULT_BG_ATTR', sub { edit_file( $_[0], $BT, qr/ATTR\t.*/, "ATTR\t( INK_RED|PAPER_BLUE | BRIGHT|FLASH )" );
        add_lines( $_[0], $BT, 'END_BTILE' ); edit_file( $_[0], $GC, qr/INK_WHITE \| PAPER_BLACK/, 'FG_BRIGHT_WHITE | BG_BLACK' ); gc( $_[0], 'COLOR MODE=mono GAMEAREA_ATTR=0x47' ) } ],
    [ 'an ATTR and a DEFAULT_BG_ATTR that are expressions', sub { edit_file( $_[0], $BT, qr/ATTR\t.*/, "ATTR\tINK_RED + 8*(1<<1)" ); edit_file( $_[0], $GC, qr/PAPER_BLACK/, '(1<<3)' ) } ],
    [ 'the COLOR of an ENEMY with BRIGHT, and a number', sub { screen( $_[0], enemy_with( 'COLOR', 'INK_RED|BRIGHT' ), enemy_with( 'COLOR', '0x42' ) ) } ],
    [ 'an ITEM with a hyphen in its name', sub { inventory( $_[0] ); screen( $_[0], 'ITEM NAME=my-key BTILE=Block ROW=2 COL=2' ) } ],
    [ 'FRAMES with a comma at the end', sub { add_lines( $_[0], $SPR, 'END_SPRITE', 'SEQUENCE NAME=S FRAMES=0,0,' ) } ],
    [ 'another name in PATCH_SPRITE and PATCH_HERO', sub { patch( $_[0], 'SPRITE NAME=Hero', 'SPRITE', 'NAME Other' ); write_file( $_[0], 'patches/heroes/P.gdata', "PATCH_HERO NAME=Hero\n\tNAME Other\nEND_HERO\n" ) } ],
    [ 'MOVEMENT and TYPE in small letters', sub { screen( $_[0], enemy_with( 'MOVEMENT', 'linear' ), 'DEFINE NAME=W DIGRAPH=WW BTILE=Block TYPE=obstacle' ) } ],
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

# with nothing of it in the GAME_AREA there is a warning, which is not an error (#536)
my @warned = (
    [ 'row', 'DECORATION', 'DECORATION NAME=D BTILE=Block ROW=22 COL=1' ], [ 'col', 'OBSTACLE', sprintf( $wall, 1, 31 ) ],
    [ 'left', 'HARMFUL', 'HARMFUL NAME=F BTILE=Block ROW=1 COL=0' ], [ 'crumb', 'CRUMB', 'CRUMB NAME=C1 TYPE=Pill ROW=1 COL=31' ],
    [ 'item given by a rule', 'ITEM', 'ITEM NAME=Key BTILE=Block ROW=0 COL=0', 'DO ADD_TO_INVENTORY INVENTORY_ITEM_KEY' ],
    [ 'hotzone', 'HOTZONE', 'HOTZONE NAME=H X=248 Y=8 PIX_WIDTH=8 PIX_HEIGHT=8' ],
    [ 'enemy', 'ENEMY', enemy_with( 'XMIN', 248 ) =~ s/XMAX=\d+/XMAX=250/r ],
    [ 'on the CPC', 'OBSTACLE', sprintf( $wall, 1, 39 ), undef, 'cpc464' ],
);
for my $case ( @warned ) {
    my ( $name, $what, $line, $rule, $platform ) = @$case;
    my $tmp = make_game();
    edit_file( $tmp, $GC, qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\t$platform" ) if defined( $platform );
    gc( $tmp, 'CRUMB_TYPE NAME=Pill BTILE=Block' );
    inventory( $tmp );
    screen( $tmp, $line );
    main_rule( $tmp, $rule ) if defined( $rule );
    my $res = run_datagen( $tmp, defined( $platform ) ? ( platform => $platform ) : () );
    is( $res->{status}, 0, "warned: $name: accepted" ) or diag( $res->{err} );
    like( $res->{err}, qr/^Warning: $what: \S*\Q$SCR\E, line 6: '\w+': nothing of it is in the GAME_AREA, rows 1\.\.21 and columns 1\.\.30$/m, "warned: $name: the message" );
    unlike( $res->{err}, qr/errors were found/, "warned: $name: not counted as an error" );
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
        like( $res->{err}, qr/SINGLE_USE_BLOB: .*, line \d+: s1: COMPRESS=1 can only be used in 128K mode games/, "rejected: SUB COMPRESS=1 ($platform): message" );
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
        like( $res->{err}, qr/^Game Config: PLATFORM cpc464: a game with SUBs \(SINGLE_USE_BLOB\) cannot have a LOADING_SCREEN yet: remove one of them, or build it for the cpc6128$/m,
            "rejected: SUB and LOADING_SCREEN ($platform): message" );
    }
}

done_testing();
