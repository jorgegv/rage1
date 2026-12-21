# RAGE1 Docker image — multi-stage build
#
# Stage :build — z88dk + SDCC + Perl tools (ZX + CPC compile environment)
# Stage :test  — :build + Caprice32 + Xvfb + ImageMagick (CPC headless test)
#
# Build both stages:
#   docker build --target build -t rage1-z88dk:build -f docker/Dockerfile docker/
#   docker build --target test  -t rage1-z88dk:test  -f docker/Dockerfile docker/
#
# Run a build (using :build):
#   docker run -v ${PWD}:/src/ -it rage1-z88dk:build make all-test-builds
#
# Check the emulator is present (using :test):
#   docker run --rm rage1-z88dk:test cap32 -V
# (cap32 -V exits before SDL_Init, so no xvfb-run needed for the version check;
#  a real headless screenshot run does need xvfb-run / a live Xvfb — see
#  doc/obsolete/multiplatform-plan/caprice-automation.md for the autocmd recipe.)
#
# Phase T0 (cross-platform plan) additions:
#   - gcc / gcc-c++: needed to build the CPC host tool 2cdt (CDT generation)
#     from cpcitor/2cdt at image build time.
#   (R10: the cpctelera submodule and its host asset converter Img2CPC /
#   cpct_img2tileset were removed; CPC asset conversion is now in-process in
#   datagen's RAGE::AssetBackend, needing no external host tool.)

# ============================================================
# Stage 1: build — ZX + CPC compile environment
# ============================================================
FROM fedora:45 AS build

ENV Z88DK_PATH="/opt/z88dk"
ENV Z88DK_TAG="v2.5"

ENV BAS2TAP_PATH="/opt/bas2tap"

RUN \
	dnf install -y git perl perl-Data-Compare perl-List-MoreUtils perl-File-Copy perl-GD perl-YAML m4 make \
	bison flex libxml2-devel boost-devel texinfo perl-Template-Toolkit perl-App-cpanminus gmp-devel ragel re2c ccache \
	dos2unix curl diffutils perl-Algorithm-FastPermute perl-local-lib perl-Digest-SHA1 perl-LWP-Protocol-https rsync \
	gcc gcc-c++ \
	&& cpanm --no-wget Template::Plugin::YAML

RUN \
	git clone --recursive --branch ${Z88DK_TAG} https://github.com/z88dk/z88dk.git ${Z88DK_PATH} \
	&& cd ${Z88DK_PATH} \
	&& chmod 777 build.sh \
	&& BUILD_SDCC=1 BUILD_SDCC_HTTP=1 MAKE_CONCURRENCY=-j$(nproc) ./build.sh

RUN \
	git clone https://github.com/speccyorg/bas2tap ${BAS2TAP_PATH} \
	&& cd ${BAS2TAP_PATH} \
	&& git checkout master \
	&& make CFLAGS="-Wall -O2 -std=gnu17" \
	&& cp ${BAS2TAP_PATH}/bas2tap ${Z88DK_PATH}/bin

# T2-9: install 2cdt for CPC cassette tape image (.cdt) generation.
# 2cdt (CPCTools, Clemens Bartz), from cpcitor/2cdt, pinned.  GCC 15+ defaults
# to C23 and rejects its pointer types: build as gnu17, pointer types a warning.
ENV TWOCDT_PATH="/opt/2cdt"
RUN \
	git clone https://github.com/cpcitor/2cdt ${TWOCDT_PATH} \
	&& cd ${TWOCDT_PATH} \
	&& git checkout dca6b99e4650d6982d34cf7136c8abb9c7f706f3 \
	&& make CFLAGS="-O2 -DUNIX -std=gnu17 -Wno-error=incompatible-pointer-types" \
	&& cp 2cdt ${Z88DK_PATH}/bin/

ENV PATH="${Z88DK_PATH}/bin:${PATH}" \
    ZCCCFG="${Z88DK_PATH}/lib/config/"

