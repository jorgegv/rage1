#!/usr/bin/env perl
# T-datagen-05: parser edge cases (doc/testing/TEST-PLAN.md §5.1)
#
# Most cases build a variant of a game and a reference written the plain way
# and require identical generated output: a trailing comment, odd whitespace,
# a '\' line continuation, CRLF line endings and a comment-only file must not
# change anything.  Then: values with spaces and '=' inside a quoted TITLE are
# kept; '//' always starts a comment (doc/design/DATAGEN.md: "Comments start with //
# and go through end of line"), so inside a TITLE it cuts the line and gives a
# syntax error with file and line; a rule or a patch read before the screen it
# names gives a clear error.  A KEY=VALUE value is split on the first '=' only
# (D-46, #187): BTILE=Block=junk names the btile 'Block=junk', and a
# CALL_CUSTOM_FUNCTION PARAM with '=' reaches the generated code whole.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines write_file slurp gen_files gen_diff );
use Test::More;

my $GC  = 'game_config/Game.gdata';
my $SCR = 'map/Main.gdata';
my $DECO = 'DECORATION NAME=D2 BTILE=Block ROW=8 COL=8';

# runs datagen on a game made by $edit (on top of base) and checks it succeeds
sub game_ok {
    my ( $name, $edit ) = @_;
    my $t = make_game();
    $edit->( $t ) if $edit;
    my $r = run_datagen( $t );
    is( $r->{status}, 0, "$name: datagen exit status 0" ) or diag( $r->{err} );
    return ( $t, $r );
}

# the output of the variant equals the output of the reference
sub same_output {
    my ( $name, $ref, $var ) = @_;
    my ( undef, $rr ) = game_ok( "$name-reference", $ref );
    my ( undef, $rv ) = game_ok( "$name-variant", $var );
    my $diff = gen_diff( $rr->{gen}, $rv->{gen} );
    ok( !defined( $diff ), "$name: same output as the reference" ) or diag( $diff );
}

# converts every .gdata file of the game to CRLF line endings
sub to_crlf {
    my $t = shift;
    for my $f ( @{ gen_files( "$t/build/game_data" ) } ) {
        next unless $f =~ /\.gdata$/;
        write_file( $t, $f, slurp( "$t/build/game_data/$f" ) =~ s/\n/\r\n/gr );
    }
}

my $title = sub {
    add_lines( $_[0], $GC, 'END_GAME_CONFIG', 'TITLE_AREA TOP=23 LEFT=1 BOTTOM=23 RIGHT=30' );
    add_lines( $_[0], $SCR, 'END_SCREEN', 'TITLE "a=b  c"' );
};
my $deco = sub { add_lines( $_[0], $SCR, 'END_SCREEN', $DECO ) };

# control: the reference edits do change the output, so a variant that lost
# the line would not compare equal
for my $c ( [ 'deco', $deco ], [ 'title', $title ] ) {
    my ( undef, $rb ) = game_ok( "T-datagen-05-control-$c->[0]-base" );
    my ( undef, $re ) = game_ok( "T-datagen-05-control-$c->[0]-edit", $c->[1] );
    ok( defined( gen_diff( $rb->{gen}, $re->{gen} ) ), "T-datagen-05-control-$c->[0]: the edit changes the output" );
}

same_output( 'T-datagen-05-trailing-comment', $deco,
    sub { add_lines( $_[0], $SCR, 'END_SCREEN', "$DECO\t// a comment = with // and \"quotes\"" ) } );
same_output( 'T-datagen-05-whitespace', $deco,
    sub { add_lines( $_[0], $SCR, 'END_SCREEN', "DECORATION \t NAME=D2\t\tBTILE=Block   ROW=8 \tCOL=8  \t" ) } );
same_output( 'T-datagen-05-continuation', $deco,
    sub { add_lines( $_[0], $SCR, 'END_SCREEN', 'DECORATION NAME=D2 BTILE=Block \\', '    ROW=8 COL=8' ) } );
