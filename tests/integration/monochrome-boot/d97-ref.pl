#!/usr/bin/env perl
################################################################################
##
## RAGE1 - Retro Adventure Game Engine, release 1
## (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
##
## This code is published under a GNU GPL license version 3 or later.  See
## LICENSE file in the distribution for details.
##
################################################################################

# d97-ref.pl - makes the references of I-monochrome-boot.scr and
# I-monochrome-menu.scr (TEST-PLAN.md 7) from the captures of a container
# build, while D-97 (#213) stands: games/monochrome (COLOR MODE=MONO) draws its menu
# border and intro boxes with btile_draw() before the first game starts, when
# game_state.default_mono_attr is still 0 (it is set only by
# game_state_reset_initial(), engine/src/game_state.c:97-99), so those cells
# get attribute 0x00, black on black. The intended screen has the game's
# GAMEAREA_ATTR (INK_WHITE|PAPER_BLACK, 0x07) in them, the attribute every
# other btile of the game gets. In the gameplay, menu and intro captures,
# those are exactly the cells with attribute 0x00 and any pixel set (106
# border cells; 144 in the intro, with the box border); this script sets
# them to 0x07, in place. Not for the loading screen (capture 1 of
# I-monochrome-menu): it is a picture, with pixels under black-on-black
# attributes of its own.
#
# usage: d97-ref.pl file.scr ...
#   after "make test-update-refs ONLY=I-monochrome-boot,I-monochrome-menu",
#   on tests/integration/monochrome-boot/ref/I-monochrome-boot.scr and
#   tests/integration/monochrome-menu/ref/I-monochrome-menu.{2,3}.scr
#   (review the result)

use strict;
use warnings;

my $GAMEAREA_ATTR = 0x07;

die "usage: $0 file.scr ...\n" unless @ARGV;
for my $file ( @ARGV ) {
    open( my $fh, '<:raw', $file ) or die "$file: $!\n";
    my $scr = do { local $/; <$fh> };
    close $fh;
    die "$file: not a 6912-byte screen\n" unless length( $scr ) == 6912;
    my $n = 0;
    for my $row ( 0 .. 23 ) {
        for my $col ( 0 .. 31 ) {
            my $a = 6144 + $row * 32 + $col;
            next if ord( substr( $scr, $a, 1 ) ) != 0;
            my $pixels = 0;
            for my $line ( 0 .. 7 ) {
                my $p = ( ( $row & 0x18 ) << 8 ) | ( $line << 8 ) | ( ( $row & 7 ) << 5 ) | $col;
                $pixels ||= ord( substr( $scr, $p, 1 ) );
            }
            next unless $pixels;
            substr( $scr, $a, 1 ) = chr( $GAMEAREA_ATTR );
            $n++;
        }
    }
    open( $fh, '>:raw', $file ) or die "$file: $!\n";
    print $fh $scr;
    close $fh;
    print "$file: $n cells set to 0x07\n";
}
