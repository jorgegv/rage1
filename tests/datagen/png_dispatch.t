#!/usr/bin/perl
# Unit test for RAGE::Datagen::PngDispatch (Task 6 Stage 2 extraction).
#
# This test covers: platform/fn routing (ZX, and CPC in every CPC_MODE that
# datagen accepts, which take the ZX route), the CPC mono deferred-object
# transform pipeline, all die paths, and that the module reads the game_config
# of the RAGE::Datagen::Context object it is given.
#
# datagen does not reach the CPC mono and full-colour paths now: every CPC_MODE
# it accepts takes the ZX route.  They are tested here with a mode that is not
# one of them.
#
# Run: perl tests/datagen/png_dispatch.t
use strict;
use warnings;
# the main:: PNG stubs below are read only indirectly (via main->can / the
# module), so silence "used only once".
no warnings 'once';
use FindBin;
use lib "$FindBin::Bin/../../lib";
use Test::More;

use_ok( 'RAGE::Datagen::Context' );
use_ok( 'RAGE::Datagen::PngDispatch' );

# Stub the RAGE::PNGFileUtils subs (which install into main::) so we can verify
# routing and transform replay without GD / real PNG files.  Each records its
# call into @calls and returns a recognizable value.
our @calls;
*main::load_png_file = sub { push @calls, [ 'load_png_file', @_ ]; return { png => $_[0] }; };
*main::png_rotate    = sub { push @calls, [ 'png_rotate',    @_ ]; return $_[0]; };
*main::png_hmirror   = sub { push @calls, [ 'png_hmirror',   @_ ]; return $_[0]; };
*main::png_vmirror   = sub { push @calls, [ 'png_vmirror',   @_ ]; return $_[0]; };
*main::map_png_colors_to_zx_colors = sub { push @calls, [ 'map',      @_ ]; return 1; };
*main::png_to_pixels_and_attrs     = sub { push @calls, [ 'topixels', @_ ]; return { pixels => 'PX' }; };

# the context, in a CPC mode that is not one of datagen's (see above)
my $ctx = RAGE::Datagen::Context->new(
    game_config => { color => { mode => 'mono' }, platform => 'cpc464', cpc_mode => 'other' } );
isa_ok( $ctx, 'RAGE::Datagen::Context', 'Context->new returns a blessed object' );

# convenience: the dispatcher, with the context
my $dispatch = sub { return RAGE::Datagen::PngDispatch::dispatch_png_asset_handling( $ctx, @_ ) };

# --- ZX branch: route to the main:: PNG sub by name ------------------------
{
    @calls = ();
    my $r = $dispatch->( 'zx48', 'load_png_file', '/p.png' );
    is_deeply( \@calls, [ [ 'load_png_file', '/p.png' ] ],
        'zx routes load_png_file to the main:: sub with args' );
    is_deeply( $r, { png => '/p.png' }, 'zx returns the main:: sub result' );
}
{
    eval { $dispatch->( 'zx48', 'no_such_sub' ) };
    like( $@, qr/no PNG-asset sub 'no_such_sub'/,
        'zx unknown fn dies' );
}

