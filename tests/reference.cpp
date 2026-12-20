// Standalone upstream oracle. Keep its process independent of the shim.
#include <filereader/BufferView.hpp>
#include <filereader/Standard.hpp>
#include <rapidgzip/rapidgzip.hpp>
#include <fstream>
#include <iostream>

int main(int argc, char** argv) try {
    if (argc < 4) return 2;
    std::vector<char> memory;
    const bool benchmark = argc > 5 && std::string(argv[5]) == "benchmark";
    if (std::string(argv[2]) == "memory") {
        std::ifstream file(argv[1], std::ios::binary | std::ios::ate);
        file.exceptions(std::ios::badbit | std::ios::failbit);
        memory.resize(file.tellg());
        file.seekg(0);
        file.read(memory.data(), memory.size());
    }
    for (int pass = 0; pass < (benchmark ? 8 : 1); ++pass) {
        rapidgzip::UniqueFileReader input;
        if (!memory.empty()) {
            input = std::make_unique<rapidgzip::BufferViewFileReader>(memory);
        } else {
            input = std::make_unique<rapidgzip::StandardFileReader>(argv[1]);
        }
        rapidgzip::ParallelGzipReader<> r(std::move(input), std::stoi(argv[3]));
        r.setCRC32Enabled(true);
        if (argc > 5 && !benchmark) {
            const std::string action(argv[5]);
            if (action == "export") {
                std::ofstream out("reference.idx", std::ios::binary);
                out.exceptions(std::ios::badbit | std::ios::failbit);
                r.exportIndex([&](const void* block, size_t n) {
                    out.write(static_cast<const char*>(block), n);
                });
            } else {
                r.importIndex(std::make_unique<rapidgzip::StandardFileReader>("mojo.idx"));
            }
            r.seek(262143);
        }
        while (r.read(1, nullptr, 262144) != 0) {}
        if (benchmark && r.tell() != (32u << 20)) return 3;
    }
    return 0;
} catch (const std::exception& e) {
    std::cerr << e.what() << '\n';
    return 1;
}
