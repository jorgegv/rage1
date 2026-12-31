# RAGE1: Retro Adventure Game Engine, release 1

RAGE1 is an adventure game engine for the ZX Spectrum based on the great SP1
sprite library by Alvin Albrecht.

A game that uses the JSP sprite library can also be built for the Amstrad
CPC 464 (a ZX game through a `cpc464/game_data/` overlay): see "Building
for the Amstrad CPC" in [USAGE-OVERVIEW](doc/design/USAGE-OVERVIEW.md), and the
chapter on [the Amstrad CPC](doc/manual/17-CPC.md) of the manual.

Its initial purpose is the generation of adventure games with zenital
pespective, but it will evolve to support other types of games, e.g.
platforms, etc.

Inspiration for this engine comes from Mojon Twins' MK1 La Churrera. In fact
`beeper.asm` is shamelessly copied from their code. Credit goes to them :-)

The public GIT repository for this engine is https://github.com/jorgegv/rage1

Bug reports, comments, enhancements and pull requests are very welcome.

## Documentation

* The [manual](doc/manual/README.md) explains how a game is made up and each of its parts, with
  examples and a reference of all the directives. Also [in Spanish](doc/manual/es/README.md)
* The [tutorial](doc/tutorial/README.md) makes a full game, step by step
* The [documentation index](doc/README.md) lists the rest, with the design documents of the
  engine

Feel free to suggest enhancements by opening GitHub issues!

You can also chat about the engine, your ideas, proposals and possibly games
built around it in the [GitHub RAGE1 Discussions forum](https://github.com/jorgegv/rage1/discussions/12)

## Linux Quick Start

* Download and install [requirements](doc/REQUIREMENTS.md)
* Make sure your Z88DK distribution lives in directory `z88dk` at the same
  directory level as the RAGE1 repo, compiled with SDCC support. E.g.
  ```
  my_sources/
  ├── rage1
  └── z88dk
  ```
* Alternatively, set the `Z88DK` environment variable to your Z88DK
  directory before `source env.sh`: `env.sh` then uses it instead of the
  `z88dk` directory next to the repo (useful from a git worktree)
* Move to the RAGE1 directory and execute the following to compile and run the demo game with JNext
(`make run-fuse` runs it in FUSE, the Unix Spectrum Emulator):
  ```
  source env.sh
  make build
  make run
  ```
* The demo game and engine has also been tested with ZesarUX

## Windows Quick Start

* Download and install [requirements](doc/REQUIREMENTS.md)
* Add the JNext installation directory (and Fuse's, for `make run-fuse`) to path in user environment variables
* Open Cygwin terminal, move to the RAGE1 directory and execute the following to compile and run the demo game with JNext
(`make run-fuse` runs it in FUSE, the Unix Spectrum Emulator):
  ```
  make build
  make run
  ```
* NOTE: In Windows it is not necessary to source `env.sh`

# CREDITS:

- "Cinema" Spectrum font by Damien: https://damieng.com/typography/zx-origins/cinema/
