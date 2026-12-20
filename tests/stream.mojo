from rapidgzip import Reader, Options, Compressed
from std.sys import argv


def stream[o: Origin[mut=False]](mut reader: Reader[o]) raises:
    while reader.write_to_fd(1, 262144) != 0:
        pass


def measure[o: Origin[mut=False]](mut reader: Reader[o]) raises:
    stream(reader)
    if reader.tell() != 33554432:
        raise Error("Incomplete benchmark output")


def main() raises:
    var args = argv()
    var opts = Options(workers=UInt32(1 if args[3] == "1" else 2))
    var benchmark = len(args) > 5 and args[5] == "benchmark"
    if args[2] == "memory":
        var f = open(args[1], "r")
        var data = Compressed(f.read_bytes(Int(args[4])))
        if benchmark:
            for _ in range(8):
                var run = data.reader(opts)
                measure(run)
            return
        var reader = data.reader(opts)
        stream(reader)
    else:
        if benchmark:
            for _ in range(8):
                var run = Reader(args[1], opts)
                measure(run)
            return
        var reader = Reader(args[1], opts)
        if len(args) > 5:
            if args[5] == "export":
                reader.export_index("mojo.idx")
            else:
                reader.import_index("reference.idx")
            _ = reader.seek(262143)
        stream(reader)
