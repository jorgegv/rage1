# BTile Cell Data Deduplication

RAGE1 packs the cells of the BTILEs with three algorithms, and the build uses the
one that takes the least: **Jigsaw**, the **Greedy** and the **Chain**. They are
explained here in the order that they came. If you only want to know which one your
game uses, and why, go to [What the build uses](#what-the-build-uses).

## Problem Description

In order to use bigger tiles for creating screens in RAGE1 without making
each screen use potentialy up to 768 bytes (or 1536) for specifying the 8x8
tiles on each screen position, a mechanism called BTILEs (for "Big Tiles")
was designed.

Each BTILE is defined as a set of MxN regular 8x8 tiles.  Screens are then
defined by specifying these BTILEs and their positions, with the net result
that a given screen may be defined by using (for example) just a dozen of
these BTILEs, while defining them with each 8x8 cell would ocupy quite more
bytes.

Of course there is a general table of BTILEs that must be defined somewhere,
and this also occupies memory, but the savings from positioning a single
element which then ocuppies severall cells quickly add up and compensate the
extra memory used.

Additionally, RAGE1 games are intended to use the 128K memory available in
higher Spectrum models, so there can be a high number of BTILEs and/or those
BTILEs can be big ("big" meaning much more than the regular 2x2-cell sprites
that we are all used to in Spectrum games).

The individual BTILE cells may also be useful by themselves alone, or in
groupings that are contained in the original bigger BTILE: lets say a BTILE
is composed of the 8x8 tiles ABCDEFGH, in a 4x2 layout (each double letter
represents a single 8x8 tile):

```
  AABBCCDD
  EEFFGGHH
```

The main (outer) BTILE may be defined as a 4x2 cell one, but perhaps some other
layouts are also useful for our game screens:

```
  AABB        <-- Left half of the big tile
  EEFF

  CCDD        <-- Right half of the big tile
  GGHH

  EEFFGGHH    <-- Top row of the big tile

  AA          <-- Top left cell of the big tile
```

When we are defining these BTILEs in RAGE1 GDATA files, most of the time we
will draw the big BTILE in a PNG file and then tell RAGE1 to get the graphic
data from there, giving source coordinates and dimensions.

It is very easy then to reuse the same graphic PNG data to define the big
BTILE, and then several others which are subsets of the big one and that may
also be used in the screens.

This has one problem: the RAGE1 data compiler assumes that each BTILE is
completely independent of all other BTILEs, and just gets whatever data it
needs from the PNG, then spits out the Spectrum data.  If you tell it to get
the same data several times but in different configurations (BTILEs), then
this data will be duplicated for some of the cells, since they are different
BTILEs.

This is very convenient for the programmer (draw your graphics once, define
several BTILEs), but it is not convenient for the program: memory is a
scarce resource and we are generating duplicate data.

If you add to the mix the Animated BTILE functionality (BTILEs that have
frames, that is, they are defined multiple times), the situation only
worsens.

So we want to have a system that makes it easy for game developers to define
their graphics quickly, and store the data efficiently, but we should also
try to leave the optimization part to the computer instead of having to
optimize manually.

We need to deduplicate the BTILE graphic data: allow us to use data multiple
times for our definitions, and let the compiler ensure that duplicate data
is kept to a minimum.

The generic problem that we want to solve is:

"Given a set of sequences of numbers, find the smalles new sequence that
contains all the original ones as sub-sequences, regardless of their initial
order or final position"

## Possible Solutions

The first problem to solve is to have all BTILE cell data together, so that
it can be properly analyzed and processed.

So far, data for each BTILE (cell-data and pointers that point to that
cell-data) is generated together, and then each BTILE separate from each
other.  This layout is convenient from a developer point of view (all data
related to a given BTILE is together), since it allows you to easily inspect
the generated source code.

But now that the BTILE generation code in RAGE1 is very mature, it makes
sense to rearrange the data generation so that cell-data for all BTILEs is
separated from the pointers and output all together in a single byte-arena. 
The pointers would also be rearranged also to point into zones of this
arena.

This arena can then be analyzed for duplicate sequences that may be
removed/compressed/deduplicated.

Since this rearrangement is trivial, we will assume our cell-data is already
arranged in that way.

Some solutions to the deduplication issue have then been explored and are
descrobed below (there are test programs and data in directory
`misc/experiments/cbd_compress`):

- Iteration 1 (`test1.pl`): keeps track of all 8-byte sequences in the
  arena, and just reuses whole tiles if duplicated at the 8-byte boundary
  (pretty trivial)

- Iteration 2 (`test2.pl`): does the same as Iteration 1 and then tries
  to overlap each new 8-byte sequence with the last 8 bytes of the pool, so
  that less than 8 bytes are emitted to the pool it they overlap.

- Iteration 3 (`test3.pl`): for each new tile we want to emit to the
  pool, try to find (between the remaining tiles) the one that has the most
  overlapping bytes with the last 8 bytes of the pool, and use that as the
  next tile to emit.  This makes sure that at each iteration a locally
  minimal number of bytes are emitted.

  This reorders the original tiles (which the first 2 iterations did not),
  but the new order can be noted and the code generated taking it into
  account.

  The 3rd iteration focuses on local minima for the number of bytes emitted,
  but this does not guarantee that a global minimum is reached (which is
  what we are searching for)

- Iteration 4 (`test4.pl`): do the third oteration using each of the
  original tiles as the first one, compare compression results for all and
  pick the one with best results.

## Results

- Results from Iteration 1 and Iteration 2 for some demo data sets were
  encouraging, reaching some 20% savings

- These results were not very representative, since by its very nature this
  algorithm is _very_ dependent on the BTILEs defined

- Results from Iteration 3 were worse than Iterations 1 and 2 by a long shot
  (savings now were on the 10% for the same demo data)

- Results from Iteration 4 showed similar results as Iteration 3 for all
  different starting cells

## Conclusions and Way Forward

- For a given data set, savings have been demonstrated to have great
  variation depending on the Iteration; this shows that indeed the order in
  which the original cells are deduplicated and emitted to the arena is very
  important and that some orders are much better than others to get good
  deduplication ratios.  Iteration 1 and Iteration 2 are special cases of
  Iteration 3.

- This points to doing an exhaustive analysis of all the orders in which the
  cells should be analyzed and emitted, and get the one with the best
  results.  But this is indeed a problem of checking all permutations of N
  original cells, and this problem very quickly gets intractable ( O(N!) )

- In the future, some additional research may be done in order to accelerate
  the exploration of possible better solutions to this problem so that we
  can get better deduplication ratios

So for now, the following actions will be done in RAGE1 for allowing the
developer-friendly BTILE definitions indicated above, and still get good
storage efficiency:

- Change cell-data layout to use a single byte-arena per DATASET and make
  the BTILE data pointers point inside the arena

- Deduplicate cell-data using algorithm from Iteration 2: we first make sure
  that repeated 8-byte sequences (i.e.  repeated cells) are only emitted
  once, and then any adjacent cells that may have common suffix/prefix
  (admittedly a small number) are coalesced for some more byte savings

The memory layout is completely equivalent to the original one regarding
cell storage and pointers, and has no performance impact, it only increases
storage efficiency.

## Update and new algorithm: Jigsaw

The actions mentioned in the previous sections have already been integrated
into RAGE1.  But now, a new algorithm called JIGSAW has been designed, which
is described below.

The algorithm is called JIGSAW because it follows a strategy similar to the
one I use for solving jigsaw puzzles:

- I start to try matching a couple of pieces, then try to connect one more,
  and one more...

- When I cannot find new ones to connect, I start over with a new couple of
  pieces, connect some more one by one...

- At a point I have several "big" pieces which can be connected between
  them, until after a few iterations (or hundreds of iterations :-) I have
  my puzzle finished and all pieces are connected

- As you can see the previous method is recursively described, since the big
  pieces (formed by individual pieces) can be treated again as pieces for
  matching, and so on until the whole puzzle is connected

A similar algorithm can be followed for our problem:

- The starting pieces are the 8-byte sequences that compose our cell tiles

- The "matching" rules for them are overlapping byte sequences to the left
  or to the right of the sequence, with other sequences.

- The matching has a twist, since there may be overlaps of distinct length
  for a given sequence, so the "best" match is defined to be the longest
  match

- The "big pieces" of our "puzzle" are the overlapping 8-byte sequences,
  which are then compressed (when "matched") to the minimum possible length
  (as it is already done in the previous algorithms).

- And so for the next iteration, our pieces are the matched pieces of the
  previous iterations.

- Also anoher difference with the real jigsaw puzzle algorithm is that we
  can have pieces with no matching ones ("leftovers").  It does not affect
  the algorithm and they will be carried over until the final result is
  obtained.

So on a practical side, the algorithm described before can be implemented as
follows:

Inputs:

- A raw byte-arena, which contains the original 8-byte sequences, one
  after another (the raw tile data)

- A list of offsets into that arena (which represent pointers to each
  tile's data)

Outputs:

- A deduplicated byte-arena, which contains bytes rearranged in such a
  ways that all the original byte sequences pointed to by the original
  pointers are maintained.  This deduplicated arena _always_ has less
  bytes than the original arena, by design

- A list of offsets into the deduplicated arena, such that the Nth pointer
  in the input and the output point to a place in their respective arenas
  that contain the same 8 consecutive bytes

Steps:

- Stage 1:

  - For the first iteration, N=8 and all the sequences are 8-byte long. 
    This changes for subsequent iterations.

  - Create indexes for all prefixes that exist in the N-byte sequences, of
    length N, N-1, N-2, ...  3, 2, 1 bytes.  Add each cell to a list
    associated to the prefix in each of the different length indexes. 
    (PREFINDEX)

  - Create indexes for all suffixes that exist in the N-byte sequences, of
    length N, N-1, N-2, ...  4, 3, 2, 1 bytes.  Add each cell to a list
    associated to the suffix in each of the different length indexes. 
    (SUFINDEX)

  - Start comparing prefixes and suffixes of the same length in the longest
    sequence indexes (N) until the same sequence is found in both (if any).

  - If it is found, get the first cells associated to the found sequence in
    PREFINDEX and SUFINDEX and create a new cell composed by both, but
    overlapping the common bytes.  Save the cell in a new MATCHED cells
    list.

  - Mark both cells as "matched" and continue matching pairs until no more
    can be matched for the same prefix/suffix length.

  - Repeat with the lower sequence length indexes (N-1, N-2, ...  to 1),
    until no more matches can be found and all indexes for all sequence
    lengths have been examined.

  - Scan the original list for the cells that have not been matched and copy
    them as-is to the new MATCHED cells list.

  - Up to this point, the result is a new list of byte sequences which are
    at most 2N-1 bytes in length each (and hopefully less).

- Stage 2:

  - Repeat Stage 1 using the output list from one iteration as the input
    list for the next one

  - Continue repeating until no matches are done in a single algorithm run,
    i.e.  where the number of elements of the input list and of the output
    list are the same.  This means that no sequences have been coalesced in
    that run, so it makes no sense to try further.

  - The output from this stage is a list of variable length sequences

- Stage 3:

  - Using the output from the previous stage as the input, emit all the
    sequences in the list, one after another, to the new deduplicated byte
    arena.

  - When that is done, start walking the byte arena from the first byte, 1
    byte at a time with a 8-byte sliding window, and register all possible
    8-byte sequences that can be found in the arena, associating each of
    them with its offset inside the arena.  E.g.  if the deduplicated arena
    is M bytes long, the number of possible sequences should be at most
    (M-7), which is the total number of possible 8-byte windows into the
    arena.

  - Start walking the original pointer list and getting the original 8-byte
    sequence, then get the translated value of the pointer into the newly
    generated arena.  Since all original sequences are also present in the
    dedupe arena, all sequences should be found in the sequence registry
    created in the previous step.

The new pointer list and the deduplicated byte arena created in the previous
steps are the final result from the algorithm.

## Update: the Greedy

Jigsaw leaves some bytes on the table. In each round it joins every piece at
most once, and it goes all the way down to overlaps of one byte. A piece whose
best partner is already taken in that round is joined to another one by a short
overlap, and the long one that it could have had in the next round is lost.

The problem has a name, the shortest common superstring: given some strings,
find the shortest one that contains them all. Nobody knows a fast way to get
the best answer always, but there is a classic greedy that comes very close:

- Take the two pieces with the longest overlap of all, and join them. The
  result is a piece like the others.

- Repeat until no two pieces overlap. A piece cannot be joined to itself.

- Put the pieces that are left one after another.

It is `btile_deduplicate_arena_greedy()` in `lib/RAGE/BTileUtils.pm`. Our cells
all have the same length, and that makes it short and fast:

- Once the repeated cells are removed, no cell is inside another. So the
  overlap of two pieces is the one of the last cell of the first piece and the
  first cell of the second, and each cell can be joined once on each side.

- It is enough to go once down the lengths, from the cell size minus 1 to 1.
  For each one, make an index of the cells that are the start of a piece, by
  their first bytes, and look there for the last bytes of each cell that is the
  end of a piece. There is no need to compare every pair.

- If several cells have the same overlap, the first of the list wins. Hashes are
  only used to look up, and never walked, so the same data always gives the
  same arena.

For example, with cells of 4 bytes:

```
  abcd  cdef  dxxa  defg

  3 bytes: cdef + defg = cdefg
  2 bytes: abcd + cdefg = abcdefg
  1 byte:  dxxa + abcdefg = dxxabcdefg
```

10 bytes instead of 16. `dxxa` could also follow `abcd`, by the `d`, but that
place was already taken by a longer overlap.

### How close it is to the best

The limit can be calculated without solving the problem. In any arena each cell
has at most one next cell and at most one previous cell. So choose for each cell
a next one, all of them different, so that the sum of the overlaps is the
largest possible: this is the assignment problem, and it does have a fast exact
solution. The bytes of all the cells minus that sum is the limit. No arena can be
shorter. It may not be possible to reach it, because the assignment may close
cycles (A before B and B before A), which an arena cannot have.

On the cells of the nine datasets of Cesare for the CPC (a game of 56 screens),
without those of the shared block ([SHARED-BTILE-CELLS.md](SHARED-BTILE-CELLS.md)),
in bytes:

| Before (Jigsaw, or Iteration 2 in the datasets where it is better) | Greedy | Limit |
|---|---|---|
| 11,423 | 10,400 | 10,387 |

Before, the arenas were 10 % over the limit, and with the greedy they are 0.1 %
over it. There is nothing left to win by looking for a better order.

## Update: the Chain

The Greedy is so close to its limit that overlapping cells has nothing more to
give. The Chain (it was thought of by the author of RAGE1) looks for another kind
of repetition. In the scenery of a game many cells are nearly the same as another
one: the next brick, with a crack; the same edge, one pixel lower. The Chain puts
the cells in a row, each one next to the one that it is most like, and stores of
each cell only the bytes that are not the same as in the cell before.

These are four cells of `games/default`, and their bytes, line by line:

```
  .#######   .#######   .#######   .#######        7f   7f   7f   7f
  #.......   #.......   #.......   #.......        80   80   80   80
  #.#.###.   #.###.#.   #.#.##.#   #...#..#        ae   ba   ad   89
  #....#..   #.#...#.   #....#.#   #..#.#.#        84   a2   85   95
  #.#..#..   #.##..#.   #.#..#.#   #..###.#        a4   b2   a5   9d
  #.#..#..   #.#...##   #.#..#.#   #..#.#.#        a4   a3   a5   95
  #.#..#..   #.###.#.   #.#..#.#   #..#.#.#        a4   ba   a5   95
  #.......   #.......   #.......   #.......        80   80   80   80
```

The first one is stored whole. Of each one of the others, first a byte that says
which lines change, with a bit for each line, the first one on the left; and then
the lines that change:

```
  7f 80 ae 84 a4 a4 a4 80
  3e ba a2 b2 a3 ba          3e = 00111110: lines 3 to 7 change
  3e ad 85 a5 a5 a5
  3e 89 95 9d 95 95
```

26 bytes instead of 32. The Greedy cannot save any with these cells as they are, as
none ends as another one starts; if it can turn them, as in the cell maps, it takes
29. A cell with one line that changes takes 2 bytes. In four colours a cell has 16
bytes, 8 for its left half and 8 for the right one, and each half has its byte of
bits; in mode 0 it has 32, and four of them.

**The order** is what makes it good. Datagen measures how many bytes change between every
two cells, starts at one, goes always to the nearest one that is left, and then moves
cells to other places, and turns pieces of the row round, while something is won. Trying
200 times more only wins 1 % in Cesare, so it is not done.

**A cell upside down or mirrored is the same cell** for the Chain and for the Greedy,
when whoever reads the cells can turn them, as the cell maps can. So each one goes in the row
in the form that is most like the cell before.

**The price** is that a cell cannot be read alone: it has to be made from the ones before.
To have it, copy the first cell and change it, cell by cell:

```
  copy the first cell to the buffer
  for each cell, up to the one that is wanted:
      take the byte of bits
      for each one of the 8 lines:
          if its bit is 1, take a byte and put it in that line of the buffer
          if not, leave the line as it is
```

So as not to start always at the first cell of the game, the row is cut in segments, each
one with its first cell whole and its length, to jump over it. Where to cut is explained in
[CELL-MAPS.md](CELL-MAPS.md#how-the-cells-are-packed), with the Z80 side.

This is also **where it cannot be used**. The sprite library draws a cell from its
address, at any moment, with all its bytes there. A cell of a BTILE is in its dataset, and
that is where it is read: Jigsaw and the Greedy give it whole, and the Chain would not. In
the cell maps ([SCREEN-STORE.md](SCREEN-STORE.md)) the cells of a screen are copied to low
memory when it is entered, and there is a moment to make them.

## Update: the pointers

A BTILE has, for each one of its cells, a pointer to the place of that cell in the arena, 2
bytes, a row at a time. The cells are stored once, but the pointers were not: each BTILE
had its own array, and in a big game they take more than the cells. In Cesare for the ZX
128 they were 24,468 bytes, and the cells 19,850.

Two BTILEs cut from the same drawing have the same pointers in the same order, or a part of
them. It is the problem of the cells again, some strings that have to be somewhere, whole,
in the shortest one, and so the Greedy solves it too. This house has 8 cells, and these are
other three BTILEs, of its lower half, of the ground next to it, and of the house again,
with another name:

```
  House       Door        Ground     Home

  A B C D     E F G H     G H I      A B C D
  E F G H                            E F G H
```

```
  one by one:  A B C D E F G H   E F G H   G H I   A B C D E F G H     23 pointers

  shared:      A B C D E F G H I                                        9 pointers
        House  A B C D E F G H
        Home   A B C D E F G H
        Door           E F G H
        Ground             G H I
```

There is one difference with the cells: the arrays have different lengths, so one can be inside
another. Those are left out first, as they need nothing more, and the Greedy joins the
rest. The frames of an animated BTILE are arrays like the others.

It is not the same as a BTILE that is a part of another one, as only what is followed in the
array counts. The left half of the house is `A B E F`, and that is not in it.

All the BTILEs of a dataset, and all those of the program, share one array, `btile_tiles`.
In `build/generated/datasets/dataset_<n>.src/main.c`, or in `game_data.c`:

```
// Pointers to the cells of the BTILEs.  Each BTILE says below where its own are
uint8_t *btile_tiles[ 9 ] = {
	&all_dataset_btile_data[ 0 ],	// 0
	&all_dataset_btile_data[ 8 ],	// 1
	...
};

// Start of Big tile 'Door'

// Frame 0: pointers 4 to 7 of btile_tiles
```

and the table of BTILEs points inside it:

```
struct btile_s all_btiles[ 4 ] = {
	{ 2, 4, &btile_tiles[ 0 ] },	// House
	{ 1, 4, &btile_tiles[ 4 ] },	// Door
	{ 1, 3, &btile_tiles[ 6 ] },	// Ground
	{ 2, 4, &btile_tiles[ 0 ] },	// Home
};
```

The engine did not change, as it always read the pointers from the address in that table.
Drawing takes the same time. The array can never be longer than the arrays one by one, so
it is done in all the games and there is no option. A program that changed the pointers of
a BTILE while the game runs would change them in the other BTILEs that share them; the engine
never does.

In Cesare, with `SCREEN_STORE BTILE`, in bytes. The CPC 6128 is in two colours, with the
block of shared cells:

| | ZX 128, one by one | ZX 128, shared | CPC 6128, one by one | CPC 6128, shared |
|---|---|---|---|---|
| Pointers of the datasets | 24,468 | 21,892 | 24,022 | 21,314 |
| The largest dataset, unpacked, that is what the buffer has to hold | 10,086 | 9,844 | 9,750 | 9,462 |
| The datasets, packed with ZX0, in the banks | 52,166 | 51,496 | 42,067 | 41,396 |

ZX0 already stored a part of what is repeated, so the banks win less than the buffer. On the
ZX 48 and the CPC 464 nothing is packed, and the whole saving counts. The small games of
RAGE1 have few BTILEs, and win between nothing and 10 bytes of pointers. With
`SCREEN_STORE CELLMAP` most of the BTILEs are not stored, and there is little to share.

It is `overlap_lists()` in `lib/RAGE/BTileUtils.pm`. The pointers of the block of shared cells
([SHARED-BTILE-CELLS.md](SHARED-BTILE-CELLS.md)) are addresses and not places in the arena, and are
shared in the same way.

## What the build uses

Nothing has to be chosen, and there is no option. The build packs with all the
algorithms that can be used in each place, keeps the smallest one, and says it:

| Cells | Algorithms |
|---|---|
| of the BTILEs of each dataset, and of the ones in the program | Jigsaw, Greedy |
| shared by the datasets ([SHARED-BTILE-CELLS.md](SHARED-BTILE-CELLS.md)) | Jigsaw, Greedy |
| of the cell maps, on the ZX 128 and the CPC 6128 | Jigsaw, Greedy, Chain |
| of the cell maps, on the ZX 48 and the CPC 464 | none: the cells are in the program and are drawn from there |

These are the lines of Cesare for the CPC 6128, in 4 colours:

```
  packing of the BTILEs in the program: Jigsaw 799, Greedy 791 bytes: Greedy selected
  packing of the cell maps: Jigsaw 15,732, Greedy 14,191, Chain 11,809 bytes: Chain selected
  packing of dataset_0: Jigsaw 121, Greedy 121 bytes: Jigsaw selected
  packing of dataset_2: Jigsaw 179, Greedy 177 bytes: Greedy selected
  packing of dataset_3: Jigsaw 250, Greedy 250 bytes: Jigsaw selected
  packing of dataset_4: Jigsaw 94, Greedy 94 bytes: Jigsaw selected
  packing of dataset_5: Jigsaw 650, Greedy 650 bytes: Jigsaw selected
  packing of dataset_6: Jigsaw 121, Greedy 121 bytes: Jigsaw selected
  packing of dataset_7: Jigsaw 1,474, Greedy 1,459 bytes: Greedy selected
  packing of dataset_8: Jigsaw 348, Greedy 348 bytes: Jigsaw selected
  packing of the game: Chain for the cell maps; Greedy for the BTILEs in the program, 2 datasets; Jigsaw for 6 datasets: 15,820 bytes
  pointers of the BTILEs: 600 bytes without sharing them, 600 shared
```

A line for each place, and then two for all the game, that `make mem` repeats: the cells,
and the [pointers](#update-the-pointers) of the BTILEs.

The Chain needs some more code (64 bytes on the ZX, up to 88 in mode 0), that is in the
program only if it is used, so it has to win by more than that; if it wins by less, the
line says so.

If two of them take the same, the build keeps the one that it always kept there, so the
bytes of the games do not change. For the same reason Iteration 2 is still tried in the
datasets, though it wins nothing: in 144 arenas, those of all the games of RAGE1 on all
the platforms and those of Cesare, it never was smaller than the Greedy. When it is as small,
its bytes are those of Jigsaw or of the Greedy, and the line names that one.

The algorithms are in `lib/RAGE/BTileUtils.pm` (`btile_deduplicate_arena_jigsaw()`,
`greedy_superstring()` and `btile_deduplicate_arena_best()`, that chooses) and, with the
Chain, in `lib/RAGE/Datagen/CellMaps.pm`.
