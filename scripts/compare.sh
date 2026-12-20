#!/usr/bin/env bash
set -euo pipefail
src=.deps/librapidarchive-25b1d9b6dc2d69f1d9805ce8d6708e592ea6fb4e/src
ext=so
if [[ $(uname) == Darwin ]]; then ext=dylib; fi
lib="$PWD/.deps/librapidgzip_shim.$ext"
python3 scripts/check_symbols.py "$lib"
cc -std=c11 -I. tests/client.c "$lib" -Wl,-rpath,"$PWD/.deps" -o .deps/client
mojo build -I . -Xlinker "$lib" -Xlinker -rpath -Xlinker "$PWD/.deps" tests/stream.mojo -o .deps/stream
if [[ "$src/rapidgzip/rapidgzip.hpp" -nt .deps/reference || "$0" -nt .deps/reference || ! -x .deps/reference || tests/reference.cpp -nt .deps/reference ]]; then
    steps=-fconstexpr-ops-limit=134217728
    if c++ --version | grep -qi clang; then steps=-fconstexpr-steps=134217728; fi
    c++ "$steps" -std=c++17 -O2 -pthread -I"$src" -I"$src/core" -I"$src/rapidgzip" -I"$src/huffman" -I"$src/indexed_bzip2" \
        tests/reference.cpp -lz -o .deps/reference
fi
python3 tests/compare.py
