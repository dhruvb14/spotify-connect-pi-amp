#!/bin/bash
# Builds librespot 0.8.0 for ARMv6 (Raspberry Pi 1 / Zero v1) from source and puts
# the binary at pi-amp-spotify/librespot, ready for ./package.sh. Applies the
# patches in build/patches/ (a local control socket for the volume knob).
#
# Runs on Linux (x86_64 or arm64; Debian/Ubuntu tested). On a Mac, or to avoid
# installing toolchains, use build/build-in-docker.sh, which runs this script in
# a Debian container. Takes roughly 5-30 minutes depending on the machine.
#
# Needs: curl, git, python3 + pip, gcc (for host build scripts), binutils (readelf).
# Installs (user-level): rustup + the arm-unknown-linux-gnueabihf target, and
# ziglang + cargo-zigbuild from pip.
#
# No compiled binaries are kept in the repository; this script is how you get one.
set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
WORK="${WORK:-$REPO/build/work}"
LIBRESPOT_REF="${LIBRESPOT_REF:-v0.8.0}"
mkdir -p "$WORK"; cd "$WORK"

echo "=== 1. Toolchain ==="
command -v rustup >/dev/null || curl -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal
. "$HOME/.cargo/env"
rustup target add arm-unknown-linux-gnueabihf
python3 -m pip install --quiet --break-system-packages ziglang cargo-zigbuild 2>/dev/null \
  || python3 -m pip install --quiet ziglang cargo-zigbuild
export PATH="$HOME/.local/bin:$PATH"
echo "rustc $(rustc --version | cut -d" " -f2), zig $(python3 -m ziglang version), cargo-zigbuild $(python3 -m pip show cargo-zigbuild 2>/dev/null | sed -n "s/^Version: //p")"

echo "=== 2. Source ($LIBRESPOT_REF) ==="
[ -d librespot ] || git clone --depth 1 --branch "$LIBRESPOT_REF" https://github.com/librespot-org/librespot.git
# Our small patches (build/patches/*.patch), applied to a clean checkout each run:
#   0001-control-socket: lets the volume knob drive the Spotify Connect volume.
(cd librespot && git checkout -q -- . && for p in "$REPO"/build/patches/*.patch; do echo "patch: $(basename "$p")"; git apply "$p"; done && cargo fetch)

echo "=== 3. Link-only ALSA stub with correct symbol versions ==="
# Cross-linking needs an ARM libasound. We generate an empty function for every snd_*
# call in the alsa-sys crate and give each the same default symbol version as the real
# library (from build/alsa-symbol-versions.txt). The binary then records the right
# versions and binds to the modern ALSA calls at runtime on the Pi. Without versions,
# 8 hw_params calls bind to legacy ALSA_0.9 variants and playback is silent (see
# pi-amp-spotify/alsa-versionfix.c for the runtime workaround used before this fix).
ALSA_SYS=$(ls -d "$HOME"/.cargo/registry/src/*/alsa-sys-* | sort -V | tail -1)
rm -rf stub && mkdir -p stub/pc
python3 - "$ALSA_SYS/src/generated.rs" "$REPO/build/alsa-symbol-versions.txt" <<'PY'
import re, sys, collections
names = sorted(set(re.findall(r"pub fn (snd_\w+)\s*\(", open(sys.argv[1]).read())))
ver = {}
for line in open(sys.argv[2]):
    parts = line.split()
    if line.startswith("#") or len(parts) != 2:
        continue
    sym, v = parts
    ver[sym] = v
nodes = collections.OrderedDict()
order = sorted(set(ver.values()) | {"ALSA_0.9"},
               key=lambda v: [int(x) if x.isdigit() else x for x in re.split(r"[._]|rc", v.replace("ALSA_", ""))])
for v in order:
    nodes[v] = []
missing = 0
for n in names:
    v = ver.get(n)
    if v is None:
        missing += 1
        v = "ALSA_0.9"          # not in the runtime library; never referenced by librespot
    nodes[v].append(n)
with open("stub/stub.c", "w") as f:
    f.write("".join(f"void {n}(void){{}}\n" for n in names))
with open("stub/libasound.map", "w") as f:
    prev = None
    for v, syms in nodes.items():
        body = "".join(f"  {s};\n" for s in syms)
        local = "  local: *;\n" if prev is None else ""
        f.write(f"{v} {{\n global:\n{body}{local}}}{' ' + prev if prev else ''};\n")
        prev = v
print(f"{len(names)} ALSA functions stubbed, {missing} not in the version map (assigned ALSA_0.9)")
PY
python3 -m ziglang cc -target arm-linux-gnueabihf.2.31 -mcpu=arm1176jzf_s \
  -shared -fPIC -Wl,-soname,libasound.so.2 -Wl,--version-script=stub/libasound.map \
  -o stub/libasound.so stub/stub.c
cat > stub/pc/alsa.pc <<PC
Name: alsa
Description: link-only stub
Version: 1.2.14
Libs: -L$WORK/stub -lasound
Cflags:
PC

echo "=== 4. Build ==="
# zig builds the C runtime for the ARM1176 itself; a plain armhf cross-gcc links
# ARMv7 crt/libgcc objects that crash a Pi 1 with "Illegal instruction".
cd librespot
export PKG_CONFIG_ALLOW_CROSS=1 PKG_CONFIG_PATH="$WORK/stub/pc" PKG_CONFIG_SYSROOT_DIR=/
export CFLAGS_arm_unknown_linux_gnueabihf="-mcpu=arm1176jzf_s"
export RUSTFLAGS="-C target-cpu=arm1176jzf-s -C link-arg=-mcpu=arm1176jzf_s"
cargo zigbuild --release --target arm-unknown-linux-gnueabihf.2.31 \
  --no-default-features --features "rustls-tls-webpki-roots,alsa-backend,with-libmdns"
BIN="$WORK/librespot/target/arm-unknown-linux-gnueabihf/release/librespot"

echo "=== 5. Verify ==="
# Read readelf output once: "readelf | grep -q" can fail under pipefail when grep
# exits early and readelf gets SIGPIPE, even though the match was found.
ATTRS=$(readelf -A "$BIN"); VERS=$(readelf -V "$BIN")
grep -E "CPU_arch:|THUMB_ISA|FP_arch" <<<"$ATTRS" || true
grep -q "Tag_CPU_arch: v6" <<<"$ATTRS" || { echo "FAIL: not an ARMv6 binary"; exit 1; }
echo "Libraries:"; readelf -d "$BIN" | grep NEEDED
echo "Newest glibc symbol (must be <= the Pi's glibc): $(grep -o 'GLIBC_[0-9.]*' <<<"$VERS" | sort -uV | tail -1)"
echo "ALSA symbol versions recorded:"; grep -o 'ALSA_[0-9a-z.]*' <<<"$VERS" | sort -u | tr '\n' ' '; echo
grep -q 'ALSA_0.9.0rc4' <<<"$VERS" \
  || { echo "FAIL: binary has no ALSA_0.9.0rc4 version need; it would play silently"; exit 1; }

install -m 755 "$BIN" "$REPO/pi-amp-spotify/librespot"
echo "sha256: $(sha256sum "$REPO/pi-amp-spotify/librespot" | cut -d' ' -f1)"
echo "Done: pi-amp-spotify/librespot (not tracked by git). Next: ./package.sh"
