/* Terminal-link and unaligned-link checks for the per-tcache mask on glibc master.
   Verifies that the last link of every list is stored as zero and that
   malloc, calloc and thread exit abort on an unaligned link in a small bin.
   Walks through large bins do not check alignment, as in stock glibc.  */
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
case_terminal_zero (void)
{
  /* Each list ends with the mask itself, which encodes to zero.  */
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
  if (t_s1 != 0 || t_s2 != 0 || t_l1 != 0 || t_l2 != 0)
    _exit (97);
  puts ("PASS terminal_zero");
}

/* XORing an encoded aligned entry pointer by 0x6 yields an even unaligned
   decoded value on both x86-64 (align 16) and i686 (align 8), which can
   never equal the odd mask that ends a list.  */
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
  assert (strcmp (gnu_get_libc_version (), "2.44.9000") == 0);
  expect_pass ("normal_sanity", case_normal_sanity);
  expect_pass ("terminal_zero", case_terminal_zero);
  expect_abort ("small_malloc", corrupt_small_malloc);
  expect_abort ("small_calloc", corrupt_small_calloc);
  expect_abort ("thread_shutdown", corrupt_shutdown);
  return 0;
}
