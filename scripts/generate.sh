#!/usr/bin/env bash
# The generator runs only on x86-64 Linux. Its SDK stays outside the consumer environment.
set -euo pipefail
rev=f6ce8390be4d82f588673d3a9d56d78b73cba75f
gen="$PWD/.deps/mojo-bindgen-$rev"
if [[ ! -d "$gen" ]]; then
    mkdir -p .deps
    curl -fsSL --retry 2 "https://codeload.github.com/MoSafi2/mojo_bindgen/tar.gz/$rev" -o .deps/generator.tar.gz
    echo "b9e52e25749e814ca15d890f1c6b09fdd0093024a40b321910fd58171bcc6104  .deps/generator.tar.gz" | sha256sum -c -
    tar xzf .deps/generator.tar.gz -C .deps
    mv ".deps/mojo_bindgen-$rev" "$gen"
fi
header=$PWD/rapidgzip_shim.h
output=$PWD/rapidgzip/raw.mojo
(cd "$gen" && pixi run --locked mojo-bindgen "$header" -o "$output")
# Remove machine-specific path emitted by the generator.
python3 - <<'PY'
from pathlib import Path
p = Path("rapidgzip/raw.mojo")
p.write_text(p.read_text().replace(str(Path("rapidgzip_shim.h").resolve()), "rapidgzip_shim.h"))
PY
