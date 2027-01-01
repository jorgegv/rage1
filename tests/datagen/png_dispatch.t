#!/usr/bin/perl
# Unit test for RAGE::Datagen::PngDispatch (Task 6 Stage 2 extraction).
#
# This test covers: platform/fn routing (ZX, and CPC in every CPC_MODE that
# datagen accepts, which take the same route) and all die paths.
#
# Run: perl tests/datagen/png_dispatch.t
use strict;
use warnings;
# the main:: PNG stub below is read only indirectly (via main->can / the
# module), so silence "used only once".
no warnings 'once';
use FindBin;
use lib "$FindBin::Bin/../../lib";
use Test::More;

use_ok( 'RAGE::Datagen::Context' );
use_ok( 'RAGE::Datagen::PngDispatch' );

# Stub a sub of RAGE::PNGFileUtils (which installs into main::) so we can verify
# routing without GD / real PNG files.  It records its call into @calls and
# returns a recognizable value.
our @calls;
*main::load_png_file = sub { push @calls, [ 'load_png_file', @_ ]; return { png => $_[0] }; };

my $ctx = RAGE::Datagen::Context->new( game_config => { platform => 'zx48' } );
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
