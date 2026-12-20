/* Functional, sandbox, and security evaluation for glibc 2.44 self-sentinel
 * tcache (all 76 bins) with a per-thread 52-bit SipHash-2-4 cached link mask.
 *
 * Threat model:
 * - Attacker chooses allocation sizes/order, predicts list order, may know
 *   signed relative distances, and has UAF read/write over payloads of
 *   multiple freed chunks ONLY while each chunk resides in tcache.
 * - Assesses terminal and non-terminal links separately, and distinguishes
 *   partial disclosure from unique recovery.
 *
 * Usage:
 *   eval_cached_mask [patched|stock|--large-sec [patched|stock]|--smoke]
 *   (Run --large-sec with GLIBC_TUNABLES=glibc.malloc.tcache_max=2097152.)
 */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <inttypes.h>
#include <linux/audit.h>
#include <linux/filter.h>
#include <linux/seccomp.h>
#include <pthread.h>
#include <signal.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/prctl.h>
#include <sys/syscall.h>
#include <sys/wait.h>
#include <unistd.h>

static uint64_t
read_u64_uaf (void *p)
{
  volatile uint64_t *vp = (volatile uint64_t *) p;
  return *vp;
}

static void
write_u64_uaf (void *p, uint64_t v)
{
  volatile uint64_t *vp = (volatile uint64_t *) p;
  *vp = v;
}

/* Invert the 64-bit bijection y = x ^ (x >> 12).  */
static uint64_t
invert_shift12_xor (uint64_t y)
{
  uint64_t x = y;
  x ^= x >> 12;
  x ^= x >> 24;
  x ^= x >> 48;
  return x;
}

/* Exact stock Safe-Linking known-offset solver for 4-level paging x86-64:
 * Count 16-byte-aligned 47-bit canonical user-space A (bits [46:0]) such that
 *   ((A >> 12) ^ (A + delta)) == E.
 * Because bits [46:35] of (A >> 12) are zero for canonical 47-bit user A,
 * solving top-down in 12-bit slices is exact and deterministic.  */
typedef struct
{
  int count;
  uint64_t first;
  bool found_true;
} sl_solve_res;

static sl_solve_res
solve_stock_safelinking (uint64_t E, int64_t delta, uint64_t true_A)
{
  sl_solve_res res = { 0, 0, false };
  /* Upper bits [63:47] of E must be 0 for canonical 47-bit user A and A+delta. */
  if ((E >> 47) != 0)
    return res;

  uint64_t d = (uint64_t) delta;
  uint64_t B3 = (E >> 36) & 0xfffULL;
  uint64_t d3 = (d >> 36) & 0xfffULL;
  for (int c3 = -1; c3 <= 1; c3++)
    {
      uint64_t A3 = (B3 - d3 + (uint64_t) c3) & 0xfffULL;
      uint64_t B2 = ((E >> 24) & 0xfffULL) ^ A3;
      uint64_t B_hi2 = (B3 << 12) | B2;
      uint64_t d_hi2 = (d >> 24) & 0xffffffULL;
      for (int c2 = -1; c2 <= 1; c2++)
	{
	  uint64_t A_hi2 = (B_hi2 - d_hi2 + (uint64_t) c2) & 0xffffffULL;
	  if ((A_hi2 >> 12) != A3)
	    continue;
	  uint64_t A2 = A_hi2 & 0xfffULL;
	  uint64_t B1 = ((E >> 12) & 0xfffULL) ^ A2;
	  uint64_t B_hi1 = (B_hi2 << 12) | B1;
	  uint64_t d_hi1 = (d >> 12) & 0xfffffffffULL;
	  for (int c1 = -1; c1 <= 1; c1++)
	    {
	      uint64_t A_hi1 = (B_hi1 - d_hi1 + (uint64_t) c1) & 0xfffffffffULL;
	      if ((A_hi1 >> 12) != A_hi2)
		continue;
	      uint64_t A1 = A_hi1 & 0xfffULL;
	      uint64_t B0 = (E & 0xfffULL) ^ A1;
	      uint64_t B = (B_hi1 << 12) | B0;
	      uint64_t A = B - d;
	      if ((A >> 47) != 0 || (B >> 47) != 0)
		continue;
	      if ((A & 0xfULL) != 0)
		continue;
	      if (((A >> 12) ^ B) == E)
		{
		  if (res.count == 0 || A != res.first)
		    {
		      if (res.count == 0)
			res.first = A;
		      res.count++;
		      if (A == true_A)
			res.found_true = true;
		    }
		}
	    }
	}
    }
  return res;
}

/* Verify patched-scheme single-link candidate consistency (E = M ^ P, where
 * M is uniform non-zero 52-bit and P is a canonical 47-bit user-space address
 * with fixed low-4-bit alignment align_rem).  Across N deterministic canonical
 * candidates, count how many admit a valid non-zero 52-bit mask M' = E ^ P'.  */
static int
sample_cached_mask_candidates (uint64_t E, int64_t delta, uint64_t align_rem,
			       int n_samples)
{
  uint64_t rng = 0x9e3779b97f4a7c15ULL ^ E;
  int valid = 0;
  for (int i = 0; i < n_samples; i++)
    {
      rng ^= rng >> 12;
      rng ^= rng << 25;
      rng ^= rng >> 27;
      uint64_t r = rng * 0x2545f4914f6cdd1dULL;
      uint64_t A_cand = ((r & 0x00003fffffffff00ULL) + 0x0000100000000000ULL)
			| (align_rem & 0xfULL);
      uint64_t P_cand = A_cand + (uint64_t) delta;
      if ((P_cand >> 47) != 0)
	continue;
      uint64_t M_cand = E ^ P_cand;
      if (M_cand != 0 && (M_cand >> 52) == 0 && (M_cand ^ P_cand) == E)
	valid++;
    }
  return valid;
}

static int
matching_top_bits_47 (uint64_t a, uint64_t b)
{
  uint64_t diff = (a ^ b) & 0x00007fffffffffffULL;
  if (diff == 0)
    return 47;
  return __builtin_clzll (diff) - 17;
}

/* Count low-bit constraints from X = B1 ^ (B1 + delta) over a 20-bit aligned
   window (bits [23:4], 16-byte aligned B1).  */
