/* Model a chunk header narrower than the alignment of user data.  */
#include <assert.h>
#include <stdlib.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#define MALLOC_ALIGNMENT 32u
#define MALLOC_ALIGN_MASK 31u
#define CHUNK_HDR_SZ 16u
#define misaligned_chunk(p) (((uintptr_t) (p) + CHUNK_HDR_SZ) & MALLOC_ALIGN_MASK)
#define malloc_printerr(s) abort ()
typedef struct malloc_chunk {
  size_t size[2];
  struct malloc_chunk *fd;
  uintptr_t pad;
} *mchunkptr;
typedef struct arena {
  unsigned int fastbin_shift;
} *mstate;
#include "links.h"

int main (void)
{
  _Alignas (32) struct {
    unsigned char prefix[16];
    struct malloc_chunk node[3];
  } storage = {0};
  struct arena arena = {0};
  mchunkptr p = &storage.node[0], q = &storage.node[1];
  assert (!misaligned_chunk (p) && !misaligned_chunk (q));
  assert (fastbin_ptr (NULL) == NULL);
  for (unsigned int shift = 12; shift <= 27; ++shift)
    {
      arena.fastbin_shift = shift;
      mchunkptr last = fastbin_link (&arena, 0, p, NULL);
      assert (p->fd == NULL && fastbin_ptr (last) == p);
      assert (misaligned_chunk (last) == MALLOC_ALIGN_MASK);
      mchunkptr head = fastbin_link (&arena, 0, q, last);
      assert (head == q && fastbin_next (&arena, 0, head) == last);
      p->fd = q;
      assert (!fastbin_next (&arena, 0, last));
      for (unsigned bits = 0; bits < MALLOC_ALIGNMENT; ++bits)
        {
          mchunkptr raw = (mchunkptr) ((uintptr_t) p + bits);
          int bad = bits != 0 && bits != MALLOC_ALIGN_MASK;
#ifdef TERMINAL_PLUS_MASK
          assert (!!fastbin_misaligned (raw) == bad);
#else
          assert (!!misaligned_chunk (fastbin_ptr (raw)) == bad);
#endif
        }
    }
  puts ("PASS model with 16-byte headers and 32-byte payload alignment");
}
