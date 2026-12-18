// LarpX Next — native C++ (Win32) probe helper.
// Built with MSVC as tools/bin/larpx-probe-cpp.exe and invoked by the Rust bridge.
#include <windows.h>
#include <winternl.h>
#include <tlhelp32.h>
#include <cstdio>
#include <cstdint>
#include <cstring>
#include <string>
#include <vector>

typedef LONG (WINAPI *RtlGetVersionFn)(PRTL_OSVERSIONINFOW);

static std::string jsonEscape(const std::wstring &value) {
    std::string out;
    out.reserve(value.size() * 2);
    for (wchar_t wc : value) {
        switch (wc) {
            case L'\\': out += "\\\\"; break;
            case L'"': out += "\\\""; break;
            case L'\n': out += "\\n"; break;
            case L'\r': out += "\\r"; break;
            case L'\t': out += "\\t"; break;
            default:
                if (wc >= 32 && wc < 127) {
                    out.push_back(static_cast<char>(wc));
                } else {
                    char buf[16];
                    std::snprintf(buf, sizeof(buf), "\\u%04x", static_cast<unsigned int>(wc & 0xFFFF));
                    out += buf;
                }
        }
    }
    return out;
}

static unsigned int countProcesses() {
    unsigned int count = 0;
    HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    if (snap == INVALID_HANDLE_VALUE) return 0;
    PROCESSENTRY32W entry{};
    entry.dwSize = sizeof(entry);
    if (Process32FirstW(snap, &entry)) {
        do { count++; } while (Process32NextW(snap, &entry));
    }
    CloseHandle(snap);
    return count;
}

static std::string drivesJson() {
    wchar_t buffer[512] = {0};
    DWORD len = GetLogicalDriveStringsW(511, buffer);
    std::string out = "[";
    bool first = true;
    if (len > 0) {
        for (wchar_t *p = buffer; *p; p += wcslen(p) + 1) {
            wchar_t root[4] = { p[0], L':', L'\\', 0 };
            UINT type = GetDriveTypeW(root);
            if (type != DRIVE_FIXED && type != DRIVE_REMOVABLE) continue;
            ULARGE_INTEGER freeBytes{}, totalBytes{}, totalFree{};
            if (!GetDiskFreeSpaceExW(root, &freeBytes, &totalBytes, &totalFree)) continue;
            if (!first) out += ",";
            first = false;
            const char *kind = type == DRIVE_FIXED ? "fixed" : "removable";
            char line[256];
            std::snprintf(line, sizeof(line),
                "{\"letter\":\"%c:\",\"type\":\"%s\",\"total_gb\":%.2f,\"free_gb\":%.2f}",
                static_cast<char>(p[0]), kind,
                static_cast<double>(totalBytes.QuadPart) / (1024.0 * 1024.0 * 1024.0),
                static_cast<double>(freeBytes.QuadPart) / (1024.0 * 1024.0 * 1024.0));
            out += line;
        }
    }
    out += "]";
    return out;
}

int wmain(int argc, wchar_t **argv) {
    (void)argc;
    (void)argv;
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

    wchar_t computer[256] = {0};
    DWORD computerLen = 255;
    GetComputerNameW(computer, &computerLen);

    const unsigned long long totalMb = static_cast<unsigned long long>(mem.ullTotalPhys) / (1024ULL * 1024ULL);
    const unsigned long long availMb = static_cast<unsigned long long>(mem.ullAvailPhys) / (1024ULL * 1024ULL);
    const unsigned long long uptimeSec = static_cast<unsigned long long>(GetTickCount64()) / 1000ULL;
    const unsigned long long commitMb = static_cast<unsigned long long>(mem.ullTotalPageFile) / (1024ULL * 1024ULL);

    std::printf(
        "{\"ok\":true,\"language\":\"C++\",\"standard\":\"C++17\",\"compiler\":\"MSVC\","
        "\"arch\":\"%s\",\"windows\":\"%lu.%lu.%lu\",\"computer\":\"%s\",\"cpu_count\":%lu,\"page_size\":%lu,"
        "\"ram_total_mb\":%llu,\"ram_avail_mb\":%llu,\"memory_load_pct\":%lu,\"commit_limit_mb\":%llu,"
        "\"process_count\":%u,\"uptime_sec\":%llu,\"drives\":%s}\n",
        sizeof(void*) == 8 ? "x64" : "x86",
        static_cast<unsigned long>(os.dwMajorVersion),
        static_cast<unsigned long>(os.dwMinorVersion),
        static_cast<unsigned long>(os.dwBuildNumber),
        jsonEscape(computer).c_str(),
        static_cast<unsigned long>(si.dwNumberOfProcessors),
        static_cast<unsigned long>(si.dwPageSize),
        totalMb,
        availMb,
        static_cast<unsigned long>(mem.dwMemoryLoad),
        commitMb,
        countProcesses(),
        uptimeSec,
        drivesJson().c_str()
    );
    return 0;
}