same_output( 'T-datagen-05-crlf', $title, sub { $title->( $_[0] ); to_crlf( $_[0] ) } );
same_output( 'T-datagen-05-comment-only-file', undef,
    sub { write_file( $_[0], 'map/Notes.gdata', "// notes only\n\n\t// BEGIN_SCREEN\n   \n// END_SCREEN\n" ) } );

# spaces and '=' inside a quoted TITLE are kept
{
    my ( undef, $r ) = game_ok( 'T-datagen-05-title-value', $title );
    like( slurp( "$r->{gen}/game_data.c" ), qr/^\t\t\.title = "a=b  c",$/m, 'T-datagen-05-title-value: TITLE kept whole' );
}

# '//' inside a quoted TITLE starts a comment: the cut line is a syntax error
{
    my $t = make_game();
    add_lines( $t, $GC, 'END_GAME_CONFIG', 'TITLE_AREA TOP=23 LEFT=1 BOTTOM=23 RIGHT=30' );
    add_lines( $t, $SCR, 'END_SCREEN', 'TITLE "http://x"' );
    my $r = run_datagen( $t );
    isnt( $r->{status}, 0, 'T-datagen-05-title-comment: datagen fails' );
    like( $r->{err}, qr{Syntax error: build/game_data/map/Main\.gdata, line 6: 'TITLE "http:' not recognized},
        'T-datagen-05-title-comment: message names file and line' );
}

# '=' inside a KEY=VALUE value: the value is kept whole (D-46, #187), so a
# wrong one is rejected by name and a right one reaches the output
{
    my $t = make_game();
    add_lines( $t, $SCR, 'END_SCREEN', 'DECORATION NAME=D2 BTILE=Block=junk ROW=8 COL=8' );
    my $r = run_datagen( $t );
    isnt( $r->{status}, 0, 'T-datagen-05-value-equals: datagen fails' );
    like( $r->{err}, qr/^DECORATION: .*, line 6: Screen 'Main': undefined btile 'Block=junk'$/m, 'T-datagen-05-value-equals: message names the value' );
}
{
    my $t = make_game();
    write_file( $t, 'flow/Rule.gdata', "BEGIN_RULE\n\tSCREEN Main\n\tWHEN GAME_LOOP\n\tDO CALL_CUSTOM_FUNCTION NAME=f PARAM=(1==1)\nEND_RULE\n" );
    my $r = run_datagen( $t );
    is( $r->{status}, 0, 'T-datagen-05-value-equals-kept: datagen exit status 0' ) or diag( $r->{err} );
    like( slurp( "$r->{gen}/game_data.c" ), qr/\.data\.custom = \{ \.function_id = 0, \.param = \(1==1\) \}/,
        'T-datagen-05-value-equals-kept: PARAM kept whole in the generated code' );
}

# a rule or a patch read before the screen it names
my @order = map { "build/game_data/$_" } qw( game_config/Game.gdata btiles/Block.gdata sprites/Hero.gdata );
my @after = map { "build/game_data/$_" } qw( map/Main.gdata heroes/Hero.gdata );
{
    my $t = make_game();
    write_file( $t, 'flow/Rule.gdata', "BEGIN_RULE\n\tSCREEN Main\n\tWHEN GAME_LOOP\n\tDO END_OF_GAME\nEND_RULE\n" );
    my $r = run_datagen( $t, files => [ @order, 'build/game_data/flow/Rule.gdata', @after ] );
    isnt( $r->{status}, 0, 'T-datagen-05-rule-first: datagen fails' );
    like( $r->{err}, qr/^RULE: .*, line 1: Screen 'Main' is not defined$/m, 'T-datagen-05-rule-first: message names the screen' );
}
{
    my $t = make_game();
    write_file( $t, 'patches/map/P.gdata', "PATCH_SCREEN NAME=Main\n\t$DECO\nEND_SCREEN\n" );
    my $r = run_datagen( $t, files => [ @order, 'build/game_data/patches/map/P.gdata', @after ] );
    isnt( $r->{status}, 0, 'T-datagen-05-patch-first: datagen fails' );
    like( $r->{err}, qr{PATCH_SCREEN: build/game_data/patches/map/P\.gdata, line 1: 'Main' is not the name of an existing screen},
        'T-datagen-05-patch-first: message names the screen, file and line' );
}

done_testing();
