package RAGE::Datagen::FlowRules;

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
## RAGE::Datagen::FlowRules — flow-rule validation/compilation, deduplication
## and C emission for datagen (Task 6, Stage 2 extraction).  Moved verbatim from
## tools/datagen.pl; the shared globals live in the RAGE::Datagen::Context
## object ($ctx), threaded in as the first positional arg of each sub and
## reached as $ctx->{all_rules}, $ctx->{all_screens}, $ctx->{game_events_rule_table},
## $ctx->{screen_name_to_index}, $ctx->{dataset_dependency},
## $ctx->{check_custom_function_id}, $ctx->{check_custom_functions},
## $ctx->{action_custom_function_id}, $ctx->{action_custom_functions},
## $ctx->{max_flow_var_id}, $ctx->{game_config}, $ctx->{syntax} and the per-dataset
## C emit accumulator $ctx->{c_dataset_lines}.  add_build_feature is imported
## from RAGE::Datagen::BuildFeatures; Compare comes from Data::Compare (the rule
## deduplication primitive).  The $check_data_output_format /
## $action_data_output_format struct-initializer tables, used only by the
## emitters here, are module-private lexicals (moved verbatim).  Behaviour (and
## emitted bytes — including rule dedup ordering) is unchanged.
##
## Exported: find_existing_rule_index, validate_and_compile_rule,
## check_flow_rule_name_is_known, check_flow_rule_events_are_seen (parse-time),
## check_names, check_rule_names (when all is read),
## generate_flow_rules, generate_game_events_rule_table (emit-time).
## generate_rule_checks and generate_rule_actions are internal helpers.
##
################################################################################

use strict;
use warnings;
use utf8;

use Data::Compare;
use RAGE::Datagen::Arguments qw( parse_arguments );
use RAGE::Datagen::BuildFeatures qw( add_build_feature );
use RAGE::Datagen::CpcColours qw( hw_ink_of_fw fw_of_color_name is_color_map_key );

use Exporter 'import';
our @EXPORT_OK = qw(
    find_existing_rule_index validate_and_compile_rule
    generate_flow_rules generate_game_events_rule_table
    check_flow_rule_name_is_known check_flow_rule_events_are_seen
    check_names check_rule_names
);

# struct initializer formats depending on the check and action names
my $check_data_output_format = {
    GAME_FLAG_IS_SET		=> ".data.flag_state.flag = %s",
    GAME_FLAG_IS_RESET		=> ".data.flag_state.flag = %s",
    LOOP_FLAG_IS_SET		=> ".data.flag_state.flag = %s",
    LOOP_FLAG_IS_RESET		=> ".data.flag_state.flag = %s",
    USER_FLAG_IS_SET		=> ".data.flag_state.flag = %s",
    USER_FLAG_IS_RESET		=> ".data.flag_state.flag = %s",
    LIVES_EQUAL			=> ".data.lives.count = %s",
    LIVES_MORE_THAN		=> ".data.lives.count = %s",
    LIVES_LESS_THAN		=> ".data.lives.count = %s",
    ENEMIES_ALIVE_EQUAL		=> ".data.enemies.count = %s",
    ENEMIES_ALIVE_MORE_THAN	=> ".data.enemies.count = %s",
    ENEMIES_ALIVE_LESS_THAN	=> ".data.enemies.count = %s",
    ENEMIES_KILLED_EQUAL	=> ".data.enemies.count = %s",
    ENEMIES_KILLED_MORE_THAN	=> ".data.enemies.count = %s",
    ENEMIES_KILLED_LESS_THAN	=> ".data.enemies.count = %s",
    CALL_CUSTOM_FUNCTION	=> ".data.custom = %s",
    ITEM_IS_OWNED		=> ".data.item.item_id = %s",
    HERO_OVER_HOTZONE		=> ".data.hotzone.num_hotzone = %s",
    SCREEN_FLAG_IS_SET		=> ".data.flag_state.flag = %s",
    SCREEN_FLAG_IS_RESET	=> ".data.flag_state.flag = %s",
    FLOW_VAR_EQUAL		=> ".data.flow_var = %s",
    FLOW_VAR_MORE_THAN		=> ".data.flow_var = %s",
    FLOW_VAR_LESS_THAN		=> ".data.flow_var = %s",
    GAME_TIME_EQUAL		=> ".data.game_time.seconds = %s",
    GAME_TIME_MORE_THAN		=> ".data.game_time.seconds = %s",
    GAME_TIME_LESS_THAN		=> ".data.game_time.seconds = %s",
    GAME_EVENT_HAPPENED		=> ".data.game_event.event = %s",
    ITEM_IS_NOT_OWNED		=> ".data.item.item_id = %s",
};

