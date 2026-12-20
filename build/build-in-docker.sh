#!/bin/bash
# Runs build-librespot-armv6.sh inside a Debian container, so the build works the
# same on macOS or Linux, x86_64 or arm64, without installing Rust or zig locally.
# The toolchain and build cache live in Docker volumes (pi-amp-cargo, pi-amp-work),
# so later builds are much faster. Remove them with:
#   docker volume rm pi-amp-cargo pi-amp-work
set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
docker run --rm \
  -v "$REPO":/src \
  -v pi-amp-cargo:/root/.cargo -v pi-amp-rustup:/root/.rustup -v pi-amp-work:/work \
  -e WORK=/work \
  debian:trixie bash -c '
    set -e
    apt-get update -qq
    apt-get install -y -qq --no-install-recommends ca-certificates curl git python3 python3-pip gcc libc6-dev binutils pkg-config >/dev/null
    /src/build/build-librespot-armv6.sh'
