#!/usr/bin/env perl
# T-datagen-39: the arguments of the directives (#535), the table of
# lib/RAGE/Datagen/Arguments.pm (doc/testing/TEST-PLAN.md §5.1)
#
#   -args     each directive, CHECK and DO that takes arguments: a line with an
#             unknown argument and none of the needed ones is an error that names
#             them, the directive, the file and the line
#   -value    each CHECK and DO that takes one value, and WHEN GAME_EVENT: without it, an error; and
#             each one that takes nothing: with a value, an error
#   -all      every directive of the table has its case above
#   -unused   the arguments that datagen accepted and did not use, and those of
#             another directive, are errors
#   -blank    blanks around '=' or '|' are an error that says so
#   -number   what is not a number, or is out of range, is an error
#   -hex      a game with its numbers in hexadecimal gives the output of the
#             same game with them in decimal
#   -accept   the expressions, the names and the hexadecimal numbers of the rules
#             go to the C source as they are; only $NN changes, C has no such thing
#   -var      VAR_ID goes from 0 to 254, and the highest one gives the number of
#             variables, also in hexadecimal
#   -binary   BINARY_DATA with only OFFSET, or only SIZE, compressed or not

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib", "$FindBin::Bin/../../lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file write_file slurp gen_diff );
use RAGE::Datagen::Arguments;
use GD;
use Test::More;

my %FILE = (
    GAME_CONFIG	=> [ 'game_config/Game.gdata', 'END_GAME_CONFIG', 7 ],
    BTILE	=> [ 'btiles/Block.gdata', 'ROWS', 3 ],
    SPRITE	=> [ 'sprites/Hero.gdata', 'ROWS', 3 ],
    SCREEN	=> [ 'map/Main.gdata', 'END_SCREEN', 6 ],
    HERO	=> [ 'heroes/Hero.gdata', 'END_HERO', 12 ],
);
my $RULE = 'flow/Rule.gdata';

# the base game with <line> in the block of <directive>, "<block> <name>", or in a
# rule of the events; returns the result of datagen, and "<file>, line <n>"
sub with_line {
    my ( $directive, $line ) = @_;
    my $t = make_game();
    my ( $block ) = split( / /, $directive );
    if ( $block =~ /^(CHECK|DO)$/ ) {
        write_file( $t, $RULE, "BEGIN_RULE\n\tSCREEN Main\n\tWHEN GAME_LOOP\n\t$line\n" . ( $block eq 'CHECK' ? "\tDO END_OF_GAME\n" : '' ) . "END_RULE\n" );
        return ( run_datagen( $t ), "$RULE, line 4" );
    }
    if ( $block eq 'WHEN' ) {
        write_file( $t, $RULE, "BEGIN_RULE\n\t$line\n\tDO END_OF_GAME\nEND_RULE\n" );
        return ( run_datagen( $t ), "$RULE, line 2" );
    }
    my ( $file, $before, $n ) = @{ $FILE{ $block } };
    add_lines( $t, $file, $before, $line );
    return ( run_datagen( $t ), "$file, line $n" );
}

# datagen fails on that line, and the message is <text>
sub fails {
    my ( $name, $directive, $line, $text ) = @_;
    my ( $r, $where ) = with_line( $directive, $line );
    isnt( $r->{status}, 0, "$name: '$line' fails" );
    my ( $block, $what ) = split( / /, $directive );
    my $start = ( $block =~ /^(CHECK|DO|WHEN)$/ ? "RULE: build/game_data/$where: $directive: " : "$what: build/game_data/$where: " );
    like( $r->{err}, qr/^\Q$start$text\E/m, "$name: '$line': the message" );
}

