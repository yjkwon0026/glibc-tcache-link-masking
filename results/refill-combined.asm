
model/combined/model.o:     file format elf64-x86-64


Disassembly of section .text:

0000000000000000 <init_cache>:
   0:	endbr64
   4:	lea    0x0(%rip),%rax        # b <init_cache+0xb>
   b:	mov    %rax,%fs:0x0
  14:	movq   $0x11,0x0(%rip)        # 1f <init_cache+0x1f>
  1f:	mov    %edi,0x0(%rip)        # 25 <init_cache+0x25>
  25:	ret
  26:	cs nopw 0x0(%rax,%rax,1)

0000000000000030 <insert>:
  30:	endbr64
  34:	mov    0x0(%rip),%rax        # 3b <insert+0xb>
  3b:	mov    %rax,0x8(%rdi)
  3f:	mov    %fs:0x0,%rax
  48:	movzwl (%rax,%rsi,2),%r9d
  4d:	mov    0x280(%rax),%edx
  53:	shrx   %rdx,%rdi,%rdx
  58:	mov    %r9d,%ecx
  5b:	xor    0x80(%rax,%rsi,8),%rdx
  63:	add    $0x1,%ecx
  66:	blsi   %r9d,%r8d
  6b:	cmovb  %rdx,%r8
  6f:	mov    %r8,(%rdi)
  72:	mov    %rdi,0x80(%rax,%rsi,8)
  7a:	mov    %cx,(%rax,%rsi,2)
  7e:	ret
  7f:	nop

0000000000000080 <remove_head>:
  80:	endbr64
  84:	mov    %fs:0x0,%rcx
  8d:	lea    0x10(%rdi),%r9
  91:	mov    (%rcx,%r9,8),%rdx
  95:	movzwl (%rcx,%rdi,2),%esi
  99:	test   $0xf,%dl
  9c:	jne    a2 <remove_head+0x22>
  a2:	mov    0x280(%rcx),%eax
  a8:	movzwl %si,%r10d
  ac:	mov    $0x1,%r8d
  b2:	sub    $0x1,%esi
  b5:	shrx   %rax,%rdx,%rax
  ba:	xor    (%rdx),%rax
  bd:	cmp    %r10,%r8
  c0:	sbb    %r8,%r8
  c3:	and    %r8,%rax
  c6:	mov    %rax,(%rcx,%r9,8)
  ca:	mov    %rdx,%rax
  cd:	mov    %si,(%rcx,%rdi,2)
  d1:	movq   $0x0,0x8(%rdx)
  d9:	ret
  da:	nopw   0x0(%rax,%rax,1)

00000000000000e0 <verify_empty>:
  e0:	endbr64
  e4:	lea    0x0(%rip),%rax        # eb <verify_empty+0xb>
  eb:	lea    0x0(,%rax,4),%rsi
  f3:	mov    %rax,%rdx
  f6:	lea    0x80(%rax),%rcx
  fd:	sub    %rsi,%rdx
 100:	cmpw   $0x0,(%rax)
 104:	jne    10a <verify_empty+0x2a>
 10a:	cmpq   $0x0,0x80(%rdx,%rax,4)
 113:	jne    119 <verify_empty+0x39>
 119:	add    $0x2,%rax
 11d:	cmp    %rax,%rcx
 120:	jne    100 <verify_empty+0x20>
 122:	ret

Disassembly of section .text.unlikely:

0000000000000000 <remove_head.cold>:
   0:	push   %rax
   1:	call   6 <verify_empty.cold>

0000000000000006 <verify_empty.cold>:
   6:	push   %rax
   7:	call   c <verify_empty.cold+0x6>
