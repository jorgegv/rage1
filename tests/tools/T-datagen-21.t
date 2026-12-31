#!/usr/bin/env perl
# T-datagen-21: CPC_MODE, the CPC video mode of a game, and datagen -p cpc464
# (doc/design/DATAGEN.md; #342, #346)
#
# The base fixture says ZX_TARGET 48; the CPC cases replace it with PLATFORM
# cpc464 and GFX_BACKEND JSP (the CPC sprite engine, #391):
#   -mode-default   a CPC game without CPC_MODE defines CPC_MODE_1 and gives
#                   the output of CPC_MODE 1 (4 colours; 1_MONO before #403)
#   -mode-1mono     CPC_MODE 1_MONO defines CPC_MODE_1_MONO, not CPC_MODE_1
#   -mode-bad       a CPC_MODE other than 1_MONO, 1, 1_IMASK (T-datagen-24), 2,
#                   0 and 0_IMASK (T-datagen-29) fails with file and line
#   -mode2          CPC_MODE 2 (#430) defines CPC_MODE_2 and no other mode,
#                   and gives the output of the 1_MONO game but for
#                   features.h: the ZX 1 bpp BTile and sprite cells as they are
#   -mode-zx        CPC_MODE on a ZX game changes nothing
#   -mono-cells     a CPC 1_MONO game has the output of the ZX game (with
#                   GFX_BACKEND JSP) but for features.h: the same 1 bpp BTile
#                   and sprite cells (#343)
#   -forced         -p cpc464 builds a PLATFORM zx48 game as if it said
#                   PLATFORM cpc464 (#346), in CPC_MODE 1_MONO
#   -forced-bad     -p cpc464 fails on a game with ZX_TARGET, not PLATFORM
#   -forced-zx      -p zx48 or zx128 fails on a PLATFORM cpc464 game, whose
#                   output was that of the CPC 464 (#478)
#   -platform       a CPC 464 game's features.h has PLATFORM_CPC464,
#                   PLATFORM_CPC_FLAT and INPUT_BACKEND_CPC, and no ZX
#                   feature (#348)
#   -audio          an arkos2 TRACKER on a CPC game gives
#                   AUDIO_MUSIC_BACKEND_CPC_AY, and AUDIO_SFX_BACKEND_CPC_AY
#                   only with FX_CHANNEL; the songs table goes to
#                   game_data_tracker_cpc.c and the song to generated/ (no
#                   banks on cpc-flat) (#348); a vortex2 TRACKER gives
#                   AUDIO_MUSIC_BACKEND_CPC_AY, its song and asm shim go to
#                   generated/ (#360)
#   -codeset        a GAME_FUNCTION with CODESET on a CPC 464 game gives
#                   CODESETS_48, not CODESETS (cpc-flat has no banks: the
#                   function is in the main program, as on a 48K ZX), and
#                   the 48K codeset assets structure (#365)
#   -gfx            a CPC 464 game with SP1 (GFX_BACKEND or SPRITE_ENGINE)
#                   fails: the CPC sprite engine is JSP (#391); a CPC game
#                   with screens and no GFX_BACKEND gets JSP, the CPC
#                   default (#403); so does one without screens (#405)
#   -loading        LOADING_SCREEN on a CPC game (#381): PNG= writes the
#                   screen (generated/loading_screen.scr, 16384 bytes) and
#                   its inks (generated/loadscreen_inks.inc), LOADING_SCREEN
#                   in features.h, the rest as without it; WAIT_ANY_KEY
#                   puts LOADING_SCREEN_WAIT_ANY_KEY in features.h, with no
#                   warning (#436; a warning, and not there, before);
#                   SCR= (a ZX screen) is a warning, and the output is that
#                   of the game without it, WAIT_ANY_KEY or not (as for any
#                   LOADING_SCREEN from #403 to #381); a PNG not 320x200
#                   fails; no warning on ZX.  CPC_MODE=0 or 2 (#442): the
#                   screen in that mode, from a 160x200 or 640x200 PNG, and
#                   the mode and its 16 or 2 inks in loadscreen_inks.inc;
#                   CPC_MODE=1 is the output without it; a PNG of mode 1's
#                   size fails in mode 0; CPC_MODE=3 fails; ignored on ZX

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file write_file features gen_diff slurp );
use Test::More;
use GD;

my $GC = 'game_config/Game.gdata';

