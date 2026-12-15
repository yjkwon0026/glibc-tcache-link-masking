#!/bin/bash
# Compare instruction selection and layout across the six private builds.
set -euo pipefail
cd "$1"
echo 'variant,symbol,offset_mod64,static_instructions,static_push,static_pop,shrx,blsi'
for v in base reset terminal variable plaincombined combined; do
  for sym in __libc_malloc __libc_free _int_malloc _int_free malloc_consolidate; do
    objdump -d -M intel --no-show-raw-insn --disassemble="$sym" "$v/libc.so.6" |
      gawk -v v="$v" -v sym="$sym" '
        /^[0-9a-f]+ <.*>:$/ { offset=strtonum("0x" substr($1,length($1)-1)); seen++ }
        /^[[:space:]]+[0-9a-f]+:/ { count++; op[$2]++ }
        END {
          if (seen != 1 || !count) exit 1
          printf "%s,%s,%d,%d,%d,%d,%d,%d\n", v,sym,offset%64,count,op["push"],op["pop"],op["shrx"],op["blsi"]
        }'
  done
done
