# syntax=docker/dockerfile:1.7

# ggg - guile glyph generator
#
# SPDX-License-Identifier: MIT
# Copyright © Josep Bigorra <jjbigorra@gmail.com>

# The program as a self-contained image: the Scheme modules byte-compiled into
# the image's own Guile, the bash launcher and the resources it resolves beside
# its prefix, on Alpine Linux.  Nothing in the image comes from a Guix store or
# from the host it is built on, so neither building nor running it needs Guix.
#
# ggg has no dependency of its own to fetch: every module it loads is either
# part of Guile or one of the files under `src/ggg', which is what makes this
# image two apk calls and a `guild compile' loop.  The launcher in
# `scripts/ggg' resolves its load path, help text, logo and logo library
# relative to the prefix it is installed in -- `/usr/bin/ggg' reads
# `/usr/share/guile/site/3.0', `/usr/lib/guile/3.0/site-ccache' and
# `/usr/share/ggg/resources' -- which is the layout below.
#
# The image is the command line and the badge server: the entry point is `ggg'
# itself, so arguments go straight to it and the working directory is the one
# the container is started in, where a glyph file and its destination are
# mounted.
#
#   podman build -t localhost/ggg:latest .
#   maak container-build
#
# Both do the same thing; `maak container-build' also tags the image with the
# version the checkout would be released as.

FROM alpine:3.25 AS builder

ARG VERSION=dev
ARG GGG_COMMIT=unknown

ENV LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    GUILE_SITE=/usr/share/guile/site/3.0 \
    GUILE_CCACHE=/usr/lib/guile/3.0/site-ccache

WORKDIR /src

# Guile alone compiles Guile: `guild' ships in the interpreter's own package,
# and the modules are compiled against nothing but the standard library.
RUN apk add --no-cache guile

COPY src/ggg/ /src/src/ggg/

# Alpine keeps third-party modules in the site directory below, and looks for
# their compiled copies in the site-ccache directory beside the interpreter's
# own `ccache', which is where `%load-compiled-path' already points.
RUN set -eu; \
    install -d "$GUILE_SITE/ggg" "$GUILE_CCACHE/ggg"; \
    cp src/ggg/*.scm "$GUILE_SITE/ggg/"; \
    for file in "$GUILE_SITE"/ggg/*.scm; do \
      name=$(basename "$file" .scm); \
      guild compile -L "$GUILE_SITE" -o "$GUILE_CCACHE/ggg/$name.go" "$file"; \
    done

# ----------------------------------------------------------------------
# Runtime
# ----------------------------------------------------------------------

FROM alpine:3.25 AS runtime

ARG VERSION=dev
ARG GGG_COMMIT=unknown

ENV LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    HOME=/tmp \
    GGG_COMMIT=${GGG_COMMIT}

LABEL org.opencontainers.image.title="ggg" \
      org.opencontainers.image.description="SVG badge and glyph generator written in Guile Scheme" \
      org.opencontainers.image.url="https://github.com/jjba23/ggg" \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.version="${VERSION}"

# What the launcher and the program shell out to: bash runs `scripts/ggg',
# coreutils answers `dirname', `readlink -f' and `realpath' for it,
# util-linux-misc its `getopt'; guile is the program.  ImageMagick renders
# `-c' / `--convert' to PNG, and it needs librsvg among its dependencies for
# its SVG delegate to read the file ggg writes -- and a font, which is
# `font-dejavu': a badge names `DejaVu Sans' first among the families it asks
# for, and without a font installed the renderer draws a box where every
# letter should be.  Inkscape, the renderer ggg falls back to when ImageMagick
# cannot read SVG, is not in the image: at hundreds of megabytes it buys a
# fallback the delegate already covers.
# shortcut: no Inkscape fallback, install it here if a badge ever renders in
# ImageMagick but not through librsvg.
RUN apk add --no-cache \
      guile bash coreutils util-linux-misc \
      imagemagick librsvg font-dejavu

COPY --from=builder /usr/share/guile/site/3.0/ggg /usr/share/guile/site/3.0/ggg
COPY --from=builder /usr/lib/guile/3.0/site-ccache/ggg /usr/lib/guile/3.0/site-ccache/ggg

COPY scripts/ggg /usr/bin/ggg
COPY resources/help.txt /usr/share/ggg/resources/help.txt
COPY logo.svg /usr/share/ggg/resources/logo.svg
COPY resources/logos/ /usr/share/ggg/resources/logos/

RUN chmod 0755 /usr/bin/ggg

WORKDIR /work

ENTRYPOINT ["ggg"]