my $action_data_output_format = {
    SET_USER_FLAG		=> ".data.user_flag.flag = %s",
    RESET_USER_FLAG		=> ".data.user_flag.flag = %s",
    INC_LIVES			=> ".data.lives.count = %s",
    PLAY_SOUND			=> ".data.play_sound.sound_id = %s",
    CALL_CUSTOM_FUNCTION	=> ".data.custom = %s",
    END_OF_GAME			=> ".data.unused = %d",
    WARP_TO_SCREEN		=> ".data.warp_to_screen = %s",
    ENABLE_HOTZONE		=> ".data.hotzone.num_hotzone = %d",
    DISABLE_HOTZONE		=> ".data.hotzone.num_hotzone = %d",
    ENABLE_BTILE		=> ".data.btile.num_btile = %d",
    DISABLE_BTILE		=> ".data.btile.num_btile = %d",
    ADD_TO_INVENTORY		=> ".data.item.item_id = %s",
    REMOVE_FROM_INVENTORY	=> ".data.item.item_id = %s",
    SET_SCREEN_FLAG		=> ".data.screen_flag = %s",
    RESET_SCREEN_FLAG		=> ".data.screen_flag = %s",
    FLOW_VAR_STORE		=> ".data.flow_var = %s",
    FLOW_VAR_INC		=> ".data.flow_var = %s",
    FLOW_VAR_ADD		=> ".data.flow_var = %s",
    FLOW_VAR_DEC		=> ".data.flow_var = %s",
    FLOW_VAR_SUB		=> ".data.flow_var = %s",
    TRACKER_SELECT_SONG		=> ".data.tracker_song.num_song = %s",
    TRACKER_MUSIC_STOP		=> ".data.unused = %d",
    TRACKER_MUSIC_START		=> ".data.unused = %d",
    TRACKER_PLAY_FX		=> ".data.tracker_fx.num_effect = %s",
    HERO_ENABLE_WEAPON		=> ".data.unused = %d",
    HERO_DISABLE_WEAPON		=> ".data.unused = %d",
    ENABLE_ENEMY		=> ".data.enemy.num_enemy = %d",
    DISABLE_ENEMY		=> ".data.enemy.num_enemy = %d",
    CPC_SET_INK			=> ".data.cpc_ink = %s",
};

# the CHECKs and DOs whose value is, or has, a name of these kinds (check_names, #536)
my %NAME_KIND = (
    ( map { ( "GAME_FLAG_$_" => 'game flag', "LOOP_FLAG_$_" => 'loop flag' ) } qw( IS_SET IS_RESET ) ),
    ( map { $_ => 'item' } qw( ITEM_IS_OWNED ITEM_IS_NOT_OWNED ADD_TO_INVENTORY REMOVE_FROM_INVENTORY ) ),
    GAME_EVENT_HAPPENED		=> 'event',
    PLAY_SOUND			=> 'sound',
    TRACKER_SELECT_SONG		=> 'song',
);

# the names of the engine (engine/include/rage1/game_state.h)
our %ENGINE_NAMES = (
    'game flag'	=> [ qw( F_GAME_OVER F_GAME_END F_GAME_GOT_ALL_ITEMS F_GAME_ALL_ENEMIES_KILLED F_GAME_START ) ],
    'loop flag'	=> [ qw( F_LOOP_REDRAW_HERO F_LOOP_WARP_TO_SCREEN F_LOOP_PLAY_BEEPER_FX F_LOOP_PLAY_TRACKER_FX ) ],
    event	=> [ qw( E_HERO_WAS_HIT E_ENEMY_WAS_HIT E_ITEM_WAS_GRABBED E_CRUMB_WAS_GRABBED E_HERO_DIED E_BULLET_WAS_SHOT ) ],
);

