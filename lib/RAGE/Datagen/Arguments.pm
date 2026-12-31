package RAGE::Datagen::Arguments;

################################################################################
##
## RAGE1 - Retro Adventure Game Engine, release 1
## (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
##
## This code is published under a GNU GPL license version 3 or later.  See
## LICENSE file in the distribution for details.
##
################################################################################
##
## RAGE::Datagen::Arguments — the arguments of the .gdata directives (#535): the
## table of those that each directive, CHECK and DO takes, and the only function
## that splits a line of ARG=value into them.  To add an argument, add it to the
## table (doc/design/DATAGEN.md, "Arguments of the directives").
##
## Exported: parse_arguments.
##
################################################################################

use strict;
use warnings;
use utf8;

use RAGE::Datagen::Util qw( optional_hex_decode integer_in_range );
use RAGE::Datagen::ColorTokens qw( resolve_color_tokens );

use Exporter 'import';
our @EXPORT_OK = qw( parse_arguments );

# <name>=<kind> for each argument; '!' after the name: it is needed; <a>/<b>:
# one of the two, and only one.  '=<kind>' alone: the directive takes one value
# without a name; '' : it takes nothing; '*' : it takes any argument (the names
# are those of the game's events).  The kinds:
#   word	any text without blanks
#   name, function, dataset, frames, zxrgb, rgb	see %KINDS
#   <A>|<B>	one of those words, in capitals; the caller gets it so
#   attr	a ZX attribute: INK_<colour>, PAPER_<colour>, BRIGHT, FLASH and
#		numbers, joined by '|' or in a C expression
#   colours	the same, with FG_ and BG_ names too; the caller gets the ZX ones
#   events	names of events (or numbers) separated by blanks, that the caller gets
#		joined by '|', or ANY, that it gets as ''
#   <n>..<m>	a number in that range, decimal or hexadecimal (0xNN, $NN); the
#		caller gets it in decimal
#   ~<m>	what goes to the C source as it is: a number up to <m>, a constant
#		or an expression.  Only a plain number can be checked here
my @COLOURS = qw( BLACK BLUE RED MAGENTA GREEN CYAN YELLOW WHITE );
my $COLOUR  = join( '|', @COLOURS );
my %KINDS   = (		# [ what the value matches, what it must be ]
    word	=> [ qr/./, '' ],
    name	=> [ qr/^\w+$/a, "a name of letters, digits and '_'" ],
    function	=> [ qr/^[A-Za-z_]\w*$/a, "a name of letters, digits and '_', and can't start with a digit" ],
    dataset	=> [ qr/^(home|\d+)$/, "a number or 'home'" ],
    frames	=> [ qr/^\d+(,\d+)*,?$/, 'numbers of frames separated by commas' ],
    zxrgb	=> [ qr/^((00|C0){3}|(00|FF){3})$/i, 'a colour of the ZX, RRGGBB in hexadecimal: each of RR, GG and BB is 00 or C0, or each one is 00 or FF' ],
    rgb		=> [ qr/^[0-9A-F]{6}$/i, 'a colour RRGGBB in hexadecimal' ],
);

my $INK     = join( '|', map { "INK_$_" } @COLOURS );
my $AREA    = 'TOP!=0..255 LEFT!=0..255 BOTTOM!=0..255 RIGHT!=0..255';
my $PLACE   = 'NAME!=word BTILE!=word ROW!=0..255 COL!=0..255';
my $SCENERY = "$PLACE ACTIVE=0..1 CAN_CHANGE_STATE=0..1 SEQUENCE=word SEQUENCE_DELAY=0..255 ANIMATION_DELAY=0..255";
my $REGION  = 'FILE!=word XPOS!=0..65535 YPOS!=0..65535 WIDTH!=1..65535 HEIGHT!=1..65535';
my $MIRROR  = 'HMIRROR=0..1 VMIRROR=0..1';
my $VAR     = 'VAR_ID!=0..254';		# the engine counts the variables in a uint8_t
my $VALUE   = 'VALUE!=~255';
my $FUNC    = 'NAME!=function PARAM=~255';

