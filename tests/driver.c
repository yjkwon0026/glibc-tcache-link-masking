/* Live model entries only. The same driver.o measures every helper pair. */
#define _GNU_SOURCE
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>

enum { BINS = 64, DEPTH = 7, ROUNDS = 12000, WARMUP = 600 };
extern void init_cache (unsigned int);
extern void insert (void *, size_t);
extern void *remove_head (size_t);
extern void verify_empty (void);

static uint64_t now (void)
{
  struct timespec ts;
  if (clock_gettime (CLOCK_MONOTONIC_RAW, &ts))
    abort ();
  return ts.tv_sec * 1000000000ULL + ts.tv_nsec;
}

int main (int argc, char **argv)
{
  if (argc != 2)
    return 2;
  char *end;
  long depth = strtol (argv[1], &end, 10);
  if (*end || end == argv[1] || (depth != 1 && depth != 7 && depth != 0))
    return 2;
  void *entries[BINS][DEPTH];
  unsigned int lengths[BINS];
  unsigned int total = 0;
  unsigned char *pool = aligned_alloc (64, BINS * DEPTH * 64);
  if (!pool)
    return 1;
  for (unsigned int i = 0; i < BINS; ++i)
    {
      lengths[i] = depth ? (unsigned int) depth : 1 + (i * 11) % DEPTH;
      total += lengths[i];
      for (unsigned int j = 0; j < lengths[i]; ++j)
        entries[i][j] = pool + 64 * (DEPTH * i + j);
    }

  uint64_t put = 0, get = 0;
  for (int round = -WARMUP; round < ROUNDS; ++round)
    {
      init_cache (12 + ((unsigned int) round & 15));
      uint64_t start = now ();
      for (unsigned int i = 0; i < BINS; ++i)
        for (unsigned int j = 0; j < lengths[i]; ++j)
          insert (entries[i][j], i);
      uint64_t middle = now ();
      for (unsigned int i = 0; i < BINS; ++i)
        for (unsigned int j = lengths[i]; j; --j)
          entries[i][j - 1] = remove_head (i);
      uint64_t finish = now ();
      if (round >= 0)
        {
          put += middle - start;
          get += finish - middle;
        }
      if (round == -WARMUP || round == ROUNDS - 1)
        {
          verify_empty ();
          for (unsigned int i = 0; i < BINS; ++i)
            for (unsigned int j = 0; j < lengths[i]; ++j)
              if (entries[i][j] != pool + 64 * (DEPTH * i + j))
                abort ();
        }
    }
  printf ("%u,%lu,%lu\n", total * ROUNDS, put, get);
  free (pool);
  return 0;
}
