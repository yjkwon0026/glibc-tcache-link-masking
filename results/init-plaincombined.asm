Arena bits 26..29
0000000000000d00 <ptmalloc_init.part.0>:
     dd3:	jne    dc0 <ptmalloc_init.part.0+0xc0>
     dd5:	mov    BYTE PTR [rip+0x0],0x80        # ddc <ptmalloc_init.part.0+0xdc>
     ddc:	shr    rcx,0x1a
     de0:	mov    edi,0x10
     de5:	lea    rdx,[rip+0xfffffffffffff254]        # 40 <_dl_tunable_set_top_pad>
     dec:	mov    DWORD PTR [rip+0x0],0x0        # df6 <ptmalloc_init.part.0+0xf6>
     df6:	and    ecx,0xf
     df9:	mov    QWORD PTR [rip+0x0],rsi        # e00 <ptmalloc_init.part.0+0x100>
     e00:	lea    rsi,[rsp+0x10]
     e05:	lea    eax,[rcx+0xc]
     e08:	mov    DWORD PTR [rip+0x0],eax        # e0e <ptmalloc_init.part.0+0x10e>
     e0e:	call   e13 <ptmalloc_init.part.0+0x113>
     e13:	lea    rsi,[rsp+0x10]
     e18:	mov    edi,0x3
     e1d:	lea    rdx,[rip+0xfffffffffffff23c]        # 60 <_dl_tunable_set_perturb_byte>
     e24:	call   e29 <ptmalloc_init.part.0+0x129>
     e29:	lea    rsi,[rsp+0x10]
     e2e:	mov    edi,0x1f
     e33:	lea    rdx,[rip+0xfffffffffffff1c6]        # 0 <_dl_tunable_set_mmap_threshold>
     e3a:	call   e3f <ptmalloc_init.part.0+0x13f>
     e3f:	lea    rsi,[rsp+0x10]
     e44:	mov    edi,0x2
0000000000001210 <arena_get2>:
    1673:	lea    rcx,[rsi+0x8c8]
    167a:	lea    rdi,[rsi+0x8d8]
    1681:	shr    rax,0x1a
    1685:	and    edi,0xf
    1688:	mov    r8,rcx
    168b:	mov    QWORD PTR [rsi+0x8b0],0x1
    1696:	and    eax,0xf
    1699:	sub    r8,rdi
    169c:	add    eax,0xc
    169f:	add    r8,0x10
    16a3:	test   rdi,rdi
    16a6:	mov    DWORD PTR [rsi+0x3c],eax
    16a9:	mov    rax,QWORD PTR [rsi+0x10]
    16ad:	cmovne rcx,r8
    16b1:	mov    QWORD PTR [rsi+0x8c0],rax
    16b8:	mov    QWORD PTR [rsi+0x8b8],rax
    16bf:	add    rax,rsi
    16c2:	sub    rax,rcx
    16c5:	mov    QWORD PTR [rsi+0x90],rcx
    16cc:	or     rax,0x1
    16d0:	mov    QWORD PTR [rcx+0x8],rax
    16d4:	mov    rax,QWORD PTR [rip+0x0]        # 16db <arena_get2+0x4cb>
