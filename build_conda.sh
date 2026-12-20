#!/usr/bin/env bash
set -euo pipefail
cd "$SRC_DIR"
export CXXFLAGS="${CXXFLAGS:-} -I$PREFIX/include"
export LDFLAGS="-L$PREFIX/lib ${LDFLAGS:-}"
bash scripts/native.sh upstream/librapidarchive/src "$PREFIX/lib"
# .mojoc files require the exact compiler that produced them.
mkdir -p "$PREFIX/lib/mojo/rapidgzip" "$PREFIX/include"
cp rapidgzip/*.mojo "$PREFIX/lib/mojo/rapidgzip/"
cp rapidgzip_shim.h "$PREFIX/include/"
