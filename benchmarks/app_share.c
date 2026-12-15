/* Stock-only CPU sampling for single-threaded Linux x86-64 benchmark runs.
   The launcher verifies the malloc.os symbol layout before compilation. */
#define _GNU_SOURCE
#include <signal.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/time.h>
#include <ucontext.h>
#include <unistd.h>

_Static_assert(ATOMIC_LONG_LOCK_FREE == 2, "requires lock-free 64-bit counters");
static _Atomic uintptr_t start;
static volatile sig_atomic_t total, inside;

static void sample(int number, siginfo_t *info, void *frame)
{
    (void)number;
    (void)info;
    const ucontext_t *context = frame;
    const uintptr_t pc = context->uc_mcontext.gregs[REG_RIP];
    total++;
    if (pc - atomic_load_explicit(&start, memory_order_relaxed) < ALLOC_BYTES)
        inside++;
}

__attribute__((constructor)) static void begin(void)
{
    struct sigaction current, handler = {.sa_sigaction = sample, .sa_flags = SA_SIGINFO | SA_RESTART};
    struct itimerval existing;
    const struct timeval tick = {.tv_usec = 1000};
    const struct itimerval timer = {.it_value = tick, .it_interval = tick};
    atomic_store(&start, (uintptr_t)malloc - ALLOC_OFFSET);
    if (sigaction(SIGPROF, NULL, &current) || current.sa_handler != SIG_DFL ||
        getitimer(ITIMER_PROF, &existing) || existing.it_value.tv_sec ||
        existing.it_value.tv_usec || sigemptyset(&handler.sa_mask) ||
        sigaction(SIGPROF, &handler, NULL) || setitimer(ITIMER_PROF, &timer, NULL))
        _exit(125);
}

__attribute__((destructor)) static void finish(void)
{
    const struct itimerval stop = {0};
    if (setitimer(ITIMER_PROF, &stop, NULL) ||
        dprintf(STDERR_FILENO, "%d,%d\n", inside, total) < 0)
        _exit(125);
}
