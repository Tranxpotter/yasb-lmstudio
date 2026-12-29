#!/bin/bash
# Build the Wine test-bed shims into test/bin and install pdh.dll into the Wine prefix.
set -e
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
mkdir -p test/bin

x86_64-w64-mingw32-gcc -O2 -o test/bin/lms.exe test/fake_lms.c -lwinhttp
x86_64-w64-mingw32-gcc -O2 -o test/bin/curl.exe test/fake_curl.c -lwinhttp
x86_64-w64-mingw32-gcc -O2 -shared -o test/bin/pdh.dll test/wine-shims/pdh.c

PREFIX="${WINEPREFIX:-$HOME/.wine}"
for dir in "$PREFIX/drive_c/Python315" "$PREFIX/drive_c/windows/system32"; do
    cp test/bin/pdh.dll "$dir/pdh.dll"
done
echo "shims installed"
