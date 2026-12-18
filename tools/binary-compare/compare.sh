#!/bin/bash
# compare.sh <refdir> <treedir> (#334, used by binary-compare.sh): compare two
# build-collect.sh outputs of one game.  Prints, ref -> tree:
#   binaries        every .bin (any case), .tap, .dsk, .cpc, .cdt (#410: the CPC
#                   outputs too), and the CPC disc files without an
#                   extension, GAME, MAIN and GAME.B<n> (#428):
#                   SAME, DIFF (sizes), ONLY-REF, ONLY-TREE
#   map sizes       every __<section>_size constant that changed, per map
#   object sections size + content hash of every non-empty section of every .o
#                   (relocation holes are zero in a .o, so layout shifts do not
#                   show here, only code/data changes)
#   modules         (module, section) pairs linked into each map, incl. library
#   relocations     every relocation (offset, target) of every .o
#   symbols         every symbol defined in every .o (section, offset, name)
# SDCC's line-number suffix on function-local statics (_10000_NNN) is
# normalized away.  RENAMES maps ref object paths to tree object paths for
# files renamed between the two (the list below is for main before epic #120);
# renamed symbols show up as </> pairs at the same offset.
H=$( cd "$( dirname "$0" )" && pwd ); R=$1; T=$2
RENAMES=( 'common/beeper\.=common/audio_zx_beeper.' '128/tracker\.=128/audio_zx_ay.'
          '128/tracker_arkos2\.=128/audio_zx_ay_arkos2.' '128/tracker_vortex2\.=128/audio_zx_ay_vortex2.' )
ren() { local a=(); for r in "${RENAMES[@]}"; do a+=( -e "s#${r%%=*}#${r#*=}#" ); done; sed "${a[@]}"; }
nrm() { ren | sed -E 's/_10000_[0-9]+/_10000_N/g' | sort; }
echo "######## $( basename "$R" )   (ref $( cat "$R/rc" ), tree $( cat "$T/rc" ))"
echo "== binaries (.bin/.tap/.dsk/.cpc/.cdt, GAME, MAIN, GAME.B<n>)"
bins() { ( cd "$1/tree" && find . -type f \( -iname '*.bin' -o -name '*.tap' -o -name '*.dsk' -o -name '*.cpc' -o -name '*.cdt' \
    -o -name GAME -o -name MAIN -o -name 'GAME.B[0-9]*' \) | sort ); }
bins "$R" | while read -r f; do
    g=$( echo "$f" | ren )
    [ -f "$T/tree/$g" ] || { echo "ONLY-REF $f"; continue; }
    a=$( stat -c %s "$R/tree/$f" ); b=$( stat -c %s "$T/tree/$g" )
    if cmp -s "$R/tree/$f" "$T/tree/$g"; then echo "SAME $f ($a)"; else echo "DIFF $f ($a -> $b, $(( b - a )))"; fi
done
comm -13 <( bins "$R" | ren | sort ) <( bins "$T" ) | sed 's/^/ONLY-TREE /'
echo "== map section sizes (changed only)"
maps() { ( cd "$1/tree" && find . -name '*.map' | sort ); }
sizes() { grep -E '^__[A-Za-z_0-9]+_size .*; const,' "$1" | awk '{print $1, $3}' | sort; }
maps "$R" | while read -r f; do
    [ -f "$T/tree/$f" ] || { echo "  map only in ref: $f"; continue; }
    join -a1 -a2 -e- -o 0,1.2,2.2 <( sizes "$R/tree/$f" ) <( sizes "$T/tree/$f" ) |
        awk -v f="$f" '$2 != $3 { a = ($2 == "-") ? 0 : strtonum("0x" substr($2, 2)); b = ($3 == "-") ? 0 : strtonum("0x" substr($3, 2)); printf "  %s %s %d -> %d (%+d)\n", f, $1, a, b, b - a }'
done
echo "== object sections (size, content hash) changed"
diff <( "$H/objsec.pl" "$R/tree" | ren | sort ) <( "$H/objsec.pl" "$T/tree" | sort ) | grep '^[<>]'
echo "== modules linked (module section) changed"
mods() { awk -F'[;,] *' '{print $4, $5}' "$1" | sort -u; }
maps "$R" | while read -r f; do
    [ -f "$T/tree/$f" ] && diff <( mods "$R/tree/$f" ) <( mods "$T/tree/$f" ) | grep '^[<>]' | sed "s#^#  $f #"
done
echo "== relocations changed (obj section offset type target)"
diff <( "$H/objexpr.pl" "$R/tree" | nrm ) <( "$H/objexpr.pl" "$T/tree" | nrm ) | grep '^[<>]'
echo "== symbols changed (obj section offset scope name)"
diff <( "$H/objsym.pl" "$R/tree" | nrm ) <( "$H/objsym.pl" "$T/tree" | nrm ) | grep '^[<>]'
exit 0
