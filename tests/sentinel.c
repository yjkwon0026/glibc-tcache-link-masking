/* Cross-bin tcache terminal sentinel validation test for glibc 2.44.
   Verifies that replaying a terminal link from one tcache bin into another
   bin aborts with SIGABRT across small-bin lookup, calloc, large-bin
   head/walk lookup and insertion, aligned lookup, double-free verification,
   and thread shutdown.  */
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

static void
emit (const char *msg)
{
  ssize_t r = write (STDOUT_FILENO, msg, strlen (msg));
  (void) r;
}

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
check_return (const char *tag, void *anchor, void *p)
{
  char buf[256];
  uintptr_t a = (uintptr_t) anchor;
  uintptr_t u = (uintptr_t) p;
  if (u < a && (a - u) < 4096)
    snprintf (buf, sizeof (buf),
              "%s: UNEXPECTED_TCACHE_PTR ptr=%p anchor=%p delta=-%zu\n",
              tag, p, anchor, (size_t) (a - u));
  else
    snprintf (buf, sizeof (buf),
              "%s: FRESH_OR_OTHER ptr=%p anchor=%p\n", tag, p, anchor);
  emit (buf);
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
  emit ("normal_sanity: OK\n");
}

static void *
init_tcache_and_anchor (void)
{
  void *warm = alloc_no_opt (24);
  free (warm);
  return alloc_no_opt (32);
}

static void
case_replay_to_small (const char *tag, size_t src_sz, int use_calloc)
{
  void *anchor = init_tcache_and_anchor ();
  void *src = alloc_no_opt (src_sz);
  void *g1 = alloc_no_opt (32);
  void *dst = alloc_no_opt (104);
  void *g2 = alloc_no_opt (32);
  (void) g1;
  (void) g2;

  free (src);
  uintptr_t src_term = *(volatile uintptr_t *) src;

  free (dst);
  *(volatile uintptr_t *) dst = src_term;

  void *p1 = malloc (104);
  if (p1 != dst)
    _exit (97);

  void *p2 = use_calloc ? calloc (1, 104) : malloc (104);
  check_return (tag, anchor, p2);
}

static void
case_replay_to_large_head (const char *tag, size_t src_sz, int mode)
{
  /* mode 0: malloc (tcache_get_large head)
     mode 1: free (tcache_put_large head)
     mode 2: memalign (tcache_get_align head)  */
  void *anchor = init_tcache_and_anchor ();
  void *src = alloc_no_opt (src_sz);
  void *g1 = alloc_no_opt (32);
  void *dst1 = alloc_no_opt (4096);
  void *g2 = alloc_no_opt (32);
  void *dst2 = alloc_no_opt (4096);
  void *g3 = alloc_no_opt (32);
  (void) g1;
  (void) g2;
  (void) g3;

  free (src);
  uintptr_t src_term = *(volatile uintptr_t *) src;

  free (dst1);
  *(volatile uintptr_t *) dst1 = src_term;

  void *p1 = malloc (4096);
  if (p1 != dst1)
    _exit (96);

  if (mode == 0)
    {
      void *p2 = malloc (4096);
      check_return (tag, anchor, p2);
    }
  else if (mode == 1)
    {
      free (dst2);
      emit ("SURVIVED_PUT_HEAD\n");
    }
  else
    {
      void *p2 = memalign (64, 4096);
      check_return (tag, anchor, p2);
    }
}

static void
case_replay_to_large_walk (const char *tag, size_t src_sz, int mode)
{
  /* Build a 2-entry sorted chain in large bin 65 (2049..4096 range):
     head -> c_small (2560 B) -> c_big (3840 B), then overwrite
     c_small->next with src_term.  */
  void *anchor = init_tcache_and_anchor ();
  void *src = alloc_no_opt (src_sz);
  void *g1 = alloc_no_opt (32);
  void *c_small = alloc_no_opt (2560);
  void *g2 = alloc_no_opt (32);
  void *c_big = alloc_no_opt (3840);
  void *g3 = alloc_no_opt (32);
  void *c_extra = alloc_no_opt (3840);
  void *g4 = alloc_no_opt (32);
  (void) g1;
  (void) g2;
  (void) g3;
  (void) g4;

  free (src);
  uintptr_t src_term = *(volatile uintptr_t *) src;

  free (c_big);
  free (c_small);
  *(volatile uintptr_t *) c_small = src_term;

  if (mode == 0)
    {
      void *p = malloc (3840);
      check_return (tag, anchor, p);
    }
  else if (mode == 1)
    {
      free (c_extra);
      emit ("SURVIVED_PUT_WALK\n");
    }
  else
    {
      void *p = memalign (64, 3840);
      check_return (tag, anchor, p);
    }
}

static void *
shutdown_worker (void *arg)
{
  (void) arg;
  void *src = alloc_no_opt (12288);
  void *g1 = alloc_no_opt (32);
  void *dst = alloc_no_opt (3840);
  void *g2 = alloc_no_opt (32);
  (void) g1;
  (void) g2;

  free (src);
  uintptr_t src_term = *(volatile uintptr_t *) src;
  free (dst);
  *(volatile uintptr_t *) dst = src_term;
  return NULL;
}

static void
case_shutdown_check (void)
{
  pthread_t th;
  if (pthread_create (&th, NULL, shutdown_worker, NULL) != 0)
    _exit (95);
  if (pthread_join (th, NULL) != 0)
    _exit (94);
  emit ("SURVIVED_SHUTDOWN\n");
}

