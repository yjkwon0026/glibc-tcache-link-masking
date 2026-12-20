# Disassembly summary and hot-path comparison (glibc 2.44 malloc.os, x86-64 Intel syntax)

=== SUMMARY: stock ===
  __GI___libc_malloc  :   98 insns | pushes=0 (fast=0: ) | xor=8
  __GI___libc_free    :  115 insns | pushes=1 (fast=0: rbx) | xor=7
  __libc_calloc       :  138 insns | pushes=0 (fast=0: ) | xor=9
  _mid_memalign       :  225 insns | pushes=2 (fast=2: rbp,rbx) | xor=12
  _int_malloc         :  728 insns | pushes=4 (fast=4: r15,r14,rbp,rbx) | xor=9

=== SUMMARY: b1_self_sentinel ===
  __GI___libc_malloc  :  102 insns | pushes=0 (fast=0: ) | xor=8
  __GI___libc_free    :  115 insns | pushes=1 (fast=0: rbx) | xor=7
  __libc_calloc       :  144 insns | pushes=0 (fast=0: ) | xor=9
  _mid_memalign       :  227 insns | pushes=2 (fast=2: rbp,rbx) | xor=13
  _int_malloc         :  698 insns | pushes=4 (fast=4: r15,r14,rbp,rbx) | xor=8

=== SUMMARY: c1_head_plain ===
  __GI___libc_malloc  :   90 insns | pushes=0 (fast=0: ) | xor=6
  __GI___libc_free    :  131 insns | pushes=2 (fast=0: r14,rbx) | xor=5
  __libc_calloc       :  137 insns | pushes=0 (fast=0: ) | xor=7
  _mid_memalign       :  220 insns | pushes=2 (fast=2: rbp,rbx) | xor=11
  _int_malloc         :  697 insns | pushes=4 (fast=4: r15,r14,rbp,rbx) | xor=8

=== SUMMARY: c2_head_maskfirst ===
  __GI___libc_malloc  :   95 insns | pushes=0 (fast=0: ) | xor=8
  __GI___libc_free    :  110 insns | pushes=2 (fast=0: r14,rbx) | xor=7
  __libc_calloc       :  138 insns | pushes=0 (fast=0: ) | xor=9
  _mid_memalign       :  222 insns | pushes=2 (fast=2: rbp,rbx) | xor=13
  _int_malloc         :  697 insns | pushes=4 (fast=4: r15,r14,rbp,rbx) | xor=8

=== SUMMARY: c3_tail_plain ===
  __GI___libc_malloc  :   93 insns | pushes=0 (fast=0: ) | xor=6
  __GI___libc_free    :  109 insns | pushes=2 (fast=0: r14,rbx) | xor=5
  __libc_calloc       :  138 insns | pushes=0 (fast=0: ) | xor=7
  _mid_memalign       :  219 insns | pushes=2 (fast=2: rbp,rbx) | xor=11
  _int_malloc         :  697 insns | pushes=4 (fast=4: r15,r14,rbp,rbx) | xor=8

=== SUMMARY: c4_tail_maskfirst ===
  __GI___libc_malloc  :   95 insns | pushes=0 (fast=0: ) | xor=8
  __GI___libc_free    :  112 insns | pushes=2 (fast=0: r14,rbx) | xor=7
  __libc_calloc       :  143 insns | pushes=0 (fast=0: ) | xor=9
  _mid_memalign       :  226 insns | pushes=2 (fast=2: rbp,rbx) | xor=13
  _int_malloc         :  697 insns | pushes=4 (fast=4: r15,r14,rbp,rbx) | xor=8

=== SUMMARY: c5_tls_plain ===
  __GI___libc_malloc  :   92 insns | pushes=0 (fast=0: ) | xor=6
  __GI___libc_free    :  112 insns | pushes=2 (fast=0: r14,rbx) | xor=5
  __libc_calloc       :  140 insns | pushes=0 (fast=0: ) | xor=7
  _mid_memalign       :  225 insns | pushes=3 (fast=3: r12,rbp,rbx) | xor=11
  _int_malloc         :  698 insns | pushes=5 (fast=5: r15,r14,r12,rbp,rbx) | xor=8

================================================================================
FULL DISASSEMBLY: __GI___libc_malloc
================================================================================

--- stock <__GI___libc_malloc> ---
    40d0:	f3 0f 1e fa          	endbr64
    40d4:	48 85 ff             	test   rdi,rdi
    40d7:	78 75                	js     414e <__GI___libc_malloc+0x7e>
    40d9:	48 8d 47 17          	lea    rax,[rdi+0x17]
    40dd:	48 8b 15 00 00 00 00 	mov    rdx,QWORD PTR [rip+0x0]        # 40e4 <__GI___libc_malloc+0x14>
    40e4:	48 83 f8 1f          	cmp    rax,0x1f
    40e8:	76 5e                	jbe    4148 <__GI___libc_malloc+0x78>
    40ea:	48 83 e0 f0          	and    rax,0xfffffffffffffff0
    40ee:	48 39 d0             	cmp    rax,rdx
    40f1:	73 5b                	jae    414e <__GI___libc_malloc+0x7e>
    40f3:	48 89 c2             	mov    rdx,rax
    40f6:	48 c1 ea 04          	shr    rdx,0x4
    40fa:	48 83 ea 02          	sub    rdx,0x2
    40fe:	48 83 fa 3f          	cmp    rdx,0x3f
    4102:	77 5c                	ja     4160 <__GI___libc_malloc+0x90>
    4104:	48 8b 05 00 00 00 00 	mov    rax,QWORD PTR [rip+0x0]        # 410b <__GI___libc_malloc+0x3b>
    410b:	48 8d 72 12          	lea    rsi,[rdx+0x12]
    410f:	64 48 8b 08          	mov    rcx,QWORD PTR fs:[rax]
    4113:	48 8b 44 f1 08       	mov    rax,QWORD PTR [rcx+rsi*8+0x8]
    4118:	48 85 c0             	test   rax,rax
    411b:	74 31                	je     414e <__GI___libc_malloc+0x7e>
    411d:	a8 0f                	test   al,0xf
    411f:	0f 85 a3 00 00 00    	jne    41c8 <__GI___libc_malloc+0xf8>
    4125:	48 89 c7             	mov    rdi,rax
    4128:	48 c1 ef 0c          	shr    rdi,0xc
    412c:	48 33 38             	xor    rdi,QWORD PTR [rax]
    412f:	48 89 7c f1 08       	mov    QWORD PTR [rcx+rsi*8+0x8],rdi
    4134:	66 83 04 51 01       	add    WORD PTR [rcx+rdx*2],0x1
    4139:	48 c7 40 08 00 00 00 	mov    QWORD PTR [rax+0x8],0x0
    4140:	00 
    4141:	c3                   	ret
    4142:	66 0f 1f 44 00 00    	nop    WORD PTR [rax+rax*1+0x0]
    4148:	48 83 fa 20          	cmp    rdx,0x20
    414c:	77 0a                	ja     4158 <__GI___libc_malloc+0x88>
    414e:	e9 dd f0 ff ff       	jmp    3230 <__libc_malloc2>
    4153:	0f 1f 44 00 00       	nop    DWORD PTR [rax+rax*1+0x0]
    4158:	31 d2                	xor    edx,edx
    415a:	eb a8                	jmp    4104 <__GI___libc_malloc+0x34>
    415c:	0f 1f 40 00          	nop    DWORD PTR [rax+0x0]
    4160:	48 8b 15 00 00 00 00 	mov    rdx,QWORD PTR [rip+0x0]        # 4167 <__GI___libc_malloc+0x97>
    4167:	64 4c 8b 12          	mov    r10,QWORD PTR fs:[rdx]
    416b:	48 0f bd d0          	bsr    rdx,rax
    416f:	8d 4a 36             	lea    ecx,[rdx+0x36]
    4172:	49 8b b4 ca 98 00 00 	mov    rsi,QWORD PTR [r10+rcx*8+0x98]
    4179:	00 
    417a:	48 85 f6             	test   rsi,rsi
    417d:	74 cf                	je     414e <__GI___libc_malloc+0x7e>
    417f:	4d 8d 84 ca 98 00 00 	lea    r8,[r10+rcx*8+0x98]
    4186:	00 
    4187:	45 31 c9             	xor    r9d,r9d
    418a:	48 8b 56 f8          	mov    rdx,QWORD PTR [rsi-0x8]
    418e:	48 83 e2 f8          	and    rdx,0xfffffffffffffff8
    4192:	48 39 c2             	cmp    rdx,rax
    4195:	72 66                	jb     41fd <__GI___libc_malloc+0x12d>
    4197:	48 39 d0             	cmp    rax,rdx
    419a:	75 b2                	jne    414e <__GI___libc_malloc+0x7e>
    419c:	49 8b 00             	mov    rax,QWORD PTR [r8]
    419f:	45 84 c9             	test   r9b,r9b
    41a2:	75 3c                	jne    41e0 <__GI___libc_malloc+0x110>
    41a4:	a8 0f                	test   al,0xf
    41a6:	75 20                	jne    41c8 <__GI___libc_malloc+0xf8>
    41a8:	48 89 c2             	mov    rdx,rax
    41ab:	48 c1 ea 0c          	shr    rdx,0xc
    41af:	48 33 10             	xor    rdx,QWORD PTR [rax]
    41b2:	49 89 10             	mov    QWORD PTR [r8],rdx
    41b5:	66 41 83 04 4a 01    	add    WORD PTR [r10+rcx*2],0x1
    41bb:	48 c7 40 08 00 00 00 	mov    QWORD PTR [rax+0x8],0x0
    41c2:	00 
    41c3:	c3                   	ret
    41c4:	0f 1f 40 00          	nop    DWORD PTR [rax+0x0]
    41c8:	48 83 ec 08          	sub    rsp,0x8
    41cc:	48 8d 3d 00 00 00 00 	lea    rdi,[rip+0x0]        # 41d3 <__GI___libc_malloc+0x103>
    41d3:	e8 48 c0 ff ff       	call   220 <malloc_printerr>
    41d8:	0f 1f 84 00 00 00 00 	nop    DWORD PTR [rax+rax*1+0x0]
    41df:	00 
    41e0:	4c 89 c2             	mov    rdx,r8
    41e3:	48 c1 ea 0c          	shr    rdx,0xc
    41e7:	48 31 d0             	xor    rax,rdx
    41ea:	a8 0f                	test   al,0xf
    41ec:	75 da                	jne    41c8 <__GI___libc_malloc+0xf8>
    41ee:	48 89 c6             	mov    rsi,rax
    41f1:	48 33 10             	xor    rdx,QWORD PTR [rax]
    41f4:	48 c1 ee 0c          	shr    rsi,0xc
    41f8:	48 31 f2             	xor    rdx,rsi
    41fb:	eb b5                	jmp    41b2 <__GI___libc_malloc+0xe2>
    41fd:	49 89 f3             	mov    r11,rsi
    4200:	48 8b 16             	mov    rdx,QWORD PTR [rsi]
    4203:	49 89 f0             	mov    r8,rsi
    4206:	41 b9 01 00 00 00    	mov    r9d,0x1
    420c:	49 c1 eb 0c          	shr    r11,0xc
    4210:	4c 89 de             	mov    rsi,r11
    4213:	48 31 d6             	xor    rsi,rdx
    4216:	49 39 d3             	cmp    r11,rdx
    4219:	0f 85 6b ff ff ff    	jne    418a <__GI___libc_malloc+0xba>
    421f:	e9 2a ff ff ff       	jmp    414e <__GI___libc_malloc+0x7e>
    4224:	90                   	nop
    4225:	66 66 2e 0f 1f 84 00 	data16 cs nop WORD PTR [rax+rax*1+0x0]
    422c:	00 00 00 00 

--- b1_self_sentinel <__GI___libc_malloc> ---
    41d0:	f3 0f 1e fa          	endbr64
    41d4:	48 85 ff             	test   rdi,rdi
    41d7:	78 7d                	js     4256 <__GI___libc_malloc+0x86>
    41d9:	48 8d 47 17          	lea    rax,[rdi+0x17]
    41dd:	48 8b 15 00 00 00 00 	mov    rdx,QWORD PTR [rip+0x0]        # 41e4 <__GI___libc_malloc+0x14>
    41e4:	48 83 f8 1f          	cmp    rax,0x1f
    41e8:	76 66                	jbe    4250 <__GI___libc_malloc+0x80>
    41ea:	48 83 e0 f0          	and    rax,0xfffffffffffffff0
    41ee:	48 39 d0             	cmp    rax,rdx
    41f1:	73 63                	jae    4256 <__GI___libc_malloc+0x86>
    41f3:	48 89 c2             	mov    rdx,rax
    41f6:	48 c1 ea 04          	shr    rdx,0x4
    41fa:	48 8d 4a fe          	lea    rcx,[rdx-0x2]
    41fe:	48 83 f9 3f          	cmp    rcx,0x3f
    4202:	77 6c                	ja     4270 <__GI___libc_malloc+0xa0>
    4204:	48 8d 34 d5 88 00 00 	lea    rsi,[rdx*8+0x88]
    420b:	00 
    420c:	48 8b 05 00 00 00 00 	mov    rax,QWORD PTR [rip+0x0]        # 4213 <__GI___libc_malloc+0x43>
    4213:	4c 8d 41 12          	lea    r8,[rcx+0x12]
    4217:	64 48 8b 10          	mov    rdx,QWORD PTR fs:[rax]
    421b:	4a 8b 44 c2 08       	mov    rax,QWORD PTR [rdx+r8*8+0x8]
    4220:	48 01 d6             	add    rsi,rdx
    4223:	48 39 f0             	cmp    rax,rsi
    4226:	74 2e                	je     4256 <__GI___libc_malloc+0x86>
    4228:	a8 0f                	test   al,0xf
    422a:	0f 85 a8 00 00 00    	jne    42d8 <__GI___libc_malloc+0x108>
    4230:	48 89 c6             	mov    rsi,rax
    4233:	48 c1 ee 0c          	shr    rsi,0xc
    4237:	48 33 30             	xor    rsi,QWORD PTR [rax]
    423a:	4a 89 74 c2 08       	mov    QWORD PTR [rdx+r8*8+0x8],rsi
    423f:	66 83 04 4a 01       	add    WORD PTR [rdx+rcx*2],0x1
    4244:	48 c7 40 08 00 00 00 	mov    QWORD PTR [rax+0x8],0x0
    424b:	00 
    424c:	c3                   	ret
    424d:	0f 1f 00             	nop    DWORD PTR [rax]
    4250:	48 83 fa 20          	cmp    rdx,0x20
    4254:	77 0a                	ja     4260 <__GI___libc_malloc+0x90>
    4256:	e9 65 f0 ff ff       	jmp    32c0 <__libc_malloc2>
    425b:	0f 1f 44 00 00       	nop    DWORD PTR [rax+rax*1+0x0]
    4260:	be 98 00 00 00       	mov    esi,0x98
    4265:	31 c9                	xor    ecx,ecx
    4267:	eb a3                	jmp    420c <__GI___libc_malloc+0x3c>
    4269:	0f 1f 80 00 00 00 00 	nop    DWORD PTR [rax+0x0]
    4270:	48 8b 15 00 00 00 00 	mov    rdx,QWORD PTR [rip+0x0]        # 4277 <__GI___libc_malloc+0xa7>
    4277:	64 48 8b 32          	mov    rsi,QWORD PTR fs:[rdx]
    427b:	48 0f bd d0          	bsr    rdx,rax
    427f:	8d 4a 36             	lea    ecx,[rdx+0x36]
    4282:	4c 8b 84 ce 98 00 00 	mov    r8,QWORD PTR [rsi+rcx*8+0x98]
    4289:	00 
    428a:	4d 85 c0             	test   r8,r8
    428d:	74 c7                	je     4256 <__GI___libc_malloc+0x86>
    428f:	4c 8d 8c ce 98 00 00 	lea    r9,[rsi+rcx*8+0x98]
    4296:	00 
    4297:	45 31 d2             	xor    r10d,r10d
    429a:	49 8b 50 f8          	mov    rdx,QWORD PTR [r8-0x8]
    429e:	48 83 e2 f8          	and    rdx,0xfffffffffffffff8
    42a2:	48 39 c2             	cmp    rdx,rax
    42a5:	72 66                	jb     430d <__GI___libc_malloc+0x13d>
    42a7:	48 39 d0             	cmp    rax,rdx
    42aa:	75 aa                	jne    4256 <__GI___libc_malloc+0x86>
    42ac:	49 8b 01             	mov    rax,QWORD PTR [r9]
    42af:	45 84 d2             	test   r10b,r10b
    42b2:	75 3c                	jne    42f0 <__GI___libc_malloc+0x120>
    42b4:	a8 0f                	test   al,0xf
    42b6:	75 20                	jne    42d8 <__GI___libc_malloc+0x108>
    42b8:	48 89 c2             	mov    rdx,rax
    42bb:	48 c1 ea 0c          	shr    rdx,0xc
    42bf:	48 33 10             	xor    rdx,QWORD PTR [rax]
    42c2:	49 89 11             	mov    QWORD PTR [r9],rdx
    42c5:	66 83 04 4e 01       	add    WORD PTR [rsi+rcx*2],0x1
    42ca:	48 c7 40 08 00 00 00 	mov    QWORD PTR [rax+0x8],0x0
    42d1:	00 
    42d2:	c3                   	ret
    42d3:	0f 1f 44 00 00       	nop    DWORD PTR [rax+rax*1+0x0]
    42d8:	48 83 ec 08          	sub    rsp,0x8
    42dc:	48 8d 3d 00 00 00 00 	lea    rdi,[rip+0x0]        # 42e3 <__GI___libc_malloc+0x113>
    42e3:	e8 38 bf ff ff       	call   220 <malloc_printerr>
    42e8:	0f 1f 84 00 00 00 00 	nop    DWORD PTR [rax+rax*1+0x0]
    42ef:	00 
    42f0:	4c 89 ca             	mov    rdx,r9
    42f3:	48 c1 ea 0c          	shr    rdx,0xc
    42f7:	48 31 d0             	xor    rax,rdx
    42fa:	a8 0f                	test   al,0xf
    42fc:	75 da                	jne    42d8 <__GI___libc_malloc+0x108>
    42fe:	48 89 c7             	mov    rdi,rax
    4301:	48 33 10             	xor    rdx,QWORD PTR [rax]
    4304:	48 c1 ef 0c          	shr    rdi,0xc
    4308:	48 31 fa             	xor    rdx,rdi
    430b:	eb b5                	jmp    42c2 <__GI___libc_malloc+0xf2>
    430d:	4d 89 c3             	mov    r11,r8
    4310:	49 8b 10             	mov    rdx,QWORD PTR [r8]
    4313:	4d 89 c1             	mov    r9,r8
    4316:	41 ba 01 00 00 00    	mov    r10d,0x1
    431c:	49 c1 eb 0c          	shr    r11,0xc
    4320:	4d 89 d8             	mov    r8,r11
    4323:	49 31 d0             	xor    r8,rdx
    4326:	49 39 d3             	cmp    r11,rdx
    4329:	0f 85 6b ff ff ff    	jne    429a <__GI___libc_malloc+0xca>
    432f:	e9 22 ff ff ff       	jmp    4256 <__GI___libc_malloc+0x86>
    4334:	90                   	nop
    4335:	66 66 2e 0f 1f 84 00 	data16 cs nop WORD PTR [rax+rax*1+0x0]
    433c:	00 00 00 00 

