#!/usr/bin/env perl
# T-datagen-15: hero LIVES MAX_LIVES (doc/testing/TEST-PLAN.md §5.1, #175)
#
# DATAGEN.md: MAX_LIVES is optional, 1..255, default 255; INC_LIVES
# saturates at it, and NUM_LIVES must not exceed it.  The engine
# (engine/src/flow.c) uses 255 unless game_data.h defines HERO_MAX_LIVES.
#
#   -define   a MAX_LIVES below 255 (decimal or hex) gives
#             "#define HERO_MAX_LIVES <decimal>"; none, or 255, gives no
#             define, so games without MAX_LIVES generate the same output
#   -error    datagen exits non-zero naming MAX_LIVES or NUM_LIVES for a
#             MAX_LIVES out of 1..255, not a number or empty, and for a
#             NUM_LIVES above MAX_LIVES (or above the default 255)

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen edit_file slurp );
use Test::More;

my $HERO = 'heroes/Hero.gdata';

sub run_lives {
    my $lives = shift;
    my $t = make_game();
    edit_file( $t, $HERO, qr/^\tLIVES\t.*$/m, "\tLIVES\t\t$lives" );
    return run_datagen( $t );
}

# [ LIVES arguments, expected HERO_MAX_LIVES (undef: no define) ]
my @ok = (
    [ 'NUM_LIVES=3 BTILE=Block',                undef ],
    [ 'NUM_LIVES=3 MAX_LIVES=9 BTILE=Block',    9 ],
    [ 'NUM_LIVES=3 BTILE=Block MAX_LIVES=0x10', 16 ],
    [ 'NUM_LIVES=1 MAX_LIVES=1 BTILE=Block',    1 ],
    [ 'NUM_LIVES=9 MAX_LIVES=9 BTILE=Block',    9 ],
    [ 'NUM_LIVES=3 MAX_LIVES=254 BTILE=Block',  254 ],
    [ 'NUM_LIVES=3 MAX_LIVES=255 BTILE=Block',  undef ],
    [ 'NUM_LIVES=255 BTILE=Block',              undef ],
);
for my $c ( @ok ) {
    my ( $lives, $want ) = @$c;
    my $res = run_lives( $lives );
    is( $res->{status}, 0, "T-datagen-15-define: LIVES $lives: datagen exits 0" ) or diag( $res->{err} );
    my @def = slurp( "$res->{gen}/game_data.h" ) =~ /^#define\s+HERO_MAX_LIVES\s+(\S+)\s*$/mg;
    is_deeply( \@def, [ defined $want ? $want : () ],
        "T-datagen-15-define: LIVES $lives: " . ( defined $want ? "HERO_MAX_LIVES $want" : 'no HERO_MAX_LIVES' ) );
}

# [ LIVES arguments, error message ]
my @bad = (
    [ 'NUM_LIVES=3 MAX_LIVES=0 BTILE=Block',     qr/MAX_LIVES must be a number in 1\.\.255, not '0'/ ],
    [ 'NUM_LIVES=3 MAX_LIVES=256 BTILE=Block',   qr/MAX_LIVES must be a number in 1\.\.255, not '256'/ ],
    [ 'NUM_LIVES=3 MAX_LIVES=0x100 BTILE=Block', qr/MAX_LIVES must be a number in 1\.\.255, not '0x100'/ ],
    [ 'NUM_LIVES=3 MAX_LIVES=many BTILE=Block',  qr/MAX_LIVES must be a number in 1\.\.255, not 'many'/ ],
    [ 'NUM_LIVES=3 MAX_LIVES= BTILE=Block',      qr/MAX_LIVES must be a number in 1\.\.255, not ''/ ],
    [ 'NUM_LIVES=10 MAX_LIVES=9 BTILE=Block',    qr/NUM_LIVES must be a number not above MAX_LIVES \(9\), not '10'/ ],
    [ 'NUM_LIVES=256 BTILE=Block',               qr/NUM_LIVES must be a number not above MAX_LIVES \(255\), not '256'/ ],
);
for my $c ( @bad ) {
    my ( $lives, $re ) = @$c;
    my $res = run_lives( $lives );
    isnt( $res->{status}, 0, "T-datagen-15-error: LIVES $lives: datagen exits non-zero" );
    like( $res->{err}, $re, "T-datagen-15-error: LIVES $lives: message" );
}

done_testing();