# -args: what each one needs
my $AREA = [ qw( TOP LEFT BOTTOM RIGHT ) ];
my $PLACE = [ qw( NAME BTILE ROW COL ) ];
my $REGION = [ qw( FILE XPOS YPOS WIDTH HEIGHT ) ];
my %NEEDS = (
    'BTILE PNG_DATA'		=> $REGION,
    'BTILE CPC_PNG_DATA'	=> $REGION,
    'BTILE SEQUENCE'		=> [ qw( NAME FRAMES ) ],
    'SPRITE PNG_DATA'		=> [ @$REGION, 'FGCOLOR' ],
    'SPRITE PNG_MASK'		=> [ @$REGION, 'MASKCOLOR' ],
    'SPRITE CPC_PNG_DATA'	=> [ @$REGION, 'MASKCOLOR' ],
    'SPRITE SEQUENCE'		=> [ qw( NAME FRAMES ) ],
    'SCREEN DECORATION'		=> $PLACE,
    'SCREEN HARMFUL'		=> $PLACE,
    'SCREEN OBSTACLE'		=> $PLACE,
    'SCREEN ITEM'		=> $PLACE,
    'SCREEN CRUMB'		=> [ qw( NAME TYPE ROW COL ) ],
    'SCREEN ENEMY'		=> [ qw( NAME SPRITE COLOR MOVEMENT XMIN YMIN XMAX YMAX INITX INITY DX DY SPEED_DELAY ANIMATION_DELAY ) ],
    'SCREEN HERO'		=> [ qw( STARTUP_XPOS STARTUP_YPOS ) ],
    'SCREEN HOTZONE'		=> [ 'NAME', 'ROW or Y', 'COL or X', 'WIDTH or PIX_WIDTH', 'HEIGHT or PIX_HEIGHT' ],
    'SCREEN BACKGROUND'		=> [ qw( BTILE ROW COL WIDTH HEIGHT ) ],
    'SCREEN DEFINE'		=> [ qw( NAME DIGRAPH BTILE TYPE ) ],
    'HERO LIVES'		=> [ qw( NUM_LIVES BTILE ) ],
    'HERO DAMAGE_MODE'		=> [],
    'HERO STEADY_FRAMES'	=> [],
    'HERO BULLET'		=> [ qw( SPRITE DX DY DELAY MAX_BULLETS RELOAD_DELAY ) ],
    ( map { ( "GAME_CONFIG ${_}_AREA" => $AREA ) } qw( GAME LIVES INVENTORY DEBUG TITLE ) ),
    'GAME_CONFIG SCREEN'	=> [ 'INITIAL' ],
    'GAME_CONFIG GAME_FUNCTION'	=> [ qw( NAME TYPE ) ],
    'GAME_CONFIG SHARED_BTILE_CELLS'	=> [ 'ENABLED' ],
    'GAME_CONFIG CPC_SCREEN_POSITION'	=> [],
    'GAME_CONFIG CPC_COLOR_MAP'	=> [],
    'GAME_CONFIG LOADING_SCREEN'	=> [ 'PNG or SCR' ],
    'GAME_CONFIG CUSTOM_CHARSET'	=> [ 'FILE' ],
    'GAME_CONFIG BINARY_DATA'	=> [ qw( FILE SYMBOL ) ],
    'GAME_CONFIG CRUMB_TYPE'	=> [ qw( NAME BTILE ) ],
    'GAME_CONFIG TRACKER'	=> [ 'TYPE' ],
    'GAME_CONFIG TRACKER_SONG'	=> [ qw( NAME FILE ) ],
    'GAME_CONFIG TRACKER_FXTABLE'	=> [ 'FILE' ],
    'GAME_CONFIG COLOR'		=> [ 'MODE' ],
    'GAME_CONFIG CUSTOM_STATE_DATA'	=> [ 'SIZE' ],
    'GAME_CONFIG SINGLE_USE_BLOB'	=> [ qw( NAME LOAD_ADDRESS ) ],
    ( map { ( "CHECK FLOW_VAR_$_" => [ qw( VAR_ID VALUE ) ] ) } qw( EQUAL MORE_THAN LESS_THAN ) ),
    ( map { ( "DO FLOW_VAR_$_" => [ qw( VAR_ID VALUE ) ] ) } qw( STORE ADD SUB ) ),
    ( map { ( "DO FLOW_VAR_$_" => [ 'VAR_ID' ] ) } qw( INC DEC ) ),
    'CHECK CALL_CUSTOM_FUNCTION'	=> [ 'NAME' ],
    'DO CALL_CUSTOM_FUNCTION'	=> [ 'NAME' ],
    'DO WARP_TO_SCREEN'		=> [ 'DEST_SCREEN' ],
    'DO SET_SCREEN_FLAG'	=> [ qw( SCREEN FLAG ) ],
    'DO RESET_SCREEN_FLAG'	=> [ qw( SCREEN FLAG ) ],
    'DO CPC_SET_INK'		=> [ qw( PEN FW ) ],
);
foreach my $directive ( sort keys %NEEDS ) {
    my ( $block, $name ) = split( / /, $directive );
    fails( 'T-datagen-39-args', $directive, ( $block =~ /^(CHECK|DO)$/ ? $directive : $name ) . ' FOO=1',
        join( '; ', 'unknown argument FOO', map { / or / ? "exactly one of $_ must be given" : "missing $_ argument" } @{ $NEEDS{ $directive } } ) . ". $name " );
}

