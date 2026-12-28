/* Unaligned-link detection and terminal-link parity check for glibc 2.44 V3.
   Verifies that valid terminal links store only the 1-bit mask parity (0 or 1)
   and that corrupted unaligned non-end links abort with SIGABRT across small
   malloc/calloc, large head/walk free/malloc/calloc, memalign, and thread
   shutdown.  */
#define _GNU_SOURCE
#include <assert.h>
#include <gnu/libc-version.h>
#include <malloc.h>
#include <pthread.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

static void *
alloc_no_opt (size_t n)
{
  void *volatile p = malloc (n);
  if (p == NULL)
    _exit (99);
  memset (p, 0x41, n < 64 ? n : 64);
  return p;
}

static void
case_normal_sanity (void)
{
  void *a = alloc_no_opt (40);
  void *b = alloc_no_opt (104);
  void *c = alloc_no_opt (2048);
  void *d = alloc_no_opt (4096);
  void *e = alloc_no_opt (8192);
  void *f = alloc_no_opt (16384);
  free (a);
  free (b);
  free (c);
  free (d);
  free (e);
  free (f);
  void *a2 = alloc_no_opt (40);
  void *b2 = calloc (1, 104);
  void *c2 = memalign (64, 2048);
  void *d2 = alloc_no_opt (4096);
  void *e2 = alloc_no_opt (8192);
  void *f2 = alloc_no_opt (16384);
  if (a2 != a || b2 != b || !c2 || d2 != d || e2 != e || f2 != f)
    _exit (98);
  free (a2);
  free (b2);
  free (c2);
  free (d2);
  free (e2);
  free (f2);
  puts ("PASS normal_sanity");
}

static void
case_terminal_parity_only (void)
{
  /* In V3, the encoded terminal link is ((mask | 1) ^ mask) == !(mask & 1),
     which is strictly 0 or 1 across every bin of the same cache.  */
  void *s1 = alloc_no_opt (64);
  void *s2 = alloc_no_opt (256);
  void *l1 = alloc_no_opt (2048);
  void *l2 = alloc_no_opt (8192);
  free (s1);
  free (s2);
  free (l1);
  free (l2);
  uintptr_t t_s1 = *(volatile uintptr_t *) s1;
  uintptr_t t_s2 = *(volatile uintptr_t *) s2;
  uintptr_t t_l1 = *(volatile uintptr_t *) l1;
  uintptr_t t_l2 = *(volatile uintptr_t *) l2;
  if (t_s1 > 1 || t_s2 != t_s1 || t_l1 != t_s1 || t_l2 != t_s1)
    _exit (97);
  printf ("PASS terminal_parity_only (stored=%zu)\n", (size_t) t_s1);
}

/* XORing an encoded aligned entry pointer by 0x6 yields an even unaligned
   decoded value on both x86-64 (align 16) and i686 (align 8), which can
   never collide with the odd end marker (mask | 1).  */
static void
corrupt_small_malloc (void)
{
  void *a = alloc_no_opt (64);
  void *b = alloc_no_opt (64);
  free (a);
  free (b);
  *(volatile uintptr_t *) b ^= 0x6;
  void *p1 = malloc (64);
  if (p1 != b)
    _exit (96);
  void *volatile p2 = malloc (64);
  (void) p2;
}

static void
corrupt_small_calloc (void)
{
  void *a = alloc_no_opt (64);
  void *b = alloc_no_opt (64);
  free (a);
  free (b);
  *(volatile uintptr_t *) b ^= 0x6;
  void *p1 = malloc (64);
  if (p1 != b)
    _exit (96);
  void *volatile p2 = calloc (1, 64);
  (void) p2;
}

static void
corrupt_large_head_free (void)
{
  void *a = alloc_no_opt (1200);
  void *b = alloc_no_opt (1200);
  void *c = alloc_no_opt (1200);
  free (a);
  free (b);
  *(volatile uintptr_t *) b ^= 0x6;
  void *p = malloc (1200);
  if (p != b)
    _exit (96);
  free (c);
}

static void
corrupt_large_walk_free (void)
{
  void *a = alloc_no_opt (1500);
  void *b = alloc_no_opt (1200);
  void *c = alloc_no_opt (1800);
  free (a);
  free (b);
  *(volatile uintptr_t *) b ^= 0x6;
  free (c);
}

