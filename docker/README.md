# Z88DK Docker image with RAGE1 tools

Files in this directory are used for generating and publishing a specialized
Docker image which contains the current Z88DK version and additional tools
needed for compiling games using RAGE1.

The image is versioned with RAGE1: each RAGE1 version has its own pair of
tags, built from that version's `docker/Dockerfile` by the
`build-z88dk-docker` workflow, which runs only by hand with the version as
its input:

* `zxjogv/rage1-z88dk:<version>-build`: Z88DK and the build tools, enough
  to compile RAGE1 games.
* `zxjogv/rage1-z88dk:<version>-test`: the `-build` image plus the
  emulator and the tools the tests need.

For example, `zxjogv/rage1-z88dk:0.7.0-build` for RAGE1 0.7.0.  A version
that does not change this directory has no images of its own: RAGE1 0.7.1
and 0.7.2 use those of 0.7.0.

The image runs as user `rage1`, uid 1000 and gid 1000, not as root: the
files a build writes into the mounted directory belong to uid 1000 on the
host, and that directory must be writable by uid 1000.  With rootless
podman, add `--userns=keep-id` so that uid 1000 inside the container is
your own user (when your uid is 1000).

Usage:

Move to the directory above your game (where RAGE1 and your game repo exist)
and run:

```
docker run -v ${PWD}:/src/ -it zxjogv/rage1-z88dk:<version>-build /bin/bash
```

From this point you are inside the container and you'll see your game
and the RAGE1 directories. You can now move into RAGE1 directory and issue a
`make build target_game=../your_game` to build your game as usual.