our %ARGUMENTS = (
    'BTILE PNG_DATA'		=> "$REGION PNG_ROTATE=0..3 PNG_HMIRROR=0..1 PNG_VMIRROR=0..1",
    'BTILE CPC_PNG_DATA'	=> $REGION,
    'BTILE SEQUENCE'		=> 'NAME!=name FRAMES!=frames',
    'BTILE DATASET'		=> '=dataset',
    'BTILE ATTR'		=> '=attr',

    'SPRITE PNG_DATA'		=> "$REGION FGCOLOR!=zxrgb $MIRROR",
    'SPRITE PNG_MASK'		=> "$REGION MASKCOLOR!=zxrgb $MIRROR",
    'SPRITE CPC_PNG_DATA'	=> "$REGION MASKCOLOR!=rgb",
    'SPRITE SEQUENCE'		=> 'NAME!=name FRAMES!=frames',

    'SCREEN DECORATION'		=> $SCENERY,
    'SCREEN HARMFUL'		=> $SCENERY,
    'SCREEN OBSTACLE'		=> $SCENERY,
    'SCREEN ENEMY'		=> "NAME!=word SPRITE!=word COLOR!=attr MOVEMENT!=LINEAR " .
                                   'XMIN!=0..639 YMIN!=0..255 XMAX!=0..639 YMAX!=0..255 INITX!=0..639 INITY!=0..255 ' .
                                   'DX!=-128..127 DY!=-128..127 SPEED_DELAY!=0..255 ANIMATION_DELAY!=0..255 ' .
                                   'ACTIVE=0..1 BOUNCE=0..1 INITIAL_SEQUENCE=word SEQUENCE_A=word SEQUENCE_B=word ' .
                                   'CHANGE_SEQUENCE_HORIZ=0..1 CHANGE_SEQUENCE_VERT=0..1 SEQUENCE_DELAY=0..255',
    'SCREEN HERO'		=> 'STARTUP_XPOS!=0..639 STARTUP_YPOS!=0..255',
    'SCREEN ITEM'		=> 'NAME!=word BTILE!=word ROW!=0..255 COL!=0..255',
    'SCREEN CRUMB'		=> 'NAME!=word TYPE!=word ROW!=0..255 COL!=0..255',
    'SCREEN HOTZONE'		=> 'NAME!=word ROW/Y!=0..255 COL/X!=0..639 WIDTH/PIX_WIDTH!=1..640 HEIGHT/PIX_HEIGHT!=1..255 ' .
                                   'ACTIVE=0..1 CAN_CHANGE_STATE=0..1',
    'SCREEN BACKGROUND'		=> 'BTILE!=word ROW!=0..255 COL!=0..255 WIDTH!=1..255 HEIGHT!=1..255 PROBABILITY=0..255',
    'SCREEN DEFINE'		=> 'NAME!=word DIGRAPH!=word BTILE!=word TYPE!=DECORATION|OBSTACLE|HARMFUL',

    'HERO LIVES'		=> 'NUM_LIVES!=0..255 BTILE!=word MAX_LIVES=1..255',
    'HERO DAMAGE_MODE'		=> 'HEALTH_MAX=0..255 ENEMY_DAMAGE=0..255 IMMUNITY_PERIOD=0..255 HEALTH_DISPLAY_FUNCTION=function',
    'HERO COLOR'		=> "=$INK",
    'HERO STEADY_FRAMES'	=> 'UP=0..255 DOWN=0..255 LEFT=0..255 RIGHT=0..255',
    'HERO BULLET'		=> 'SPRITE!=word DX!=-128..127 DY!=-128..127 DELAY!=0..255 MAX_BULLETS!=1..255 RELOAD_DELAY!=0..255 ' .
                                   'SPRITE_FRAME_UP=0..255 SPRITE_FRAME_DOWN=0..255 SPRITE_FRAME_LEFT=0..255 SPRITE_FRAME_RIGHT=0..255 ' .
                                   'INITIALLY_ENABLED=0..1 WEAPON_ITEM=word AUTOFIRE=0..1 COLOR=' . $INK,

    'GAME_CONFIG DEFAULT_BG_ATTR'	=> '=colours',
    'GAME_CONFIG SCREEN'	=> 'INITIAL!=word',
    'GAME_CONFIG GAME_AREA'	=> $AREA,
    'GAME_CONFIG LIVES_AREA'	=> $AREA,
    'GAME_CONFIG INVENTORY_AREA'	=> $AREA,
    'GAME_CONFIG DEBUG_AREA'	=> $AREA,
    'GAME_CONFIG TITLE_AREA'	=> $AREA,
    'GAME_CONFIG GAME_FUNCTION'	=> 'NAME!=function TYPE!=word CODESET=word',
    'GAME_CONFIG SHARED_BTILE_CELLS'	=> 'ENABLED!=0..1 SIZE=1..16384',
    'GAME_CONFIG CPC_SCREEN_POSITION'	=> 'TOP=0..255 LEFT=0..255',
    'GAME_CONFIG LOADING_SCREEN'	=> 'PNG/SCR!=word WAIT_ANY_KEY=0..1 CPC_MODE=0..2',
    'GAME_CONFIG SOUND'		=> '*',
    'GAME_CONFIG CPC_SOUND_MAP'	=> '*',
    'GAME_CONFIG CPC_COLOR_MAP'	=> join( ' ', map { ( "$_=0..26", "BRIGHT_$_=0..26" ) } qw( BLACK BLUE RED MAGENTA GREEN CYAN YELLOW WHITE ) ),
    'GAME_CONFIG CUSTOM_CHARSET'	=> 'FILE!=word RANGE=word',
    'GAME_CONFIG BINARY_DATA'	=> 'FILE!=word SYMBOL!=function OFFSET=0..16777215 SIZE=1..65535 CODESET=word COMPRESS=0..1',
    'GAME_CONFIG CRUMB_TYPE'	=> 'NAME!=name BTILE!=word REQUIRED_ITEMS=~65535 ACTION_FUNCTION=function CODESET=word',
    'GAME_CONFIG TRACKER'	=> 'TYPE!=word IN_GAME_SONG=word FX_CHANNEL=0..2 FX_VOLUME=0..16',
    'GAME_CONFIG TRACKER_SONG'	=> 'NAME!=name FILE!=word ADDRESS=0..65535',
    'GAME_CONFIG TRACKER_FXTABLE'	=> 'FILE!=word',
    'GAME_CONFIG COLOR'		=> 'MODE!=MONO|FULL GAMEAREA_ATTR=colours RUNTIME_MONO=0..1',
    'GAME_CONFIG CUSTOM_STATE_DATA'	=> 'SIZE!=1..65535',
    'GAME_CONFIG SINGLE_USE_BLOB'	=> 'NAME!=name LOAD_ADDRESS!=0..65535 ORG_ADDRESS=0..65535 RUN_ADDRESS=0..65535 COMPRESS=0..1',

    ( map { ( "CHECK ${_}_IS_SET" => '=~255', "CHECK ${_}_IS_RESET" => '=~255' ) } qw( GAME_FLAG LOOP_FLAG USER_FLAG SCREEN_FLAG ) ),
    ( map { my $op = $_; (
        "CHECK LIVES_$op"		=> '=~255',
        "CHECK ENEMIES_ALIVE_$op"	=> '=~65535',
        "CHECK ENEMIES_KILLED_$op"	=> '=~65535',
        "CHECK GAME_TIME_$op"		=> '=~65535',
        "CHECK FLOW_VAR_$op"		=> "$VAR $VALUE",
    ) } qw( EQUAL MORE_THAN LESS_THAN ) ),
    'CHECK CALL_CUSTOM_FUNCTION'	=> $FUNC,
    'CHECK ITEM_IS_OWNED'	=> '=~65535',
    'CHECK ITEM_IS_NOT_OWNED'	=> '=~65535',
    'CHECK HERO_OVER_HOTZONE'	=> '=word',
    'CHECK GAME_EVENT_HAPPENED'	=> '=~255',

    'WHEN GAME_EVENT'		=> '=events',

    ( map { ( "DO $_" => '' ) } qw( END_OF_GAME TRACKER_MUSIC_START TRACKER_MUSIC_STOP HERO_ENABLE_WEAPON HERO_DISABLE_WEAPON ) ),
    ( map { ( "DO ENABLE_$_" => '=word', "DO DISABLE_$_" => '=word' ) } qw( HOTZONE BTILE ENEMY ) ),
    'DO SET_USER_FLAG'		=> '=~255',
    'DO RESET_USER_FLAG'	=> '=~255',
    'DO INC_LIVES'		=> '=~255',
    'DO PLAY_SOUND'		=> '=~65535',
    'DO CALL_CUSTOM_FUNCTION'	=> $FUNC,
    'DO WARP_TO_SCREEN'		=> 'DEST_SCREEN!=word DEST_HERO_X=~639 DEST_HERO_Y=~255',
    'DO ADD_TO_INVENTORY'	=> '=~65535',
    'DO REMOVE_FROM_INVENTORY'	=> '=~65535',
    'DO SET_SCREEN_FLAG'	=> 'SCREEN!=word FLAG!=~255',
    'DO RESET_SCREEN_FLAG'	=> 'SCREEN!=word FLAG!=~255',
    'DO FLOW_VAR_STORE'		=> "$VAR $VALUE",
    'DO FLOW_VAR_ADD'		=> "$VAR $VALUE",
    'DO FLOW_VAR_SUB'		=> "$VAR $VALUE",
    'DO FLOW_VAR_INC'		=> $VAR,
    'DO FLOW_VAR_DEC'		=> $VAR,
    'DO TRACKER_SELECT_SONG'	=> '=word',
    'DO TRACKER_PLAY_FX'	=> '=~65535',
    'DO CPC_SET_INK'		=> 'PEN!=word FW!=word',
);