static void
corrupt_large_head_malloc (void)
{
  void *a = alloc_no_opt (1200);
  void *b = alloc_no_opt (1200);
  free (a);
  free (b);
  *(volatile uintptr_t *) b ^= 0x6;
  void *p = malloc (1200);
  if (p != b)
    _exit (96);
  void *volatile q = malloc (1200);
  (void) q;
}

static void
corrupt_large_walk_malloc (void)
{
  void *a = alloc_no_opt (1500);
  void *b = alloc_no_opt (1200);
  free (a);
  free (b);
  *(volatile uintptr_t *) b ^= 0x6;
  void *volatile q = malloc (1500);
  (void) q;
}

static void
corrupt_large_head_calloc (void)
{
  void *a = alloc_no_opt (1200);
  void *b = alloc_no_opt (1200);
  free (a);
  free (b);
  *(volatile uintptr_t *) b ^= 0x6;
  void *p = malloc (1200);
  if (p != b)
    _exit (96);
  void *volatile q = calloc (1, 1200);
  (void) q;
}

static void
corrupt_large_walk_calloc (void)
{
  void *a = alloc_no_opt (1500);
  void *b = alloc_no_opt (1200);
  free (a);
  free (b);
  *(volatile uintptr_t *) b ^= 0x6;
  void *volatile q = calloc (1, 1500);
  (void) q;
}

static void
corrupt_aligned_head (void)
{
  void *a = alloc_no_opt (1200);
  void *b = alloc_no_opt (1200);
  free (a);
  free (b);
  *(volatile uintptr_t *) b ^= 0x6;
  void *p = malloc (1200);
  if (p != b)
    _exit (96);
  void *volatile q = memalign (64, 1200);
  (void) q;
}

static void
corrupt_aligned_walk (void)
{
  void *a = alloc_no_opt (1500);
  void *b = alloc_no_opt (1200);
  free (a);
  free (b);
  *(volatile uintptr_t *) b ^= 0x6;
  void *volatile q = memalign (64, 1500);
  (void) q;
}

static void *
shutdown_worker (void *arg)
{
  (void) arg;
  void *a = alloc_no_opt (64);
  void *b = alloc_no_opt (64);
  free (a);
  free (b);
  *(volatile uintptr_t *) b ^= 0x6;
  return NULL;
}

static void
corrupt_shutdown (void)
{
  pthread_t t;
  if (pthread_create (&t, NULL, shutdown_worker, NULL) != 0)
    _exit (95);
  pthread_join (t, NULL);
}

static void
expect_abort (const char *name, void (*fn) (void))
{
  fflush (NULL);
  pid_t pid = fork ();
  assert (pid >= 0);
  if (pid == 0)
    {
      fn ();
      fflush (NULL);
      _exit (0);
    }
  int status = 0;
  assert (waitpid (pid, &status, 0) == pid);
  if (!WIFSIGNALED (status) || WTERMSIG (status) != SIGABRT)
    {
      fprintf (stderr, "FAIL %s: status=%d\n", name, status);
      exit (1);
    }
  printf ("PASS abort %s (SIGABRT)\n", name);
}

static void
expect_pass (const char *name, void (*fn) (void))
{
  fflush (NULL);
  pid_t pid = fork ();
  assert (pid >= 0);
  if (pid == 0)
    {
      fn ();
      fflush (NULL);
      _exit (0);
    }
  int status = 0;
  assert (waitpid (pid, &status, 0) == pid);
  if (!WIFEXITED (status) || WEXITSTATUS (status) != 0)
    {
      fprintf (stderr, "FAIL %s: status=%d\n", name, status);
      exit (1);
    }
}

int
main (void)
{
  assert (strcmp (gnu_get_libc_version (), "2.44") == 0);
  expect_pass ("normal_sanity", case_normal_sanity);
  expect_pass ("terminal_parity_only", case_terminal_parity_only);
  expect_abort ("small_malloc", corrupt_small_malloc);
  expect_abort ("small_calloc", corrupt_small_calloc);
  expect_abort ("large_head_free", corrupt_large_head_free);
  expect_abort ("large_walk_free", corrupt_large_walk_free);
  expect_abort ("large_head_malloc", corrupt_large_head_malloc);
  expect_abort ("large_walk_malloc", corrupt_large_walk_malloc);
  expect_abort ("large_head_calloc", corrupt_large_head_calloc);
  expect_abort ("large_walk_calloc", corrupt_large_walk_calloc);
  expect_abort ("aligned_head", corrupt_aligned_head);
  expect_abort ("aligned_walk", corrupt_aligned_walk);
  expect_abort ("thread_shutdown", corrupt_shutdown);
  return 0;
}