--- c1_head_plain <__GI___libc_malloc> ---
    4250:	f3 0f 1e fa          	endbr64
    4254:	48 85 ff             	test   rdi,rdi
    4257:	78 7d                	js     42d6 <__GI___libc_malloc+0x86>
    4259:	48 8d 47 17          	lea    rax,[rdi+0x17]
    425d:	48 8b 15 00 00 00 00 	mov    rdx,QWORD PTR [rip+0x0]        # 4264 <__GI___libc_malloc+0x14>
    4264:	48 83 f8 1f          	cmp    rax,0x1f
    4268:	76 66                	jbe    42d0 <__GI___libc_malloc+0x80>
    426a:	48 83 e0 f0          	and    rax,0xfffffffffffffff0
    426e:	48 39 d0             	cmp    rax,rdx
    4271:	73 63                	jae    42d6 <__GI___libc_malloc+0x86>
    4273:	48 89 c2             	mov    rdx,rax
    4276:	48 c1 ea 04          	shr    rdx,0x4
    427a:	48 8d 4a fe          	lea    rcx,[rdx-0x2]
    427e:	48 83 f9 3f          	cmp    rcx,0x3f
    4282:	77 6c                	ja     42f0 <__GI___libc_malloc+0xa0>
    4284:	48 8d 34 d5 90 00 00 	lea    rsi,[rdx*8+0x90]
    428b:	00 
    428c:	48 8b 05 00 00 00 00 	mov    rax,QWORD PTR [rip+0x0]        # 4293 <__GI___libc_malloc+0x43>
    4293:	4c 8d 41 14          	lea    r8,[rcx+0x14]
    4297:	64 48 8b 10          	mov    rdx,QWORD PTR fs:[rax]
    429b:	4a 8b 04 c2          	mov    rax,QWORD PTR [rdx+r8*8]
    429f:	48 01 d6             	add    rsi,rdx
    42a2:	48 39 f0             	cmp    rax,rsi
    42a5:	74 2f                	je     42d6 <__GI___libc_malloc+0x86>
    42a7:	a8 0f                	test   al,0xf
    42a9:	0f 85 a1 00 00 00    	jne    4350 <__GI___libc_malloc+0x100>
    42af:	48 8b 30             	mov    rsi,QWORD PTR [rax]
    42b2:	48 33 32             	xor    rsi,QWORD PTR [rdx]
    42b5:	4a 89 34 c2          	mov    QWORD PTR [rdx+r8*8],rsi
    42b9:	66 83 44 4a 08 01    	add    WORD PTR [rdx+rcx*2+0x8],0x1
    42bf:	48 c7 40 08 00 00 00 	mov    QWORD PTR [rax+0x8],0x0
    42c6:	00 
    42c7:	c3                   	ret
    42c8:	0f 1f 84 00 00 00 00 	nop    DWORD PTR [rax+rax*1+0x0]
    42cf:	00 
    42d0:	48 83 fa 20          	cmp    rdx,0x20
    42d4:	77 0a                	ja     42e0 <__GI___libc_malloc+0x90>
    42d6:	e9 85 f0 ff ff       	jmp    3360 <__libc_malloc2>
    42db:	0f 1f 44 00 00       	nop    DWORD PTR [rax+rax*1+0x0]
    42e0:	be a0 00 00 00       	mov    esi,0xa0
    42e5:	31 c9                	xor    ecx,ecx
    42e7:	eb a3                	jmp    428c <__GI___libc_malloc+0x3c>
    42e9:	0f 1f 80 00 00 00 00 	nop    DWORD PTR [rax+0x0]
    42f0:	48 8b 15 00 00 00 00 	mov    rdx,QWORD PTR [rip+0x0]        # 42f7 <__GI___libc_malloc+0xa7>
    42f7:	64 48 8b 0a          	mov    rcx,QWORD PTR fs:[rdx]
    42fb:	48 0f bd d0          	bsr    rdx,rax
    42ff:	44 8d 42 36          	lea    r8d,[rdx+0x36]
    4303:	49 8d 50 14          	lea    rdx,[r8+0x14]
    4307:	48 8b 34 d1          	mov    rsi,QWORD PTR [rcx+rdx*8]
    430b:	48 85 f6             	test   rsi,rsi
    430e:	74 c6                	je     42d6 <__GI___libc_malloc+0x86>
    4310:	4c 8d 0c d1          	lea    r9,[rcx+rdx*8]
    4314:	45 31 d2             	xor    r10d,r10d
    4317:	48 8b 56 f8          	mov    rdx,QWORD PTR [rsi-0x8]
    431b:	48 83 e2 f8          	and    rdx,0xfffffffffffffff8
    431f:	48 39 c2             	cmp    rdx,rax
    4322:	72 48                	jb     436c <__GI___libc_malloc+0x11c>
    4324:	48 39 d0             	cmp    rax,rdx
    4327:	75 ad                	jne    42d6 <__GI___libc_malloc+0x86>
    4329:	49 8b 01             	mov    rax,QWORD PTR [r9]
    432c:	45 84 d2             	test   r10b,r10b
    432f:	75 2f                	jne    4360 <__GI___libc_malloc+0x110>
    4331:	a8 0f                	test   al,0xf
    4333:	75 1b                	jne    4350 <__GI___libc_malloc+0x100>
    4335:	48 8b 10             	mov    rdx,QWORD PTR [rax]
    4338:	48 33 11             	xor    rdx,QWORD PTR [rcx]
    433b:	49 89 11             	mov    QWORD PTR [r9],rdx
    433e:	66 42 83 44 41 08 01 	add    WORD PTR [rcx+r8*2+0x8],0x1
    4345:	48 c7 40 08 00 00 00 	mov    QWORD PTR [rax+0x8],0x0
    434c:	00 
    434d:	c3                   	ret
    434e:	66 90                	xchg   ax,ax
    4350:	48 83 ec 08          	sub    rsp,0x8
    4354:	48 8d 3d 00 00 00 00 	lea    rdi,[rip+0x0]        # 435b <__GI___libc_malloc+0x10b>
    435b:	e8 c0 be ff ff       	call   220 <malloc_printerr>
    4360:	48 33 01             	xor    rax,QWORD PTR [rcx]
    4363:	a8 0f                	test   al,0xf
    4365:	75 e9                	jne    4350 <__GI___libc_malloc+0x100>
    4367:	48 8b 10             	mov    rdx,QWORD PTR [rax]
    436a:	eb cf                	jmp    433b <__GI___libc_malloc+0xeb>
    436c:	4c 8b 1e             	mov    r11,QWORD PTR [rsi]
    436f:	48 8b 11             	mov    rdx,QWORD PTR [rcx]
    4372:	49 89 f1             	mov    r9,rsi
    4375:	41 ba 01 00 00 00    	mov    r10d,0x1
    437b:	4c 89 de             	mov    rsi,r11
    437e:	48 31 d6             	xor    rsi,rdx
    4381:	49 39 d3             	cmp    r11,rdx
    4384:	75 91                	jne    4317 <__GI___libc_malloc+0xc7>
    4386:	e9 4b ff ff ff       	jmp    42d6 <__GI___libc_malloc+0x86>
    438b:	0f 1f 44 00 00       	nop    DWORD PTR [rax+rax*1+0x0]

--- c3_tail_plain <__GI___libc_malloc> ---
    4250:	f3 0f 1e fa          	endbr64
    4254:	48 85 ff             	test   rdi,rdi
    4257:	78 7d                	js     42d6 <__GI___libc_malloc+0x86>
    4259:	48 8d 47 17          	lea    rax,[rdi+0x17]
    425d:	48 8b 15 00 00 00 00 	mov    rdx,QWORD PTR [rip+0x0]        # 4264 <__GI___libc_malloc+0x14>
    4264:	48 83 f8 1f          	cmp    rax,0x1f
    4268:	76 66                	jbe    42d0 <__GI___libc_malloc+0x80>
    426a:	48 83 e0 f0          	and    rax,0xfffffffffffffff0
    426e:	48 39 d0             	cmp    rax,rdx
    4271:	73 63                	jae    42d6 <__GI___libc_malloc+0x86>
    4273:	48 89 c2             	mov    rdx,rax
    4276:	48 c1 ea 04          	shr    rdx,0x4
    427a:	48 8d 4a fe          	lea    rcx,[rdx-0x2]
    427e:	48 83 f9 3f          	cmp    rcx,0x3f
    4282:	77 6c                	ja     42f0 <__GI___libc_malloc+0xa0>
    4284:	48 8d 34 d5 88 00 00 	lea    rsi,[rdx*8+0x88]
    428b:	00 
    428c:	48 8b 05 00 00 00 00 	mov    rax,QWORD PTR [rip+0x0]        # 4293 <__GI___libc_malloc+0x43>
    4293:	4c 8d 41 12          	lea    r8,[rcx+0x12]
    4297:	64 48 8b 10          	mov    rdx,QWORD PTR fs:[rax]
    429b:	4a 8b 44 c2 08       	mov    rax,QWORD PTR [rdx+r8*8+0x8]
    42a0:	48 01 d6             	add    rsi,rdx
    42a3:	48 39 f0             	cmp    rax,rsi
    42a6:	74 2e                	je     42d6 <__GI___libc_malloc+0x86>
    42a8:	a8 0f                	test   al,0xf
    42aa:	0f 85 a8 00 00 00    	jne    4358 <__GI___libc_malloc+0x108>
    42b0:	48 8b 30             	mov    rsi,QWORD PTR [rax]
    42b3:	48 33 b2 f8 02 00 00 	xor    rsi,QWORD PTR [rdx+0x2f8]
    42ba:	4a 89 74 c2 08       	mov    QWORD PTR [rdx+r8*8+0x8],rsi
    42bf:	66 83 04 4a 01       	add    WORD PTR [rdx+rcx*2],0x1
    42c4:	48 c7 40 08 00 00 00 	mov    QWORD PTR [rax+0x8],0x0
    42cb:	00 
    42cc:	c3                   	ret
    42cd:	0f 1f 00             	nop    DWORD PTR [rax]
    42d0:	48 83 fa 20          	cmp    rdx,0x20
    42d4:	77 0a                	ja     42e0 <__GI___libc_malloc+0x90>
    42d6:	e9 85 f0 ff ff       	jmp    3360 <__libc_malloc2>
    42db:	0f 1f 44 00 00       	nop    DWORD PTR [rax+rax*1+0x0]
    42e0:	be 98 00 00 00       	mov    esi,0x98
    42e5:	31 c9                	xor    ecx,ecx
    42e7:	eb a3                	jmp    428c <__GI___libc_malloc+0x3c>
    42e9:	0f 1f 80 00 00 00 00 	nop    DWORD PTR [rax+0x0]
    42f0:	48 8b 15 00 00 00 00 	mov    rdx,QWORD PTR [rip+0x0]        # 42f7 <__GI___libc_malloc+0xa7>
    42f7:	64 48 8b 0a          	mov    rcx,QWORD PTR fs:[rdx]
    42fb:	48 0f bd d0          	bsr    rdx,rax
    42ff:	8d 72 36             	lea    esi,[rdx+0x36]
    4302:	4c 8b 84 f1 98 00 00 	mov    r8,QWORD PTR [rcx+rsi*8+0x98]
    4309:	00 
    430a:	4d 85 c0             	test   r8,r8
    430d:	74 c7                	je     42d6 <__GI___libc_malloc+0x86>
    430f:	4c 8d 8c f1 98 00 00 	lea    r9,[rcx+rsi*8+0x98]
    4316:	00 
    4317:	45 31 d2             	xor    r10d,r10d
    431a:	49 8b 50 f8          	mov    rdx,QWORD PTR [r8-0x8]
    431e:	48 83 e2 f8          	and    rdx,0xfffffffffffffff8
    4322:	48 39 c2             	cmp    rdx,rax
    4325:	72 59                	jb     4380 <__GI___libc_malloc+0x130>
    4327:	48 39 d0             	cmp    rax,rdx
    432a:	75 aa                	jne    42d6 <__GI___libc_malloc+0x86>
    432c:	49 8b 01             	mov    rax,QWORD PTR [r9]
    432f:	45 84 d2             	test   r10b,r10b
    4332:	75 3c                	jne    4370 <__GI___libc_malloc+0x120>
    4334:	a8 0f                	test   al,0xf
    4336:	75 20                	jne    4358 <__GI___libc_malloc+0x108>
    4338:	48 8b 10             	mov    rdx,QWORD PTR [rax]
    433b:	48 33 91 f8 02 00 00 	xor    rdx,QWORD PTR [rcx+0x2f8]
    4342:	49 89 11             	mov    QWORD PTR [r9],rdx
    4345:	66 83 04 71 01       	add    WORD PTR [rcx+rsi*2],0x1
    434a:	48 c7 40 08 00 00 00 	mov    QWORD PTR [rax+0x8],0x0
    4351:	00 
    4352:	c3                   	ret
    4353:	0f 1f 44 00 00       	nop    DWORD PTR [rax+rax*1+0x0]
    4358:	48 83 ec 08          	sub    rsp,0x8
    435c:	48 8d 3d 00 00 00 00 	lea    rdi,[rip+0x0]        # 4363 <__GI___libc_malloc+0x113>
    4363:	e8 b8 be ff ff       	call   220 <malloc_printerr>
    4368:	0f 1f 84 00 00 00 00 	nop    DWORD PTR [rax+rax*1+0x0]
    436f:	00 
    4370:	48 33 81 f8 02 00 00 	xor    rax,QWORD PTR [rcx+0x2f8]
    4377:	a8 0f                	test   al,0xf
    4379:	75 dd                	jne    4358 <__GI___libc_malloc+0x108>
    437b:	48 8b 10             	mov    rdx,QWORD PTR [rax]
    437e:	eb c2                	jmp    4342 <__GI___libc_malloc+0xf2>
    4380:	4d 8b 18             	mov    r11,QWORD PTR [r8]
    4383:	48 8b 91 f8 02 00 00 	mov    rdx,QWORD PTR [rcx+0x2f8]
    438a:	4d 89 c1             	mov    r9,r8
    438d:	41 ba 01 00 00 00    	mov    r10d,0x1
    4393:	4d 89 d8             	mov    r8,r11
    4396:	49 31 d0             	xor    r8,rdx
    4399:	49 39 d3             	cmp    r11,rdx
    439c:	0f 85 78 ff ff ff    	jne    431a <__GI___libc_malloc+0xca>
    43a2:	e9 2f ff ff ff       	jmp    42d6 <__GI___libc_malloc+0x86>
    43a7:	66 0f 1f 84 00 00 00 	nop    WORD PTR [rax+rax*1+0x0]
    43ae:	00 00 

