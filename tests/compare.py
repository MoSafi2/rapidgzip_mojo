"""Compare bytes and error outcomes, then measure whole-process costs."""

import gzip
import os
from pathlib import Path
import random
import struct
import subprocess
import sys
import time
import statistics
import tempfile
import zlib

ROOT = Path(".deps")


def bgzf(data):
    payload = zlib.compress(data, wbits=-15)
    return (
        bytes.fromhex("1f8b08040000000000ff060042430200")
        + struct.pack("<H", len(payload) + 25)
        + payload
        + struct.pack("<II", zlib.crc32(data), len(data))
    )


def exercise(name, compressed, expected, workers):
    path = ROOT / (name + ".gz")
    path.write_bytes(compressed)
    for exe in ("reference", "client", "stream"):
        for mode in ["file"] if exe == "client" else ["file", "memory"]:
            cmd = [
                str(ROOT / exe),
                str(path),
                mode,
                str(workers),
                str(path.stat().st_size),
            ]
            result = subprocess.run(cmd, capture_output=True, timeout=60)
            if expected is None:
                assert result.returncode == 1, (
                    cmd,
                    result.returncode,
                    result.stderr[:300],
                )
            else:
                assert result.returncode == 0 and result.stdout == expected, (
                    cmd,
                    result.returncode,
                    len(result.stdout),
                    result.stderr[:300],
                )
    print("PASS", name, workers)


def indices(data):
    path = (ROOT / "concat.gz").resolve()
    with tempfile.TemporaryDirectory() as work:
        for action in ("export", "import"):
            for name in ("reference", "stream"):
                cmd = [
                    (ROOT / name).resolve(),
                    path,
                    "file",
                    "2",
                    str(path.stat().st_size),
                    action,
                ]
                assert (
                    subprocess.check_output(cmd, cwd=work, timeout=60) == data[262143:]
                )
    print("PASS cross-language index exchange and boundary seek")


def benchmark():
    path = ROOT / "benchmark.gz"
    # Prepare the fixture in a child to avoid inheriting its allocation peak.
    subprocess.run(
        [
            sys.executable,
            "-c",
            "import gzip,random,sys; open(sys.argv[1], 'wb').write(gzip.compress(random.Random(42).randbytes(8<<20),1)*4)",
            path,
        ],
        check=True,
    )
    for exe in ("reference", "stream"):
        for mode in ("file", "memory"):
            samples = []
            for _ in range(5):
                start = time.monotonic()
                pid = os.posix_spawn(
                    str(ROOT / exe),
                    [exe, str(path), mode, "2", str(path.stat().st_size), "benchmark"],
                    os.environ,
                    file_actions=[(os.POSIX_SPAWN_OPEN, 1, os.devnull, os.O_WRONLY, 0)],
                )
                _, status, usage = os.wait4(pid, 0)
                assert status == 0
                elapsed = time.monotonic() - start
                rss = usage.ru_maxrss / (1024 ** (2 if sys.platform == "darwin" else 1))
                samples.append((256 / elapsed, rss))
            rate, rss = map(statistics.median, zip(*samples))
            print(f"{exe} {mode}: {rate:.1f} MiB/s, {rss:.1f} MiB peak RSS (medians)")


if __name__ == "__main__":
    data = random.Random(11).randbytes(262145)
    gz = gzip.compress(data)
    for workers in (1, 2):
        exercise("empty", gzip.compress(b""), b"", workers)
        exercise("boundary", gz, data, workers)
        exercise("concat", gz * 2, data * 2, workers)
        exercise("bgzf", bgzf(data[:8000]) + bgzf(b""), data[:8000], workers)
        exercise("badcrc", gz[:-8] + bytes([gz[-8] ^ 1]) + gz[-7:], None, workers)
        exercise("truncated", gz[:-5], None, workers)
    indices(data * 2)
    benchmark()