# a value of the given kind: ( value, undef ), or ( undef, what it must be )
sub check_value {
    my ( $kind, $value ) = @_;
    if ( $kind =~ /^(-?\d+)\.\.(-?\d+)$/ ) {
        my ( $min, $max ) = ( $1, $2 );
        my $number = optional_hex_decode( $value );
        return ( $number + 0, undef ) if $number =~ /^-?[0-9]+$/ and integer_in_range( $number, $min, $max );
        return ( undef, ( $max - $min == 1 ? "$min or $max" : "a number from $min to $max" ) );
    }
    if ( $kind =~ /^~(\d+)$/ ) {
        my $max = $1;
        my $number = optional_hex_decode( $value );
        return ( undef, "a number from 0 to $max" ) if $number =~ /^[0-9]+$/ and $number > $max;
        # C has no '$NN'
        return ( ( $value =~ /^\$/ ? $number : $value ), undef );
    }
    if ( $kind =~ /^[A-Z_|]+$/ ) {
        my @words = split( /\|/, $kind );
        my ( $word ) = grep { $_ eq uc( $value ) } @words;
        return ( $word, ( defined( $word ) ? undef : ( @words > 1 ? 'one of ' : '' ) . join( ', ', @words ) ) );
    }
    if ( $kind eq 'events' ) {
        return ( '', undef ) if uc( $value ) eq 'ANY';
        my @events = map { ( check_value( '~255', $_ ) )[0] // '' } split( ' ', $value );
        return ( join( '|', @events ), undef )
            if not grep { uc( $_ ) eq 'ANY' or !/^(?:[A-Z_]\w*|0x[0-9A-F]+|\d+)$/ai or /^0x?0*$/i } @events;
        return ( undef, 'one event, or several separated by blanks (E_ITEM_WAS_GRABBED E_CRUMB_WAS_GRABBED), or ANY alone' );
    }
    if ( $kind eq 'attr' or $kind eq 'colours' ) {
        my $attr = ( $kind eq 'attr' ? $value : resolve_color_tokens( $value ) );
        $attr =~ s/\$([0-9a-f]+)/0x$1/gi;
        my $text = $attr =~ s/\s//gr;
        return ( $attr, undef )
            if $text =~ /^[\w()~][\w()|+*&^<>~-]*$/a and $text !~ /[|+]$/ and
                not grep { !/^(?:(?:INK|PAPER)_(?:$COLOUR)|BRIGHT|FLASH|(?:0[xX][0-9A-Fa-f]+|\d+)[uU]?)$/ } $text =~ /\w+/g;
        return ( undef, 'a number, or names joined by \'|\': INK_<colour>, PAPER_<colour>, BRIGHT and FLASH' .
            ( $kind eq 'attr' ? '' : ', or FG_<colour>, BG_<colour>, FG_BRIGHT_<colour> and BG_BRIGHT_<colour>' ) .
            '. The colours are ' . join( ', ', @COLOURS ) );
    }
    my ( $match, $must ) = @{ $KINDS{ $kind } };
    return ( $value =~ $match ? ( $value, undef ) : ( undef, $must ) );
}

# splits the arguments $text of $directive, a key of the table above, given at
# $where ("<file>, line <n>").  Returns { <argument in lower case> => <value>,
# where => $where } (no 'where' with '*'), or the value alone of the directives
# that take one without a name.  Dies if there is an argument that the directive
# does not have, if one that it needs is missing, or if a value is not of its kind
sub parse_arguments {
    my ( $directive, $text, $where ) = @_;
    my $spec = $ARGUMENTS{ $directive };
    my ( $block, $name ) = split( / /, $directive );
    my $error = ( ( grep { $block eq $_ } qw( CHECK DO WHEN ) ) ? "RULE: $where: $directive" : "$name: $where" );

    if ( $spec eq '' ) {
        die "$error: $name takes no value, and it has '$text'\n" if $text ne '';
        return '';
    }
    if ( $spec =~ /^=(.+)/ ) {
        my $kind = $1;
        die "$error: $name needs a value\n" if $text eq '';
        die "$error: $name takes only one value, and it has '$text'\n" if $kind !~ /^(~|attr|colours|events)/ and $text =~ /\s/;
        my ( $value, $must ) = check_value( $kind, $text );
        die "$error: the value must be $must" . ( $must =~ /\. / ? "; it is '$text'" : ", not '$text'" ) . "\n" if defined( $must );
        return $value;
    }

    my ( %kind, @needed, @optional );
    foreach my $arg ( $spec eq '*' ? () : split( / /, $spec ) ) {
        my ( $names, $needed, $kind ) = $arg =~ m{^([\w/]+)(!?)=(.+)$};
        my @names = split( m{/}, $names );
        @kind{ @names } = ( $kind ) x @names;
        push @{ $needed ? \@needed : \@optional }, \@names;
    }

    my ( %args, @errors, $bad_arguments );
    foreach my $word ( split( ' ', $text ) ) {
        my ( $arg, $value ) = split( /=/, $word, 2 );
        $arg = uc( $arg );
        if ( $arg eq '' or not length( $value // '' ) ) {
            push @errors, "'$word' is not ARGUMENT=value (there can't be blanks around '=' nor inside a value" . ( $text =~ /\|/ ? ", such as those around '|')" : ')' );
            $bad_arguments = 1;
            last;	# what follows would only confuse
        }
        if ( not exists( $kind{ $arg } ) and $spec ne '*' ) {
            push @errors, "unknown argument $arg";
            $bad_arguments = 1;
            next;
        }
        if ( $spec eq '*' and $arg !~ /^\w+$/a ) {
            push @errors, "$arg must be $KINDS{name}[1]";
            next;
        }
        my $must;
        ( $args{ lc( $arg ) }, $must ) = check_value( $kind{ $arg } // 'word', $value );
        push @errors, "$arg must be $must" . ( $must =~ /\. / ? "; it is '$value'" : ", not '$value'" ) if defined( $must );
    }
    if ( not grep { /^'/ } @errors ) {
        foreach my $names ( @needed ) {
            next if 1 == grep { exists( $args{ lc( $_ ) } ) } @$names;
            push @errors, ( @$names > 1 ? 'exactly one of ' . join( ' or ', @$names ) . ' must be given' : "missing $names->[0] argument" );
            $bad_arguments = 1;
        }
    }
    if ( @errors ) {
        my $takes = join( ', and ',
            ( @needed ? 'needs ' . join( ', ', map { join( ' or ', @$_ ) } @needed ) : () ),
            ( @optional ? 'can have ' . join( ', ', map { @$_ } @optional ) : () ) );
        die "$error: " . join( '; ', @errors ) . ( $bad_arguments && $takes ? ". $name $takes" : '' ) . "\n";
    }

    return { %args, ( $spec eq '*' ? () : ( where => $where ) ) };
}

1;