--- c5_tls_plain <__GI___libc_malloc> ---
    4250:	f3 0f 1e fa          	endbr64
    4254:	48 85 ff             	test   rdi,rdi
    4257:	0f 88 81 00 00 00    	js     42de <__GI___libc_malloc+0x8e>
    425d:	48 8d 47 17          	lea    rax,[rdi+0x17]
    4261:	48 8b 15 00 00 00 00 	mov    rdx,QWORD PTR [rip+0x0]        # 4268 <__GI___libc_malloc+0x18>
    4268:	48 83 f8 1f          	cmp    rax,0x1f
    426c:	76 6a                	jbe    42d8 <__GI___libc_malloc+0x88>
    426e:	48 83 e0 f0          	and    rax,0xfffffffffffffff0
    4272:	48 39 d0             	cmp    rax,rdx
    4275:	73 67                	jae    42de <__GI___libc_malloc+0x8e>
    4277:	48 89 c2             	mov    rdx,rax
    427a:	48 c1 ea 04          	shr    rdx,0x4
    427e:	48 8d 4a fe          	lea    rcx,[rdx-0x2]
    4282:	48 83 f9 3f          	cmp    rcx,0x3f
    4286:	77 70                	ja     42f8 <__GI___libc_malloc+0xa8>
    4288:	48 8d 34 d5 88 00 00 	lea    rsi,[rdx*8+0x88]
    428f:	00 
    4290:	48 8b 05 00 00 00 00 	mov    rax,QWORD PTR [rip+0x0]        # 4297 <__GI___libc_malloc+0x47>
    4297:	4c 8d 41 12          	lea    r8,[rcx+0x12]
    429b:	64 48 8b 10          	mov    rdx,QWORD PTR fs:[rax]
    429f:	4a 8b 44 c2 08       	mov    rax,QWORD PTR [rdx+r8*8+0x8]
    42a4:	48 01 d6             	add    rsi,rdx
    42a7:	48 39 f0             	cmp    rax,rsi
    42aa:	74 32                	je     42de <__GI___libc_malloc+0x8e>
    42ac:	a8 0f                	test   al,0xf
    42ae:	0f 85 ac 00 00 00    	jne    4360 <__GI___libc_malloc+0x110>
    42b4:	48 8b 3d 00 00 00 00 	mov    rdi,QWORD PTR [rip+0x0]        # 42bb <__GI___libc_malloc+0x6b>
    42bb:	48 8b 30             	mov    rsi,QWORD PTR [rax]
    42be:	64 48 33 37          	xor    rsi,QWORD PTR fs:[rdi]
    42c2:	4a 89 74 c2 08       	mov    QWORD PTR [rdx+r8*8+0x8],rsi
    42c7:	66 83 04 4a 01       	add    WORD PTR [rdx+rcx*2],0x1
    42cc:	48 c7 40 08 00 00 00 	mov    QWORD PTR [rax+0x8],0x0
    42d3:	00 
    42d4:	c3                   	ret
    42d5:	0f 1f 00             	nop    DWORD PTR [rax]
    42d8:	48 83 fa 20          	cmp    rdx,0x20
    42dc:	77 0a                	ja     42e8 <__GI___libc_malloc+0x98>
    42de:	e9 7d f0 ff ff       	jmp    3360 <__libc_malloc2>
    42e3:	0f 1f 44 00 00       	nop    DWORD PTR [rax+rax*1+0x0]
    42e8:	be 98 00 00 00       	mov    esi,0x98
    42ed:	31 c9                	xor    ecx,ecx
    42ef:	eb 9f                	jmp    4290 <__GI___libc_malloc+0x40>
    42f1:	0f 1f 80 00 00 00 00 	nop    DWORD PTR [rax+0x0]
    42f8:	48 8b 15 00 00 00 00 	mov    rdx,QWORD PTR [rip+0x0]        # 42ff <__GI___libc_malloc+0xaf>
    42ff:	64 48 8b 32          	mov    rsi,QWORD PTR fs:[rdx]
    4303:	48 0f bd d0          	bsr    rdx,rax
    4307:	8d 4a 36             	lea    ecx,[rdx+0x36]
    430a:	4c 8b 8c ce 98 00 00 	mov    r9,QWORD PTR [rsi+rcx*8+0x98]
    4311:	00 
    4312:	4d 85 c9             	test   r9,r9
    4315:	74 c7                	je     42de <__GI___libc_malloc+0x8e>
    4317:	48 8b 15 00 00 00 00 	mov    rdx,QWORD PTR [rip+0x0]        # 431e <__GI___libc_malloc+0xce>
    431e:	4c 8d 94 ce 98 00 00 	lea    r10,[rsi+rcx*8+0x98]
    4325:	00 
    4326:	45 31 db             	xor    r11d,r11d
    4329:	64 4c 8b 02          	mov    r8,QWORD PTR fs:[rdx]
    432d:	49 8b 51 f8          	mov    rdx,QWORD PTR [r9-0x8]
    4331:	48 83 e2 f8          	and    rdx,0xfffffffffffffff8
    4335:	48 39 c2             	cmp    rdx,rax
    4338:	72 47                	jb     4381 <__GI___libc_malloc+0x131>
    433a:	48 39 d0             	cmp    rax,rdx
    433d:	75 9f                	jne    42de <__GI___libc_malloc+0x8e>
    433f:	49 8b 02             	mov    rax,QWORD PTR [r10]
    4342:	45 84 db             	test   r11b,r11b
    4345:	75 29                	jne    4370 <__GI___libc_malloc+0x120>
    4347:	a8 0f                	test   al,0xf
    4349:	75 15                	jne    4360 <__GI___libc_malloc+0x110>
    434b:	4c 33 00             	xor    r8,QWORD PTR [rax]
    434e:	4d 89 02             	mov    QWORD PTR [r10],r8
    4351:	66 83 04 4e 01       	add    WORD PTR [rsi+rcx*2],0x1
    4356:	48 c7 40 08 00 00 00 	mov    QWORD PTR [rax+0x8],0x0
    435d:	00 
    435e:	c3                   	ret
    435f:	90                   	nop
    4360:	48 83 ec 08          	sub    rsp,0x8
    4364:	48 8d 3d 00 00 00 00 	lea    rdi,[rip+0x0]        # 436b <__GI___libc_malloc+0x11b>
    436b:	e8 b0 be ff ff       	call   220 <malloc_printerr>
    4370:	49 31 c0             	xor    r8,rax
    4373:	41 f6 c0 0f          	test   r8b,0xf
    4377:	75 e7                	jne    4360 <__GI___libc_malloc+0x110>
    4379:	4c 89 c0             	mov    rax,r8
    437c:	4d 8b 00             	mov    r8,QWORD PTR [r8]
    437f:	eb cd                	jmp    434e <__GI___libc_malloc+0xfe>
    4381:	49 8b 11             	mov    rdx,QWORD PTR [r9]
    4384:	4d 89 ca             	mov    r10,r9
    4387:	41 bb 01 00 00 00    	mov    r11d,0x1
    438d:	49 89 d1             	mov    r9,rdx
    4390:	4d 31 c1             	xor    r9,r8
    4393:	4c 39 c2             	cmp    rdx,r8
    4396:	75 95                	jne    432d <__GI___libc_malloc+0xdd>
    4398:	e9 41 ff ff ff       	jmp    42de <__GI___libc_malloc+0x8e>
    439d:	0f 1f 00             	nop    DWORD PTR [rax]
================================================================================
FULL DISASSEMBLY: __GI___libc_free
================================================================================

--- stock <__GI___libc_free> ---
    45b0:	f3 0f 1e fa          	endbr64
    45b4:	48 85 ff             	test   rdi,rdi
    45b7:	0f 84 db 00 00 00    	je     4698 <__GI___libc_free+0xe8>
    45bd:	40 f6 c7 0f          	test   dil,0xf
    45c1:	0f 85 c1 00 00 00    	jne    4688 <__GI___libc_free+0xd8>
    45c7:	4c 8b 47 f8          	mov    r8,QWORD PTR [rdi-0x8]
    45cb:	4d 89 c2             	mov    r10,r8
    45ce:	49 83 e2 f8          	and    r10,0xfffffffffffffff8
    45d2:	4c 3b 15 00 00 00 00 	cmp    r10,QWORD PTR [rip+0x0]        # 45d9 <__GI___libc_free+0x29>
    45d9:	49 8d 4a e0          	lea    rcx,[r10-0x20]
    45dd:	73 77                	jae    4656 <__GI___libc_free+0xa6>
    45df:	48 8b 35 00 00 00 00 	mov    rsi,QWORD PTR [rip+0x0]        # 45e6 <__GI___libc_free+0x36>
    45e6:	48 39 77 08          	cmp    QWORD PTR [rdi+0x8],rsi
    45ea:	0f 84 b0 00 00 00    	je     46a0 <__GI___libc_free+0xf0>
    45f0:	48 8b 15 00 00 00 00 	mov    rdx,QWORD PTR [rip+0x0]        # 45f7 <__GI___libc_free+0x47>
    45f7:	49 8d 4a e0          	lea    rcx,[r10-0x20]
    45fb:	48 89 c8             	mov    rax,rcx
    45fe:	64 4c 8b 0a          	mov    r9,QWORD PTR fs:[rdx]
    4602:	48 c1 e8 04          	shr    rax,0x4
    4606:	48 81 f9 ff 03 00 00 	cmp    rcx,0x3ff
    460d:	77 31                	ja     4640 <__GI___libc_free+0x90>
    460f:	41 0f b7 14 41       	movzx  edx,WORD PTR [r9+rax*2]
    4614:	66 85 d2             	test   dx,dx
    4617:	74 2d                	je     4646 <__GI___libc_free+0x96>
    4619:	48 89 f9             	mov    rcx,rdi
    461c:	83 ea 01             	sub    edx,0x1
    461f:	48 89 77 08          	mov    QWORD PTR [rdi+0x8],rsi
    4623:	48 c1 e9 0c          	shr    rcx,0xc
    4627:	49 33 8c c1 98 00 00 	xor    rcx,QWORD PTR [r9+rax*8+0x98]
    462e:	00 
    462f:	48 89 0f             	mov    QWORD PTR [rdi],rcx
    4632:	49 89 bc c1 98 00 00 	mov    QWORD PTR [r9+rax*8+0x98],rdi
    4639:	00 
    463a:	66 41 89 14 41       	mov    WORD PTR [r9+rax*2],dx
    463f:	c3                   	ret
    4640:	49 83 fa 1f          	cmp    r10,0x1f
    4644:	77 62                	ja     46a8 <__GI___libc_free+0xf8>
    4646:	48 8d 05 00 00 00 00 	lea    rax,[rip+0x0]        # 464d <__GI___libc_free+0x9d>
    464d:	49 39 c1             	cmp    r9,rax
    4650:	0f 84 c2 00 00 00    	je     4718 <__GI___libc_free+0x168>
    4656:	48 8d 77 f0          	lea    rsi,[rdi-0x10]
    465a:	48 01 f1             	add    rcx,rsi
    465d:	0f 82 f0 00 00 00    	jb     4753 <__GI___libc_free+0x1a3>
    4663:	41 83 e0 04          	and    r8d,0x4
    4667:	48 8d 3d 00 00 00 00 	lea    rdi,[rip+0x0]        # 466e <__GI___libc_free+0xbe>
    466e:	74 0c                	je     467c <__GI___libc_free+0xcc>
    4670:	48 89 f0             	mov    rax,rsi
    4673:	48 25 00 00 00 fc    	and    rax,0xfffffffffc000000
    4679:	48 8b 38             	mov    rdi,QWORD PTR [rax]
    467c:	4c 89 d2             	mov    rdx,r10
    467f:	e9 6c d4 ff ff       	jmp    1af0 <_int_free_chunk>
    4684:	0f 1f 40 00          	nop    DWORD PTR [rax+0x0]
    4688:	48 8d 3d 00 00 00 00 	lea    rdi,[rip+0x0]        # 468f <__GI___libc_free+0xdf>
    468f:	e9 ac bb ff ff       	jmp    240 <malloc_printerr_tail>
    4694:	0f 1f 40 00          	nop    DWORD PTR [rax+0x0]
    4698:	c3                   	ret
    4699:	0f 1f 80 00 00 00 00 	nop    DWORD PTR [rax+0x0]
    46a0:	e9 bb 00 00 00       	jmp    4760 <tcache_double_free_verify>
    46a5:	0f 1f 00             	nop    DWORD PTR [rax]
    46a8:	49 0f bd c2          	bsr    rax,r10
    46ac:	44 8d 58 36          	lea    r11d,[rax+0x36]
    46b0:	43 0f b7 04 59       	movzx  eax,WORD PTR [r9+r11*2]
    46b5:	66 85 c0             	test   ax,ax
    46b8:	74 8c                	je     4646 <__GI___libc_free+0x96>
    46ba:	53                   	push   rbx
    46bb:	4f 8b 84 d9 98 00 00 	mov    r8,QWORD PTR [r9+r11*8+0x98]
    46c2:	00 
    46c3:	4b 8d 8c d9 98 00 00 	lea    rcx,[r9+r11*8+0x98]
    46ca:	00 
    46cb:	31 db                	xor    ebx,ebx
    46cd:	4d 85 c0             	test   r8,r8
    46d0:	74 4b                	je     471d <__GI___libc_free+0x16d>
    46d2:	49 8b 50 f8          	mov    rdx,QWORD PTR [r8-0x8]
    46d6:	48 83 e2 f8          	and    rdx,0xfffffffffffffff8
    46da:	4c 39 d2             	cmp    rdx,r10
    46dd:	72 54                	jb     4733 <__GI___libc_free+0x183>
    46df:	48 89 77 08          	mov    QWORD PTR [rdi+0x8],rsi
    46e3:	84 db                	test   bl,bl
    46e5:	74 3a                	je     4721 <__GI___libc_free+0x171>
    46e7:	48 8b 31             	mov    rsi,QWORD PTR [rcx]
    46ea:	48 89 ca             	mov    rdx,rcx
    46ed:	49 89 f8             	mov    r8,rdi
    46f0:	48 c1 ea 0c          	shr    rdx,0xc
    46f4:	49 c1 e8 0c          	shr    r8,0xc
    46f8:	48 31 d6             	xor    rsi,rdx
    46fb:	48 31 fa             	xor    rdx,rdi
    46fe:	4c 31 c6             	xor    rsi,r8
    4701:	48 89 37             	mov    QWORD PTR [rdi],rsi
    4704:	48 89 11             	mov    QWORD PTR [rcx],rdx
    4707:	83 e8 01             	sub    eax,0x1
    470a:	66 43 89 04 59       	mov    WORD PTR [r9+r11*2],ax
    470f:	5b                   	pop    rbx
    4710:	c3                   	ret
    4711:	0f 1f 80 00 00 00 00 	nop    DWORD PTR [rax+0x0]
    4718:	e9 13 01 00 00       	jmp    4830 <tcache_free_init>
    471d:	48 89 77 08          	mov    QWORD PTR [rdi+0x8],rsi
    4721:	48 89 fa             	mov    rdx,rdi
    4724:	48 c1 ea 0c          	shr    rdx,0xc
    4728:	48 33 11             	xor    rdx,QWORD PTR [rcx]
    472b:	48 89 17             	mov    QWORD PTR [rdi],rdx
    472e:	48 89 39             	mov    QWORD PTR [rcx],rdi
    4731:	eb d4                	jmp    4707 <__GI___libc_free+0x157>
    4733:	4c 89 c2             	mov    rdx,r8
    4736:	4c 89 c1             	mov    rcx,r8
    4739:	4d 8b 00             	mov    r8,QWORD PTR [r8]
    473c:	bb 01 00 00 00       	mov    ebx,0x1
    4741:	48 c1 ea 0c          	shr    rdx,0xc
    4745:	49 31 d0             	xor    r8,rdx
    4748:	48 3b 11             	cmp    rdx,QWORD PTR [rcx]
    474b:	75 85                	jne    46d2 <__GI___libc_free+0x122>
    474d:	48 89 77 08          	mov    QWORD PTR [rdi+0x8],rsi
    4751:	eb 94                	jmp    46e7 <__GI___libc_free+0x137>
    4753:	48 8d 3d 00 00 00 00 	lea    rdi,[rip+0x0]        # 475a <__GI___libc_free+0x1aa>
    475a:	e9 e1 ba ff ff       	jmp    240 <malloc_printerr_tail>
    475f:	90                   	nop

