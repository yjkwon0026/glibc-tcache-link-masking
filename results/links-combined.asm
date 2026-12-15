
operation/combined/kernel.o:     file format elf64-x86-64


Disassembly of section .text:

0000000000000000 <put_2>:
   0:	endbr64
   4:	push   %r14
   6:	lea    0xab0(%rdi),%r10
   d:	push   %r13
   f:	push   %r12
  11:	mov    %rdi,%r12
  14:	push   %rbp
  15:	lea    0xaa8(%r12),%r13
  1d:	lea    0x24(%r12),%rbp
  22:	push   %rbx
  23:	mov    %rdi,%rbx
  26:	add    $0x28,%rdi
  2a:	neg    %rbx
  2d:	nopl   (%rax)
  30:	mov    %r12,%r8
  33:	xchg   %ax,%ax
  35:	data16 cs nopw 0x0(%rax,%rax,1)
  40:	mov    (%r8),%r9d
  43:	lea    (%rbx,%r8,2),%r11
  47:	mov    0x30(%r11),%rcx
  4b:	test   %r9d,%r9d
  4e:	je     ad <put_2+0xad>
  50:	mov    %r9d,%esi
  53:	mov    %r10,%rax
  56:	shl    $0x5,%rsi
  5a:	add    %r10,%rsi
  5d:	jmp    7f <put_2+0x7f>
  5f:	nop
  60:	mov    (%rdi),%r14d
  63:	lea    0x10(%rax),%rdx
  67:	shrx   %r14,%rdx,%rdx
  6c:	xor    %rcx,%rdx
  6f:	mov    %rax,%rcx
  72:	add    $0x20,%rax
  76:	mov    %rdx,-0x10(%rax)
  7a:	cmp    %rsi,%rax
  7d:	je     a0 <put_2+0xa0>
  7f:	test   %rcx,%rcx
  82:	jne    60 <put_2+0x60>
  84:	xor    %edx,%edx
  86:	lea    0xf(%rax),%rcx
  8a:	add    $0x20,%rax
  8e:	mov    %rdx,-0x10(%rax)
  92:	cmp    %rsi,%rax
  95:	jne    7f <put_2+0x7f>
  97:	nopw   0x0(%rax,%rax,1)
  a0:	lea    -0x1(%r9),%eax
  a4:	shl    $0x5,%rax
  a8:	lea    0x20(%r10,%rax,1),%r10
  ad:	add    $0x4,%r8
  b1:	mov    %rcx,0x30(%r11)
  b5:	cmp    %rbp,%r8
  b8:	jne    40 <put_2+0x40>
  ba:	add    $0xa8,%rdi
  c1:	add    $0xa8,%rbx
  c8:	cmp    %r13,%rdi
  cb:	jne    30 <put_2+0x30>
  d1:	pop    %rbx
  d2:	pop    %rbp
  d3:	pop    %r12
  d5:	pop    %r13
  d7:	pop    %r14
  d9:	ret
  da:	nopw   0x0(%rax,%rax,1)

00000000000000e0 <get_2>:
  e0:	endbr64
  e4:	push   %r14
  e6:	lea    0x48ab0(%rdi),%r10
  ed:	push   %r13
  ef:	mov    $0xa80,%r13d
  f5:	push   %r12
  f7:	mov    %rdi,%r12
  fa:	push   %rbp
  fb:	sub    %r12,%r13
  fe:	lea    0x24(%r12),%rbp
 103:	push   %rbx
 104:	mov    %rdi,%rbx
 107:	add    $0x28,%rdi
 10b:	neg    %rbx
 10e:	xchg   %ax,%ax
 110:	mov    %r12,%r8
 113:	xchg   %ax,%ax
 115:	data16 cs nopw 0x0(%rax,%rax,1)
 120:	mov    (%r8),%r9d
 123:	lea    (%rbx,%r8,2),%r11
 127:	mov    0x30(%r11),%rax
 12b:	test   %r9d,%r9d
 12e:	je     193 <get_2+0xb3>
 130:	mov    %r9d,%edx
 133:	lea    (%r10,%rdx,8),%rsi
 137:	mov    %r10,%rdx
 13a:	jmp    16b <get_2+0x8b>
 13c:	nopl   0x0(%rax)
 140:	cmp    %rsi,%rcx
 143:	je     188 <get_2+0xa8>
 145:	movq   $0x0,0x8(%rdx)
 14d:	add    $0x10,%rdx
 151:	xor    %eax,%eax
 153:	lea    0x10(%rax),%rcx
 157:	mov    (%rdi),%r14d
 15a:	shrx   %r14,%rcx,%rcx
 15f:	xor    0x10(%rax),%rcx
 163:	mov    %rcx,%rax
 166:	cmp    %rdx,%rsi
 169:	je     18a <get_2+0xaa>
 16b:	mov    %rax,%r14
 16e:	lea    0x8(%rdx),%rcx
 172:	and    $0xfffffffffffffff0,%r14
 176:	mov    %r14,-0x8(%rcx)
 17a:	test   $0xf,%al
 17c:	jne    140 <get_2+0x60>
 17e:	mov    %rcx,%rdx
 181:	jmp    153 <get_2+0x73>
 183:	nopl   0x0(%rax,%rax,1)
 188:	xor    %eax,%eax
 18a:	lea    -0x1(%r9),%edx
 18e:	lea    0x8(%r10,%rdx,8),%r10
 193:	add    $0x4,%r8
 197:	mov    %rax,0x30(%r11)
 19b:	cmp    %rbp,%r8
 19e:	jne    120 <get_2+0x40>
 1a0:	add    $0xa8,%rbx
 1a7:	add    $0xa8,%rdi
 1ae:	cmp    %r13,%rbx
 1b1:	jne    110 <get_2+0x30>
 1b7:	pop    %rbx
 1b8:	pop    %rbp
 1b9:	pop    %r12
 1bb:	pop    %r13
 1bd:	pop    %r14
 1bf:	ret
