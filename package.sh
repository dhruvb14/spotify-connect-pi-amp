#!/bin/bash
# Bundles pi-amp-spotify/ (scripts + the librespot binary you built) into
# dist/pi-amp-spotify.tar.gz for copying to the Pi. The tarball is not tracked by git.
set -euo pipefail
cd "$(dirname "$0")"
if [ ! -x pi-amp-spotify/librespot ]; then
  echo "pi-amp-spotify/librespot is missing. Build it first:"
  echo "  ./build/build-in-docker.sh      (macOS or Linux, needs Docker)"
  echo "  ./build/build-librespot-armv6.sh (Linux, installs Rust + zig)"
  exit 1
fi
mkdir -p dist
# COPYFILE_DISABLE / --no-xattrs keep macOS metadata out of the archive.
COPYFILE_DISABLE=1 tar $(tar --version | grep -q bsdtar && echo --no-xattrs --no-mac-metadata) \
  --exclude='__pycache__' --exclude='.DS_Store' \
  -czf dist/pi-amp-spotify.tar.gz pi-amp-spotify
echo "Built dist/pi-amp-spotify.tar.gz:"
tar tzf dist/pi-amp-spotify.tar.gz | sed 's/^/  /'
echo
echo "Install:  scp dist/pi-amp-spotify.tar.gz pi@<pi-ip>:~"
echo "          ssh -t pi@<pi-ip> 'tar xzf pi-amp-spotify.tar.gz && cd pi-amp-spotify && ./install.sh && sudo reboot'"
