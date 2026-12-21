_[Versión en español](es/README.md)_

# RAGE1 Game Development Tutorial

This document is a guide to game development with the RAGE1 engine.  RAGE1
stands for Retro Adventure Game Engine, release 1: it is a development kit
for adventure games running on the ZX Spectrum family of computers (48K and
128K models) and on the Amstrad CPC (CPC 464 and CPC 6128).

The general goal of RAGE1 is to allow you to focus in the design of your
game without writing more code than it is strictly needed: general gameplay,
puzzles, game rules, introductions, special actions, startup and ending
sequences, hero and enemy sprites, background graphics...  these are the
main unique things that define your game and that you should mostly worry
about, and let the engine do the boring work for you (moving hero and
enemies, checking conditions, etc.)

In spirit, RAGE1 is similar to SCUMM, the adventure game engine from
LucasArts (today run by ScummVM): it is a configuration and scripting
engine.  You describe your game's screens, items, conditions and game logic
in data files, and when the engine is not enough, you extend it easily with
your own code, in C or ASM.

Users of this tutorial should be familiar with a Text Editor (e.g.  Notepad,
Vim, Emacs :-P ) and an image editor which can export images in PNG format
(e.g.  Gimp, MSPaint).  They should also be somewhat familiar with running
commands in the Command Line, but no compiler experience should be needed.

This document is a detailed walkthrough of the creation of a full game with
RAGE1, step by step, from the early design phases to the finished game.  The
game is `games/tutorial` in the RAGE1 repository, so you can build it and
look at its files at any point; its graphics come from **Famargon**, my
little Spectrum family game.  We first build it for the ZX Spectrum 48K,
then move it to the 128K Spectrum, and finally port it to the Amstrad CPC.
Sprites are drawn with the JSP sprite library.

My main goal is to provide a general understanding of the process of
developing a game with RAGE1.  The chapters tell the story of the game and
link to the reference documents (e.g. [DATAGEN](../DATAGEN.md),
[USAGE-OVERVIEW](../USAGE-OVERVIEW.md) and [RECIPES](../RECIPES.md)) for all
the details.

Any comment, addition, fix or whatever you want to add to this document is
very welcome.  You can mail me at [`zx@jogv.es`](mailto:zx@jogv.es) or issue a Pull Request in
GitHub (preferred!)

Tutorial Table of Contents (WIP):

0. [Introduction to RAGE1](TUT000-INTRO.md)

1. [Ensure RAGE1 requirements are installed and working](TUT010-REQUIREMENTS.md)

2. [Create the game skeleton](TUT020-SKELETON.md)

3. [Game story and goals](TUT030-STORY.md) _[To be completed]_

4. [Design the hero](TUT040-HERO.md) _[To be completed]_

5. [Design the screens](TUT050-SCREENS.md) _[To be completed]_

6. [Create the decorations](TUT060-BTILES.md) _[To be completed]_

7. [Design the map and move between screens](TUT070-MAP.md) _[To be completed]_

8. [Add some enemies](TUT080-ENEMIES.md) _[To be completed]_

9. [Add inventory items and manage inventory](TUT090-INVENTORY.md) _[To be completed]_

10. [Add gameplay rules](TUT100-RULES.md) _[To be completed]_

11. [Implement special game functions](TUT110-FUNCTIONS.md) _[To be completed]_

12. [Add sound effects](TUT120-SOUND.md) _[To be completed]_

13. [Compile for 128K](TUT130-BUILD128.md) _[To be completed]_

14. [Adding music for 128K](TUT140-MUSIC128.md) _[To be completed]_

15. [Using extra memory banks for game data](TUT150-DATASETS.md) _[To be completed]_

16. [Using extra memory banks for game code](TUT160-CODESETS.md) _[To be completed]_

17. [Port the game to the Amstrad CPC](TUT170-CPC.md) _[To be completed]_

_WARNING: This tutorial is a Work In Progress, so you can expect to find
broken links and sections still not written.  This warning will be removed
when the tutorial is finished._

**Note for Windows users:** my main development environment for RAGE1 is
Linux, so this tutorial shows the Linux way of doing things.  The easiest
way to follow it on Windows is the RAGE1 Docker image (see [chapter
1](TUT010-REQUIREMENTS.md)), which has the whole toolchain inside.