--- b1_self_sentinel <__GI___libc_free> ---
    46c0:	f3 0f 1e fa          	endbr64
    46c4:	48 85 ff             	test   rdi,rdi
    46c7:	0f 84 db 00 00 00    	je     47a8 <__GI___libc_free+0xe8>
    46cd:	40 f6 c7 0f          	test   dil,0xf
    46d1:	0f 85 c1 00 00 00    	jne    4798 <__GI___libc_free+0xd8>
    46d7:	4c 8b 47 f8          	mov    r8,QWORD PTR [rdi-0x8]
    46db:	4d 89 c2             	mov    r10,r8
    46de:	49 83 e2 f8          	and    r10,0xfffffffffffffff8
    46e2:	4c 3b 15 00 00 00 00 	cmp    r10,QWORD PTR [rip+0x0]        # 46e9 <__GI___libc_free+0x29>
    46e9:	49 8d 4a e0          	lea    rcx,[r10-0x20]
    46ed:	73 77                	jae    4766 <__GI___libc_free+0xa6>
    46ef:	48 8b 35 00 00 00 00 	mov    rsi,QWORD PTR [rip+0x0]        # 46f6 <__GI___libc_free+0x36>
    46f6:	48 39 77 08          	cmp    QWORD PTR [rdi+0x8],rsi
    46fa:	0f 84 b0 00 00 00    	je     47b0 <__GI___libc_free+0xf0>
    4700:	48 8b 15 00 00 00 00 	mov    rdx,QWORD PTR [rip+0x0]        # 4707 <__GI___libc_free+0x47>
    4707:	49 8d 4a e0          	lea    rcx,[r10-0x20]
    470b:	48 89 c8             	mov    rax,rcx
    470e:	64 4c 8b 0a          	mov    r9,QWORD PTR fs:[rdx]
    4712:	48 c1 e8 04          	shr    rax,0x4
    4716:	48 81 f9 ff 03 00 00 	cmp    rcx,0x3ff
    471d:	77 31                	ja     4750 <__GI___libc_free+0x90>
    471f:	41 0f b7 14 41       	movzx  edx,WORD PTR [r9+rax*2]
    4724:	66 85 d2             	test   dx,dx
    4727:	74 2d                	je     4756 <__GI___libc_free+0x96>
    4729:	48 89 f9             	mov    rcx,rdi
    472c:	83 ea 01             	sub    edx,0x1
    472f:	48 89 77 08          	mov    QWORD PTR [rdi+0x8],rsi
    4733:	48 c1 e9 0c          	shr    rcx,0xc
    4737:	49 33 8c c1 98 00 00 	xor    rcx,QWORD PTR [r9+rax*8+0x98]
    473e:	00 
    473f:	48 89 0f             	mov    QWORD PTR [rdi],rcx
    4742:	49 89 bc c1 98 00 00 	mov    QWORD PTR [r9+rax*8+0x98],rdi
    4749:	00 
    474a:	66 41 89 14 41       	mov    WORD PTR [r9+rax*2],dx
    474f:	c3                   	ret
    4750:	49 83 fa 1f          	cmp    r10,0x1f
    4754:	77 62                	ja     47b8 <__GI___libc_free+0xf8>
    4756:	48 8d 05 00 00 00 00 	lea    rax,[rip+0x0]        # 475d <__GI___libc_free+0x9d>
    475d:	49 39 c1             	cmp    r9,rax
    4760:	0f 84 c2 00 00 00    	je     4828 <__GI___libc_free+0x168>
    4766:	48 8d 77 f0          	lea    rsi,[rdi-0x10]
    476a:	48 01 f1             	add    rcx,rsi
    476d:	0f 82 f0 00 00 00    	jb     4863 <__GI___libc_free+0x1a3>
    4773:	41 83 e0 04          	and    r8d,0x4
    4777:	48 8d 3d 00 00 00 00 	lea    rdi,[rip+0x0]        # 477e <__GI___libc_free+0xbe>
    477e:	74 0c                	je     478c <__GI___libc_free+0xcc>
    4780:	48 89 f0             	mov    rax,rsi
    4783:	48 25 00 00 00 fc    	and    rax,0xfffffffffc000000
    4789:	48 8b 38             	mov    rdi,QWORD PTR [rax]
    478c:	4c 89 d2             	mov    rdx,r10
    478f:	e9 5c d4 ff ff       	jmp    1bf0 <_int_free_chunk>
    4794:	0f 1f 40 00          	nop    DWORD PTR [rax+0x0]
    4798:	48 8d 3d 00 00 00 00 	lea    rdi,[rip+0x0]        # 479f <__GI___libc_free+0xdf>
    479f:	e9 9c ba ff ff       	jmp    240 <malloc_printerr_tail>
    47a4:	0f 1f 40 00          	nop    DWORD PTR [rax+0x0]
    47a8:	c3                   	ret
    47a9:	0f 1f 80 00 00 00 00 	nop    DWORD PTR [rax+0x0]
    47b0:	e9 bb 00 00 00       	jmp    4870 <tcache_double_free_verify>
    47b5:	0f 1f 00             	nop    DWORD PTR [rax]
    47b8:	49 0f bd c2          	bsr    rax,r10
    47bc:	44 8d 58 36          	lea    r11d,[rax+0x36]
    47c0:	43 0f b7 04 59       	movzx  eax,WORD PTR [r9+r11*2]
    47c5:	66 85 c0             	test   ax,ax
    47c8:	74 8c                	je     4756 <__GI___libc_free+0x96>
    47ca:	53                   	push   rbx
    47cb:	4f 8b 84 d9 98 00 00 	mov    r8,QWORD PTR [r9+r11*8+0x98]
    47d2:	00 
    47d3:	4b 8d 8c d9 98 00 00 	lea    rcx,[r9+r11*8+0x98]
    47da:	00 
    47db:	31 db                	xor    ebx,ebx
    47dd:	4d 85 c0             	test   r8,r8
    47e0:	74 4b                	je     482d <__GI___libc_free+0x16d>
    47e2:	49 8b 50 f8          	mov    rdx,QWORD PTR [r8-0x8]
    47e6:	48 83 e2 f8          	and    rdx,0xfffffffffffffff8
    47ea:	4c 39 d2             	cmp    rdx,r10
    47ed:	72 54                	jb     4843 <__GI___libc_free+0x183>
    47ef:	48 89 77 08          	mov    QWORD PTR [rdi+0x8],rsi
    47f3:	84 db                	test   bl,bl
    47f5:	74 3a                	je     4831 <__GI___libc_free+0x171>
    47f7:	48 8b 31             	mov    rsi,QWORD PTR [rcx]
    47fa:	48 89 ca             	mov    rdx,rcx
    47fd:	49 89 f8             	mov    r8,rdi
    4800:	48 c1 ea 0c          	shr    rdx,0xc
    4804:	49 c1 e8 0c          	shr    r8,0xc
    4808:	48 31 d6             	xor    rsi,rdx
    480b:	48 31 fa             	xor    rdx,rdi
    480e:	4c 31 c6             	xor    rsi,r8
    4811:	48 89 37             	mov    QWORD PTR [rdi],rsi
    4814:	48 89 11             	mov    QWORD PTR [rcx],rdx
    4817:	83 e8 01             	sub    eax,0x1
    481a:	66 43 89 04 59       	mov    WORD PTR [r9+r11*2],ax
    481f:	5b                   	pop    rbx
    4820:	c3                   	ret
    4821:	0f 1f 80 00 00 00 00 	nop    DWORD PTR [rax+0x0]
    4828:	e9 73 01 00 00       	jmp    49a0 <tcache_free_init>
    482d:	48 89 77 08          	mov    QWORD PTR [rdi+0x8],rsi
    4831:	48 89 fa             	mov    rdx,rdi
    4834:	48 c1 ea 0c          	shr    rdx,0xc
    4838:	48 33 11             	xor    rdx,QWORD PTR [rcx]
    483b:	48 89 17             	mov    QWORD PTR [rdi],rdx
    483e:	48 89 39             	mov    QWORD PTR [rcx],rdi
    4841:	eb d4                	jmp    4817 <__GI___libc_free+0x157>
    4843:	4c 89 c2             	mov    rdx,r8
    4846:	4c 89 c1             	mov    rcx,r8
    4849:	4d 8b 00             	mov    r8,QWORD PTR [r8]
    484c:	bb 01 00 00 00       	mov    ebx,0x1
    4851:	48 c1 ea 0c          	shr    rdx,0xc
    4855:	49 31 d0             	xor    r8,rdx
    4858:	48 3b 11             	cmp    rdx,QWORD PTR [rcx]
    485b:	75 85                	jne    47e2 <__GI___libc_free+0x122>
    485d:	48 89 77 08          	mov    QWORD PTR [rdi+0x8],rsi
    4861:	eb 94                	jmp    47f7 <__GI___libc_free+0x137>
    4863:	48 8d 3d 00 00 00 00 	lea    rdi,[rip+0x0]        # 486a <__GI___libc_free+0x1aa>
    486a:	e9 d1 b9 ff ff       	jmp    240 <malloc_printerr_tail>
    486f:	90                   	nop

--- c1_head_plain <__GI___libc_free> ---
    46f0:	f3 0f 1e fa          	endbr64
    46f4:	48 85 ff             	test   rdi,rdi
    46f7:	0f 84 83 00 00 00    	je     4780 <__GI___libc_free+0x90>
    46fd:	40 f6 c7 0f          	test   dil,0xf
    4701:	0f 85 c9 00 00 00    	jne    47d0 <__GI___libc_free+0xe0>
    4707:	4c 8b 47 f8          	mov    r8,QWORD PTR [rdi-0x8]
    470b:	4d 89 c2             	mov    r10,r8
    470e:	49 83 e2 f8          	and    r10,0xfffffffffffffff8
    4712:	4c 3b 15 00 00 00 00 	cmp    r10,QWORD PTR [rip+0x0]        # 4719 <__GI___libc_free+0x29>
    4719:	49 8d 52 e0          	lea    rdx,[r10-0x20]
    471d:	73 7f                	jae    479e <__GI___libc_free+0xae>
    471f:	48 8b 35 00 00 00 00 	mov    rsi,QWORD PTR [rip+0x0]        # 4726 <__GI___libc_free+0x36>
    4726:	48 39 77 08          	cmp    QWORD PTR [rdi+0x8],rsi
    472a:	0f 84 b0 00 00 00    	je     47e0 <__GI___libc_free+0xf0>
    4730:	48 8b 05 00 00 00 00 	mov    rax,QWORD PTR [rip+0x0]        # 4737 <__GI___libc_free+0x47>
    4737:	49 8d 52 e0          	lea    rdx,[r10-0x20]
    473b:	48 89 d1             	mov    rcx,rdx
    473e:	64 4c 8b 08          	mov    r9,QWORD PTR fs:[rax]
    4742:	48 c1 e9 04          	shr    rcx,0x4
    4746:	48 81 fa ff 03 00 00 	cmp    rdx,0x3ff
    474d:	77 39                	ja     4788 <__GI___libc_free+0x98>
    474f:	41 0f b7 44 49 08    	movzx  eax,WORD PTR [r9+rcx*2+0x8]
    4755:	66 85 c0             	test   ax,ax
    4758:	74 34                	je     478e <__GI___libc_free+0x9e>
    475a:	48 89 77 08          	mov    QWORD PTR [rdi+0x8],rsi
    475e:	48 8d 71 14          	lea    rsi,[rcx+0x14]
    4762:	83 e8 01             	sub    eax,0x1
    4765:	49 8b 14 f1          	mov    rdx,QWORD PTR [r9+rsi*8]
    4769:	49 33 11             	xor    rdx,QWORD PTR [r9]
    476c:	48 89 17             	mov    QWORD PTR [rdi],rdx
    476f:	49 89 3c f1          	mov    QWORD PTR [r9+rsi*8],rdi
    4773:	66 41 89 44 49 08    	mov    WORD PTR [r9+rcx*2+0x8],ax
    4779:	c3                   	ret
    477a:	66 0f 1f 44 00 00    	nop    WORD PTR [rax+rax*1+0x0]
    4780:	c3                   	ret
    4781:	0f 1f 80 00 00 00 00 	nop    DWORD PTR [rax+0x0]
    4788:	49 83 fa 1f          	cmp    r10,0x1f
    478c:	77 5a                	ja     47e8 <__GI___libc_free+0xf8>
    478e:	48 8d 05 00 00 00 00 	lea    rax,[rip+0x0]        # 4795 <__GI___libc_free+0xa5>
    4795:	49 39 c1             	cmp    r9,rax
    4798:	0f 84 a7 00 00 00    	je     4845 <__GI___libc_free+0x155>
    479e:	48 8d 77 f0          	lea    rsi,[rdi-0x10]
    47a2:	48 01 f2             	add    rdx,rsi
    47a5:	0f 82 28 01 00 00    	jb     48d3 <__GI___libc_free+0x1e3>
    47ab:	41 83 e0 04          	and    r8d,0x4
    47af:	48 8d 3d 00 00 00 00 	lea    rdi,[rip+0x0]        # 47b6 <__GI___libc_free+0xc6>
    47b6:	74 0c                	je     47c4 <__GI___libc_free+0xd4>
    47b8:	48 89 f0             	mov    rax,rsi
    47bb:	48 25 00 00 00 fc    	and    rax,0xfffffffffc000000
    47c1:	48 8b 38             	mov    rdi,QWORD PTR [rax]
    47c4:	4c 89 d2             	mov    rdx,r10
    47c7:	e9 c4 d4 ff ff       	jmp    1c90 <_int_free_chunk>
    47cc:	0f 1f 40 00          	nop    DWORD PTR [rax+0x0]
    47d0:	48 8d 3d 00 00 00 00 	lea    rdi,[rip+0x0]        # 47d7 <__GI___libc_free+0xe7>
    47d7:	e9 64 ba ff ff       	jmp    240 <malloc_printerr_tail>
    47dc:	0f 1f 40 00          	nop    DWORD PTR [rax+0x0]
    47e0:	e9 fb 00 00 00       	jmp    48e0 <tcache_double_free_verify>
    47e5:	0f 1f 00             	nop    DWORD PTR [rax]
    47e8:	49 0f bd c2          	bsr    rax,r10
    47ec:	41 56                	push   r14
    47ee:	8d 48 36             	lea    ecx,[rax+0x36]
    47f1:	53                   	push   rbx
    47f2:	41 0f b7 44 49 08    	movzx  eax,WORD PTR [r9+rcx*2+0x8]
    47f8:	89 c3                	mov    ebx,eax
    47fa:	66 85 c0             	test   ax,ax
    47fd:	74 51                	je     4850 <__GI___libc_free+0x160>
    47ff:	48 8d 51 14          	lea    rdx,[rcx+0x14]
    4803:	4d 8b 01             	mov    r8,QWORD PTR [r9]
    4806:	45 31 f6             	xor    r14d,r14d
    4809:	4d 8b 1c d1          	mov    r11,QWORD PTR [r9+rdx*8]
    480d:	49 8d 04 d1          	lea    rax,[r9+rdx*8]
    4811:	4d 85 db             	test   r11,r11
    4814:	74 73                	je     4889 <__GI___libc_free+0x199>
    4816:	49 8b 53 f8          	mov    rdx,QWORD PTR [r11-0x8]
    481a:	48 83 e2 f8          	and    rdx,0xfffffffffffffff8
    481e:	4c 39 d2             	cmp    rdx,r10
    4821:	72 7d                	jb     48a0 <__GI___libc_free+0x1b0>
    4823:	48 89 77 08          	mov    QWORD PTR [rdi+0x8],rsi
    4827:	45 84 f6             	test   r14b,r14b
    482a:	74 61                	je     488d <__GI___libc_free+0x19d>
    482c:	48 8b 10             	mov    rdx,QWORD PTR [rax]
    482f:	49 31 f8             	xor    r8,rdi
    4832:	48 89 17             	mov    QWORD PTR [rdi],rdx
    4835:	4c 89 00             	mov    QWORD PTR [rax],r8
    4838:	8d 43 ff             	lea    eax,[rbx-0x1]
    483b:	66 41 89 44 49 08    	mov    WORD PTR [r9+rcx*2+0x8],ax
    4841:	5b                   	pop    rbx
    4842:	41 5e                	pop    r14
    4844:	c3                   	ret
    4845:	e9 c6 01 00 00       	jmp    4a10 <tcache_free_init>
    484a:	66 0f 1f 44 00 00    	nop    WORD PTR [rax+rax*1+0x0]
    4850:	48 8d 05 00 00 00 00 	lea    rax,[rip+0x0]        # 4857 <__GI___libc_free+0x167>
    4857:	49 39 c1             	cmp    r9,rax
    485a:	74 3c                	je     4898 <__GI___libc_free+0x1a8>
    485c:	48 8d 77 f0          	lea    rsi,[rdi-0x10]
    4860:	48 01 f2             	add    rdx,rsi
    4863:	72 5f                	jb     48c4 <__GI___libc_free+0x1d4>
    4865:	41 83 e0 04          	and    r8d,0x4
    4869:	48 8d 3d 00 00 00 00 	lea    rdi,[rip+0x0]        # 4870 <__GI___libc_free+0x180>
    4870:	74 0c                	je     487e <__GI___libc_free+0x18e>
    4872:	48 89 f0             	mov    rax,rsi
    4875:	48 25 00 00 00 fc    	and    rax,0xfffffffffc000000
    487b:	48 8b 38             	mov    rdi,QWORD PTR [rax]
    487e:	5b                   	pop    rbx
    487f:	4c 89 d2             	mov    rdx,r10
    4882:	41 5e                	pop    r14
    4884:	e9 07 d4 ff ff       	jmp    1c90 <_int_free_chunk>
    4889:	48 89 77 08          	mov    QWORD PTR [rdi+0x8],rsi
    488d:	4c 33 00             	xor    r8,QWORD PTR [rax]
    4890:	4c 89 07             	mov    QWORD PTR [rdi],r8
    4893:	48 89 38             	mov    QWORD PTR [rax],rdi
    4896:	eb a0                	jmp    4838 <__GI___libc_free+0x148>
    4898:	5b                   	pop    rbx
    4899:	41 5e                	pop    r14
    489b:	e9 70 01 00 00       	jmp    4a10 <tcache_free_init>
    48a0:	49 8b 13             	mov    rdx,QWORD PTR [r11]
    48a3:	4c 89 d8             	mov    rax,r11
    48a6:	41 be 01 00 00 00    	mov    r14d,0x1
    48ac:	49 89 d3             	mov    r11,rdx
    48af:	4d 31 c3             	xor    r11,r8
    48b2:	4c 39 c2             	cmp    rdx,r8
    48b5:	0f 85 5b ff ff ff    	jne    4816 <__GI___libc_free+0x126>
    48bb:	48 89 77 08          	mov    QWORD PTR [rdi+0x8],rsi
    48bf:	e9 68 ff ff ff       	jmp    482c <__GI___libc_free+0x13c>
    48c4:	5b                   	pop    rbx
    48c5:	48 8d 3d 00 00 00 00 	lea    rdi,[rip+0x0]        # 48cc <__GI___libc_free+0x1dc>
    48cc:	41 5e                	pop    r14
    48ce:	e9 6d b9 ff ff       	jmp    240 <malloc_printerr_tail>
    48d3:	48 8d 3d 00 00 00 00 	lea    rdi,[rip+0x0]        # 48da <__GI___libc_free+0x1ea>
    48da:	e9 61 b9 ff ff       	jmp    240 <malloc_printerr_tail>
    48df:	90                   	nop

