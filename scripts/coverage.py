"""Audit the non-Python public C++ surface on the canonical Linux toolchain."""

import difflib
import json
from pathlib import Path
import re
import subprocess
from clang.cindex import AccessSpecifier, CursorKind as K, Index, TranslationUnit

SRC = Path(
    ".deps/librapidarchive-25b1d9b6dc2d69f1d9805ce8d6708e592ea6fb4e/src"
).resolve()
HEADERS = {
    "rapidgzip/rapidgzip.hpp",
    "rapidgzip/ParallelGzipReader.hpp",
    "rapidgzip/gzip/GzipReader.hpp",
    "rapidgzip/gzip/gzip.hpp",
    "rapidgzip/gzip/deflate.hpp",
    "rapidgzip/IndexFileFormat.hpp",
    "filereader/FileReader.hpp",
    "filereader/Shared.hpp",
    "filereader/Standard.hpp",
    "filereader/BufferView.hpp",
}
API = Path("api")
CALLABLE = {
    K.FUNCTION_DECL,
    K.FUNCTION_TEMPLATE,
    K.CXX_METHOD,
    K.CONSTRUCTOR,
    K.DESTRUCTOR,
    K.CONVERSION_FUNCTION,
}


def declarations():
    resource = subprocess.check_output(
        ["clang++-18", "-print-resource-dir"], text=True
    ).strip()
    args = [
        "-xc++",
        "-std=c++17",
        "-resource-dir=" + resource,
        "-fconstexpr-steps=134217728",
    ]
    args += [
        "-I" + str(SRC / sub)
        for sub in ("", "core", "rapidgzip", "indexed_bzip2", "huffman")
    ]
    tu = Index.create().parse(
        "audit.cpp",
        args=args,
        unsaved_files=[("audit.cpp", "#include <rapidgzip/rapidgzip.hpp>\n")],
        options=TranslationUnit.PARSE_SKIP_FUNCTION_BODIES,
    )
    for diagnostic in tu.diagnostics:
        if diagnostic.severity >= diagnostic.Error:
            raise RuntimeError(str(diagnostic))

    def visit(cursor, prefix=""):
        for child in cursor.get_children():
            file = child.location.file
            if not file or not file.name.startswith(str(SRC) + "/"):
                continue
            header = file.name[len(str(SRC)) + 1 :]
            if header not in HEADERS or child.access_specifier in (
                AccessSpecifier.PRIVATE,
                AccessSpecifier.PROTECTED,
            ):
                continue
            name = prefix + child.spelling
            if child.kind in CALLABLE:
                yield f"{header} {name} {child.type.spelling}"
            elif child.kind in (
                K.CLASS_TEMPLATE,
                K.CLASS_DECL,
                K.STRUCT_DECL,
                K.NAMESPACE,
                K.ENUM_DECL,
                K.UNION_DECL,
            ):
                yield from visit(child, name + "::")
            elif child.kind in (
                K.ENUM_CONSTANT_DECL,
                K.FIELD_DECL,
                K.TYPE_ALIAS_DECL,
                K.VAR_DECL,
            ):
                yield f"{header} {name} {child.type.spelling}"

    return sorted({s.replace(str(SRC) + "/", "") for s in visit(tu.cursor)})


def audit(actual, groups, bindings):
    recorded = sorted(sig for signatures in groups.values() for sig in signatures)
    if actual != recorded:
        raise ValueError(
            "\n".join(difflib.unified_diff(recorded, actual, "manifest", "upstream"))
        )
    mapped = {"error"}  # The shim translates exceptions for every operation.
    for group, signatures in groups.items():
        if not signatures:
            raise ValueError(f"Empty group: {group}")
        if group.startswith("exclude: ") and group[9:].strip():
            continue
        mapped.update(group.split(","))
    if mapped != set(bindings):
        raise ValueError(f"Missing operation mapping: {mapped ^ set(bindings)}")
    for filename in ("rapidgzip_shim.h", "rapidgzip_shim.cpp", "rapidgzip/raw.mojo"):
        names = set(re.findall(r"\brg_([a-zA-Z0-9_]+)\(", Path(filename).read_text()))
        if names != mapped:
            raise ValueError(f"{filename} does not match manifest: {names ^ mapped}")
    wrapper = Path("rapidgzip/__init__.mojo").read_text()
    tests = Path("tests/test_main.mojo").read_text()
    methods = set(re.findall(r"def (\w+)", wrapper)) | {"Reader"}
    for symbol, functions in bindings.items():
        if not functions or f"raw.rg_{symbol}(" not in wrapper:
            raise ValueError(f"No high-level use of rg_{symbol}")
        for fn in functions:
            if fn not in methods or (
                fn != "_check" and not re.search(r"\b" + fn + r"\(", tests)
            ):
                raise ValueError(f"Missing {fn} implementation or test")
    if "assert_raises" not in tests:
        raise ValueError("Missing error tests")


def main():
    actual = declarations()
    groups = json.loads((API / "upstream.json").read_text())
    bindings = json.loads((API / "bindings.json").read_text())
    audit(actual, groups, bindings)
    for inventory, mapping in [
        (actual + ["unreviewed overload"], bindings),
        (actual, {k: v for k, v in bindings.items() if k != "seek"}),
    ]:
        try:
            audit(inventory, groups, mapping)
        except ValueError:
            continue
        raise RuntimeError("Coverage check accepted an incomplete manifest")
    print(f"Reviewed {len(actual)} declarations and {len(bindings)} ABI functions")


if __name__ == "__main__":
    main()
