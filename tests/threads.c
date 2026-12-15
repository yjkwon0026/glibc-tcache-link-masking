#define _GNU_SOURCE
#include <gnu/libc-version.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#ifdef LIFECYCLE
#include <sys/wait.h>
#include <unistd.h>
#endif

#ifndef WORKERS
# define WORKERS 16
#endif
static pthread_barrier_t ready, release_workers;
static void check(int code) {
    if (code != 0) {
        fprintf(stderr, "pthread error: %s\n", strerror(code));
        exit(1);
    }
}
static void wait_for(pthread_barrier_t *barrier) {
    int rc = pthread_barrier_wait(barrier);
    if (rc != PTHREAD_BARRIER_SERIAL_THREAD) check(rc);
}

static void warm_cache(void) {
    void *p[7];
    for (int i = 0; i < 7; i++) {
        p[i] = malloc(64);
        if (!p[i]) abort();
    }
    for (int i = 0; i < 7; i++) free(p[i]);
}

static void *worker(void *unused) {
    (void)unused;
    warm_cache();
    wait_for(&ready);
    wait_for(&release_workers);
    return NULL;
}

/* All workers have live, initialized tcaches at this debugger stop. */
__attribute__((noipa)) static void sample_ready(void) {
    __asm__ volatile ("" ::: "memory");
}

#ifdef LIFECYCLE
__attribute__((noipa)) static void single_survivor(void) {
    __asm__ volatile ("" ::: "memory");
}

static void check_fork(void) {
    pid_t pid = fork();
    if (pid < 0) abort();
    if (pid == 0) {
        single_survivor();
        _exit(0);
    }
    int status;
    if (waitpid(pid, &status, 0) != pid || status != 0) abort();
}
#endif

int main(int argc, char **argv) {
    if (argc != 2 || strcmp(gnu_get_libc_version(), "2.39")) return 2;
    pthread_t threads[WORKERS];
    pthread_attr_t attr;
    check(pthread_attr_init(&attr));
    if (!strcmp(argv[1], "guard64k"))
        check(pthread_attr_setguardsize(&attr, 65536));
    else if (strcmp(argv[1], "default")) return 2;
    check(pthread_barrier_init(&ready, NULL, WORKERS + 1));
    check(pthread_barrier_init(&release_workers, NULL, WORKERS + 1));
    warm_cache();
    for (int i = 0; i < WORKERS; i++)
        check(pthread_create(&threads[i], &attr, worker, NULL));
    wait_for(&ready);
    sample_ready();
#ifdef LIFECYCLE
    check_fork();
#endif
    wait_for(&release_workers);
    for (int i = 0; i < WORKERS; i++) check(pthread_join(threads[i], NULL));
#ifdef LIFECYCLE
    single_survivor();
    warm_cache();
#endif
    check(pthread_attr_destroy(&attr));
    check(pthread_barrier_destroy(&ready));
    check(pthread_barrier_destroy(&release_workers));
    return 0;
}
