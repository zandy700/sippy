// Sippy's stand-in for NotProton's plugin host: the small API MacGameFix's engine fixes
// (mgf-engine.c) arm themselves through, provided inside the same library, so the fixes can be
// loaded into a game's Wine process with DYLD_INSERT_LIBRARIES alone.
//
// Implemented: log, on_first_image, symbol, symbol_name, count_pointers, swap_pointer.
// Not implemented (no fix Sippy arms needs them): bundle_short_version, patch, redirect.
//
// Part of Sippy -- https://github.com/zandy700/sippy
// SPDX-License-Identifier: GPL-3.0-or-later

#include "macgamefix/app/notproton-plugins/notproton_plugin.h"

#include <mach-o/dyld.h>
#include <mach-o/nlist.h>
#include <mach/mach.h>
#include <mach/mach_vm.h>
#include <pthread.h>
#include <stdarg.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>

static void host_log(const char *tag, const char *fmt, ...) {
    char line[1024];
    va_list ap;
    int n = snprintf(line, sizeof(line), "sippy-wine-hooks: %s: ", tag);
    if (n < 0 || n >= (int)sizeof(line)) return;
    va_start(ap, fmt);
    vsnprintf(line + n, sizeof(line) - (size_t)n, fmt, ap);
    va_end(ap);
    size_t len = strlen(line);
    if (len + 1 < sizeof(line)) { line[len++] = '\n'; line[len] = 0; }
    write(2, line, len);
}

// Watched images: call fn once, for the first image whose file name is `name` and whose path
// contains `path_contains`.
#define WATCHES 8
static struct watch {
    const char *name, *contains;
    np_image_fn fn;
    int done;
} watches[WATCHES];
static int nwatches;
static pthread_mutex_t watch_lock = PTHREAD_MUTEX_INITIALIZER;

static void image_added(const struct mach_header *mh, intptr_t slide) {
    Dl_info info;
    if (!dladdr(mh, &info) || !info.dli_fname) return;
    const char *path = info.dli_fname, *base = strrchr(path, '/');
    base = base ? base + 1 : path;
    pthread_mutex_lock(&watch_lock);
    for (int i = 0; i < nwatches; i++) {
        struct watch *w = &watches[i];
        if (w->done || strcmp(base, w->name) || (w->contains && !strstr(path, w->contains))) continue;
        w->done = 1;
        pthread_mutex_unlock(&watch_lock);
        w->fn((const struct mach_header_64 *)mh, slide, path);
        pthread_mutex_lock(&watch_lock);
    }
    pthread_mutex_unlock(&watch_lock);
}

static int host_on_first_image(const char *name, const char *path_contains, np_image_fn fn) {
    static int registered;
    if (!name || !fn) return 0;
    pthread_mutex_lock(&watch_lock);
    if (nwatches >= WATCHES) { pthread_mutex_unlock(&watch_lock); return 0; }
    watches[nwatches++] = (struct watch){name, path_contains, fn, 0};
    int first = !registered;
    registered = 1;
    pthread_mutex_unlock(&watch_lock);
    if (first) _dyld_register_func_for_add_image(image_added);  // also runs for images already loaded
    else {
        for (uint32_t i = 0; i < _dyld_image_count(); i++) image_added(_dyld_get_image_header(i), _dyld_get_image_vmaddr_slide(i));
    }
    return 1;
}