# -value
my @VALUE = (
    ( map { ( "CHECK ${_}_FLAG_IS_SET", "CHECK ${_}_FLAG_IS_RESET" ) } qw( GAME LOOP USER SCREEN ) ),
    ( map { ( "CHECK ${_}_EQUAL", "CHECK ${_}_MORE_THAN", "CHECK ${_}_LESS_THAN" ) } qw( LIVES ENEMIES_ALIVE ENEMIES_KILLED GAME_TIME ) ),
    ( map { "CHECK $_" } qw( ITEM_IS_OWNED ITEM_IS_NOT_OWNED HERO_OVER_HOTZONE GAME_EVENT_HAPPENED ) ),
    'WHEN GAME_EVENT',
    ( map { ( "DO ENABLE_$_", "DO DISABLE_$_" ) } qw( HOTZONE BTILE ENEMY ) ),
    ( map { "DO $_" } qw( SET_USER_FLAG RESET_USER_FLAG INC_LIVES PLAY_SOUND ADD_TO_INVENTORY REMOVE_FROM_INVENTORY TRACKER_SELECT_SONG TRACKER_PLAY_FX ) ),
);
my @NOTHING = map { "DO $_" } qw( END_OF_GAME TRACKER_MUSIC_START TRACKER_MUSIC_STOP HERO_ENABLE_WEAPON HERO_DISABLE_WEAPON );
fails( 'T-datagen-39-value', $_, $_, ( split( / / ) )[1] . ' needs a value' ) foreach @VALUE;
fails( 'T-datagen-39-value', $_, "$_ 1", ( split( / / ) )[1] . " takes no value, and it has '1'" ) foreach @NOTHING;

# -all (SOUND and CPC_SOUND_MAP take any event; the ones of @UNNAMED take a value
# without a name, and are in T-datagen-04)
my @UNNAMED = ( 'BTILE ATTR', 'BTILE DATASET', 'HERO COLOR', 'GAME_CONFIG DEFAULT_BG_ATTR' );
is_deeply( [ sort keys %RAGE::Datagen::Arguments::ARGUMENTS ],
    [ sort( keys( %NEEDS ), @VALUE, @NOTHING, @UNNAMED, 'GAME_CONFIG SOUND', 'GAME_CONFIG CPC_SOUND_MAP' ) ], 'T-datagen-39-all: the directives of the table' );

