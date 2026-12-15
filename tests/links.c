/* Exercise the real inline fastbin helpers on live, aligned model entries. */
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#define MALLOC_ALIGNMENT 16u
#define CHUNK_HDR_SZ 16u
#define malloc_printerr(message) abort ()
#define MALLOC_ALIGN_MASK 15u
#define misaligned_chunk(p) ((uintptr_t) (p) & 15u)
#define NFASTBINS 10
typedef struct malloc_chunk {
  size_t size[2];
  struct malloc_chunk *fd;
  uintptr_t pad;
} *mchunkptr;
typedef mchunkptr mfastbinptr;
typedef struct arena {
  unsigned int fastbin_shift;
  mchunkptr fastbinsY[NFASTBINS], fastbin_tail[NFASTBINS];
} *mstate;
#include "links.h"

int main (void)
{
  _Alignas (16) struct malloc_chunk nodes[65] = {0};
  struct arena test = {0};
  const uintptr_t words[] = {0, 1, UINTPTR_MAX, UINTPTR_MAX/3, UINTPTR_MAX/3*2, UINTPTR_MAX/2+1};
  for (unsigned int s = 12; s <= 27; ++s)
    for (unsigned int i = 0; i < NFASTBINS; ++i)
      {
        test.fastbin_shift = s;
        mchunkptr top = NULL;
        for (size_t j = 0; j < 65; ++j)
          {
            mchunkptr p = &nodes[j];
            uintptr_t expected = top ? (uintptr_t) top ^ ((uintptr_t)&p->fd >> s) : 0;
            top = fastbin_link (&test, i, p, top);
            assert ((uintptr_t) p->fd == expected);
            assert (fastbin_ptr (top) == p);
#ifdef CHECK_FASTBIN_HEAD
            for (size_t k = 0; k < 65; ++k)
              assert (fastbin_is_head (top, &nodes[k]) == (j == k));
            assert (!fastbin_is_head (NULL, p));
#endif
#ifdef TERMINAL_PLUS_MASK
            assert ((uintptr_t) top == (uintptr_t) p + (j == 0 ? 15 : 0));
            assert (!fastbin_misaligned (top));
            for (unsigned tag = 0; tag < 16; ++tag)
              {
                uintptr_t raw = (uintptr_t) p + tag;
                assert (!!fastbin_misaligned ((mchunkptr) raw) == (tag != 0 && tag != 15));
              }
#elif defined TERMINAL_MINUS_ONE
            assert ((uintptr_t) top == (uintptr_t) p - (j == 0));
            for (unsigned bit = 0; bit < 4; ++bit)
              {
                uintptr_t value = (uintptr_t) top ^ ((uintptr_t) 1 << bit);
                assert (misaligned_chunk (fastbin_ptr ((mchunkptr) value)));
              }
#endif
          }
        for (size_t j = 64; j; --j)
          {
            assert (fastbin_ptr (top) == &nodes[j]);
            top = fastbin_next (&test, i, top);
          }
        assert (fastbin_ptr (top) == nodes);
        for (size_t n = 0; n < sizeof words / sizeof *words; ++n)
          {
            nodes[0].fd = (mchunkptr) words[n];
            assert (fastbin_next (&test, i, top) == NULL);
          }
      }
  puts ("PASS 16 shifts x 10 bins x 65 entries, 6 terminal words");
}
