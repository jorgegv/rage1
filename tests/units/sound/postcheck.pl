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

# POSTCHECK of the sound program (TEST-PLAN.md 6.14, 3.8):
#
#   postcheck.pl <variant> <target> <run dir>
#
# Compares the audio sections of the run (run.log AUD lines, audio.csv) with
# ref/<variant>.ref (tests/lib/audiocmp.pl) and prints one CASE line per
# case: U-sound-01, -02, -07 (beeper), U-sound-04 and U-sound-04-fx (arkos2:
# the songs; the effects), U-sound-05 (vortex2). With UPDATE_REFS=1 it first remakes ref/<variant>.ref from the
# variant's reference generator (refgen/refgen.sh): the same player, songs
# and effects run alone, without RAGE1.
#
# Expected values: the effect each SOUND name is bound to (the staged
# Game.gdata, and z88dk's sound/bit.h for the symbol of a BEEPFX name), the
# TRACKER line's FX_CHANNEL and FX_VOLUME (inverted volume 16 - FX_VOLUME,
# PlayerAkg_SoundEffects.asm), the section lengths and effect numbers of
# game_src/sound_ref.h, what a stop leaves in the AY (both players: mixer
# 0x3F, volumes 0) and the references.

use strict;
use warnings;

use FindBin;

my ( $variant, $target, $dir ) = @ARGV;
defined( $dir ) or die "usage: postcheck.pl <variant> <target> <run dir>\n";
my $here = $FindBin::Bin;
require "$here/../../lib/audiocmp.pl";

