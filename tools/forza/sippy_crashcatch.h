// Sippy: a record of Forza Horizon 6's own fatal stop, for finding what failed.
//
// When FH6 gives up on an error it calls a small function that records the error and then writes to address 0
// on purpose (`mov dword ptr [0], 0`), which brings up "Forza Horizon 6 has hit an unexpected error", code
// FHE21, with the failed HRESULT as REASON_INFO in CrashReport.xml. Which call failed is not in that report,
// and the code that made it is encrypted on disk. This handler sees that one write first (it is added at the
// front of the vectored list), writes sippy-crash-<time>.txt next to CrashReport.xml and passes the exception
// on, so the game's own report and dialog are unchanged. The file has the registers, the thread's last error
// and NTSTATUS, the stack, which module every code address on it falls in, and the decrypted bytes before
// each return address into the game, to disassemble. Every other exception, the protection's 14,500
// invalid instructions a second among them, is passed on after one compare.
//
// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef SIPPY_CRASHCATCH_H
#define SIPPY_CRASHCATCH_H

#include <windows.h>
#include <stdio.h>

static BYTE *cc_base, *cc_end;
static volatile LONG cc_done;

static int cc_readable(const void *p, SIZE_T n)
{
    MEMORY_BASIC_INFORMATION m;
    const BYTE *a = p;
    while (n) {
        SIZE_T left;
        if (!VirtualQuery(a, &m, sizeof m) || m.State != MEM_COMMIT || (m.Protect & (PAGE_NOACCESS | PAGE_GUARD))) return 0;
        left = (SIZE_T)((BYTE *)m.BaseAddress + m.RegionSize - a);
        if (left >= n) return 1;
        a += left; n -= left;
    }
    return 1;
}

// "module+offset" for a code address, or 0 when it is in no module.
static int cc_where(ULONG_PTR v, char *out, int size)
{
    HMODULE m; char path[MAX_PATH]; const char *name;
    if (!GetModuleHandleExA(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                            (LPCSTR)v, &m)) return 0;
    if (!GetModuleFileNameA(m, path, sizeof path)) return 0;
    name = strrchr(path, '\\'); name = name ? name + 1 : path;
    snprintf(out, size, "%s+0x%llx", name, (unsigned long long)(v - (ULONG_PTR)m));
    return 1;
}

static void cc_hex(FILE *f, const BYTE *p, int n)
{
    int i;
    for (i = 0; i < n; i++) fprintf(f, "%02x", p[i]);
    fputc('\n', f);
}

// Stack words that point into a module, from `from` for `words` words.
static void cc_scan(FILE *f, const ULONG_PTR *from, int words, int dump_game_code)
{
    int i, dumped = 0; char w[300];
    for (i = 0; i < words; i++) {
        ULONG_PTR v;
        if (!cc_readable(from + i, sizeof *from)) { fprintf(f, "  (stack ends at +0x%x)\n", i * 8); return; }
        v = from[i];
        if (v < 0x10000 || !cc_where(v, w, sizeof w)) continue;
        fprintf(f, "  [%+5d] %016llx %s\n", i * 8, (unsigned long long)v, w);
        if (dump_game_code && dumped < 24 && (BYTE *)v > cc_base + 0x100 && (BYTE *)v < cc_end && cc_readable((BYTE *)v - 0x100, 0x100)) {
            fprintf(f, "          code before (0x100 bytes ending at the address): ");
            cc_hex(f, (BYTE *)v - 0x100, 0x100);
            dumped++;
        }
    }
}

