/* Test the refill selector on live entries without walking the mock bin.  */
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
  static tcache_perthread_struct cache = {0};
  _Alignas (16) tcache_entry entries[2];
  tcache = &cache;
  tcache_key = 17;
  for (unsigned s = 12; s <= 27; ++s)
    {
      cache.shift = s;
      for (unsigned n = 0; n < UINT16_MAX; ++n)
        {
          cache.entries[0] = entries;
          cache.counts[0] = n;
          tcache_put_impl (&entries[1], 0, 1);
          assert (cache.counts[0] == n+1 && cache.entries[0] == &entries[1]);
          assert (entries[1].key == 17);
          uintptr_t link = (uintptr_t) entries ^ ((uintptr_t) &entries[1].next >> s);
          assert ((uintptr_t) entries[1].next == (n == 0 ? 0 : link));
        }
    }
  puts ("PASS refill 16 shifts, counts 0..65534");
}