my %cases = (
    beeper  => [ 'U-sound-01', 'U-sound-02', 'U-sound-07' ],
    arkos2  => [ 'U-sound-04', 'U-sound-04-fx' ],
    vortex2 => [ 'U-sound-05' ],
    vortex2_packed => [ 'U-sound-05' ],
);
my @ids = @{ $cases{ $variant } // die "postcheck.pl: unknown variant $variant\n" };
# a packed song (#517) plays as the same song not packed
my $ref_variant = $variant =~ s/_packed$//r;
my $ref_file = "$here/ref/$ref_variant.ref";

sub fail_all {
    my $why = shift;
    print "CASE $_ FAIL $why\n" for @ids;
    exit 0;
}

if ( $ENV{ UPDATE_REFS } ) {
    system( "$here/refgen/refgen.sh", $ref_variant, "$dir/refgen" ) == 0
        or die "postcheck.pl: refgen.sh $ref_variant failed\n";
    AudioCmp::write_ref( $ref_file, $variant eq 'beeper' ? 'beeper' : 'ay',
        AudioCmp::read_csv( "$dir/refgen/audio.csv" ), AudioCmp::read_log( "$dir/refgen/run.log" ),
        "sound $ref_variant reference: made by tests/units/sound/refgen/refgen.sh $ref_variant\n"
        . "(make test-update-refs ONLY=" . join( ',', @ids ) . ")" );
}

-s "$dir/run.log" && -s "$dir/audio.csv" or fail_all( "no run.log or audio.csv in $dir" );
my ( $log, $csv, $ref );
eval {
    $log = AudioCmp::read_log( "$dir/run.log" );
    $csv = AudioCmp::read_csv( "$dir/audio.csv" );
    $ref = AudioCmp::read_ref( $ref_file );
    1;
} or fail_all( "unreadable input: $@" =~ s/\n/ /gr );

# game_src/sound_ref.h constants (those of other variants skipped)
my %c;
open( my $fh, '<', "$here/game_src/sound_ref.h" ) or die "postcheck.pl: sound_ref.h: $!\n";
my $skip = 0;
while ( <$fh> ) {
    $skip = $1 ne $variant if /^#ifdef\s+TEST_VARIANT_(\w+)/;
    $skip = 0 if /^#endif/;
    $c{ $1 } = $2 if !$skip && /^#define\s+(\w+)\s+(\d+)/;
}
close $fh;

# the staged game config
my @conf = do {
    open( my $g, '<', "$dir/game/game_data/game_config/Game.gdata" ) or die "postcheck.pl: Game.gdata: $!\n";
    <$g>;
};

# one CASE line from a list of [ check number, reason or undef ]
sub report {
    my ( $id, @checks ) = @_;
    for my $c ( @checks ) {
        next if !defined( $c->[ 1 ] );
        print "CASE $id FAIL check=$c->[0] $c->[1]\n";
        return;
    }
    print "CASE $id PASS\n";
}

sub sections { my $tag = shift; return grep { $_->{ tag } eq $tag } @{ $log->{ sections } } }

sub one {
    my ( $tag ) = @_;
    my @s = sections( $tag );
    return ( @s == 1 ? $s[ 0 ] : undef, @s == 1 ? undef : scalar( @s ) . " sections '$tag', want 1" );
}

if ( $variant eq 'beeper' ) {
    # the effect bound to a SOUND name: its BEEPFX name in Game.gdata; the
    # symbol of that name in z88dk's include/_DEVELOPMENT/common/sound/bit.h
    my %bfx = ( BEEPFX_JUMP_2 => '_bfx_3', BEEPFX_SELECT_7 => '_bfx_46', BEEPFX_JET_BURST => '_bfx_19' );
    my %sound = map { /^\s*SOUND\s+(\w+)=(\w+)/ ? ( $1 => $2 ) : () } @conf;
    # its addresses: main.map, and each dataset's map (on 128K a dataset that
    # names the effect links its own copy)
    my @maps = ( "$dir/main.map", glob( "$dir/build/generated/datasets/dataset_*.map" ) );
    my %addr;
    for my $m ( @maps ) {
        open( my $f, '<', $m ) or next;
        while ( <$f> ) { $addr{ $1 }{ hex( $2 ) } = 1 if /^(_bfx_\d+)\s*=\s*\$([0-9A-Fa-f]+)/ }
        close $f;
    }
    my $bound = sub {
        my ( $s, $name ) = @_;
        my $sym = $bfx{ $sound{ $name } // '' } // return "SOUND $name is not one of " . join( ',', sort keys %bfx );
        my $hl = hex( $s->{ fields }{ HL } // 'x' );
        return undef if $addr{ $sym }{ $hl };
        return sprintf( "tag %s: HL=%04X, not %s (%s)", $s->{ tag }, $hl, $sym,
            join( ',', map { sprintf( '%04X', $_ ) } sort keys %{ $addr{ $sym } // {} } ) );
    };
    my $fx_is_hl = sub {
        my $s = shift;
        return undef if defined( $s->{ fields }{ FX } ) && $s->{ fields }{ FX } eq ( $s->{ fields }{ HL } // '' );
        return "tag $s->{tag}: game_state.beeper_fx=" . ( $s->{ fields }{ FX } // '?' ) . " HL=" . ( $s->{ fields }{ HL } // '?' );
    };
    # the PLAY_SOUND path: beeper_request_fx, then beeper_play_pending_fx,
    # after the previous section and before this one
    my $path = sub {
        my ( $s, $after ) = @_;
        my ( $req ) = grep { $_->{ name } eq 'req' && $_->{ cycle } > $after && $_->{ cycle } < $s->{ begin } } @{ $log->{ marks } };
        my ( $pend ) = grep { $_->{ name } eq 'pending' && $_->{ cycle } > $after && $_->{ cycle } < $s->{ begin } } @{ $log->{ marks } };
        return undef if $req && $pend && $req->{ cycle } < $pend->{ cycle };
        return "tag $s->{tag}: no beeper_request_fx then beeper_play_pending_fx before it";
    };
    my $sect = sub { my $s = shift; return AudioCmp::beeper_section( $csv, $log, $s ) };
    my $edges = sub {
        my ( $s, $rtag ) = @_;
        my $r = $ref->{ beeper }{ $rtag } // return "no reference section $rtag";
        my $e = AudioCmp::cmp_edges( $r, $sect->( $s ), 10 );
        return defined( $e ) ? "tag $s->{tag}: $e" : undef;
    };

    # U-sound-01: PLAY_SOUND SOUND_ITEM_GRABBED (tag 1)
    my ( $s1, $e1 ) = one( 1 );
    report( 'U-sound-01', [ 1, $e1 ], $s1 ? (
        [ 2, $path->( $s1, 0 ) ], [ 3, $bound->( $s1, 'ITEM_GRABBED' ) ],
        [ 4, $fx_is_hl->( $s1 ) ], [ 5, $edges->( $s1, 1 ) ] ) : () );

    # U-sound-02: SOUND_GAME_WON from code (tag 2) and from a rule (tag 3)
    my ( $s2, $e2 ) = one( 2 );
    my ( $s3, $e3 ) = one( 3 );
    report( 'U-sound-02', [ 1, $e2 // $e3 ], ( $s2 && $s3 ) ? (
        [ 2, $bound->( $s2, 'GAME_WON' ) ], [ 3, $bound->( $s3, 'GAME_WON' ) ],
        [ 4, $path->( $s3, $s2->{ end } // $s2->{ begin } ) ], [ 5, $fx_is_hl->( $s3 ) ],
        [ 6, $edges->( $s2, 2 ) ], [ 7, $edges->( $s3, 2 ) ] ) : () );

    # U-sound-07: the edge intervals of every effect against its reference,
    # intervals with an interrupt dropped
    my %rtag = ( 1 => 1, 2 => 2, 3 => 2, 4 => 4 );
    my @c7;
    for my $t ( sort keys %rtag ) {
        my @s = sections( $t );
        push @c7, [ 1, @s ? undef : "no section '$t'" ];
        for my $s ( @s ) {
            my $r = $ref->{ beeper }{ $rtag{ $t } };
            my $e = $r ? AudioCmp::cmp_intervals( $r, $sect->( $s ) ) : "no reference section $rtag{$t}";
            push @c7, [ 2, defined( $e ) ? "tag $t: $e" : undef ];
        }
    }
    my @other = grep { !$rtag{ $_->{ tag } } } @{ $log->{ sections } };
    push @c7, [ 3, @other ? "unexpected section '$other[0]{tag}'" : undef ];
    push @c7, [ 4, $bound->( $_, 'GAME_OVER' ) ] for sections( 4 );
    report( 'U-sound-07', @c7 );
    exit 0;
}

# tracker variants: ticks 1..N of a section against the reference
my $id = $ids[ 0 ];
my @checks;
my $ticks = sub {
    my ( $tag, $chk, $from, $to ) = @_;
    my ( $s, $e ) = one( $tag );
    return [ $chk, $e ] if !$s;
    my $r = $ref->{ ay }{ $tag } // return [ $chk, "no reference section $tag" ];
    my $d = AudioCmp::cmp_ticks( $r, AudioCmp::ay_section( $csv, $log, $s ), $from, $to );
    return [ $chk, defined( $d ) ? "section $tag: $d" : undef ];
};

# 1: IN_GAME_SONG from the engine's start, the whole song
push @checks, $ticks->( 1, 1, 1, $c{ SONG_TICKS } );

# 2: tracker_stop(): the AY silenced (mixer all off, volumes 0) by the stop
# call, then STOP_TICKS ticks without a write
my ( $s2, $e2 ) = one( 2 );
push @checks, [ 2, $e2 ];
if ( $s2 ) {
    my $t = AudioCmp::ay_section( $csv, $log, $s2 );
    my ( undef, $tick1 ) = AudioCmp::section_ticks( $log, $s2 );
    my $st = AudioCmp::ay_state( $csv, $tick1 // 0 );
    my $bad = join( ' ', map { sprintf( 'R%d=%s', $_, defined( $st->{ $_ } ) ? sprintf( '%02X', $st->{ $_ } ) : '?' ) }
        grep { !defined( $st->{ $_ } ) || ( $_ == 7 ? ( $st->{ 7 } & 0x3F ) != 0x3F : $st->{ $_ } != 0 ) } 7 .. 10 );
    push @checks, [ 3, !defined( $tick1 ) ? 'section 2: no tick' : $bad ne '' ? "after tracker_stop: $bad" : undef ];
    my ( $w ) = grep { $_ > $#$t || $t->[ $_ ] ne '' } 1 .. $c{ STOP_TICKS };
    push @checks, [ 4, defined( $w ) ? ( $w > $#$t ? "section 2: only $#$t ticks" : "section 2 tick $w: '$t->[$w]'" ) : undef ];
}

# 3: menu_song selected while stopped, then started
push @checks, $ticks->( 3, 5, 1, $c{ SECT_TICKS } );

if ( $variant eq 'arkos2' ) {
    # 4: game_song selected while playing, up to the effect
    push @checks, $ticks->( 4, 6, 1, $c{ FX_AT } );
    report( $id, @checks );

    # U-sound-04-fx: the effects start on FX_CHANNEL at FX_VOLUME: FX_DIRECT
    # in section 4 (the ticks from it on against the reference), then FX_RULE
    # from the TRACKER_PLAY_FX rule
    my ( $line ) = grep { /^\s*TRACKER\s/ } @conf;
    my ( $ch ) = ( $line // '' ) =~ /FX_CHANNEL=(\d+)/;
    my ( $vol ) = ( $line // '' ) =~ /FX_VOLUME=(\d+)/;
    my @fx = grep { $_->{ name } eq 'fx' } @{ $log->{ marks } };
    my ( $s4 ) = sections( 4 );
    my @want = ( $c{ FX_DIRECT }, $c{ FX_RULE } );
    my $e = !defined( $vol ) ? 'no FX_CHANNEL/FX_VOLUME in Game.gdata'
        : @fx != 2 ? scalar( @fx ) . " effects started, want 2"
        : undef;
    for my $i ( 0 .. ( defined( $e ) ? -1 : 1 ) ) {
        my $f = $fx[ $i ]{ fields };
        $e //= "effect $i: A=$f->{A} C=$f->{C} B=$f->{B}, want A=$want[$i] C=$ch B=" . ( 16 - $vol )
            if $f->{ A } != $want[ $i ] || $f->{ C } != $ch || $f->{ B } != 16 - $vol;
    }
    $e //= 'the first effect is not in section 4' if !$s4 || $fx[ 0 ]{ cycle } < $s4->{ begin };
    report( 'U-sound-04-fx', [ 1, $e ], $ticks->( 4, 2, $c{ FX_AT } + 1, $c{ SECT_TICKS } ) );
    exit 0;
} else {
    # TRACKER_PLAY_FX ran inside the compared ticks of section 3 (and changed
    # none of them: check 5)
    my ( $s3 ) = sections( 3 );
    my @m = grep { $_->{ name } eq 'rulefx' } @{ $log->{ marks } };
    my $e = @m != 1 ? scalar( @m ) . " TRACKER_PLAY_FX actions, want 1" : undef;
    if ( !defined( $e ) && $s3 ) {
        my ( undef, @t ) = AudioCmp::section_ticks( $log, $s3 );
        $e = 'TRACKER_PLAY_FX not within section 3 ticks 1..' . $c{ SECT_TICKS }
            if @t < $c{ SECT_TICKS } || $m[ 0 ]{ cycle } < $t[ 0 ] || $m[ 0 ]{ cycle } > $t[ $c{ SECT_TICKS } - 1 ];
    }
    push @checks, [ 6, $e ];
}
report( $id, @checks );
exit 0;
