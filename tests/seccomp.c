/* Linux x86-64 regression check for lazy cache initialization under seccomp.  */
#define _GNU_SOURCE
#include <assert.h>
#include <gnu/libc-version.h>
#include <linux/audit.h>
#include <linux/filter.h>
#include <linux/seccomp.h>
#include <malloc.h>
#include <pthread.h>
#include <signal.h>
#include <stddef.h>
#include <string.h>
#include <sys/prctl.h>
#include <sys/syscall.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#if !defined __x86_64__ || defined __ILP32__
# error "This test uses the Linux x86-64 syscall ABI."
#endif

static int cached;

static void *
worker (void *unused)
{
  (void) unused;
  void *p = malloc (64);
  assert (p != NULL);
  free (p);
  p = malloc (64);
  assert (p != NULL);
  size_t before = mallinfo2 ().uordblks;
  free (p);
  size_t after = mallinfo2 ().uordblks;
  assert (cached ? before == after : before > after);
  return NULL;
}

/* Verify the filter in disposable children before starting any worker.  */
static void
check_blocked (long number)
{
  pid_t child = fork ();
  assert (child >= 0);
  if (child == 0)
    {
      unsigned char byte;
      struct timespec now;
      if (number == SYS_getrandom)
        syscall (number, &byte, sizeof (byte), 0);
      else if (number == SYS_clock_gettime)
        syscall (number, CLOCK_MONOTONIC, &now);
      else
        syscall (number);
      _exit (1);
    }
  int status;
  assert (waitpid (child, &status, 0) == child);
  assert (WIFSIGNALED (status) && WTERMSIG (status) == SIGSYS);
}

int
main (int argc, char **argv)
{
  assert (argc == 2 && strcmp (gnu_get_libc_version (), "2.44") == 0);
  cached = strcmp (argv[1], "cached") == 0;
  assert (cached || strcmp (argv[1], "disabled") == 0);
  struct sock_filter rules[] = {
    BPF_STMT (BPF_LD | BPF_W | BPF_ABS, offsetof (struct seccomp_data, arch)),
    BPF_JUMP (BPF_JMP | BPF_JEQ | BPF_K, AUDIT_ARCH_X86_64, 1, 0),
    BPF_STMT (BPF_RET | BPF_K, SECCOMP_RET_KILL_PROCESS),
    BPF_STMT (BPF_LD | BPF_W | BPF_ABS, offsetof (struct seccomp_data, nr)),
    BPF_JUMP (BPF_JMP | BPF_JEQ | BPF_K, SYS_getrandom, 0, 1),
    BPF_STMT (BPF_RET | BPF_K, SECCOMP_RET_KILL_PROCESS),
    BPF_JUMP (BPF_JMP | BPF_JEQ | BPF_K, SYS_gettid, 0, 1),
    BPF_STMT (BPF_RET | BPF_K, SECCOMP_RET_KILL_PROCESS),
    BPF_JUMP (BPF_JMP | BPF_JEQ | BPF_K, SYS_clock_gettime, 0, 1),
    BPF_STMT (BPF_RET | BPF_K, SECCOMP_RET_KILL_PROCESS),
    BPF_STMT (BPF_RET | BPF_K, SECCOMP_RET_ALLOW)
  };
  struct sock_fprog prog = { sizeof (rules) / sizeof (rules[0]), rules };
  assert (prctl (PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0) == 0);
  assert (prctl (PR_SET_SECCOMP, SECCOMP_MODE_FILTER, &prog) == 0);

  check_blocked (SYS_getrandom);
  check_blocked (SYS_gettid);
  check_blocked (SYS_clock_gettime);

  for (int i = 0; i < 8; ++i)
    {
      pthread_t t;
      assert (pthread_create (&t, NULL, worker, NULL) == 0);
      assert (pthread_join (t, NULL) == 0);
    }
}