# the base game, for CPC 464 if $cpc, with @lines added to its GAME_CONFIG
sub game {
    my ( $cpc, @lines ) = @_;
    my $t = make_game();
    edit_file( $t, $GC, qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\tcpc464\n\tGFX_BACKEND\tJSP" ) if $cpc;
    add_lines( $t, $GC, 'END_GAME_CONFIG', @lines ) if @lines;
    return $t;
}
sub run_ok {
    my ( $name, $t, %opt ) = @_;
    my $r = run_datagen( $t, %opt );
    is( $r->{status}, 0, "$name: datagen exits 0" ) or diag( $r->{err} );
    return $r;
}

# the CPC 1_MONO game, the base of most cases
my $cpc = run_ok( 'T-datagen-21-mode-1mono', game( 1, 'CPC_MODE 1_MONO' ) );

{
    my $name = 'T-datagen-21-forced';
    my $t = make_game();
    edit_file( $t, $GC, qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\tzx48\n\tGFX_BACKEND\tJSP\n\tCPC_MODE\t1_MONO" );
    my $r = run_ok( $name, $t, platform => 'cpc464' );
    my $diff = gen_diff( $cpc->{gen}, $r->{gen} );
    ok( !defined( $diff ), "$name: same output as PLATFORM cpc464" ) or diag( $diff );
}

{
    my $r = run_datagen( game( 0 ), platform => 'cpc464' );
    isnt( $r->{status}, 0, 'T-datagen-21-forced-bad: -p cpc464 on a ZX_TARGET game fails' );
    like( $r->{err}, qr{-p cpc464: the game must declare its platform with PLATFORM},
        'T-datagen-21-forced-bad: message says why' );
}
for my $p ( 'zx48', 'zx128' ) {
    my $r = run_datagen( game( 1 ), platform => $p );
    isnt( $r->{status}, 0, "T-datagen-21-forced-zx: -p $p on a PLATFORM cpc464 game fails" );
    like( $r->{err}, qr{-p \Q$p\E: the game declares PLATFORM cpc464, not a ZX platform},
        "T-datagen-21-forced-zx: -p $p: message says why" ) or diag( $r->{err} );
}
{
    my %f = map { $_ => 1 } @{ features( $cpc ) };
    ok( $f{'CPC_MODE_1_MONO'} && !$f{'CPC_MODE_1'},
        'T-datagen-21-mode-1mono: features.h defines CPC_MODE_1_MONO, not CPC_MODE_1' );
}

{
    my $name = 'T-datagen-21-platform';
    my %f = map { $_ => 1 } @{ features( $cpc ) };
    ok( $f{ $_ }, "$name: features.h defines $_" ) for qw( PLATFORM_CPC464 PLATFORM_CPC_FLAT INPUT_BACKEND_CPC );
    my @zx = grep { /ZX/ } keys %f;
    ok( !@zx, "$name: no ZX feature" ) or diag( "@zx" );
}

{
    my $name = 'T-datagen-21-codeset';
    my $r = run_ok( $name, game( 1, 'GAME_FUNCTION TYPE=MENU NAME=menu CODESET=0' ) );
    my %f = map { $_ => 1 } @{ features( $r ) };
    ok( $f{'CODESETS_48'}, "$name: features.h defines CODESETS_48" );
    ok( !$f{'CODESETS'}, "$name: features.h does not define CODESETS" );
    like( slurp( "$r->{gen}/game_data.c" ), qr{struct codeset_assets_s all_codeset_assets = \{},
        "$name: game_data.c has the 48K codeset assets structure" );
}

{
    my $name = 'T-datagen-21-mode-default';
    my $r = run_ok( $name, game( 1 ) );
    my %f = map { $_ => 1 } @{ features( $r ) };
    ok( $f{'CPC_MODE_1'} && !$f{'CPC_MODE_1_MONO'}, "$name: features.h defines CPC_MODE_1, not CPC_MODE_1_MONO" )
        or diag( join( ' ', sort keys %f ) );
    my $one = run_ok( "$name (CPC_MODE 1)", game( 1, 'CPC_MODE 1' ) );
    my $diff = gen_diff( $one->{gen}, $r->{gen} );
    ok( !defined( $diff ), "$name: same output as CPC_MODE 1" ) or diag( $diff );
}

{
    my $r = run_datagen( game( 1, 'CPC_MODE 3' ) );
    isnt( $r->{status}, 0, 'T-datagen-21-mode-bad: CPC_MODE 3 fails' );
    like( $r->{err}, qr{CPC_MODE: build/game_data/game_config/Game\.gdata, line \d+: CPC_MODE must be 1_MONO, 1, 1_IMASK, 2, 0 or 0_IMASK\n},
        'T-datagen-21-mode-bad: message names the file and line' );
}

{
    my $name = 'T-datagen-21-mode2';
    my $r = run_ok( $name, game( 1, 'CPC_MODE 2' ) );
    my @modes = grep { /^CPC_MODE_/ } @{ features( $r ) };
    is_deeply( \@modes, [ 'CPC_MODE_2' ], "$name: features.h defines CPC_MODE_2 and no other mode" );
    my $mono = run_ok( "$name (CPC_MODE 1_MONO)", game( 1, 'CPC_MODE 1_MONO' ) );
    unlink( "$mono->{gen}/features.h", "$r->{gen}/features.h" ) == 2 or die "unlink features.h: $!\n";
    my $diff = gen_diff( $mono->{gen}, $r->{gen} );
    ok( !defined( $diff ), "$name: same output as CPC_MODE 1_MONO but for features.h" ) or diag( $diff );
}

{
    my $name = 'T-datagen-21-mode-zx';
    my $zx   = run_ok( "$name (no CPC_MODE)", game( 0 ) );
    my $mode = run_ok( "$name (CPC_MODE 1_MONO)", game( 0, 'CPC_MODE 1_MONO' ) );
    my $diff = gen_diff( $zx->{gen}, $mode->{gen} );
    ok( !defined( $diff ), "$name: same output as no CPC_MODE" ) or diag( $diff );

    $name = 'T-datagen-21-mono-cells';
    my $zxj = run_ok( "$name (ZX, GFX_BACKEND JSP)", game( 0, 'GFX_BACKEND JSP' ) );
    unlink( "$zxj->{gen}/features.h", "$cpc->{gen}/features.h" ) == 2 or die "unlink features.h: $!\n";
    $diff = gen_diff( $zxj->{gen}, $cpc->{gen} );
    ok( !defined( $diff ), "$name: same output as the ZX game but for features.h" ) or diag( $diff );
}

# a CPC game with an arkos2 TRACKER (a song stub in .asm: datagen only moves
# it), with @lines added to its GAME_CONFIG
sub tracker_game {
    my ( $type, @lines ) = @_;
    my $t = game( 1, join( ' ', "TRACKER TYPE=$type", @lines ), 'TRACKER_SONG NAME=s FILE=game_data/music/s.asm', 'TRACKER_FXTABLE FILE=game_data/music/fx.asm' );
    write_file( $t, 'music/s.asm', "_tracker_song_s:\n" );
    write_file( $t, 'music/fx.asm', "; sound effects stub\n" );
    return $t;
}
{
    my $name = 'T-datagen-21-audio';
    my $r = run_ok( "$name (arkos2)", tracker_game( 'arkos2' ) );
    my %f = map { $_ => 1 } @{ features( $r ) };
    ok( $f{'AUDIO_MUSIC_BACKEND_CPC_AY'} && !$f{'AUDIO_SFX_BACKEND_CPC_AY'},
        "$name: arkos2 gives AUDIO_MUSIC_BACKEND_CPC_AY, not AUDIO_SFX_BACKEND_CPC_AY" ) or diag( join( ' ', sort keys %f ) );
    ok( -f "$r->{gen}/game_data_tracker_cpc.c" && -f "$r->{gen}/s.asm" && !-e "$r->{gen}/banked/128/s.asm",
        "$name: songs table in game_data_tracker_cpc.c, song in generated/, not in banked/128" );

    $r = run_ok( "$name (arkos2, FX_CHANNEL)", tracker_game( 'arkos2', 'FX_CHANNEL=1' ) );
    %f = map { $_ => 1 } @{ features( $r ) };
    ok( $f{'AUDIO_MUSIC_BACKEND_CPC_AY'} && $f{'AUDIO_SFX_BACKEND_CPC_AY'},
        "$name: FX_CHANNEL adds AUDIO_SFX_BACKEND_CPC_AY" ) or diag( join( ' ', sort keys %f ) );

    # vortex2 (#360): a .pt3 song, copied as is with an asm shim
    my $t = game( 1, 'TRACKER TYPE=vortex2', 'TRACKER_SONG NAME=s FILE=game_data/music/s.pt3' );
    write_file( $t, 'music/s.pt3', 'PT3' );
    $r = run_ok( "$name (vortex2)", $t );
    %f = map { $_ => 1 } @{ features( $r ) };
    ok( $f{'AUDIO_MUSIC_BACKEND_CPC_AY'} && $f{'AUDIO_MUSIC_VORTEX2'} && !$f{'AUDIO_SFX_BACKEND_CPC_AY'},
        "$name: vortex2 gives AUDIO_MUSIC_BACKEND_CPC_AY and AUDIO_MUSIC_VORTEX2" ) or diag( join( ' ', sort keys %f ) );
    ok( -f "$r->{gen}/game_data_tracker_cpc.c" && -f "$r->{gen}/s.pt3" && -f "$r->{gen}/vortex2_song_tracker_song_s.asm"
        && !-e "$r->{gen}/banked/128/s.pt3",
        "$name: vortex2 songs table in game_data_tracker_cpc.c, song and shim in generated/, not in banked/128" );
}

{
    my $name = 'T-datagen-21-gfx';
    foreach my $c ( [ 'GFX_BACKEND SP1', "\n\tGFX_BACKEND\tSP1" ],
                    [ 'SPRITE_ENGINE SP1', "\n\tSPRITE_ENGINE\tSP1" ] ) {
        my ( $what, $line ) = @$c;
        my $t = make_game();
        edit_file( $t, $GC, qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\tcpc464$line" );
        my $r = run_datagen( $t );
        isnt( $r->{status}, 0, "$name: a CPC 464 game with $what fails" );
        like( $r->{err}, qr{^Game Config: PLATFORM cpc464: the CPC sprite engine is JSP, not SP1: remove the SP1 setting \(JSP is the default on a CPC platform\), or add 'GFX_BACKEND JSP' to the PATCH_GAME_CONFIG of the game's cpc464 overlay$}m,
            "$name: $what: the message says why and what to do" ) or diag( $r->{err} );
    }
    # no GFX_BACKEND, with screens: JSP, the CPC default; the same output as
    # GFX_BACKEND JSP
    my %run;
    foreach my $line ( '', "\n\tGFX_BACKEND\tJSP" ) {
        my $t = make_game();
        edit_file( $t, $GC, qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\tcpc464$line" );
        $run{ $line } = run_ok( "$name: a CPC 464 game with screens and " . ( $line ? 'GFX_BACKEND JSP' : 'no GFX_BACKEND' ), $t );
    }
    my %f = map { $_ => 1 } @{ features( $run{''} ) };
    ok( $f{'GFX_BACKEND_JSP'} && $f{'SPRITE_ENGINE_JSP'} && !$f{'GFX_BACKEND_SP1'} && !$f{'SPRITE_ENGINE_SP1'},
        "$name: no GFX_BACKEND: features.h defines GFX_BACKEND_JSP and SPRITE_ENGINE_JSP, not SP1" )
        or diag( join( ' ', sort keys %f ) );
    my $diff = gen_diff( $run{"\n\tGFX_BACKEND\tJSP"}->{gen}, $run{''}->{gen} );
    ok( !defined( $diff ), "$name: no GFX_BACKEND: the output of GFX_BACKEND JSP" ) or diag( $diff );

    # no screens, no GFX_BACKEND: JSP too, the default on every CPC game
    # (#405; SP1 from #403 to #405)
    my $t = make_game();
    edit_file( $t, $GC, qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\tcpc464" );
    edit_file( $t, $GC, qr/^\tSCREEN\s+INITIAL=Main\n/m, '' );
    unlink( "$t/build/game_data/map/Main.gdata" ) or die "unlink Main.gdata: $!\n";
    my $r = run_ok( "$name: a CPC 464 game without screens and no GFX_BACKEND", $t );
    %f = map { $_ => 1 } @{ features( $r ) };
    ok( $f{'GFX_BACKEND_JSP'} && $f{'SPRITE_ENGINE_JSP'} && !$f{'GFX_BACKEND_SP1'} && !$f{'SPRITE_ENGINE_SP1'},
        "$name: without screens and no GFX_BACKEND: features.h defines GFX_BACKEND_JSP and SPRITE_ENGINE_JSP, not SP1" ) or diag( join( ' ', sort keys %f ) );
}

{
    my $name = 'T-datagen-21-loading';
    my $plain = run_ok( "$name (no LOADING_SCREEN)", game( 1 ) );
    # a CPC loading screen (#381): 320x200, 4 CPC colours, and one too big
    # (the first 2 colours only when $two)
    my $png = sub {
        my ( $t, $file, $w, $h, $two ) = @_;
        my $img = GD::Image->new( $w, $h, 1 );
        my @c = map { $img->colorAllocate( @$_ ) } [ 0, 0, 0 ], [ 0, 255, 255 ], [ 255, 0, 0 ], [ 255, 255, 0 ];
        $img->filledRectangle( 0, 0, $w - 1, $h - 1, $c[0] );
        $img->filledRectangle( 8, 8, 40, 40, $c[1] );
        $img->filledRectangle( 50, 8, 60, 20, $c[2] ) unless $two;
        $img->filledRectangle( 70, 8, 72, 10, $c[3] ) unless $two;
        mkdir( "$t/build/game_data/png" );
        open( my $fh, '>:raw', "$t/build/game_data/png/$file" ) or die "$file: $!\n";
        print $fh $img->png;
        close $fh;
    };

    # SCR=: a ZX screen, ignored on the CPC with a warning, LOADING_SCREEN
    # and WAIT_ANY_KEY out of features.h: the output of the game without it
    foreach my $args ( 'SCR=game_data/png/l.scr', 'SCR=game_data/png/l.scr WAIT_ANY_KEY=1' ) {
        my $r = run_ok( "$name ($args)", game( 1, "LOADING_SCREEN $args" ) );
        like( $r->{err}, qr{^Game Config: PLATFORM cpc464: LOADING_SCREEN SCR=\.\.\. ignored, a ZX screen: a CPC loading screen is LOADING_SCREEN PNG=}m,
            "$name: $args: a warning says why" ) or diag( $r->{err} );
        my $diff = gen_diff( $plain->{gen}, $r->{gen} );
        ok( !defined( $diff ), "$name: $args: the output of the game without it" ) or diag( $diff );
    }

    # PNG=: the screen and its inks in generated/, LOADING_SCREEN in
    # features.h; WAIT_ANY_KEY in features.h too, with no warning (#436)
    unlink( "$plain->{gen}/features.h" ) or die "unlink features.h: $!\n";
    foreach my $args ( 'PNG=game_data/png/l.png', 'PNG=game_data/png/l.png WAIT_ANY_KEY=1' ) {
        my $t = game( 1, "LOADING_SCREEN $args" );
        $png->( $t, 'l.png', 320, 200 );
        my $r = run_ok( "$name ($args)", $t );
        my %f = map { $_ => 1 } @{ features( $r ) };
        my $wait = ( $args =~ /WAIT_ANY_KEY/ ) ? 1 : 0;
        ok( $f{'LOADING_SCREEN'} && ( $f{'LOADING_SCREEN_WAIT_ANY_KEY'} ? 1 : 0 ) == $wait,
            "$name: $args: features.h has LOADING_SCREEN, " . ( $wait ? 'and' : 'not' ) . " LOADING_SCREEN_WAIT_ANY_KEY" ) or diag( join( ' ', sort keys %f ) );
        unlike( $r->{err}, qr{LOADING_SCREEN}, "$name: $args: no warning" ) or diag( $r->{err} );
        is( -s "$r->{gen}/loading_screen.scr", 16384, "$name: $args: generated/loading_screen.scr, 16384 bytes" );
        is( slurp( "$r->{gen}/loadscreen_inks.inc" ), "\tdefc\tLS_MODE = 1\n\tdefb\t0, 20, 6, 24\n",
            "$name: $args: generated/loadscreen_inks.inc, mode 1 and the inks by use: black, bright cyan, bright red, bright yellow" );
        unlink( map { "$r->{gen}/$_" } qw( features.h loading_screen.scr loadscreen_inks.inc ) ) == 3 or die "unlink: $!\n";
        my $diff = gen_diff( $plain->{gen}, $r->{gen} );
        ok( !defined( $diff ), "$name: $args: the rest is the output of the game without it" ) or diag( $diff );
    }

    # a PNG that is not 320x200 fails, saying so
    my $t = game( 1, 'LOADING_SCREEN PNG=game_data/png/l.png' );
    $png->( $t, 'l.png', 256, 192 );
    my $r = run_datagen( $t );
    isnt( $r->{status}, 0, "$name (256x192 PNG): datagen fails" );
    like( $r->{err}, qr{a CPC loading screen must be 320x200 pixels \(mode 1\), not 256x192}, "$name (256x192 PNG): the message says why" ) or diag( $r->{err} );

    # CPC_MODE=0, 1, 2 (#442): the screen in that mode, the mode and its
    # inks in loadscreen_inks.inc; the rest as without LOADING_SCREEN
    my $mode1;
    foreach my $mode ( [ 0, 160, "0, 20, 6, 24" . ", 0" x 12 ], [ 1, 320, "0, 20, 6, 24" ], [ 2, 640, "0, 20", 1 ] ) {
        my ( $m, $w, $inks, $two ) = @$mode;
        my $args = "PNG=game_data/png/l.png CPC_MODE=$m";
        my $t = game( 1, "LOADING_SCREEN $args" );
        $png->( $t, 'l.png', $w, 200, $two );
        my $r = run_ok( "$name ($args)", $t );
        my %f = map { $_ => 1 } @{ features( $r ) };
        ok( $f{'LOADING_SCREEN'}, "$name: $args: features.h has LOADING_SCREEN" ) or diag( join( ' ', sort keys %f ) );
        unlike( $r->{err}, qr{LOADING_SCREEN}, "$name: $args: no warning" ) or diag( $r->{err} );
        is( -s "$r->{gen}/loading_screen.scr", 16384, "$name: $args: generated/loading_screen.scr, 16384 bytes" );
        is( slurp( "$r->{gen}/loadscreen_inks.inc" ), "\tdefc\tLS_MODE = $m\n\tdefb\t$inks\n",
            "$name: $args: generated/loadscreen_inks.inc, mode $m and its inks by use" );
        my $scr = slurp( "$r->{gen}/loading_screen.scr" );
        if ( $m == 1 ) {
            $mode1 = $scr;
        } else {
            isnt( $scr, $mode1, "$name: $args: a screen not that of mode 1" );
        }
        unlink( map { "$r->{gen}/$_" } qw( features.h loading_screen.scr loadscreen_inks.inc ) ) == 3 or die "unlink: $!\n";
        my $diff = gen_diff( $plain->{gen}, $r->{gen} );
        ok( !defined( $diff ), "$name: $args: the rest is the output of the game without it" ) or diag( $diff );
    }
    # CPC_MODE=1 is the screen without it (PNG=..., above, the same image)
    {
        my $t = game( 1, 'LOADING_SCREEN PNG=game_data/png/l.png' );
        $png->( $t, 'l.png', 320, 200 );
        my $r = run_ok( "$name (no CPC_MODE)", $t );
        is( slurp( "$r->{gen}/loading_screen.scr" ), $mode1, "$name: CPC_MODE=1: the screen without CPC_MODE" );
    }
    # a mode 1 PNG in mode 0 fails, saying so; CPC_MODE=3 fails
    $t = game( 1, 'LOADING_SCREEN PNG=game_data/png/l.png CPC_MODE=0' );
    $png->( $t, 'l.png', 320, 200 );
    $r = run_datagen( $t );
    isnt( $r->{status}, 0, "$name (CPC_MODE=0, 320x200 PNG): datagen fails" );
    like( $r->{err}, qr{a CPC loading screen must be 160x200 pixels \(mode 0\), not 320x200}, "$name (CPC_MODE=0, 320x200 PNG): the message says why" ) or diag( $r->{err} );
    $t = game( 1, 'LOADING_SCREEN PNG=game_data/png/l.png CPC_MODE=3' );
    $png->( $t, 'l.png', 320, 200 );
    $r = run_datagen( $t );
    isnt( $r->{status}, 0, "$name (CPC_MODE=3): datagen fails" );
    like( $r->{err}, qr{LOADING_SCREEN: .*: CPC_MODE must be a number from 0 to 2, not '3'}, "$name (CPC_MODE=3): the message says why" ) or diag( $r->{err} );

    my $zx = run_ok( "$name (ZX)", game( 0, 'LOADING_SCREEN PNG=game_data/png/l.png WAIT_ANY_KEY=1 CPC_MODE=0' ) );
    unlike( $zx->{err}, qr{LOADING_SCREEN}, "$name: no warning on ZX" ) or diag( $zx->{err} );
    ok( !-e "$zx->{gen}/loading_screen.scr", "$name: no CPC loading screen on ZX" );
}

done_testing();