# -unused
my $enemy = 'ENEMY NAME=E SPRITE=Hero COLOR=INK_RED MOVEMENT=LINEAR XMIN=8 YMIN=8 XMAX=100 YMAX=8 INITX=8 INITY=8 DX=1 DY=0 SPEED_DELAY=1 ANIMATION_DELAY=2';
foreach my $c (
    [ 'GAME_CONFIG GAME_FUNCTION', 'GAME_FUNCTION TYPE=MENU NAME=f FILE=f.c', 'FILE' ],
    [ 'GAME_CONFIG CRUMB_TYPE', 'CRUMB_TYPE NAME=Pill BTILE=Block FILE=f.c', 'FILE' ],
    [ 'SCREEN ENEMY', "$enemy ANIMATION_SEQUENCE=Main", 'ANIMATION_SEQUENCE' ],
    [ 'SCREEN ENEMY', "$enemy CAN_CHANGE_STATE=1", 'CAN_CHANGE_STATE' ],
    [ 'SCREEN HOTZONE', 'HOTZONE NAME=H ROW=1 COL=1 WIDTH=1 HEIGHT=1 TYPE=WARP', 'TYPE' ],
    [ 'SCREEN ITEM', 'ITEM NAME=I BTILE=Block ROW=8 COL=8 ACTIVE=1', 'ACTIVE' ],
    [ 'SCREEN ITEM', 'ITEM NAME=I BTILE=Block ROW=8 COL=8 ITEM_ID=1', 'ITEM_ID' ],
    [ 'BTILE PNG_DATA', 'PNG_DATA FILE=a.png XPOS=0 YPOS=0 WIDTH=8 HEIGHT=8 HMIRROR=1', 'HMIRROR' ],
    [ 'SPRITE PNG_DATA', 'PNG_DATA FILE=a.png XPOS=0 YPOS=0 WIDTH=8 HEIGHT=8 FGCOLOR=FFFFFF PNG_HMIRROR=1', 'PNG_HMIRROR' ],
    [ 'DO WARP_TO_SCREEN', 'DO WARP_TO_SCREEN DEST_SCREEN=Main DEST_HER_X=10', 'DEST_HER_X' ],
) {
    my ( $directive, $line, $arg ) = @$c;
    fails( 'T-datagen-39-unused', $directive, $line, "unknown argument $arg. " );
}
foreach my $c ( [ 'GAME_CONFIG', 'HERO NAME=Hero' ], [ 'SPRITE', 'ATTR INK_WHITE' ] ) {
    my ( $r, $where ) = with_line( @$c );
    like( $r->{err}, qr/^Syntax error: build\/game_data\/\Q$where: '$c->[1]' not recognized ($c->[0] section)\E$/m, "T-datagen-39-unused: '$c->[1]' in $c->[0]" );
}

# -blank
foreach my $c (
    [ 'SCREEN DECORATION', 'DECORATION NAME=D BTILE=Block ROW = 8 COL=8', 'ROW', ')' ],
    [ 'SCREEN DECORATION', 'DECORATION NAME=D BTILE=Block ROW= 8 COL=8', 'ROW=', ')' ],
    [ 'GAME_CONFIG COLOR', 'COLOR MODE=MONO GAMEAREA_ATTR=INK_WHITE | PAPER_BLACK', '|', ", such as those around '|')" ],
    [ 'GAME_CONFIG SOUND', 'SOUND HERO_DIED = BEEPFX_NOPE', 'HERO_DIED', ')' ],
    [ 'DO CALL_CUSTOM_FUNCTION', 'DO CALL_CUSTOM_FUNCTION NAME=f PARAM=(1 == 1)', '==', ')' ],
) {
    my ( $directive, $line, $word, $end ) = @$c;
    fails( 'T-datagen-39-blank', $directive, $line, "'$word' is not ARGUMENT=value (there can't be blanks around '=' nor inside a value$end" );
}

