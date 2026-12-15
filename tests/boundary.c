/* Exercise the real helpers on live objects up to the full uint16_t range.
   Compare against an independent C expression even for SHRX candidates.  */
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#define TCACHE_MAX_BINS 64
#define chunk2mem(p) (p)
#define aligned_OK(e) ((uintptr_t)(e) % 16 == 0)
#define malloc_printerr(s) abort()
typedef void *mchunkptr;
#include "helpers.h"

static tcache_perthread_struct cache;
static _Alignas(16) tcache_entry entries[UINT16_MAX];

static void check_bin(unsigned bin, unsigned depth) {
    for (unsigned i = 0; i < depth; ++i) {
        tcache_entry *e = &entries[i];
        tcache_put(e, bin);
        uintptr_t expected = i ? ((uintptr_t)&entries[i-1] ^
                                   ((uintptr_t)&e->next >> cache.shift)) : 0;
        assert((uintptr_t)e->next == expected);
        assert(cache.entries[bin] == e && cache.counts[bin] == i+1);
    }
    /* A different terminal word must not affect the post-pop head. */
    entries[0].next = &entries[depth-1];
    for (unsigned i = depth; i; --i) {
        assert(tcache_get(bin) == &entries[i-1]);
        assert(!entries[i-1].key && cache.counts[bin] == i-1);
        assert(cache.entries[bin] == (i > 1 ? &entries[i-2] : NULL));
    }
}

int main(void) {
    tcache = &cache;
    tcache_key = 17;
    for (unsigned s = 12; s <= 27; ++s) {
#ifdef TCACHE_TLS_SHIFT
        tcache_store_shift(s);
        assert(cache.shift == s && TCACHE_TLS_SHIFT == s);
#else
        cache.shift = s;
#endif
        for (unsigned bin = 0; bin < TCACHE_MAX_BINS; ++bin)
            check_bin(bin, 1 + bin % 7);
        check_bin(TCACHE_MAX_BINS-1, UINT16_MAX);
    }
    puts("PASS 16 shifts, 64 bins, all counts through 65535");
}
