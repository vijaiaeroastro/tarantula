#!/bin/bash
# Build the Tarantula click. Run on arm64 Ubuntu 24.04 (an Ubuntu Touch 24.04 device in a chroot or container,
# an arm64 board or VM). Needs: apt access (installs the build dependencies), curl, click.
# usage: ./build.sh            → tarantula.fogos_<version>_arm64.click in this folder
set -eo pipefail
here=$(cd "$(dirname "$0")" && pwd); cd "$here"
[ "$(uname -m)" = aarch64 ] || { echo "build on arm64 (aarch64)"; exit 1; }
if ! dpkg -s qt6-webengine-dev libgstreamer1.0-dev cmake click >/dev/null 2>&1; then
    sudo apt-get install -y --no-install-recommends build-essential cmake pkgconf libgstreamer1.0-dev \
        qt6-base-dev qt6-declarative-dev qt6-webengine-dev qt6-webengine-dev-tools libgl-dev click curl
fi
# the QML runner (Qt 6 WebEngine host), public build: no process launcher
cmake -S runner -B build -DCMAKE_BUILD_TYPE=Release -DFOGOS_PUBLIC=ON >/dev/null
make -C build -j"$(nproc)"
mkdir -p bin && strip -o bin/fogos-qml6 build/fogos-qml6
# EasyList / EasyPrivacy for the first start (the app refreshes its own copy weekly)
for l in easylist easyprivacy; do
    curl -fsSL --max-time 120 -o "assets/filters/$l.txt" "https://easylist.to/easylist/$l.txt"
done
rm -f ./*.click
stage=$(mktemp -d); trap 'rm -rf "$stage"' EXIT
tar --exclude-from=.clickignore --exclude=./build --exclude=./runner --exclude=.git -cf - . | tar -C "$stage" -xf -
click build "$stage"          # writes the .click into the current folder
ls -l ./*.click