# -number
my $block = 'NAME=D BTILE=Block COL=8';
foreach my $c (
    [ 'SCREEN DECORATION', "DECORATION $block ROW=x", 'ROW', 'a number from 0 to 255', 'x' ],
    [ 'SCREEN DECORATION', "DECORATION $block ROW=0xZ", 'ROW', 'a number from 0 to 255', '0xZ' ],
    [ 'SCREEN DECORATION', "DECORATION $block ROW=256", 'ROW', 'a number from 0 to 255', 256 ],
    [ 'SCREEN DECORATION', "DECORATION $block ROW=1.5", 'ROW', 'a number from 0 to 255', '1.5' ],
    [ 'SCREEN OBSTACLE', "OBSTACLE $block ROW=1 ACTIVE=yes CAN_CHANGE_STATE=1", 'ACTIVE', '0 or 1', 'yes' ],
    [ 'SCREEN ENEMY', $enemy =~ s/DX=1/DX=-129/r, 'DX', 'a number from -128 to 127', -129 ],
    [ 'HERO BULLET', 'BULLET SPRITE=Hero DX=1 DY=1 DELAY=0 MAX_BULLETS=0 RELOAD_DELAY=1', 'MAX_BULLETS', 'a number from 1 to 255', 0 ],
    [ 'BTILE PNG_DATA', 'PNG_DATA FILE=a.png XPOS=0 YPOS=0 WIDTH=8 HEIGHT=8 PNG_ROTATE=90', 'PNG_ROTATE', 'a number from 0 to 3', 90 ],
    [ 'GAME_CONFIG SINGLE_USE_BLOB', 'SINGLE_USE_BLOB NAME=s LOAD_ADDRESS=0x10000', 'LOAD_ADDRESS', 'a number from 0 to 65535', '0x10000' ],
    [ 'DO CALL_CUSTOM_FUNCTION', 'DO CALL_CUSTOM_FUNCTION NAME=f PARAM=300', 'PARAM', 'a number from 0 to 255', 300 ],
    [ 'DO WARP_TO_SCREEN', 'DO WARP_TO_SCREEN DEST_SCREEN=Main DEST_HERO_X=900', 'DEST_HERO_X', 'a number from 0 to 639', 900 ],
    [ 'CHECK FLOW_VAR_EQUAL', 'CHECK FLOW_VAR_EQUAL VAR_ID=1 VALUE=0x100', 'VALUE', 'a number from 0 to 255', '0x100' ],
    [ 'DO INC_LIVES', 'DO INC_LIVES 300', 'the value', 'a number from 0 to 255', 300 ],
    [ 'CHECK LIVES_EQUAL', 'CHECK LIVES_EQUAL $100', 'the value', 'a number from 0 to 255', '$100' ],
    [ 'CHECK GAME_TIME_EQUAL', 'CHECK GAME_TIME_EQUAL 65536', 'the value', 'a number from 0 to 65535', 65536 ],
    ( map { [ 'DO FLOW_VAR_INC', "DO FLOW_VAR_INC VAR_ID=$_", 'VAR_ID', 'a number from 0 to 254', $_ ] } 255, 300, '0xFF', 'MY_VAR' ),
) {
    my ( $directive, $line, $arg, $must, $value ) = @$c;
    fails( 'T-datagen-39-number', $directive, $line, "$arg must be $must, not '$value'" );
}