--- c3_tail_plain <__GI___libc_free> ---
    4710:	f3 0f 1e fa          	endbr64
    4714:	48 85 ff             	test   rdi,rdi
    4717:	0f 84 db 00 00 00    	je     47f8 <__GI___libc_free+0xe8>
    471d:	40 f6 c7 0f          	test   dil,0xf
    4721:	0f 85 c1 00 00 00    	jne    47e8 <__GI___libc_free+0xd8>
    4727:	4c 8b 47 f8          	mov    r8,QWORD PTR [rdi-0x8]
    472b:	4d 89 c2             	mov    r10,r8
    472e:	49 83 e2 f8          	and    r10,0xfffffffffffffff8
    4732:	4c 3b 15 00 00 00 00 	cmp    r10,QWORD PTR [rip+0x0]        # 4739 <__GI___libc_free+0x29>
    4739:	49 8d 52 e0          	lea    rdx,[r10-0x20]
    473d:	73 77                	jae    47b6 <__GI___libc_free+0xa6>
    473f:	48 8b 35 00 00 00 00 	mov    rsi,QWORD PTR [rip+0x0]        # 4746 <__GI___libc_free+0x36>
    4746:	48 39 77 08          	cmp    QWORD PTR [rdi+0x8],rsi
    474a:	0f 84 b0 00 00 00    	je     4800 <__GI___libc_free+0xf0>
    4750:	48 8b 05 00 00 00 00 	mov    rax,QWORD PTR [rip+0x0]        # 4757 <__GI___libc_free+0x47>
    4757:	49 8d 52 e0          	lea    rdx,[r10-0x20]
    475b:	48 89 d1             	mov    rcx,rdx
    475e:	64 4c 8b 08          	mov    r9,QWORD PTR fs:[rax]
    4762:	48 c1 e9 04          	shr    rcx,0x4
    4766:	48 81 fa ff 03 00 00 	cmp    rdx,0x3ff
    476d:	77 31                	ja     47a0 <__GI___libc_free+0x90>
    476f:	41 0f b7 04 49       	movzx  eax,WORD PTR [r9+rcx*2]
    4774:	66 85 c0             	test   ax,ax
    4777:	74 2d                	je     47a6 <__GI___libc_free+0x96>
    4779:	48 89 77 08          	mov    QWORD PTR [rdi+0x8],rsi
    477d:	48 8d 71 12          	lea    rsi,[rcx+0x12]
    4781:	83 e8 01             	sub    eax,0x1
    4784:	49 8b 54 f1 08       	mov    rdx,QWORD PTR [r9+rsi*8+0x8]
    4789:	49 33 91 f8 02 00 00 	xor    rdx,QWORD PTR [r9+0x2f8]
    4790:	48 89 17             	mov    QWORD PTR [rdi],rdx
    4793:	49 89 7c f1 08       	mov    QWORD PTR [r9+rsi*8+0x8],rdi
    4798:	66 41 89 04 49       	mov    WORD PTR [r9+rcx*2],ax
    479d:	c3                   	ret
    479e:	66 90                	xchg   ax,ax
    47a0:	49 83 fa 1f          	cmp    r10,0x1f
    47a4:	77 62                	ja     4808 <__GI___libc_free+0xf8>
    47a6:	48 8d 05 00 00 00 00 	lea    rax,[rip+0x0]        # 47ad <__GI___libc_free+0x9d>
    47ad:	49 39 c1             	cmp    r9,rax
    47b0:	0f 84 ba 00 00 00    	je     4870 <__GI___libc_free+0x160>
    47b6:	48 8d 77 f0          	lea    rsi,[rdi-0x10]
    47ba:	48 01 f2             	add    rdx,rsi
    47bd:	0f 82 dd 00 00 00    	jb     48a0 <__GI___libc_free+0x190>
    47c3:	41 83 e0 04          	and    r8d,0x4
    47c7:	48 8d 3d 00 00 00 00 	lea    rdi,[rip+0x0]        # 47ce <__GI___libc_free+0xbe>
    47ce:	74 0c                	je     47dc <__GI___libc_free+0xcc>
    47d0:	48 89 f0             	mov    rax,rsi
    47d3:	48 25 00 00 00 fc    	and    rax,0xfffffffffc000000
    47d9:	48 8b 38             	mov    rdi,QWORD PTR [rax]
    47dc:	4c 89 d2             	mov    rdx,r10
    47df:	e9 ac d4 ff ff       	jmp    1c90 <_int_free_chunk>
    47e4:	0f 1f 40 00          	nop    DWORD PTR [rax+0x0]
    47e8:	48 8d 3d 00 00 00 00 	lea    rdi,[rip+0x0]        # 47ef <__GI___libc_free+0xdf>
    47ef:	e9 4c ba ff ff       	jmp    240 <malloc_printerr_tail>
    47f4:	0f 1f 40 00          	nop    DWORD PTR [rax+0x0]
    47f8:	c3                   	ret
    47f9:	0f 1f 80 00 00 00 00 	nop    DWORD PTR [rax+0x0]
    4800:	e9 ab 00 00 00       	jmp    48b0 <tcache_double_free_verify>
    4805:	0f 1f 00             	nop    DWORD PTR [rax]
    4808:	49 0f bd c2          	bsr    rax,r10
    480c:	44 8d 58 36          	lea    r11d,[rax+0x36]
    4810:	43 0f b7 04 59       	movzx  eax,WORD PTR [r9+r11*2]
    4815:	66 85 c0             	test   ax,ax
    4818:	74 8c                	je     47a6 <__GI___libc_free+0x96>
    481a:	41 56                	push   r14
    481c:	4f 8d b4 d9 98 00 00 	lea    r14,[r9+r11*8+0x98]
    4823:	00 
    4824:	53                   	push   rbx
    4825:	4f 8b 84 d9 98 00 00 	mov    r8,QWORD PTR [r9+r11*8+0x98]
    482c:	00 
    482d:	31 db                	xor    ebx,ebx
    482f:	49 8b 89 f8 02 00 00 	mov    rcx,QWORD PTR [r9+0x2f8]
    4836:	4d 85 c0             	test   r8,r8
    4839:	74 3a                	je     4875 <__GI___libc_free+0x165>
    483b:	49 8b 50 f8          	mov    rdx,QWORD PTR [r8-0x8]
    483f:	48 83 e2 f8          	and    rdx,0xfffffffffffffff8
    4843:	4c 39 d2             	cmp    rdx,r10
    4846:	72 3c                	jb     4884 <__GI___libc_free+0x174>
    4848:	48 89 77 08          	mov    QWORD PTR [rdi+0x8],rsi
    484c:	84 db                	test   bl,bl
    484e:	74 29                	je     4879 <__GI___libc_free+0x169>
    4850:	49 8b 16             	mov    rdx,QWORD PTR [r14]
    4853:	48 31 f9             	xor    rcx,rdi
    4856:	48 89 17             	mov    QWORD PTR [rdi],rdx
    4859:	49 89 0e             	mov    QWORD PTR [r14],rcx
    485c:	83 e8 01             	sub    eax,0x1
    485f:	66 43 89 04 59       	mov    WORD PTR [r9+r11*2],ax
    4864:	5b                   	pop    rbx
    4865:	41 5e                	pop    r14
    4867:	c3                   	ret
    4868:	0f 1f 84 00 00 00 00 	nop    DWORD PTR [rax+rax*1+0x0]
    486f:	00 
    4870:	e9 6b 01 00 00       	jmp    49e0 <tcache_free_init>
    4875:	48 89 77 08          	mov    QWORD PTR [rdi+0x8],rsi
    4879:	49 33 0e             	xor    rcx,QWORD PTR [r14]
    487c:	48 89 0f             	mov    QWORD PTR [rdi],rcx
    487f:	49 89 3e             	mov    QWORD PTR [r14],rdi
    4882:	eb d8                	jmp    485c <__GI___libc_free+0x14c>
    4884:	49 8b 10             	mov    rdx,QWORD PTR [r8]
    4887:	4d 89 c6             	mov    r14,r8
    488a:	bb 01 00 00 00       	mov    ebx,0x1
    488f:	49 89 d0             	mov    r8,rdx
    4892:	49 31 c8             	xor    r8,rcx
    4895:	48 39 ca             	cmp    rdx,rcx
    4898:	75 a1                	jne    483b <__GI___libc_free+0x12b>
    489a:	48 89 77 08          	mov    QWORD PTR [rdi+0x8],rsi
    489e:	eb b0                	jmp    4850 <__GI___libc_free+0x140>
    48a0:	48 8d 3d 00 00 00 00 	lea    rdi,[rip+0x0]        # 48a7 <__GI___libc_free+0x197>
    48a7:	e9 94 b9 ff ff       	jmp    240 <malloc_printerr_tail>
    48ac:	0f 1f 40 00          	nop    DWORD PTR [rax+0x0]

--- c5_tls_plain <__GI___libc_free> ---
    4710:	f3 0f 1e fa          	endbr64
    4714:	48 85 ff             	test   rdi,rdi
    4717:	0f 84 e3 00 00 00    	je     4800 <__GI___libc_free+0xf0>
    471d:	40 f6 c7 0f          	test   dil,0xf
    4721:	0f 85 c9 00 00 00    	jne    47f0 <__GI___libc_free+0xe0>
    4727:	4c 8b 4f f8          	mov    r9,QWORD PTR [rdi-0x8]
    472b:	4c 89 c9             	mov    rcx,r9
    472e:	48 83 e1 f8          	and    rcx,0xfffffffffffffff8
    4732:	48 3b 0d 00 00 00 00 	cmp    rcx,QWORD PTR [rip+0x0]        # 4739 <__GI___libc_free+0x29>
    4739:	48 8d 51 e0          	lea    rdx,[rcx-0x20]
    473d:	73 7f                	jae    47be <__GI___libc_free+0xae>
    473f:	4c 8b 05 00 00 00 00 	mov    r8,QWORD PTR [rip+0x0]        # 4746 <__GI___libc_free+0x36>
    4746:	4c 39 47 08          	cmp    QWORD PTR [rdi+0x8],r8
    474a:	0f 84 b8 00 00 00    	je     4808 <__GI___libc_free+0xf8>
    4750:	48 8b 05 00 00 00 00 	mov    rax,QWORD PTR [rip+0x0]        # 4757 <__GI___libc_free+0x47>
    4757:	48 8d 51 e0          	lea    rdx,[rcx-0x20]
    475b:	48 89 d6             	mov    rsi,rdx
    475e:	64 4c 8b 10          	mov    r10,QWORD PTR fs:[rax]
    4762:	48 c1 ee 04          	shr    rsi,0x4
    4766:	48 81 fa ff 03 00 00 	cmp    rdx,0x3ff
    476d:	77 39                	ja     47a8 <__GI___libc_free+0x98>
    476f:	41 0f b7 04 72       	movzx  eax,WORD PTR [r10+rsi*2]
    4774:	66 85 c0             	test   ax,ax
    4777:	74 35                	je     47ae <__GI___libc_free+0x9e>
    4779:	4c 89 47 08          	mov    QWORD PTR [rdi+0x8],r8
    477d:	4c 8b 05 00 00 00 00 	mov    r8,QWORD PTR [rip+0x0]        # 4784 <__GI___libc_free+0x74>
    4784:	48 8d 4e 12          	lea    rcx,[rsi+0x12]
    4788:	83 e8 01             	sub    eax,0x1
    478b:	49 8b 54 ca 08       	mov    rdx,QWORD PTR [r10+rcx*8+0x8]
    4790:	64 49 33 10          	xor    rdx,QWORD PTR fs:[r8]
    4794:	48 89 17             	mov    QWORD PTR [rdi],rdx
    4797:	49 89 7c ca 08       	mov    QWORD PTR [r10+rcx*8+0x8],rdi
    479c:	66 41 89 04 72       	mov    WORD PTR [r10+rsi*2],ax
    47a1:	c3                   	ret
    47a2:	66 0f 1f 44 00 00    	nop    WORD PTR [rax+rax*1+0x0]
    47a8:	48 83 f9 1f          	cmp    rcx,0x1f
    47ac:	77 62                	ja     4810 <__GI___libc_free+0x100>
    47ae:	48 8d 05 00 00 00 00 	lea    rax,[rip+0x0]        # 47b5 <__GI___libc_free+0xa5>
    47b5:	49 39 c2             	cmp    r10,rax
    47b8:	0f 84 ba 00 00 00    	je     4878 <__GI___libc_free+0x168>
    47be:	48 8d 77 f0          	lea    rsi,[rdi-0x10]
    47c2:	48 01 f2             	add    rdx,rsi
    47c5:	0f 82 dd 00 00 00    	jb     48a8 <__GI___libc_free+0x198>
    47cb:	41 83 e1 04          	and    r9d,0x4
    47cf:	48 8d 3d 00 00 00 00 	lea    rdi,[rip+0x0]        # 47d6 <__GI___libc_free+0xc6>
    47d6:	74 0c                	je     47e4 <__GI___libc_free+0xd4>
    47d8:	48 89 f0             	mov    rax,rsi
    47db:	48 25 00 00 00 fc    	and    rax,0xfffffffffc000000
    47e1:	48 8b 38             	mov    rdi,QWORD PTR [rax]
    47e4:	48 89 ca             	mov    rdx,rcx
    47e7:	e9 a4 d4 ff ff       	jmp    1c90 <_int_free_chunk>
    47ec:	0f 1f 40 00          	nop    DWORD PTR [rax+0x0]
    47f0:	48 8d 3d 00 00 00 00 	lea    rdi,[rip+0x0]        # 47f7 <__GI___libc_free+0xe7>
    47f7:	e9 44 ba ff ff       	jmp    240 <malloc_printerr_tail>
    47fc:	0f 1f 40 00          	nop    DWORD PTR [rax+0x0]
    4800:	c3                   	ret
    4801:	0f 1f 80 00 00 00 00 	nop    DWORD PTR [rax+0x0]
    4808:	e9 b3 00 00 00       	jmp    48c0 <tcache_double_free_verify>
    480d:	0f 1f 00             	nop    DWORD PTR [rax]
    4810:	48 0f bd c1          	bsr    rax,rcx
    4814:	44 8d 58 36          	lea    r11d,[rax+0x36]
    4818:	43 0f b7 04 5a       	movzx  eax,WORD PTR [r10+r11*2]
    481d:	66 85 c0             	test   ax,ax
    4820:	74 8c                	je     47ae <__GI___libc_free+0x9e>
    4822:	41 56                	push   r14
    4824:	48 8b 15 00 00 00 00 	mov    rdx,QWORD PTR [rip+0x0]        # 482b <__GI___libc_free+0x11b>
    482b:	4f 8d b4 da 98 00 00 	lea    r14,[r10+r11*8+0x98]
    4832:	00 
    4833:	53                   	push   rbx
    4834:	4f 8b 8c da 98 00 00 	mov    r9,QWORD PTR [r10+r11*8+0x98]
    483b:	00 
    483c:	31 db                	xor    ebx,ebx
    483e:	64 48 8b 32          	mov    rsi,QWORD PTR fs:[rdx]
    4842:	4d 85 c9             	test   r9,r9
    4845:	74 36                	je     487d <__GI___libc_free+0x16d>
    4847:	49 8b 51 f8          	mov    rdx,QWORD PTR [r9-0x8]
    484b:	48 83 e2 f8          	and    rdx,0xfffffffffffffff8
    484f:	48 39 ca             	cmp    rdx,rcx
    4852:	72 38                	jb     488c <__GI___libc_free+0x17c>
    4854:	4c 89 47 08          	mov    QWORD PTR [rdi+0x8],r8
    4858:	84 db                	test   bl,bl
    485a:	74 25                	je     4881 <__GI___libc_free+0x171>
    485c:	49 8b 16             	mov    rdx,QWORD PTR [r14]
    485f:	48 31 fe             	xor    rsi,rdi
    4862:	48 89 17             	mov    QWORD PTR [rdi],rdx
    4865:	49 89 36             	mov    QWORD PTR [r14],rsi
    4868:	83 e8 01             	sub    eax,0x1
    486b:	66 43 89 04 5a       	mov    WORD PTR [r10+r11*2],ax
    4870:	5b                   	pop    rbx
    4871:	41 5e                	pop    r14
    4873:	c3                   	ret
    4874:	0f 1f 40 00          	nop    DWORD PTR [rax+0x0]
    4878:	e9 73 01 00 00       	jmp    49f0 <tcache_free_init>
    487d:	4c 89 47 08          	mov    QWORD PTR [rdi+0x8],r8
    4881:	49 33 36             	xor    rsi,QWORD PTR [r14]
    4884:	48 89 37             	mov    QWORD PTR [rdi],rsi
    4887:	49 89 3e             	mov    QWORD PTR [r14],rdi
    488a:	eb dc                	jmp    4868 <__GI___libc_free+0x158>
    488c:	49 8b 11             	mov    rdx,QWORD PTR [r9]
    488f:	4d 89 ce             	mov    r14,r9
    4892:	bb 01 00 00 00       	mov    ebx,0x1
    4897:	49 89 d1             	mov    r9,rdx
    489a:	49 31 f1             	xor    r9,rsi
    489d:	48 39 f2             	cmp    rdx,rsi
    48a0:	75 a5                	jne    4847 <__GI___libc_free+0x137>
    48a2:	4c 89 47 08          	mov    QWORD PTR [rdi+0x8],r8
    48a6:	eb b4                	jmp    485c <__GI___libc_free+0x14c>
    48a8:	48 8d 3d 00 00 00 00 	lea    rdi,[rip+0x0]        # 48af <__GI___libc_free+0x19f>
    48af:	e9 8c b9 ff ff       	jmp    240 <malloc_printerr_tail>
    48b4:	90                   	nop
    48b5:	66 66 2e 0f 1f 84 00 	data16 cs nop WORD PTR [rax+rax*1+0x0]
    48bc:	00 00 00 00 
================================================================================
FULL DISASSEMBLY: __libc_calloc
================================================================================

