/* GDB sees the live allocation order at checkpoint zero. All allocator
   metadata checks are performed by the debugger with the inferior stopped. */
#define _GNU_SOURCE
#include <gnu/libc-version.h>
#include <malloc.h>
#include <pthread.h>
#include <stdlib.h>
#include <string.h>

static void *live[3];
static volatile int stage;

__attribute__((noinline, noclone)) static void checkpoint(void)
{
    if (stage < 0)
        abort();
}

static void *probe(void *unused)
{
    (void)unused;
    (void)malloc_trim(0);
    for (int i = 0; i < 3; ++i) {
        live[i] = malloc(64);
        if (!live[i])
            abort();
    }
    stage = 0;
    checkpoint();
    for (int i = 0; i < 3; ++i) {
        free(live[i]);
        live[i] = NULL;
        ++stage;
        checkpoint();
    }
    for (int i = 2; i >= 0; --i) {
        live[i] = malloc(64);
        if (!live[i])
            abort();
        ++stage;
        checkpoint();
    }
    for (int i = 0; i < 3; ++i) {
        free(live[i]);
        live[i] = NULL;
    }
    ++stage;
    checkpoint();
    (void)malloc_trim(0);
    ++stage;
    checkpoint();
    return NULL;
}

int main(void)
{
    if (strcmp(gnu_get_libc_version(), "2.39"))
        return 2;
    probe(NULL);
    pthread_t worker;
    if (pthread_create(&worker, NULL, probe, NULL))
        return 1;
    return pthread_join(worker, NULL) != 0;
}
