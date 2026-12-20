from std.ffi import c_ulong
from rapidgzip import Handle
from rapidgzip import (
    Reader,
    Options,
    Compressed,
    decompress,
    decompress_into,
    raw,
)
from std.testing import assert_equal, assert_raises


def sample() -> List[UInt8]:
    return [
        31,
        139,
        8,
        0,
        0,
        0,
        0,
        0,
        0,
        3,
        243,
        72,
        205,
        201,
        201,
        215,
        81,
        8,
        207,
        47,
        202,
        73,
        81,
        228,
        2,
        0,
        132,
        158,
        232,
        180,
        14,
        0,
        0,
        0,
    ]


def main() raises:
    var input = sample()
    var expected = List("Hello, World!\n".as_bytes())
    var outbuf = List[UInt8](length=14, fill=0)
    assert_equal(decompress(Span(input), 2), expected)
    assert_equal(decompress_into(Span(input), Span(outbuf), 1), 14)
    assert_equal(outbuf, expected)
    with assert_raises():
        _ = decompress_into(Span(input), Span(outbuf)[:13], 1)
    var owner = Compressed(input^)
    var r = owner.reader(Options(workers=2))
    var second = owner.reader(Options(workers=1))
    assert_equal(r.seek(1), 1)
    assert_equal(r.skip(3), 3)
    assert_equal(r.tell(), 4)
    assert_equal(r.seek(-1, 1), 3)
    assert_equal(r.seek(-1, 2), 13)
    assert_equal(r.read(Span(outbuf)), 1)
    assert_equal(outbuf[0], 10)
    assert_equal(r.read(Span(outbuf)), 0)
    r.close()
    r.close()
    with assert_raises():
        _ = r.read(Span(outbuf))
    assert_equal(second.read_all(), expected)
    var owned = Reader(sample(), Options(workers=2, use_pread=False))
    var moved = owned^
    moved.build_index()
    assert_equal(moved.tell(), 0)
    moved.export_index("sample.idx")
    assert_equal(moved.read_all(), expected)
    var file = Reader("sample.gz", Options(workers=1))
    file.import_index("sample.idx")
    assert_equal(file.read_all(), expected)
    with assert_raises():
        _ = file.write_to_fd(-1, 1)
    with assert_raises():
        _ = Reader("missing.gz")
    var corrupt = sample()
    corrupt[26] = 0
    with assert_raises():
        _ = decompress(Span(corrupt), 1)
    var raw_input = sample()
    var handle: Handle = None
    var count = c_ulong(0)
    assert_equal(
        raw.rg_open(
            Pointer(to=handle).unsafe_origin_cast[MutUntrackedOrigin](),
            None,
            raw_input.unsafe_ptr()
            .as_imm()
            .unsafe_origin_cast[ImmUntrackedOrigin](),
            c_ulong(len(raw_input)),
            1,
            4194304,
            1,
            1,
            1,
        ),
        0,
    )
    assert_equal(
        raw.rg_read(
            handle,
            outbuf.unsafe_ptr().unsafe_origin_cast[MutUntrackedOrigin](),
            14,
            Pointer(to=count).unsafe_origin_cast[MutUntrackedOrigin](),
        ),
        0,
    )
    raw.rg_close(handle)
    assert_equal(Int(count), 14)
    assert_equal(outbuf, expected)
    assert_equal(len(raw_input), 34)
    raw.rg_close(None)
    var early = Reader(sample(), Options(workers=2))
    assert_equal(early.read(Span(outbuf)[:2]), 2)
    early.close()
    var forward = Reader(sample(), Options(workers=1, keep_index=False))
    with assert_raises():
        forward.export_index("sample.idx")
    var verify_index = Reader(sample(), Options(workers=1))
    verify_index.import_index("sample.idx")
    assert_equal(verify_index.seek(7), 7)
    assert_equal(verify_index.read(Span(outbuf)), 7)
    with assert_raises():
        _ = Reader("sample.gz\0trailing")
    with assert_raises():
        _ = Reader(List[UInt8]())
    with assert_raises():
        _ = verify_index.seek(0, 3)
    print("rapidgzip passed")
