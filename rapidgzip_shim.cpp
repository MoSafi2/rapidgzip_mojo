#include "rapidgzip_shim.h"
#include <filereader/BufferView.hpp>
#include <filereader/Standard.hpp>
#include <rapidgzip/rapidgzip.hpp>
#include <cstdio>
#include <cerrno>
#include <system_error>
#include <unistd.h>
#include <stdexcept>

namespace {
using Reader = rapidgzip::ParallelGzipReader<>;
using Size = unsigned long;
static_assert(RAPIDGZIP_VERSION == 0x001100, "Unexpected rapidgzip headers");
static_assert(sizeof(Size) == 8 && sizeof(void*) == 8);
thread_local char error[1024];

template<class F>
int guard(F action) noexcept {
    try {
        action();
        return 0;
    } catch (const std::exception& e) {
        std::snprintf(error, sizeof(error), "%s", e.what());
    } catch (...) {
        std::snprintf(error, sizeof(error), "Unknown native error");
    }
    return -1;
}

Reader& get(void* handle) {
    if (!handle) throw std::invalid_argument("Reader is closed");
    return *static_cast<Reader*>(handle);
}
}

const char* rg_error() { return error; }

int rg_open(void** out, const char* path, const unsigned char* data, Size length,
            unsigned workers, Size chunk, int verify, int keep_index, int use_pread) {
    return guard([&] {
        if (!out) throw std::invalid_argument("Missing output handle");
        *out = nullptr;
        rapidgzip::UniqueFileReader input;
        if (path) input = std::make_unique<rapidgzip::StandardFileReader>(path);
        else if (data && length) input = std::make_unique<rapidgzip::BufferViewFileReader>(data, length);
        else throw std::invalid_argument("Empty compressed input");
        auto shared = rapidgzip::ensureSharedFileReader(std::move(input));
        shared->setUsePread(use_pread);
        auto reader = std::make_unique<Reader>(std::move(shared), workers, chunk);
        reader->setCRC32Enabled(verify);
        reader->setKeepIndex(keep_index);
        *out = reader.release();
    });
}

void rg_close(void* reader) { delete static_cast<Reader*>(reader); }

int rg_read(void* reader, unsigned char* dst, Size capacity, Size* count) {
    return guard([&] {
        if (!count || (!dst && capacity)) throw std::invalid_argument("Invalid output buffer");
        *count = get(reader).read(reinterpret_cast<char*>(dst), capacity);
    });
}

int rg_skip(void* reader, Size amount, Size* count) {
    return guard([&] {
        if (!count) throw std::invalid_argument("Missing byte count");
        *count = get(reader).read(-1, nullptr, amount);
    });
}

int rg_write_fd(void* reader, int fd, Size amount, Size* count) {
    return guard([&] {
        if (fd < 0 || !count) throw std::invalid_argument("Invalid descriptor or count");
        *count = get(reader).read(fd, nullptr, amount);
    });
}

int rg_seek(void* reader, long offset, int origin, Size* position) {
    return guard([&] {
        if (!position || (origin != SEEK_SET && origin != SEEK_CUR && origin != SEEK_END))
            throw std::invalid_argument("Invalid seek");
        *position = get(reader).seek(offset, origin);
    });
}

int rg_tell(void* reader, Size* position) {
    return guard([&] {
        if (!position) throw std::invalid_argument("Missing position");
        *position = get(reader).tell();
    });
}

int rg_build_index(void* reader) {
    return guard([&] {
        auto& r = get(reader);
        auto pos = r.tell();
        (void)r.blockOffsets();
        r.seek(pos);
    });
}

int rg_import_index(void* reader, const char* path) {
    return guard([&] {
        if (!path) throw std::invalid_argument("Missing index path");
        get(reader).importIndex(std::make_unique<rapidgzip::StandardFileReader>(path));
    });
}

int rg_export_index(void* reader, const char* path) {
    return guard([&] {
        if (!path) throw std::invalid_argument("Missing index path");
        auto& r = get(reader);
        auto pos = r.tell();
        // Publish only a complete index. In particular, do not truncate an
        // existing index if export fails or the source cannot be read.
        std::string temporary = std::string(path) + ".XXXXXX";
        const int fd = mkstemp(temporary.data());
        if (fd < 0) throw std::system_error(errno, std::generic_category());
        auto* file = fdopen(fd, "wb");
        if (!file) {
            const int code = errno;
            close(fd);
            unlink(temporary.c_str());
            throw std::system_error(code, std::generic_category());
        }
        try {
            r.exportIndex([&](const void* data, Size size) {
                if (size && std::fwrite(data, 1, size, file) != size)
                    throw std::runtime_error("Index write failed");
            });
            r.seek(pos);
            const int status = std::fclose(file);
            file = nullptr;
            if (status || std::rename(temporary.c_str(), path))
                throw std::system_error(errno, std::generic_category());
        } catch (...) {
            if (file) std::fclose(file);
            unlink(temporary.c_str());
            throw;
        }
    });
}

int rg_decompress(const unsigned char* data, Size length, unsigned char* dst,
                  Size capacity, Size* count, unsigned workers) {
    return guard([&] {
        if (!data || !length || !count || (!dst && capacity))
            throw std::invalid_argument("Invalid buffer");
        Reader r(std::make_unique<rapidgzip::BufferViewFileReader>(data, length), workers);
        r.setCRC32Enabled(true);
        *count = capacity ? r.read(reinterpret_cast<char*>(dst), capacity) : 0;
        char extra;
        if (r.read(&extra, 1)) throw std::length_error("Output buffer too small");
    });
}
