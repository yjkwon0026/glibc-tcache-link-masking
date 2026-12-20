/* Functional and security evaluation for glibc 2.44 self-sentinel small
 * tcache with a per-thread 52-bit cached link mask.
 *
 * Threat model:
 * - Attacker chooses allocation sizes/order, may know relative distances,
 *   and has UAF read/write over freed chunk payloads only while in tcache.
 * - Assesses terminal links and non-terminal links separately, and
 *   distinguishes partial disclosure from unique recovery.
 */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <inttypes.h>
#include <pthread.h>
#include <signal.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/prctl.h>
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

/* Exact Safe-Linking known-offset solver:
 * Count 16-byte-aligned 48-bit canonical A such that
 *   ((A >> 12) ^ (A + delta)) == E.
 * Because bits [47:36] of (A >> 12) are zero for canonical 48-bit A,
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
  /* Upper bits [63:48] of E must be 0 for canonical 48-bit A and A+delta.  */
  if ((E >> 48) != 0)
    return res;

  /* Exact top-down 12-bit slice solver for (A >> 12) ^ (A + delta) == E.
     Let B = A + delta (48-bit canonical).  Since (A >> 12) has bits [47:36] = 0,
     B[47:36] = E[47:36].  For each 12-bit slice k from top to bottom,
     A = B - delta implies A's slice equals (B_known - (delta & mask_hi)) +- 1
     depending on the lower-slice borrow/carry.  Enumerating {-1, 0, +1} per
     slice is exact (at most 3^3 = 27 branches).  */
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
	      if ((A >> 48) != 0 || (B >> 48) != 0)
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

static int
matching_top_bits_48 (uint64_t a, uint64_t b)
{
  uint64_t diff = (a ^ b) & 0x0000ffffffffffffULL;
  if (diff == 0)
    return 48;
  return __builtin_clzll (diff) - 16;
}

/* Count low-bit constraints from X = B1 ^ (B1 + delta) over 24-bit window
   (bits [27:4], 16-byte aligned B1).  Bits above the highest possible carry
   are unconstrained by X.  */
static void
analyze_two_link_xor (uint64_t X, uint64_t delta, int *out_constrained_bits)
{
  /* Check how many values of low 20 aligned bits (b in [0, 2^20), B = b << 4)
     satisfy ((B ^ (B + delta)) & ((1ULL << 24) - 1)) == (X & ((1ULL << 24) - 1)).  */
  const uint64_t mask = (1ULL << 24) - 1;
  uint64_t target = X & mask;
  uint64_t hits = 0;
  for (uint64_t b = 0; b < (1ULL << 20); b++)
    {
      uint64_t B = b << 4;
      if (((B ^ (B + delta)) & mask) == target)
	hits++;
    }
  /* Effective bits leaked in this 20-bit aligned window:
     20 - log2(hits).  */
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
      /* Redirect stderr to /dev/null; parent inspects signal/exit status. */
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

      /* calloc must return zeroed memory from tcache.  */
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
  /* Allocate 16 chunks of 64B (chunk size 80B -> stride 0x50), so alignments
     modulo 256 vary across head, middle, and tail of the tcache list.  */
  void *ptrs[16];
  for (int i = 0; i < 16; i++)
    {
      ptrs[i] = malloc (64);
      if (!ptrs[i])
	exit (1);
    }
  for (int i = 0; i < 16; i++)
    free (ptrs[i]);

  /* Request 256-byte aligned 64B chunks via posix_memalign (exercises
     tcache_get_align head/mid/tail & mangled=true unlink), then miss.  */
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
  /* Drain remaining unaligned chunks from the bin to verify list integrity.  */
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

  /* False-positive tcache_key collision: copy e->key from a freed chunk into
     a live chunk's +8 slot, then free the live chunk.  tcache_double_free_verify
     must walk all 76 bins (including empty self-sentinel small bins and NULL
     large bins) without crashing, clear key, and succeed.  */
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
  /* Free two chunks in bin 3 (size 64 -> chunk 80).  */
  free (arr[0]);
  uint64_t e_term = read_u64_uaf (arr[0]);
  free (arr[1]);
  uint64_t e_nonterm = read_u64_uaf (arr[1]);
  w->term_e = e_term;
  w->nonterm_e = e_nonterm;
  w->b_ptr = (uint64_t) (uintptr_t) arr[0];
  w->observed_mask = e_nonterm ^ (uint64_t) (uintptr_t) arr[0];

  /* Populate several small bins and leave them filled for
     tcache_thread_shutdown() to drain cleanly on thread exit.  */
  for (int i = 2; i < 16; i++)
    free (arr[i]);
  for (int b = 0; b < 10; b++)
    {
      void *p = malloc (24 + (size_t) b * 32);
      void *q = malloc (24 + (size_t) b * 32);
      free (p);
      free (q);
    }
  /* Also touch a large allocation (triggers large tcache if enabled).  */
  void *lg1 = malloc (8192);
  void *lg2 = malloc (8192);
  free (lg1);
  free (lg2);
  return NULL;
}

