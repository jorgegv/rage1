#!/usr/bin/env perl
# T-datagen-20: PATCH_GAME_CONFIG, PATCH_HERO, PATCH_BTILE, PATCH_SPRITE
# (doc/design/DATAGEN.md "Generalised PATCH directives"; #330)
#
# Each patch file goes in game_data/patches/<section>/, which "make data"
# (and DatagenTest's run_datagen) passes after the regular files.  Patches
# are applied to the base fixture:
#   -game-config   PATCH_GAME_CONFIG with COLOR MODE=MONO: the output equals
#                  that of the line written in GAME_CONFIG itself, and has
#                  GAMEAREA_COLOR_MONO_ATTR; -game-config-early: a
#                  PATCH_GAME_CONFIG read before the GAME_CONFIG fails with
#                  file and line
#   -loading-screen*, -subs, -platform  (#537) the lines that the Makefiles
#                  need: see each one
#   -screen-name   (#537) PATCH_SCREEN with another NAME fails
#   -hero-bullet*, -hero-damage*  (#537) PATCH_HERO with BULLET or DAMAGE_MODE:
#                  the output equals that of the hero written with that line
#   -hero          PATCH_HERO with HSTEP: the output equals that of the hero
#                  written with it
#   -hero-lives    PATCH_HERO with LIVES (#324: a patched LIVES left an
#                  empty HERO_MAX_LIVES define): NUM_LIVES=5 gives
#                  HERO_NUM_LIVES 5 and no HERO_MAX_LIVES (default 255);
#                  MAX_LIVES=9 gives HERO_MAX_LIVES 9; both equal the hero
#                  written with that LIVES line; a MAX_LIVES out of 1..255 and
#                  a NUM_LIVES above MAX_LIVES fail as they do without a patch
#   -btile, -sprite  PATCH_BTILE / PATCH_SPRITE adding a SEQUENCE: the
#                  sequence is in the output and holds its frame (#337: it
#                  was left uncompiled, a 0-frame sequence); the output
#                  equals that of the SEQUENCE written in the block
#   -sprite-seq-replace  a patched SEQUENCE replaces the one of its NAME;
#                  -sprite-main: a patched SEQUENCE Main fails, as in a block
#   -btile-*, -sprite-*  (#337) on ZX and on cpc464 CPC_MODE 1: a patch of
#                  PIXELS, ATTR, PNG_DATA (BTile; its attributes replace
#                  the ATTR), PIXELS+MASK, PNG_DATA+PNG_MASK (sprite)
#                  replaces the original's lines: the output equals that of
#                  the block with the patch's lines written instead, and
#                  differs from the unpatched one
#   -*-undefined   patching a name that does not exist (for PATCH_HERO, not
#                  the loaded hero's) fails with file and line

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file write_file slurp features gen_diff );
use GD;
use Test::More;

my $GC   = 'game_config/Game.gdata';
my $HERO = 'heroes/Hero.gdata';

sub run_ok {
    my ( $name, $t ) = @_;
    my $r = run_datagen( $t );
    is( $r->{status}, 0, "$name: datagen exits 0" ) or diag( $r->{err} );
    return $r;
}
# a base game with patch file patches/<dir>/P.gdata: a comment line, then $body
sub patched_game {
    my ( $dir, $body ) = @_;
    my $t = make_game();
    write_file( $t, "patches/$dir/P.gdata", "// patch\n$body" );
    return $t;
}
sub same_output {
    my ( $name, $want, $got ) = @_;
    my $diff = gen_diff( $want->{gen}, $got->{gen} );
    ok( !defined( $diff ), "$name: patched output equals the unpatched reference" ) or diag( $diff );
}
sub fails_with {
    my ( $name, $t, $re ) = @_;
    my $r = run_datagen( $t );
    isnt( $r->{status}, 0, "$name: datagen fails" );
    like( $r->{err}, $re, "$name: message" );
}

my $plain = run_ok( 'T-datagen-20-plain', make_game() );