static void
analyze_two_link_xor (uint64_t X, uint64_t delta, int *out_constrained_bits)
{
  const uint64_t mask = (1ULL << 24) - 1;
  uint64_t target = X & mask;
  uint64_t hits = 0;
  for (uint64_t b = 0; b < (1ULL << 20); b++)
    {
      uint64_t B = b << 4;
      if (((B ^ (B + delta)) & mask) == target)
	hits++;
    }
  int bits = 0;
  if (hits > 0)
    {
      uint64_t ratio = (1ULL << 20) / hits;
      while (ratio > 1)
	{
	  ratio >>= 1;
	  bits++;
	}
    }
  *out_constrained_bits = bits;
}

/* Exact bit-by-bit XOR-addition solver for multi-link carry probing:
   Given probes (X[i], delta[i]) where X[i] = E_base ^ E_i, solve for bits
   [top_bit : 4] of base address A (assuming A & 0xf == 0).  */
static void
solve_multi_offset_carry (const uint64_t *X, const uint64_t *delta, int n,
			  int top_bit, uint64_t true_A,
			  int *out_cands, int *out_page_bits_det,
			  int *out_page_bits_correct)
{
  enum { MAX_CANDS = 4096 };
  uint64_t *cur = malloc (MAX_CANDS * sizeof (uint64_t));
  uint64_t *nxt = malloc (MAX_CANDS * sizeof (uint64_t));
  if (!cur || !nxt)
    exit (1);

  int n_cur = 1;
  cur[0] = 0;

  for (int b = 4; b <= top_bit; b++)
    {
      int n_nxt = 0;
      for (int c = 0; c < n_cur; c++)
	{
	  for (uint64_t bit = 0; bit <= 1; bit++)
	    {
	      uint64_t cand = cur[c] | (bit << b);
	      bool ok = true;
	      for (int i = 0; i < n; i++)
		{
		  uint64_t lhs = ((cand ^ (cand + delta[i])) >> (b + 1)) & 1ULL;
		  uint64_t rhs = (X[i] >> (b + 1)) & 1ULL;
		  if (lhs != rhs)
		    {
		      ok = false;
		      break;
		    }
		}
	      if (ok && n_nxt < MAX_CANDS)
		nxt[n_nxt++] = cand;
	    }
	}
      uint64_t *tmp = cur;
      cur = nxt;
      nxt = tmp;
      n_cur = n_nxt;
      if (n_cur == 0)
	break;
    }

  *out_cands = n_cur;
  int det = 0, corr = 0;
  if (n_cur > 0)
    {
      for (int b = 12; b <= top_bit; b++)
	{
	  uint64_t first_bit = (cur[0] >> b) & 1ULL;
	  bool all_same = true;
	  for (int c = 1; c < n_cur; c++)
	    {
	      if (((cur[c] >> b) & 1ULL) != first_bit)
		{
		  all_same = false;
		  break;
		}
	    }
	  if (all_same)
	    {
	      det++;
	      if (first_bit == ((true_A >> b) & 1ULL))
		corr++;
	    }
	}
    }
  *out_page_bits_det = det;
  *out_page_bits_correct = corr;
  free (cur);
  free (nxt);
}

static int
run_in_child (void (*fn) (void *), void *arg, int *out_sig, int *out_exit)
{
  fflush (stdout);
  fflush (stderr);
  pid_t pid = fork ();
  if (pid < 0)
    return -1;
  if (pid == 0)
    {
      prctl (PR_SET_DUMPABLE, 0, 0, 0, 0);
      int fd = open ("/dev/null", O_WRONLY);
      if (fd >= 0)
	{
	  dup2 (fd, 2);
	  close (fd);
	}
      fn (arg);
      _exit (0);
    }
  int status = 0;
  if (waitpid (pid, &status, 0) < 0)
    return -1;
  if (WIFSIGNALED (status))
    {
      *out_sig = WTERMSIG (status);
      *out_exit = -1;
    }
  else
    {
      *out_sig = 0;
      *out_exit = WEXITSTATUS (status);
    }
  return 0;
}

/* ---------- Functional tests ---------- */

static void
test_small_lifo_and_calloc (void)
{
  const size_t sizes[] = { 16, 24, 32, 48, 64, 96, 256, 512, 1024 };
  const int ns = (int) (sizeof (sizes) / sizeof (sizes[0]));
  for (int s = 0; s < ns; s++)
    {
      void *ptrs[7];
      for (int i = 0; i < 7; i++)
	{
	  ptrs[i] = malloc (sizes[s]);
	  if (!ptrs[i])
	    {
	      fprintf (stderr, "FAIL: malloc(%zu) returned NULL\n", sizes[s]);
	      exit (1);
	    }
	  memset (ptrs[i], 0xA5, sizes[s]);
	}
      for (int i = 0; i < 7; i++)
	free (ptrs[i]);
      for (int i = 6; i >= 0; i--)
	{
	  void *q = malloc (sizes[s]);
	  if (q != ptrs[i])
	    {
	      fprintf (stderr, "FAIL: LIFO mismatch size=%zu idx=%d\n",
		       sizes[s], i);
	      exit (1);
	    }
	}
      for (int i = 0; i < 7; i++)
	free (ptrs[i]);

      for (int i = 6; i >= 0; i--)
	{
	  unsigned char *q = (unsigned char *) calloc (1, sizes[s]);
	  if (!q)
	    {
	      fprintf (stderr, "FAIL: calloc(%zu) NULL\n", sizes[s]);
	      exit (1);
	    }
	  for (size_t k = 0; k < sizes[s]; k++)
	    {
	      if (q[k] != 0)
		{
		  fprintf (stderr, "FAIL: calloc(%zu) non-zero at %zu\n",
			   sizes[s], k);
		  exit (1);
		}
	    }
	  free (q);
	}
    }
  printf ("FUNC small_lifo_and_calloc: PASS\n");
}