// The image's symbol table, from its __LINKEDIT as mapped.
static int symtab_of(const struct mach_header_64 *mh, intptr_t slide, const struct nlist_64 **syms, uint32_t *count,
                     const char **strings) {
    const struct load_command *lc = (const struct load_command *)(mh + 1);
    const struct symtab_command *st = NULL;
    const struct segment_command_64 *linkedit = NULL;
    for (uint32_t i = 0; i < mh->ncmds; i++, lc = (const struct load_command *)((const char *)lc + lc->cmdsize)) {
        if (lc->cmd == LC_SYMTAB) st = (const struct symtab_command *)lc;
        else if (lc->cmd == LC_SEGMENT_64 && !strcmp(((const struct segment_command_64 *)lc)->segname, "__LINKEDIT"))
            linkedit = (const struct segment_command_64 *)lc;
    }
    if (!st || !linkedit) return 0;
    uintptr_t base = (uintptr_t)linkedit->vmaddr + (uintptr_t)slide - (uintptr_t)linkedit->fileoff;
    *syms = (const struct nlist_64 *)(base + st->symoff);
    *count = st->nsyms;
    *strings = (const char *)(base + st->stroff);
    return 1;
}

static uintptr_t symtab_lookup(const struct mach_header_64 *mh, intptr_t slide, const char *name) {
    const struct nlist_64 *syms;
    const char *strings;
    uint32_t count;
    if (!mh || !name || !symtab_of(mh, slide, &syms, &count, &strings)) return 0;
    for (uint32_t i = 0; i < count; i++) {
        if ((syms[i].n_type & N_STAB) || (syms[i].n_type & N_TYPE) != N_SECT) continue;
        if (!strcmp(strings + syms[i].n_un.n_strx, name)) return (uintptr_t)syms[i].n_value + (uintptr_t)slide;
    }
    return 0;
}

static int host_count_pointers(const struct mach_header_64 *mh, intptr_t slide, uintptr_t value, uintptr_t **first);

// Wine builds that keep their syscall table static (Proton's, among them GameHub's) do not export
// KeServiceDescriptorTable, which MacGameFix's fixes find the table by. The table is an array of
// function pointers in syscall order, which is alphabetical: NtAcceptConnectPort is first. Find
// that entry and take every following word that points into the image's __TEXT.
static struct {
    void **table;
    uintptr_t *counters;
    uint32_t limit;
    unsigned char *arguments;
} found_service_table;

static uintptr_t service_table(const struct mach_header_64 *mh, intptr_t slide) {
    const struct load_command *lc = (const struct load_command *)(mh + 1);
    uintptr_t text_lo = 0, text_hi = 0, first = symtab_lookup(mh, slide, "_NtAcceptConnectPort"), *slot = NULL;
    if (found_service_table.table) return (uintptr_t)&found_service_table;
    for (uint32_t i = 0; i < mh->ncmds; i++, lc = (const struct load_command *)((const char *)lc + lc->cmdsize)) {
        const struct segment_command_64 *seg = (const struct segment_command_64 *)lc;
        if (lc->cmd == LC_SEGMENT_64 && !strcmp(seg->segname, "__TEXT")) {
            text_lo = (uintptr_t)seg->vmaddr + (uintptr_t)slide;
            text_hi = text_lo + seg->vmsize;
        }
    }
    if (!first || !text_lo || host_count_pointers(mh, slide, first, &slot) != 1 || !slot) return 0;
    uint32_t n = 0;
    while (n < 4096 && slot[n] >= text_lo && slot[n] < text_hi) n++;
    if (n < 64) return 0;
    found_service_table.table = (void **)slot;
    found_service_table.limit = n;
    return (uintptr_t)&found_service_table;
}

static uintptr_t host_symbol(const struct mach_header_64 *mh, intptr_t slide, const char *name) {
    uintptr_t at = symtab_lookup(mh, slide, name);
    if (!at && name && !strcmp(name, "_KeServiceDescriptorTable")) at = service_table(mh, slide);
    return at;
}

static const char *host_symbol_name(const struct mach_header_64 *mh, intptr_t slide, uintptr_t addr) {
    const struct nlist_64 *syms;
    const char *strings, *best = NULL;
    uint32_t count;
    uintptr_t best_at = 0;
    if (!mh || !symtab_of(mh, slide, &syms, &count, &strings)) return NULL;
    for (uint32_t i = 0; i < count; i++) {
        if ((syms[i].n_type & N_STAB) || (syms[i].n_type & N_TYPE) != N_SECT) continue;
        uintptr_t at = (uintptr_t)syms[i].n_value + (uintptr_t)slide;
        if (at <= addr && at >= best_at) { best_at = at; best = strings + syms[i].n_un.n_strx; }
    }
    return best;
}