######## PATCH_GAME_CONFIG

{
    my $color = 'COLOR MODE=MONO GAMEAREA_ATTR=INK_GREEN';
    my $patched = run_ok( 'T-datagen-20-game-config', patched_game( 'game_config', "PATCH_GAME_CONFIG\n\t$color\nEND_GAME_CONFIG\n" ) );
    my $t = make_game();
    add_lines( $t, $GC, 'END_GAME_CONFIG', $color );
    same_output( 'T-datagen-20-game-config', run_ok( 'T-datagen-20-game-config (inline)', $t ), $patched );
    ok( defined( gen_diff( $plain->{gen}, $patched->{gen} ) ), 'T-datagen-20-game-config: the patch changes the output' );
    like( slurp( "$patched->{gen}/game_data.h" ), qr/^#define GAMEAREA_COLOR_MONO_ATTR \(INK_GREEN\)$/m,
        'T-datagen-20-game-config: GAMEAREA_COLOR_MONO_ATTR from the patch' );
    ok( ( grep { $_ eq 'GAMEAREA_COLOR_MONO' } @{ features( $patched ) } ), 'T-datagen-20-game-config: GAMEAREA_COLOR_MONO defined' );

    # the patch read before any GAME_CONFIG
    $t = patched_game( 'game_config', "PATCH_GAME_CONFIG\n\t$color\nEND_GAME_CONFIG\n" );
    my $r = run_datagen( $t, files => [ map { "build/game_data/$_" } 'patches/game_config/P.gdata', $GC, 'btiles/Block.gdata',
        'sprites/Hero.gdata', 'map/Main.gdata', $HERO ] );
    isnt( $r->{status}, 0, 'T-datagen-20-game-config-early: datagen fails' );
    like( $r->{err}, qr{PATCH_GAME_CONFIG: build/game_data/patches/game_config/P\.gdata, line 2: GAME_CONFIG has not been loaded yet},
        'T-datagen-20-game-config-early: message names the file and line' );
}

# (#537) LOADING_SCREEN: the line of the patch replaces the other one, its
# WAIT_ANY_KEY too, and generated/loading_screen, for the Makefiles, has its file
{
    my $wait = 'LOADING_SCREEN SCR=game_data/a.scr WAIT_ANY_KEY=1';
    foreach my $row ( [ 'loading-screen', $wait, 'LOADING_SCREEN PNG=game_data/b.png', 'PNG=game_data/b.png' ],
        [ 'loading-screen-wait', 'LOADING_SCREEN PNG=game_data/b.png', $wait, 'SCR=game_data/a.scr' ],
        [ 'loading-screen-new', undef, $wait, 'SCR=game_data/a.scr' ] ) {
        my ( $case, $old, $new, $file ) = @$row;
        my $t = patched_game( 'game_config', "PATCH_GAME_CONFIG\n\t$new\nEND_GAME_CONFIG\n" );
        add_lines( $t, $GC, 'END_GAME_CONFIG', $old ) if $old;
        my $patched = run_ok( "T-datagen-20-$case", $t );
        $t = make_game();
        add_lines( $t, $GC, 'END_GAME_CONFIG', $new );
        same_output( "T-datagen-20-$case", run_ok( "T-datagen-20-$case (inline)", $t ), $patched );
        is( -e "$patched->{gen}/loading_screen" ? slurp( "$patched->{gen}/loading_screen" ) : undef, "$file\n", "T-datagen-20-$case: generated/loading_screen" );
    }
    ok( !-e "$plain->{gen}/$_", "T-datagen-20-plain: no generated/$_" ) for qw( loading_screen single_use_blobs );
}

