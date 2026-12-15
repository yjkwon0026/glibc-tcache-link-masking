/* Compare integer snapshots taken while each object is still live. */
#include <assert.h>
#include <stdint.h>
#include <stdlib.h>
#include <stdio.h>

static void *batch[UINT16_MAX];
static uintptr_t snapshot[UINT16_MAX];

int main(void)
{
    for (unsigned i = 0; i < UINT16_MAX; ++i) {
        batch[i] = malloc(256);
        assert(batch[i]);
        snapshot[i] = (uintptr_t)batch[i];
    }
    for (unsigned i = 0; i < UINT16_MAX; ++i)
        free(batch[i]);
    for (unsigned i = UINT16_MAX; i > 0; --i) {
        batch[i - 1] = malloc(256);
        assert((uintptr_t)batch[i - 1] == snapshot[i - 1]);
    }
    for (unsigned i = 0; i < UINT16_MAX; ++i)
        free(batch[i]);
    puts("PASS 65535 entries, complete LIFO cycle");
}
