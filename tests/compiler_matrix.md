# Compiler checks for extracted link helpers

Run from the repository root on an x86-64 Linux system with BMI1 and BMI2.
Use the work directory from the benchmark procedure, or prepare just the
two source files from a clean glibc 2.39 tree.

```bash
set -euo pipefail
work=$(mktemp -d)
patch --batch --fuzz=0 -o "$work/plaincombined.c" glibc-2.39/malloc/malloc.c glibc-2.39-enhanced-safe-linking.patch
cp "$work/plaincombined.c" "$work/combined.c"
benchmarks/enable.sh "$work/combined.c"
tests/compiler_matrix.sh "$work"
```

The default run requires GCC 12, 13 and 15, Clang 18, 21 and 22, GNU
objdump, Python 3.10+ and Z3 on PATH. To select a subset, append compiler
names to the last command. The baseline extraction and coverage step also
uses gcc, gcc-13 and gcov-13. The script checks source hashes against
[the build manifest](../results/builds.sha256) and works in a temporary copy.
A missing compiler, unexpected instruction sequence or failed check stops
the run. Each PASS line gives one compiler, source variant and dialect.

## What is checked

Each compiler builds both sources at `-O2` with AT&T and Intel inline
assembly syntax. An independent test compiles and executes each of
`unit`, `counts`, `boundary`, `refill`, `links` and `wider` against
the extracted headers. These fixtures exercise live, aligned test objects,
16 shifts, the full uint16_t count domain and mock fastbin operations.

For each configuration [the wrappers](compiler_wrappers.c) expose six
scalar results. The arena wrapper extracts the assignment from malloc.c
and uses an integer input in place of the address of an arena.

| Value | Reference |
|---|---|
| TLS and arena shifts | 12 plus the selected four input bits |
| Position mask | Logical right shift for shift counts 12 through 27 |
| Head selection | Keep the word when the original count exceeds one |
| Normal and refill insertions | Keep the word when the original count is nonzero |

[The checker](compiler_check.py) matches each wrapper from entry through
return against complete sequences in GNU objdump's Intel syntax. It allows
an initial ENDBR64. It requires SHRX and BLSI in the respective BMI wrappers
and rejects these instructions in the corresponding generic wrappers.
The checker assigns a manually written bit-vector expression to each
recognized sequence. Z3 checks feasibility of the input domain, then checks
that no input makes the expression and reference disagree. Both results
are required for each wrapper. A negative control substitutes a put
selector for a head selector and requires rejection.

## Interpretation

The input word and second argument register range over all 64-bit values.
The shift parameter uses the low 32 bits under its range precondition.
Count parameters pass through an unsigned argument and conversion to
uint16_t. The checks assume the x86-64 System V register convention and
depend on the disassembler, manual translations and Z3. Repeated compiler
outputs can give identical proof obligations.

The result covers scalar return values of these isolated wrappers.
Inlining inside libc can produce other code. Memory accesses, flags at
return, pointer lifetimes, concurrent execution, the entire allocator
and refinement of Coq traces by a compiled libc remain outside this check.