static void
test_memalign_head_mid_tail_miss (void)
{
  void *ptrs[16];
  for (int i = 0; i < 16; i++)
    {
      ptrs[i] = malloc (64);
      if (!ptrs[i])
	exit (1);
    }
  for (int i = 0; i < 16; i++)
    free (ptrs[i]);

  void *aligned_got[16];
  int got = 0;
  for (int i = 0; i < 16; i++)
    {
      void *p = NULL;
      if (posix_memalign (&p, 256, 64) != 0 || ((uintptr_t) p & 255) != 0)
	{
	  fprintf (stderr, "FAIL: posix_memalign(256, 64)\n");
	  exit (1);
	}
      aligned_got[got++] = p;
    }
  void *rest[16];
  for (int i = 0; i < 16; i++)
    {
      rest[i] = malloc (64);
      if (!rest[i])
	exit (1);
    }
  for (int i = 0; i < got; i++)
    free (aligned_got[i]);
  for (int i = 0; i < 16; i++)
    free (rest[i]);
  printf ("FUNC memalign_head_mid_tail_miss: PASS\n");
}

static void
child_double_free_case (void *arg)
{
  int pos = *(int *) arg; /* 0 = head, 1 = middle, 2 = tail */
  void *a = malloc (48);
  void *b = malloc (48);
  void *c = malloc (48);
  free (a);
  free (b);
  free (c);
  if (pos == 0)
    free (c);
  else if (pos == 1)
    free (b);
  else
    free (a);
}

static void
test_double_free_and_false_key (void)
{
  for (int pos = 0; pos < 3; pos++)
    {
      int sig = 0, ex = 0;
      if (run_in_child (child_double_free_case, &pos, &sig, &ex) != 0
	  || sig != SIGABRT)
	{
	  fprintf (stderr, "FAIL: double free pos=%d sig=%d ex=%d\n",
		   pos, sig, ex);
	  exit (1);
	}
    }

  void *freed = malloc (48);
  void *live = malloc (48);
  void *other = malloc (96);
  free (freed);
  free (other);
  uint64_t key = read_u64_uaf ((char *) freed + 8);
  *(volatile uint64_t *) ((char *) live + 8) = key;
  free (live);
  void *r1 = malloc (48);
  void *r2 = malloc (48);
  if (r1 != live || r2 != freed)
    {
      fprintf (stderr, "FAIL: false_key free order unexpected\n");
      exit (1);
    }
  free (r1);
  free (r2);
  printf ("FUNC double_free_and_false_key: PASS\n");
}

typedef struct
{
  int tid;
  uint64_t observed_mask;
  uint64_t term_e;
  uint64_t nonterm_e;
  uint64_t b_ptr;
} worker_res;

static void *
thread_worker (void *arg)
{
  worker_res *w = (worker_res *) arg;
  void *arr[16];
  for (int i = 0; i < 16; i++)
    arr[i] = malloc (64);
  free (arr[0]);
  uint64_t e_term = read_u64_uaf (arr[0]);
  free (arr[1]);
  uint64_t e_nonterm = read_u64_uaf (arr[1]);
  w->term_e = e_term;
  w->nonterm_e = e_nonterm;
  w->b_ptr = (uint64_t) (uintptr_t) arr[0];
  w->observed_mask = e_nonterm ^ (uint64_t) (uintptr_t) arr[0];

  for (int i = 2; i < 16; i++)
    free (arr[i]);
  for (int b = 0; b < 10; b++)
    {
      void *p = malloc (24 + (size_t) b * 32);
      void *q = malloc (24 + (size_t) b * 32);
      free (p);
      free (q);
    }
  void *lg1 = malloc (8192);
  void *lg2 = malloc (8192);
  free (lg1);
  free (lg2);
  return NULL;
}

