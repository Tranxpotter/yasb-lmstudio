// Stand-in `lms` CLI: `lms ps --json` prints the mock's /_test/ps payload.
#include <stdio.h>
#include <string.h>
#include <windows.h>
#include <winhttp.h>

static void fail(const char *msg) {
    fprintf(stderr, "lms: %s\n", msg);
}

int main(int argc, char **argv) {
    if (argc < 2 || strcmp(argv[1], "ps") != 0) {
        if (argc >= 2 && strcmp(argv[1], "--version") == 0) {
            puts("0.4.0");
            return 0;
        }
        fail("mock supports only: lms ps --json");
        return 1;
    }
    HINTERNET session = WinHttpOpen(L"lms-mock/1.0", WINHTTP_ACCESS_TYPE_NO_PROXY, NULL, NULL, 0);
    if (!session) { fail("WinHttpOpen failed"); return 1; }
    HINTERNET conn = WinHttpConnect(session, L"127.0.0.1", 1234, 0);
    if (!conn) { fail("WinHttpConnect failed"); WinHttpCloseHandle(session); return 1; }
    HINTERNET req = WinHttpOpenRequest(conn, L"GET", L"/_test/ps", NULL, NULL, NULL, 0);
    if (!req) { fail("WinHttpOpenRequest failed"); WinHttpCloseHandle(conn); WinHttpCloseHandle(session); return 1; }
    if (!WinHttpSendRequest(req, NULL, 0, NULL, 0, 0, 0) || !WinHttpReceiveResponse(req, NULL)) {
        fail("could not reach LM Studio (mock)");
        WinHttpCloseHandle(req); WinHttpCloseHandle(conn); WinHttpCloseHandle(session);
        return 1;
    }
    DWORD status = 0, len = sizeof(status);
    WinHttpQueryHeaders(req, WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER, NULL, &status, &len, NULL);
    if (status != 200) {
        char msg[64];
        snprintf(msg, sizeof msg, "server returned HTTP %lu", (unsigned long)status);
        fail(msg);
        WinHttpCloseHandle(req); WinHttpCloseHandle(conn); WinHttpCloseHandle(session);
        return 1;
    }
    char buf[4096];
    DWORD got = 0;
    while (WinHttpReadData(req, buf, sizeof buf, &got) && got > 0)
        fwrite(buf, 1, got, stdout);
    WinHttpCloseHandle(req);
    WinHttpCloseHandle(conn);
    WinHttpCloseHandle(session);
    return 0;
}
