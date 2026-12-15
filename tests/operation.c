/* Single-threaded link model. The same driver and live storage serve every
   build. No allocation, locking or arena initialization is timed. */
#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#define MALLOC_ALIGNMENT 16u
#define CHUNK_HDR_SZ 16u
#define malloc_printerr(message) abort ()
#define MALLOC_ALIGN_MASK 15u
#define misaligned_chunk(p) ((uintptr_t) (p) & 15u)
#define NFASTBINS 10
enum { ARENAS = 16, BINS = 9, MAX_DEPTH = 64, CAPACITY = ARENAS * BINS * MAX_DEPTH };
typedef struct malloc_chunk {
  size_t size[2];
  struct malloc_chunk *fd;
  uintptr_t pad;
} *mchunkptr;
typedef mchunkptr mfastbinptr;
#ifndef FASTBIN_SHIFT_TYPE
# define FASTBIN_SHIFT_TYPE unsigned int
#endif
typedef struct arena {
  FASTBIN_SHIFT_TYPE fastbin_shift;
  mchunkptr fastbinsY[NFASTBINS], fastbin_tail[NFASTBINS];
} *mstate;
struct input {
  unsigned depth[BINS];
  struct arena av[ARENAS];
  _Alignas (16) struct malloc_chunk nodes[CAPACITY];
  mchunkptr popped[CAPACITY];
};

#ifdef DRIVER

typedef void kernel (struct input *);
struct model {
  const char *name;
  kernel *put, *get;
};
#define MODEL(i, name) extern kernel put_##i, get_##i;
#include "models.h"
#undef MODEL
static const struct model models[] = {
#define MODEL(i, name) { name, put_##i, get_##i },
#include "models.h"
#undef MODEL
};
static const size_t count = sizeof models / sizeof models[0];
static struct input data;

static unsigned
prepare (unsigned depth)
{
  static const unsigned mixed[] = {1, 7, 64};
  unsigned total = 0;
  memset (&data, 0, sizeof data);
  for (unsigned i = 0; i < ARENAS; ++i)
    data.av[i].fastbin_shift = 12 + i;
  for (unsigned b = 0; b < BINS; ++b)
    {
      data.depth[b] = depth ? depth : mixed[b % 3];
      total += data.depth[b];
    }
  return total * ARENAS;
}

static void
verify (unsigned pairs, int stock)
{
  unsigned pos = 0;
  for (unsigned i = 0; i < ARENAS; ++i)
    for (unsigned b = 0; b < BINS; ++b)
      {
        unsigned n = data.depth[b];
        mchunkptr *tail = &data.nodes[pos].fd;
        if (data.av[i].fastbinsY[b] || data.av[i].fastbin_tail[b]
            || (uintptr_t) *tail != (stock ? (uintptr_t) tail >> 12 : 0))
          abort ();
        for (unsigned j = 0; j < n; ++j)
          if (data.popped[pos + j] != &data.nodes[pos + n - j - 1])
            abort ();
        pos += n;
      }
  if (pos != pairs)
    abort ();
}

static uint64_t
now (void)
{
  struct timespec ts;
  if (clock_gettime (CLOCK_MONOTONIC_RAW, &ts))
    abort ();
  return ts.tv_sec * UINT64_C (1000000000) + ts.tv_nsec;
}

static void
sample (unsigned id, unsigned depth, unsigned batches)
{
  const struct model *m = &models[id];
  unsigned pairs = prepare (depth);
  for (unsigned j = 0; j < 4; ++j)
    {
      m->put (&data);
      m->get (&data);
    }
  verify (pairs, id < 2);
  if (!batches)
    return;
  uint64_t put = 0, get = 0;
  for (unsigned j = 0; j < batches; ++j)
    {
      uint64_t begin = now ();
      m->put (&data);
      uint64_t middle = now ();
      m->get (&data);
      uint64_t end = now ();
      put += middle - begin;
      get += end - middle;
    }
  verify (pairs, id < 2);
  printf ("%s,%u,%" PRIu64 ",%" PRIu64 ",%" PRIu64 "\n",
          m->name, depth, (uint64_t) pairs * batches, put, get);
  fflush (stdout);
}

int
main (int argc, char **argv)
{
  if (argc != 2 || (strcmp (argv[1], "--check") && strcmp (argv[1], "--run")))
    return 2;
  const unsigned depths[] = {1, 7, 64, 0};
  for (unsigned i = 0; i < count; ++i)
    for (unsigned j = 0; j < 4; ++j)
      sample (i, depths[j], 0);
  if (!strcmp (argv[1], "--check"))
    {
      printf ("PASS %zu models, shifts 12..27, depths 1/7/64/mixed\n", count);
      return 0;
    }
  for (unsigned i = 0; i < count; ++i)
    printf ("%s%s", i ? "," : "", models[i].name);
  puts ("");
  fflush (stdout);
  unsigned id, depth, batches;
  int n;
  while ((n = scanf ("%u %u %u", &id, &depth, &batches)) == 3)
    {
      if (id >= count || !batches || batches > 1000000
          || (depth && depth != 1 && depth != 7 && depth != 64))
        return 2;
      sample (id, depth, batches);
    }
  return n == EOF && !ferror (stdin) ? 0 : 2;
}

#else

#include "links.h"
#ifdef STOCK
static inline mchunkptr
fastbin_link (mstate av, unsigned int idx, mchunkptr p, mchunkptr old)
{
  (void) av;
  (void) idx;
  p->fd = PROTECT_PTR (&p->fd, old);
  return p;
}
#define fastbin_next(av, idx, raw) REVEAL_PTR ((raw)->fd)
#define fastbin_ptr(raw) (raw)
#endif

void
PUT (struct input *s)
{
  mchunkptr p = s->nodes;
  for (unsigned i = 0; i < ARENAS; ++i)
    for (unsigned b = 0; b < BINS; ++b)
      {
        mstate av = &s->av[i];
        mchunkptr top = av->fastbinsY[b];
        for (unsigned j = 0; j < s->depth[b]; ++j, ++p)
          top = fastbin_link (av, b, p, top);
        av->fastbinsY[b] = top;
      }
}

void
GET (struct input *s)
{
  mchunkptr *out = s->popped;
  for (unsigned i = 0; i < ARENAS; ++i)
    for (unsigned b = 0; b < BINS; ++b)
      {
        mstate av = &s->av[i];
        mchunkptr top = av->fastbinsY[b];
        for (unsigned j = 0; j < s->depth[b]; ++j)
          {
            *out++ = fastbin_ptr (top);
            mchunkptr next = fastbin_next (av, b, top);
#ifdef CLEAR_TAIL
            if (top == av->fastbin_tail[b])
              av->fastbin_tail[b] = NULL;
#endif
            top = next;
          }
        av->fastbinsY[b] = top;
      }
}
#endif
