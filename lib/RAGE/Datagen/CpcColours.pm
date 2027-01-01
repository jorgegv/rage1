package RAGE::Datagen::CpcColours;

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
## RAGE::Datagen::CpcColours — the colours of a CPC_MODE 1 game (#352): its
## palette of 4 CPC firmware colours, and the pens the ZX colours of its
## BTiles, sprites and text are drawn in (doc/design/DATAGEN.md, CPC_MODE).  A
## CPC_MODE 0 game (#431) has 16 pens, and its BTiles and sprites are CPC art.
##
##   my $c = cpc_colours( $ctx );          # built once, after parsing
##   my ( $ink_pen, $paper_pen ) = $c->attr_pens( 'INK_RED | PAPER_BLACK' );
##
## ZX colour -> CPC firmware colour: the game's CPC_COLOR_MAP, else the table
## below.  Firmware colour -> pen: its entry in the palette, else the nearest
## palette colour.  The palette is CPC_PALETTE, else the automatic one: pen 0
## the paper and pen 1 the ink of DEFAULT_BG_ATTR, pens 2 and 3 (2 to 15 in
## mode 0) the other colours the BTiles and sprites use most.
##
################################################################################

use strict;
use warnings;
use utf8;

use GD;

use RAGE::CPCGfx;
use RAGE::Datagen::BuildFeatures qw( cpc_mode );

use Exporter 'import';
our @EXPORT_OK = qw( cpc_pens cpc_colours load_cpc_png_region png_pixel_rgb fw_of_rgb rgb_of_fw is_cpc_rgb is_color_map_key hw_ink_of_fw fw_of_color_name );

my @zx_names = qw( BLACK BLUE RED MAGENTA GREEN CYAN YELLOW WHITE );
my %zx_index = map { $zx_names[ $_ ] => $_ } 0 .. 7;

# the firmware colours of the ZX colours 0..7, without and with BRIGHT
my @fw_normal = ( 0, 1, 3, 4, 9, 10, 12, 13 );
my @fw_bright = ( 0, 2, 6, 8, 18, 20, 24, 26 );

# gate array (hardware) ink number of each firmware colour 0..26
my @fw_to_hw = (
    0x14, 0x04, 0x15, 0x1C, 0x18, 0x1D, 0x0C, 0x05, 0x0D,
    0x16, 0x06, 0x17, 0x1E, 0x00, 0x1F, 0x0E, 0x07, 0x0F,
    0x12, 0x02, 0x13, 0x1A, 0x19, 0x1B, 0x0A, 0x03, 0x0B,
);

# the gate array ink number of firmware colour 0..26 (CPC_SET_INK, #433)
sub hw_ink_of_fw { return $fw_to_hw[ $_[0] ]; }

# the CPC_COLOR_MAP keys: the ZX colour names, alone or with BRIGHT_
sub is_color_map_key {
    my $k = shift;
    $k =~ s/^BRIGHT_//;
    return exists( $zx_index{ $k } );
}