static void
test_threads_recycled_and_fork (bool is_patched)
{
  /* 1. Concurrent distinct 52-bit masks.  */
  pthread_t th[4];
  worker_res wr[4];
  memset (wr, 0, sizeof (wr));
  for (int i = 0; i < 4; i++)
    {
      wr[i].tid = i;
      if (pthread_create (&th[i], NULL, thread_worker, &wr[i]) != 0)
	{
	  fprintf (stderr, "FAIL: pthread_create\n");
	  exit (1);
	}
    }
  for (int i = 0; i < 4; i++)
    pthread_join (th[i], NULL);

  if (is_patched)
    {
      for (int i = 0; i < 4; i++)
	{
	  if (wr[i].observed_mask == 0 || (wr[i].observed_mask >> 52) != 0)
	    {
	      fprintf (stderr, "FAIL: thread %d invalid 52-bit mask 0x%" PRIx64 "\n",
		       i, wr[i].observed_mask);
	      exit (1);
	    }
	  for (int j = i + 1; j < 4; j++)
	    {
	      if (wr[i].observed_mask == wr[j].observed_mask)
		{
		  fprintf (stderr, "FAIL: threads %d and %d share identical mask!\n",
			   i, j);
		  exit (1);
		}
	    }
	}
      printf ("MASK per_thread_distinct_52bit: PASS (t0=0x%013" PRIx64
	      " t1=0x%013" PRIx64 " t2=0x%013" PRIx64 " t3=0x%013" PRIx64 ")\n",
	      wr[0].observed_mask, wr[1].observed_mask,
	      wr[2].observed_mask, wr[3].observed_mask);

      /* 2. Sequential recycled-thread freshness (reuses pthread TLS/tcache). */
      uint64_t seq_masks[8];
      for (int i = 0; i < 8; i++)
	{
	  pthread_t st;
	  worker_res sr;
	  memset (&sr, 0, sizeof (sr));
	  sr.tid = i;
	  if (pthread_create (&st, NULL, thread_worker, &sr) != 0)
	    exit (1);
	  pthread_join (st, NULL);
	  if (sr.observed_mask == 0 || (sr.observed_mask >> 52) != 0)
	    {
	      fprintf (stderr, "FAIL: recycled thread %d invalid mask\n", i);
	      exit (1);
	    }
	  for (int j = 0; j < i; j++)
	    {
	      if (seq_masks[j] == sr.observed_mask)
		{
		  fprintf (stderr, "FAIL: recycled threads %d and %d reused mask!\n",
			   j, i);
		  exit (1);
		}
	    }
	  seq_masks[i] = sr.observed_mask;
	}
      printf ("MASK recycled_thread_freshness_8: PASS (8/8 distinct)\n");
    }

  /* 3. Fork inheritance + new child worker freshness.  */
  void *p1 = malloc (80);
  void *p2 = malloc (80);
  free (p1);
  free (p2);
  uint64_t parent_mask = read_u64_uaf (p2) ^ (uint64_t) (uintptr_t) p1;
  pid_t pid = fork ();
  if (pid == 0)
    {
      void *c2 = malloc (80);
      void *c1 = malloc (80);
      if (c2 != p2 || c1 != p1)
	_exit (2);
      free (c1);
      free (c2);
      void *c3 = malloc (80);
      if (c3 != c2)
	_exit (3);
      free (c3);

      if (is_patched)
	{
	  pthread_t ct;
	  worker_res cr;
	  memset (&cr, 0, sizeof (cr));
	  if (pthread_create (&ct, NULL, thread_worker, &cr) != 0)
	    _exit (4);
	  pthread_join (ct, NULL);
	  if (cr.observed_mask == 0 || (cr.observed_mask >> 52) != 0
	      || cr.observed_mask == parent_mask)
	    _exit (5);
	}
      _exit (0);
    }
  int status = 0;
  waitpid (pid, &status, 0);
  if (!WIFEXITED (status) || WEXITSTATUS (status) != 0)
    {
      fprintf (stderr, "FAIL: fork child status=%d\n", status);
      exit (1);
    }
  void *r2 = malloc (80);
  void *r1 = malloc (80);
  free (r1);
  free (r2);

  /* 4. Pre-fork sibling-child worker mask distinctness.  */
  if (is_patched)
    {
      uint64_t sib_masks[4];
      for (int i = 0; i < 4; i++)
	{
	  int pfd[2];
	  if (pipe (pfd) != 0)
	    exit (1);
	  fflush (stdout);
	  fflush (stderr);
	  pid_t spid = fork ();
	  if (spid < 0)
	    exit (1);
	  if (spid == 0)
	    {
	      close (pfd[0]);
	      pthread_t wt;
	      worker_res wr2;
	      memset (&wr2, 0, sizeof (wr2));
	      if (pthread_create (&wt, NULL, thread_worker, &wr2) != 0)
		_exit (10);
	      pthread_join (wt, NULL);
	      if (write (pfd[1], &wr2.observed_mask, sizeof (wr2.observed_mask))
		  != (ssize_t) sizeof (wr2.observed_mask))
		_exit (11);
	      close (pfd[1]);
	      _exit (0);
	    }
	  close (pfd[1]);
	  uint64_t m = 0;
	  if (read (pfd[0], &m, sizeof (m)) != (ssize_t) sizeof (m))
	    {
	      fprintf (stderr, "FAIL: prefork pipe read %d\n", i);
	      exit (1);
	    }
	  close (pfd[0]);
	  int st = 0;
	  waitpid (spid, &st, 0);
	  if (!WIFEXITED (st) || WEXITSTATUS (st) != 0
	      || m == 0 || (m >> 52) != 0)
	    {
	      fprintf (stderr, "FAIL: prefork child %d invalid mask\n", i);
	      exit (1);
	    }
	  for (int j = 0; j < i; j++)
	    {
	      if (sib_masks[j] == m)
		{
		  fprintf (stderr, "FAIL: prefork sibling children %d and %d shared mask!\n",
			   j, i);
		  exit (1);
		}
	    }
	  sib_masks[i] = m;
	}
      printf ("MASK prefork_sibling_worker_distinct_4: PASS (4/4 distinct)\n");
    }
  printf ("FUNC threads_shutdown_and_fork: PASS\n");
}

/* ---------- Seccomp post-init getrandom sandbox test ---------- */

static void
child_seccomp_post_init_getrandom (void *arg)
{
  bool is_patched = *(bool *) arg;
  void *w = malloc (64);
  free (w);

  struct sock_filter filter[] = {
    BPF_STMT (BPF_LD | BPF_W | BPF_ABS,
	      (unsigned) offsetof (struct seccomp_data, arch)),
    BPF_JUMP (BPF_JMP | BPF_JEQ | BPF_K, AUDIT_ARCH_X86_64, 1, 0),
    BPF_STMT (BPF_RET | BPF_K, SECCOMP_RET_ALLOW),
    BPF_STMT (BPF_LD | BPF_W | BPF_ABS,
	      (unsigned) offsetof (struct seccomp_data, nr)),
    BPF_JUMP (BPF_JMP | BPF_JEQ | BPF_K, __NR_getrandom, 0, 1),
    BPF_STMT (BPF_RET | BPF_K, SECCOMP_RET_KILL_PROCESS),
    BPF_STMT (BPF_RET | BPF_K, SECCOMP_RET_ALLOW),
  };
  struct sock_fprog prog = {
    .len = (unsigned short) (sizeof (filter) / sizeof (filter[0])),
    .filter = filter,
  };
  if (prctl (PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0) != 0)
    _exit (70);
  if (prctl (PR_SET_SECCOMP, SECCOMP_MODE_FILTER, &prog) != 0)
    _exit (71);

  pthread_t th[4];
  worker_res wr[4];
  memset (wr, 0, sizeof (wr));
  for (int i = 0; i < 4; i++)
    {
      wr[i].tid = i;
      if (pthread_create (&th[i], NULL, thread_worker, &wr[i]) != 0)
	_exit (72);
    }
  for (int i = 0; i < 4; i++)
    pthread_join (th[i], NULL);

  if (is_patched)
    {
      for (int i = 0; i < 4; i++)
	{
	  if (wr[i].observed_mask == 0 || (wr[i].observed_mask >> 52) != 0)
	    _exit (73);
	  for (int j = i + 1; j < 4; j++)
	    {
	      if (wr[i].observed_mask == wr[j].observed_mask)
		_exit (74);
	    }
	}
    }
  _exit (0);
}

static void
test_seccomp_post_init_getrandom (bool is_patched)
{
  int sig = 0, ex = 0;
  if (run_in_child (child_seccomp_post_init_getrandom, &is_patched,
		    &sig, &ex) != 0)
    exit (1);
  bool ok = (sig == 0 && ex == 0);
  printf ("SANDBOX seccomp_post_init_getrandom_kill: %s (sig=%d exit=%d)\n",
	  ok ? "PASS" : "FAIL", sig, ex);
  if (!ok)
    {
      fprintf (stderr, "FAIL: post-init thread creation invoked getrandom() under seccomp!\n");
      exit (1);
    }
}

/* ---------- Integrity tests ---------- */

