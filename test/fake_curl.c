// Stand-in curl.exe: -s -m -X -H -d -w (%{http_code}, \n) and a URL.
// Prints body then -w output; exit 0 on any HTTP status, 7 on connect failure, 28 on timeout.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <windows.h>
#include <winhttp.h>

static const char *g_method = "GET";
static const char *g_body = NULL;
static const char *g_format = NULL;
static wchar_t g_headers[4096];
static int g_timeout_ms = 0;

static void append_header(const char *h) {
    wchar_t w[2048];
    MultiByteToWideChar(CP_UTF8, 0, h, -1, w, 2048);
    if (g_headers[0])
        wcscat(g_headers, L"\r\n");
    wcsncat(g_headers, w, (4096 - wcslen(g_headers) - 3));
}

static void write_utf8(HANDLE out, const void *data, DWORD len) {
    DWORD written = 0;
    WriteFile(out, data, len, &written, NULL);
}

static void emit_w(const char *fmt, DWORD status) {
    // \n escape and %{http_code}
    for (const char *p = fmt; *p; p++) {
        if (p[0] == '\\' && p[1] == 'n') {
            write_utf8(GetStdHandle(STD_OUTPUT_HANDLE), "\n", 1);
            p++;
            continue;
        }
        if (strncmp(p, "%{http_code}", 12) == 0) {
            char buf[16];
            int n = snprintf(buf, sizeof buf, "%lu", (unsigned long)status);
            write_utf8(GetStdHandle(STD_OUTPUT_HANDLE), buf, (DWORD)n);
            p += 11;
            continue;
        }
        write_utf8(GetStdHandle(STD_OUTPUT_HANDLE), p, 1);
    }
}

static int fail(const char *msg, int code) {
    fprintf(stderr, "curl: (%d) %s\n", code, msg);
    return code;
}

int main(int argc, char **argv) {
    const char *url = NULL;
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "-s") == 0) {
            continue;
        } else if (strcmp(argv[i], "-m") == 0 && i + 1 < argc) {
            g_timeout_ms = atoi(argv[++i]) * 1000;
        } else if (strcmp(argv[i], "-X") == 0 && i + 1 < argc) {
            g_method = argv[++i];
        } else if (strcmp(argv[i], "-H") == 0 && i + 1 < argc) {
            append_header(argv[++i]);
        } else if (strcmp(argv[i], "-d") == 0 && i + 1 < argc) {
            g_body = argv[++i];
        } else if (strcmp(argv[i], "-w") == 0 && i + 1 < argc) {
            g_format = argv[++i];
        } else if (argv[i][0] != '-') {
            url = argv[i];
        }
    }
    if (!url || strncmp(url, "http://", 7) != 0)
        return fail("only http:// URLs are supported", 1);

    const char *rest = url + 7;
    const char *slash = strchr(rest, '/');
    char host[256], path[1024];
    int port = 80;
    if (slash) {
        size_t hostlen = (size_t)(slash - rest);
        if (hostlen >= sizeof host) hostlen = sizeof host - 1;
        memcpy(host, rest, hostlen);
        host[hostlen] = 0;
        snprintf(path, sizeof path, "%s", slash);
    } else {
        snprintf(host, sizeof host, "%s", rest);
        snprintf(path, sizeof path, "/");
    }
    char *colon = strchr(host, ':');
    if (colon) {
        *colon = 0;
        port = atoi(colon + 1);
    }

    wchar_t whost[256], wpath[1024], wmethod[32];
    MultiByteToWideChar(CP_UTF8, 0, host, -1, whost, 256);
    MultiByteToWideChar(CP_UTF8, 0, path, -1, wpath, 1024);
    MultiByteToWideChar(CP_UTF8, 0, g_method, -1, wmethod, 32);

    HINTERNET session = WinHttpOpen(L"curl-mock/1.0", WINHTTP_ACCESS_TYPE_NO_PROXY, NULL, NULL, 0);
    if (!session) return fail("WinHttpOpen failed", 7);
    if (g_timeout_ms > 0)
        WinHttpSetTimeouts(session, g_timeout_ms, g_timeout_ms, g_timeout_ms, g_timeout_ms);
    HINTERNET conn = WinHttpConnect(session, whost, (INTERNET_PORT)port, 0);
    if (!conn) { WinHttpCloseHandle(session); return fail("could not connect", 7); }
    HINTERNET req = WinHttpOpenRequest(conn, wmethod, wpath, NULL, NULL, NULL, 0);
    if (!req) { WinHttpCloseHandle(conn); WinHttpCloseHandle(session); return fail("open request failed", 7); }

    DWORD bodylen = g_body ? (DWORD)strlen(g_body) : 0;
    BOOL ok = WinHttpSendRequest(req, g_headers[0] ? g_headers : NULL, (DWORD)-1L,
                                 (LPVOID)g_body, bodylen, bodylen, 0);
    if (ok)
        ok = WinHttpReceiveResponse(req, NULL);
    if (!ok) {
        DWORD err = GetLastError();
        WinHttpCloseHandle(req); WinHttpCloseHandle(conn); WinHttpCloseHandle(session);
        if (err == ERROR_WINHTTP_TIMEOUT) return fail("Operation timed out", 28);
        return fail("Failed to connect", 7);
    }

    DWORD status = 0, slen = sizeof status;
    WinHttpQueryHeaders(req, WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER, NULL, &status, &slen, NULL);

    char buf[8192];
    DWORD got = 0;
    while (WinHttpReadData(req, buf, sizeof buf, &got) && got > 0)
        write_utf8(GetStdHandle(STD_OUTPUT_HANDLE), buf, got);
    if (g_format)
        emit_w(g_format, status);

    WinHttpCloseHandle(req);
    WinHttpCloseHandle(conn);
    WinHttpCloseHandle(session);
    return 0;
}
