#!/usr/bin/env perl
# T-datagen-30: CPC_ROM_FONT (#518), a CPC game with or without the copy of
# the CPC's ROM font (doc/testing/TEST-PLAN.md §5.1)
#
#   -off      0 adds the feature CPC_NO_ROM_FONT on cpc464 and cpc6128, and
#             changes nothing else
#   -default  1 gives the output of a game without CPC_ROM_FONT
#   -zx       ZX ignores it
#   -bad      any other value fails with file and line
#   -title    with 0, a screen TITLE with a character (33-127) that no
#             CUSTOM_CHARSET gives fails, naming the screen and the
#             characters; accepted: one within the charset's RANGE (32-127
#             when not given) or of spaces, and any TITLE with 1 and on ZX

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file write_file features gen_diff );
use Test::More;

my $GC = 'game_config/Game.gdata';

# the base game for $platform (zx48, cpc464 or cpc6128) with @lines added to
# its GAME_CONFIG, and $title, if given, the TITLE of its screen
sub run_game {
    my ( $platform, $title, @lines ) = @_;
    my $t = make_game();
    my $cpc = $platform =~ /^cpc/;
    edit_file( $t, $GC, qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\t$platform\n\tGFX_BACKEND\tJSP" ) if $cpc;
    write_file( $t, 'font.ch8', join( '', map { chr( $_ ) x 8 } 0 .. 95 ) );
    push @lines, 'TITLE_AREA TOP=0 LEFT=10 BOTTOM=0 RIGHT=19' if defined( $title );
    add_lines( $t, $GC, 'END_GAME_CONFIG', @lines ) if @lines;
    add_lines( $t, 'map/Main.gdata', 'END_SCREEN', "TITLE \"$title\"" ) if defined( $title );
    return run_datagen( $t, $cpc ? ( platform => $platform ) : () );
}
sub ok_run {
    my ( $name, @args ) = @_;
    my $r = run_game( @args );
    is( $r->{status}, 0, "$name: datagen exits 0" ) or diag( $r->{err} );
    return $r;
}

for my $platform ( qw( cpc464 cpc6128 ) ) {
    my $ref = ok_run( "T-datagen-30 ($platform, no CPC_ROM_FONT)", $platform, undef );
    ok( !( grep { $_ eq 'CPC_NO_ROM_FONT' } @{ features( $ref ) } ), "T-datagen-30-default ($platform): no feature" );

    my $on = ok_run( "T-datagen-30-default ($platform)", $platform, undef, 'CPC_ROM_FONT 1' );
    is( gen_diff( $ref->{gen}, $on->{gen} ), undef, "T-datagen-30-default ($platform): 1 is the same output as without it" );

    my $off = ok_run( "T-datagen-30-off ($platform)", $platform, undef, 'CPC_ROM_FONT 0' );
    is_deeply( [ sort @{ features( $off ) } ], [ sort @{ features( $ref ) }, 'CPC_NO_ROM_FONT' ],
        "T-datagen-30-off ($platform): one feature more, CPC_NO_ROM_FONT" );
    unlink( "$_->{gen}/features.h" ) for ( $ref, $off );
    is( gen_diff( $ref->{gen}, $off->{gen} ), undef, "T-datagen-30-off ($platform): the other files are the same" );
}

{
    my $ref = ok_run( 'T-datagen-30 (ZX, no CPC_ROM_FONT)', 'zx48', 'Hall' );
    my $off = ok_run( 'T-datagen-30-zx', 'zx48', 'Hall', 'CPC_ROM_FONT 0' );
    is( gen_diff( $ref->{gen}, $off->{gen} ), undef, 'T-datagen-30-zx: the same output as without it, also with a TITLE' );
}

for my $value ( qw( 2 NO 00 ) ) {
    my $r = run_game( 'cpc464', undef, "CPC_ROM_FONT $value" );
    isnt( $r->{status}, 0, "T-datagen-30-bad ($value): datagen fails" );
    like( $r->{err}, qr{^CPC_ROM_FONT: .*\Q$GC\E, line 8: CPC_ROM_FONT must be 0 or 1$}m, "T-datagen-30-bad ($value): names the file and line" );
}

my $charset = 'CUSTOM_CHARSET FILE=game_data/font.ch8';
# [ title, missing characters, GAME_CONFIG lines ]
for my $case (
    [ 'The Hall', 'THaehl' ],
    [ 'HALL z{', 'z{', "$charset RANGE=32-90" ],
    [ 'HALL !', '!', "$charset RANGE=65-90" ],
) {
    my ( $title, $missing, @lines ) = @$case;
    my $name = "T-datagen-30-title ('$title'" . ( @lines ? ", $lines[0])" : ')' );
    $missing = join( '', sort split( //, $missing ) );
    my $r = run_game( 'cpc464', $title, 'CPC_ROM_FONT 0', @lines );
    isnt( $r->{status}, 0, "$name: datagen fails" );
    like( $r->{err}, qr/^Screen 'Main': TITLE "\Q$title\E": no glyph for '\Q$missing\E': with CPC_ROM_FONT 0 /m, "$name: names the screen and the characters" );
}
ok_run( 'T-datagen-30-title (CUSTOM_CHARSET)', 'cpc464', 'The Hall!', 'CPC_ROM_FONT 0', $charset );
ok_run( 'T-datagen-30-title (within RANGE)', 'cpc464', 'HALL AZ', 'CPC_ROM_FONT 0', "$charset RANGE=65-90" );
ok_run( 'T-datagen-30-title (spaces)', 'cpc464', '   ', 'CPC_ROM_FONT 0' );
ok_run( 'T-datagen-30-title (CPC_ROM_FONT 1)', 'cpc464', 'The Hall', 'CPC_ROM_FONT 1' );

done_testing();