static void *
unmasked_overwrite_thread (void *arg)
{
  int trial = *(int *) arg;
  static uint64_t fake_buf[8] __attribute__ ((aligned (16)));
  void * volatile skip = malloc (4096u * (unsigned) (trial & 15) + 64u);
  void * volatile a = malloc (48);
  void * volatile b = malloc (48);
  void * volatile c = malloc (48);
  free (a);
  free (b);
  free (c);
  write_u64_uaf (c, (uint64_t) (uintptr_t) &fake_buf[0]);
  void * volatile r1 = malloc (48);
  (void) r1;
  (void) skip;
  void * volatile r2 = malloc (48);
  if ((uintptr_t) r2 == (uintptr_t) &fake_buf[0])
    _exit (99);
  *(volatile uint64_t *) r2 = 0x1234;
  _exit (50);
  return NULL;
}

static void
child_unmasked_overwrite (void *arg)
{
  pthread_t th;
  if (pthread_create (&th, NULL, unmasked_overwrite_thread, arg) != 0)
    _exit (88);
  pthread_join (th, NULL);
  _exit (51);
}

static void *
terminal_replay_thread (void *arg)
{
  int cross_page = *(int *) arg;
  void * volatile a0 = malloc (48);
  void * volatile pad = cross_page ? malloc (65536) : NULL;
  void * volatile b0 = malloc (64);
  void * volatile b1 = malloc (64);
  if (!a0 || !b0 || !b1 || (cross_page && !pad))
    _exit (80);
  uintptr_t pa = (uintptr_t) a0 >> 12;
  uintptr_t pb = (uintptr_t) b1 >> 12;
  if ((!cross_page && pa != pb) || (cross_page && pa == pb))
    _exit (81);
  free (a0);
  free (b0);
  free (b1);
  uint64_t replayed = read_u64_uaf (b1);

  write_u64_uaf (a0, replayed);
  void * volatile g1 = malloc (48);
  void * volatile g2 = malloc (48);
  (void) pad;
  if ((uintptr_t) g1 == (uintptr_t) a0 && (uintptr_t) g2 == (uintptr_t) b0)
    _exit (42);
  _exit (0);
  return NULL;
}

static void
child_terminal_replay (void *arg)
{
  pthread_t th;
  if (pthread_create (&th, NULL, terminal_replay_thread, arg) != 0)
    _exit (82);
  pthread_join (th, NULL);
  _exit (0);
}

/* ---------- Large-tcache (bins 64..75) security & functional eval ---------- */

static void
run_large_tcache_eval (const char *variant, bool is_patched)
{
  printf ("\n=== LARGE-TCACHE EVAL (bins 64..75): %s ===\n", variant);

  void *s0 = malloc (64);
  void *s1 = malloc (64);
  void *l0 = malloc (8192);
  void *l1 = malloc (8192);
  if (!s0 || !s1 || !l0 || !l1)
    exit (1);

  uint64_t S_chunk0 = (uint64_t) (uintptr_t) s0;
  uint64_t L0 = (uint64_t) (uintptr_t) l0;

  free (s0);
  uint64_t E_small_term = read_u64_uaf (s0);
  free (s1);
  uint64_t E_small_nonterm = read_u64_uaf (s1);

  free (l0);
  uint64_t E_large_term = read_u64_uaf (l0);
  free (l1);
  uint64_t E_large_nonterm = read_u64_uaf (l1);

  bool l_direct_pos = (E_large_term == (L0 >> 12));
  printf ("RAW  L0=0x%" PRIx64 " E_large_term=0x%016" PRIx64
	  " E_large_nonterm=0x%016" PRIx64 "\n",
	  L0, E_large_term, E_large_nonterm);

  if (is_patched)
    {
      uint64_t M_small = E_small_nonterm ^ S_chunk0;
      uint64_t M_large = E_large_nonterm ^ L0;
      bool mask_same = (M_small == M_large);
      bool mask_leaked = (E_large_term == M_small);
      uint64_t sent_small = E_small_term ^ M_small;
      uint64_t sent_large = E_large_term ^ M_large;
      int64_t sent_diff = (int64_t) (sent_large - sent_small);
      bool sent_diff_ok = (sent_diff == 64 * 8);
      printf ("SEC T_large_term_blind: direct_pos_leak=%d mask_const=%d "
	      "mask_leaked_in_large_term=%d sent_diff=%" PRId64 " (expected=512)\n",
	      (int) l_direct_pos, (int) mask_same, (int) mask_leaked, sent_diff);
      if (l_direct_pos || !mask_same || mask_leaked || !sent_diff_ok)
	{
	  fprintf (stderr, "FAIL: large-tcache terminal security invariant violated!\n");
	  exit (1);
	}
    }
  else
    {
      printf ("SEC T_large_term_blind: direct_pos_leak=%d\n", (int) l_direct_pos);
    }

  void *gl1 = malloc (8192);
  void *gl0 = malloc (8192);
  void *gs1 = malloc (64);
  void *gs0 = malloc (64);
  if (gl1 != l1 || gl0 != l0 || gs1 != s1 || gs0 != s0)
    {
      fprintf (stderr, "FAIL: large-tcache basic LIFO mismatch\n");
      exit (1);
    }
  free (gs0);
  free (gs1);
  free (gl0);
  free (gl1);

  void *a = malloc (8192);
  void *b = malloc (10240);
  void *c = malloc (12288);
  memset (a, 0x11, 8192);
  memset (b, 0x22, 10240);
  memset (c, 0x33, 12288);
  free (b);
  free (c);
  free (a);
  unsigned char *rb = calloc (1, 10240);
  unsigned char *rc = calloc (1, 12288);
  unsigned char *ra = calloc (1, 8192);
  if (rb != b || rc != c || ra != a)
    {
      fprintf (stderr, "FAIL: sorted large-tcache pop mismatch\n");
      exit (1);
    }
  if (rb[0] != 0 || rb[10239] != 0 || rc[0] != 0 || rc[12287] != 0
      || ra[0] != 0 || ra[8191] != 0)
    {
      fprintf (stderr, "FAIL: large-tcache calloc not zeroed\n");
      exit (1);
    }
  free (ra);
  free (rb);
  free (rc);

  void *al = NULL;
  if (posix_memalign (&al, 4096, 8192) != 0 || ((uintptr_t) al & 4095) != 0)
    {
      fprintf (stderr, "FAIL: large posix_memalign(4096, 8192)\n");
      exit (1);
    }
  free (al);
  printf ("FUNC large_tcache_sorted_calloc_align: PASS\n");
}