--- stock <__libc_calloc> ---
    4f90:	f3 0f 1e fa          	endbr64
    4f94:	48 89 f8             	mov    rax,rdi
    4f97:	48 f7 e6             	mul    rsi
    4f9a:	0f 80 e0 00 00 00    	jo     5080 <__libc_calloc+0xf0>
    4fa0:	0f 90 c2             	seto   dl
    4fa3:	48 85 c0             	test   rax,rax
    4fa6:	0f 88 ba 00 00 00    	js     5066 <__libc_calloc+0xd6>
    4fac:	48 8d 48 17          	lea    rcx,[rax+0x17]
    4fb0:	48 8b 35 00 00 00 00 	mov    rsi,QWORD PTR [rip+0x0]        # 4fb7 <__libc_calloc+0x27>
    4fb7:	48 83 f9 1f          	cmp    rcx,0x1f
    4fbb:	0f 86 9f 00 00 00    	jbe    5060 <__libc_calloc+0xd0>
    4fc1:	48 83 e1 f0          	and    rcx,0xfffffffffffffff0
    4fc5:	48 39 f1             	cmp    rcx,rsi
    4fc8:	0f 83 98 00 00 00    	jae    5066 <__libc_calloc+0xd6>
    4fce:	48 89 ca             	mov    rdx,rcx
    4fd1:	48 c1 ea 04          	shr    rdx,0x4
    4fd5:	48 83 ea 02          	sub    rdx,0x2
    4fd9:	48 83 fa 3f          	cmp    rdx,0x3f
    4fdd:	0f 87 dd 00 00 00    	ja     50c0 <__libc_calloc+0x130>
    4fe3:	48 8b 35 00 00 00 00 	mov    rsi,QWORD PTR [rip+0x0]        # 4fea <__libc_calloc+0x5a>
    4fea:	4c 8d 42 12          	lea    r8,[rdx+0x12]
    4fee:	64 48 8b 3e          	mov    rdi,QWORD PTR fs:[rsi]
    4ff2:	4a 8b 74 c7 08       	mov    rsi,QWORD PTR [rdi+r8*8+0x8]
    4ff7:	48 85 f6             	test   rsi,rsi
    4ffa:	74 6a                	je     5066 <__libc_calloc+0xd6>
    4ffc:	48 89 f0             	mov    rax,rsi
    4fff:	83 e0 0f             	and    eax,0xf
    5002:	0f 85 38 01 00 00    	jne    5140 <__libc_calloc+0x1b0>
    5008:	49 89 f1             	mov    r9,rsi
    500b:	49 c1 e9 0c          	shr    r9,0xc
    500f:	4c 33 0e             	xor    r9,QWORD PTR [rsi]
    5012:	4e 89 4c c7 08       	mov    QWORD PTR [rdi+r8*8+0x8],r9
    5017:	66 83 04 57 01       	add    WORD PTR [rdi+rdx*2],0x1
    501c:	48 89 cf             	mov    rdi,rcx
    501f:	48 c1 ef 03          	shr    rdi,0x3
    5023:	48 c7 46 08 00 00 00 	mov    QWORD PTR [rsi+0x8],0x0
    502a:	00 
    502b:	48 8d 57 ff          	lea    rdx,[rdi-0x1]
    502f:	48 c7 06 00 00 00 00 	mov    QWORD PTR [rsi],0x0
    5036:	48 83 fa 09          	cmp    rdx,0x9
    503a:	77 5c                	ja     5098 <__libc_calloc+0x108>
    503c:	66 0f ef c0          	pxor   xmm0,xmm0
    5040:	48 c7 46 10 00 00 00 	mov    QWORD PTR [rsi+0x10],0x0
    5047:	00 
    5048:	0f 11 44 fe e8       	movups XMMWORD PTR [rsi+rdi*8-0x18],xmm0
    504d:	48 83 fa 05          	cmp    rdx,0x5
    5051:	76 09                	jbe    505c <__libc_calloc+0xcc>
    5053:	0f 11 46 18          	movups XMMWORD PTR [rsi+0x18],xmm0
    5057:	0f 11 44 0e d8       	movups XMMWORD PTR [rsi+rcx*1-0x28],xmm0
    505c:	48 89 f0             	mov    rax,rsi
    505f:	c3                   	ret
    5060:	48 83 fe 20          	cmp    rsi,0x20
    5064:	77 0a                	ja     5070 <__libc_calloc+0xe0>
    5066:	48 89 c7             	mov    rdi,rax
    5069:	e9 62 e3 ff ff       	jmp    33d0 <__libc_calloc2>
    506e:	66 90                	xchg   ax,ax
    5070:	0f b6 d2             	movzx  edx,dl
    5073:	b9 20 00 00 00       	mov    ecx,0x20
    5078:	e9 66 ff ff ff       	jmp    4fe3 <__libc_calloc+0x53>
    507d:	0f 1f 00             	nop    DWORD PTR [rax]
    5080:	48 8b 05 00 00 00 00 	mov    rax,QWORD PTR [rip+0x0]        # 5087 <__libc_calloc+0xf7>
    5087:	31 f6                	xor    esi,esi
    5089:	64 c7 00 0c 00 00 00 	mov    DWORD PTR fs:[rax],0xc
    5090:	48 89 f0             	mov    rax,rsi
    5093:	c3                   	ret
    5094:	0f 1f 40 00          	nop    DWORD PTR [rax+0x0]
    5098:	8d 51 f8             	lea    edx,[rcx-0x8]
    509b:	48 8d 7e 08          	lea    rdi,[rsi+0x8]
    509f:	48 c7 44 16 f8 00 00 	mov    QWORD PTR [rsi+rdx*1-0x8],0x0
    50a6:	00 00 
    50a8:	48 83 e7 f8          	and    rdi,0xfffffffffffffff8
    50ac:	48 89 f2             	mov    rdx,rsi
    50af:	48 29 fa             	sub    rdx,rdi
    50b2:	8d 4c 11 f8          	lea    ecx,[rcx+rdx*1-0x8]
    50b6:	c1 e9 03             	shr    ecx,0x3
    50b9:	f3 48 ab             	rep stos QWORD PTR [rdi],rax
    50bc:	eb 9e                	jmp    505c <__libc_calloc+0xcc>
    50be:	66 90                	xchg   ax,ax
    50c0:	48 8b 15 00 00 00 00 	mov    rdx,QWORD PTR [rip+0x0]        # 50c7 <__libc_calloc+0x137>
    50c7:	64 48 8b 32          	mov    rsi,QWORD PTR fs:[rdx]
    50cb:	48 0f bd d1          	bsr    rdx,rcx
    50cf:	44 8d 42 36          	lea    r8d,[rdx+0x36]
    50d3:	4a 8b bc c6 98 00 00 	mov    rdi,QWORD PTR [rsi+r8*8+0x98]
    50da:	00 
    50db:	48 85 ff             	test   rdi,rdi
    50de:	74 86                	je     5066 <__libc_calloc+0xd6>
    50e0:	4e 8d 8c c6 98 00 00 	lea    r9,[rsi+r8*8+0x98]
    50e7:	00 
    50e8:	45 31 d2             	xor    r10d,r10d
    50eb:	48 8b 57 f8          	mov    rdx,QWORD PTR [rdi-0x8]
    50ef:	48 83 e2 f8          	and    rdx,0xfffffffffffffff8
    50f3:	48 39 ca             	cmp    rdx,rcx
    50f6:	72 77                	jb     516f <__libc_calloc+0x1df>
    50f8:	48 39 d1             	cmp    rcx,rdx
    50fb:	0f 85 65 ff ff ff    	jne    5066 <__libc_calloc+0xd6>
    5101:	49 8b 39             	mov    rdi,QWORD PTR [r9]
    5104:	45 84 d2             	test   r10b,r10b
    5107:	75 47                	jne    5150 <__libc_calloc+0x1c0>
    5109:	40 f6 c7 0f          	test   dil,0xf
    510d:	75 31                	jne    5140 <__libc_calloc+0x1b0>
    510f:	48 89 f8             	mov    rax,rdi
    5112:	48 c1 e8 0c          	shr    rax,0xc
    5116:	48 33 07             	xor    rax,QWORD PTR [rdi]
    5119:	49 89 01             	mov    QWORD PTR [r9],rax
    511c:	48 8b 57 f8          	mov    rdx,QWORD PTR [rdi-0x8]
    5120:	66 42 83 04 46 01    	add    WORD PTR [rsi+r8*2],0x1
    5126:	31 f6                	xor    esi,esi
    5128:	48 c7 47 08 00 00 00 	mov    QWORD PTR [rdi+0x8],0x0
    512f:	00 
    5130:	48 83 e2 f8          	and    rdx,0xfffffffffffffff8
    5134:	48 83 ea 08          	sub    rdx,0x8
    5138:	e9 00 00 00 00       	jmp    513d <__libc_calloc+0x1ad>
    513d:	0f 1f 00             	nop    DWORD PTR [rax]
    5140:	48 83 ec 08          	sub    rsp,0x8
    5144:	48 8d 3d 00 00 00 00 	lea    rdi,[rip+0x0]        # 514b <__libc_calloc+0x1bb>
    514b:	e8 d0 b0 ff ff       	call   220 <malloc_printerr>
    5150:	4c 89 c8             	mov    rax,r9
    5153:	48 c1 e8 0c          	shr    rax,0xc
    5157:	48 31 c7             	xor    rdi,rax
    515a:	40 f6 c7 0f          	test   dil,0xf
    515e:	75 e0                	jne    5140 <__libc_calloc+0x1b0>
    5160:	48 89 fa             	mov    rdx,rdi
    5163:	48 33 07             	xor    rax,QWORD PTR [rdi]
    5166:	48 c1 ea 0c          	shr    rdx,0xc
    516a:	48 31 d0             	xor    rax,rdx
    516d:	eb aa                	jmp    5119 <__libc_calloc+0x189>
    516f:	49 89 fb             	mov    r11,rdi
    5172:	48 8b 17             	mov    rdx,QWORD PTR [rdi]
    5175:	49 89 f9             	mov    r9,rdi
    5178:	41 ba 01 00 00 00    	mov    r10d,0x1
    517e:	49 c1 eb 0c          	shr    r11,0xc
    5182:	4c 89 df             	mov    rdi,r11
    5185:	48 31 d7             	xor    rdi,rdx
    5188:	49 39 d3             	cmp    r11,rdx
    518b:	0f 85 5a ff ff ff    	jne    50eb <__libc_calloc+0x15b>
    5191:	e9 d0 fe ff ff       	jmp    5066 <__libc_calloc+0xd6>
    5196:	66 2e 0f 1f 84 00 00 	cs nop WORD PTR [rax+rax*1+0x0]
    519d:	00 00 00 

--- b1_self_sentinel <__libc_calloc> ---
    5060:	f3 0f 1e fa          	endbr64
    5064:	48 89 f8             	mov    rax,rdi
    5067:	48 f7 e6             	mul    rsi
    506a:	0f 80 f8 00 00 00    	jo     5168 <__libc_calloc+0x108>
    5070:	0f 90 c1             	seto   cl
    5073:	48 85 c0             	test   rax,rax
    5076:	0f 88 ca 00 00 00    	js     5146 <__libc_calloc+0xe6>
    507c:	48 8d 50 17          	lea    rdx,[rax+0x17]
    5080:	48 8b 3d 00 00 00 00 	mov    rdi,QWORD PTR [rip+0x0]        # 5087 <__libc_calloc+0x27>
    5087:	48 83 fa 1f          	cmp    rdx,0x1f
    508b:	0f 86 af 00 00 00    	jbe    5140 <__libc_calloc+0xe0>
    5091:	48 89 d6             	mov    rsi,rdx
    5094:	48 83 e6 f0          	and    rsi,0xfffffffffffffff0
    5098:	48 39 fe             	cmp    rsi,rdi
    509b:	0f 83 a5 00 00 00    	jae    5146 <__libc_calloc+0xe6>
    50a1:	48 89 f2             	mov    rdx,rsi
    50a4:	48 c1 ea 04          	shr    rdx,0x4
    50a8:	48 8d 4a fe          	lea    rcx,[rdx-0x2]
    50ac:	48 83 f9 3f          	cmp    rcx,0x3f
    50b0:	0f 87 fa 00 00 00    	ja     51b0 <__libc_calloc+0x150>
    50b6:	4c 8d 04 d5 88 00 00 	lea    r8,[rdx*8+0x88]
    50bd:	00 
    50be:	48 8b 15 00 00 00 00 	mov    rdx,QWORD PTR [rip+0x0]        # 50c5 <__libc_calloc+0x65>
    50c5:	4c 8d 49 12          	lea    r9,[rcx+0x12]
    50c9:	64 48 8b 3a          	mov    rdi,QWORD PTR fs:[rdx]
    50cd:	4a 8b 54 cf 08       	mov    rdx,QWORD PTR [rdi+r9*8+0x8]
    50d2:	49 01 f8             	add    r8,rdi
    50d5:	4c 39 c2             	cmp    rdx,r8
    50d8:	74 6c                	je     5146 <__libc_calloc+0xe6>
    50da:	48 89 d0             	mov    rax,rdx
    50dd:	83 e0 0f             	and    eax,0xf
    50e0:	0f 85 4a 01 00 00    	jne    5230 <__libc_calloc+0x1d0>
    50e6:	49 89 d0             	mov    r8,rdx
    50e9:	49 c1 e8 0c          	shr    r8,0xc
    50ed:	4c 33 02             	xor    r8,QWORD PTR [rdx]
    50f0:	4e 89 44 cf 08       	mov    QWORD PTR [rdi+r9*8+0x8],r8
    50f5:	66 83 04 4f 01       	add    WORD PTR [rdi+rcx*2],0x1
    50fa:	48 89 f7             	mov    rdi,rsi
    50fd:	48 c1 ef 03          	shr    rdi,0x3
    5101:	48 c7 42 08 00 00 00 	mov    QWORD PTR [rdx+0x8],0x0
    5108:	00 
    5109:	48 8d 4f ff          	lea    rcx,[rdi-0x1]
    510d:	48 c7 02 00 00 00 00 	mov    QWORD PTR [rdx],0x0
    5114:	48 83 f9 09          	cmp    rcx,0x9
    5118:	77 66                	ja     5180 <__libc_calloc+0x120>
    511a:	66 0f ef c0          	pxor   xmm0,xmm0
    511e:	48 c7 42 10 00 00 00 	mov    QWORD PTR [rdx+0x10],0x0
    5125:	00 
    5126:	0f 11 44 fa e8       	movups XMMWORD PTR [rdx+rdi*8-0x18],xmm0
    512b:	48 83 f9 05          	cmp    rcx,0x5
    512f:	76 09                	jbe    513a <__libc_calloc+0xda>
    5131:	0f 11 42 18          	movups XMMWORD PTR [rdx+0x18],xmm0
    5135:	0f 11 44 32 d8       	movups XMMWORD PTR [rdx+rsi*1-0x28],xmm0
    513a:	48 89 d0             	mov    rax,rdx
    513d:	c3                   	ret
    513e:	66 90                	xchg   ax,ax
    5140:	48 83 ff 20          	cmp    rdi,0x20
    5144:	77 0a                	ja     5150 <__libc_calloc+0xf0>
    5146:	48 89 c7             	mov    rdi,rax
    5149:	e9 12 e3 ff ff       	jmp    3460 <__libc_calloc2>
    514e:	66 90                	xchg   ax,ax
    5150:	0f b6 c9             	movzx  ecx,cl
    5153:	41 b8 98 00 00 00    	mov    r8d,0x98
    5159:	be 20 00 00 00       	mov    esi,0x20
    515e:	e9 5b ff ff ff       	jmp    50be <__libc_calloc+0x5e>
    5163:	0f 1f 44 00 00       	nop    DWORD PTR [rax+rax*1+0x0]
    5168:	48 8b 05 00 00 00 00 	mov    rax,QWORD PTR [rip+0x0]        # 516f <__libc_calloc+0x10f>
    516f:	31 d2                	xor    edx,edx
    5171:	64 c7 00 0c 00 00 00 	mov    DWORD PTR fs:[rax],0xc
    5178:	48 89 d0             	mov    rax,rdx
    517b:	c3                   	ret
    517c:	0f 1f 40 00          	nop    DWORD PTR [rax+0x0]
    5180:	8d 4e f8             	lea    ecx,[rsi-0x8]
    5183:	48 8d 7a 08          	lea    rdi,[rdx+0x8]
    5187:	48 c7 44 0a f8 00 00 	mov    QWORD PTR [rdx+rcx*1-0x8],0x0
    518e:	00 00 
    5190:	48 83 e7 f8          	and    rdi,0xfffffffffffffff8
    5194:	48 89 d1             	mov    rcx,rdx
    5197:	48 29 f9             	sub    rcx,rdi
    519a:	8d 4c 0e f8          	lea    ecx,[rsi+rcx*1-0x8]
    519e:	c1 e9 03             	shr    ecx,0x3
    51a1:	f3 48 ab             	rep stos QWORD PTR [rdi],rax
    51a4:	eb 94                	jmp    513a <__libc_calloc+0xda>
    51a6:	66 2e 0f 1f 84 00 00 	cs nop WORD PTR [rax+rax*1+0x0]
    51ad:	00 00 00 
    51b0:	48 8b 15 00 00 00 00 	mov    rdx,QWORD PTR [rip+0x0]        # 51b7 <__libc_calloc+0x157>
    51b7:	64 4c 8b 02          	mov    r8,QWORD PTR fs:[rdx]
    51bb:	48 0f bd d6          	bsr    rdx,rsi
    51bf:	8d 4a 36             	lea    ecx,[rdx+0x36]
    51c2:	49 8b bc c8 98 00 00 	mov    rdi,QWORD PTR [r8+rcx*8+0x98]
    51c9:	00 
    51ca:	48 85 ff             	test   rdi,rdi
    51cd:	0f 84 73 ff ff ff    	je     5146 <__libc_calloc+0xe6>
    51d3:	4d 8d 8c c8 98 00 00 	lea    r9,[r8+rcx*8+0x98]
    51da:	00 
    51db:	45 31 d2             	xor    r10d,r10d
    51de:	48 8b 57 f8          	mov    rdx,QWORD PTR [rdi-0x8]
    51e2:	48 83 e2 f8          	and    rdx,0xfffffffffffffff8
    51e6:	48 39 f2             	cmp    rdx,rsi
    51e9:	72 74                	jb     525f <__libc_calloc+0x1ff>
    51eb:	48 39 d6             	cmp    rsi,rdx
    51ee:	0f 85 52 ff ff ff    	jne    5146 <__libc_calloc+0xe6>
    51f4:	49 8b 39             	mov    rdi,QWORD PTR [r9]
    51f7:	45 84 d2             	test   r10b,r10b
    51fa:	75 44                	jne    5240 <__libc_calloc+0x1e0>
    51fc:	40 f6 c7 0f          	test   dil,0xf
    5200:	75 2e                	jne    5230 <__libc_calloc+0x1d0>
    5202:	48 89 f8             	mov    rax,rdi
    5205:	48 c1 e8 0c          	shr    rax,0xc
    5209:	48 33 07             	xor    rax,QWORD PTR [rdi]
    520c:	49 89 01             	mov    QWORD PTR [r9],rax
    520f:	48 8b 57 f8          	mov    rdx,QWORD PTR [rdi-0x8]
    5213:	31 f6                	xor    esi,esi
    5215:	66 41 83 04 48 01    	add    WORD PTR [r8+rcx*2],0x1
    521b:	48 c7 47 08 00 00 00 	mov    QWORD PTR [rdi+0x8],0x0
    5222:	00 
    5223:	48 83 e2 f8          	and    rdx,0xfffffffffffffff8
    5227:	48 83 ea 08          	sub    rdx,0x8
    522b:	e9 00 00 00 00       	jmp    5230 <__libc_calloc+0x1d0>
    5230:	48 83 ec 08          	sub    rsp,0x8
    5234:	48 8d 3d 00 00 00 00 	lea    rdi,[rip+0x0]        # 523b <__libc_calloc+0x1db>
    523b:	e8 e0 af ff ff       	call   220 <malloc_printerr>
    5240:	4c 89 c8             	mov    rax,r9
    5243:	48 c1 e8 0c          	shr    rax,0xc
    5247:	48 31 c7             	xor    rdi,rax
    524a:	40 f6 c7 0f          	test   dil,0xf
    524e:	75 e0                	jne    5230 <__libc_calloc+0x1d0>
    5250:	48 89 fa             	mov    rdx,rdi
    5253:	48 33 07             	xor    rax,QWORD PTR [rdi]
    5256:	48 c1 ea 0c          	shr    rdx,0xc
    525a:	48 31 d0             	xor    rax,rdx
    525d:	eb ad                	jmp    520c <__libc_calloc+0x1ac>
    525f:	49 89 fb             	mov    r11,rdi
    5262:	48 8b 17             	mov    rdx,QWORD PTR [rdi]
    5265:	49 89 f9             	mov    r9,rdi
    5268:	41 ba 01 00 00 00    	mov    r10d,0x1
    526e:	49 c1 eb 0c          	shr    r11,0xc
    5272:	4c 89 df             	mov    rdi,r11
    5275:	48 31 d7             	xor    rdi,rdx
    5278:	49 39 d3             	cmp    r11,rdx
    527b:	0f 85 5d ff ff ff    	jne    51de <__libc_calloc+0x17e>
    5281:	e9 c0 fe ff ff       	jmp    5146 <__libc_calloc+0xe6>
    5286:	66 2e 0f 1f 84 00 00 	cs nop WORD PTR [rax+rax*1+0x0]
    528d:	00 00 00 

