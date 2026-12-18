#!/usr/bin/perl
# objexpr.pl <tree> (#334, used by compare.sh): for every .o under <tree>, print "<obj> <section> <offset> <type> <expr>" for every relocation expression
use strict;
my $t = shift;
for my $o (sort split /\n/, `cd $t && find . -name '*.o'`) {
  my $in = 0;
  for (`z88dk-z80nm -a $t/$o`) {
    if (/^\s+Expressions:/) { $in = 1; next }
    if (/^\s+\S+:\s*$/ && !/^\s+E /) { $in = 0 }
    next unless $in;
    # E W $0000 $0001 3: _init_memory (section code_compiler) (file ...)
    if (/^\s+E (\S+) \$([0-9A-F]+) \$([0-9A-F]+) \d+: (.*?) \(section (\S*)\)/) { print "$o $5 $3 $1 $4\n" }
  }
}