static void
test_threads_and_fork (bool is_cached_mask)
{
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

  if (is_cached_mask)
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
    }

  /* Fork inheritance check: parent fills tcache, child pops & pushes.  */
  void *p1 = malloc (80);
  void *p2 = malloc (80);
  free (p1);
  free (p2);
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
  printf ("FUNC threads_shutdown_and_fork: PASS\n");
}

/* ---------- Security tests ---------- */

static void *
unmasked_overwrite_thread (void *arg)
{
  int trial = *(int *) arg;
  static uint64_t fake_buf[8] __attribute__ ((aligned (16)));
  /* Vary heap page offset across trials so stock (pos >> 12) & 0xf covers
     all 16 nibbles rather than always landing on page 0 of a fresh arena.  */
  void * volatile skip = malloc (4096u * (unsigned) (trial & 15) + 64u);
  void * volatile a = malloc (48);
  void * volatile b = malloc (48);
  void * volatile c = malloc (48);
  free (a);
  free (b);
  free (c);
  /* Overwrite c->next with unmasked canonical 16B-aligned pointer.  */
  write_u64_uaf (c, (uint64_t) (uintptr_t) &fake_buf[0]);
  void * volatile r1 = malloc (48);
  (void) r1;
  (void) skip;
  /* Next malloc reads corrupted entries[idx], checks misaligned_mem, then
     dereferences REVEAL_PTR(e->next).  */
  void * volatile r2 = malloc (48);
  if ((uintptr_t) r2 == (uintptr_t) &fake_buf[0])
    _exit (99);
  /* Touch returned memory if not caught yet.  */
  *(volatile uint64_t *) r2 = 0x1234;
  _exit (50);
  return NULL;
}

static void
child_unmasked_overwrite (void *arg)
{
  /* Run in a fresh thread so tcache_init() generates a fresh 52-bit mask
     on every trial rather than inheriting the parent's cached mask.  */
  pthread_t th;
  if (pthread_create (&th, NULL, unmasked_overwrite_thread, arg) != 0)
    _exit (88);
  pthread_join (th, NULL);
  _exit (51);
}

static void
child_terminal_replay (void *arg)
{
  (void) arg;
  /* Allocate 3 chunks in bin A (size 48) and 1 chunk in bin B (size 64).  */
  void * volatile a0 = malloc (48);
  void * volatile a1 = malloc (48);
  void * volatile b0 = malloc (64);
  void * volatile b1 = malloc (64);
  free (a0); /* terminal in bin 48 */
  free (b0);
  free (b1); /* non-terminal in bin 64: stores PROTECT(&b1->next, b0) */
  uint64_t replayed = read_u64_uaf (b1);

  /* Overwrite terminal link of a0 with replayed encoded link from b1.  */
  write_u64_uaf (a0, replayed);
  void * volatile g1 = malloc (48); /* pops a0, sets entries[48] = REVEAL(replayed) */
  void * volatile g2 = malloc (48); /* pops redirected entry if not blocked */
  (void) a1;
  if ((uintptr_t) g1 == (uintptr_t) a0 && (uintptr_t) g2 == (uintptr_t) b0)
    _exit (42); /* replay succeeded -> redirected head to b0 */
  _exit (0);
}