static LONG CALLBACK cc_handler(EXCEPTION_POINTERS *e)
{
    EXCEPTION_RECORD *r = e->ExceptionRecord;
    CONTEXT *c = e->ContextRecord;
    static const BYTE fatal_write[] = { 0xc7, 0x04, 0x25, 0, 0, 0, 0, 0, 0, 0, 0 };   // mov dword ptr [0], 0
    char path[MAX_PATH + 64], dir[MAX_PATH]; SYSTEMTIME t; FILE *f; ULONG_PTR rsp;
    // Read before any call here can change them.
    BYTE *teb = (BYTE *)NtCurrentTeb();
    DWORD last_error = *(DWORD *)(teb + 0x68), last_status = *(DWORD *)(teb + 0x1250);

    if (r->ExceptionCode != EXCEPTION_ACCESS_VIOLATION) return EXCEPTION_CONTINUE_SEARCH;
    if (r->NumberParameters < 2 || r->ExceptionInformation[0] != 1 || r->ExceptionInformation[1] != 0) return EXCEPTION_CONTINUE_SEARCH;
    if ((BYTE *)c->Rip < cc_base || (BYTE *)c->Rip >= cc_end || !cc_readable((void *)c->Rip, sizeof fatal_write)) return EXCEPTION_CONTINUE_SEARCH;
    if (memcmp((void *)c->Rip, fatal_write, sizeof fatal_write) || InterlockedExchange(&cc_done, 1)) return EXCEPTION_CONTINUE_SEARCH;

    if (!GetEnvironmentVariableA("LOCALAPPDATA", dir, sizeof dir)) return EXCEPTION_CONTINUE_SEARCH;
    GetLocalTime(&t);
    snprintf(path, sizeof path, "%s\\ForzaHorizon6\\sippy-crash-%04d%02d%02d-%02d%02d%02d.txt", dir,
             t.wYear, t.wMonth, t.wDay, t.wHour, t.wMinute, t.wSecond);
    if (!(f = fopen(path, "w"))) return EXCEPTION_CONTINUE_SEARCH;

    rsp = c->Rsp;
    fprintf(f, "Sippy record of Forza Horizon 6's fatal stop (FHE21)\n");
    fprintf(f, "game base %p, stop at +0x%llx, thread %lu\n", cc_base, (unsigned long long)((BYTE *)c->Rip - cc_base),
            GetCurrentThreadId());
    // The stop function keeps its first argument (ecx, the error) at [rsp+0x30] after `sub rsp, 0x28`.
    if (cc_readable((void *)(rsp + 0x30), 4)) fprintf(f, "error argument [rsp+0x30]: 0x%08lx\n", *(DWORD *)(rsp + 0x30));
    fprintf(f, "TEB LastErrorValue %lu, LastStatusValue 0x%08lx\n", last_error, last_status);
    fprintf(f, "rax %016llx rbx %016llx rcx %016llx rdx %016llx\n", c->Rax, c->Rbx, c->Rcx, c->Rdx);
    fprintf(f, "rsi %016llx rdi %016llx rbp %016llx rsp %016llx\n", c->Rsi, c->Rdi, c->Rbp, c->Rsp);
    fprintf(f, "r8  %016llx r9  %016llx r10 %016llx r11 %016llx\n", c->R8, c->R9, c->R10, c->R11);
    fprintf(f, "r12 %016llx r13 %016llx r14 %016llx r15 %016llx\n", c->R12, c->R13, c->R14, c->R15);
    fprintf(f, "\nStack from rsp up (callers):\n");
    cc_scan(f, (ULONG_PTR *)rsp, 4096, 1);
    // Below rsp is what ran before the stop: the failed call's own frames, where the exception dispatch has not
    // written over them yet.
    fprintf(f, "\nStack below rsp (older, partly overwritten by the exception dispatch):\n");
    if (cc_readable((void *)(rsp - 0x8000), 0x8000)) cc_scan(f, (ULONG_PTR *)(rsp - 0x8000), 0x1000, 0);
    fclose(f);
    return EXCEPTION_CONTINUE_SEARCH;
}

static const char *crashcatch_install(void)
{
    IMAGE_DOS_HEADER *d = (IMAGE_DOS_HEADER *)GetModuleHandleA(NULL);
    IMAGE_NT_HEADERS64 *nt;
    char v[8];
    if (GetEnvironmentVariableA("SIPPY_FH6_CRASHCATCH", v, sizeof v) == 1 && v[0] == '0') return "off (SIPPY_FH6_CRASHCATCH=0)";
    if (!d) return "no game module";
    nt = (IMAGE_NT_HEADERS64 *)((BYTE *)d + d->e_lfanew);
    cc_base = (BYTE *)d;
    cc_end = cc_base + nt->OptionalHeader.SizeOfImage;
    return AddVectoredExceptionHandler(1, cc_handler) ? "on" : "could not be added";
}

#endif