# reports the names in $value, which goes to the C source as it is (a name, a
# number or an expression), that the game doesn't have: they would only fail in
# the C compiler (#536).  Called when all is read.  Returns the number of errors
sub check_names {
    my ( $ctx, $kind, $value, $where ) = @_;
    my $game = $ctx->{game_config};
    my @valid = @{ $ENGINE_NAMES{ $kind } // [] };
    my %also;		# valid too, but not in the message
    my $note = '';
    if ( $kind eq 'item' ) {
        my @names = map { $_->{'name'} } @{ $ctx->{all_items} };
        # a name with a hyphen is accepted, but it is not a name in C
        @valid = map { 'INVENTORY_ITEM_' . uc( $_ ) } grep { !/\W/a } @names;
        push @valid, 'INVENTORY_ALL_ITEMS_MASK' if @names;
        my $bad = join( ', ', map { "'$_'" } grep { /\W/a } @names );
        $note = ". To be used here, the name of an item can't have a hyphen, only letters, digits and '_': change $bad" if $bad ne '';
        my $bullet = ( $ctx->{hero} // {} )->{'bullet'} // {};
        $also{'WEAPON_ITEM'} = 1 if defined( $bullet->{'weapon_item'} );
        # the number of an item is not its flag, but (1<<..._NUM) is
        @also{ map { $_ . '_NUM' } keys( %also ), @valid } = () if index( $value, '<<' ) >= 0;
    } elsif ( $kind eq 'sound' ) {
        @valid = map { 'SOUND_' . uc( $_ ) } sort keys %{ $game->{'sounds'} // {} };
        # the sound effects of z88dk
        @also{ grep { index( $_, 'BEEPFX_' ) == 0 } $value =~ /\w+/g } = () if ( $game->{'platform'} // '' ) !~ /^cpc/;
    } elsif ( $kind eq 'song' ) {
        my $tracker = $game->{'tracker'} // {};
        my @songs = map { $_->{'name'} } @{ $tracker->{'songs'} // [] };
        return 0 if not @songs;		# reported by check_game_config_is_valid
        @valid = @songs;
        @also{ 'TRACKER_IN_GAME_SONG', map { 'TRACKER_SONG_' . uc( $_ ) } @songs } = ();
        delete $also{'TRACKER_IN_GAME_SONG'} if not defined( $tracker->{'in_game_song'} );
        return 0 if grep { $value eq $_ } @songs;	# (a name can begin with a digit)
    }
    $also{ $_ } = 1 foreach @valid;
    my $errors = 0;
    foreach my $name ( grep { /^[A-Za-z_]/ and not exists( $also{ $_ } ) } $value =~ /\w+/g ) {
        warn "$where: unknown $kind '$name': " . ( @valid ? 'use ' . join( ', ', @valid ) . ' or a number' : "the game has no ${kind}s" ) . "$note\n";
        $errors++;
    }
    return $errors;
}

# the same for the names in the rules
sub check_rule_names {
    my $ctx = shift;
    my $errors = 0;
    $errors += check_names( $ctx, @$_ ) foreach @{ $ctx->{rule_names} // [] };
    return $errors;
}

# the number, in the lists of its screen, of the HOTZONE, BTILE or ENEMY that a
# rule names.  A rule with WHEN GAME_EVENT is run in all the screens, so it can't
# name one; and with two of the same name the rule would reach the last one only
# (#536)
sub element_index {
    my ( $ctx, $screen_name, $what, $name, $where ) = @_;
    die "$where can't be in a rule with WHEN GAME_EVENT, which runs in all the screens: a $what belongs to one screen. " .
        "Set a user flag here (DO SET_USER_FLAG), and look at it with CHECK USER_FLAG_IS_SET in a rule of the screen\n"
        if not defined( $screen_name );
    my $screen = $ctx->{all_screens}[ $ctx->{screen_name_to_index}{ $screen_name } ];
    my $index = $screen->{"${what}_name_to_index"}{ $name };
    defined( $index ) or
        die "$where: undefined $what '$name'\n";
    my $list = { hotzone => 'hotzones', btile => 'btiles', enemy => 'enemies' }->{ $what };
    my @same = grep { $_->{'name'} eq $name } @{ $screen->{ $list } };
    ( @same == 1 ) or
        die "$where: screen '$screen_name' has " . scalar( @same ) . " $list with the name '$name', and the rule would reach only the last one: give them different names\n";
    return $index;
}

# the value of a CHECK GAME_EVENT_HAPPENED as WHEN GAME_EVENT would have it, for
# the messages: E_A|E_B is E_A E_B.  undef for other expressions
sub when_events {
    my $value = shift;
    return ( $value =~ /^[\w\s|()]+$/ ? join( ' ', $value =~ /\w+/g ) : undef );
}

sub find_existing_rule_index {
    my $ctx = shift;
    my $rule = shift;
    foreach my $i ( 0 .. ( scalar( @{ $ctx->{all_rules} } ) - 1 ) ) {
        return $i if Compare( $rule, $ctx->{all_rules}[ $i ] );
    }
    return undef;
}

sub validate_and_compile_rule {
    my $ctx = shift;
    my $rule = shift;

    # validate rule
    my $screen = $rule->{'screen'};
    my $screen_where = delete( $rule->{'screen_where'} );
    my ( $events, $events_where ) = @{ delete( $rule->{'events'} ) // [] };
    if ( defined( $events ) ) {
        # WHEN GAME_EVENT: the rule works in all the screens (#543)
        defined( $screen ) and
            die "RULE: $screen_where: a rule with WHEN GAME_EVENT works in the whole game and can't have a SCREEN: take out the line SCREEN $screen. " .
                "If it is for that screen only, set a user flag here (DO SET_USER_FLAG), and look at it with CHECK USER_FLAG_IS_SET in a rule of the screen\n";
    } else {
        defined( $screen ) or
            die "Rule has no SCREEN\n";
        if ( not exists( $ctx->{screen_name_to_index}{ $screen } ) ) {
            die "Screen '$screen' is not defined\n" if $screen ne '__EVENTS__';
            # how the rules of the events were written before #543
            my ( $value ) = map { $_->[1] } grep { $_->[0] eq 'GAME_EVENT_HAPPENED' } map { [ split( ' ', $_, 2 ) ] } @{ $rule->{'check'} // [] };
            my $names = when_events( $value // '' );
            my $when = ( defined( $rule->{'when'} ) ? ', of WHEN ' . uc( $rule->{'when'} ) : '' );	# it was ignored
            die "RULE: $screen_where: there is no SCREEN __EVENTS__: write WHEN GAME_EVENT " .
                ( defined( $names ) ? "$names in place of this line$when and of CHECK GAME_EVENT_HAPPENED $value\n" :
                    "ANY in place of this line" . ( $when =~ s/^,/ and/r ) . "\n" );
        }
        defined( $rule->{'when'} ) or
            die "Rule has no WHEN clause\n";
        my $when = $rule->{'when'};
        grep { $when eq $_ } @{ $ctx->{syntax}->{'valid_whens'} } or
            die "WHEN must be one of ".join( ", ", map { uc } @{ $ctx->{syntax}->{'valid_whens'} } ).", GAME_EVENT <event>\n";
    }

    # we explictly allow rules with no checks, which are run always
#    defined( $rule->{'check'} ) and scalar( @{ $rule->{'check'} } ) or
#        die "At least one CHECK clause must be specified\n";

    defined( $rule->{'do'} ) and scalar( @{ $rule->{'do'} } ) or
        die "At least one DO clause must be specified\n";

    # do any special filtering of values

    # where each CHECK and DO is, only for the messages: identical rules must
    # be found identical, wherever they are
    my @check_where = @{ delete( $rule->{'check_where'} ) // [] };
    my @do_where = @{ delete( $rule->{'do_where'} ) // [] };

    # check filtering
    foreach my $chk ( @{ $rule->{'check'} } ) {
        $chk =~ m/^(\w+)\s*(.*)$/;
        my ( $check, $check_data ) = ( $1, $2 );
        my $where = shift( @check_where );
        # (reported by check_flow_rule_name_is_known)
        next if not exists( $check_data_output_format->{ $check } );
        $check_data = parse_arguments( "CHECK $check", $check_data, $where );
        push @{ $ctx->{rule_names} }, [ $NAME_KIND{ $check }, $check_data, "RULE: $where: CHECK $check" ]
            if exists( $NAME_KIND{ $check } );

        # hotzone filtering
        if ( $check =~ /^HERO_OVER_HOTZONE$/ ) {
            $check_data = element_index( $ctx, $rule->{'screen'}, 'hotzone', $check_data, "RULE: $where: CHECK $check" );
        }

        # check custom function filtering
        if ( $check =~ /^CALL_CUSTOM_FUNCTION/ ) {
            my $vars = $check_data;
            my $index;
            if ( defined( $ctx->{check_custom_function_id}{ $vars->{'name'} } ) ) {
                $index = $ctx->{check_custom_function_id}{ $vars->{'name'} };
            } else {
                $index = scalar( @{ $ctx->{check_custom_functions} } );
                $ctx->{check_custom_function_id}{ $vars->{'name'} } = $index;
                push @{ $ctx->{check_custom_functions} }, {
                    index		=> $index,
                    function		=> $vars->{'name'},
                };
            }
            $check_data = sprintf( "{ .function_id = %d, .param = %s }", $index, $vars->{'param'} || 0 );
        }

        # flow_vars specifics
        if ( $check =~ /^FLOW_VAR/ ) {
            my $vars = $check_data;
            if ( not defined( $ctx->{max_flow_var_id} ) or ( $vars->{'var_id'} > $ctx->{max_flow_var_id} ) ) {
                $ctx->{max_flow_var_id} = $vars->{'var_id'};
            }
            $check_data = sprintf( "{ .var_id = %s, .value = %s }",
                $vars->{'var_id'}, $vars->{'value'} );
            add_build_feature( $ctx, 'FLOW_VARS' );
        }

        # game_time specifics
        if ( $check =~ /^GAME_TIME_/ ) {
            add_build_feature( $ctx, 'GAME_TIME' );
        }

        # regenerate the check with filtered data
        $chk = sprintf( "%s\t%s", $check, $check_data );
    }

    # the events of WHEN GAME_EVENT are the first check, none for ANY (#543)
    if ( length( $events // '' ) ) {
        push @{ $ctx->{rule_names} }, [ 'event', $events, "RULE: $events_where: WHEN GAME_EVENT" ];
        unshift @{ $rule->{'check'} }, "GAME_EVENT_HAPPENED\t$events";
    }

    # action filtering
    foreach my $do ( @{ $rule->{'do'} } ) {
        $do =~ m/^(\w+)\s*(.*)$/;
        my ( $action, $action_data ) = ( $1, $2 );
        my $where = shift( @do_where );
        next if not exists( $action_data_output_format->{ $action } );
        $action_data = parse_arguments( "DO $action", $action_data, $where );
        push @{ $ctx->{rule_names} }, [ $NAME_KIND{ $action }, $action_data, "RULE: $where: DO $action" ]
            if exists( $NAME_KIND{ $action } );

        # hotzone filtering
        if ( $action =~ /^(ENABLE|DISABLE)_HOTZONE$/ ) {
            $action_data = element_index( $ctx, $rule->{'screen'}, 'hotzone', $action_data, "RULE: $where: DO $action" );
        }

        # warp_to_screen filtering
        if ( $action =~ /^WARP_TO_SCREEN$/ ) {
            my $vars = $action_data;
            my @flag_list;
            if ( not defined( $vars->{'dest_hero_x'} ) ) {
                push @flag_list, 'ACTION_WARP_TO_SCREEN_KEEP_HERO_X';
            }
            if ( not defined( $vars->{'dest_hero_y'} ) ) {
                push @flag_list, 'ACTION_WARP_TO_SCREEN_KEEP_HERO_Y';
            }
            my $flags = ( scalar( @flag_list ) ? join( " | ", @flag_list ) : 0 );
            exists( $ctx->{screen_name_to_index}{ $vars->{'dest_screen'} } ) or
                die "RULE: $where: DO $action: undefined DEST_SCREEN '$vars->{'dest_screen'}'\n";
            # for check_positions_are_valid (Validate.pm)
            push @{ $ctx->{hero_positions} }, [ $vars->{'dest_hero_x'}, $vars->{'dest_hero_y'}, "RULE: $where: DO $action" ];
            $action_data = sprintf( "{ .num_screen = %d, .hero_x = %s, .hero_y = %s, .flags = %s }",
                $ctx->{screen_name_to_index}{ $vars->{'dest_screen'} },
                ( $vars->{'dest_hero_x'} || 0 ), ( $vars->{'dest_hero_y'} || 0 ),
                $flags,
            );
        }

        # btile filtering
        if ( $action =~ /^(ENABLE|DISABLE)_BTILE$/ ) {
            my $name = $action_data;
            $action_data = element_index( $ctx, $rule->{'screen'}, 'btile', $name, "RULE: $where: DO $action" );
            # the action keeps the index in a uint8_t (.data.btile.num_btile, #501)
            ( $action_data <= 255 ) or
                die "RULE: $where: DO $action: btile '$name' is btile number $action_data of the screen, but $action can only reach the first 256 (0..255): move its line before the others\n";
        }

        # enemy filtering
        if ( $action =~ /^(ENABLE|DISABLE)_ENEMY$/ ) {
            $action_data = element_index( $ctx, $rule->{'screen'}, 'enemy', $action_data, "RULE: $where: DO $action" );
        }

        # set/reset screen flag filtering
        if ( $action =~ /^(SET|RESET)_SCREEN_FLAG$/ ) {
            my $vars = $action_data;
            exists( $ctx->{screen_name_to_index}{ $vars->{'screen'} } ) or
                die "RULE: $where: DO $action: undefined SCREEN '$vars->{'screen'}'\n";
            $action_data = sprintf( "{ .num_screen = %d, .flag = %s }",
                $ctx->{screen_name_to_index}{ $vars->{'screen'} },
                $vars->{'flag'},
            );
        }

        # custom action function filtering
        if ( $action =~ /^CALL_CUSTOM_FUNCTION/ ) {
            my $vars = $action_data;
            my $index;
            if ( defined( $ctx->{action_custom_function_id}{ $vars->{'name'} } ) ) {
                $index = $ctx->{action_custom_function_id}{ $vars->{'name'} };
            } else {
                $index = scalar( @{ $ctx->{action_custom_functions} } );
                $ctx->{action_custom_function_id}{ $vars->{'name'} } = $index;
                push @{ $ctx->{action_custom_functions} }, {
                    index		=> $index,
                    function		=> $vars->{'name'},
                };
            }
            $action_data = sprintf( "{ .function_id = %d, .param = %s }", $index, $vars->{'param'} || 0 );
        }

        # flow_vars specifics
        if ( $action =~ /^FLOW_VAR/ ) {
            my $vars = $action_data;
            if ( not defined( $ctx->{max_flow_var_id} ) or ( $vars->{'var_id'} > $ctx->{max_flow_var_id} ) ) {
                $ctx->{max_flow_var_id} = $vars->{'var_id'};
            }
            $action_data = sprintf( "{ .var_id = %s, .value = %s }",
                $vars->{'var_id'}, $vars->{'value'} // 0 );
            add_build_feature( $ctx, 'FLOW_VARS' );
        }

        # CPC_SET_INK (#433): PEN=<0..15>|BORDER, FW=<firmware colour 0..26>
        # or a CPC_COLOR_MAP colour name; the colour as the gate array ink
        # number the engine writes, the border as gate array pen 16.  A name
        # stays a name until the rule is emitted: a CPC_COLOR_MAP in a
        # game_config patch is read after the flow rules
        if ( $action =~ /^CPC_SET_INK$/ ) {
            my $vars = $action_data;
            my $pen = uc( $vars->{'pen'} );
            ( $pen eq 'BORDER' or ( $pen =~ /^\d+$/ and $pen <= 15 ) ) or
                die "RULE: $where: DO $action: PEN must be a pen 0..15 or BORDER (got '$vars->{'pen'}')\n";
            my $fw = uc( $vars->{'fw'} );
            my $ink;
            if ( $fw =~ /^\d+$/ and $fw <= 26 ) {
                $ink = sprintf( '0x%02x', hw_ink_of_fw( $fw ) );
            } elsif ( $fw =~ /^[A-Z_]+$/ and is_color_map_key( $fw ) ) {
                $ink = $fw;
            } else {
                die "RULE: $where: DO $action: FW must be a CPC firmware colour 0..26 or a colour name (BLACK, BLUE, RED, MAGENTA, GREEN, CYAN, YELLOW, WHITE, with or without BRIGHT_) (got '$vars->{'fw'}')\n";
            }
            # #441: the pens and where they are, for the pen range of the
            # CPC_MODE (Validate.pm), known at the end
            push @{ $ctx->{cpc_set_ink_actions} }, [ $pen, $where ] if $pen ne 'BORDER';
            $action_data = sprintf( "{ .pen = %d, .hw_ink = %s }", ( $pen eq 'BORDER' ? 16 : $pen ), $ink );
        }

        # regenerate the value with the filtered data
        $do = sprintf( "%s\t%s", $action, $action_data );
    }

    # generate conditional build features for this rule: checks and actions
    foreach my $chk ( @{ $rule->{'check'} } ) {
        my ( $check, $check_data ) = split( /\s+/, $chk );
        my $id = sprintf( 'FLOW_RULE_CHECK_%s', uc( $check ) );
        add_build_feature( $ctx, $id );
    }
    foreach my $do ( @{ $rule->{'do'} } ) {
        $do =~ m/^(\w+)\s*(.*)$/;
        my ( $action, $action_data ) = ( $1, $2 );
        my $id = sprintf( 'FLOW_RULE_ACTION_%s', uc( $action ) );
        add_build_feature( $ctx, $id );
    }

    1;
}

# reports a flow CHECK or DO name that has no entry in the tables above (the
# names the engine implements, RULE_CHECK_* and RULE_ACTION_* in
# engine/include/rage1/flow.h): it would only fail later, in the C compiler
sub check_flow_rule_name_is_known {
    my ( $ctx, $keyword, $text, $file, $line ) = @_;
    my $known = ( $keyword eq 'CHECK' ? $check_data_output_format : $action_data_output_format );
    my ( $name ) = $text =~ m/^(\w+)/;
    if ( not ( defined( $name ) and exists( $known->{ $name } ) ) ) {
        warn "RULE: $file, line $line: unknown $keyword name '" . ( $name // $text ) . "'\n";
        $ctx->{input_errors}++;
    }
}

# reports the GAME_EVENT_HAPPENED checks ($checks: [ event, line ]) of a rule
# of a screen (#539): the engine forgets the events before it runs those rules
# (game_loop.c), so they are never true.  0x40 and 0x80 are not events of the
# engine (E_* in game_state.h): a function of the game can set them in an
# earlier rule, and then the check sees them
sub check_flow_rule_events_are_seen {
    my ( $ctx, $screen, $checks, $file ) = @_;
    return if not defined( $screen );	# WHEN GAME_EVENT
    foreach my $chk ( @$checks ) {
        my ( $event, $line ) = @$chk;
        next if grep { ( /^0x/i ? hex( $_ ) : $_ ) & 0xC0 } $event =~ /\b(0x[0-9a-f]+|\d+)\b/gi;
        warn "RULE: $file, line $line: GAME_EVENT_HAPPENED $event is never true in a rule of a screen ('$screen'): " .
            "write WHEN GAME_EVENT " . ( when_events( $event ) // '<event>' ) . " in place of the SCREEN, the WHEN and this CHECK, or, for this screen only, " .
            "set a user flag in a rule with WHEN GAME_EVENT and look at it here with CHECK USER_FLAG_IS_SET\n";
        $ctx->{input_errors}++;
    }
}

sub generate_rule_checks {
    my ( $ctx, $rule, $index ) = @_;
    my $num_checks = scalar( @{ $rule->{'check'} } );

    return if ( not scalar( @{ $rule->{'check'} } ) );

    my $output = sprintf( "struct flow_rule_check_s flow_rule_checks_%05d[%d] = {\n",
        $index, $num_checks );
    foreach my $ch ( @{ $rule->{'check'} } ) {
        $ch =~ m/^(\w+)\s*(.*)$/;
        my ( $check, $check_data ) = ( $1, $2 );
        $output .= sprintf( "\t{ .type = RULE_CHECK_%s, %s },\n",
            $check,
            sprintf( $check_data_output_format->{ $check }, $check_data || 0 )
        );
    }
    $output .= "};\n\n";
    return $output;
}

sub generate_rule_actions {
    my ( $ctx, $rule, $index ) = @_;
    my $num_actions = scalar( @{ $rule->{'do'} } );

    # a ZX rule whose only actions were CPC_SET_INK (#441) has none
    return '' if not $num_actions;

    my $output = sprintf( "struct flow_rule_action_s flow_rule_actions_%05d[%d] = {\n",
        $index, $num_actions );
    foreach my $ac ( @{ $rule->{'do'} } ) {
        $ac =~ m/^(\w+)\s*(.*)$/;
        my ( $action, $action_data ) = ( $1, $2 );
        # CPC_SET_INK: a colour name, now that the CPC_COLOR_MAP is known
        $action_data =~ s/\.hw_ink = ([A-Z_]+)/sprintf( '.hw_ink = 0x%02x', hw_ink_of_fw( fw_of_color_name( $ctx, $1 ) ) )/e
            if $action eq 'CPC_SET_INK';
        # TRACKER_SELECT_SONG: a song name, now that those of the patches are
        # known (#537), as its index into the songs table
        $action_data = $ctx->{game_config}->{'tracker'}{'song_index'}{ $action_data } // $action_data
            if $action eq 'TRACKER_SELECT_SONG';
        $output .= sprintf( "\t{ .type = RULE_ACTION_%s, %s },\n",
            $action,
            sprintf( $action_data_output_format->{ $action }, $action_data || 0 )
        );
    }
    $output .= "};\n\n";
    return $output;
}

sub generate_flow_rules {
    my $ctx = shift;
    my $dataset = shift;

    # generate the list of dataset rules, return immediately if empty
    my @dataset_rules = map { $ctx->{all_rules}[ $_ ] } @{ $ctx->{dataset_dependency}{ $dataset }{'rules'} };
    return if not scalar( @dataset_rules );

    # file header comments
    push @{ $ctx->{c_dataset_lines}->{ $dataset } }, <<FLOW_DATA_C_1

///////////////////////////////////////////////////////////
//
// Flow data
//
///////////////////////////////////////////////////////////

FLOW_DATA_C_1
;

    # output check and action tables for each rule
    push @{ $ctx->{c_dataset_lines}->{ $dataset } }, sprintf( "// check tables for all dataset rules\n" );
    foreach my $i ( 0 .. scalar( @dataset_rules )-1 ) {
        push @{ $ctx->{c_dataset_lines}->{ $dataset } }, generate_rule_checks( $ctx, $dataset_rules[ $i ], $i );
    }
    push @{ $ctx->{c_dataset_lines}->{ $dataset } }, sprintf( "// action tables for all dataset rules\n" );
    foreach my $i ( 0 .. scalar( @dataset_rules )-1 ) {
        push @{ $ctx->{c_dataset_lines}->{ $dataset } }, generate_rule_actions( $ctx, $dataset_rules[ $i ], $i );
    }

    # output dataset rule table
    if ( scalar( @dataset_rules ) ) {
        push @{ $ctx->{c_dataset_lines}->{ $dataset } }, sprintf(  "// Dataset %s rule table\n\n#define FLOW_NUM_RULES\t%d\n",
            $dataset, scalar( @dataset_rules ) );
        push @{ $ctx->{c_dataset_lines}->{ $dataset } }, "struct flow_rule_s all_flow_rules[ FLOW_NUM_RULES ] = {\n";
        foreach my $i ( 0 .. scalar( @dataset_rules )-1 ) {
            push @{ $ctx->{c_dataset_lines}->{ $dataset } }, "\t{";
            push @{ $ctx->{c_dataset_lines}->{ $dataset } }, sprintf( " .num_checks = %d, .checks = %s,",
                scalar( @{ $dataset_rules[ $i ]{'check'} } ),
                ( scalar( @{ $dataset_rules[ $i ]{'check'} } ) ? sprintf( "&flow_rule_checks_%05d[0]", $i ) : 'NULL' )
            );
            push @{ $ctx->{c_dataset_lines}->{ $dataset } }, sprintf( " .num_actions = %d, .actions = %s,",
                scalar( @{ $dataset_rules[ $i ]{'do'} } ),
                ( scalar( @{ $dataset_rules[ $i ]{'do'} } ) ? sprintf( "&flow_rule_actions_%05d[0]", $i ) : 'NULL' )
            );
            push @{ $ctx->{c_dataset_lines}->{ $dataset } }, " },\n";
        }
        push @{ $ctx->{c_dataset_lines}->{ $dataset } }, "\n};\n\n";
    }
}

# generates the game_events_rule_table
sub generate_game_events_rule_table {
    my $ctx = shift;
    # rule checks and actions have been already generated in the home dataset
    # together with the other datasets. We just output the rule pointers here,
    # as it is already done when generating the rules for each screen

    my $rule_global_to_dataset_index = $ctx->{dataset_dependency}{ 'home' }{'rule_global_to_dataset_index'};

    # flow rules
    push @{ $ctx->{c_dataset_lines}->{ 'home' } }, sprintf( "// Game Events rule table\n" );
    my $num_rules = scalar( @{ $ctx->{game_events_rule_table} } );
    if ( $num_rules ) {
        push @{ $ctx->{c_dataset_lines}->{ 'home' } }, sprintf( "struct flow_rule_s *game_events_rule_table_rules[ %d ] = {\n\t",
            $num_rules );
        push @{ $ctx->{c_dataset_lines}->{ 'home' } }, join( ",\n\t",
            map {
                sprintf( "&all_flow_rules[ %d ]", $rule_global_to_dataset_index->{ $_ } )
            } @{ $ctx->{game_events_rule_table} }
        );
        push @{ $ctx->{c_dataset_lines}->{ 'home' } }, "\n};\n";
        push @{ $ctx->{c_dataset_lines}->{ 'home' } },
            "struct flow_rule_table_s game_events_rule_table = {\n",
            "\t.num_rules = $num_rules,\n",
            "\t.rules = &game_events_rule_table_rules[0]\n",
            "};\n\n";

    } else {
        push @{ $ctx->{c_dataset_lines}->{ 'home' } }, sprintf( "// Game Events rule table has no rules defined\n" );
        push @{ $ctx->{c_dataset_lines}->{ 'home' } },
            "struct flow_rule_table_s game_events_rule_table = { 0, NULL };\n\n";
    }
}

1;
