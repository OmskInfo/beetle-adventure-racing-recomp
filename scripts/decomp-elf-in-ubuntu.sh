#!/usr/bin/env bash
# Build the decomp's recomp ELF (lib/bar-decomp -> elf/recomp.elf) on Ubuntu 24.04.
#
# Runs inside the Docker container started by scripts/macos-build-elf.sh, or directly on an
# Ubuntu 24.04 machine. The decomp supports only Ubuntu 22.04+ (see lib/bar-decomp/README.md): its
# Makefile uses GNU sed/sha1sum, a Linux MIPS binutils and Linux builds of its own tools.
#
# Expects lib/bar-decomp/baserom.us.z64 to be in place already (macos-build-elf.sh copies it there).
# Everything it builds stays in lib/bar-decomp/ and elf/, both git-ignored.
set -euo pipefail
cd "$(dirname "$0")/.."
REPO="$PWD"

if [ "$(id -u)" = 0 ] && command -v apt-get >/dev/null 2>&1; then
    echo ">> Installing the decomp's build dependencies..."
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -qq
    apt-get install -y -qq build-essential binutils-mips-linux-gnu python3 python3-pip python3-venv \
        python3-dev ninja-build libcjson-dev libzstd-dev binutils-dev libpng-dev zlib1g-dev \
        git curl pkg-config >/dev/null
fi

# The venv lives outside the shared folder: a Linux venv inside the Mac's checkout would be
# useless there, and the decomp's Makefile only needs `python3` and `mapfile_parser` on PATH.
VENV="${BAR_DECOMP_VENV:-/opt/bar-decomp-venv}"
if [ ! -x "$VENV/bin/python3" ]; then
    python3 -m venv "$VENV"
fi
# shellcheck disable=SC1091
source "$VENV/bin/activate"

cd "$REPO/lib/bar-decomp"
if [ ! -f baserom.us.z64 ]; then
    echo "!! lib/bar-decomp/baserom.us.z64 is missing. Run scripts/macos-build-elf.sh with your ROM." >&2
    exit 1
fi

# Restore the IDO compiler files the vendored copy lacks. lib/bar-decomp's own .gitignore excludes
# every `bin/` folder and this repo's excludes `*.o`, so when the decomp was copied in, IDO's
# usr/bin/cc (and strip, crt1.o, libC.so.1, ...) were left behind and `make dependencies` failed with
# "No rule to make target 'build/5.3/cc.c'". The rest of tools/ido-static-recomp is byte-identical
# to the commit the decomp pins, so take only the missing files from that commit. Nothing that is
# already present is overwritten.
IDO_DIR="tools/ido-static-recomp"
IDO_COMMIT="d5aec59932034b8a20f23f471297a55c45dcbc45"
if [ ! -f "$IDO_DIR/ido/5.3/usr/bin/cc" ] || [ ! -f "$IDO_DIR/ido/7.1/usr/bin/cc" ]; then
    echo ">> Fetching the IDO files missing from the vendored decomp (ido-static-recomp @ ${IDO_COMMIT:0:7})..."
    IDO_TMP="$(mktemp -d)"
    git -C "$IDO_TMP" init -q
    git -C "$IDO_TMP" fetch -q --depth 1 https://github.com/decompals/ido-static-recomp.git "$IDO_COMMIT"
    git -C "$IDO_TMP" checkout -q FETCH_HEAD
    cp -Rn "$IDO_TMP/ido/." "$IDO_DIR/ido/"
    rm -rf "$IDO_TMP"
fi

JOBS="${BAR_JOBS:-$(nproc)}"
echo ">> Building the decomp's tools and Python dependencies..."
make dependencies
echo ">> Splitting the ROM (one-time, takes a few minutes)..."
make extract
echo ">> Building the recomp ELF..."
make -j"$JOBS" recomp

mkdir -p "$REPO/elf"
cp build/recomp.elf "$REPO/elf/recomp.elf"
echo ">> Done: elf/recomp.elf ($(wc -c < "$REPO/elf/recomp.elf") bytes)"
