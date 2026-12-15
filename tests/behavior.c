/* x86-64 glibc 2.39 regression tests. Run each depth in a fresh process.
   Allocation order is an implementation check, not a C API guarantee.
   All address snapshots are taken while the corresponding object is live. */
#define _POSIX_C_SOURCE 200809L
#include <pthread.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define CHECK(expr) do {                                                    \
    if (!(expr)) {                                                          \
        fprintf(stderr, "%s:%d: %s failed\n", __FILE__, __LINE__, #expr);   \
        exit(EXIT_FAILURE);                                                 \
    }                                                                       \
} while (0)

enum { MAX_DEPTH = 8, BATCH = MAX_DEPTH + 1, BINS = 64, THREADS = 4 };

static unsigned char *allocate(size_t size)
{
    unsigned char *p = malloc(size);
    CHECK(p != NULL);
    CHECK((uintptr_t)p % _Alignof(max_align_t) == 0);
    return p;
}

static void check_depth(size_t depth)
{
    void *live[BATCH];
    uintptr_t address[BATCH];
    for (size_t i = 0; i < BATCH; ++i) {
        live[i] = allocate(256);
        address[i] = (uintptr_t)live[i];
    }
    for (size_t i = 1; i < BATCH; ++i)
        free(live[i]);
    free(live[0]);

    /* For this fresh, non-fastbin class the first address distinguishes
       each depth. At depth zero the whole batch can coalesce into the top.
       Avoid assumptions about arena ordering after a cache is exhausted. */
    size_t samples = depth == 0 ? 1 : depth;
    for (size_t i = 0; i < samples; ++i) {
        live[i] = allocate(256);
        CHECK((uintptr_t)live[i] == address[depth - i]);
    }
    for (size_t i = 0; i < samples; ++i)
        free(live[i]);
}

static void check_aligned_pop(size_t depth)
{
    enum { POOL = 40, ALIGN = 64, SIZE = 128 };
    void *pool[POOL];
    size_t aligned = POOL, other[MAX_DEPTH], count = 0;
    for (size_t i = 0; i < POOL; ++i) {
        pool[i] = allocate(SIZE);
        if ((uintptr_t)pool[i] % ALIGN == 0)
            aligned = i;
        else if (count < MAX_DEPTH)
            other[count++] = i;
    }
    CHECK(aligned < POOL && count >= depth);
    uintptr_t saved[MAX_DEPTH];
    size_t middle = depth / 2;
    for (size_t i = 0; i < depth; ++i) {
        size_t index = i == middle ? aligned : other[i];
        saved[i] = (uintptr_t)pool[index];
        free(pool[index]);
        pool[index] = NULL;
    }
    void *result = NULL;
    CHECK(posix_memalign(&result, ALIGN, SIZE) == 0);
    CHECK(result != NULL && (uintptr_t)result % ALIGN == 0);
    if (depth > 0)
        CHECK((uintptr_t)result == saved[middle]);
    /* No remaining cached address is 64-byte aligned. */
    void *miss = NULL;
    CHECK(posix_memalign(&miss, ALIGN, SIZE) == 0);
    CHECK(miss != NULL && miss != result && (uintptr_t)miss % ALIGN == 0);
    void *rest[MAX_DEPTH];
    for (size_t i = 1; i < depth; ++i) {
        rest[i] = allocate(SIZE);
        size_t index = depth - i;
        CHECK((uintptr_t)rest[i] == saved[index > middle ? index : index - 1]);
    }
    for (size_t i = 1; i < depth; ++i)
        free(rest[i]);
    free(result);
    free(miss);
    for (size_t i = 0; i < POOL; ++i)
        free(pool[i]);
}

static void verify(const unsigned char *p, size_t size, unsigned char pattern)
{
    for (size_t i = 0; i < size; ++i)
        CHECK(p[i] == pattern);
}

static void check_resize(void)
{
    unsigned char *p = calloc(16, 16);
    CHECK(p != NULL);
    verify(p, 256, 0);
    memset(p, 0xac, 256);
    unsigned char *large = realloc(p, 4096);
    CHECK(large != NULL);
    verify(large, 256, 0xac);
    unsigned char *small = realloc(large, 80);
    CHECK(small != NULL);
    verify(small, 80, 0xac);
    free(small);
}

static void *worker(void *handoff)
{
    verify(handoff, 96, 0x4b);
    free(handoff);
    unsigned char *blocks[BINS][BATCH];
    for (size_t bin = 0; bin < BINS; ++bin) {
        size_t size = (bin + 1) * 16;
        for (size_t j = 0; j < BATCH; ++j) {
            blocks[bin][j] = allocate(size);
            memset(blocks[bin][j], bin + j, size);
        }
    }
    for (size_t bin = 0; bin < BINS; ++bin) {
        for (size_t j = 0; j < BATCH; ++j) {
            verify(blocks[bin][j], (bin + 1) * 16, bin + j);
            free(blocks[bin][j]);
        }
    }
    /* Leave populated bins for thread shutdown while returning a live object. */
    unsigned char *result = allocate(96);
    memset(result, 0x3a, 96);
    return result;
}

static void check_threads(void)
{
    pthread_t threads[THREADS];
    for (size_t i = 0; i < THREADS; ++i) {
        unsigned char *handoff = allocate(96);
        memset(handoff, 0x4b, 96);
        CHECK(pthread_create(&threads[i], NULL, worker, handoff) == 0);
    }
    for (size_t i = 0; i < THREADS; ++i) {
        void *returned = NULL;
        CHECK(pthread_join(threads[i], &returned) == 0);
        CHECK(returned != NULL);
        verify(returned, 96, 0x3a);
        free(returned);
    }
}

int main(int argc, char **argv)
{
    if (argc != 2 || strlen(argv[1]) != 1 || !strchr("0178", argv[1][0])) {
        fprintf(stderr, "usage: behavior {0|1|7|8}\n");
        return 2;
    }
    size_t depth = (size_t)(argv[1][0] - '0');
    check_depth(depth);
    check_aligned_pop(depth);
    check_resize();
    for (size_t i = 0; i < 4; ++i)
        check_threads();
    printf("PASS behavior depth=%zu\n", depth);
    return 0;
}
