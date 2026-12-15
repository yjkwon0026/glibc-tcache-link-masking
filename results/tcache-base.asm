
model/base/model.o:     file format elf64-x86-64


Disassembly of section .text:

0000000000000000 <init_cache>:
   0:	endbr64
   4:	lea    0x0(%rip),%rax        # b <init_cache+0xb>
   b:	mov    %rax,%fs:0x0
  14:	movq   $0x11,0x0(%rip)        # 1f <init_cache+0x1f>
  1f:	ret

0000000000000020 <insert>:
  20:	endbr64
  24:	mov    0x0(%rip),%rax        # 2b <insert+0xb>
  2b:	mov    %rdi,%rdx
  2e:	shr    $0xc,%rdx
  32:	mov    %rax,0x8(%rdi)
  36:	mov    %fs:0x0,%rax
  3f:	xor    0x80(%rax,%rsi,8),%rdx
  47:	mov    %rdx,(%rdi)
  4a:	mov    %rdi,0x80(%rax,%rsi,8)
  52:	addw   $0x1,(%rax,%rsi,2)
  57:	ret
  58:	nopl   0x0(%rax,%rax,1)

0000000000000060 <remove_head>:
  60:	endbr64
  64:	mov    %fs:0x0,%rdx
  6d:	lea    0x10(%rdi),%rsi
  71:	mov    (%rdx,%rsi,8),%rax
  75:	test   $0xf,%al
  77:	jne    7d <remove_head+0x1d>
  7d:	mov    %rax,%rcx
  80:	shr    $0xc,%rcx
  84:	xor    (%rax),%rcx
  87:	mov    %rcx,(%rdx,%rsi,8)
  8b:	subw   $0x1,(%rdx,%rdi,2)
  90:	movq   $0x0,0x8(%rax)
  98:	ret
  99:	nopl   0x0(%rax)

00000000000000a0 <verify_empty>:
  a0:	endbr64
  a4:	lea    0x0(%rip),%rax        # ab <verify_empty+0xb>
  ab:	lea    0x0(,%rax,4),%rsi
  b3:	mov    %rax,%rdx
  b6:	lea    0x80(%rax),%rcx
  bd:	sub    %rsi,%rdx
  c0:	cmpw   $0x0,(%rax)
  c4:	jne    ca <verify_empty+0x2a>
  ca:	cmpq   $0x0,0x80(%rdx,%rax,4)
  d3:	jne    d9 <verify_empty+0x39>
  d9:	add    $0x2,%rax
  dd:	cmp    %rax,%rcx
  e0:	jne    c0 <verify_empty+0x20>
  e2:	ret

Disassembly of section .text.unlikely:

0000000000000000 <remove_head.cold>:
   0:	push   %rax
   1:	call   6 <verify_empty.cold>

0000000000000006 <verify_empty.cold>:
   6:	push   %rax
   7:	call   c <verify_empty.cold+0x6>
