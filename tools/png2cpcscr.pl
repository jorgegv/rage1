#!/usr/bin/perl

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
## png2cpcscr.pl - a CPC loading screen (#381) from a PNG, the CPC version of
## png2scr.pl: what datagen does for LOADING_SCREEN PNG=... on a CPC
## platform (lib/RAGE/CpcLoadingScreen.pm, which describes the formats).
##
##   png2cpcscr.pl <file.png> <screen.scr> <inks.inc> [<mode>]
##
## <mode>: the CPC screen mode, 0, 1 (when not given) or 2 (#442).  The PNG:
## 160x200 pixels and at most 16 CPC colours in mode 0, 320x200 and 4 in
## mode 1, 640x200 and 2 in mode 2.  <screen.scr>: the 16384 bytes of the
## screen at 0xC000; <inks.inc>: the mode and the firmware colours of its
## pens, as "defc LS_MODE = <mode>" and "defb c0, c1, ...".
##
################################################################################

use strict;
use warnings;
use utf8;

use FindBin;
use lib "$FindBin::Bin/../lib";

use RAGE::CpcLoadingScreen qw( write_cpc_loading_screen );

my ( $file, $scr_file, $inks_file, $mode ) = @ARGV;
( defined( $file ) and defined( $scr_file ) and defined( $inks_file ) ) or
    die "usage: png2cpcscr.pl <file.png> <screen.scr> <inks.inc> [<mode>]\n";
write_cpc_loading_screen( $file, $scr_file, $inks_file, $mode );