// Pointer-sized words equal to `value` in the image's data segments (its __got among them).
static int host_count_pointers(const struct mach_header_64 *mh, intptr_t slide, uintptr_t value, uintptr_t **first) {
    const struct load_command *lc = (const struct load_command *)(mh + 1);
    int n = 0;
    if (first) *first = NULL;
    for (uint32_t i = 0; i < mh->ncmds; i++, lc = (const struct load_command *)((const char *)lc + lc->cmdsize)) {
        const struct segment_command_64 *seg = (const struct segment_command_64 *)lc;
        if (lc->cmd != LC_SEGMENT_64 || !strcmp(seg->segname, "__TEXT") || !strcmp(seg->segname, "__LINKEDIT") ||
            !strcmp(seg->segname, "__PAGEZERO") || !seg->vmsize)
            continue;
        uintptr_t *p = (uintptr_t *)((uintptr_t)seg->vmaddr + (uintptr_t)slide);
        uintptr_t *end = (uintptr_t *)((uintptr_t)seg->vmaddr + (uintptr_t)slide + seg->vmsize);
        for (; p < end; p++)
            if (*p == value) {
                if (!n && first) *first = p;
                n++;
            }
    }
    return n;
}

static int host_swap_pointer(uintptr_t *slot, uintptr_t expect, uintptr_t value) {
    mach_vm_address_t page = (mach_vm_address_t)slot & ~(mach_vm_address_t)(getpagesize() - 1);
    mach_vm_address_t region = page;
    mach_vm_size_t size = 0;
    vm_region_basic_info_data_64_t info;
    mach_msg_type_number_t cnt = VM_REGION_BASIC_INFO_COUNT_64;
    mach_port_t obj;
    vm_prot_t prot = VM_PROT_READ | VM_PROT_WRITE;
    if (mach_vm_region(mach_task_self(), &region, &size, VM_REGION_BASIC_INFO_64, (vm_region_info_t)&info, &cnt, &obj) ==
        KERN_SUCCESS)
        prot = info.protection;
    if (!(prot & VM_PROT_WRITE) &&
        mach_vm_protect(mach_task_self(), page, (mach_vm_size_t)getpagesize() * 2, 0, VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY))
        return 0;
    int ok = __atomic_compare_exchange_n(slot, &expect, value, 0, __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE);
    if (!(prot & VM_PROT_WRITE)) mach_vm_protect(mach_task_self(), page, (mach_vm_size_t)getpagesize() * 2, 0, prot);
    return ok;
}

static int host_bundle_short_version(const char *image_path, char *out, size_t len) {
    (void)image_path; (void)out; (void)len;
    return 0;
}
static int host_patch(const char *tag, const char *patches) {
    (void)patches;
    host_log(tag, "patch is not supported by Sippy's host");
    return 0;
}
static int host_redirect(const struct mach_header_64 *mh, intptr_t slide, const char *symbol, uintptr_t replacement,
                         uintptr_t *original) {
    (void)mh; (void)slide; (void)symbol; (void)replacement; (void)original;
    return 0;
}

static const struct np_plugin_api host_api = {
    NP_PLUGIN_API_VERSION, host_log, host_on_first_image, host_symbol, host_symbol_name, host_count_pointers,
    host_swap_pointer, host_bundle_short_version, host_patch, host_redirect,
};

__attribute__((visibility("default"))) const struct np_plugin_api *np_plugin_api_get(unsigned version) {
    return version == NP_PLUGIN_API_VERSION ? &host_api : NULL;
}