# -hex: the numbers between <> in both ways
{
    my $n = 0;
    my $game = sub {
        my $f = shift;
        my $t = make_game();
        my $lines = sub { map { s/<(\d+)>/$f->( $1 )/ger } @_ };
        my $im = GD::Image->new( 24, 24, 1 );
        $im->filledRectangle( 9, 9, 12, 14, $im->colorAllocate( 255, 255, 255 ) );
        write_file( $t, 'a.png', $im->png );
        write_file( $t, 'b.dat', 'abcdefgh' );
        edit_file( $t, 'btiles/Block.gdata', qr/(^\tPIXELS.*\n|^\tATTR.*\n)+/m, '' );
        add_lines( $t, 'btiles/Block.gdata', 'END_BTILE', $lines->( 'PNG_DATA FILE=game_data/a.png XPOS=<8> YPOS=<8> WIDTH=<8> HEIGHT=<8> PNG_ROTATE=<1>' ) );
        add_lines( $t, 'game_config/Game.gdata', 'END_GAME_CONFIG', $lines->( 'CUSTOM_STATE_DATA SIZE=<10>', 'INVENTORY_AREA TOP=<23> LEFT=<21> BOTTOM=<23> RIGHT=<30>',
            'BINARY_DATA FILE=game_data/b.dat SYMBOL=b OFFSET=<2> SIZE=<3>', 'SINGLE_USE_BLOB NAME=s LOAD_ADDRESS=<49152>' ) );
        add_lines( $t, 'heroes/Hero.gdata', 'END_HERO', $lines->( 'STEADY_FRAMES UP=<0>', 'DAMAGE_MODE HEALTH_MAX=<10> ENEMY_DAMAGE=<2> IMMUNITY_PERIOD=<50>',
            'BULLET SPRITE=Hero DX=<3> DY=<2> DELAY=<1> MAX_BULLETS=<4> RELOAD_DELAY=<10>', 'LIVES NUM_LIVES=<5> BTILE=Block MAX_LIVES=<9>' ) );
        add_lines( $t, 'map/Main.gdata', 'END_SCREEN', $lines->( 'OBSTACLE NAME=O BTILE=Block ROW=<10> COL=<12>', 'ITEM NAME=I BTILE=Block ROW=<11> COL=<13>',
            'HOTZONE NAME=H1 ROW=<10> COL=<9> WIDTH=<2> HEIGHT=<3>', 'HOTZONE NAME=H2 X=<80> Y=<90> PIX_WIDTH=<20> PIX_HEIGHT=<30>', 'HERO STARTUP_XPOS=<100> STARTUP_YPOS=<80>',
            'BACKGROUND BTILE=Block ROW=<10> COL=<10> WIDTH=<12> HEIGHT=<11> PROBABILITY=<128>',
            'ENEMY NAME=E SPRITE=Hero COLOR=INK_RED MOVEMENT=LINEAR XMIN=<16> YMIN=<17> XMAX=<100> YMAX=<101> INITX=<18> INITY=<19> DX=<1> DY=<2> SPEED_DELAY=<3> ANIMATION_DELAY=<12> SEQUENCE_DELAY=<10>' ) );
        my $r = run_datagen( $t );
        is( $r->{status}, 0, 'T-datagen-39-hex: datagen exits 0' ) or diag( $r->{err} );
        is( $r->{err}, '', 'T-datagen-39-hex: no message' );
        return $r->{gen};
    };
    my $dec = $game->( sub { $_[0] } );
    is( gen_diff( $dec, $game->( sub { sprintf( '0x%02X', $_[0] ) } ) ), undef, 'T-datagen-39-hex: 0xNN' );
    is( gen_diff( $dec, $game->( sub { sprintf( '$%02x', $_[0] ) } ) ), undef, 'T-datagen-39-hex: $NN' );
}

# the game_data.c of a game with these lines in a rule of its screen
sub rule_c {
    my ( $name, @lines ) = @_;
    my $t = make_game();
    write_file( $t, $RULE, join( "\n", 'BEGIN_RULE', 'SCREEN Main', 'WHEN GAME_LOOP', @lines, "END_RULE\n" ) );
    my $r = run_datagen( $t );
    is( $r->{status}, 0, "$name: '@lines' is accepted" ) or diag( $r->{err} );
    is( $r->{err}, '', "$name: '@lines': no message" );
    return $r;
}

