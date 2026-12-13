/* EpicGamesLauncher.exe stand-in for Epic games that Sippy starts through Legendary.
 * Some launchers (Rockstar's) check that their parent is Epic's launcher and keep
 * a handle to it. This starts the rest of the command line as a child and stays
 * alive until it exits, returning its exit code.
 * Build: tools/epic-parent/build.sh (mingw-w64). License: same as Sippy. */
#include <windows.h>

static const WCHAR *skip_arg0(const WCHAR *p) {
    if (*p == L'"') { p++; while (*p && *p != L'"') p++; if (*p) p++; }
    else { while (*p && *p != L' ' && *p != L'\t') p++; }
    while (*p == L' ' || *p == L'\t') p++;
    return p;
}

int WINAPI wWinMain(HINSTANCE h, HINSTANCE prev, PWSTR cmd, int show) {
    (void)h; (void)prev; (void)cmd; (void)show;
    const WCHAR *rest = skip_arg0(GetCommandLineW());
    if (!*rest) return 2;
    size_t n = lstrlenW(rest) + 1;
    WCHAR *line = HeapAlloc(GetProcessHeap(), 0, n * sizeof(WCHAR));
    if (!line) return 3;
    lstrcpyW(line, rest);
    STARTUPINFOW si;
    ZeroMemory(&si, sizeof si);
    si.cb = sizeof si;
    PROCESS_INFORMATION pi;
    if (!CreateProcessW(NULL, line, NULL, NULL, FALSE, 0, NULL, NULL, &si, &pi)) return 3;
    CloseHandle(pi.hThread);
    WaitForSingleObject(pi.hProcess, INFINITE);
    DWORD code = 0;
    GetExitCodeProcess(pi.hProcess, &code);
    CloseHandle(pi.hProcess);
    return (int)code;
}
