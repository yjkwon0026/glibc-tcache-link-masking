/* Test-only value wrappers for the extracted glibc 2.39 helpers. The
   unsigned arguments force the compiler to perform uint16_t conversion. */
#include <stdint.h>
#include <stdlib.h>
#define TCACHE_MAX_BINS 64
#define chunk2mem(p) (p)
#define aligned_OK(e) ((uintptr_t) (e) % 16 == 0)
#define malloc_printerr(s) abort ()
typedef void *mchunkptr;
#include "helpers.h"

uintptr_t mask (uintptr_t word, unsigned shift)
{
  return safe_link_mask (word, shift);
}

uintptr_t head (uintptr_t word, unsigned n)
{
  return tcache_head_link (word, n);
}

uintptr_t put (uintptr_t word, unsigned n)
{
  return tcache_put_link (word, n, 0);
}

uintptr_t refill (uintptr_t word, unsigned n)
{
  return tcache_put_link (word, n, 1);
}

uintptr_t selector (uintptr_t word)
{
  return TCACHE_SHIFT (word);
}

uintptr_t arena (uintptr_t value)
{
  struct { unsigned fastbin_shift; } tmp, *av = &tmp;
  uintptr_t address = value;
#include "arena.h"
  return tmp.fastbin_shift;
}
