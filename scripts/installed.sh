#!/usr/bin/env bash
# Resolve the local artifact and its runtime dependencies in a fresh prefix.
set -euo pipefail
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/pixi.toml" <<TOML
[workspace]
name = "installed-check"
channels = ["https://conda.modular.com/max", "conda-forge"]
platforms = ["$1"]
[dependencies]
rapidgzip-mojo = { url = "file://$PWD/$2", sha256 = "$(shasum -a 256 "$2" | cut -d" " -f1)" }
TOML
pixi install --manifest-path "$tmp/pixi.toml"
prefix="$tmp/.pixi/envs/default"
# Ensure imports use the consumer compiler, even when it differs from CI.
test -f "$prefix/lib/mojo/rapidgzip/__init__.mojo"
test -f "$prefix/lib/mojo/rapidgzip/raw.mojo"
test ! -e "$prefix/lib/mojo/rapidgzip.mojoc"
ext=so
if [[ $(uname) == Darwin ]]; then ext=dylib; fi
python3 scripts/check_symbols.py "$prefix/lib/librapidgzip_shim.$ext"
pixi run --manifest-path "$tmp/pixi.toml" bash "$PWD/scripts/test.sh" "$prefix/lib" "$prefix/lib/mojo"
