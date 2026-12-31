# How to store the screens: BTILE or CELLMAP

RAGE1 can store the scenery of the screens of a game in two ways. The game looks and
plays the same with both; what changes is how much memory it takes, and on some machines a
little the time to enter a screen. This guide explains the two, how to choose, how to
measure them with your own game, what to do when a build does not fit, and how to draw the
screens so that they pack better.

- [In short](#in-short)
- [The two ways](#the-two-ways), and [in pictures](#in-pictures)
- [Changing from one to the other](#changing-from-one-to-the-other)
- [Which one for my game](#which-one-for-my-game)
- [All the combinations](#all-the-combinations), and [how to select each thing](#how-to-select-each-thing)
- [What is different in each machine](#what-is-different-in-each-machine)
- [Measuring both with your game](#measuring-both-with-your-game)
- [How the cells are packed](#how-the-cells-are-packed): [Jigsaw and the
  Greedy](#jigsaw-and-the-greedy-overlapped-cells), [mirrored cells](#mirrored-and-upside-down-cells),
  [the Chain](#the-chain-only-what-changes), and [why not ZX0](#why-the-chain-and-not-zx0)
- [When it does not fit](#when-it-does-not-fit)
- [Drawing screens that pack well](#drawing-screens-that-pack-well)
- [What else changes](#what-else-changes)
- [Limits](#limits)
- [With the shared cells](#with-the-shared-cells)
- [All the figures](#all-the-figures)

## In short

- It is one line of the `GAME_CONFIG`: `SCREEN_STORE BTILE` or `SCREEN_STORE CELLMAP`.
  Without the line it is `BTILE`. Nothing else changes in the game's data.
- **`BTILE` is good for screens made of a few pieces that repeat**: walls, trees,
  platforms. Most small games are like that. Leave it, unless something does not fit.
- **`CELLMAP` is good for many full screens, drawn with many different pieces**, or cut
  from a big drawing.
- **On the ZX 48 and the CPC 464 `CELLMAP` can come out worse**, and with a few screens it
  usually does: it starts with a cost of about 1,700 bytes on the ZX 48. Measure it before
  you keep it.
- If the screens do not fit in one way, try the other: it takes two builds and a look at
  `make mem`.

## The two ways

A screen is a grid of cells of 8x8 pixels. You draw it by placing BTILEs, which are
rectangles of cells, with `OBSTACLE`, `DECORATION` and the like.

**`BTILE`** stores what you wrote: each BTILE once, with its cells, and for each screen the
list of what is placed and where. A BTILE takes 8 bytes for each different cell (16 or 32
in some modes of the CPC), and 2 or 3 more for each of its cells, different or not (2 of
them, the pointer, are not stored again if another BTILE has the same cells in a row). Each
placement takes 6 bytes.

**`CELLMAP`** stores the result: each different cell of the game once, with a number, and
for each screen a grid with the number of the cell that is in each place. The grids are
packed. The BTILEs that are only used for that scenery are not stored at all.

A small example. This wall is a BTILE of 2x2 cells, `BRICK`, placed 5 times:

```
as BTILE                                  as CELLMAP

BRICK: 4 cells, 4 pointers                cells: 1 2 3 4
row 10, col 0:  BRICK                     grid:  1 2 1 2 1 2 1 2 1 2
row 10, col 2:  BRICK                            3 4 3 4 3 4 3 4 3 4
row 10, col 4:  BRICK                            and the rest of the screen, 0
row 10, col 6:  BRICK
row 10, col 8:  BRICK
```

The first way takes 5 placements of 6 bytes, and the piece. The second one takes the 4 cells
and a grid as big as the game area, some 600 numbers, that packs very well because it is
nearly all the same. For this wall `BTILE` wins, and it wins more with each screen that
uses the same brick. Now think of a screen that is one drawing, with 300 different cells and
nothing repeated: `BTILE` needs a big BTILE, with a pointer for each of its cells, and the
grid is much smaller than that. And if several screens share parts of that drawing without
being the same pieces, `CELLMAP` finds the cells that are equal and stores them once.

What goes in the grid is the plain scenery: the `OBSTACLE`s that are always there and do
not move. All the rest is stored as BTILEs in both ways: `DECORATION`, `HARMFUL`, items,
crumbs, the animated ones, and an `OBSTACLE` with `CAN_CHANGE_STATE=1`, or
that a rule enables or disables. An `OBSTACLE` placed over one of these stays as a
BTILE too, so that the picture is the same.

**The map is drawn the same for both.** The BTILEs, the PNG files, MAPGEN, the screens and
the rules do not change, so you can go from one to the other at any time.

### In pictures

The colours are the same in all the diagrams:

```mermaid
%%{init: {'flowchart': {'wrappingWidth': 340}}}%%
flowchart LR
    a["What you write"]:::src
    b["Stored in the banks<br/>or in the program"]:::store
    c["In low memory,<br/>while the screen is shown"]:::ram
    d["Work: only when<br/>the screen is entered"]:::work
    e["The sprite library<br/>and the picture"]:::out
    a ~~~ b ~~~ c ~~~ d ~~~ e
    classDef src fill:#fff3bf,stroke:#b08900,color:#000
    classDef store fill:#d0ebff,stroke:#1971c2,color:#000
    classDef ram fill:#d3f9d8,stroke:#2b8a3e,color:#000
    classDef work fill:#ffffff,stroke:#868e96,color:#000,stroke-dasharray:4 3
    classDef out fill:#ffd8a8,stroke:#d9480f,color:#000
```

**What the build does with what you write.** Both ways start from the same files:

```mermaid
%%{init: {'flowchart': {'wrappingWidth': 340}}}%%
flowchart LR
    png["PNG files"]:::src
    bt["BTILEs<br/>(BEGIN_BTILE, tiledefs)"]:::src
    scr["Screens<br/>(OBSTACLE, DECORATION...)"]:::src
    dg{{"datagen"}}:::work
    png --> bt --> dg
    scr --> dg

    subgraph B["SCREEN_STORE BTILE"]
        b1["Placements<br/>type, row, column, BTILE"]:::store
        b2["Table of BTILEs<br/>rows, columns"]:::store
        b3["Arrays of pointers<br/>one for each BTILE,<br/>that share what is repeated"]:::store
        b4["Cells<br/>once in each dataset"]:::store
        b1 -.-> b2 -.-> b3 -.-> b4
    end
    subgraph C["SCREEN_STORE CELLMAP"]
        c1["Grids<br/>one for each screen:<br/>a cell number for each position"]:::store
        c2["Cells<br/>once in the whole game"]:::store
        c3["What is not plain scenery,<br/>stored as in BTILE"]:::store
        c1 -.-> c2
    end
    dg --> B
    dg --> C
    classDef src fill:#fff3bf,stroke:#b08900,color:#000
    classDef store fill:#d0ebff,stroke:#1971c2,color:#000
    classDef work fill:#ffffff,stroke:#868e96,color:#000,stroke-dasharray:4 3
```

The dotted arrows mean "leads to". With `BTILE`, a placement leads to its cells in three
jumps. With `CELLMAP` each position of the screen has directly the number of its cell.

#### BTILE, on the ZX 128 and the CPC 6128

```mermaid
%%{init: {'flowchart': {'wrappingWidth': 340}}}%%
flowchart TB
    subgraph BANK["Memory banks"]
        ds["Dataset, packed with ZX0<br/>placements, table of BTILEs,<br/>arrays of pointers, cells"]:::store
    end
    un["Unpack the dataset<br/>(only if it is not the one that is there)"]:::work
    subgraph BUF["Dataset buffer, in low memory"]
        pl["Placements of the screen"]:::ram
        tb["Table of BTILEs"]:::ram
        ar["Arrays of pointers"]:::ram
        ce["Cells"]:::ram
        pl -. "BTILE number" .-> tb
        tb -. "address of its array" .-> ar
        ar -. "address of each cell" .-> ce
    end
    dr["For each placement, for each of its cells:<br/>give the pointer to the sprite library"]:::work
    lib["Sprite library (SP1 or JSP)<br/>for each position of the screen,<br/>the address of its cell"]:::out
    pic["The picture"]:::out

    ds --> un --> BUF
    pl --> dr
    ar --> dr
    dr --> lib
    ce == "the bytes, each time that<br/>the position is drawn" ==> pic
    lib --> pic
    classDef store fill:#d0ebff,stroke:#1971c2,color:#000
    classDef ram fill:#d3f9d8,stroke:#2b8a3e,color:#000
    classDef work fill:#ffffff,stroke:#868e96,color:#000,stroke-dasharray:4 3
    classDef out fill:#ffd8a8,stroke:#d9480f,color:#000
```

The sprite library does not copy the cells: it keeps their addresses, and reads the bytes
again each time that a sprite passes over them. So the cells of the screen must be in memory
that is always there, and each one whole, with its bytes in a row. That is why the whole
dataset is unpacked in low memory.

#### CELLMAP, on the ZX 128 and the CPC 6128

```mermaid
%%{init: {'flowchart': {'wrappingWidth': 340}}}%%
flowchart TB
    subgraph BANK["Memory banks"]
        ds["Dataset, packed:<br/>only what is not plain scenery"]:::store
        gr["Grid of each screen,<br/>packed"]:::store
        ta["Table of cells, packed:<br/>which stored cell each one is, and if it<br/>is mirrored or upside down"]:::store
        ce["Cells of the whole game, packed with<br/>Jigsaw, the Greedy or the Chain"]:::store
    end

    subgraph LOW["Low memory"]
        buf["Dataset buffer, smaller:<br/>placements, BTILEs, their cells"]:::ram
        gl["Grid of this screen:<br/>a cell number for each position"]:::ram
        tl["Table: for each cell number,<br/>its place among those of the screen"]:::ram
        cl["Cells of this screen,<br/>256 at most"]:::ram
        gl -. "cell number" .-> tl
        tl -. "place" .-> cl
    end

    c1["(1) Unpack the dataset<br/>(if it is another one)"]:::work
    c2["(2) Unpack the grid<br/>and the table"]:::work
    c3["(3) Copy the cells that are in the grid<br/>(with the Chain, made whole again),<br/>and turn the mirrored ones"]:::work
    c4["(4) For each position with a cell,<br/>give its address to the sprite library"]:::work
    c5["(5) Draw the BTILEs that are left<br/>on top, as in BTILE"]:::work
    lib["Sprite library (SP1 or JSP)<br/>for each position of the screen,<br/>the address of its cell"]:::out
    pic["The picture"]:::out

    ds --> c1 --> buf
    gr --> c2
    ta --> c2
    c2 --> gl
    c2 --> tl
    ce --> c3 --> cl
    gl --> c4
    buf --> c5
    c4 --> c5 --> lib --> pic
    cl == "the bytes, each time that<br/>the position is drawn" ==> pic
    classDef store fill:#d0ebff,stroke:#1971c2,color:#000
    classDef ram fill:#d3f9d8,stroke:#2b8a3e,color:#000
    classDef work fill:#ffffff,stroke:#868e96,color:#000,stroke-dasharray:4 3
    classDef out fill:#ffd8a8,stroke:#d9480f,color:#000
```

Only the cells of the screen shown are in low memory, and not those of the whole dataset.
The grid and the table are not needed once the screen is drawn.

#### On the ZX 48 and the CPC 464

There are no banks, and all is in the program all the time:

```mermaid
%%{init: {'flowchart': {'wrappingWidth': 340}}}%%
flowchart TB
    subgraph C["SCREEN_STORE CELLMAP"]
        direction TB
        cg["Grid of each screen,<br/>packed"]:::store
        cc["Cells, one after another"]:::store
        cu["(1) Unpack the grid"]:::work
        cb["Grid of this screen"]:::ram
        cw["(2) For each position with a cell:<br/>first cell + (number - 1) x size<br/>is the address for the sprite library"]:::work
        c3["(3) Draw the BTILEs that are left<br/>on top, as in BTILE"]:::work
        cl["Sprite library"]:::out
        ci["The picture"]:::out
        cg --> cu --> cb --> cw --> c3 --> cl --> ci
        cb -. "cell number" .-> cc
        cc == "the bytes" ==> ci
    end
    subgraph B["SCREEN_STORE BTILE"]
        direction TB
        bp["Placements, table of BTILEs,<br/>arrays of pointers"]:::store
        bc["Cells"]:::store
        bw["For each placement, for each of its cells:<br/>give the pointer to the sprite library"]:::work
        bl["Sprite library"]:::out
        bi["The picture"]:::out
        bp -. "address of each cell" .-> bc
        bp --> bw --> bl --> bi
        bc == "the bytes" ==> bi
    end
    classDef store fill:#d0ebff,stroke:#1971c2,color:#000
    classDef ram fill:#d3f9d8,stroke:#2b8a3e,color:#000
    classDef work fill:#ffffff,stroke:#868e96,color:#000,stroke-dasharray:4 3
    classDef out fill:#ffd8a8,stroke:#d9480f,color:#000
```

#### Following one cell

The same position of the wall of the example, the top left corner of the second brick (row
10, column 2), on a machine with banks. The addresses are made up:

```mermaid
%%{init: {'flowchart': {'wrappingWidth': 340}}}%%
flowchart LR
    subgraph C["SCREEN_STORE CELLMAP"]
        direction LR
        g["Grid, row 10, column 2<br/>cell number 1"]:::ram
        n["Table, number 1<br/>place 0 of this screen"]:::ram
        d["First cell of the screen<br/>+ 0 x 8 = 0x7600<br/>FF 80 80 80<br/>FF 08 08 08"]:::ram
        g --> n --> d
    end
    subgraph B["SCREEN_STORE BTILE"]
        direction LR
        p["Placement<br/>row 10, column 2<br/>BTILE 7"]:::ram
        t["BTILE 7<br/>2 rows, 2 columns<br/>array at 0x6A10"]:::ram
        a["Array at 0x6A10<br/><b>0x7200</b>, 0x7208,<br/>0x7210, 0x7218"]:::ram
        c["0x7200<br/>FF 80 80 80<br/>FF 08 08 08"]:::ram
        p --> t --> a --> c
    end
    c --> s["The sprite library keeps<br/>the address of the cell<br/>for row 10, column 2"]:::out
    d --> s
    classDef ram fill:#d3f9d8,stroke:#2b8a3e,color:#000
    classDef out fill:#ffd8a8,stroke:#d9480f,color:#000
```

From there on the two are the same, and so the game runs at the same speed with both.

## Changing from one to the other

In the `GAME_CONFIG` of the game:

```
BEGIN_GAME_CONFIG
	NAME		MyGame
	SCREEN_STORE	CELLMAP
	...
END_GAME_CONFIG
```

and build as always. To go back, write `BTILE` or delete the line.

It works on every platform: `zx48`, `zx128`, `cpc464` and `cpc6128`, with SP1 and with
JSP, and in all the graphics modes. A game for several machines can use a different one in
each. Put the line in the overlay of the machine that needs it, for example in
`cpc6128/game_data/patches/game_config/screen_store.gdata`:

```
PATCH_GAME_CONFIG
	SCREEN_STORE	CELLMAP
END_GAME_CONFIG
```

([The GDATA files](../manual/03-GDATA-FILES.md#files-for-one-machine-only-overlays)).

## Which one for my game

| My game | Start with |
|---|---|
| fits, and has room | what it has: there is nothing to win |
| is for the ZX 48 or the CPC 464, with a few screens | `BTILE` |
| has screens made of a few pieces, repeated many times | `BTILE` |
| has many screens, full of different pieces | `CELLMAP` |
| has screens cut from a drawing, or one big BTILE for each screen | `CELLMAP` |
| is drawn with many small BTILEs of 1x1 or 1x3 cells, many in each screen | `CELLMAP` |
| has datasets that share many BTILEs, and no good way to group the screens | `CELLMAP` |
| has a dataset that does not fit in its buffer, on the ZX 128 or the CPC 6128 | `CELLMAP` |
| has most of the scenery animated, or changed by rules | `BTILE` |
| has more than 256 different cells in one screen, on the ZX 128 or the CPC 6128 | `BTILE` |

It is only where to start: with a game near the limit, build both and compare.

## All the combinations

Three things decide how the scenery is stored: the way to store the screens (`BTILE` or
`CELLMAP`), if the datasets share cells ([With the shared cells](#with-the-shared-cells)), and
how the cells are packed ([How the cells are packed](#how-the-cells-are-packed)). You choose
the first two; the build chooses the packing.

**ZX 128 and CPC 6128**, with memory banks:

| Screens | Shared cells | Packing | Recommended for | If it is not possible or not recommended, why |
|---|---|---|---|---|
| `BTILE` | no | Jigsaw or Greedy | few pieces, repeated many times; small games; scenery that is mostly animated or changed by rules; screens with more than 256 different cells | |
| `BTILE` | no | Chain | **not possible** | the sprite library reads each cell where it is stored, so it has to be whole there |
| `BTILE` | yes | Jigsaw or Greedy | datasets with many cells in common, full banks, and a game where `CELLMAP` does not fit or does not win | no use if the banks have room, if there is one dataset, or if they have little in common. The block takes memory from the dataset buffer (CPC 6128) or from the program (ZX 128) |
| `BTILE` | yes | Chain | **not possible** | the cells of the block are read where they are, too |
| `CELLMAP` | no | Jigsaw or Greedy | many full screens, of many different pieces or cut from a big drawing, with few cells that are nearly the same | for 256 different cells in one screen at most. It takes some 550 bytes of the program: with a few screens it may win nothing |
| `CELLMAP` | no | Chain | the same, with many cells that are nearly the same: textures, edges, letters | the build selects it only if it wins more than its code, 64 to 88 bytes. Entering a screen takes a little longer |
| `CELLMAP` | yes | any of the three for the scenery; Jigsaw or Greedy for the block | many doors, items or animated pieces that are in several datasets | **not recommended in most games**: each cell of the scenery is already once in the game, and the block is only for the BTILEs that stay |

**ZX 48 and CPC 464**, without banks:

| Screens | Shared cells | Packing | Recommended for | If it is not possible or not recommended, why |
|---|---|---|---|---|
| `BTILE` | no | Jigsaw or Greedy | most of the games of these machines, above all with few screens | |
| `BTILE` | no | Chain | **not possible** | the sprite library reads each cell where it is stored |
| `CELLMAP` | no | none | many screens, very full ones, or many BTILEs of a few cells | with few screens it is usually worse, by its fixed cost: some 1,700 bytes on the ZX 48 and 950 on the CPC 464 |
| `CELLMAP` | no | Jigsaw, Greedy or Chain | **not possible** | the cells are drawn from the program, and the address of a cell comes from its number, so they are whole and one after another |
| any | yes | any | **does nothing** | there are no datasets in banks to share cells: all is in the program. The build ignores the line |

With `CELLMAP`, the BTILEs that are not plain scenery are still there, on all the machines,
and their cells are packed with Jigsaw or the Greedy. Except where the table says "none", the
cells are always packed, and it cannot be turned off.

### How to select each thing

| What | How |
|---|---|
| `BTILE` | nothing, or `SCREEN_STORE BTILE` in the `GAME_CONFIG` |
| `CELLMAP` | `SCREEN_STORE CELLMAP` in the `GAME_CONFIG` |
| the shared cells | `SHARED_BTILE_CELLS ENABLED=1 SIZE=2048` in the `GAME_CONFIG`. Without the line, or with `ENABLED=0`, there are none |
| Jigsaw, the Greedy or the Chain | the build does it, and there is no option. It packs the cells with all those that can be used there, and keeps the smallest one |

The build says which packing it selected in each place, and `make mem` repeats the line of
the whole game ([How the cells are packed](#how-the-cells-are-packed)). What you can do is to
draw so that they win more: cells that are the same, or the same turned, or nearly the same
([Drawing screens that pack well](#drawing-screens-that-pack-well)).

## What is different in each machine

| | ZX 128 and CPC 6128 | ZX 48 and CPC 464 |
|---|---|---|
| Where the screens are with `BTILE` | in the datasets, packed, in the memory banks | in the program, not packed |
| Where the cells are with `CELLMAP` | in the free ends of the banks, of any size | in the program |
| Where the grids are | in the datasets, packed | in the program, packed |
| A cell that is another one mirrored or upside down | not stored (in `CPC_MODE 0`, only upside down) | stored |
| Different cells in one screen | 256 at most | no limit |
| It costs, fixed | some 550 bytes of the program (60 to 90 more [with the Chain](#how-the-cells-are-packed)), and the low memory of the cells of one screen, taken from the dataset buffer | some 1,700 bytes on the ZX 48 and 950 on the CPC 464, of the program: code, and the memory to unpack a grid |
| The memory to look at | the `FREE` of the banks, and that of the low memory | the only `FREE` |
| Time to enter a screen | about the same | about the same, a little less with `CELLMAP` |

The size of a cell is 8 bytes on the ZX and in the `CPC_MODE` `1_MONO` and `2`, 16 in `1`
and `1_IMASK`, and 32 in `0` and `0_IMASK`. The bigger it is, the more a repeated cell
costs. On the ZX with `COLOR MODE=FULL` the grid has the attribute of each cell too, so
the colours are free of the drawing: the same cell in two colours is stored once.

## Measuring both with your game

Two builds and two reports. For the ZX 128:

```
make build-zx128 target_game=games/mygame
make mem > with-btile.txt

(add SCREEN_STORE CELLMAP)

make build-zx128 target_game=games/mygame
make mem > with-cellmap.txt
```

### On a machine with banks

This is Cesare, a game of 56 screens, for the ZX 128 with SP1. The lines that matter of the
first report:

```
BANKS 5,2,0 [Screen + RAGE1 Heap + Lowmem]
  databuf       $5b00  $8503  10756
  ...
  FREE                         1003

BANK 1 [codeset/dataset]
  DATASET              SIZE   CSIZE
  dataset_0            7854    4797
  dataset_1            9975    6431
  dataset_9            7805    5019

  Max. allowed dataset size: 10756
  FREE                          137
```

and the same with `CELLMAP`:

```
BANKS 5,2,0 [Screen + RAGE1 Heap + Lowmem]
  databuf       $5b00  $6988   3721
  cellmap       $6989  $7903   3963
  ...
  FREE                         3455

BANK 1 [codeset/dataset]
  DATASET              SIZE   CSIZE
  dataset_0            1531    2265
  dataset_1             705    2709
  dataset_2            1882    2773
  dataset_3            2437    3431
  dataset_4            2495    2733
  dataset_5            2557    2322

  Max. allowed dataset size: 3721
  FREE                          151

BANK 7 [codeset/dataset]
  cells                        6759
  FREE                         9625
```

What to look at:

1. **`FREE` of the banks, all of them added.** In this game, 2,208 bytes with `BTILE` and
   20,320 with `CELLMAP`. One bank alone says nothing, since the datasets change places.
   On the ZX 128 a bank with nothing in it is not in the report: count 16,384 for it, or
   add the `CSIZE` of all the datasets and `cells` instead, and less is better.
2. **`FREE` of the first block**, the memory of the program: 1,003 and 3,455. In this game
   it goes up because the author could lower the interrupt table, as the datasets are
   smaller; if you change nothing, `CELLMAP` takes some 550 bytes, or 610 with the Chain, as here.
3. **`databuf` and the largest `SIZE`.** A dataset is unpacked in `databuf`, so none can
   be bigger. With `CELLMAP` the buffer gives `cellmap` bytes to the cells of the screen,
   but the datasets are much smaller too. The difference is what a dataset can still grow:
   670 bytes with `BTILE`, and 1,164 with `CELLMAP`.

With `CELLMAP` the `CSIZE` of a dataset, what it takes in the bank, can be greater than its
`SIZE`: the packed grids of its screens are in the first figure and not in the second.

The report of the CPC 6128 has the same in another layout. This is `games/mapgen`, 7
screens in one dataset, with `CELLMAP`:

```
PROGRAM (always mapped), map S
  ...
  FREE                        13605

LOW MEMORY, $0040-$3fff
  SECTION       START  END     SIZE
  stack         $0040  $00ff    192
  databuf       $0100  $057b   1148
  free          $057c  $2a53   9432
  cellmap       $2a54  $30b2   1631
  jspdata       $30b3  $3fff   3917

  Largest dataset: 1148 bytes; max. allowed: 10580 bytes

BANK 5
  CONTENTS          SIZE
  dataset_0          987  (1148 uncompressed)
  ...
  FREE                        15397

BANK 6
  CONTENTS          SIZE
  cells              385
  ...
  FREE                        15999
```

1. **The banks.** `SIZE` is here what a dataset takes in the bank, with its grids, and the
   size unpacked is at its right. The 987 bytes and the 385 of the cells are 1,372; with
   `BTILE`, `dataset_0` takes 1,796. All the banks are in the report, also the empty ones,
   so the `FREE` of all of them can be added as it is.
2. **`FREE` of `PROGRAM`**: 13,605, and 14,228 with `BTILE`.
3. **`max. allowed`**: the most that a dataset can be, 10,580 bytes, and 12,211 with
   `BTILE`. The difference is `cellmap`. `databuf` is only as big as the largest dataset,
   1,148 bytes here and 4,634 with `BTILE`.

### On a machine without banks

There is one block and one `FREE`. This is `games/mapgen` for the ZX 48, 7 screens drawn
with MAPGEN. With `BTILE`:

```
Banks 5,2,0 [Screen + RAGE1 Heap + Lowmem]
  SECTION       START  END     SIZE
  startup       $5f00  $6075    374
  data          $6075  $767c   5639
  bss           $767c  $7dad   1841
  code          $7dad  $b7b2  14853
  ...
  FREE                         6245
```

and with `CELLMAP`:

```
  startup       $5f00  $6356   1111
  data          $6356  $6c96   2368
  bss           $6c96  $78b9   3107
  code          $78b9  $b3ac  15091
  ...
  FREE                         7275
```

`data` loses 3,271 bytes, the BTILEs and their placements. The others win 2,241: the cells
and the packed grids (`startup`), 1,260 bytes to unpack a grid (`bss`) and the code. In
all, 1,030 bytes more free. The same in `games/default_jsp`, with 3 screens, is a loss:
1,874 free with `BTILE` and 196 with `CELLMAP`.

The build says it too, without `make mem`:

```
  cell maps: 272 bytes of cells and 376 of packed grids in the program, and 1260 to unpack one
  OK: the main binary ends at $B3AE, 7250 bytes free below the IM 2 vector table at $D000
```

The first line is only there with `CELLMAP`. The second one has the bytes that the program
can still use, and they are the ones of the tables of this guide. The `FREE` of `make mem`
is a little more, 25 bytes here and 86 in a ZX 48 game with JSP, as it also counts the gap
between the stack and the data of the sprite library, that the program cannot use.

## How the cells are packed

The different cells of the game are packed too, and here there is nothing to choose: the
build tries several algorithms, uses the one that takes the least, and says it. These are
the lines of Cesare for the CPC 6128, in 4 colours:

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

There is a line for the cell maps, one for what is left of BTILEs in each dataset and in the
program, and two last ones for all the game, that `make mem` repeats: the cells, and the
pointers to them that the BTILEs have. The bytes of the datasets are those before the
dataset is packed with ZX0, so in the banks they take less. BTILEs that have the same cells
in the same order share their pointers
([BTILE-DATA-DEDUPE.md](BTILE-DATA-DEDUPE.md#update-the-pointers)). Here the few BTILEs that
are left have none in common; in Cesare for the ZX 128, with `BTILE`, they go from 24,582
bytes to 22,006. The names in the lines of the cells are those of the algorithms:

- **Jigsaw** and the **Greedy** look for cells that end with the same bytes that another
  one starts with, and store those bytes once.
- The **Chain** puts next to each other the cells that are nearly the same, and stores of
  each one only the lines that are not as in the cell before. It is only for `CELLMAP` on
  the ZX 128 and the CPC 6128.

On the ZX 48 and the CPC 464 the cells of `CELLMAP` are not packed, as they are drawn from
where they are, and the line says `none`.

The rest of this section explains how each one works. There is more, with the algorithms step
by step, in [BTILE-DATA-DEDUPE.md](BTILE-DATA-DEDUPE.md).

### Jigsaw and the Greedy: overlapped cells

A pointer to a cell only needs that the bytes of the cell are there, in a row. So if a cell
ends with the bytes that another one starts with, the two can share them. The two algorithms
do this. The difference is in which cells they join first.

Four cells, of 4 bytes to make it short: `abcd`, `bcde`, `cdef` and `zzzc`.

**Jigsaw** works in rounds, and in each round a piece is joined once at most:

```
  round 1    abcd + bcde  share 3 bytes   abcde
             cdef: its best partner, bcde, is taken.  It goes on with shorter ones:
             zzzc + cdef  share 1 byte    zzzcdef
  round 2    abcde and zzzcdef have nothing in common

  abcdezzzcdef                            12 bytes
```

**The Greedy** always makes the longest join that is left, and what comes out can be joined
again at once. It only goes to 2 bytes when there is no join of 3:

```
  3 bytes    abcd + bcde                  abcde
             abcde + cdef                 abcdef
  2, 1       nothing

  abcdef zzzc                             10 bytes
```

In the first one, the short join of `cdef` took the place of the long one that it could have
in the next round. With few cells Jigsaw often loses nothing, and in many datasets the two take
the same. With many cells the Greedy wins: in the nine datasets of a version of Cesare for the
CPC 6128 with `BTILE`, not counting those of the shared block, the cells were 11,423 bytes with
Jigsaw, or with an older algorithm where it was better, and 10,400 with the Greedy. No way of
overlapping them can take less than 10,387.

### Mirrored and upside down cells

With `CELLMAP` on the ZX 128 and the CPC 6128, a cell can be stored turned: upside down,
mirrored, or both (in `CPC_MODE 0` and `0_IMASK`, only upside down). **The sprite library
cannot draw a cell turned.** What turns it is the code that copies the cells of the screen to
low memory when it is entered, and there the cell is already as you drew it. With `BTILE`
nothing is copied, so nothing can be turned.

It saves in two ways. The first is that **a cell that is another one turned is not stored**.
The left end of a roof and the right one are often like this. In Cesare for the CPC 6128, in 4
colours, there are 1,446 different cells in the screens, and 979 stored. The three algorithms
have this.

The second is that **a cell can be stored in the form that packs best**. The Greedy takes the
one that overlaps best, and the Chain the one most like the cell before. Jigsaw does not
choose: it always takes the first form by the order of its bytes, that is sometimes the good
one, as in this example, and sometimes not. A slope and the end of a roof:

```
  Cell A          Cell C          C upside down

  .......#  01    ########  FF    ......##  03
  ......##  03    ########  FF    .....###  07
  .....###  07    .#######  7F    ....####  0F
  ....####  0F    ..######  3F    ...#####  1F
  ...#####  1F    ...#####  1F    ..######  3F
  ..######  3F    ....####  0F    .#######  7F
  .#######  7F    .....###  07    ########  FF
  ########  FF    ......##  03    ########  FF

  A and C as they are share one byte:
  01 03 07 0F 1F 3F 7F FF FF 7F 3F 1F 0F 07 03    15 bytes

  with C stored upside down, seven:
  01 03 07 0F 1F 3F 7F FF FF                       9 bytes
  A: bytes 0 to 7.  C: bytes 1 to 8, upside down
```

Each cell of the game has a byte in a table, with two bits that say if it is stored upside
down or mirrored. When a screen that has the cell C is entered, the loader finds the bit
"upside down", and copies the 8 bytes from the last one to the first: `FF FF 7F 3F 1F 0F 07
03`, that is C. For a mirrored cell it turns the pixels of each byte and, in the modes 1 of
the CPC, where a cell is two bytes wide, it also changes one column for the other.

It takes time only when the screen is entered.

### The Chain: only what changes

Many cells of a scenery are nearly the same as another one: a brick, and the same brick with a
crack. Jigsaw and the Greedy win little there, as the end of one has to be the start of the
other. The Chain puts the cells in a row, each one next to the one that it is most like. It
stores the first one whole, and of each other one a byte that says which lines change, a bit
for each line, and those lines:

```
  .#######   7F       .#######   7F
  #.......   80       #.......   80
  #.#.###.   AE       #.###.#.   BA  *
  #....#..   84       #.#...#.   A2  *
  #.#..#..   A4       #.##..#.   B2  *
  #.#..#..   A4       #.#...##   A3  *
  #.#..#..   A4       #.###.#.   BA  *
  #.......   80       #.......   80

  the first cell, whole       7F 80 AE 84 A4 A4 A4 80    8 bytes
  the second one              3E BA A2 B2 A3 BA          6 bytes
                              3E = 00111110: lines 3 to 7 change
```

A cell with one line that changes takes 2 bytes, and not 8. In the modes where a cell has 16
or 32 bytes there is a byte of bits for each 8 of them.

A cell of the Chain is not whole in the bank, so it has to be made. The row is cut in segments
of 32 cells at most, each one with its length, in 2 bytes, and its first cell whole. When a
screen is entered, the loader jumps over the segments where it has no cells. In the others it copies the first cell to a
buffer, changes there the lines of the next one, and so on, and each time that the cell in the
buffer is one of the screen it copies it to low memory. The buffer is of one cell. From there
on, the cells are whole and the game is the same as with the others.

The cells of Cesare and their table, in bytes:

| | Jigsaw | Greedy | Chain |
|---|---|---|---|
| CPC 6128, 4 colours | 15,732 | 14,191 | 11,809 |
| ZX 128 | 7,777 | 7,131 | 6,759 |

If the Chain is the one selected:

- the program has some more code: 64 bytes on the ZX and in the `CPC_MODE` `1_MONO` and `2`,
  72 in `1` and `1_IMASK`, and 88 in `0` and `0_IMASK`, with the buffer. The build only selects
  it when it wins more than that, and if it does not, the line says so;
- entering a screen takes a little longer: see [What else changes](#what-else-changes).

### Why the Chain and not ZX0

RAGE1 packs the datasets, the grids and the table of cells with ZX0, so why not the cells?
Because **a block of ZX0 cannot be read from the middle**. Any byte in it can be a copy of what
was unpacked before, so it has to be unpacked from its start, and all of it has to stay in
memory. A screen needs few of the cells of the game, and they are not together: in Cesare for
the CPC 6128, 81 of 979 on average.

These are the cells of Cesare for the CPC 6128 in 4 colours, without their table, in the order
of the Chain. The time is what each one adds, on average, when a screen is entered, over the
walk of the table that the Greedy does too:

| | Bytes | Buffer | ms |
|---|---|---|---|
| Chain | 11,163 | 16 bytes | 29 |
| ZX0, blocks of 16 cells | 10,595 | 256 bytes | 106 |
| ZX0, blocks of 64 cells | 9,974 | 1,024 bytes | 168 |
| ZX0, one block | 9,368 | 15,664 bytes | 337 |
| ZX0, a block for each screen, with its cells | 46,562 | | |

The times are only to compare one with another, as they were not measured in the machine: that
of the Chain is worked out from its instructions, and those of ZX0 from the speed of its
unpacker in a simulator. In the real game the Chain adds less, 5 ms on average ([What else
changes](#what-else-changes)). ZX0 was not built.

- One block is the smallest, but there is no memory where to unpack it.
- With a block for each screen, the cells that several screens have are stored several times.
- With small blocks, each one starts with nothing before it to copy from, and ZX0 loses most
  of its advantage: in 4 colours it goes from 1,795 bytes less than the Chain to 568, for a
  bigger buffer in the program and more than three times the time.
- On the ZX 128, where a cell has 8 bytes, the Chain is smaller: 6,116 bytes, and 6,469 with
  ZX0 in blocks of 16. ZX0 only takes less in blocks of some 80 cells or more, by some 40
  bytes with those of 128.

ZX0 is for any kind of data. The Chain only knows how to say "as the last cell, but for these
lines", and for that it needs nothing but the last cell.

## When it does not fit

The build stops, and says what is over, by how many bytes, and if the other way may help.
First find your message:

| Message | What is full |
|---|---|
| `dataset_N.bin size (…) is greater than … bytes: N bytes too many`, or `dataset_N.bin (…) > DATASET_MAXSIZE (…): N bytes too many` on the CPC 6128 | the dataset buffer: this dataset is too big, unpacked |
| `There is no dataset layout possible with the available memory banks: …` | the banks |
| `the cell maps (…) do not fit in what is left of the banks (…): N bytes too many`, or `up to N bytes too many` if they are packed with the Chain, that is cut only in some places | the banks, by the cells |
| `the main binary ends at $…, N bytes into …` | the memory of the program (ZX) |
| `these symbols must be below $C000, and the highest starts N bytes over it` | the low memory of the program (ZX 128) |
| `… N bytes too many: reduce the program size …` | the memory of the program (CPC) |
| `Screen '…': the grid of its cell map has N different cells, and the most is 256` | the cells of one screen: see [Limits](#limits) |

Then go down the list of your case, in order, and stop when it builds.

**With `BTILE`, a dataset is too big:**

1. Move some of its screens to another dataset, or to a new one.
2. Try `SCREEN_STORE CELLMAP`: it is what reduces datasets most, to a quarter in Cesare
   (10,086 to 2,557 bytes the largest).
3. Give the buffer more memory ([MEMORY-BUILD-TIPS.md](MEMORY-BUILD-TIPS.md) for the ZX 128,
   [CPC-MEMORY-MAP.md](CPC-MEMORY-MAP.md) for the CPC 6128), if the program can spare it.

**With `BTILE`, the banks are full:**

1. Put together the screens that use the same BTILEs ([DATASET-TIPS.md](DATASET-TIPS.md)).
2. If the message says that they do fit but that `no order of them fits`, there is one
   dataset too big for the holes: split it.
3. Try `SCREEN_STORE CELLMAP`.
4. If the game shares a lot between datasets but `CELLMAP` is not good for it, use the
   block of [SHARED-BTILE-CELLS.md](SHARED-BTILE-CELLS.md), with `SHARED_BTILE_CELLS
   ENABLED=1`.

**With `BTILE`, the program is too big on the ZX 48 or the CPC 464:** here the screens are
part of the program.

1. Look for BTILEs nearly equal, that can be the same one, and big ones that can be made
   of a piece that repeats.
2. Try `SCREEN_STORE CELLMAP`, if the screens are many or very full. The table of [All the
   figures](#all-the-figures) gives an idea of what to expect.
3. Take out screens, or make the game for the ZX 128 or the CPC 6128.

**With `BTILE`, the program is too big on the ZX 128 or the CPC 6128:** the screens are
not there, and `CELLMAP` makes the program bigger. Do not change it for this: move code to
a codeset ([CODESET-TIPS.md](CODESET-TIPS.md)). The exception is a program that is
squeezed by a big dataset buffer, as that of Cesare: smaller datasets let you lower the
program.

**With `CELLMAP`, a dataset is too big:** its message says how much the cell maps take of
the buffer.

1. Move screens to another dataset. It costs almost nothing in this mode.
2. Find what is left in the datasets: with `CELLMAP` they have only the BTILEs that are
   not plain scenery, the sprites and the rules. An `OBSTACLE` with `CAN_CHANGE_STATE=1`
   that never changes goes to the grid if you take out that and its `ACTIVE`, and so does a
   `DECORATION` where nobody can walk if you make it an `OBSTACLE`.
3. Find the screen with most different cells, as the low memory for the cells is that of
   the worst one: 8 bytes for each cell on the ZX.
4. Try `SCREEN_STORE BTILE`.

**With `CELLMAP`, the banks are full:**

1. Repeat more cells: see the next section. Each different cell that you take out of the
   game saves its 8, 16 or 32 bytes.
2. Try `SCREEN_STORE BTILE`, above all if the screens repeat a few pieces.
3. Move codesets, or use fewer screens.

**With `CELLMAP`, the program is too big:** try `SCREEN_STORE BTILE`. On the ZX 128 and
the CPC 6128 it gives back some 550 bytes; on the ZX 48 and the CPC 464, it depends on the
game.

If it fits in neither, what is over is the game: `make mem` says who takes the memory.

## Drawing screens that pack well

The figures of this section are of the same small test game, drawn again in several ways.
It has 8 screens of 28x20 cells in one colour, in two datasets, drawn with 12 pieces of
3x3 cells. They are the bytes that the 8 screens add to a game with nearly empty ones, on
the ZX 48 (in the program) and on the ZX 128 (in the banks). It is one game made to
measure: use them to compare, not as a promise. Real games are in [All the
figures](#all-the-figures).

| How it is drawn | ZX 48, `BTILE` | ZX 48, `CELLMAP` | ZX 128, `BTILE` | ZX 128, `CELLMAP` |
|---|---|---|---|---|
| 35 pieces in each screen, all over it | **2,134** | 3,705 | **2,016** | 2,236 |
| only 8 pieces in each screen | **838** | 2,523 | 1,520 | **1,062** |
| half of the pieces mirrored | **3,340** | 5,041 | 4,234 | **2,704** |
| half of the pieces 4 pixels to the right | **3,685** | 5,512 | 4,798 | **4,045** |
| one BTILE for each screen | 13,601 | **3,828** | 2,807 | **2,361** |
| the pieces cut in BTILEs of 1x3 | 5,638 | **3,705** | 3,294 | **2,236** |
| one piece of each 4 with `CAN_CHANGE_STATE=1` | **2,278** | 5,330 | **2,051** | 4,283 |
| 24 pieces, 12 in each dataset | **3,341** | 4,569 | **2,033** | 3,140 |
| 24 pieces, all of them in the two datasets | **3,341** | 4,569 | 4,200 | **3,140** |

On the ZX 48, `CELLMAP` includes its fixed cost, 1,481 bytes in this game. On the ZX 128,
that is 510 bytes of the program, not of the banks. The first row is the base, and each of
the others changes only one thing of it.

### In both ways

- **Repeat cells, not only pieces.** Two different BTILEs that share a corner or a piece
  of wall store it once in both ways ([BTILE-DATA-DEDUPE.md](BTILE-DATA-DEDUPE.md)); two
  almost equal store it twice. A pixel of difference is a new cell. (With `CELLMAP` on the
  ZX 128 and the CPC 6128 that new cell can be cheap, 2 or 3 bytes, if the [Chain](#how-the-cells-are-packed)
  is selected; but it still counts for the 256 of a screen, and in the low memory.)
- **Draw on the grid of 8x8.** All the BTILEs of a sheet, and what is in them, should
  start at a multiple of 8 pixels. The same tree 4 pixels to the right has no cell in
  common with the first one. Turn on the 8x8 grid of your drawing program. With half of
  the pieces out of the grid the screens take 1,551 bytes more on the ZX 48 with `BTILE`
  and 1,807 with `CELLMAP`; on the ZX 128, 2,782 and 1,809.
- **Fill with the empty cell.** A cell with no pixels is stored once (in each dataset,
  with `BTILE`), whatever the number of times it is used.

### For `BTILE`

- **Few pieces, placed many times.** Each different BTILE costs its cells and its pointers
  in each dataset that uses it; each placement only 6 bytes.
- **Neither very big nor very small.** A BTILE as big as the screen costs 2 or 3 bytes for
  each cell of it even if it is empty. A wall made of 1x1 BTILEs costs 6 bytes for each
  cell. In the table, on the ZX 48, 2,134 bytes with pieces of 3x3, 5,638 with the same
  ones cut in 1x3, and 13,601 with one for each screen.
- **Leave the empty parts out.** In a screen with a lot of background, place only what is
  there: with 8 pieces in each screen and not 35, 838 bytes and not 2,134.
- **Group the screens by what they share.** Two datasets that use the same BTILE store it
  twice. The same 24 pieces take 2,033 bytes if each dataset has its 12, and 4,200 if both
  use them all.
- **A mirrored BTILE is another BTILE**, with its own cells. Mirroring half of the pieces
  costs 1,206 bytes more on the ZX 48, and 2,218 on the ZX 128, where each dataset has
  them.

### For `CELLMAP`

- **How you cut the drawing does not matter.** Big pieces, small ones or one for each
  screen give nearly the same: 2,236 bytes with 3x3, 2,236 with 1x3 and 2,361 with one for
  each screen. Use what is easiest to draw with.
- **What counts is how many different cells the game has.** On the ZX 128 and the CPC
  6128, one mirrored or upside down takes nothing in the banks but its place in the grids,
  except mirrored in `CPC_MODE 0`. In Cesare for the CPC, with 4 colours, this saves 5,307
  bytes of 20,312. In the table, half of the pieces mirrored cost 468 bytes, and 2,218
  with `BTILE`.
- **Regular screens pack better than random ones.** The grid is packed: rows that repeat,
  large areas of the same and pieces always in the same positions with respect to each
  other cost little. With 8 pieces in each screen, 1,062 bytes; with 35, 2,236.
- **Group the screens as you like.** The cells are common to all the datasets: the 24
  pieces take 3,140 bytes, grouped or not. Many small datasets are better than a few big
  ones, as they need a smaller buffer and are unpacked sooner.
- **Use `CAN_CHANGE_STATE`, animations and `DECORATION` only where they are needed.**
  Those stay as BTILEs, and if their cells are also in the plain scenery they are stored
  twice. One piece of each 4 with `CAN_CHANGE_STATE=1` costs 2,047 bytes more, and 35 with
  `BTILE`.
- **Watch the fullest screen**, as it has the 256 cells and the low memory of all of them.

## What else changes

**The time to enter a screen.** The drawing of the scenery is slower with `CELLMAP`, and
the unpacking of the dataset, when it changes, faster. On the ZX 128 and the CPC 6128 they
are about even:

| | `BTILE` | `CELLMAP` |
|---|---|---|
| Cesare, ZX 128, a screen of the same dataset (25 rooms) | 485 ms | 531 ms |
| Cesare, ZX 128, a screen of another dataset (31 rooms) | 558 ms | 557 ms |
| Cesare, CPC 6128 (`1_MONO`), drawing a screen (5 rooms) | 135 to 212 ms | 272 to 365 ms |
| Cesare, CPC 6128 (`1_MONO`), unpacking a dataset (5 rooms) | 228 to 285 ms | 38 to 110 ms |

The cells of the ZX 128 are packed there with the [Chain](#how-the-cells-are-packed). It is a
little slower than the Greedy: on average of the 56 rooms, 6 ms on the ZX 128 and 5 on the CPC
6128 in 4 colours (395 and 390 ms to draw one), and 29 and 43 in the worst room. The figures of
`1_MONO` were measured before the Chain was there.

In a single room of the ZX 128 the difference went from 159 ms less to 202 ms more. The
bigger the datasets of a game, the more it wins; with small datasets it is only the slower
drawing.

On the ZX 48 nothing is unpacked with `BTILE`, and even so `CELLMAP` is a little faster in
the games of RAGE1 measured. The average of all the screens of each game:

| | `BTILE` | `CELLMAP` |
|---|---|---|
| `mapgen`, ZX 48, SP1 (7 screens) | 260 ms | 243 ms |
| `tutorial`, ZX 48, JSP (4 screens) | 293 ms | 258 ms |
| `monochrome`, ZX 128, SP1 (3 screens, small datasets) | 482 ms | 536 ms |

It was not measured on the CPC 464.

Once the screen is drawn there is no difference: the game moves at the same speed.

**The code of your game.** Nothing, unless it reads the list of placements of a screen
(`btile_data.btiles_pos`): with `CELLMAP` it has only the ones that stay as BTILEs, and
with other positions in the list. The rules with `ENABLE_BTILE` and `DISABLE_BTILE` work
as always: the build changes their numbers.

**A function that changes the cells.** On the ZX 128 and the CPC 6128 with `CELLMAP` the game can
have a function that is called when the cells of a screen are in low memory and not yet
drawn, and changes them: `GAME_FUNCTION TYPE=USER_CELLS_LOADED`. It is there for
the colour themes ([COLOUR-THEMES.md](COLOUR-THEMES.md)).

## Limits

| Limit | Message | What to do |
|---|---|---|
| 256 different cells in a screen, on the ZX 128 and the CPC 6128. The empty cell counts, and a mirrored one counts as another | `Screen '<name>': the grid of its cell map has N different cells, and the most is 256` | repeat more in that screen, or use `BTILE` |
| `ENABLE_BTILE` and `DISABLE_BTILE` only in the rules of the screens, not in those of the game events | `SCREEN_STORE CELLMAP: a rule of the game events has ENABLE_BTILE or DISABLE_BTILE, and the BTILEs of each screen are numbered again` | put the rule in its screens, or use `BTILE` |
| The attributes of a BTILE must be names or numbers that the build can read, on the ZX with `COLOR MODE=FULL` | `SCREEN_STORE CELLMAP: Btile '<name>': cannot read the attribute '<attribute>'` | write it as `INK_x \| PAPER_x \| BRIGHT`, or as a number |
| The value of the line | `SCREEN_STORE must be BTILE or CELLMAP` | correct it |

There is no limit of cells in the whole game but the memory. The largest game measured has
1,451.

On the ZX 128 and the CPC 6128, the low memory that `CELLMAP` takes from the dataset
buffer is the different cells of the fullest screen, by 8, 16 or 32 bytes; 2 bytes for
each cell of the game area, or 3 on the ZX with `COLOR MODE=FULL`; and 1 for each
different cell of the game. Cesare has 166 cells in its fullest screen, a game area of
30x20 and 1,434 cells: 3,963 bytes. In `CPC_MODE 0` 256 cells are 8,192 bytes: there, look
at the fullest screen first.

## With the shared cells

[SHARED-BTILE-CELLS.md](SHARED-BTILE-CELLS.md) is another option of the ZX 128 and the CPC
6128: a block of memory with the cells that several datasets use. It is one line too,
`SHARED_BTILE_CELLS ENABLED=1 SIZE=2048`.

- With `BTILE` it is the first thing to try when the datasets share a lot and `CELLMAP`
  does not fit. In Cesare for the CPC it took 6,204 bytes off the packed datasets, for
  2,047 of low memory: 48,224 to 42,020. `CELLMAP` gets more there: 34,583, cells
  included, in a version of the game that took 42,067 with the block.
- With `CELLMAP` turn it off, by taking out the line or with `ENABLED=0`. The scenery does
  not need it, as each cell is already once in the game. The two together work, and then
  the block only has the cells of the BTILEs that stay, in two or more datasets: it is
  worth it only if there are many of them, for example many doors and items that all the
  datasets have.

## All the figures

Measured with the two builds of each game. The games are those of `games/`, all small, and
Cesare, a game of 56 full screens. Nothing else changes in them, but the address of the
interrupt table of Cesare for the ZX 128, which is lower with `CELLMAP`.

They are from before the BTILEs shared their pointers
([BTILE-DATA-DEDUPE.md](BTILE-DATA-DEDUPE.md#update-the-pointers)), so now `BTILE` takes a
little less. In Cesare for the ZX 128 the datasets take 51,496 bytes and not 52,166, and
the largest one 9,844 and not 10,086. In the small games of the tables it is 21 bytes or
less; `mapgen` was measured again only on the ZX 48 and the CPC 464, where it is 2.

### ZX 48 and CPC 464

Bytes free for the program: more is better.

| ZX 48 | `BTILE` | `CELLMAP` | Difference |
|---|---|---|---|
| `mapgen`, 7 screens of small pieces, SP1 | 6,220 | 7,250 | +1,030 |
| `tutorial`, 4 screens, JSP | 9,499 | 8,955 | -544 |
| `default_jsp`, 3 screens, JSP | 1,874 | 196 | -1,678 |
| `blobs`, 3 screens, SP1 | 1,763 | 20 | -1,743 |
| `crumbs` and `damage_mode`, 3 screens, SP1 (the first) | 4,697 | 2,989 | -1,708 |

| CPC 464 | `BTILE` | `CELLMAP` | Difference |
|---|---|---|---|
| `mapgen`, 7 screens of small pieces, `1_MONO` | 17,895 | 19,638 | +1,743 |
| `tutorial`, 4 screens, `1` | 9,958 | 10,024 | +66 |
| `blobs`, 3 screens | 12,304 | 11,328 | -976 |
| `default`, 3 screens | 4,913 | 3,938 | -975 |
| `default_jsp`, 3 screens | 6,132 | 5,170 | -962 |

**With a few screens, `CELLMAP` is worse on these machines**, and by more than what its
data say: it has to save its fixed cost first. `default`, forced to be a game for the ZX
48, does not fit with either: it is 4,871 bytes too big with `BTILE` and 6,585 with
`CELLMAP`. `mapgen` wins because MAPGEN makes many BTILEs of one cell, that `BTILE` stores
one by one. No big game has been built for them. As an estimate, the scenery of 6 of the
screens of Cesare takes 11,221 bytes with `BTILE` and 4,837 with `CELLMAP`, before its
fixed cost: a game of that kind would win some 4,700.

### ZX 128 and CPC 6128

Bytes that the datasets, the grids and the cells take in the banks: less is better.

| ZX 128 | `BTILE` | `CELLMAP` | Difference |
|---|---|---|---|
| Cesare, 56 screens, SP1 | 52,166 | 34,054 | -18,112 |
| `mapgen`, 7 screens, SP1 | 1,688 | 1,249 | -439 |
| `tutorial`, 4 screens, JSP | 1,981 | 1,903 | -78 |
| `monochrome`, 3 screens, SP1 | 2,105 | 2,062 | -43 |
| `default` and `default_jsp`, 3 screens | 2,261 | 2,301 | +40 |

| CPC 6128 | `BTILE` | `CELLMAP` | Difference |
|---|---|---|---|
| Cesare, 56 screens, `1_MONO` (`BTILE` with 2,047 bytes more in the block of shared cells) | 42,067 | 34,583 | -7,484 |
| `mapgen`, 7 screens, `1` | 1,796 | 1,372 | -424 |
| `default` and `default_jsp`, 3 screens, `1_IMASK` | 2,566 | 2,485 | -81 |
| `monochrome`, 3 screens, `1_IMASK` | 2,413 | 2,379 | -34 |

The Chain was selected in Cesare, and in `mapgen` and `monochrome` on the CPC 6128; in the
others it wins less than its code, and the Greedy was. The row of Cesare on the CPC 6128 was
measured before the Chain: in a later version of the game its cells take 6,718 bytes with it,
and 7,796 with Jigsaw.

And the largest dataset, unpacked, that is what the buffer has to hold, on the ZX 128. The
last column is what `CELLMAP` takes from the buffer:

| ZX 128 | `BTILE` | `CELLMAP` | Taken from the buffer |
|---|---|---|---|
| Cesare | 10,086 | 2,557 | 3,963 |
| `mapgen` | 4,182 | 906 | 2,093 |
| `tutorial` | 2,024 | 1,388 | 2,113 |
| `default_jsp` | 1,565 | 1,248 | 2,134 |

The program takes between 547 and 585 bytes more with `CELLMAP` in all of them, and 60 to 70
more where the Chain was selected.

How it works inside is in [CELL-MAPS.md](CELL-MAPS.md).
