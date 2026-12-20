/* Untimed regression test for glibc 2.44 large-bin insertion and reuse.
   Run one bin per fresh process with tcache_count >= 6 and a raised limit.  */
#include <assert.h>
#include <gnu/libc-version.h>
#include <malloc.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

int
main (int argc, char **argv)
{
  assert (argc == 2 && strcmp (gnu_get_libc_version (), "2.44") == 0);
  unsigned int shift = atoi (argv[1]);
  assert (shift >= 10 && shift <= 21);
  assert (mallopt (M_MMAP_THRESHOLD, 8 * 1024 * 1024));
  const size_t base = (size_t) 1 << shift;
  /* Insert at both ends and between existing nodes.  Equal sizes are LIFO.  */
  const size_t offset[] = { 320, 128, 640, 192, 320, 480 };
  const unsigned int pop[] = { 2, 4, 1, 0, 5, 3 };
  void *slots[6];
  uintptr_t original[6];
  for (int i = 0; i < 6; ++i)
    {
      slots[i] = malloc (base + offset[i]);
      assert (slots[i] != NULL);
      original[i] = (uintptr_t) slots[i];
    }
  for (int i = 0; i < 6; ++i)
    free (slots[i]);

  /* A miss between two sizes must leave the cached entries available.  */
  void *other = malloc (base + 256);
  assert (other != NULL);
  for (int i = 0; i < 6; ++i)
    {
      const unsigned int k = pop[i];
      size_t n = base + offset[k];
      unsigned char *p = i % 2 ? calloc (1, n) : malloc (n);
      assert (p != NULL && (uintptr_t) p == original[k]);
      if (i % 2)
        assert (p[0] == 0 && p[n - 1] == 0);
      slots[k] = p;
    }
  for (int i = 5; i >= 0; --i)
    free (slots[i]);
  free (other);
  return 0;
}
