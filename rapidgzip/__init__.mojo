"""Parallel gzip and BGZF decoding. Use one caller per Reader."""
from . import raw
from std.memory import OpaquePointer
from std.ffi import c_ulong, c_char, c_long

comptime Handle = Optional[OpaquePointer[mut=True, MutUntrackedOrigin]]


def _check(rc: Int32) raises:
    if rc != 0:
        raise Error(
            String(
                unsafe_from_utf8_ptr=raw.rg_error()
                .value()
                .unsafe_bitcast[UInt8]()
            )
        )


def _path(path: String) raises -> Pointer[c_char, ImmUntrackedOrigin]:
    if "\0" in path:
        raise Error("Embedded NUL in path")
    return (
        path.unsafe_ptr()
        .unsafe_bitcast[c_char]()
        .unsafe_origin_cast[ImmUntrackedOrigin]()
    )


struct Options(Copyable, Movable):
    var workers: UInt32
    var chunk_size: UInt64
    var verify: Bool
    var keep_index: Bool
    var use_pread: Bool

    def __init__(
        out self,
        *,
        workers: UInt32 = 0,
        chunk_size: UInt64 = 4194304,
        verify: Bool = True,
        keep_index: Bool = True,
        use_pread: Bool = True,
    ):
        self.workers = workers
        self.chunk_size = chunk_size
        self.verify = verify
        self.keep_index = keep_index
        self.use_pread = use_pread


struct Compressed(Movable):
    """Move a list into read-only storage for multiple borrowing readers."""

    var _bytes: List[UInt8]

    def __init__(out self, var data: List[UInt8]):
        self._bytes = data^

    def __init__(out self, *, deinit move: Self):
        self._bytes = move._bytes^

    def reader(
        self, options: Options = Options()
    ) raises -> Reader[origin_of(self._bytes[0])]:
        return Reader(_borrow=Span(self._bytes), options=options)


struct Reader[o: Origin[mut=False] = ImmStaticOrigin](Movable):
    var _handle: Handle
    var _owned: List[UInt8]
    var _view: Optional[Span[UInt8, Self.o]]

    def __init__(
        out self, *, _borrow: Span[UInt8, Self.o], options: Options
    ) raises:
        self._owned = []
        self._view = _borrow
        self._handle = None
        Self._open(self._handle, _borrow, options)

    def __init__(
        out self, var data: List[UInt8], options: Options = Options()
    ) raises:
        self._owned = data^
        self._view = None
        self._handle = None
        Self._open(self._handle, Span(self._owned), options)

    @staticmethod
    def _open[
        b: Origin[mut=False]
    ](mut handle: Handle, data: Span[UInt8, b], options: Options) raises:
        _check(
            raw.rg_open(
                Pointer(to=handle).unsafe_origin_cast[MutUntrackedOrigin](),
                None,
                data.unsafe_ptr().unsafe_origin_cast[ImmUntrackedOrigin](),
                c_ulong(len(data)),
                options.workers,
                c_ulong(options.chunk_size),
                Int32(options.verify),
                Int32(options.keep_index),
                Int32(options.use_pread),
            )
        )

    def __init__(out self, path: String, options: Options = Options()) raises:
        self._owned = []
        self._view = None
        self._handle = None
        _check(
            raw.rg_open(
                Pointer(to=self._handle).unsafe_origin_cast[
                    MutUntrackedOrigin
                ](),
                _path(path),
                None,
                0,
                options.workers,
                c_ulong(options.chunk_size),
                Int32(options.verify),
                Int32(options.keep_index),
                Int32(options.use_pread),
            )
        )

    def __init__(out self, *, deinit move: Self):
        self._handle = move._handle^
        self._owned = move._owned^
        self._view = move._view^

    def __deinit__(deinit self):
        raw.rg_close(self._handle)

    def close(mut self):
        raw.rg_close(self._handle)
        self._handle = None

    def read[d: Origin[mut=True]](mut self, dst: Span[UInt8, d]) raises -> Int:
        var n = c_ulong(0)
        _check(
            raw.rg_read(
                self._handle,
                dst.unsafe_ptr().unsafe_origin_cast[MutUntrackedOrigin](),
                c_ulong(len(dst)),
                Pointer(to=n).unsafe_origin_cast[MutUntrackedOrigin](),
            )
        )
        return Int(n)

    def read_all(mut self) raises -> List[UInt8]:
        var result = List[UInt8]()
        var buf = List[UInt8](length=262144, fill=0)
        while True:
            var count = self.read(Span(buf))
            if not count:
                return result^
            result.extend(Span(buf)[:count])

    def tell(self) raises -> UInt64:
        var n = c_ulong(0)
        _check(
            raw.rg_tell(
                self._handle,
                Pointer(to=n).unsafe_origin_cast[MutUntrackedOrigin](),
            )
        )
        return UInt64(n)

    def seek(mut self, offset: Int64, origin: Int32 = 0) raises -> UInt64:
        var n = c_ulong(0)
        _check(
            raw.rg_seek(
                self._handle,
                c_long(offset),
                origin,
                Pointer(to=n).unsafe_origin_cast[MutUntrackedOrigin](),
            )
        )
        return UInt64(n)

    def skip(mut self, amount: UInt64) raises -> UInt64:
        var n = c_ulong(0)
        _check(
            raw.rg_skip(
                self._handle,
                c_ulong(amount),
                Pointer(to=n).unsafe_origin_cast[MutUntrackedOrigin](),
            )
        )
        return UInt64(n)

    def write_to_fd(mut self, fd: Int32, amount: UInt64) raises -> UInt64:
        var n = c_ulong(0)
        _check(
            raw.rg_write_fd(
                self._handle,
                fd,
                c_ulong(amount),
                Pointer(to=n).unsafe_origin_cast[MutUntrackedOrigin](),
            )
        )
        return UInt64(n)

    def build_index(mut self) raises:
        _check(raw.rg_build_index(self._handle))

    def import_index(mut self, path: String) raises:
        _check(raw.rg_import_index(self._handle, _path(path)))

    def export_index(mut self, path: String) raises:
        _check(raw.rg_export_index(self._handle, _path(path)))


def decompress[
    b: Origin[mut=False]
](data: Span[UInt8, b], workers: UInt32 = 0) raises -> List[UInt8]:
    var reader = Reader(_borrow=data, options=Options(workers=workers))
    return reader.read_all()


def decompress_into[
    b: Origin[mut=False], d: Origin[mut=True]
](data: Span[UInt8, b], dst: Span[UInt8, d], workers: UInt32 = 0) raises -> Int:
    var n = c_ulong(0)
    _check(
        raw.rg_decompress(
            data.unsafe_ptr().unsafe_origin_cast[ImmUntrackedOrigin](),
            c_ulong(len(data)),
            dst.unsafe_ptr().unsafe_origin_cast[MutUntrackedOrigin](),
            c_ulong(len(dst)),
            Pointer(to=n).unsafe_origin_cast[MutUntrackedOrigin](),
            workers,
        )
    )
    return Int(n)
