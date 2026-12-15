Arena bits 26..29
0000000000000d10 <ptmalloc_init.part.0>:
     df3:	jne    de0 <ptmalloc_init.part.0+0xd0>
     df5:	mov    BYTE PTR [rip+0x0],0x80        # dfc <ptmalloc_init.part.0+0xec>
     dfc:	shr    rcx,0x1a
     e00:	mov    edi,0x10
     e05:	lea    rdx,[rip+0xfffffffffffff234]        # 40 <_dl_tunable_set_top_pad>
     e0c:	mov    DWORD PTR [rip+0x0],0x0        # e16 <ptmalloc_init.part.0+0x106>
     e16:	and    ecx,0xf
     e19:	mov    QWORD PTR [rip+0x0],rsi        # e20 <ptmalloc_init.part.0+0x110>
     e20:	lea    rsi,[rsp+0x10]
     e25:	lea    eax,[rcx+0xc]
     e28:	mov    DWORD PTR [rip+0x0],eax        # e2e <ptmalloc_init.part.0+0x11e>
     e2e:	call   e33 <ptmalloc_init.part.0+0x123>
     e33:	lea    rsi,[rsp+0x10]
     e38:	mov    edi,0x3
     e3d:	lea    rdx,[rip+0xfffffffffffff21c]        # 60 <_dl_tunable_set_perturb_byte>
     e44:	call   e49 <ptmalloc_init.part.0+0x139>
     e49:	lea    rsi,[rsp+0x10]
     e4e:	mov    edi,0x1f
     e53:	lea    rdx,[rip+0xfffffffffffff1a6]        # 0 <_dl_tunable_set_mmap_threshold>
     e5a:	call   e5f <ptmalloc_init.part.0+0x14f>
     e5f:	lea    rsi,[rsp+0x10]
     e64:	mov    edi,0x2
0000000000001230 <arena_get2>:
    1693:	lea    rcx,[rsi+0x8c8]
    169a:	lea    rdi,[rsi+0x8d8]
    16a1:	shr    rax,0x1a
    16a5:	and    edi,0xf
    16a8:	mov    r8,rcx
    16ab:	mov    QWORD PTR [rsi+0x8b0],0x1
    16b6:	and    eax,0xf
    16b9:	sub    r8,rdi
    16bc:	add    eax,0xc
    16bf:	add    r8,0x10
    16c3:	test   rdi,rdi
    16c6:	mov    DWORD PTR [rsi+0x3c],eax
    16c9:	mov    rax,QWORD PTR [rsi+0x10]
    16cd:	cmovne rcx,r8
    16d1:	mov    QWORD PTR [rsi+0x8c0],rax
    16d8:	mov    QWORD PTR [rsi+0x8b8],rax
    16df:	add    rax,rsi
    16e2:	sub    rax,rcx
    16e5:	mov    QWORD PTR [rsi+0x90],rcx
    16ec:	or     rax,0x1
    16f0:	mov    QWORD PTR [rcx+0x8],rax
    16f4:	mov    rax,QWORD PTR [rip+0x0]        # 16fb <arena_get2+0x4cb>