# -accept: [ line, what is written ]
foreach my $c (
    [ 'CHECK LIVES_EQUAL 0x03', '.data.lives.count = 0x03 }' ],
    [ 'CHECK LIVES_EQUAL $0a', '.data.lives.count = 10 }' ],
    [ 'CHECK LIVES_EQUAL ( 1 + 2 )', '.data.lives.count = ( 1 + 2 ) }' ],
    [ 'CHECK ENEMIES_ALIVE_EQUAL 300', '.data.enemies.count = 300 }' ],
    [ 'CHECK GAME_FLAG_IS_SET F_GAME_END', '.data.flag_state.flag = F_GAME_END }' ],
    [ 'CHECK USER_FLAG_IS_SET 0x01|0x02', '.data.flag_state.flag = 0x01|0x02 }' ],
    [ 'CHECK CALL_CUSTOM_FUNCTION NAME=f PARAM=(1==1)', '.param = (1==1) }' ],
    [ 'DO CALL_CUSTOM_FUNCTION NAME=f PARAM=$10', '.param = 16 }' ],
    [ 'DO PLAY_SOUND BEEPFX_SHOT_1', '.data.play_sound.sound_id = BEEPFX_SHOT_1 }' ],
    [ 'DO SET_SCREEN_FLAG SCREEN=Main FLAG=0x20', '.flag = 0x20 }' ],
    [ 'DO WARP_TO_SCREEN DEST_SCREEN=Main DEST_HERO_X=(10*8)', '.hero_x = (10*8), ' ],
) {
    my ( $line, $want ) = @$c;
    my $r = rule_c( 'T-datagen-39-accept', $line, $line =~ /^CHECK/ ? 'DO END_OF_GAME' : () );
    like( slurp( "$r->{gen}/game_data.c" ), qr/\Q$want\E/, "T-datagen-39-accept: '$line': the C source" );
}

# -var
foreach my $c ( [ '5', 5 ], [ '0x05', 5 ], [ '$fe', 254 ], [ '254', 254 ], [ '0', 0 ] ) {
    my ( $id, $n ) = @$c;
    my $r = rule_c( 'T-datagen-39-var', "DO FLOW_VAR_STORE VAR_ID=$id VALUE=1" );
    like( slurp( "$r->{gen}/game_data.h" ), qr/^#define\s+GAME_NUM_FLOW_VARS\s+@{[ $n + 1 ]}$/m, "T-datagen-39-var: VAR_ID=$id: " . ( $n + 1 ) . ' variables' );
    like( slurp( "$r->{gen}/game_data.c" ), qr/\.var_id = $n, /, "T-datagen-39-var: VAR_ID=$id: variable $n" );
}

# -binary: the bytes that a compressed one has, once unpacked, are those of its
# plain one, so both are compared through the file that is cut
{
    my $binary = sub {
        my ( $file, $args ) = @_;
        my $t = make_game();
        write_file( $t, 'whole.dat', 'abcdefgh' );
        write_file( $t, 'cut.dat', $file );
        add_lines( $t, 'game_config/Game.gdata', 'END_GAME_CONFIG', "BINARY_DATA SYMBOL=blob $args" );
        return run_datagen( $t );
    };
    foreach my $compress ( '', ' COMPRESS=1' ) {
        foreach my $c ( [ 'OFFSET=3', 'defgh' ], [ 'SIZE=3', 'abc' ], [ 'OFFSET=2 SIZE=3', 'cde' ], [ 'OFFSET=7', 'h' ] ) {
            my ( $args, $bytes ) = @$c;
            my $r = $binary->( $bytes, "FILE=game_data/whole.dat $args$compress" );
            is( $r->{status}, 0, "T-datagen-39-binary: $args$compress: datagen exits 0" ) or diag( $r->{err} );
            is( gen_diff( $r->{gen}, $binary->( $bytes, "FILE=game_data/cut.dat$compress" )->{gen} ), undef, "T-datagen-39-binary: $args$compress: its bytes only" );
        }
    }
    foreach my $args ( 'OFFSET=8', 'OFFSET=4 SIZE=5', 'SIZE=9' ) {
        my $r = $binary->( '', "FILE=game_data/whole.dat $args" );
        isnt( $r->{status}, 0, "T-datagen-39-binary: $args, past the end of the file, fails" );
        like( $r->{err}, qr/could not read \d+ bytes from \S+whole\.dat, offset \d+$/m, "T-datagen-39-binary: $args: the message" );
    }
}

done_testing();
