/* Forward-only synthetic values for test_fixture.py. No pointer dereferences. */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#define TCACHE_MAX_BINS 64
#define chunk2mem(p) (p)
#define aligned_OK(e) ((uintptr_t)(e) % 16 == 0)
#define malloc_printerr(s) abort()
typedef void *mchunkptr;
#include "helpers.h"

#ifdef VARIABLE
enum { selectors = 16 };
#else
enum { selectors = 1 };
#endif

static uintptr_t store(unsigned kind, unsigned x, unsigned k, unsigned j)
{
    const uintptr_t field = (UINT64_C(1) << 32) + x * 4096u;
    uintptr_t next = 0;
    if (kind == 1 || kind == 2)
        next = (UINT64_C(1) << 24) + 16u * (kind == 1 ? j : x);
    else if (kind == 3)
        next = field + 80u;
#ifdef VARIABLE
    uintptr_t value = PROTECT_PTR(field, next, 12u + k);
#else
    (void)k;
    uintptr_t value = PROTECT_PTR(field, next);
#endif
#ifdef NULL_STORE
    return tcache_put_link(value, kind != 0, 0);
#else
    return value;
#endif
}

int main(void)
{
    for (unsigned kind = 0; kind < 4; ++kind)
        for (unsigned x = 0; x < 256; ++x)
            for (unsigned k = 0; k < selectors; ++k)
                for (unsigned j = 0; j < (kind == 1 ? 64u : 1u); ++j) {
                    uintptr_t value = store(kind, x, k, j);
                    if (fwrite(&value, sizeof value, 1, stdout) != 1)
                        return EXIT_FAILURE;
                }
    return fflush(stdout) == EOF;
}
