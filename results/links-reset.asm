
operation/reset/kernel.o:     file format elf64-x86-64


Disassembly of section .text:

0000000000000000 <put_1>:
   0:	endbr64
   4:	push   %r12
   6:	mov    %rdi,%r11
   9:	mov    $0xa80,%r12d
   f:	lea    0xab0(%rdi),%r8
  16:	push   %rbp
  17:	neg    %r11
  1a:	mov    %rdi,%rbp
  1d:	sub    %rdi,%r12
  20:	push   %rbx
  21:	lea    0x24(%rdi),%rbx
  25:	data16 cs nopw 0x0(%rax,%rax,1)
  30:	mov    %rbp,%rdi
  33:	xchg   %ax,%ax
  35:	data16 cs nopw 0x0(%rax,%rax,1)
  40:	mov    (%rdi),%r9d
  43:	lea    (%r11,%rdi,2),%r10
  47:	mov    0x30(%r10),%rcx
  4b:	test   %r9d,%r9d
  4e:	je     8f <put_1+0x8f>
  50:	mov    %r9d,%esi
  53:	mov    %r8,%rdx
  56:	shl    $0x5,%rsi
  5a:	add    %r8,%rsi
  5d:	jmp    63 <put_1+0x63>
  5f:	nop
  60:	mov    %rax,%rdx
  63:	lea    0x10(%rdx),%rax
  67:	shr    $0xc,%rax
  6b:	xor    %rcx,%rax
  6e:	mov    %rdx,%rcx
  71:	mov    %rax,0x10(%rdx)
  75:	lea    0x20(%rdx),%rax
  79:	cmp    %rsi,%rax
  7c:	jne    60 <put_1+0x60>
  7e:	lea    -0x1(%r9),%eax
  82:	shl    $0x5,%rax
  86:	lea    (%rax,%r8,1),%rcx
  8a:	lea    0x20(%r8,%rax,1),%r8
  8f:	add    $0x4,%rdi
  93:	mov    %rcx,0x30(%r10)
  97:	cmp    %rbx,%rdi
  9a:	jne    40 <put_1+0x40>
  9c:	add    $0xa8,%r11
  a3:	cmp    %r12,%r11
  a6:	jne    30 <put_1+0x30>
  a8:	pop    %rbx
  a9:	pop    %rbp
  aa:	pop    %r12
  ac:	ret
  ad:	nopl   (%rax)

00000000000000b0 <get_1>:
  b0:	endbr64
  b4:	push   %r12
  b6:	mov    %rdi,%r11
  b9:	mov    $0xa80,%r12d
  bf:	lea    0x48ab0(%rdi),%r9
  c6:	push   %rbp
  c7:	neg    %r11
  ca:	mov    %rdi,%rbp
  cd:	sub    %rdi,%r12
  d0:	push   %rbx
  d1:	lea    0x24(%rdi),%rbx
  d5:	data16 cs nopw 0x0(%rax,%rax,1)
  e0:	mov    %rbp,%rdi
  e3:	xchg   %ax,%ax
  e5:	data16 cs nopw 0x0(%rax,%rax,1)
  f0:	mov    (%rdi),%r8d
  f3:	lea    (%r11,%rdi,2),%r10
  f7:	mov    0x30(%r10),%rax
  fb:	test   %r8d,%r8d
  fe:	je     144 <get_1+0x94>
 100:	mov    %r8d,%edx
 103:	lea    (%r9,%rdx,8),%rsi
 107:	mov    %r9,%rdx
 10a:	data16 cs nopw 0x0(%rax,%rax,1)
 115:	data16 cs nopw 0x0(%rax,%rax,1)
 120:	lea    0x10(%rax),%rcx
 124:	mov    %rax,(%rdx)
 127:	add    $0x8,%rdx
 12b:	shr    $0xc,%rcx
 12f:	xor    0x10(%rax),%rcx
 133:	mov    %rcx,%rax
 136:	cmp    %rsi,%rdx
 139:	jne    120 <get_1+0x70>
 13b:	lea    -0x1(%r8),%edx
 13f:	lea    0x8(%r9,%rdx,8),%r9
 144:	add    $0x4,%rdi
 148:	mov    %rax,0x30(%r10)
 14c:	cmp    %rbx,%rdi
 14f:	jne    f0 <get_1+0x40>
 151:	add    $0xa8,%r11
 158:	cmp    %r12,%r11
 15b:	jne    e0 <get_1+0x30>
 15d:	pop    %rbx
 15e:	pop    %rbp
 15f:	pop    %r12
 161:	ret