# --- CPC, in every mode of datagen (and the default): the ZX route ----------
foreach my $mode ( undef, qw( 1_MONO 1 1_IMASK 2 0 0_IMASK ) ) {
    local $ctx->{game_config} = { platform => 'cpc464', cpc_mode => $mode };
    @calls = ();
    my $r = $dispatch->( 'cpc464', 'load_png_file', '/p.png' );
    is_deeply( [ $r, @calls ], [ { png => '/p.png' }, [ 'load_png_file', '/p.png' ] ],
        'cpc routes load_png_file to the main:: sub, CPC_MODE ' . ( $mode // '(none)' ) );
}

# --- CPC MONO: load returns a deferred object ------------------------------
my $obj = $dispatch->( 'cpc464', 'load_png_file', '/q.png' );
is( $obj->{'__cpc_mono'}, 1, 'cpc mono load returns a deferred object' );
is( $obj->{'path'}, '/q.png', 'deferred object carries the source path' );
is_deeply( $obj->{'transforms'}, [], 'deferred object starts with no transforms' );

# --- CPC MONO: transforms accumulate in order ------------------------------
$dispatch->( 'cpc464', 'png_rotate',  $obj, 90 );
$dispatch->( 'cpc464', 'png_hmirror', $obj );
$dispatch->( 'cpc464', 'png_vmirror', $obj );
is_deeply( $obj->{'transforms'},
    [ { op => 'rotate', deg => 90 }, { op => 'hmirror' }, { op => 'vmirror' } ],
    'cpc mono accumulates transforms in call order' );

# --- CPC MONO: map_png_colors_to_zx_colors is a deferred no-op -------------
is( $dispatch->( 'cpc464', 'map_png_colors_to_zx_colors', $obj ), 1,
    'cpc mono map_png_colors_to_zx_colors returns 1 (deferred no-op)' );

# --- CPC MONO terminal: replays transforms then runs the ZX pipeline -------
{
    @calls = ();
    my $data = $dispatch->( 'cpc464', 'png_to_pixels_and_attrs', $obj, 0, 0, 16, 16 );
    is( $calls[0][0], 'load_png_file', 'terminal loads the PNG first' );
    is( $calls[0][1], '/q.png',        'terminal loads the recorded path' );
    is( $calls[1][0], 'png_rotate',    'replays rotate first' );
    is( $calls[1][2], 90,              'replays rotate degrees' );
    is( $calls[2][0], 'png_hmirror',   'replays hmirror second' );
    is( $calls[3][0], 'png_vmirror',   'replays vmirror third' );
    is( $calls[4][0], 'map',           'colour-maps after transforms' );
    is( $calls[5][0], 'topixels',      'extracts pixels last' );
    is_deeply( [ @{ $calls[5] }[ 2 .. 5 ] ], [ 0, 0, 16, 16 ],
        'extract receives xpos/ypos/width/height' );
    is_deeply( $data, { pixels => 'PX' }, 'terminal returns the pipeline result' );
}

# --- CPC MONO: PNG sprite assets are unsupported (die) ---------------------
{
    my $sobj = $dispatch->( 'cpc464', 'load_png_file', '/s.png' );
    eval { $dispatch->( 'cpc464', 'pick_pixel_data_by_color_from_png', $sobj ) };
    like( $@, qr/CPC PNG sprite assets are not supported/,
        'cpc mono PNG sprite asset dies' );
}

# --- CPC FULL-COLOUR: unsupported since R10 (die) -------------------
# Changing the context's config must be visible to the module.
$ctx->{game_config}{'color'}{'mode'} = 'full';
{
    eval { $dispatch->( 'cpc464', 'load_png_file', '/x.png' ) };
    like( $@, qr/full-colour CPC PNG assets are not/,
        'cpc full-colour dies; the module sees the config change' );
}

# --- a new game_config in the context (as datagen.pl's parser sets it) ------
$ctx->{game_config} = { color => { mode => 'mono' }, platform => 'cpc464', cpc_mode => 'other' };
{
    my $r = $dispatch->( 'cpc464', 'load_png_file', '/y.png' );
    is( $r->{'__cpc_mono'}, 1,
        'the module sees a new game_config in the context' );
}

# --- unknown platform / undef args die -------------------------------------
{
    eval { $dispatch->( 'amiga', 'load_png_file', '/z.png' ) };
    like( $@, qr/Unknown platform 'amiga'/, 'unknown platform dies' );
    eval { $dispatch->( undef, 'load_png_file' ) };
    like( $@, qr/platform is undefined/, 'undef platform dies' );
    eval { $dispatch->( 'zx48', undef ) };
    like( $@, qr/function name is undefined/, 'undef fn dies' );
}

done_testing();
