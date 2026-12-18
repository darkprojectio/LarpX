// LarpX Next — native C++ (Win32) probe helper.
// Built with MSVC as tools/bin/larpx-probe-cpp.exe and invoked by the Rust hybrid bridge.
#include <windows.h>
#include <winternl.h>
#include <cstdio>
#include <cstdint>

typedef LONG (WINAPI *RtlGetVersionFn)(PRTL_OSVERSIONINFOW);

int main() {
    MEMORYSTATUSEX mem{};
    mem.dwLength = sizeof(mem);
    GlobalMemoryStatusEx(&mem);

    SYSTEM_INFO si{};
    GetSystemInfo(&si);

    RTL_OSVERSIONINFOW os{};
    os.dwOSVersionInfoSize = sizeof(os);
    HMODULE ntdll = GetModuleHandleW(L"ntdll.dll");
    if (ntdll) {
        auto fn = reinterpret_cast<RtlGetVersionFn>(GetProcAddress(ntdll, "RtlGetVersion"));
        if (fn) fn(&os);
    }

    const unsigned long long totalMb = static_cast<unsigned long long>(mem.ullTotalPhys) / (1024ULL * 1024ULL);
    const unsigned long long availMb = static_cast<unsigned long long>(mem.ullAvailPhys) / (1024ULL * 1024ULL);
    const unsigned long long uptimeSec = static_cast<unsigned long long>(GetTickCount64()) / 1000ULL;

    std::printf(
        "{\"ok\":true,\"language\":\"C++\",\"standard\":\"C++17\",\"compiler\":\"MSVC\","
        "\"arch\":\"%s\",\"windows\":\"%lu.%lu.%lu\",\"cpu_count\":%lu,\"page_size\":%lu,"
        "\"ram_total_mb\":%llu,\"ram_avail_mb\":%llu,\"memory_load_pct\":%lu,\"uptime_sec\":%llu}\n",
        sizeof(void*) == 8 ? "x64" : "x86",
        static_cast<unsigned long>(os.dwMajorVersion),
        static_cast<unsigned long>(os.dwMinorVersion),
        static_cast<unsigned long>(os.dwBuildNumber),
        static_cast<unsigned long>(si.dwNumberOfProcessors),
        static_cast<unsigned long>(si.dwPageSize),
        totalMb,
        availMb,
        static_cast<unsigned long>(mem.dwMemoryLoad),
        uptimeSec
    );
    return 0;
}
