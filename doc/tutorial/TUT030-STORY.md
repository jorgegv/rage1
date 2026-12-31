_[Versión en español](es/TUT030-STORY.md)_

# Game story and goals

Now that we have a game that builds, it is time to decide what our game is
about.  This is the first step of the design procedure of [chapter
2](TUT020-SKELETON.md): think of a story, its characters and its goals.
You don't need many details yet; just enough to know what you are going to
draw and what the player has to do.  Paper and pencil are the best tools
for this step.

## The story

The game of this tutorial is called **Tidy Up!**, and its hero is Marcos,
the same little boy of Famargon, my family game:

Marcos has left his toys all over the house.  It is bedtime, and his father
has told him that he cannot go to bed until his toys are back in his room.
But the house is not a quiet place at night: ghosts float along the hallway
and the living room, and bees buzz around the garden.  Marcos has a toy gun
that shoots soap bubbles, which the ghosts and bees do not like at all.

It is a small game, made for teaching: each chapter of the tutorial adds
one engine feature to it.  But it is a complete game, with a start, a goal
and an end, and the same steps work for a much bigger game.

## The goals

What does the player have to do?

- Find the three toys: the ball, the truck and the shovel.
- Carry each toy back to the bedroom and leave it in its place, a dotted
  outline of the toy on the bedroom floor: walking over the outline with
  the toy in the inventory leaves it there.
- When the three toys are in their places, the game is won.
- Touching a ghost or a bee costs a life.  Marcos has 3 lives: losing them
  all ends the game.

The player moves Marcos with the default keys: Q (up), A (down), O (left),
P (right), and shoots bubbles with SPACE.

## The elements of the game

From the story we can already list what we will need.  These are the
kinds of things that RAGE1 knows about (see
[USAGE-OVERVIEW.md](../design/USAGE-OVERVIEW.md), section "Game Entities", for a
short description of each):

- **The hero**: Marcos, and his bubbles (the hero's bullets).
- **Enemies**: the ghosts and the bees.  They are sprites that move by
  themselves.
- **Items**: the three toys.  The hero picks them up just by walking over
  them, and they go to the inventory.
- **Decorations and obstacles**: the walls of the house, the furniture and
  the trees of the garden.  The hero can walk over a decoration, but not
  through an obstacle.
- **Rules**: what happens when Marcos leaves a toy in its place, when all
  the toys are in place, or when he goes through a door.

## The map

A RAGE1 game takes place in a map made of screens, and the hero goes from
one screen to the next.  For Tidy Up! four screens are enough, arranged two
by two: the bedroom, the hallway, the living room and the garden.  This is
my sketch:

```
+---------------+---------------+
|   Bedroom     |   Hallway     |
|   (start)     |   ball        |
|   toy places  |   ghost       |
|               >               |
+---------------+-------v-------+
|   Garden      |   LivingRoom  |
|   shovel      <   truck       |
|   2 bees      |   ghost       |
|   trees       |               |
+---------------+---------------+
```

- **Bedroom**: the start screen.  Marcos's bed, a table with two chairs,
  and the three places for the toys.  No enemies.  A door east, to the
  hallway.
- **Hallway**: the ball, and a ghost that floats up and down.  Doors west
  (to the bedroom) and south (to the living room).
- **LivingRoom**: the truck, and a ghost that floats left and right.
  Doors north (to the hallway) and west (to the garden).
- **Garden**: the shovel, two bees, and some trees.  A door east (to the
  living room).

The doors are holes in the walls of the rooms.  We will see in [chapter
7](TUT070-MAP.md) how the hero goes from one screen to another through
them.

## The screen layout

Finally, I also decided how the Spectrum screen (32 x 24 character cells)
is shared out: a line at the top for the name of the screen, a large game
area in the middle, where the action happens, and two lines at the bottom
for the lives and the inventory:

```
row 0       name of the screen
rows 1-20   game area: 30 x 20 cells, from column 1
rows 22-23  lives (left) and inventory (right)
```

We will set this up in [chapter 5](TUT050-SCREENS.md).

## The graphics

Instead of drawing everything from scratch, the tutorial game reuses the
graphics of Famargon: Marcos, the ghost, the bee, the toys, the furniture,
the walls and the trees.  They are PNG files, and you can find them in
`games/tutorial/game_data/png/` in the RAGE1 directory.  We will start
using them in the next chapter.

## Naming the game

Let's write the first change to our game: its name.  Open
`game_data/game_config/Game.gdata` and change the `NAME` line of the
template:

```
BEGIN_GAME_CONFIG
	NAME		TidyUp
	PLATFORM	zx48
	GFX_BACKEND	JSP
	...
```

The name must be a single word, without spaces or punctuation.  The other
two lines are the ones of [chapter 2](TUT020-SKELETON.md): our game is
built for the 48K Spectrum, and its sprites are drawn by JSP.

The finished game is in the RAGE1 directory, in `games/tutorial`: you can
build it and play it at any time with `make build
target_game=games/tutorial` and `make run` from the RAGE1 directory, to see
where we are going.  Its configuration file,
`games/tutorial/game_data/game_config/Game.gdata`, starts with the same
three lines.  The next chapters build it, step by step, in our own game
directory.
