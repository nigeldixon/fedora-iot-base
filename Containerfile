# Global build argument, available to all FROM instructions below.
# The base image is overridable so the same Containerfile works locally.
ARG BASE_IMAGE=quay.io/fedora/fedora-iot:45

# Allow build scripts to be referenced without being copied into the final image
FROM scratch AS ctx
COPY build_files /
COPY system_files /system_files

# Base Image
FROM ${BASE_IMAGE}

### MODIFICATIONS
## The build script installs the shared toolset, enables the common services,
## and copies system_files/ into / the image. See build_files/build.sh for details.

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/build.sh

### LINTING
## Verify final image and contents are correct.
RUN bootc container lint