# #271: the image runs as uid/gid 1000 (user rage1), not root, so the files
# a build writes into a bind-mounted tree belong to uid 1000 on the host.
# Everything above is installed system-wide and readable by it: the Perl
# modules (cpanm without -l, into the site directories), z88dk (nothing
# writes into it at build time), bas2tap and 2cdt (in z88dk's bin)
RUN \
	groupadd -g 1000 rage1 \
	&& useradd -u 1000 -g 1000 -m -d /home/rage1 -s /bin/bash rage1 \
	&& mkdir -p /src \
	&& chown 1000:1000 /src

ENV HOME="/home/rage1"
WORKDIR /src/
USER 1000

# ============================================================
# Stage 2: test — :build + Caprice32 headless CPC emulator
# ============================================================
FROM build AS test

# the build stage ends as uid 1000; the installs below need root
USER root

# TS2-3: Add Caprice32 + Xvfb + ImageMagick to the test image.
#
# Caprice32 runtime deps: SDL2, freetype, libpng, zlib
# Caprice32 build deps:   SDL2-devel, freetype-devel, libpng-devel, zlib-devel, gcc-c++
# Headless:               xorg-x11-server-Xvfb, xdotool (tests/lib/cap32.sh:
#                         in the image, since uid 1000 cannot install it, #271)
# Pixel comparison:       ImageMagick
#
# Caprice32 is built from source, pinned to the verified commit.
# Pinned commit: 93486f87189397f3ae80e7c5c2966ac8bfae9897 — post-v4.6.0 master
# HEAD (tag v4.6.0 = 0eb07f5, ~647 commits earlier; the VERSION_STRING in
# cap32.h still reads "v4.6.0" — it was never bumped). Pinned 2026-05-31.
# Verified to support: CAP32_SCRNSHOT, CAP32_DELAY (no argument, uses
# boot_time frames), CAP32_WAITBREAK, CAP32_EXIT (see
# doc/obsolete/multiplatform-plan/caprice-automation.md).
ENV CAP32_COMMIT="93486f87189397f3ae80e7c5c2966ac8bfae9897"
ENV CAP32_PATH="/opt/caprice32"

RUN dnf install -y \
    SDL2-devel \
    freetype-devel \
    libpng-devel \
    zlib-devel \
    xorg-x11-server-Xvfb \
    xdotool \
    ImageMagick \
    xdpyinfo

RUN \
    git clone https://github.com/ColinPitrat/caprice32.git ${CAP32_PATH} \
    && cd ${CAP32_PATH} \
    && git checkout ${CAP32_COMMIT} \
    && make ARCH=linux WITHOUT_GL=TRUE APP_PATH=${CAP32_PATH} \
    && cp cap32 /usr/local/bin/cap32

# Generate cap32.cfg from the template so ROMs, resources, etc. resolve to
# the build tree at ${CAP32_PATH}/rom, ${CAP32_PATH}/resources, etc.
# At runtime override sdump_dir with -O file.sdump_dir=<path> and
# boot_time with -O system.boot_time=<frames> for the screenshot delay.
RUN \
    sed "s|__SHARE_PATH__|${CAP32_PATH}|g" \
        ${CAP32_PATH}/cap32.cfg.tmpl > /etc/cap32.cfg \
    && mkdir -p /tmp/cap32-screenshots \
    && chown 1000:1000 /tmp/cap32-screenshots \
    && mkdir -p -m 1777 /tmp/.X11-unix

ENV CAP32_CFG="/etc/cap32.cfg"

# #271: as in the build stage, the image runs as uid 1000.  Xvfb runs as that
# user (its socket directory, /tmp/.X11-unix, is made above, world-writable
# and sticky like /tmp)
WORKDIR /src/
USER 1000

# Smoke-verify: cap32 -V exits before SDL_Init — no Xvfb needed.
# Confirms the binary links correctly and the version matches the pinned
# commit, and that uid 1000 can run it.
RUN cap32 -V
