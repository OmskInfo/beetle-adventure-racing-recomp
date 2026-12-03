#!/usr/bin/env bash
# macOS: build elf/recomp.elf from your ROM inside an Ubuntu 24.04 Docker container.
#
#   scripts/macos-build-elf.sh /path/to/your/rom.z64
#
# The decomp (lib/bar-decomp) builds only on Ubuntu 22.04+, so this runs its build in a container
# with this checkout mounted at /work. The ROM, the decomp's build output and the ELF stay in this
# folder on your Mac (all git-ignored). Needs Docker Desktop running. See docs/BUILD_MACOS.md, step 4.
set -euo pipefail
cd "$(dirname "$0")/.."

ROM="${1:-}"
EXPECTED_SHA1="e5ab4d226c08d22f68a2edcc48870203e67454b8"

if [ -z "$ROM" ] || [ ! -f "$ROM" ]; then
    echo "usage: scripts/macos-build-elf.sh /path/to/your/rom.z64" >&2
    exit 2
fi
if ! command -v docker >/dev/null 2>&1; then
    echo "!! docker not found. Install Docker Desktop, start it, and open a new Terminal window." >&2
    exit 1
fi
if ! docker info >/dev/null 2>&1; then
    echo "!! Docker is installed but not running. Start Docker Desktop and wait until it is ready." >&2
    exit 1
fi

SHA1="$(shasum -a 1 "$ROM" | cut -d' ' -f1)"
if [ "$SHA1" != "$EXPECTED_SHA1" ]; then
    echo "!! That ROM's SHA-1 is $SHA1, not the USA ROM's $EXPECTED_SHA1." >&2
    echo "   A byte-swapped .v64/.n64 dump can be converted first with:" >&2
    echo "     dd conv=swab if=yourrom.v64 of=rom.z64" >&2
    exit 1
fi
cp "$ROM" lib/bar-decomp/baserom.us.z64
echo ">> ROM verified and copied to lib/bar-decomp/baserom.us.z64"

echo ">> Starting Ubuntu 24.04 (the first run downloads it and installs packages)..."
docker run --rm --platform linux/amd64 \
    -v "$PWD":/work \
    -e BAR_JOBS="${BAR_JOBS:-4}" \
    ubuntu:24.04 \
    bash /work/scripts/decomp-elf-in-ubuntu.sh

echo ">> Next: ./N64Recomp beetle-adventure-racing-recomp.toml   (docs/BUILD_MACOS.md, step 5)"
