
model/reset/model.o:     file format elf64-x86-64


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
  3f:	mov    %fs:0x0,%rdx
  48:	movzwl (%rdx,%rsi,2),%r8d
  4d:	mov    0x280(%rdx),%eax
  53:	shrx   %rax,%rdi,%rax
  58:	mov    %r8d,%ecx
  5b:	xor    0x80(%rdx,%rsi,8),%rax
  63:	add    $0x1,%ecx
  66:	blsr   %r8d,%r8d
  6b:	sbb    %r8,%r8
  6e:	andn   %rax,%r8,%rax
  73:	mov    %rax,(%rdi)
  76:	mov    %rdi,0x80(%rdx,%rsi,8)
  7e:	mov    %cx,(%rdx,%rsi,2)
  82:	ret
  83:	xchg   %ax,%ax
  85:	data16 cs nopw 0x0(%rax,%rax,1)

0000000000000090 <remove_head>:
  90:	endbr64
  94:	mov    %fs:0x0,%rcx
  9d:	lea    0x10(%rdi),%r9
  a1:	mov    (%rcx,%r9,8),%rdx
  a5:	movzwl (%rcx,%rdi,2),%esi
  a9:	test   $0xf,%dl
  ac:	jne    b2 <remove_head+0x22>
  b2:	mov    0x280(%rcx),%eax
  b8:	movzwl %si,%r10d
  bc:	mov    $0x1,%r8d
  c2:	sub    $0x1,%esi
  c5:	shrx   %rax,%rdx,%rax
  ca:	xor    (%rdx),%rax
  cd:	cmp    %r10,%r8
  d0:	sbb    %r8,%r8
  d3:	and    %r8,%rax
  d6:	mov    %rax,(%rcx,%r9,8)
  da:	mov    %rdx,%rax
  dd:	mov    %si,(%rcx,%rdi,2)
  e1:	movq   $0x0,0x8(%rdx)
  e9:	ret
  ea:	nopw   0x0(%rax,%rax,1)

00000000000000f0 <verify_empty>:
  f0:	endbr64
  f4:	lea    0x0(%rip),%rax        # fb <verify_empty+0xb>
  fb:	lea    0x0(,%rax,4),%rsi
 103:	mov    %rax,%rdx
 106:	lea    0x80(%rax),%rcx
 10d:	sub    %rsi,%rdx
 110:	cmpw   $0x0,(%rax)
 114:	jne    11a <verify_empty+0x2a>
 11a:	cmpq   $0x0,0x80(%rdx,%rax,4)
 123:	jne    129 <verify_empty+0x39>
 129:	add    $0x2,%rax
 12d:	cmp    %rax,%rcx
 130:	jne    110 <verify_empty+0x20>
 132:	ret

Disassembly of section .text.unlikely:

0000000000000000 <remove_head.cold>:
   0:	push   %rax
   1:	call   6 <verify_empty.cold>

0000000000000006 <verify_empty.cold>:
   6:	push   %rax
   7:	call   c <verify_empty.cold+0x6>