# (#537) SINGLE_USE_BLOB: generated/single_use_blobs, for the Makefiles and
# loadertool.pl, has the SUBs in the order of their lines, those of a patch last
{
    my $t = patched_game( 'game_config', "PATCH_GAME_CONFIG\n\tSINGLE_USE_BLOB NAME=a \\\n\t\tLOAD_ADDRESS=\$7000 ORG_ADDRESS=0xD200 RUN_ADDRESS=0xD203 COMPRESS=1\nEND_GAME_CONFIG\n" );
    edit_file( $t, $GC, qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\tzx128" );
    add_lines( $t, $GC, 'END_GAME_CONFIG', 'SINGLE_USE_BLOB NAME=z LOAD_ADDRESS=0xC000', 'SINGLE_USE_BLOB name=b load_address=24576 // NAME=c' );
    my $file = run_ok( 'T-datagen-20-subs', $t )->{gen} . '/single_use_blobs';
    is( -e $file ? slurp( $file ) : undef,
        "NAME=z LOAD_ADDRESS=49152 ORG_ADDRESS=49152 RUN_ADDRESS=49152 COMPRESS=0\n"
        . "NAME=b LOAD_ADDRESS=24576 ORG_ADDRESS=24576 RUN_ADDRESS=24576 COMPRESS=0\n"
        . "NAME=a LOAD_ADDRESS=28672 ORG_ADDRESS=53760 RUN_ADDRESS=53763 COMPRESS=1\n", 'T-datagen-20-subs: generated/single_use_blobs' );
}

# (#537) the platform is known before the patches are read
fails_with( 'T-datagen-20-platform', patched_game( 'game_config', "PATCH_GAME_CONFIG\n\t$_\nEND_GAME_CONFIG\n" ),
    qr{@{[ ( split )[0] ]}: build/game_data/patches/game_config/P\.gdata, line 3: @{[ ( split )[0] ]} can't be in a PATCH_GAME_CONFIG: } )
    foreach 'PLATFORM zx128', 'PLATFORM zx48', 'ZX_TARGET 128';

######## PATCH_SCREEN (T-datagen-06 has the rest)

# (#537) its NAME can't be another one; the same one changes nothing
fails_with( 'T-datagen-20-screen-name', patched_game( 'map', "PATCH_SCREEN NAME=Main\n\tNAME Other\nEND_SCREEN\n" ),
    qr{PATCH_SCREEN: build/game_data/patches/map/P\.gdata, line 3: a patch can't change the NAME of screen 'Main' to 'Other'} );
same_output( 'T-datagen-20-screen-same-name', $plain,
    run_ok( 'T-datagen-20-screen-same-name', patched_game( 'map', "PATCH_SCREEN NAME=Main\n\tNAME Main\nEND_SCREEN\n" ) ) );

######## PATCH_HERO

{
    my $patched = run_ok( 'T-datagen-20-hero', patched_game( 'heroes', "PATCH_HERO NAME=Hero\n\tHSTEP 2\nEND_HERO\n" ) );
    my $t = make_game();
    edit_file( $t, $HERO, qr/^\tHSTEP\t\t1$/m, "\tHSTEP\t\t2" );
    same_output( 'T-datagen-20-hero', run_ok( 'T-datagen-20-hero (inline)', $t ), $patched );
    ok( defined( gen_diff( $plain->{gen}, $patched->{gen} ) ), 'T-datagen-20-hero: the patch changes the output' );
}

# [ LIVES arguments, HERO_NUM_LIVES, HERO_MAX_LIVES (undef: no define) ]
for my $row ( [ 'NUM_LIVES=5 BTILE=Block', 5, undef ], [ 'NUM_LIVES=5 MAX_LIVES=9 BTILE=Block', 5, 9 ] ) {
    my ( $lives, $num, $max ) = @$row;
    my $name = "T-datagen-20-hero-lives ($lives)";
    my $patched = run_ok( $name, patched_game( 'heroes', "PATCH_HERO NAME=Hero\n\tLIVES $lives\nEND_HERO\n" ) );
    my $t = make_game();
    edit_file( $t, $HERO, qr/^\tLIVES\t.*$/m, "\tLIVES\t\t$lives" );
    same_output( $name, run_ok( "$name (inline)", $t ), $patched );
    my $h = slurp( "$patched->{gen}/game_data.h" );
    like( $h, qr/^#define\tHERO_NUM_LIVES\t+$num$/m, "$name: HERO_NUM_LIVES $num" );
    my @max = $h =~ /^#define\s+HERO_MAX_LIVES\b(.*)$/mg;
    is_deeply( [ map { s/^\s+//r } @max ], [ defined $max ? $max : () ],
        "$name: " . ( defined $max ? "HERO_MAX_LIVES $max" : 'no HERO_MAX_LIVES define (default 255), not an empty one' ) );
}

fails_with( 'T-datagen-20-hero-lives-max', patched_game( 'heroes', "PATCH_HERO NAME=Hero\n\tLIVES NUM_LIVES=3 MAX_LIVES=0 BTILE=Block\nEND_HERO\n" ),
    qr{LIVES: build/game_data/patches/heroes/P\.gdata, line 3: MAX_LIVES must be a number from 1 to 255, not '0'} );
fails_with( 'T-datagen-20-hero-lives-num', patched_game( 'heroes', "PATCH_HERO NAME=Hero\n\tLIVES NUM_LIVES=10 MAX_LIVES=9 BTILE=Block\nEND_HERO\n" ),
    qr{LIVES: build/game_data/patches/heroes/P\.gdata, line 3: NUM_LIVES must be a number not above MAX_LIVES \(9\), not '10'} );
fails_with( 'T-datagen-20-hero-undefined', patched_game( 'heroes', "PATCH_HERO NAME=Nope\n\tHSTEP 2\nEND_HERO\n" ),
    qr{PATCH_HERO: build/game_data/patches/heroes/P\.gdata, line 2: 'Nope' is not the name of the loaded HERO \(loaded: 'Hero'\)} );

# (#537) DAMAGE_MODE and BULLET, with all their arguments and without, in a hero
# that has the line or not: [ the hero's lines, the patch's lines, the hero's
# lines that the patch leaves ]
my $B = 'BULLET SPRITE=Hero DX=1 DY=1 DELAY=0 MAX_BULLETS=1 RELOAD_DELAY=1';
my $W = "$B INITIALLY_ENABLED=0 WEAPON_ITEM=Knife";
my $D = 'DAMAGE_MODE HEALTH_MAX=5';
foreach my $row (
    [ 'bullet-new',	[],			[ $B ],				[] ],
    [ 'bullet-none',	[ $B ],			[ 'HSTEP 2' ],			[ $B ] ],
    [ 'bullet',		[ $B ],			[ "$B COLOR=INK_RED" ],		[] ],
    [ 'bullet-autofire',	[ $B ],			[ "$B AUTOFIRE=1" ],		[] ],
    [ 'bullet-no-autofire', [ "$B AUTOFIRE=1" ],	[ "$B AUTOFIRE=0" ],		[] ],
    [ 'bullet-enabled',	[ $B ],			[ "$B INITIALLY_ENABLED=1" ],	[] ],
    [ 'bullet-weapon',	[ $B ],			[ $W ],				[] ],
    [ 'bullet-no-weapon',	[ $W ],			[ $B ],				[] ],
    [ 'damage-new',	[],			[ $D ],				[] ],
    [ 'damage-none',	[ $D ],			[ 'HSTEP 2' ],			[ $D ] ],
    [ 'damage',		[ "$D ENEMY_DAMAGE=2 IMMUNITY_PERIOD=9 HEALTH_DISPLAY_FUNCTION=show" ], [ $D ], [] ],
    [ 'damage-function', [ $D ],			[ "$D HEALTH_DISPLAY_FUNCTION=show" ], [] ],
    [ 'twice',		[ $W, $D ],		[ $B, $D, "$B AUTOFIRE=1" ],	[] ],
) {
    my ( $case, $hero, $patch, $left ) = @$row;
    my $name = "T-datagen-20-hero-$case";
    my $game = sub {
        my $t = make_game();
        add_lines( $t, $GC, 'END_GAME_CONFIG', 'INVENTORY_AREA TOP=23 LEFT=21 BOTTOM=23 RIGHT=30' );
        add_lines( $t, 'map/Main.gdata', 'END_SCREEN', 'ITEM NAME=Knife BTILE=Block ROW=8 COL=8' );
        edit_file( $t, $HERO, qr/^\tHSTEP\t.*\n/m, '' ) if grep { /^HSTEP/ } @_;
        add_lines( $t, $HERO, 'END_HERO', @_ ) if @_;
        return $t;
    };
    my $t = $game->( @$hero );
    write_file( $t, 'patches/heroes/P.gdata', join( "\n\t", 'PATCH_HERO NAME=Hero', @$patch ) . "\nEND_HERO\n" );
    my $r = run_ok( $name, $t );
    is( $r->{err}, '', "$name: no warnings" );
    same_output( $name, run_ok( "$name (inline)", $game->( @$left, @$patch ) ), $r );
}
{
    my $t = patched_game( 'heroes', "PATCH_HERO NAME=Hero\n\t$B\nEND_HERO\n" );
    add_lines( $t, $HERO, 'END_HERO', $B );
    like( slurp( run_ok( 'T-datagen-20-hero-can-shoot', $t )->{gen} . '/game_data.h' ), qr/^#define BULLET_INITIAL_ENABLE\s+F_HERO_CAN_SHOOT$/m,
        'T-datagen-20-hero-can-shoot: a patched BULLET without INITIALLY_ENABLED shoots from the start' );
}
fails_with( 'T-datagen-20-hero-weapon-item', patched_game( 'heroes', "PATCH_HERO NAME=Hero\n\t$B INITIALLY_ENABLED=0\nEND_HERO\n" ),
    qr/HERO: When BULLET is INITIALLY_ENABLED=0, a WEAPON_ITEM is needed/ );

######## PATCH_BTILE

{
    my $t = patched_game( 'btiles', "PATCH_BTILE NAME=Block\n\tSEQUENCE NAME=Still FRAMES=0\nEND_BTILE\n" );
    add_lines( $t, 'map/Main.gdata', 'END_SCREEN',
        'DECORATION NAME=Anim BTILE=Block ROW=8 COL=8 ANIMATION_DELAY=2 SEQUENCE_DELAY=2 SEQUENCE=Still' );
    my $patched = run_ok( 'T-datagen-20-btile', $t );
    my $c = slurp( "$patched->{gen}/game_data.c" );
    like( $c, qr/\bbtile_Block_sequence_Still_frame_numbers\b/, 'T-datagen-20-btile: the patched sequence is in the output' );
    ok( $c =~ /^uint8_t btile_Block_sequence_Still_frame_numbers\[ 1 \] = \{ 0 \};$/m,
        'T-datagen-20-btile: the patched sequence holds its frame' )
        or diag( $c =~ /^(.*btile_Block_sequence_Still_frame_numbers.*)$/m );
    $t = make_game();
    add_lines( $t, 'btiles/Block.gdata', 'END_BTILE', 'SEQUENCE NAME=Still FRAMES=0' );
    add_lines( $t, 'map/Main.gdata', 'END_SCREEN',
        'DECORATION NAME=Anim BTILE=Block ROW=8 COL=8 ANIMATION_DELAY=2 SEQUENCE_DELAY=2 SEQUENCE=Still' );
    same_output( 'T-datagen-20-btile', run_ok( 'T-datagen-20-btile (inline)', $t ), $patched );
}
fails_with( 'T-datagen-20-btile-undefined', patched_game( 'btiles', "PATCH_BTILE NAME=Nope\n\tSEQUENCE NAME=Still FRAMES=0\nEND_BTILE\n" ),
    qr{PATCH_BTILE: build/game_data/patches/btiles/P\.gdata, line 2: 'Nope' is not the name of an existing BTILE} );

######## PATCH_SPRITE

{
    my $patched = run_ok( 'T-datagen-20-sprite', patched_game( 'sprites', "PATCH_SPRITE NAME=Hero\n\tSEQUENCE NAME=Other FRAMES=0\nEND_SPRITE\n" ) );
    my $c = slurp( "$patched->{gen}/game_data.c" );
    like( $c, qr/\bsprite_Hero_sequence_Other\b/, 'T-datagen-20-sprite: the patched sequence is in the output' );
    ok( $c =~ /^uint8_t sprite_Hero_sequence_Other\[1\] = \{ 0 \};$/m, 'T-datagen-20-sprite: the patched sequence holds its frame' )
        or diag( $c =~ /^(uint8_t sprite_Hero_sequence_Other.*)$/m );
    my $t = make_game();
    add_lines( $t, 'sprites/Hero.gdata', 'END_SPRITE', 'SEQUENCE NAME=Other FRAMES=0' );
    same_output( 'T-datagen-20-sprite', run_ok( 'T-datagen-20-sprite (inline)', $t ), $patched );
}
{
    my $t = make_game();
    add_lines( $t, 'sprites/Hero.gdata', 'END_SPRITE', 'SEQUENCE NAME=Other FRAMES=0' );
    write_file( $t, 'patches/sprites/P.gdata', "PATCH_SPRITE NAME=Hero\n\tSEQUENCE NAME=Other FRAMES=0,0\nEND_SPRITE\n" );
    my $patched = run_ok( 'T-datagen-20-sprite-seq-replace', $t );
    $t = make_game();
    add_lines( $t, 'sprites/Hero.gdata', 'END_SPRITE', 'SEQUENCE NAME=Other FRAMES=0,0' );
    same_output( 'T-datagen-20-sprite-seq-replace', run_ok( 'T-datagen-20-sprite-seq-replace (inline)', $t ), $patched );
}
fails_with( 'T-datagen-20-sprite-main', patched_game( 'sprites', "PATCH_SPRITE NAME=Hero\n\tSEQUENCE NAME=Main FRAMES=0\nEND_SPRITE\n" ),
    qr/Sprite 'Hero': SEQUENCE name 'Main' is reserved/ );
fails_with( 'T-datagen-20-sprite-undefined', patched_game( 'sprites', "PATCH_SPRITE NAME=Nope\n\tSEQUENCE NAME=Other FRAMES=0\nEND_SPRITE\n" ),
    qr{PATCH_SPRITE: build/game_data/patches/sprites/P\.gdata, line 2: 'Nope' is not the name of an existing SPRITE} );

######## PATCH_BTILE / PATCH_SPRITE data lines (#337)

# a game for $cpc (cpc464 CPC_MODE 1) or ZX, with game_data/png/p.png: 16x8,
# left half red on black (a BTile cell), right half a white cross on black (a
# sprite: white pixels, black mask)
my @png = ( 'KKKKKKKKKKKWWKKK', 'KRRRRRRKKKKWWKKK', 'KRKKKKRKKKKWWKKK', 'KRKRRKRKWWWWWWWW',
            'KRKRRKRKWWWWWWWW', 'KRKKKKRKKKKWWKKK', 'KRRRRRRKKKKWWKKK', 'KKKKKKKKKKKWWKKK' );
my %rgb = ( K => [ 0, 0, 0 ], R => [ 255, 0, 0 ], W => [ 255, 255, 255 ] );
sub data_game {
    my $cpc = shift;
    my $t = make_game();
    if ( $cpc ) {
        edit_file( $t, $GC, qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\tcpc464\n\tGFX_BACKEND\tJSP" );
        add_lines( $t, $GC, 'END_GAME_CONFIG', 'CPC_MODE 1' );
    }
    my $img = GD::Image->new( 16, 8, 1 );
    foreach my $y ( 0 .. $#png ) {
        my @c = split( //, $png[ $y ] );
        $img->setPixel( $_, $y, $img->colorAllocate( @{ $rgb{ $c[ $_ ] } } ) ) foreach 0 .. $#c;
    }
    write_file( $t, 'png/p.png', $img->png );
    return $t;
}
my $PIX = join( '', map { "PIXELS\t$_\n" } ( '################', '##............##', '##..##....##..##', '##....####....##',
    '##....####....##', '##..##....##..##', '##............##', '################' ) );
my $MSK = join( '', map { "MASK\t$_\n" } ( ( '................' ) x 8 ) );
my $BPNG = "PNG_DATA\tFILE=game_data/png/p.png XPOS=0 YPOS=0 WIDTH=8 HEIGHT=8\n";
my $SPNG = "PNG_DATA\tFILE=game_data/png/p.png XPOS=8 YPOS=0 WIDTH=8 HEIGHT=8 FGCOLOR=FFFFFF\n"
         . "PNG_MASK\tFILE=game_data/png/p.png XPOS=8 YPOS=0 WIDTH=8 HEIGHT=8 MASKCOLOR=000000\n";
my $PIXLINES = qr/(?:^\tPIXELS\t.*\n)+/m;
my $MSKLINES = qr/(?:^\tMASK\t.*\n)+/m;
my $ATTRLINE = qr/^\tATTR\t.*\n/m;
sub tab { return join( '', map { "\t$_\n" } split( /\n/, $_[0] ) ) }

# [ case, patch file, patch block, the edits that write the patch's lines in
# the block: [ file, regex, replacement ]... ]
my @cases = (
    [ 'btile-pixels', 'btiles', "PATCH_BTILE NAME=Block\n" . tab( $PIX ) . "END_BTILE\n",
      [ 'btiles/Block.gdata', $PIXLINES, tab( $PIX ) ] ],
    [ 'btile-attr', 'btiles', "PATCH_BTILE NAME=Block\n\tATTR\tINK_RED | PAPER_BLUE\nEND_BTILE\n",
      [ 'btiles/Block.gdata', $ATTRLINE, "\tATTR\tINK_RED | PAPER_BLUE\n" ] ],
    [ 'btile-png', 'btiles', "PATCH_BTILE NAME=Block\n" . tab( $BPNG ) . "END_BTILE\n",
      [ 'btiles/Block.gdata', $PIXLINES, tab( $BPNG ) ], [ 'btiles/Block.gdata', $ATTRLINE, '' ] ],
    [ 'sprite-pixels', 'sprites', "PATCH_SPRITE NAME=Hero\n" . tab( $PIX . $MSK ) . "END_SPRITE\n",
      [ 'sprites/Hero.gdata', $PIXLINES, tab( $PIX ) ], [ 'sprites/Hero.gdata', $MSKLINES, tab( $MSK ) ] ],
    [ 'sprite-png', 'sprites', "PATCH_SPRITE NAME=Hero\n" . tab( $SPNG ) . "END_SPRITE\n",
      [ 'sprites/Hero.gdata', $PIXLINES, tab( $SPNG ) ], [ 'sprites/Hero.gdata', $MSKLINES, '' ] ],
);
foreach my $cpc ( 0, 1 ) {
    my $plain = run_ok( 'T-datagen-20-data-plain' . ( $cpc ? ' (cpc464)' : '' ), data_game( $cpc ) );
    foreach my $c ( @cases ) {
        my ( $case, $dir, $patch, @edits ) = @$c;
        my $name = "T-datagen-20-$case" . ( $cpc ? ' (cpc464)' : '' );
        my $t = data_game( $cpc );
        write_file( $t, "patches/$dir/P.gdata", "// patch\n$patch" );
        my $patched = run_ok( $name, $t );
        $t = data_game( $cpc );
        edit_file( $t, @$_ ) foreach @edits;
        same_output( $name, run_ok( "$name (inline)", $t ), $patched );
        ok( defined( gen_diff( $plain->{gen}, $patched->{gen} ) ), "$name: the patch changes the output" );
    }
}

done_testing();
