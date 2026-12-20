#!/usr/bin/env bash
set -euo pipefail
lib=${1:-$PWD/.deps}
pkg=${2:-$PWD}
ext=so
if [[ $(uname) == Darwin ]]; then ext=dylib; fi
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp tests/test_main.mojo tests/testdata/sample.gz "$tmp"
cd "$tmp"
mojo run -I "$pkg" -Xlinker "$lib/librapidgzip_shim.$ext" -Xlinker -rpath -Xlinker "$lib" test_main.mojo