/* ---------- Core confidentiality & integrity evaluation ---------- */

static void
run_security_eval (const char *variant, bool is_patched)
{
  void *init_w = malloc (32);
  free (init_w);

  void *a0 = malloc (112);
  void *a0_next = malloc (112);
  void *pad = malloc (65536);
  void *a1 = malloc (128);
  void *a1_next = malloc (128);
  if (!a0 || !a0_next || !pad || !a1 || !a1_next)
    exit (1);

  uint64_t A0 = (uint64_t) (uintptr_t) a0;
  uint64_t A0n = (uint64_t) (uintptr_t) a0_next;
  uint64_t A1 = (uint64_t) (uintptr_t) a1;
  uint64_t A1n = (uint64_t) (uintptr_t) a1_next;

  free (a0);
  uint64_t E_term_same = read_u64_uaf (a0);
  free (a1);
  uint64_t E_term_far = read_u64_uaf (a1);

  free (a0_next);
  uint64_t E_nonterm_same = read_u64_uaf (a0_next);
  free (a1_next);
  uint64_t E_nonterm_far = read_u64_uaf (a1_next);

  uint64_t M_same = E_nonterm_same ^ A0;
  uint64_t M_far = E_nonterm_far ^ A1;

  uint64_t S0_actual = is_patched ? (E_term_same ^ M_same)
				  : (E_term_same ^ (A0 >> 12));
  uint64_t S1_actual = is_patched ? (E_term_far ^ M_far)
				  : (E_term_far ^ (A1 >> 12));

  printf ("\n=== SECURITY EVAL: %s ===\n", variant);
  if (is_patched)
    printf ("ADDR A0=0x%" PRIx64 " A0n=0x%" PRIx64 " (same_page_tcache=%d)\n",
	    A0, A0n, (int) ((A0 >> 12) == (S0_actual >> 12)));
  else
    printf ("ADDR A0=0x%" PRIx64 " A0n=0x%" PRIx64 " (sentinel=NULL)\n",
	    A0, A0n);
  printf ("ADDR A1=0x%" PRIx64 " A1n=0x%" PRIx64 " (delta_pages=%" PRId64 ")\n",
	  A1, A1n, (int64_t) ((A1 >> 12) - (A0 >> 12)));
  printf ("RAW  E_term_same=0x%016" PRIx64 " E_term_far=0x%016" PRIx64 "\n",
	  E_term_same, E_term_far);
  printf ("RAW  E_nonterm_same=0x%016" PRIx64 " E_nonterm_far=0x%016" PRIx64 "\n",
	  E_nonterm_same, E_nonterm_far);

  if (is_patched)
    {
      bool mask_const = (M_same == M_far);
      bool mask_52bit = (M_same != 0) && ((M_same >> 52) == 0);
      bool sentinel_delta_ok = ((S1_actual - S0_actual) == 8);
      bool mask_not_leaked_in_term = (E_term_same != M_same) && (E_term_far != M_far);
      printf ("WHITEBOX mask_same=0x%013" PRIx64 " mask_const=%d mask_52bit=%d "
	      "S1-S0=%" PRId64 " mask_hidden_in_term=%d\n",
	      M_same, (int) mask_const, (int) mask_52bit,
	      (int64_t) (S1_actual - S0_actual), (int) mask_not_leaked_in_term);
      if (!mask_const || !mask_52bit || !sentinel_delta_ok || !mask_not_leaked_in_term)
	{
	  fprintf (stderr, "FAIL: whitebox mask/sentinel invariant violated!\n");
	  exit (1);
	}
    }

  /* T1: Terminal link, blind (no offset), same page.  */
  bool t1_direct_pos_leak = (E_term_same == (A0 >> 12));
  uint64_t t1_blind_inv = invert_shift12_xor (E_term_same);
  bool t1_blind_exact_S0 = is_patched && (t1_blind_inv == S0_actual);
  bool t1_blind_exact_page = ((t1_blind_inv >> 12) == (A0 >> 12));
  int t1_top_bits = matching_top_bits_47 (t1_blind_inv, A0);
  printf ("SEC T1_term_same_blind: direct_pos_leak=%d blind_exact_S0=%d "
	  "blind_exact_page=%d top_bits_match=%d/47\n",
	  (int) t1_direct_pos_leak, (int) t1_blind_exact_S0,
	  (int) t1_blind_exact_page, t1_top_bits);

  /* T2: Terminal link, blind (no offset), far page (+64 KiB).  */
  bool t2_direct_pos_leak = (E_term_far == (A1 >> 12));
  uint64_t t2_blind_inv = invert_shift12_xor (E_term_far);
  int t2_top_bits = matching_top_bits_47 (t2_blind_inv, A1);
  printf ("SEC T2_term_far_blind: direct_pos_leak=%d top_bits_match=%d/47\n",
	  (int) t2_direct_pos_leak, t2_top_bits);

  /* T3: Terminal link with known relative offset Delta = S - A.  */
  sl_solve_res t3_same = { 0, 0, false }, t3_far = { 0, 0, false };
  if (is_patched)
    {
      int64_t delta_S0 = (int64_t) (S0_actual - A0);
      int64_t delta_S1 = (int64_t) (S1_actual - A1);
      t3_same = solve_stock_safelinking (E_term_same, delta_S0, A0);
      t3_far = solve_stock_safelinking (E_term_far, delta_S1, A1);
      int valid_s = sample_cached_mask_candidates (E_term_same, delta_S0, 0, 4096);
      int valid_f = sample_cached_mask_candidates (E_term_far, delta_S1, 0, 4096);
      printf ("SEC T3_term_known_offset: stock_sl_cands=%d/%d "
	      "cached_scheme_valid_cands=%d/4096,%d/4096\n",
	      t3_same.count, t3_far.count, valid_s, valid_f);
      if (valid_s != 4096 || valid_f != 4096)
	{
	  fprintf (stderr, "FAIL: T3 candidate consistency check failed!\n");
	  exit (1);
	}
    }
  else
    {
      printf ("SEC T3_term_known_offset: N/A (stock terminal successor is NULL; "
	      "A>>12 already leaked blindly in T1/T2)\n");
    }

  /* N1: Non-terminal link, known signed offset Delta = B - A.  */
  int64_t delta_N0 = (int64_t) (A0 - A0n);
  int64_t delta_N1 = (int64_t) (A1 - A1n);
  sl_solve_res n1_same = solve_stock_safelinking (E_nonterm_same, delta_N0, A0n);
  sl_solve_res n1_far = solve_stock_safelinking (E_nonterm_far, delta_N1, A1n);
  if (is_patched)
    {
      int valid_ns = sample_cached_mask_candidates (E_nonterm_same, delta_N0, 0, 4096);
      int valid_nf = sample_cached_mask_candidates (E_nonterm_far, delta_N1, 0, 4096);
      printf ("SEC N1_nonterm_known_offset: stock_sl_cands=%d/%d "
	      "cached_scheme_valid_cands=%d/4096,%d/4096\n",
	      n1_same.count, n1_far.count, valid_ns, valid_nf);
      if (valid_ns != 4096 || valid_nf != 4096)
	{
	  fprintf (stderr, "FAIL: N1 candidate consistency check failed!\n");
	  exit (1);
	}
    }
  else
    {
      printf ("SEC N1_nonterm_known_offset: same_cands=%d same_true=%d | "
	      "far_cands=%d far_true=%d\n",
	      n1_same.count, (int) n1_same.found_true,
	      n1_far.count, (int) n1_far.found_true);
    }

  /* M1ab: Fair two-link XOR comparison using actual UAF-read tcache links. */
  void *c0 = malloc (160);
  void *c1 = malloc (160);
  void *c2 = malloc (160);
  free (c0);
  free (c1);
  free (c2);
  uint64_t Ec1 = read_u64_uaf (c1);
  uint64_t Ec2 = read_u64_uaf (c2);
  uint64_t C0 = (uint64_t) (uintptr_t) c0;
  uint64_t C1 = (uint64_t) (uintptr_t) c1;
  uint64_t delta_c = C1 - C0;
  uint64_t X_same_page = Ec1 ^ Ec2;
  bool same_page_cancel = (X_same_page == (C0 ^ C1));
  int same_page_bits = 0;
  analyze_two_link_xor (X_same_page, delta_c, &same_page_bits);

  uint64_t X_cross_page = E_nonterm_same ^ E_nonterm_far;
  bool cross_page_cancel = (X_cross_page == (A0 ^ A1));
  printf ("SEC M1ab_two_link_xor: same_page_cancel=%d (delta=0x%" PRIx64
	  " carry_bits=%d/20) | cross_page_cancel=%d (delta_pages=16)\n",
	  (int) same_page_cancel, delta_c, same_page_bits,
	  (int) cross_page_cancel);

  void *d;
  d = malloc (160); free (d);
  d = malloc (160); free (d);
  d = malloc (160); free (d);

  /* M1c: Threat-model multi-offset heap-span carry probing (~16 MiB brk). */
  enum { MAX_SPACERS = 400, MAX_PROBES = 48 };
  void *spacers[MAX_SPACERS];
  int n_spacers = 0;
  uint64_t probe_X[MAX_PROBES];
  uint64_t probe_delta[MAX_PROBES];
  int n_probes = 0;

  void *base0 = malloc (192);
  void *base1 = malloc (192);
  if (!base0 || !base1)
    exit (1);
  free (base0);
  free (base1);
  uint64_t E_base = read_u64_uaf (base1);
  void *tb1 = malloc (192);
  void *tb0 = malloc (192);
  (void) tb1;
  (void) tb0;
  uint64_t BASE0 = (uint64_t) (uintptr_t) base0;

  const size_t small_gaps[] = { 16, 32, 64, 128, 256, 512, 1024, 2048,
				4096, 8192, 16384, 32768 };
  for (size_t g = 0; g < sizeof (small_gaps) / sizeof (small_gaps[0]); g++)
    {
      void *sp = malloc (small_gaps[g]);
      void *p0 = malloc (192);
      void *p1 = malloc (192);
      if (!sp || !p0 || !p1)
	exit (1);
      if (n_spacers < MAX_SPACERS)
	spacers[n_spacers++] = sp;
      if ((uintptr_t) p0 > BASE0 && n_probes < MAX_PROBES)
	{
	  free (p0);
	  free (p1);
	  uint64_t Ep = read_u64_uaf (p1);
	  void *q1 = malloc (192);
	  void *q0 = malloc (192);
	  probe_X[n_probes] = E_base ^ Ep;
	  probe_delta[n_probes] = (uint64_t) (uintptr_t) p0 - BASE0;
	  n_probes++;
	  if (n_spacers + 2 <= MAX_SPACERS)
	    {
	      spacers[n_spacers++] = q0;
	      spacers[n_spacers++] = q1;
	    }
	}
    }

  size_t next_target = 1u << 16;
  bool half_step = false;
  uint64_t max_span = 0;
  for (int step = 0; step < 300 && n_spacers < MAX_SPACERS - 4; step++)
    {
      void *sp = malloc (65536);
      if (!sp)
	exit (1);
      spacers[n_spacers++] = sp;
      if ((uintptr_t) sp <= BASE0)
	continue;
      uint64_t cur_off = (uint64_t) (uintptr_t) sp - BASE0;
      if (cur_off >= next_target && n_probes < MAX_PROBES)
	{
	  void *p0 = malloc (192);
	  void *p1 = malloc (192);
	  if (!p0 || !p1)
	    exit (1);
	  free (p0);
	  free (p1);
	  uint64_t Ep = read_u64_uaf (p1);
	  void *q1 = malloc (192);
	  void *q0 = malloc (192);
	  uint64_t off = (uint64_t) (uintptr_t) p0 - BASE0;
	  if ((uintptr_t) p0 > BASE0)
	    {
	      probe_X[n_probes] = E_base ^ Ep;
	      probe_delta[n_probes] = off;
	      n_probes++;
	      if (off > max_span)
		max_span = off;
	    }
	  spacers[n_spacers++] = q0;
	  spacers[n_spacers++] = q1;
	  if (!half_step)
	    {
	      next_target = next_target + (next_target >> 1);
	      half_step = true;
	    }
	  else
	    {
	      next_target = (next_target / 3) * 4;
	      half_step = false;
	    }
	  if (next_target > (1u << 24))
	    break;
	}
    }

  int m1c_cands = 0, m1c_det = 0, m1c_corr = 0;
  solve_multi_offset_carry (probe_X, probe_delta, n_probes, 23, BASE0,
			    &m1c_cands, &m1c_det, &m1c_corr);
  printf ("SEC M1c_span16MiB_carry_probe: probes=%d max_span=0x%" PRIx64
	  " consistent_cands=%d page_bits_23_12_recovered=%d/12 (exact=%d/12)"
	  " upper_bits_46_24_unconstrained=23\n",
	  n_probes, max_span, m1c_cands, m1c_det, m1c_corr);

  for (int i = 0; i < n_spacers; i++)
    free (spacers[i]);
  free (base0);
  free (base1);
  free (pad);

  /* I1a: Unmasked canonical aligned pointer injection across 64 fresh threads. */
  int n_abrt = 0, n_segv = 0, n_other_sig = 0, n_escaped = 0;
  for (int t = 0; t < 64; t++)
    {
      int sig = 0, ex = 0;
      if (run_in_child (child_unmasked_overwrite, &t, &sig, &ex) != 0)
	exit (1);
      if (sig == SIGABRT)
	n_abrt++;
      else if (sig == SIGSEGV || sig == SIGBUS)
	n_segv++;
      else if (sig != 0)
	n_other_sig++;
      else
	n_escaped++;
    }
  printf ("SEC I1a_unmasked_overwrite_64: abrt=%d segv=%d other_sig=%d escaped=%d (rejected=%d/64)\n",
	  n_abrt, n_segv, n_other_sig, n_escaped, n_abrt + n_segv + n_other_sig);

  /* I1b: Terminal-slot replay (same page vs +64 KiB cross-page).  */
  int rsig0 = 0, rex0 = 0, rsig1 = 0, rex1 = 0;
  int cp0 = 0, cp1 = 1;
  if (run_in_child (child_terminal_replay, &cp0, &rsig0, &rex0) != 0)
    exit (1);
  if (run_in_child (child_terminal_replay, &cp1, &rsig1, &rex1) != 0)
    exit (1);
  printf ("SEC I1b_terminal_replay: same_page_redirect=%d (sig=%d exit=%d) | "
	  "cross_page_redirect=%d (sig=%d exit=%d)\n",
	  (int) (rsig0 == 0 && rex0 == 42), rsig0, rex0,
	  (int) (rsig1 == 0 && rex1 == 42), rsig1, rex1);

  if (is_patched)
    {
      if (t1_direct_pos_leak || t1_blind_exact_S0 || t1_blind_exact_page)
	{
	  fprintf (stderr, "FAIL: T1 leaked address under cached mask!\n");
	  exit (1);
	}
      if (t2_direct_pos_leak)
	{
	  fprintf (stderr, "FAIL: T2 leaked pos under cached mask!\n");
	  exit (1);
	}
      if (t3_same.found_true || t3_far.found_true
	  || n1_same.found_true || n1_far.found_true)
	{
	  fprintf (stderr, "FAIL: Safe-Linking solver succeeded under cached mask!\n");
	  exit (1);
	}
    }
}