# the firmware colour of a CPC_COLOR_MAP colour name (CPC_SET_INK, #433):
# the game's CPC_COLOR_MAP entry, else the table above
sub fw_of_color_name {
    my ( $ctx, $name ) = @_;
    my $fw = $ctx->{game_config}{'cpc_color_map'}{ $name };
    return $fw if defined( $fw );
    my $bright = ( $name =~ s/^BRIGHT_// );
    return ( $bright ? $fw_bright[ $zx_index{ $name } ] : $fw_normal[ $zx_index{ $name } ] );
}

# firmware colour n is 9 G + 3 R + B, each level 0..2
sub _levels {
    my $fw = shift;
    return ( int( $fw / 3 ) % 3, int( $fw / 9 ), $fw % 3 );    # R, G, B
}

# true if each component of a PNG colour 'rrggbb' is a CPC level: 00, 80
# (or 7f) or ff
sub is_cpc_rgb {
    my $rgb = lc( shift );
    return $rgb =~ /^(?:00|7f|80|ff){3}$/;
}

# the firmware colour nearest to a PNG colour 'rrggbb' (levels 0x00, 0x80, 0xFF)
sub fw_of_rgb {
    my $rgb = shift;
    my ( $r, $g, $b ) = map { my $v = hex( $_ ); $v < 0x40 ? 0 : ( $v < 0xC0 ? 1 : 2 ) }
        ( $rgb =~ /^(..)(..)(..)$/ );
    return 9 * $g + 3 * $r + $b;
}

# the PNG colour 'RRGGBB' of firmware colour 0..26
sub rgb_of_fw { return join( '', map { ( '00', '80', 'FF' )[ $_ ] } _levels( $_[0] ) ); }

# ( ink, paper, bright ) of a ZX attribute written as in .gdata: INK_<colour>,
# PAPER_<colour>, BRIGHT and FLASH joined by '|', or a number
sub zx_attr {
    my $expr = shift;
    my ( $ink, $paper, $bright ) = ( 0, 0, 0 );
    foreach my $t ( split( /\|/, $expr ) ) {
        $t =~ s/^\s+|\s+$//g;
        if    ( $t =~ /^INK_(\w+)$/   and exists( $zx_index{ $1 } ) ) { $ink   = $zx_index{ $1 }; }
        elsif ( $t =~ /^PAPER_(\w+)$/ and exists( $zx_index{ $1 } ) ) { $paper = $zx_index{ $1 }; }
        elsif ( $t eq 'BRIGHT' ) { $bright = 1; }
        elsif ( $t eq 'FLASH' or $t eq '' ) { }
        elsif ( $t =~ /^(0x[0-9a-f]+|\d+)$/i ) {
            my $v = ( $t =~ /^0x/i ) ? hex( $t ) : $t;
            $ink   |= $v & 7;
            $paper |= ( $v >> 3 ) & 7;
            $bright = 1 if $v & 0x40;
        }
        else { die "CPC_MODE 1: cannot read the colours of the attribute '$expr' ('$t')\n"; }
    }
    return ( $ink, $paper, $bright );
}

# the number of pens of the palette datagen gives a game built for a CPC
# platform: 4 in CPC_MODE 1 and 1_IMASK (#399), 16 in CPC_MODE 0 (#431) and
# 0_IMASK (#432); 0 when it gives none (CPC_MODE 1_MONO and 2, ZX)
sub cpc_pens {
    my $ctx = shift;
    return 0 if ( $ctx->{game_config}{'platform'} // '' ) !~ /^cpc/;
    return { '1' => 4, '1_IMASK' => 4, '0' => 16, '0_IMASK' => 16 }->{ cpc_mode( $ctx ) } // 0;
}

# cpc_colours( $ctx ): the game's colours, built the first time it is called
# (once all the .gdata files are read, so that overlays count)
sub cpc_colours {
    my $ctx = shift;
    $ctx->{'cpc_colours'} //= __PACKAGE__->_new( $ctx );
    return $ctx->{'cpc_colours'};
}

sub _new {
    my ( $class, $ctx ) = @_;
    my $self = bless { ctx => $ctx, map => $ctx->{game_config}{'cpc_color_map'} // {},
        mode => ( cpc_mode( $ctx ) =~ /^0(_IMASK)?$/ ? 0 : 1 ), pens => ( cpc_pens( $ctx ) || 4 ) }, $class;

    my ( $ink, $paper, $bright ) = zx_attr( $ctx->{game_config}{'default_bg_attr'} // '0' );
    $self->{'bg_ink_fw'}   = $self->fw_of_zx( $ink, $bright );
    $self->{'bg_paper_fw'} = $self->fw_of_zx( $paper, $bright );

    # each sprite's colour: the one most of the enemies drawn with it have
    # (the first of them on a tie), else DEFAULT_BG_ATTR's ink.  The hero's
    # COLOR and its bullets' count as one more enemy each (#510)
    my @users = map { @{ $_->{'enemies'} || [] } } @{ $ctx->{all_screens} };
    my $hero = $ctx->{hero} || {};
    push @users, $hero if defined( $hero->{'color'} );
    push @users, $hero->{'bullet'} if $hero->{'bullet'} and defined( $hero->{'bullet'}{'color'} );
    my ( %count, %first );
    my $n = 0;
    foreach my $e ( @users ) {
        next if not defined( $e->{'color'} );
        my ( $i, undef, $b ) = zx_attr( $e->{'color'} );
        my $fw = $self->fw_of_zx( $i, $b );
        $count{ $e->{'sprite'} }{ $fw }++;
        $first{ $e->{'sprite'} }{ $fw } //= $n++;
    }
    foreach my $s ( @{ $ctx->{all_sprites} } ) {
        my $c = $count{ $s->{'name'} };
        $s->{'cpc_ink_fw'} = $c
            ? ( sort { $c->{ $b } <=> $c->{ $a } or $first{ $s->{'name'} }{ $a } <=> $first{ $s->{'name'} }{ $b } } keys %$c )[0]
            : $self->{'bg_ink_fw'};
    }

    if ( defined( $ctx->{game_config}{'cpc_palette'} ) ) {
        $self->{'palette'} = [ split( /,/, $ctx->{game_config}{'cpc_palette'} ) ];
    } else {
        $self->{'palette'} = $self->_auto_palette();
    }
    my @pal = @{ $self->{'palette'} };
    warn "CPC_MODE $self->{mode}: every pen of the palette is firmware colour $pal[0], nothing drawn will show\n"
        if not grep { $_ != $pal[0] } @pal;
    return $self;
}

# how many times each BTile is placed on the screens (#474): its screen
# BTiles (SCREEN_DATA included), the positions of its BACKGROUND times the
# chance of each, its ITEMs and CRUMBs
sub _btile_placements {
    my $ctx = shift;
    my %n;
    foreach my $screen ( @{ $ctx->{all_screens} } ) {
        $n{ $_->{'btile'} }++ foreach @{ $screen->{'btiles'} || [] };
        if ( my $bg = $screen->{'background'} ) {
            my $t = $ctx->{all_btiles}[ $ctx->{btile_name_to_index}{ $bg->{'btile'} } ];
            my $positions = int( ( $bg->{'width'} + $t->{'cols'} - 1 ) / $t->{'cols'} ) *
                            int( ( $bg->{'height'} + $t->{'rows'} - 1 ) / $t->{'rows'} );
            # the engine draws each position when ( uint8_t ) rand() <= PROBABILITY
            # (255 if not given), none when it is 0
            my $p = $bg->{'probability'} // 255;
            $n{ $bg->{'btile'} } += $positions * ( $p + 1 ) / 256 if $p;
        }
        $n{ $ctx->{all_items}[ $_ ]{'btile'} }++ foreach @{ $screen->{'items'} || [] };
        $n{ $ctx->{all_crumb_types}[ $ctx->{crumb_type_name_to_index}{ $_->{'type'} } ]{'btile'} }++
            foreach @{ $screen->{'crumbs'} || [] };
    }
    return \%n;
}

# pen 0 DEFAULT_BG_ATTR's paper, pen 1 its ink, then the colours used in most
# 8x8 cells of BTiles and sprites (the lower firmware number on a tie), up
# to the 4 pens of mode 1 or the 16 of mode 0; pens left over repeat pen 0.
# A BTile's cells count once per placement on the screens (once if it has
# none), a sprite's once per frame
sub _auto_palette {
    my $self = shift;
    my $ctx = $self->{'ctx'};
    my %cells;
    my $mono_attr = ( lc( $ctx->{game_config}{'color'}{'mode'} // 'full' ) eq 'mono' )
        ? $ctx->{game_config}{'color'}{'gamearea_attr'} : undef;
    my $placed = _btile_placements( $ctx );
    foreach my $t ( @{ $ctx->{all_btiles} } ) {
        my $w = $placed->{ $t->{'name'} } || 1;
        if ( $t->{'cpc_png'} ) {
            $cells{ $_ } += $w foreach map { @$_ } _png_cell_colours( $t->{'cpc_png'}, $t->{'cols'} );
            next;
        }
        foreach my $attr ( @{ $t->{'attr'} || $t->{'png_attr'} || [] } ) {
            my ( $i, $p, $b ) = zx_attr( $mono_attr // $attr );
            $cells{ $self->fw_of_zx( $i, $b ) } += $w;
            $cells{ $self->fw_of_zx( $p, $b ) } += $w;
        }
    }
    foreach my $s ( @{ $ctx->{all_sprites} } ) {
        if ( $s->{'cpc_png'} ) {
            $cells{ $_ }++ foreach map { @$_ } _png_cell_colours( $s->{'cpc_png'}, $s->{'cols'}, $s->{'cpc_png_mask'} );
            next;
        }
        $cells{ $s->{'cpc_ink_fw'} } += $s->{'rows'} * $s->{'cols'} * $s->{'frames'};
    }
    my @pal = ( $self->{'bg_paper_fw'} );
    foreach my $fw ( $self->{'bg_ink_fw'}, sort { $cells{ $b } <=> $cells{ $a } or $a <=> $b } keys %cells ) {
        push @pal, $fw if @pal < $self->{'pens'} and not grep { $_ == $fw } @pal;
    }
    push @pal, $pal[0] while @pal < $self->{'pens'};
    return \@pal;
}

# the firmware colours in each 8x8 cell of a CPC PNG region (rows of 'rrggbb'),
# the mask colour left out; a list of [ colours ] per cell
sub _png_cell_colours {
    my ( $png, $cols, $mask ) = @_;
    my @cells;
    foreach my $y ( 0 .. $#$png ) {
        foreach my $x ( 0 .. $#{ $png->[ $y ] } ) {
            my $rgb = $png->[ $y ][ $x ];
            next if defined( $mask ) and $rgb eq $mask;
            $cells[ int( $y / 8 ) * $cols + int( $x / 8 ) ]{ fw_of_rgb( $rgb ) } = 1;
        }
    }
    return map { [ keys %{ $_ || {} } ] } @cells;
}

# the firmware colour of ZX colour 0..7, with BRIGHT if $bright
sub fw_of_zx {
    my ( $self, $c, $bright ) = @_;
    my $key = ( $bright ? 'BRIGHT_' : '' ) . $zx_names[ $c ];
    return $self->{'map'}{ $key } // ( $bright ? $fw_bright[ $c ] : $fw_normal[ $c ] );
}

sub palette { return @{ $_[0]->{'palette'} }; }

# the gate array inks of the 4 pens (16 in mode 0)
sub palette_hw_inks { return map { $fw_to_hw[ $_ ] } @{ $_[0]->{'palette'} }; }

# the pen of a firmware colour: its palette entry, else the nearest palette
# colour (the lower pen on a tie), leaving out the pens of colour $not if
# given (undef if every pen has that colour)
sub pen_of_fw {
    my ( $self, $fw, $not ) = @_;
    my @pal = @{ $self->{'palette'} };
    my ( $best, $bestd );
    my @c = _levels( $fw );
    foreach my $p ( 0 .. $#pal ) {
        next if defined( $not ) and $pal[ $p ] == $not;
        my @q = _levels( $pal[ $p ] );
        my $d = ( $c[0] - $q[0] ) ** 2 + ( $c[1] - $q[1] ) ** 2 + ( $c[2] - $q[2] ) ** 2;
        ( $best, $bestd ) = ( $p, $d ) if not defined( $bestd ) or $d < $bestd;
    }
    return $best;
}

# ( ink pen, paper pen ) of two firmware colours: when they are different
# colours but fall on the same pen, the ink takes the nearest other pen, so
# that the shape stays visible
sub _pens {
    my ( $self, $ink_fw, $paper_fw ) = @_;
    my $pp = $self->pen_of_fw( $paper_fw );
    my $ip = $self->pen_of_fw( $ink_fw );
    $ip = $self->pen_of_fw( $ink_fw, $self->{'palette'}[ $pp ] ) // $ip if $ip == $pp and $ink_fw != $paper_fw;
    return ( $ip, $pp );
}

# ( ink pen, paper pen ) of a BTile cell with ZX attribute $attr (in a game
# with COLOR MODE=MONO, the GAMEAREA_ATTR)
sub attr_pens {
    my ( $self, $attr ) = @_;
    my $gc = $self->{'ctx'}{game_config};
    $attr = $gc->{'color'}{'gamearea_attr'} if lc( $gc->{'color'}{'mode'} // 'full' ) eq 'mono';
    my ( $i, $p, $b ) = zx_attr( $attr );
    return $self->_pens( $self->fw_of_zx( $i, $b ), $self->fw_of_zx( $p, $b ) );
}

# ( ink pen, paper pen ) of text: DEFAULT_BG_ATTR's ink and paper
sub text_pens {
    my $self = shift;
    return $self->_pens( $self->{'bg_ink_fw'}, $self->{'bg_paper_fw'} );
}

# the pen of a sprite's set pixels (its clear pixels are pen 0)
sub sprite_pen {
    my ( $self, $sprite ) = @_;
    return ( $self->_pens( $sprite->{'cpc_ink_fw'}, $self->{'palette'}[0] ) )[0];
}

# CPC_MODE 1_MONO with a CPC_PALETTE: the pens 1..3 a sprite is drawn in for
# each ZX colour of its COLOR (0..7, then with BRIGHT): the colour's palette
# entry, else the nearest one, never pen 0's colour
sub mono_sprite_pens {
    my $self = shift;
    return map { $self->pen_of_fw( $self->fw_of_zx( $_ & 7, $_ >> 3 ), $self->{'palette'}[0] ) // 1 } 0 .. 15;
}

# a 1 bpp glyph (8 bytes, top row first, leftmost pixel in bit 7) as a mode 1
# cell (16 bytes, column-major), in the text pens (#353); a mode 0 cell (32
# bytes) in CPC_MODE 0 (#431)
sub glyph_bytes {
    my ( $self, @rows ) = @_;
    my ( $ip, $pp ) = $self->text_pens();
    my $pen = [ map { my $b = $_; [ map { ( ( $b >> ( 7 - $_ ) ) & 1 ) ? $ip : $pp } 0 .. 7 ] } @rows ];
    return @{ RAGE::CPCGfx::tile_bytes( $pen, [], 1, 1, $self->{'mode'} ) };
}

# the pen of each pixel in rows @$lines of the CPC PNG art of $obj (a
# $what: BTile or Sprite); undef for the mask colour.  Each colour must be in
# the palette: CPC art is drawn as it is, never in a near pen
sub png_pens {
    my ( $self, $obj, $what, $lines, $mask ) = @_;
    my @pal = @{ $self->{'palette'} };
    my %pen = map { $pal[ $_ ] => $_ } reverse 0 .. $#pal;    # the lowest pen of each colour
    my @pens;
    foreach my $y ( @$lines ) {
        my @row;
        foreach my $rgb ( @{ $obj->{'cpc_png'}[ $y ] } ) {
            if ( defined( $mask ) and $rgb eq $mask ) {
                push @row, undef;
                next;
            }
            my $fw = fw_of_rgb( $rgb );
            defined( $pen{ $fw } ) or
                die sprintf( "%s '%s': CPC_PNG_DATA %s: colour %s (firmware colour %d) is not in the palette (firmware colours %s)%s\n",
                    $what, $obj->{'name'}, $obj->{'cpc_png_file'}[ $y ], $rgb, $fw, join( ',', @pal ),
                    defined( $self->{'ctx'}{game_config}{'cpc_palette'} ) ? '' : ', chosen by datagen: give a CPC_PALETTE with it' );
            push @row, $pen{ $fw };
        }
        push @pens, \@row;
    }
    return \@pens;
}

# png_pixel_rgb( $png, $x, $y ): the colour of a pixel of a GD image loaded in
# truecolor, 'rrggbb'; black if the pixel is transparent, as load_png_file of
# RAGE::PNGFileUtils gives it: its alpha is 127, or it is the transparent
# colour of the image
sub png_pixel_rgb {
    my ( $png, $x, $y ) = @_;
    my $index = $png->getPixel( $x, $y );
    return '000000' if $index == $png->transparent or $png->alpha( $index ) == 127;
    return sprintf( '%02x%02x%02x', $png->rgb( $index ) );
}

# load_cpc_png_region( $file, $x, $y, $w, $h ): the colours of a region of a
# PNG file, rows of 'rrggbb' strings (its own loader: RAGE::PNGFileUtils
# caches its images and maps them to ZX colours in place)
sub load_cpc_png_region {
    my ( $file, $x, $y, $w, $h ) = @_;
    my $png = eval { GD::Image->newFromPng( $file, 1 ) } or die "could not load PNG file $file\n";
    ( $x + $w <= $png->width and $y + $h <= $png->height ) or
        die sprintf( "PNG file %s is %dx%d, the region %dx%d at %d,%d does not fit\n",
            $file, $png->width, $png->height, $w, $h, $x, $y );
    return [ map { my $row = $_; [ map { png_pixel_rgb( $png, $_, $row ) } $x .. $x + $w - 1 ] } $y .. $y + $h - 1 ];
}

1;
