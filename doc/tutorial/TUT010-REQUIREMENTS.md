_[Versión en español](es/TUT010-REQUIREMENTS.md)_

# Ensure RAGE1 requirements are installed and working

As a first step we need to be sure that our toolchain for building RAGE1
games is correctly installed and functional.

RAGE1 builds your game with [Z88DK](https://github.com/z88dk/z88dk/wiki)
(the C compiler, assembler and libraries for Z80 machines) and some other
tools: a few Perl scripts, `bas2tap` for the ZX Spectrum BASIC loader and
`2cdt` for Amstrad CPC tapes.  To run your game you also need an emulator:
for the ZX Spectrum I recommend [JNext](https://www.jnext.es), my own
emulator, and for the Amstrad CPC,
[Caprice32](https://github.com/ColinPitrat/caprice32).

JNext emulates the ZX Spectrum 48K, 128K, +3, Pentagon and Next.  The
recommended way to install it is a package from its [latest
release](https://github.com/jorgegv/jnext/releases/latest): there are
packages for several Linux distributions (and a Flatpak for any other), for
Windows and for macOS; the JNext README explains which one to choose.  The
first time you run it, JNext offers to download its SD card image, which
holds the ROMs: accept it.  FUSE also works fine, if you prefer it: RAGE1
runs your game in JNext with `make run`, and in FUSE with `make run-fuse`.

There are two ways to get the toolchain:

- **The RAGE1 Docker image:** everything needed to build RAGE1 games,
  ready to use with Docker.  This is the easiest way.

- **A native install:** you install Z88DK and the other tools on your own
  Linux computer (or in WSL2 on Windows).

Choose one of them, and then check that everything works with the tests at
the end of this chapter.

## Option A: the RAGE1 Docker image

The RAGE1 Docker image is a Linux system with Z88DK and all the other build
tools already installed and configured; it is built from the
[`docker/Dockerfile`](../../docker/Dockerfile) file in the RAGE1
repository.  It is versioned with RAGE1: the image for RAGE1 version
`<version>` is `zxjogv/rage1-z88dk:<version>-build`, e.g.
`zxjogv/rage1-z88dk:0.7.0-build` for RAGE1 0.7.0 to 0.7.6 (see
[`docker/README.md`](../../docker/README.md)).  Use the one that matches
the RAGE1 version you are going to work with.

<!-- Check before the 0.7.0 release: the tag zxjogv/rage1-z88dk:0.7.0-build is published on Docker Hub (#271). -->

First install Docker (see [Get Docker](https://docs.docker.com/get-docker/)).
Then create a directory for your RAGE1 work (I call mine `rage1-games`),
change into it and start a container with it:

```
mkdir rage1-games
cd rage1-games
docker run -v ${PWD}:/src/ -it zxjogv/rage1-z88dk:0.7.0-build /bin/bash
```

This opens a command shell inside the container, in its `/src` directory,
which is your `rage1-games` directory: whatever you create there is also in
your own `rage1-games` directory, and stays there after you leave the
container (type `exit`).  From now on, all the build commands of the
tutorial are typed in this shell.

The image has no emulators: you run your games in JNext (or Caprice32
for the CPC) installed on your own computer, from your `rage1-games`
directory.

**Linux users:** the image runs as user `rage1`, uid 1000 and gid 1000,
not as `root`.  The files it creates in your `rage1-games` directory belong
to uid 1000 on your computer, which is your own user when your uid is 1000
(the first user of most Linux systems; `id -u` tells you yours), and that
directory must be writable by uid 1000.  With rootless Podman, add
`--userns=keep-id`, so that uid 1000 inside the container is your own
user:

```
podman run --userns=keep-id -v ${PWD}:/src/:z -it docker.io/zxjogv/rage1-z88dk:0.7.0-build /bin/bash
```

(the `:z` is needed on systems with SELinux, such as Fedora).  On Linux the
native install below is also easy.

## Option B: native install

### Install Z88DK

RAGE1 needs Z88DK 2.5, compiled with SDCC support (the C compiler that
RAGE1 uses).  Please follow the regular Z88DK installation instructions that
can be found [in this link](https://github.com/z88dk/z88dk/wiki/installation).

On Linux I recommend building it from source: it's just a matter of
installing the requirements listed there, then cloning the repo and issuing
the following commands (the Docker image builds it the same way):

```
git clone --recursive --branch v2.5 https://github.com/z88dk/z88dk.git
cd z88dk
export BUILD_SDCC=1
export BUILD_SDCC_HTTP=1
chmod 755 build.sh
./build.sh
```

After the build finishes, run this command inside the `z88dk` directory to
set up the environment for using Z88DK (yes, that's a dot at the beginning
of the line).  You need to do it in every new command terminal where you
build RAGE1 games:

```
. ./set_environment.sh
```

Once you have installed Z88DK, issue the `zcc` command with no arguments.  It
should complain with an error similar to the following:

```
zcc - Frontend for the z88dk Cross-C Compiler - v26997-37960a1a59-<date>

Usage: zcc +[target] {options} {files}

Options:
(...) (lots of options and lines)
```

The field after `Compiler -` has three parts: a build number (`v26997`),
the Z88DK commit (`37960a1a59` for Z88DK 2.5) and a date.  The commit is
the one that identifies your Z88DK version; the build number does not.
Each RAGE1 version lists the Z88DK commits that it is tested with in its
[`etc/z88dk-version`](../../etc/z88dk-version) file, and a game build
warns you if yours is not one of them.

At this point, Z88DK is installed and can be used.

### Install the other tools

The other tools and Perl modules that RAGE1 needs are listed in
[REQUIREMENTS.md](../REQUIREMENTS.md), with the commands to install them on
several Linux distributions.  `bas2tap` and `2cdt` are not usually packaged:
build them from their sources (links in REQUIREMENTS.md) and copy them to a
directory in your `PATH` (the Docker image copies them to Z88DK's `bin`
directory).

You also need `rsync`, which `make new-game` uses to create your game (see
[chapter 2](TUT020-SKELETON.md)).

## Make sure you can compile for ZX

After you have installed your Z88DK environment, we'll try to compile a
simple test program to ensure all the needed compilers and libraries are
also in place (they should be but who knows...)

Use a text editor (GEdit, Vim, Emacs, Notepad...), copy and paste the
following code:

```c
#include <stdio.h>

void main( void ) {
    puts( "Hello world!" );
}
```

Save it with name `test.c`, and then compile it with the following command.
It should compile and link without errors:

```bash
zcc +zx -vn -compiler=sdcc -clib=sdcc_iy test.c -o test -create-app
```

After this, a `test.tap` file should have been generated in the same folder
as the `test.c` file.  Run it in JNext as a 48K Spectrum:

```
jnext --machine 48k test.tap
```

(or `fuse test.tap` in FUSE) and you should get a text on the Spectrum
screen like the following one:

![TEST](img/010-test.png)

The previous command line includes the specific compiler and C library that
RAGE1 uses for the ZX Spectrum:

- `+zx` instructs the compiler to generate code for the ZX Spectrum

- `-compiler=sdcc` selects the SDCC C compiler (Z88DK comes with two
  compilers, SCCZ80 and SDCC; SDCC is a bit better and generates more
  optimized code)

- `-clib=sdcc_iy` selects the C library to be used with the compiler

- `-create-app` tells the compiler to generate a `.tap` file after a
  successful compilation, ready to run in any Spectrum emulator.

If everything works OK we can be reasonably sure that everything
Z88DK-related is in place.

## Make sure you can build a RAGE1 game

The last check builds a real RAGE1 game: `minimal`, the smallest of the test
games that come with RAGE1.  Get RAGE1 from GitHub (in the Docker container,
or in a directory of your choice for a native install), and build the game
from the RAGE1 directory:

```
git clone --recursive https://github.com/jorgegv/rage1.git
cd rage1
make build target_game=games/minimal
```

The build takes a couple of minutes, and it should end with these lines:

```
Building final TAP game-zx48.tap...
Checking all compiler sections in MMAP.INC...
Build completed SUCCESSFULLY
```

The game is the `game-zx48.tap` file in the `rage1` directory.  With a native
install, run it in JNext with:

```
make run
```

(`make run-fuse` runs it in FUSE instead).  With the Docker image, run
`jnext --machine 48k game-zx48.tap` in your own `rage1-games/rage1` directory,
outside the container.

The game starts at once, with no menu: a little man that you move with the
keys Q, A, O and P (Space shoots), a heart drawn on the screen, and your
lives at the bottom:

![The minimal game](img/010-minimal.png)

If you got here, your RAGE1 environment is ready, and you can jump to the
next tutorial chapter.
