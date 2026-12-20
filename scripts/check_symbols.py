"""Check the actual shared library against the public ABI on each platform."""

import json
from pathlib import Path
import subprocess
import sys

library = Path(sys.argv[1])
expected = {"rg_" + name for name in json.loads(Path("api/bindings.json").read_text())}
flags = ["-gU"] if sys.platform == "darwin" else ["-D", "--defined-only"]
exports = subprocess.check_output(["nm", *flags, library], text=True)
symbols = {
    line.split()[-1].removeprefix("_") for line in exports.splitlines() if line.strip()
}
actual = {name for name in symbols if name.startswith("rg_")}
if actual != expected:
    raise SystemExit(f"Unexpected or missing ABI symbols: {actual ^ expected}")
if sys.platform == "linux":
    imports = subprocess.check_output(
        ["nm", "-D", "--undefined-only", library], text=True
    )
    if any(" inflate" in line for line in imports.splitlines()):
        raise SystemExit(
            "Linux shim must use a private zlib to avoid LLVM symbol collisions"
        )
print(f"Verified {len(expected)} exported functions in {library.name}")
