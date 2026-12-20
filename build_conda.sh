#!/usr/bin/env bash
set -euo pipefail
cd "$SRC_DIR"
export CXXFLAGS="${CXXFLAGS:-} -I$PREFIX/include"
export LDFLAGS="-L$PREFIX/lib ${LDFLAGS:-}"
bash scripts/native.sh upstream/librapidarchive/src "$PREFIX/lib"
mkdir -p "$PREFIX/lib/mojo" "$PREFIX/include"
mojo precompile rapidgzip -o "$PREFIX/lib/mojo/rapidgzip.mojoc"
cp rapidgzip_shim.h "$PREFIX/include/"
