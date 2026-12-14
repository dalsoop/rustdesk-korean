# Crosswall Support build images (README.md in this directory). One target per build stage, each an
# Ubuntu release pinned by the digest of its linux/amd64 image, with the stage's packages from the
# Ubuntu archive snapshot pinned in stage.sh. Build context: this directory.
FROM docker.io/library/ubuntu@sha256:b682e31336cc8e0a73ed91ab32b7a95e32591c5ff09994490a20accf9b3600f9 AS deps
COPY stage.sh /opt/crosswall-recipe/stage.sh
RUN bash /opt/crosswall-recipe/stage.sh apt deps

FROM docker.io/library/ubuntu@sha256:77eb101c607d6e3d4f5ad0c8a02c2136c689b98aba1f359e6502ba517e5c57ec AS bridge
COPY stage.sh /opt/crosswall-recipe/stage.sh
RUN bash /opt/crosswall-recipe/stage.sh apt bridge

FROM docker.io/library/ubuntu@sha256:dca176c9663a7ba4c1f0e710986f5a25e672842963d95b960191e2d9f7185ebe AS package
COPY stage.sh /opt/crosswall-recipe/stage.sh
RUN bash /opt/crosswall-recipe/stage.sh apt package