static void
case_double_free_verify_check (void)
{
  void *src = alloc_no_opt (12288);
  void *g1 = alloc_no_opt (32);
  void *dst = alloc_no_opt (3840);
  void *g2 = alloc_no_opt (32);
  void *probe = alloc_no_opt (104);
  void *g3 = alloc_no_opt (32);
  (void) g1;
  (void) g2;
  (void) g3;

  free (src);
  uintptr_t src_term = *(volatile uintptr_t *) src;
  uintptr_t key_val = ((volatile uintptr_t *) src)[1];

  free (dst);
  *(volatile uintptr_t *) dst = src_term;

  ((volatile uintptr_t *) probe)[1] = key_val;
  free (probe);
  emit ("SURVIVED_DF_VERIFY\n");
}

struct test_case
{
  const char *name;
  void (*fn) (void);
  int expect_sig;
};

static void t_s1_s5_m (void) { case_replay_to_small ("s1->s5/malloc", 40, 0); }
static void t_l64_s5_m (void) { case_replay_to_small ("l64->s5/malloc", 1536, 0); }
static void t_l65_s5_m (void) { case_replay_to_small ("l65->s5/malloc", 3840, 0); }
static void t_l65_s5_c (void) { case_replay_to_small ("l65->s5/calloc", 3840, 1); }
static void t_l67_s5_m (void) { case_replay_to_small ("l67->s5/malloc", 12288, 0); }
static void t_s1_l65_hg (void) { case_replay_to_large_head ("s1->l65/get_head", 40, 0); }
static void t_l67_l65_hg (void) { case_replay_to_large_head ("l67->l65/get_head", 12288, 0); }
static void t_s1_l65_wg (void) { case_replay_to_large_walk ("s1->l65/get_walk", 40, 0); }
static void t_l67_l65_wg (void) { case_replay_to_large_walk ("l67->l65/get_walk", 12288, 0); }
static void t_l67_l65_hp (void) { case_replay_to_large_head ("l67->l65/put_head", 12288, 1); }
static void t_l67_l65_wp (void) { case_replay_to_large_walk ("l67->l65/put_walk", 12288, 1); }
static void t_l67_l65_ha (void) { case_replay_to_large_head ("l67->l65/align_head", 12288, 2); }
static void t_l67_l65_wa (void) { case_replay_to_large_walk ("l67->l65/align_walk", 12288, 2); }

static const struct test_case cases[] = {
  { "normal_sanity", case_normal_sanity, 0 },
  { "small1_to_small5_malloc", t_s1_s5_m, SIGABRT },
  { "large64_to_small5_malloc", t_l64_s5_m, SIGABRT },
  { "large65_to_small5_malloc", t_l65_s5_m, SIGABRT },
  { "large65_to_small5_calloc", t_l65_s5_c, SIGABRT },
  { "large67_to_small5_malloc", t_l67_s5_m, SIGABRT },
  { "small1_to_large65_head_get", t_s1_l65_hg, SIGABRT },
  { "large67_to_large65_head_get", t_l67_l65_hg, SIGABRT },
  { "small1_to_large65_walk_get", t_s1_l65_wg, SIGABRT },
  { "large67_to_large65_walk_get", t_l67_l65_wg, SIGABRT },
  { "large67_to_large65_head_put", t_l67_l65_hp, SIGABRT },
  { "large67_to_large65_walk_put", t_l67_l65_wp, SIGABRT },
  { "large67_to_large65_align_head", t_l67_l65_ha, SIGABRT },
  { "large67_to_large65_align_walk", t_l67_l65_wa, SIGABRT },
  { "large67_to_large65_shutdown", case_shutdown_check, SIGABRT },
  { "large67_to_large65_df_verify", case_double_free_verify_check, SIGABRT },
};

int
main (void)
{
  assert (strcmp (gnu_get_libc_version (), "2.44") == 0);
  size_t n = sizeof (cases) / sizeof (cases[0]);
  int failed = 0;
  for (size_t i = 0; i < n; i++)
    {
      int pipefd[2];
      if (pipe (pipefd) != 0)
        return 1;
      fflush (stdout);
      fflush (stderr);
      pid_t pid = fork ();
      if (pid < 0)
        return 1;
      if (pid == 0)
        {
          close (pipefd[0]);
          dup2 (pipefd[1], STDOUT_FILENO);
          dup2 (pipefd[1], STDERR_FILENO);
          close (pipefd[1]);
          cases[i].fn ();
          _exit (0);
        }
      close (pipefd[1]);
      char out[512];
      ssize_t total = 0;
      while (total < (ssize_t) sizeof (out) - 1)
        {
          ssize_t r = read (pipefd[0], out + total, sizeof (out) - 1 - total);
          if (r <= 0)
            break;
          total += r;
        }
      out[total] = '\0';
      close (pipefd[0]);
      for (ssize_t j = 0; j < total; j++)
        if (out[j] == '\n' || out[j] == '\r')
          out[j] = ' ';
      int st = 0;
      if (waitpid (pid, &st, 0) != pid)
        return 1;

      int ok;
      if (cases[i].expect_sig != 0)
        ok = WIFSIGNALED (st) && WTERMSIG (st) == cases[i].expect_sig;
      else
        ok = WIFEXITED (st) && WEXITSTATUS (st) == 0;

      if (WIFSIGNALED (st))
        printf ("%s %-32s SIG=%-2d %s\n", ok ? "PASS" : "FAIL",
                cases[i].name, WTERMSIG (st), out);
      else
        printf ("%s %-32s EXIT=%-2d %s\n", ok ? "PASS" : "FAIL",
                cases[i].name, WEXITSTATUS (st), out);
      if (!ok)
        failed++;
    }
  return failed != 0;
}
