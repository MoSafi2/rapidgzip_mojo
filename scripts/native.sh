#!/usr/bin/env bash
set -euo pipefail
src=${1:-.deps/librapidarchive-25b1d9b6dc2d69f1d9805ce8d6708e592ea6fb4e/src}
out=${2:-.deps}
flags=(-shared)
# LLVM in Mojo exports only part of zlib. Bind all Linux calls to one private copy.
zlib=(-Wl,--exclude-libs,libz.a -Wl,-Bstatic -lz -Wl,-Bdynamic)
ext=so
if [[ $(uname) == Darwin ]]; then
    ext=dylib
    zlib=(-lz)
    flags=(-dynamiclib -Wl,-install_name,@rpath/librapidgzip_shim.dylib)
fi
if "${CXX:-c++}" --version | grep -qi clang; then
    flags+=(-fconstexpr-steps=134217728)
else
    flags+=(-fconstexpr-ops-limit=134217728)
fi
mkdir -p "$out"
"${CXX:-c++}" ${CXXFLAGS:--O2} -std=c++17 -fPIC -pthread "${flags[@]}" \
    -I"$src" -I"$src/core" -I"$src/rapidgzip" -I"$src/huffman" -I"$src/indexed_bzip2" \
    rapidgzip_shim.cpp ${LDFLAGS:-} "${zlib[@]}" -o "$out/librapidgzip_shim.$ext"
