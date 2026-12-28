#include <cstdio>
#include <cstdlib>
#include <span>
#include <string>
#include "Architecture.h"
#include "Platform.h"
#include "CString.h"
std::span<const uint8_t> synthesizeHostDylib(CString installName, mach_o::Architecture arch, mach_o::Platform platform);
int main(int, char** v) {
    for (std::string n : {"kernel", "platform", "pthread"}) {
        std::string p = "/usr/lib/system/libsystem_" + n + ".dylib";
        auto b = synthesizeHostDylib(p.c_str(), mach_o::Architecture::arm64, atoi(v[2]) == 1 ? mach_o::Platform::macOS : mach_o::Platform::iOS_simulator);
        FILE* f = fopen((std::string(v[1]) + "/libsystem_" + n + ".arm64").c_str(), "wb");
        fwrite(b.data(), 1, b.size(), f); fclose(f);
        printf("%s %zu\n", p.c_str(), b.size());
    }
}