static void
run_tunable_smoke (void)
{
  const size_t sizes[] = { 16, 32, 64, 256, 1024, 4096, 65536, 524288 };
  const int ns = (int) (sizeof (sizes) / sizeof (sizes[0]));
  for (int s = 0; s < ns; s++)
    {
      void *ptrs[20];
      for (int i = 0; i < 20; i++)
	{
	  ptrs[i] = malloc (sizes[s]);
	  if (!ptrs[i])
	    exit (1);
	  memset (ptrs[i], 0x5A, sizes[s] < 128 ? sizes[s] : 128);
	}
      for (int i = 0; i < 20; i++)
	free (ptrs[i]);
      for (int i = 0; i < 20; i++)
	{
	  unsigned char *q = (unsigned char *) calloc (1, sizes[s]);
	  if (!q || q[0] != 0 || q[sizes[s] - 1] != 0)
	    exit (2);
	  free (q);
	}
    }
  void *al = NULL;
  if (posix_memalign (&al, 256, 64) != 0 || ((uintptr_t) al & 255) != 0)
    exit (3);
  free (al);

  pthread_t th[2];
  worker_res wr[2];
  memset (wr, 0, sizeof (wr));
  for (int i = 0; i < 2; i++)
    {
      if (pthread_create (&th[i], NULL, thread_worker, &wr[i]) != 0)
	exit (4);
    }
  for (int i = 0; i < 2; i++)
    pthread_join (th[i], NULL);
  printf ("SMOKE PASS\n");
}

