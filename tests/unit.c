/* Use only live, aligned model entries and the extracted glibc helpers. */
#include <assert.h>
#include <stdint.h>
#include <stdlib.h>
#include <stdio.h>
#define TCACHE_MAX_BINS 64
#define chunk2mem(p) (p)
#define aligned_OK(e) ((uintptr_t)(e) % 16 == 0)
#define malloc_printerr(s) abort()
typedef void *mchunkptr;
#include "helpers.h"

static tcache_perthread_struct cache;
static _Alignas(16) tcache_entry entries[32];

static void verify(int n, int removed) {
    unsigned left = n - (removed >= 0);
    assert(cache.counts[0] == left);
    tcache_entry *p = cache.entries[0];
    for (int i = n-1; i >= 0; --i) {
        if (i == removed) continue;
        assert(p == &entries[i] && p->key == tcache_key);
        if (left == 1) assert(p->next == NULL);
        p = tcache_next(p, left--, cache.shift);
    }
    assert(!p && !left);
}

static void exercise(int n, int at) {
    for (int i = 0; i < n; ++i) tcache_put(&entries[i], 0);
    verify(n, -1);
    /* On live test objects only, prove count determines the end. */
    entries[0].next = &entries[31];
    assert(tcache_next(&entries[0], 1, cache.shift) == NULL);
    tcache_entry **ep = at == n-1 ? &cache.entries[0] : &entries[at+1].next;
    assert(tcache_get_n(0, ep, at+1) == &entries[at]);
    assert(entries[at].key == 0);
    if (at != 0) entries[0].next = NULL;
    verify(n, at);
    if (at != 0) entries[0].next = &entries[31];
    for (int i = n-1; i >= 0; --i)
        if (i != at) assert(tcache_get(0) == &entries[i]);
    assert(!cache.counts[0] && !cache.entries[0]);
}

int main(void) {
    tcache = &cache;
    tcache_key = 42;
    assert(sizeof(cache) == 648 && sizeof(entries[0]) == 16);
    for (unsigned byte = 0; byte < 256; ++byte) {
        uintptr_t slot = (uintptr_t)byte << 8;
        assert(TCACHE_SHIFT(slot) == 12 + byte/16);
    }
    for (unsigned shift = 12; shift <= 27; ++shift) {
#ifdef TCACHE_TLS_SHIFT
        tcache_store_shift(shift);
        assert(cache.shift == shift && TCACHE_TLS_SHIFT == shift);
#else
        cache.shift = shift;
#endif
        for (int n = 1; n <= 32; ++n)
            for (int at = 0; at < n; ++at)
                exercise(n, at);
    }
    puts("PASS 256 byte values, 16 shifts, 8448 removal cases");
}
