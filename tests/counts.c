/* Verify each full-width mask on the complete domain of the bin count. */
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#define TCACHE_MAX_BINS 64
#define chunk2mem(p) (p)
#define aligned_OK(e) ((uintptr_t) (e) % 16 == 0)
#define malloc_printerr(s) abort ()
typedef void *mchunkptr;
#include "helpers.h"

int main (void)
{
  const uintptr_t patterns[] = {0, 1, UINTPTR_MAX, UINTPTR_MAX / 3,
                                UINTPTR_MAX / 3 * 2, UINTPTR_MAX / 2 + 1};
  for (unsigned n = 0; n <= UINT16_MAX; ++n)
    for (unsigned i = 0; i < sizeof patterns / sizeof *patterns; ++i)
      {
        uintptr_t value = patterns[i];
#ifdef TCACHE_TEST_REFILL
        assert (tcache_put_link (value, n, 0) == (n == 0 ? 0 : value));
        assert (tcache_put_link (value, n, 1) == (n == 0 ? 0 : value));
#else
        assert (tcache_put_link (value, n) == (n == 0 ? 0 : value));
#endif
        assert (tcache_head_link (value, n) == (n <= 1 ? 0 : value));
      }
  puts ("PASS 65536 counts, six 64-bit patterns, both link selections");
}
