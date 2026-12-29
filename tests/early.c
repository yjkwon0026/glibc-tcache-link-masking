/* Exercise ordinary public allocations before main and in a new namespace.  */
#define _GNU_SOURCE
#include <assert.h>
#include <dlfcn.h>
#include <gnu/libc-version.h>
#include <link.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

static int stage;

static void
check_calls (void *(*alloc) (size_t), void *(*zero) (size_t, size_t),
             void *(*align) (size_t, size_t), void (*release) (void *))
{
  void *a = alloc (64);
  unsigned char *b = zero (1, 8192);
  void *c = align (256, 512);
  assert (a && b && c && b[0] == 0 && b[8191] == 0);
  assert ((uintptr_t) c % 256 == 0);
  release (a);
  release (b);
  release (c);
}

static void
before (int argc, char **argv, char **env)
{
  assert (stage == 0 && strcmp (gnu_get_libc_version (), "2.44.9000") == 0);
  check_calls (malloc, calloc, aligned_alloc, free);
  stage++;
}

__attribute__ ((section (".preinit_array"), used))
static void (*const first) (int, char **, char **) = before;

__attribute__ ((constructor))
static void
constructor (void)
{
  assert (stage == 1);
  check_calls (malloc, calloc, aligned_alloc, free);
  stage++;
}

int
main (int argc, char **argv)
{
  assert (stage == 2);
  check_calls (malloc, calloc, aligned_alloc, free);
#ifndef STATIC_TEST
  assert (argc == 2);
  void *h = dlmopen (LM_ID_NEWLM, argv[1], RTLD_NOW | RTLD_LOCAL);
  assert (h);
  __typeof__ (&gnu_get_libc_version) version = dlsym (h, "gnu_get_libc_version");
  assert (version && strcmp (version (), "2.44.9000") == 0);
  check_calls (dlsym (h, "malloc"), dlsym (h, "calloc"),
               dlsym (h, "aligned_alloc"), dlsym (h, "free"));
  assert (dlclose (h) == 0);
#endif
}