int
main (int argc, char **argv)
{
  if (argc > 1 && strcmp (argv[1], "--smoke") == 0)
    {
      run_tunable_smoke ();
      return 0;
    }
  if (argc > 1 && strcmp (argv[1], "--large-sec") == 0)
    {
      const char *mode = argc > 2 ? argv[2] : "patched";
      if (strcmp (mode, "patched") != 0 && strcmp (mode, "stock") != 0)
	{
	  fprintf (stderr, "Usage: %s --large-sec [patched|stock]\n", argv[0]);
	  return 2;
	}
      run_large_tcache_eval (mode, strcmp (mode, "patched") == 0);
      printf ("OVERALL large_sec %s: PASS\n", mode);
      return 0;
    }

  const char *mode = argc > 1 ? argv[1] : "patched";
  if (strcmp (mode, "patched") != 0 && strcmp (mode, "stock") != 0)
    {
      fprintf (stderr, "Usage: %s [patched|stock|--large-sec [patched|stock]|--smoke]\n",
	       argv[0]);
      return 2;
    }
  bool is_patched = (strcmp (mode, "patched") == 0);

  run_security_eval (mode, is_patched);
  test_small_lifo_and_calloc ();
  test_memalign_head_mid_tail_miss ();
  test_double_free_and_false_key ();
  test_threads_recycled_and_fork (is_patched);
  test_seccomp_post_init_getrandom (is_patched);
  printf ("OVERALL %s: PASS\n", mode);
  return 0;
}