--- c1_head_plain <__libc_calloc> ---
    50d0:	f3 0f 1e fa          	endbr64
    50d4:	48 89 f8             	mov    rax,rdi
    50d7:	48 f7 e6             	mul    rsi
    50da:	0f 80 f8 00 00 00    	jo     51d8 <__libc_calloc+0x108>
    50e0:	0f 90 c1             	seto   cl
    50e3:	48 85 c0             	test   rax,rax
    50e6:	0f 88 ca 00 00 00    	js     51b6 <__libc_calloc+0xe6>
    50ec:	48 8d 50 17          	lea    rdx,[rax+0x17]
    50f0:	48 8b 3d 00 00 00 00 	mov    rdi,QWORD PTR [rip+0x0]        # 50f7 <__libc_calloc+0x27>
    50f7:	48 83 fa 1f          	cmp    rdx,0x1f
    50fb:	0f 86 af 00 00 00    	jbe    51b0 <__libc_calloc+0xe0>
    5101:	48 89 d6             	mov    rsi,rdx
    5104:	48 83 e6 f0          	and    rsi,0xfffffffffffffff0
    5108:	48 39 fe             	cmp    rsi,rdi
    510b:	0f 83 a5 00 00 00    	jae    51b6 <__libc_calloc+0xe6>
    5111:	48 89 f2             	mov    rdx,rsi
    5114:	48 c1 ea 04          	shr    rdx,0x4
    5118:	48 8d 4a fe          	lea    rcx,[rdx-0x2]
    511c:	48 83 f9 3f          	cmp    rcx,0x3f
    5120:	0f 87 fa 00 00 00    	ja     5220 <__libc_calloc+0x150>
    5126:	4c 8d 04 d5 90 00 00 	lea    r8,[rdx*8+0x90]
    512d:	00 
    512e:	48 8b 15 00 00 00 00 	mov    rdx,QWORD PTR [rip+0x0]        # 5135 <__libc_calloc+0x65>
    5135:	4c 8d 49 14          	lea    r9,[rcx+0x14]
    5139:	64 48 8b 3a          	mov    rdi,QWORD PTR fs:[rdx]
    513d:	4a 8b 14 cf          	mov    rdx,QWORD PTR [rdi+r9*8]
    5141:	49 01 f8             	add    r8,rdi
    5144:	4c 39 c2             	cmp    rdx,r8
    5147:	74 6d                	je     51b6 <__libc_calloc+0xe6>
    5149:	48 89 d0             	mov    rax,rdx
    514c:	83 e0 0f             	and    eax,0xf
    514f:	0f 85 4b 01 00 00    	jne    52a0 <__libc_calloc+0x1d0>
    5155:	4c 8b 02             	mov    r8,QWORD PTR [rdx]
    5158:	4c 33 07             	xor    r8,QWORD PTR [rdi]
    515b:	4e 89 04 cf          	mov    QWORD PTR [rdi+r9*8],r8
    515f:	66 83 44 4f 08 01    	add    WORD PTR [rdi+rcx*2+0x8],0x1
    5165:	48 89 f7             	mov    rdi,rsi
    5168:	48 c1 ef 03          	shr    rdi,0x3
    516c:	48 c7 42 08 00 00 00 	mov    QWORD PTR [rdx+0x8],0x0
    5173:	00 
    5174:	48 8d 4f ff          	lea    rcx,[rdi-0x1]
    5178:	48 c7 02 00 00 00 00 	mov    QWORD PTR [rdx],0x0
    517f:	48 83 f9 09          	cmp    rcx,0x9
    5183:	77 6b                	ja     51f0 <__libc_calloc+0x120>
    5185:	66 0f ef c0          	pxor   xmm0,xmm0
    5189:	48 c7 42 10 00 00 00 	mov    QWORD PTR [rdx+0x10],0x0
    5190:	00 
    5191:	0f 11 44 fa e8       	movups XMMWORD PTR [rdx+rdi*8-0x18],xmm0
    5196:	48 83 f9 05          	cmp    rcx,0x5
    519a:	76 09                	jbe    51a5 <__libc_calloc+0xd5>
    519c:	0f 11 42 18          	movups XMMWORD PTR [rdx+0x18],xmm0
    51a0:	0f 11 44 32 d8       	movups XMMWORD PTR [rdx+rsi*1-0x28],xmm0
    51a5:	48 89 d0             	mov    rax,rdx
    51a8:	c3                   	ret
    51a9:	0f 1f 80 00 00 00 00 	nop    DWORD PTR [rax+0x0]
    51b0:	48 83 ff 20          	cmp    rdi,0x20
    51b4:	77 0a                	ja     51c0 <__libc_calloc+0xf0>
    51b6:	48 89 c7             	mov    rdi,rax
    51b9:	e9 42 e3 ff ff       	jmp    3500 <__libc_calloc2>
    51be:	66 90                	xchg   ax,ax
    51c0:	0f b6 c9             	movzx  ecx,cl
    51c3:	41 b8 a0 00 00 00    	mov    r8d,0xa0
    51c9:	be 20 00 00 00       	mov    esi,0x20
    51ce:	e9 5b ff ff ff       	jmp    512e <__libc_calloc+0x5e>
    51d3:	0f 1f 44 00 00       	nop    DWORD PTR [rax+rax*1+0x0]
    51d8:	48 8b 05 00 00 00 00 	mov    rax,QWORD PTR [rip+0x0]        # 51df <__libc_calloc+0x10f>
    51df:	31 d2                	xor    edx,edx
    51e1:	64 c7 00 0c 00 00 00 	mov    DWORD PTR fs:[rax],0xc
    51e8:	48 89 d0             	mov    rax,rdx
    51eb:	c3                   	ret
    51ec:	0f 1f 40 00          	nop    DWORD PTR [rax+0x0]
    51f0:	8d 4e f8             	lea    ecx,[rsi-0x8]
    51f3:	48 8d 7a 08          	lea    rdi,[rdx+0x8]
    51f7:	48 c7 44 0a f8 00 00 	mov    QWORD PTR [rdx+rcx*1-0x8],0x0
    51fe:	00 00 
    5200:	48 83 e7 f8          	and    rdi,0xfffffffffffffff8
    5204:	48 89 d1             	mov    rcx,rdx
    5207:	48 29 f9             	sub    rcx,rdi
    520a:	8d 4c 0e f8          	lea    ecx,[rsi+rcx*1-0x8]
    520e:	c1 e9 03             	shr    ecx,0x3
    5211:	f3 48 ab             	rep stos QWORD PTR [rdi],rax
    5214:	eb 8f                	jmp    51a5 <__libc_calloc+0xd5>
    5216:	66 2e 0f 1f 84 00 00 	cs nop WORD PTR [rax+rax*1+0x0]
    521d:	00 00 00 
    5220:	48 8b 15 00 00 00 00 	mov    rdx,QWORD PTR [rip+0x0]        # 5227 <__libc_calloc+0x157>
    5227:	64 48 8b 0a          	mov    rcx,QWORD PTR fs:[rdx]
    522b:	48 0f bd d6          	bsr    rdx,rsi
    522f:	44 8d 42 36          	lea    r8d,[rdx+0x36]
    5233:	49 8d 50 14          	lea    rdx,[r8+0x14]
    5237:	48 8b 3c d1          	mov    rdi,QWORD PTR [rcx+rdx*8]
    523b:	48 85 ff             	test   rdi,rdi
    523e:	0f 84 72 ff ff ff    	je     51b6 <__libc_calloc+0xe6>
    5244:	4c 8d 0c d1          	lea    r9,[rcx+rdx*8]
    5248:	45 31 d2             	xor    r10d,r10d
    524b:	48 8b 57 f8          	mov    rdx,QWORD PTR [rdi-0x8]
    524f:	48 83 e2 f8          	and    rdx,0xfffffffffffffff8
    5253:	48 39 f2             	cmp    rdx,rsi
    5256:	72 66                	jb     52be <__libc_calloc+0x1ee>
    5258:	48 39 d6             	cmp    rsi,rdx
    525b:	0f 85 55 ff ff ff    	jne    51b6 <__libc_calloc+0xe6>
    5261:	49 8b 39             	mov    rdi,QWORD PTR [r9]
    5264:	45 84 d2             	test   r10b,r10b
    5267:	75 47                	jne    52b0 <__libc_calloc+0x1e0>
    5269:	40 f6 c7 0f          	test   dil,0xf
    526d:	75 31                	jne    52a0 <__libc_calloc+0x1d0>
    526f:	48 8b 07             	mov    rax,QWORD PTR [rdi]
    5272:	48 33 01             	xor    rax,QWORD PTR [rcx]
    5275:	49 89 01             	mov    QWORD PTR [r9],rax
    5278:	48 8b 57 f8          	mov    rdx,QWORD PTR [rdi-0x8]
    527c:	31 f6                	xor    esi,esi
    527e:	66 42 83 44 41 08 01 	add    WORD PTR [rcx+r8*2+0x8],0x1
    5285:	48 c7 47 08 00 00 00 	mov    QWORD PTR [rdi+0x8],0x0
    528c:	00 
    528d:	48 83 e2 f8          	and    rdx,0xfffffffffffffff8
    5291:	48 83 ea 08          	sub    rdx,0x8
    5295:	e9 00 00 00 00       	jmp    529a <__libc_calloc+0x1ca>
    529a:	66 0f 1f 44 00 00    	nop    WORD PTR [rax+rax*1+0x0]
    52a0:	48 83 ec 08          	sub    rsp,0x8
    52a4:	48 8d 3d 00 00 00 00 	lea    rdi,[rip+0x0]        # 52ab <__libc_calloc+0x1db>
    52ab:	e8 70 af ff ff       	call   220 <malloc_printerr>
    52b0:	48 33 39             	xor    rdi,QWORD PTR [rcx]
    52b3:	40 f6 c7 0f          	test   dil,0xf
    52b7:	75 e7                	jne    52a0 <__libc_calloc+0x1d0>
    52b9:	48 8b 07             	mov    rax,QWORD PTR [rdi]
    52bc:	eb b7                	jmp    5275 <__libc_calloc+0x1a5>
    52be:	4c 8b 1f             	mov    r11,QWORD PTR [rdi]
    52c1:	48 8b 11             	mov    rdx,QWORD PTR [rcx]
    52c4:	49 89 f9             	mov    r9,rdi
    52c7:	41 ba 01 00 00 00    	mov    r10d,0x1
    52cd:	4c 89 df             	mov    rdi,r11
    52d0:	48 31 d7             	xor    rdi,rdx
    52d3:	49 39 d3             	cmp    r11,rdx
    52d6:	0f 85 6f ff ff ff    	jne    524b <__libc_calloc+0x17b>
    52dc:	e9 d5 fe ff ff       	jmp    51b6 <__libc_calloc+0xe6>
    52e1:	0f 1f 40 00          	nop    DWORD PTR [rax+0x0]
    52e5:	66 66 2e 0f 1f 84 00 	data16 cs nop WORD PTR [rax+rax*1+0x0]
    52ec:	00 00 00 00 

