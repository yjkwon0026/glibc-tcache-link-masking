#define _GNU_SOURCE
#include <gnu/libc-version.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <x86intrin.h>

enum { MAX_WORKERS = 4, STEPS = 4096 };
static pthread_barrier_t barrier;
struct sample {
    int cpu;
    const char *mode;
    uint64_t start, end, ticks, pairs;
};
static uint64_t nanos(void) {
    struct timespec ts;
    if (clock_gettime(CLOCK_MONOTONIC_RAW, &ts)) abort();
    return ts.tv_sec * 1000000000ULL + ts.tv_nsec;
}
static uint64_t stamp(void) {
    _mm_lfence();
    uint64_t t = __rdtsc();
    _mm_lfence();
    return t;
}
static void *checked(size_t n) {
    void *p = malloc(n);
    if (!p) abort();
    return p;
}
static void batch(size_t n, unsigned depth) {
    void *p[16];
    for (unsigned i = 0; i < depth; ++i) p[i] = checked(n);
    for (unsigned i = 0; i < depth; ++i) free(p[i]);
}
static uint64_t workload(const char *mode, unsigned rounds, const unsigned *trace) {
    uint64_t pairs = 0;
    if (!strcmp(mode, "one") || !strcmp(mode, "resident")) {
        for (unsigned i = 0; i < rounds; ++i) free(checked(64));
        return rounds;
    }
    if (!strcmp(mode, "mixed")) {
        for (unsigned i = 0; i < rounds / 4; ++i) {
            unsigned r = trace[i % STEPS];
            unsigned depth = 1 + r % 7;
            batch(16 * (1 + ((r >> 8) % 64)), depth);
            pairs += depth;
        }
        return pairs;
    }
    unsigned depth = !strcmp(mode, "burst") ? 7 : 16;
    for (unsigned i = 0; i < rounds / depth; ++i) batch(64, depth);
    return (rounds / depth) * depth;
}
#include <sys/resource.h>
struct worker_clock {
    uint64_t start_ns, wall_ns, cpu_ns;
    long switches, blocked, faults;
};
static struct worker_clock details[CPU_SETSIZE];
static uint64_t cpu_time(void) {
    struct timespec ts;
    if (clock_gettime(CLOCK_THREAD_CPUTIME_ID, &ts)) abort();
    return ts.tv_sec*1000000000ULL+ts.tv_nsec;
}
static void *run(void *arg) {
    struct sample *s = arg;
    cpu_set_t set;
    CPU_ZERO(&set);
    CPU_SET(s->cpu, &set);
    if (sched_setaffinity(0, sizeof set, &set)) abort();
    unsigned trace[STEPS], state = 1234567;
    for (int i = 0; i < STEPS; ++i) {
        state = 1664525u * state + 1013904223u;
        trace[i] = state;
    }
    if (!strcmp(s->mode, "resident")) batch(64, 7);
    workload(s->mode, 200000, trace);
    int rc = pthread_barrier_wait(&barrier);
    if (rc && rc != PTHREAD_BARRIER_SERIAL_THREAD) abort();
    struct rusage before, after;
    if (getrusage(RUSAGE_THREAD, &before)) abort();
    uint64_t cpu0 = cpu_time();
    s->start = nanos();
    uint64_t begin = stamp();
    s->pairs = workload(s->mode, 4000000, trace);
    s->ticks = stamp() - begin;
    s->end = nanos();
    uint64_t cpu1 = cpu_time();
    if (getrusage(RUSAGE_THREAD, &after)) abort();
    details[s->cpu] = (struct worker_clock) {s->start, s->end - s->start, cpu1 - cpu0,
        after.ru_nivcsw - before.ru_nivcsw, after.ru_nvcsw - before.ru_nvcsw,
        after.ru_minflt - before.ru_minflt};
    return NULL;
}
int main(int argc, char **argv) {
    if (argc < 3 || argc > MAX_WORKERS + 2 || strcmp(gnu_get_libc_version(), "2.39"))
        return 2;
    if (strcmp(argv[1],"one") && strcmp(argv[1],"resident") &&
        strcmp(argv[1],"burst") && strcmp(argv[1],"mixed") &&
        strcmp(argv[1],"overflow")) return 2;
    int n = argc - 2;
    struct sample samples[MAX_WORKERS] = {0};
    pthread_t threads[MAX_WORKERS];
    if (pthread_barrier_init(&barrier, NULL, n)) abort();
    for (int i = 0; i < n; ++i) {
        char *end;
        long c = strtol(argv[i+2], &end, 10);
        if (*end || end == argv[i+2] || c < 0 || c >= CPU_SETSIZE) return 2;
        samples[i].cpu = c;
        samples[i].mode = argv[1];
        if (n == 1) run(&samples[i]);
        else if (pthread_create(&threads[i], NULL, run, &samples[i])) abort();
    }
    uint64_t start = UINT64_MAX, end = 0, ticks = 0, pairs = 0;
    for (int i = 0; i < n; ++i) {
        if (n > 1 && pthread_join(threads[i], NULL)) abort();
        if (samples[i].start < start) start = samples[i].start;
        if (samples[i].end > end) end = samples[i].end;
        ticks += samples[i].ticks;
        pairs += samples[i].pairs;
    }
    printf("%lu,%lu,%lu\n", pairs, end-start, ticks);
    for (int i=0; i<n; i++) {
        struct worker_clock d=details[samples[i].cpu];
        printf("%d,%lu,%lu,%lu,%ld,%ld,%ld\n", samples[i].cpu, d.start_ns-start, d.wall_ns, d.cpu_ns,
                d.switches, d.blocked, d.faults);
    }
    return 0;
}
