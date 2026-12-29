/* Exercise the public allocator interface during tcache lifecycle changes.  */
#define _GNU_SOURCE
#include <assert.h>
#include <gnu/libc-version.h>
#include <pthread.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

static void
exercise (void)
{
  static const size_t large[] =
    { 12288, 8192, 9216, 11264, 8192, 12288, 9216, 11264 };
  for (int round = 0; round < 4; ++round)
    {
      void *batch[64][18];
      for (int b = 0; b < 64; ++b)
        for (int k = 0; k < 18; ++k)
          {
            size_t n = 16 + 16 * b;
            unsigned char *p = calloc (1, n);
            assert (p && !p[0] && !p[n - 1]);
            memset (p, 0x55, n);
            batch[b][k] = p;
          }
      for (int k = 17; k >= 0; --k)
        for (int b = 0; b < 64; ++b)
          free (batch[b][k]);

      void *l[8];
      for (int i = 0; i < 8; ++i)
        {
          l[i] = malloc (large[i]);
          assert (l[i]);
          memset (l[i], i + 1, large[i]);
        }
      for (int i = 0; i < 8; ++i)
        free (l[i]);
      for (int i = 7; i >= 0; --i)
        {
          unsigned char *p = calloc (1, large[i]);
          assert (p && !p[0] && !p[large[i] - 1]);
          l[i] = p;
        }
      for (int i = 0; i < 8; ++i)
        free (l[i]);
      for (size_t a = 32; a <= 4096; a *= 2)
        {
          void *p;
          assert (!posix_memalign (&p, a, a * 2));
          assert (((uintptr_t) p & (a - 1)) == 0);
          free (p);
        }
    }
}

static void *
worker (void *p)
{
  exercise ();
  return p;
}

int
main (void)
{
  assert (strcmp (gnu_get_libc_version (), "2.44.9000") == 0);
  exercise ();
  for (int batch = 0; batch < 4; ++batch)
    {
      pthread_t threads[4];
      for (int i = 0; i < 4; ++i)
        assert (!pthread_create (&threads[i], NULL, worker, NULL));
      for (int i = 0; i < 4; ++i)
        assert (!pthread_join (threads[i], NULL));
    }
  pid_t pid = fork ();
  assert (pid >= 0);
  if (pid == 0)
    {
      exercise ();
      pthread_t t;
      assert (!pthread_create (&t, NULL, worker, NULL));
      assert (!pthread_join (t, NULL));
      _exit (0);
    }
  int status;
  assert (waitpid (pid, &status, 0) == pid);
  assert (WIFEXITED (status) && WEXITSTATUS (status) == 0);
  exercise ();
  return 0;
}
