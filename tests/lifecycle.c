/* Validate public allocator behavior. Inspect objects only during their lifetimes. */
#define _GNU_SOURCE
#include <gnu/libc-version.h>
#include <malloc.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

#define CHECK(x) do { if (!(x)) { \
  fprintf(stderr, "lifecycle.c line %d failed %s\n", __LINE__, #x); \
  abort(); } } while (0)

enum { WORKERS = 4, SLOTS = 48, ROUNDS = 48, WAVES = 3 };
static pthread_barrier_t gate;
static unsigned char *ring[WORKERS][SLOTS];

static unsigned char *take(size_t size, unsigned char tag)
{
    unsigned char *p = malloc(size);
    CHECK(p && (uintptr_t)p % _Alignof(max_align_t) == 0);
    memset(p, tag, size);
    return p;
}

static void release(unsigned char *p, size_t size, unsigned char tag)
{
    for (size_t i = 0; i < size; ++i)
        CHECK(p[i] == tag);
    free(p);
}

/* Check a fresh bin, a full tcache, one fastbin pop and the refill it causes. */
static void refill(size_t depth)
{
    unsigned char *p[SLOTS];
    for (size_t i = 0; i < SLOTS; ++i)
        p[i] = take(64, i);
    CHECK(mallinfo2().smblks == 0);
    for (size_t i = 0; i < SLOTS; ++i)
        release(p[i], 64, i);
    CHECK(mallinfo2().smblks == SLOTS - depth);
    for (size_t i = 0; i <= depth; ++i)
        p[i] = take(64, i);
    CHECK(mallinfo2().smblks == SLOTS - 2 * depth - 1);
    for (size_t i = depth + 1; i < SLOTS; ++i)
        p[i] = take(64, i);
    CHECK(mallinfo2().smblks == 0);
    for (size_t i = 0; i < SLOTS; ++i)
        release(p[i], 64, i);
}

static void rendezvous(void)
{
    int status = pthread_barrier_wait(&gate);
    CHECK(status == 0 || status == PTHREAD_BARRIER_SERIAL_THREAD);
}

/* Unlike the handoff phase, these loops let pushes race with pops.
   With a single arena the four workers share one size class. */
static void overlap(int id)
{
    unsigned char *slots[SLOTS];
    int count = 17 + 5 * id;
    rendezvous();
    for (int r = 0; r < ROUNDS * 5; ++r) {
        for (int i = 0; i < count; ++i)
            slots[i] = take(64, id * SLOTS + i);
        for (int i = 0; i < count; ++i)
            release(slots[i], 64, id * SLOTS + i);
    }
    rendezvous();
}

static void *handoff(void *arg)
{
    const int id = *(int *)arg;
    const int prev = (id + WORKERS - 1) % WORKERS;
    for (int r = 0; r < ROUNDS; ++r) {
        const size_t size = 16 * (1 + r % 7);
        for (int i = 0; i < SLOTS; ++i)
            ring[id][i] = take(size, id * SLOTS + i);
        rendezvous();
        for (int i = 0; i < SLOTS; ++i) {
            release(ring[prev][i], size, prev * SLOTS + i);
            if (id == 0 && i == SLOTS / 2) {
                (void)mallinfo2();
                if (r % 3 == 0)
                    (void)malloc_trim(0);
            }
        }
        rendezvous();
    }
    overlap(id);
    return NULL;
}

static void wave(void)
{
    pthread_t threads[WORKERS];
    int id[WORKERS];
    CHECK(pthread_barrier_init(&gate, NULL, WORKERS) == 0);
    for (int i = 0; i < WORKERS; ++i) {
        id[i] = i;
        CHECK(pthread_create(&threads[i], NULL, handoff, &id[i]) == 0);
    }
    for (int i = 0; i < WORKERS; ++i)
        CHECK(pthread_join(threads[i], NULL) == 0);
    CHECK(pthread_barrier_destroy(&gate) == 0);
}

static void inspect(int arenas)
{
    FILE *out = tmpfile();
    CHECK(out);
    CHECK(malloc_info(0, out) == 0);
    CHECK(fseek(out, 0, SEEK_SET) == 0);
    int heaps = 0;
    char line[512];
    while (fgets(line, sizeof(line), out))
        heaps += strstr(line, "<heap nr=") != NULL;
    CHECK(!ferror(out));
    CHECK(fclose(out) == 0);
    CHECK(arenas == 1 ? heaps == 1 : heaps > 1 && heaps <= arenas);
}

static void seed_fastbin(void)
{
    unsigned char *p[SLOTS];
    for (int i = 0; i < SLOTS; ++i)
        p[i] = take(64, i);
    for (int i = 0; i < SLOTS; ++i)
        release(p[i], 64, i);
    CHECK(mallinfo2().smblks > 0);
}

static void child_round(void)
{
    seed_fastbin();
    (void)malloc_trim(0);
    CHECK(mallinfo2().smblks == 0);
}

int main(int argc, char **argv)
{
    CHECK(argc == 3 && !strcmp(gnu_get_libc_version(), "2.39"));
    CHECK(strlen(argv[1]) == 1 && strchr("0178", argv[1][0]));
    CHECK(!strcmp(argv[2], "1") || !strcmp(argv[2], "4"));
    refill(argv[1][0] - '0');
    inspect(1);
    for (int i = 0; i < WAVES; ++i) {
        wave();
        inspect(argv[2][0] - '0');
    }
    /* Join all workers before invoking allocator functions in the child. */
    seed_fastbin();
    pid_t pid = fork();
    CHECK(pid >= 0);
    if (!pid) {
        child_round();
        _exit(0);
    }
    int status;
    CHECK(waitpid(pid, &status, 0) == pid);
    CHECK(WIFEXITED(status) && WEXITSTATUS(status) == 0);
    child_round();
    return 0;
}