--- c3_tail_plain <__libc_calloc> ---
    50a0:	f3 0f 1e fa          	endbr64
    50a4:	48 89 f8             	mov    rax,rdi
    50a7:	48 f7 e6             	mul    rsi
    50aa:	0f 80 f8 00 00 00    	jo     51a8 <__libc_calloc+0x108>
    50b0:	0f 90 c1             	seto   cl
    50b3:	48 85 c0             	test   rax,rax
    50b6:	0f 88 ca 00 00 00    	js     5186 <__libc_calloc+0xe6>
    50bc:	48 8d 50 17          	lea    rdx,[rax+0x17]
    50c0:	48 8b 3d 00 00 00 00 	mov    rdi,QWORD PTR [rip+0x0]        # 50c7 <__libc_calloc+0x27>
    50c7:	48 83 fa 1f          	cmp    rdx,0x1f
    50cb:	0f 86 af 00 00 00    	jbe    5180 <__libc_calloc+0xe0>
    50d1:	48 89 d6             	mov    rsi,rdx
    50d4:	48 83 e6 f0          	and    rsi,0xfffffffffffffff0
    50d8:	48 39 fe             	cmp    rsi,rdi
    50db:	0f 83 a5 00 00 00    	jae    5186 <__libc_calloc+0xe6>
    50e1:	48 89 f2             	mov    rdx,rsi
    50e4:	48 c1 ea 04          	shr    rdx,0x4
    50e8:	48 8d 4a fe          	lea    rcx,[rdx-0x2]
    50ec:	48 83 f9 3f          	cmp    rcx,0x3f
    50f0:	0f 87 fa 00 00 00    	ja     51f0 <__libc_calloc+0x150>
    50f6:	4c 8d 04 d5 88 00 00 	lea    r8,[rdx*8+0x88]
    50fd:	00 
    50fe:	48 8b 15 00 00 00 00 	mov    rdx,QWORD PTR [rip+0x0]        # 5105 <__libc_calloc+0x65>
    5105:	4c 8d 49 12          	lea    r9,[rcx+0x12]
    5109:	64 48 8b 3a          	mov    rdi,QWORD PTR fs:[rdx]
    510d:	4a 8b 54 cf 08       	mov    rdx,QWORD PTR [rdi+r9*8+0x8]
    5112:	49 01 f8             	add    r8,rdi
    5115:	4c 39 c2             	cmp    rdx,r8
    5118:	74 6c                	je     5186 <__libc_calloc+0xe6>
    511a:	48 89 d0             	mov    rax,rdx
    511d:	83 e0 0f             	and    eax,0xf
    5120:	0f 85 52 01 00 00    	jne    5278 <__libc_calloc+0x1d8>
    5126:	4c 8b 02             	mov    r8,QWORD PTR [rdx]
    5129:	4c 33 87 f8 02 00 00 	xor    r8,QWORD PTR [rdi+0x2f8]
    5130:	4e 89 44 cf 08       	mov    QWORD PTR [rdi+r9*8+0x8],r8
    5135:	66 83 04 4f 01       	add    WORD PTR [rdi+rcx*2],0x1
    513a:	48 89 f7             	mov    rdi,rsi
    513d:	48 c1 ef 03          	shr    rdi,0x3
    5141:	48 c7 42 08 00 00 00 	mov    QWORD PTR [rdx+0x8],0x0
    5148:	00 
    5149:	48 8d 4f ff          	lea    rcx,[rdi-0x1]
    514d:	48 c7 02 00 00 00 00 	mov    QWORD PTR [rdx],0x0
    5154:	48 83 f9 09          	cmp    rcx,0x9
    5158:	77 66                	ja     51c0 <__libc_calloc+0x120>
    515a:	66 0f ef c0          	pxor   xmm0,xmm0
    515e:	48 c7 42 10 00 00 00 	mov    QWORD PTR [rdx+0x10],0x0
    5165:	00 
    5166:	0f 11 44 fa e8       	movups XMMWORD PTR [rdx+rdi*8-0x18],xmm0
    516b:	48 83 f9 05          	cmp    rcx,0x5
    516f:	76 09                	jbe    517a <__libc_calloc+0xda>
    5171:	0f 11 42 18          	movups XMMWORD PTR [rdx+0x18],xmm0
    5175:	0f 11 44 32 d8       	movups XMMWORD PTR [rdx+rsi*1-0x28],xmm0
    517a:	48 89 d0             	mov    rax,rdx
    517d:	c3                   	ret
    517e:	66 90                	xchg   ax,ax
    5180:	48 83 ff 20          	cmp    rdi,0x20
    5184:	77 0a                	ja     5190 <__libc_calloc+0xf0>
    5186:	48 89 c7             	mov    rdi,rax
    5189:	e9 72 e3 ff ff       	jmp    3500 <__libc_calloc2>
    518e:	66 90                	xchg   ax,ax
    5190:	0f b6 c9             	movzx  ecx,cl
    5193:	41 b8 98 00 00 00    	mov    r8d,0x98
    5199:	be 20 00 00 00       	mov    esi,0x20
    519e:	e9 5b ff ff ff       	jmp    50fe <__libc_calloc+0x5e>
    51a3:	0f 1f 44 00 00       	nop    DWORD PTR [rax+rax*1+0x0]
    51a8:	48 8b 05 00 00 00 00 	mov    rax,QWORD PTR [rip+0x0]        # 51af <__libc_calloc+0x10f>
    51af:	31 d2                	xor    edx,edx
    51b1:	64 c7 00 0c 00 00 00 	mov    DWORD PTR fs:[rax],0xc
    51b8:	48 89 d0             	mov    rax,rdx
    51bb:	c3                   	ret
    51bc:	0f 1f 40 00          	nop    DWORD PTR [rax+0x0]
    51c0:	8d 4e f8             	lea    ecx,[rsi-0x8]
    51c3:	48 8d 7a 08          	lea    rdi,[rdx+0x8]
    51c7:	48 c7 44 0a f8 00 00 	mov    QWORD PTR [rdx+rcx*1-0x8],0x0
    51ce:	00 00 
    51d0:	48 83 e7 f8          	and    rdi,0xfffffffffffffff8
    51d4:	48 89 d1             	mov    rcx,rdx
    51d7:	48 29 f9             	sub    rcx,rdi
    51da:	8d 4c 0e f8          	lea    ecx,[rsi+rcx*1-0x8]
    51de:	c1 e9 03             	shr    ecx,0x3
    51e1:	f3 48 ab             	rep stos QWORD PTR [rdi],rax
    51e4:	eb 94                	jmp    517a <__libc_calloc+0xda>
    51e6:	66 2e 0f 1f 84 00 00 	cs nop WORD PTR [rax+rax*1+0x0]
    51ed:	00 00 00 
    51f0:	48 8b 15 00 00 00 00 	mov    rdx,QWORD PTR [rip+0x0]        # 51f7 <__libc_calloc+0x157>
    51f7:	64 48 8b 0a          	mov    rcx,QWORD PTR fs:[rdx]
    51fb:	48 0f bd d6          	bsr    rdx,rsi
    51ff:	44 8d 42 36          	lea    r8d,[rdx+0x36]
    5203:	4a 8b bc c1 98 00 00 	mov    rdi,QWORD PTR [rcx+r8*8+0x98]
    520a:	00 
    520b:	48 85 ff             	test   rdi,rdi
    520e:	0f 84 72 ff ff ff    	je     5186 <__libc_calloc+0xe6>
    5214:	4e 8d 8c c1 98 00 00 	lea    r9,[rcx+r8*8+0x98]
    521b:	00 
    521c:	45 31 d2             	xor    r10d,r10d
    521f:	48 8b 57 f8          	mov    rdx,QWORD PTR [rdi-0x8]
    5223:	48 83 e2 f8          	and    rdx,0xfffffffffffffff8
    5227:	48 39 f2             	cmp    rdx,rsi
    522a:	72 76                	jb     52a2 <__libc_calloc+0x202>
    522c:	48 39 d6             	cmp    rsi,rdx
    522f:	0f 85 51 ff ff ff    	jne    5186 <__libc_calloc+0xe6>
    5235:	49 8b 39             	mov    rdi,QWORD PTR [r9]
    5238:	45 84 d2             	test   r10b,r10b
    523b:	75 53                	jne    5290 <__libc_calloc+0x1f0>
    523d:	40 f6 c7 0f          	test   dil,0xf
    5241:	75 35                	jne    5278 <__libc_calloc+0x1d8>
    5243:	48 8b 07             	mov    rax,QWORD PTR [rdi]
    5246:	48 33 81 f8 02 00 00 	xor    rax,QWORD PTR [rcx+0x2f8]
    524d:	49 89 01             	mov    QWORD PTR [r9],rax
    5250:	48 8b 57 f8          	mov    rdx,QWORD PTR [rdi-0x8]
    5254:	31 f6                	xor    esi,esi
    5256:	66 42 83 04 41 01    	add    WORD PTR [rcx+r8*2],0x1
    525c:	48 c7 47 08 00 00 00 	mov    QWORD PTR [rdi+0x8],0x0
    5263:	00 
    5264:	48 83 e2 f8          	and    rdx,0xfffffffffffffff8
    5268:	48 83 ea 08          	sub    rdx,0x8
    526c:	e9 00 00 00 00       	jmp    5271 <__libc_calloc+0x1d1>
    5271:	0f 1f 80 00 00 00 00 	nop    DWORD PTR [rax+0x0]
    5278:	48 83 ec 08          	sub    rsp,0x8
    527c:	48 8d 3d 00 00 00 00 	lea    rdi,[rip+0x0]        # 5283 <__libc_calloc+0x1e3>
    5283:	e8 98 af ff ff       	call   220 <malloc_printerr>
    5288:	0f 1f 84 00 00 00 00 	nop    DWORD PTR [rax+rax*1+0x0]
    528f:	00 
    5290:	48 33 b9 f8 02 00 00 	xor    rdi,QWORD PTR [rcx+0x2f8]
    5297:	40 f6 c7 0f          	test   dil,0xf
    529b:	75 db                	jne    5278 <__libc_calloc+0x1d8>
    529d:	48 8b 07             	mov    rax,QWORD PTR [rdi]
    52a0:	eb ab                	jmp    524d <__libc_calloc+0x1ad>
    52a2:	4c 8b 1f             	mov    r11,QWORD PTR [rdi]
    52a5:	48 8b 91 f8 02 00 00 	mov    rdx,QWORD PTR [rcx+0x2f8]
    52ac:	49 89 f9             	mov    r9,rdi
    52af:	41 ba 01 00 00 00    	mov    r10d,0x1
    52b5:	4c 89 df             	mov    rdi,r11
    52b8:	48 31 d7             	xor    rdi,rdx
    52bb:	49 39 d3             	cmp    r11,rdx
    52be:	0f 85 5b ff ff ff    	jne    521f <__libc_calloc+0x17f>
    52c4:	e9 bd fe ff ff       	jmp    5186 <__libc_calloc+0xe6>
    52c9:	0f 1f 80 00 00 00 00 	nop    DWORD PTR [rax+0x0]

--- c5_tls_plain <__libc_calloc> ---
    50b0:	f3 0f 1e fa          	endbr64
    50b4:	48 89 f8             	mov    rax,rdi
    50b7:	48 f7 e6             	mul    rsi
    50ba:	0f 80 08 01 00 00    	jo     51c8 <__libc_calloc+0x118>
    50c0:	0f 90 c1             	seto   cl
    50c3:	48 85 c0             	test   rax,rax
    50c6:	0f 88 d2 00 00 00    	js     519e <__libc_calloc+0xee>
    50cc:	48 8d 50 17          	lea    rdx,[rax+0x17]
    50d0:	48 8b 3d 00 00 00 00 	mov    rdi,QWORD PTR [rip+0x0]        # 50d7 <__libc_calloc+0x27>
    50d7:	48 83 fa 1f          	cmp    rdx,0x1f
    50db:	0f 86 b7 00 00 00    	jbe    5198 <__libc_calloc+0xe8>
    50e1:	48 89 d6             	mov    rsi,rdx
    50e4:	48 83 e6 f0          	and    rsi,0xfffffffffffffff0
    50e8:	48 39 fe             	cmp    rsi,rdi
    50eb:	0f 83 ad 00 00 00    	jae    519e <__libc_calloc+0xee>
    50f1:	48 89 f2             	mov    rdx,rsi
    50f4:	48 c1 ea 04          	shr    rdx,0x4
    50f8:	48 8d 4a fe          	lea    rcx,[rdx-0x2]
    50fc:	48 83 f9 3f          	cmp    rcx,0x3f
    5100:	0f 87 0a 01 00 00    	ja     5210 <__libc_calloc+0x160>
    5106:	4c 8d 04 d5 88 00 00 	lea    r8,[rdx*8+0x88]
    510d:	00 
    510e:	48 8b 15 00 00 00 00 	mov    rdx,QWORD PTR [rip+0x0]        # 5115 <__libc_calloc+0x65>
    5115:	4c 8d 49 12          	lea    r9,[rcx+0x12]
    5119:	64 48 8b 3a          	mov    rdi,QWORD PTR fs:[rdx]
    511d:	4a 8b 54 cf 08       	mov    rdx,QWORD PTR [rdi+r9*8+0x8]
    5122:	49 01 f8             	add    r8,rdi
    5125:	4c 39 c2             	cmp    rdx,r8
    5128:	74 74                	je     519e <__libc_calloc+0xee>
    512a:	48 89 d0             	mov    rax,rdx
    512d:	83 e0 0f             	and    eax,0xf
    5130:	0f 85 62 01 00 00    	jne    5298 <__libc_calloc+0x1e8>
    5136:	4c 8b 15 00 00 00 00 	mov    r10,QWORD PTR [rip+0x0]        # 513d <__libc_calloc+0x8d>
    513d:	4c 8b 02             	mov    r8,QWORD PTR [rdx]
    5140:	64 4d 33 02          	xor    r8,QWORD PTR fs:[r10]
    5144:	4e 89 44 cf 08       	mov    QWORD PTR [rdi+r9*8+0x8],r8
    5149:	66 83 04 4f 01       	add    WORD PTR [rdi+rcx*2],0x1
    514e:	48 89 f7             	mov    rdi,rsi
    5151:	48 c1 ef 03          	shr    rdi,0x3
    5155:	48 c7 42 08 00 00 00 	mov    QWORD PTR [rdx+0x8],0x0
    515c:	00 
    515d:	48 8d 4f ff          	lea    rcx,[rdi-0x1]
    5161:	48 c7 02 00 00 00 00 	mov    QWORD PTR [rdx],0x0
    5168:	48 83 f9 09          	cmp    rcx,0x9
    516c:	77 72                	ja     51e0 <__libc_calloc+0x130>
    516e:	66 0f ef c0          	pxor   xmm0,xmm0
    5172:	48 c7 42 10 00 00 00 	mov    QWORD PTR [rdx+0x10],0x0
    5179:	00 
    517a:	0f 11 44 fa e8       	movups XMMWORD PTR [rdx+rdi*8-0x18],xmm0
    517f:	48 83 f9 05          	cmp    rcx,0x5
    5183:	76 09                	jbe    518e <__libc_calloc+0xde>
    5185:	0f 11 42 18          	movups XMMWORD PTR [rdx+0x18],xmm0
    5189:	0f 11 44 32 d8       	movups XMMWORD PTR [rdx+rsi*1-0x28],xmm0
    518e:	48 89 d0             	mov    rax,rdx
    5191:	c3                   	ret
    5192:	66 0f 1f 44 00 00    	nop    WORD PTR [rax+rax*1+0x0]
    5198:	48 83 ff 20          	cmp    rdi,0x20
    519c:	77 12                	ja     51b0 <__libc_calloc+0x100>
    519e:	48 89 c7             	mov    rdi,rax
    51a1:	e9 5a e3 ff ff       	jmp    3500 <__libc_calloc2>
    51a6:	66 2e 0f 1f 84 00 00 	cs nop WORD PTR [rax+rax*1+0x0]
    51ad:	00 00 00 
    51b0:	0f b6 c9             	movzx  ecx,cl
    51b3:	41 b8 98 00 00 00    	mov    r8d,0x98
    51b9:	be 20 00 00 00       	mov    esi,0x20
    51be:	e9 4b ff ff ff       	jmp    510e <__libc_calloc+0x5e>
    51c3:	0f 1f 44 00 00       	nop    DWORD PTR [rax+rax*1+0x0]
    51c8:	48 8b 05 00 00 00 00 	mov    rax,QWORD PTR [rip+0x0]        # 51cf <__libc_calloc+0x11f>
    51cf:	31 d2                	xor    edx,edx
    51d1:	64 c7 00 0c 00 00 00 	mov    DWORD PTR fs:[rax],0xc
    51d8:	48 89 d0             	mov    rax,rdx
    51db:	c3                   	ret
    51dc:	0f 1f 40 00          	nop    DWORD PTR [rax+0x0]
    51e0:	8d 4e f8             	lea    ecx,[rsi-0x8]
    51e3:	48 8d 7a 08          	lea    rdi,[rdx+0x8]
    51e7:	48 c7 44 0a f8 00 00 	mov    QWORD PTR [rdx+rcx*1-0x8],0x0
    51ee:	00 00 
    51f0:	48 83 e7 f8          	and    rdi,0xfffffffffffffff8
    51f4:	48 89 d1             	mov    rcx,rdx
    51f7:	48 29 f9             	sub    rcx,rdi
    51fa:	8d 4c 0e f8          	lea    ecx,[rsi+rcx*1-0x8]
    51fe:	c1 e9 03             	shr    ecx,0x3
    5201:	f3 48 ab             	rep stos QWORD PTR [rdi],rax
    5204:	eb 88                	jmp    518e <__libc_calloc+0xde>
    5206:	66 2e 0f 1f 84 00 00 	cs nop WORD PTR [rax+rax*1+0x0]
    520d:	00 00 00 
    5210:	48 8b 15 00 00 00 00 	mov    rdx,QWORD PTR [rip+0x0]        # 5217 <__libc_calloc+0x167>
    5217:	64 4c 8b 02          	mov    r8,QWORD PTR fs:[rdx]
    521b:	48 0f bd d6          	bsr    rdx,rsi
    521f:	8d 4a 36             	lea    ecx,[rdx+0x36]
    5222:	49 8b bc c8 98 00 00 	mov    rdi,QWORD PTR [r8+rcx*8+0x98]
    5229:	00 
    522a:	48 85 ff             	test   rdi,rdi
    522d:	0f 84 6b ff ff ff    	je     519e <__libc_calloc+0xee>
    5233:	48 8b 15 00 00 00 00 	mov    rdx,QWORD PTR [rip+0x0]        # 523a <__libc_calloc+0x18a>
    523a:	4d 8d 94 c8 98 00 00 	lea    r10,[r8+rcx*8+0x98]
    5241:	00 
    5242:	45 31 db             	xor    r11d,r11d
    5245:	64 4c 8b 0a          	mov    r9,QWORD PTR fs:[rdx]
    5249:	48 8b 57 f8          	mov    rdx,QWORD PTR [rdi-0x8]
    524d:	48 83 e2 f8          	and    rdx,0xfffffffffffffff8
    5251:	48 39 f2             	cmp    rdx,rsi
    5254:	72 68                	jb     52be <__libc_calloc+0x20e>
    5256:	48 39 d6             	cmp    rsi,rdx
    5259:	0f 85 3f ff ff ff    	jne    519e <__libc_calloc+0xee>
    525f:	49 8b 3a             	mov    rdi,QWORD PTR [r10]
    5262:	45 84 db             	test   r11b,r11b
    5265:	75 49                	jne    52b0 <__libc_calloc+0x200>
    5267:	40 f6 c7 0f          	test   dil,0xf
    526b:	75 2b                	jne    5298 <__libc_calloc+0x1e8>
    526d:	4c 33 0f             	xor    r9,QWORD PTR [rdi]
    5270:	4d 89 0a             	mov    QWORD PTR [r10],r9
    5273:	48 8b 57 f8          	mov    rdx,QWORD PTR [rdi-0x8]
    5277:	31 f6                	xor    esi,esi
    5279:	66 41 83 04 48 01    	add    WORD PTR [r8+rcx*2],0x1
    527f:	48 c7 47 08 00 00 00 	mov    QWORD PTR [rdi+0x8],0x0
    5286:	00 
    5287:	48 83 e2 f8          	and    rdx,0xfffffffffffffff8
    528b:	48 83 ea 08          	sub    rdx,0x8
    528f:	e9 00 00 00 00       	jmp    5294 <__libc_calloc+0x1e4>
    5294:	0f 1f 40 00          	nop    DWORD PTR [rax+0x0]
    5298:	48 83 ec 08          	sub    rsp,0x8
    529c:	48 8d 3d 00 00 00 00 	lea    rdi,[rip+0x0]        # 52a3 <__libc_calloc+0x1f3>
    52a3:	e8 78 af ff ff       	call   220 <malloc_printerr>
    52a8:	0f 1f 84 00 00 00 00 	nop    DWORD PTR [rax+rax*1+0x0]
    52af:	00 
    52b0:	4c 31 cf             	xor    rdi,r9
    52b3:	40 f6 c7 0f          	test   dil,0xf
    52b7:	75 df                	jne    5298 <__libc_calloc+0x1e8>
    52b9:	4c 8b 0f             	mov    r9,QWORD PTR [rdi]
    52bc:	eb b2                	jmp    5270 <__libc_calloc+0x1c0>
    52be:	48 8b 17             	mov    rdx,QWORD PTR [rdi]
    52c1:	49 89 fa             	mov    r10,rdi
    52c4:	41 bb 01 00 00 00    	mov    r11d,0x1
    52ca:	48 89 d7             	mov    rdi,rdx
    52cd:	4c 31 cf             	xor    rdi,r9
    52d0:	4c 39 ca             	cmp    rdx,r9
    52d3:	0f 85 70 ff ff ff    	jne    5249 <__libc_calloc+0x199>
    52d9:	e9 c0 fe ff ff       	jmp    519e <__libc_calloc+0xee>
    52de:	66 90                	xchg   ax,ax