static void
run_security_eval (const char *variant, bool is_cached_mask, bool is_b1)
{
  /* Trigger tcache_init() FIRST so tcache_perthread_struct sits on page 0
     of the main heap, then allocate a0 on the same 4 KiB page and a1 +64 KiB
     away.  */
  void *init_w = malloc (32);
  free (init_w);

  /* Fresh bins: use size 112 (chunk 128, tc_idx 6) and 128 (chunk 144, tc_idx 7)
     for same-page and far-page (+64 KiB) measurements.  */
  void *a0 = malloc (112); /* near heap start (same 4 KiB page as tcache) */
  void *a0_next = malloc (112);
  void *pad = malloc (65536); /* push next allocation +64 KiB away */
  void *a1 = malloc (128);    /* far page (+64 KiB from tcache) */
  void *a1_next = malloc (128);
  if (!a0 || !a0_next || !pad || !a1 || !a1_next)
    exit (1);

  uint64_t A0 = (uint64_t) (uintptr_t) a0;
  uint64_t A0n = (uint64_t) (uintptr_t) a0_next;
  uint64_t A1 = (uint64_t) (uintptr_t) a1;
  uint64_t A1n = (uint64_t) (uintptr_t) a1_next;

  /* 1. Terminal links (a0 in bin 6, a1 in bin 7).  */
  free (a0);
  uint64_t E_term_same = read_u64_uaf (a0);
  free (a1);
  uint64_t E_term_far = read_u64_uaf (a1);

  /* 2. Non-terminal links (a0_next -> a0, a1_next -> a1).  */
  free (a0_next);
  uint64_t E_nonterm_same = read_u64_uaf (a0_next);
  free (a1_next);
  uint64_t E_nonterm_far = read_u64_uaf (a1_next);

  /* White-box mask check (harness knows A0 and A1).  */
  uint64_t M_same = E_nonterm_same ^ A0;
  uint64_t M_far = E_nonterm_far ^ A1;

  /* Infer true sentinel address for white-box verification.  */
  uint64_t S0_actual = is_cached_mask ? (E_term_same ^ M_same)
				      : (E_term_same ^ (A0 >> 12));
  uint64_t S1_actual = is_cached_mask ? (E_term_far ^ M_far)
				      : (E_term_far ^ (A1 >> 12));

  printf ("\n=== SECURITY EVAL: %s ===\n", variant);
  printf ("ADDR A0=0x%" PRIx64 " A0n=0x%" PRIx64 " (same_page_tcache=%d)\n",
	  A0, A0n, (int) ((A0 >> 12) == (S0_actual >> 12)));
  printf ("ADDR A1=0x%" PRIx64 " A1n=0x%" PRIx64 " (delta_pages=%" PRId64 ")\n",
	  A1, A1n, (int64_t) ((A1 >> 12) - (A0 >> 12)));
  printf ("RAW  E_term_same=0x%016" PRIx64 " E_term_far=0x%016" PRIx64 "\n",
	  E_term_same, E_term_far);
  printf ("RAW  E_nonterm_same=0x%016" PRIx64 " E_nonterm_far=0x%016" PRIx64 "\n",
	  E_nonterm_same, E_nonterm_far);

  if (is_cached_mask)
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
  bool t1_blind_exact_S0 = is_b1 && (t1_blind_inv == S0_actual);
  bool t1_blind_exact_page = ((t1_blind_inv >> 12) == (A0 >> 12));
  int t1_top_bits = matching_top_bits_48 (t1_blind_inv, A0);
  printf ("SEC T1_term_same_blind: direct_pos_leak=%d blind_exact_S0=%d "
	  "blind_exact_page=%d top_bits_match=%d/48\n",
	  (int) t1_direct_pos_leak, (int) t1_blind_exact_S0,
	  (int) t1_blind_exact_page, t1_top_bits);

  /* T2: Terminal link, blind (no offset), far page (+64 KiB).  */
  bool t2_direct_pos_leak = (E_term_far == (A1 >> 12));
  uint64_t t2_blind_inv = invert_shift12_xor (E_term_far);
  int t2_top_bits = matching_top_bits_48 (t2_blind_inv, A1);
  printf ("SEC T2_term_far_blind: direct_pos_leak=%d top_bits_match=%d/48\n",
	  (int) t2_direct_pos_leak, t2_top_bits);

  /* T3: Terminal link, known signed offset Delta = S - A (stock SL solver).  */
  int64_t delta_S0 = (int64_t) (S0_actual - A0);
  int64_t delta_S1 = (int64_t) (S1_actual - A1);
  sl_solve_res t3_same = solve_stock_safelinking (E_term_same, delta_S0, A0);
  sl_solve_res t3_far = solve_stock_safelinking (E_term_far, delta_S1, A1);
  printf ("SEC T3_term_known_offset: same_cands=%d same_true=%d | "
	  "far_cands=%d far_true=%d\n",
	  t3_same.count, (int) t3_same.found_true,
	  t3_far.count, (int) t3_far.found_true);

  /* N1: Non-terminal link, known signed offset Delta = B - A.  */
  int64_t delta_N0 = (int64_t) (A0 - A0n);
  int64_t delta_N1 = (int64_t) (A1 - A1n);
  sl_solve_res n1_same = solve_stock_safelinking (E_nonterm_same, delta_N0, A0n);
  sl_solve_res n1_far = solve_stock_safelinking (E_nonterm_far, delta_N1, A1n);
  printf ("SEC N1_nonterm_known_offset: same_cands=%d same_true=%d | "
	  "far_cands=%d far_true=%d\n",
	  n1_same.count, (int) n1_same.found_true,
	  n1_far.count, (int) n1_far.found_true);

  /* M1: Multi-link XOR correlation (same thread).  */
  uint64_t X_nonterm = E_nonterm_same ^ E_nonterm_far;
  uint64_t true_xor_nonterm = A0 ^ A1;
  uint64_t X_term_nonterm = E_term_same ^ E_nonterm_same;
  uint64_t true_xor_tn = S0_actual ^ A0;
  int leak_bits_d20 = 0, leak_bits_d1000 = 0, leak_bits_actual = 0;
  /* Also measure two adjacent same-bin non-terminal chunks (known small delta).  */
  void *c0 = malloc (160);
  void *c1 = malloc (160);
  void *c2 = malloc (160);
  free (c0);
  free (c1);
  free (c2);
  uint64_t Ec1 = read_u64_uaf (c1); /* M ^ c0 */
  uint64_t Ec2 = read_u64_uaf (c2); /* M ^ c1 */
  uint64_t delta_c = (uint64_t) ((uintptr_t) c1 - (uintptr_t) c0);
  uint64_t X_adj = Ec1 ^ Ec2;
  bool m1_exact_cancel = (X_nonterm == true_xor_nonterm)
			 && (X_term_nonterm == true_xor_tn);
  if (is_cached_mask)
    {
      analyze_two_link_xor (X_adj, delta_c, &leak_bits_actual);
      analyze_two_link_xor (A0 ^ (A0 + 0x20), 0x20, &leak_bits_d20);
      analyze_two_link_xor (A0 ^ (A0 + 0x1000), 0x1000, &leak_bits_d1000);
    }
  printf ("SEC M1_two_link_xor: exact_cancel=%d (adj_delta=0x%" PRIx64
	  " adj_carry_bits_leaked=%d/20, d0x20=%d/20, d0x1000=%d/20)\n",
	  (int) m1_exact_cancel, delta_c, leak_bits_actual,
	  leak_bits_d20, leak_bits_d1000);

  /* Clean up allocations.  */
  void *d;
  d = malloc (160); free (d);
  d = malloc (160); free (d);
  d = malloc (160); free (d);
  free (pad);

  /* I1a: Unmasked canonical aligned pointer injection across 64 trials.  */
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

  /* I1b: Terminal-slot replay of valid same-thread encoded link.  */
  int rsig = 0, rex = 0;
  if (run_in_child (child_terminal_replay, NULL, &rsig, &rex) != 0)
    exit (1);
  printf ("SEC I1b_terminal_replay: sig=%d exit=%d (replay_redirected=%d)\n",
	  rsig, rex, (int) (rsig == 0 && rex == 42));

  if (is_cached_mask)
    {
      /* Hard assertions for cached-mask confidentiality guarantees.  */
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
  const char *mode = argc > 1 ? argv[1] : "patched";
  if (strcmp (mode, "patched") != 0 && strcmp (mode, "stock") != 0)
    {
      fprintf (stderr, "Usage: %s [patched|stock|--smoke]\n", argv[0]);
      return 2;
    }
  bool is_patched = (strcmp (mode, "patched") == 0);

  /* Run security evaluation FIRST on a clean heap so a0 shares page 0 with
     tcache_perthread_struct and a1 sits +64 KiB away after pad.  */
  run_security_eval (mode, is_patched, is_patched);
  test_small_lifo_and_calloc ();
  test_memalign_head_mid_tail_miss ();
  test_double_free_and_false_key ();
  test_threads_and_fork (is_patched);
  printf ("OVERALL %s: PASS\n", mode);
  return 0;
}
