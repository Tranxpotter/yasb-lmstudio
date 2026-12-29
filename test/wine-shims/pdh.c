// pdh.dll stub: every PDH call fails so YASB's GpuMonitor reports unavailable instead of
// aborting under Wine.
#include <windows.h>

#define PDH_FAIL ((LONG)0xC0000BB8)

__declspec(dllexport) LONG WINAPI PdhOpenQueryW(LPCWSTR src, DWORD_PTR user, HANDLE *query) {
    (void)src; (void)user; (void)query;
    return PDH_FAIL;
}

__declspec(dllexport) LONG WINAPI PdhAddEnglishCounterW(HANDLE query, LPCWSTR path, DWORD_PTR user, HANDLE *counter) {
    (void)query; (void)path; (void)user; (void)counter;
    return PDH_FAIL;
}

__declspec(dllexport) LONG WINAPI PdhCollectQueryData(HANDLE query) {
    (void)query;
    return PDH_FAIL;
}

__declspec(dllexport) LONG WINAPI PdhGetFormattedCounterValue(HANDLE counter, DWORD fmt, LPDWORD type, void *value) {
    (void)counter; (void)fmt; (void)type; (void)value;
    return PDH_FAIL;
}

__declspec(dllexport) LONG WINAPI PdhGetFormattedCounterArrayW(HANDLE counter, DWORD fmt, LPDWORD buf_size, LPDWORD count, void *buf) {
    (void)counter; (void)fmt; (void)buf_size; (void)count; (void)buf;
    return PDH_FAIL;
}

__declspec(dllexport) LONG WINAPI PdhCloseQuery(HANDLE query) {
    (void)query;
    return 0;
}
