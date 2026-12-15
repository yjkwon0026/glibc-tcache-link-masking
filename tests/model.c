/* Compile the extracted helpers separately from the fixed timing loop. */
#include <stdint.h>
#include <stddef.h>
#include <stdlib.h>

#define TCACHE_MAX_BINS 64
#define chunk2mem(p) (p)
#define aligned_OK(e) ((uintptr_t) (e) % 16 == 0)
#define malloc_printerr(s) abort ()
typedef void *mchunkptr;
#include "helpers.h"

static tcache_perthread_struct cache;

void init_cache (unsigned int shift)
{
  tcache = &cache;
  tcache_key = 17;
#ifdef TCACHE_TLS_SHIFT
  tcache_store_shift (shift);
#elif defined TCACHE_SHIFT
  cache.shift = shift;
#else
  (void) shift;
#endif
}

void insert (void *entry, size_t bin)
{
  tcache_put (entry, bin);
}

void *remove_head (size_t bin)
{
  return tcache_get (bin);
}

void verify_empty (void)
{
  for (size_t i = 0; i < TCACHE_MAX_BINS; ++i)
    if (cache.counts[i] || cache.entries[i])
      abort ();
}
