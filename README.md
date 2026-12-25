# rapidgzip-mojo

Read gzip and BGZF files or compressed bytes with Mojo 1.3 or later and
[rapidgzip 0.17.0](https://github.com/mxmlnkn/rapidgzip/releases/tag/rapidgzip-v0.17.0).
The package ships a compiled C++17 shared library and Mojo source for the
generated bindings and high-level reader. Your installed Mojo compiler builds
the bindings on import. Targets are Linux x86-64, Linux ARM64 and Apple Silicon.

## Stream a file

```mojo
from rapidgzip import Reader, Options

def main() raises:
    var reader = Reader("sample.gz", Options(workers=2))
    var buffer = List[UInt8](length=262144, fill=0)
    while True:
        var n = reader.read(Span(buffer))
        if n == 0:
            break
        # Consume only the first n bytes before reusing the buffer.
        print(n)
    reader.close()
```

Reads return the number of bytes produced. A short read can contain data.
Zero means EOF for a nonempty destination. Close is idempotent and destruction
also closes the handle. Use one caller per reader. Parallelism is internal.

## Read compressed bytes

```mojo
from rapidgzip import Compressed, Reader, decompress, decompress_into

def main() raises:
    var f = open("sample.gz", "r")
    var data = f.read_bytes()
    var result = decompress(Span(data))
    var output = List[UInt8](length=len(result), fill=0)
    print(decompress_into(Span(data), Span(output)))

    # Transfer the allocation once. Each reader has its own cursor.
    var source = Compressed(data^)
    var first = source.reader()
    var second = source.reader()
    print(first.read(Span(output)), second.tell())

    # A single reader can take ownership directly.
    var g = open("sample.gz", "r")
    var owned = Reader(g.read_bytes())
    print(owned.read(Span(output)))
```

The two one-shot functions borrow input for the call. Use disjoint input
and output buffers. An undersized destination raises an error and may contain
partial output. `read_all()` and `decompress()` allocate the complete result.
For large streams, reuse a bounded output buffer.

Streaming borrows use `Compressed` because Mojo 1.3 permits element writes
through a mutable list while a span exists. Move the original list into
`Compressed` and use its read-only public API. The compiler tracks the
reader's origin. Do not access underscored storage or the internal borrow
constructor. Neither streaming mode copies the compressed payload on open.
The native decoder still allocates working memory and caches.

## Configuration and random access

| Setting | Default | Meaning |
| --- | --- | --- |
| `workers` | `0` | Let rapidgzip choose the worker count. Use 1 for a single worker. |
| `chunk_size` | `4194304` | Requested compressed chunk spacing in bytes. Upstream may adjust it. |
| `verify` | `True` | Enable upstream checksum validation. Read continuously to EOF for a full check. |
| `keep_index` | `True` | Retain windows for backward seeks and index export. Disable for forward-only reads. |
| `use_pread` | `True` | Use positional file reads when supported. False selects locked seek and read. |

- `seek(offset, origin=0)` returns the new uncompressed position. Origins
  0, 1 and 2 mean start, current and end. Seeking works before index import.
  End-relative seeks can require decoding the remaining file.
- `tell()` returns the current byte position. `skip(amount)` and
  `write_to_fd(fd, amount)` return byte counts. The caller owns the descriptor.
- `build_index()` scans the stream and restores the position on success.
  `export_index(path)` writes an indexed-gzip file and replaces the destination
  only after successful output. Use a distinct path for the index.
  `import_index(path)` loads an existing index for the same compressed input.
- Errors raise Mojo `Error`. After a failed decode, close and reopen the reader.

## Build and test

Install Pixi, a C++17 compiler and zlib development files. Linux builds link
a private static zlib to prevent mixed calls into the copies in LLVM and the
system library. Install Python 3.11+ for the comparison suite.

```sh
pixi install --locked
pixi run native
pixi run test
pixi run compare
pixi build
bash scripts/installed.sh linux-64 rapidgzip-mojo-0.2.1-*.conda
```

Use the matching platform in the last command, either `linux-64`,
`linux-aarch64` or `osx-arm64`. Build into a clean output directory when
rebuilding the same version. Pixi may skip an existing artifact.
The comparison suite builds an independent C++ reader and a C client, checks
bytes and errors, exchanges indexes and reports median throughput and peak RSS.
It runs eight passes over a 32 MiB synthetic stream per process with two workers.
Timings include startup and loading memory input once.

To consume the package, add the local artifact to a Pixi project with channels
`https://conda.modular.com/max` and `conda-forge`. Use the artifact for your target.

```toml
[dependencies]
rapidgzip-mojo = { path = "/absolute/path/to/rapidgzip-mojo.conda" }
```

From that project's activated Pixi shell, link the installed shim explicitly.

```sh
ext=so
if [ "$(uname)" = Darwin ]; then ext=dylib; fi
mojo run -I "$CONDA_PREFIX/lib/mojo" -Xlinker "$CONDA_PREFIX/lib/librapidgzip_shim.$ext" \
    -Xlinker -rpath -Xlinker "$CONDA_PREFIX/lib" main.mojo
```

## Migration from 0.1.1

| Old | 0.2.0 |
| --- | --- |
| `RapidgzipFile.open(path, parallelism=n)` | `Reader(path, Options(workers=n))` |
| `reader.read(ptr, count)` | `reader.read(Span(buffer)[:count])` |
| `decompress_buffer` | `decompress_into(Span(data), Span(output))` |
| `decompress_alloc` and manual free | `decompress(Span(data))` returns a Mojo list |
| Dynamic `RapidgzipLib` and `rapidgzip_*` symbols | `from rapidgzip import raw` and linked `rg_*` functions |

The C ABI changed. Rebuild consumers. The [header](rapidgzip_shim.h) defines
pointer and error contracts. Raw callers must keep input storage stable until
close and close the handle exactly once. See [the executable examples](tests/test_main.mojo).

## Maintain the bindings

On Linux x86-64 with Pixi 0.87+, run `bash scripts/generate.sh` to rebuild
[raw.mojo](rapidgzip/raw.mojo) using the pinned native
[mojo-bindgen](https://github.com/MoSafi2/mojo_bindgen/tree/f6ce8390be4d82f588673d3a9d56d78b73cba75f).
Consumers do not need the generator.

Run `uv run --with libclang==18.1.1 python scripts/coverage.py` with
Clang 18 after fetching the source. The canonical inventory uses Linux x86-64,
C++17, zlib, and the public umbrella and file-reader headers without Python
or ISA-L. Review changes in [upstream.json](api/upstream.json) and map every
included operation through [bindings.json](api/bindings.json). The generated
declarations, handwritten API and tests must agree. CI also compiles and
executes the bindings on each native target.

The supported surface is decompression. Compression, custom I/O callbacks,
template extensions, codec internals and diagnostic tuning are excluded.

## Publish to Mojo Forge

Claim [rapidgzip-mojo on prefix.dev](https://prefix.dev/channels/mojo-forge/claim)
for `MoSafi2/rapidgzip_mojo` and authorize `.github/workflows/publish.yml`.
GitHub Actions uses OIDC without a stored API key.

Update both versions in `pixi.toml` and the context version in `recipe.yaml`.
Push a tag of the form `vMAJOR.MINOR.PATCH` on that commit. The workflow
waits for all three native builds and installation tests, checks the package
filenames against the tag, then uploads each artifact with an attestation.
Rerunning the publish job skips packages already on Mojo Forge.
