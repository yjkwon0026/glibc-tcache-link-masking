/* Check cache activation through allocator accounting.  */
#include <assert.h>
#include <gnu/libc-version.h>
#include <malloc.h>
#include <string.h>

int
main (int argc, char **argv)
{
  assert (argc == 2 && strcmp (gnu_get_libc_version (), "2.44.9000") == 0);
  void *p = malloc (64);
  assert (p != NULL);
  free (p);
  p = malloc (64);
  assert (p != NULL);
  size_t before = mallinfo2 ().uordblks;
  free (p);
  size_t after = mallinfo2 ().uordblks;
  if (strcmp (argv[1], "cached") == 0)
    assert (before == after);
  else
    assert (strcmp (argv[1], "disabled") == 0 && before > after);
}
