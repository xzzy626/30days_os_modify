# virtual_mem_ver 虚拟地址实现详解

> 本文剖析 `virtual_mem_ver` 如何用 **PAE 三级页表**为内核和每个应用建立虚拟地址空间。
> 所有结论都标注了 `文件:行号`，可逐条对照源码。
> 对比对象是同仓库的 `no_virtual_mem_ver`（纯段式版本）。

---

## 目录

1. [总览：三层虚拟化](#1-总览三层虚拟化)
2. [为什么是 PAE 三级页表](#2-为什么是-pae-三级页表)
3. [页表的数据结构](#3-页表的数据结构)
4. [引导期：静态页表的搭建](#4-引导期静态页表的搭建)
5. [内核的高端地址空间](#5-内核的高端地址空间)
6. [每个任务一张页表](#6-每个任务一张页表)
7. [map_range：三级遍历与按需建表](#7-map_range三级遍历与按需建表)
8. [应用的地址空间布局](#8-应用的地址空间布局)
9. [跨任务访问：窗口缓冲区共享](#9-跨任务访问窗口缓冲区共享)
10. [缺页异常处理](#10-缺页异常处理)
11. [与段式版本的对比](#11-与段式版本的对比)
12. [完整时序：从加电到跑起第一个应用](#12-完整时序从加电到跑起第一个应用)
13. [局限与已知问题](#13-局限与已知问题)
14. [关键代码索引](#14-关键代码索引)

---

## 1. 总览：三层虚拟化

这个版本做了三件事，**每一层都不可或缺**：

| 层次 | 做什么 | 关键位置 |
|---|---|---|
| **① 内核重定位到高端** | 引导期开启 PAE 分页，把物理 0~32MB 映射到虚拟 `0xC0000000` 起，内核从此跑在 `0xC0280000` | `asmhead.S:234-446` |
| **② 每任务独立页表** | 每个任务分配一张 PDPT，复制内核映射项、清空低 3GB → 任务之间互相看不见 | `mtask.c:147-160` |
| **③ 应用地址空间虚拟化** | 应用代码固定映射到 VA `0`、数据/栈/堆固定映射到 VA `0x100000`，物理页由内存管理器任意分配 | `console.c:382,395` + `memory.c:162` |

一句话概括差别：

```
段式版（no_virtual_mem_ver）：
    应用地址 ──[段基址 q]──→ 线性地址 = 物理地址

分页版（virtual_mem_ver）：
    应用地址 ──[段基址 0]──→ 线性地址 ──[三级页表]──→ 物理地址
                              ↑ 每个任务一张表，映射关系各不相同
```

关键突破是：**两个应用可以在同一个虚拟地址（比如 `0x100000`）上，各自拥有完全不同的物理内存**。段式版做不到这一点——它只能靠给每个应用一对不同的段基址来区分。

---

## 2. 为什么是 PAE 三级页表

### 2.1 不开启 PAE 会怎样

x86 的 32 位分页有两种形态：

```
未开 PAE（两级）：
  线性地址 → [页目录 PD: 10 bit][页表 PT: 10 bit][偏移: 12 bit]
             CR3 直接指向 PD（4KB，1024 项）
  页表项 4 字节，物理地址上限 32 位（4GB）

开启 PAE（三级）：
  线性地址 → [PDPT: 2 bit][PD: 9 bit][PT: 9 bit][偏移: 12 bit]
             CR3 指向 PDPT（32 字节，4 项）
  页表项 8 字节，物理地址上限 36 位（64GB），且支持 2MB 大页
```

**这个版本选 PAE 的实际理由**（按代码能看出来的）：

1. **`CR3` 指向 32 字节的 PDPT 而不是 4KB 的 PD** —— 意味着**每个任务只需要 4KB 的一页就能装下整个页表顶层**（`mtask.c:147` 就是 `memman_alloc_4k(memman, 4096)`），切换地址空间的开销极小。两级分页下顶层也是 4KB，这点其实一样，但三级结构让"顶层只有 4 个有效项"这件事变得很直观：`(va >> 30) & 0xf` 一眼就能看出只有 0/1/2/3 四种可能。
2. **页表项 8 字节** —— 代码里到处是 `2 * index` 和 `+4` 的写法（见 §3.3），这是 PAE 最显眼的特征。
3. **支持 2MB 大页**（`PAGE_PS = 1<<7`，`asmhead.S:27`）—— 引导期的恒等映射就是用它一行搞定的（`asmhead.S:271`）。
4. **物理地址可以超过 4GB** —— 显存窗口就靠这个：`mov ebx,[VRAM]` 拿到的物理地址可能是 `0xFD000000` 之类，加上 32MB 的映射范围会顶到 4GB 边缘（`asmhead.S:387-412`）。

### 2.2 为什么不是四级

四级页表（PML4）是 **64 位长模式**才有的，32 位保护模式下的 PAE 最多三级。代码里 `bootpack.h:169` 的函数声明把参数命名成 `pml4_pa`（`map_range(struct MEMMAN* man, unsigned long pml4_pa, ...)`），但实现里明确是三级（`memory.c:167/187/208` 的注释写着 `// pml3` / `// pml2` / `// pml1`）——**这是作者的一处命名笔误**，不影响功能。

---

## 3. 页表的数据结构

### 3.1 三级结构图

```
                    CR3（物理地址，指向 PDPT）
                     │
                     ▼
        ┌────────────────────────────┐
        │  PDPT  页目录指针表          │  32 字节（4 项 × 8B）
        │  必须 4KB 对齐               │
        ├────────────────────────────┤
        │  [0] ─────────────┐        │  ← 覆盖 VA 0x00000000 ~ 0x3FFFFFFF
        │  [1] ──(未用)      │        │     恒等映射放这里（引导期用）
        │  [2] ──(未用)      │        │
        │  [3] ──────────┐   │        │  ← 覆盖 VA 0xC0000000 ~ 0xFFFFFFFF
        └────────────────┼───┼────────┘     内核放这里
                         │   │
                         │   ▼
                         │  ┌──────────────────────────┐
                         │  │  PD  页目录（4KB，512项）  │
                         │  ├──────────────────────────┤
                         │  │ [0]  ──→ PT ──→ 4KB 物理页 │
                         │  │ [1]  ──→ PT ──→ 4KB 物理页 │
                         │  │ ...                      │
                         │  │ [n]  ──→ PT（PS=1 时直接  │
                         │  │          映射 2MB 大页）   │
                         │  └──────────────────────────┘
                         ▼
                        （同理，指向恒等映射的 PD）
```

### 3.2 虚拟地址的位域拆分

```
 31    30 29                    21 20                12 11              0
┌────────┬───────────────────────┬────────────────────┬─────────────────┐
│ PDPT   │       PD 索引          │     PT 索引         │    页内偏移      │
│ 索引    │                       │                    │                 │
│ 2 bit  │       9 bit           │      9 bit         │     12 bit      │
└────────┴───────────────────────┴────────────────────┴─────────────────┘
   0 ~ 3        0 ~ 511               0 ~ 511             0 ~ 4095

代码里的取法：
  PDPT 索引 = (va >> 30) & 0xf      memory.c:170
  PD   索引 = (va >> 21) & 0x1ff    memory.c:189
  PT   索引 = (va >> 12) & 0x1ff    memory.c:210
```

**只有 4 个 PDPT 项**是 PAE 在 32 位下的特点：`2^2 = 4`，所以整个 4GB 虚拟空间被切成 4 个 1GB 的"域"。本实现只用了两个：

```
PDPT[0] → VA 0x00000000 ~ 0x3FFFFFFF   ← 应用（代码在 0，数据在 0x100000）
PDPT[1] → VA 0x40000000 ~ 0x7FFFFFFF   ← 空
PDPT[2] → VA 0x80000000 ~ 0xBFFFFFFF   ← 空
PDPT[3] → VA 0xC0000000 ~ 0xFFFFFFFF   ← 内核
```

### 3.3 页表项格式（8 字节！）

```
 63                                        36 35              12 11      0
┌───────────────────────────────────────────┬──────────────────┬─────────┐
│            保留（本实现恒为 0）              │  物理页基址       │  标志位  │
└───────────────────────────────────────────┴──────────────────┴─────────┘
                                                20 bit（4KB 页）
                                                或 9 bit（2MB 大页）

标志位（低 12 位）：
  bit 0  P    存在（1 = 该表项有效）
  bit 1  R/W  可写
  bit 2  U/S  1 = 用户态（ring 3）可访问，0 = 仅内核
  bit 7  PS   页大小（仅 PDE 有效，1 = 2MB 大页，此时不再走 PT）
```

**因为是 8 字节，而 C 里的 `unsigned long` 是 4 字节**，所以代码里所有表项访问都写成"双字"：

```c
unsigned long* page_va = VA(pml3_pa);
unsigned long entry = *(page_va + 2 * index);        // ← 2*index！第 index 项在 8*index 字节处
*(page_va + 2 * index)     = tmp | 0x3 | us;         // 低 32 位：标志位 + 物理地址低位
*(page_va + 2 * index + 1) = 0;                      // 高 32 位：清零
```

汇编里同理（`asmhead.S`）：

```asm
mov [edi], eax
mov dword [edi+4], 0
```

这个 `+4` / `2*index` 是**判断一段代码是不是 PAE 页表操作的最快特征**。

### 3.4 标志位常量

```asm
PAGE_PRESENT  equ (1 << 0)   ; 0x1
PAGE_WRITE    equ (1 << 1)   ; 0x2
PAGE_USER     equ (1 << 2)   ; 0x4
PAGE_PS       equ (1 << 7)   ; 0x80   ← 2MB 大页
```
（`asmhead.S:24-27`）

内核页表用的是 `PRESENT | WRITE` = `0x3`（**没有 USER 位** → ring 3 访问会缺页）；
应用页表用的是 `0x3 | us`，其中 `us = 0x4`（`console.c:382,395` 传入），即 `0x7`（用户可读写）。

---

## 4. 引导期：静态页表的搭建

### 4.1 物理内存布局（页表区）

引导期不用内存管理器，页表直接放在**写死的物理地址** `0x310000` 起（`asmhead.S:32`）：

```asm
PAGE_TABLE_BASE  equ 0x310000
pdpt         equ (PAGE_TABLE_BASE + 0*PAGE_SIZE)   ; 0x310000
pd_identity  equ (PAGE_TABLE_BASE + 1*PAGE_SIZE)   ; 0x311000
pd_kernel    equ (PAGE_TABLE_BASE + 2*PAGE_SIZE)   ; 0x312000
pt_kernel    equ (PAGE_TABLE_BASE + 3*PAGE_SIZE)   ; 0x313000
```
（`asmhead.S:35-38`）

```
物理地址
0x00000000 ┌────────────────────────┐
           │  恒等映射区（8MB）       │  ← PDPT[0] → pd_identity，2MB 大页 ×4
0x00080000 ├────────────────────────┤
           │                        │
0x00280000 ├────────────────────────┤ ← 内核镜像 bootpack.bin
           │  内核代码 + 数据         │   （链接地址 -Ttext=0xc0280000，
0x00300000 ├────────────────────────┤     物理上落在 0x280000）
           │  内核栈（向下增长）      │  ESP 初值 = 0xC0310000
0x00310000 ├────────────────────────┤ ← PAGE_TABLE_BASE
           │  PDPT        (1 页)     │  0x310000
0x00311000 ├────────────────────────┤
           │  pd_identity (1 页)     │  0x311000
0x00312000 ├────────────────────────┤
           │  pd_kernel   (1 页)     │  0x312000
0x00313000 ├────────────────────────┤
           │  PT_kernel ×16 (64KB)   │  0x313000 ~ 0x323000  映射物理 0~32MB
0x00323000 ├────────────────────────┤
           │  PT_vram   ×16 (64KB)   │  0x323000 ~ 0x333000  映射显存
0x00333000 ├────────────────────────┤
           │  ...                    │
0x003C0000 ├────────────────────────┤ ← MEMMAN_ADDR（VA 0xC03C0000）
0x00400000 ├────────────────────────┤ ← memman 空闲池起点（VA 0xC0400000）
           │  空闲内存                │
0x02000000 └────────────────────────┘ ← 32MB（QEMU -m 32M）
```

> **注意栈的位置**：`asmhead.S:230` 把 `ESP` 设成 `0xC0310000`。这句在**开启分页之前**执行，此时它还是个**物理地址**（3GB 以上，根本不存在）——之所以没崩，是因为从 `setup_paging` 到 `jmp dword 2*8:0xc0280000` 之间**没有任何 push / call / ret**，栈从未被解引用。开启分页之后，`0xC0310000` 才变成合法的虚拟地址，映射到物理 `0x310000`。
>
> 而 `0x310000` 正是页表区起点——栈从它**向下**增长（进入 `0x30Fxxx`），页表在它**向上**（`0x310000~0x333000`），两者不重叠。所以这个初值"看着危险，实际安全"。

### 4.2 清零页表区

```asm
setup_paging:
    mov edi, PAGE_TABLE_BASE
    mov ecx, (4 * PAGE_SIZE) / 4  ; 清 4 页 = 16KB
    xor eax, eax
    cld
    rep stosd
```
（`asmhead.S:234-241`）

清掉 PDPT + pd_identity + pd_kernel + 第一个 PT。后面所有用到的表项都会被填充循环写满，所以这 4 页的清零主要是为了**让 PDPT[1]、PDPT[2] 保持为 0**（VA 0x40000000 和 0x80000000 不被映射）。

### 4.3 建立 PDPT

```asm
mov edi, pdpt

; PDPT[0] → 恒等映射页目录
mov eax, pd_identity
or  eax, PAGE_PRESENT | PAGE_WRITE
mov [edi], eax
mov dword [edi+4], 0

; PDPT[3] → 内核页目录（0xC0000000 >> 30 = 3）
mov eax, pd_kernel
or  eax, PAGE_PRESENT | PAGE_WRITE
mov [edi + 3*8], eax
mov dword [edi + 3*8 + 4], 0
```
（`asmhead.S:246-258`）

```
PDPT @ 0x310000
┌──────────────────────────┐
│ [0] = 0x311003  ─────────┼──→ pd_identity  （恒等映射，仅引导期需要）
│ [1] = 0                  │
│ [2] = 0                  │
│ [3] = 0x312003  ─────────┼──→ pd_kernel    （内核，0xC0000000）
└──────────────────────────┘
```

### 4.4 恒等映射：为什么必须有

```asm
mov edi, pd_identity
mov ebx, 0      ; 物理地址从 0 开始
mov ecx, 4      ; 4 个 2MB 大页 = 8MB
setup_identity_loop:
    mov eax, ebx
    or  eax, PAGE_PRESENT | PAGE_WRITE | PAGE_PS   ; ← PS=1，2MB 大页
    mov [edi], eax
    mov dword [edi+4], 0
    add ebx, 0x200000   ; 下一个 2MB
    add edi, 8
    loop setup_identity_loop
```
（`asmhead.S:263-277`）

这是**分页切换的经典 trampoline 问题**：

```
时刻 T：执行 mov cr0, eax（PG=1）
        │
        ├─ 这一瞬间之后，CPU 取的下一条指令地址要经过页表翻译
        ├─ 此时 EIP 还是"物理地址"（因为 GDT 代码段基址已经改成 0 了）
        │     内核在物理 0x28xxxx，所以 EIP ≈ 0x0028xxxx
        ├─ 所以必须让 VA 0x0028xxxx 映射到 PA 0x0028xxxx
        └─ 这就是恒等映射的作用 —— 它保证"开启分页的那一瞬间，
           我脚下的代码还在原地"
```

> 注释写的是"设置8MB恒等映射"，但代码 `mov ecx, 4` 实际是 **4 × 2MB = 8MB**（注释里"16MB / 2MB = 8个大页"与实际代码不符，注释有误）。8MB 足够覆盖内核（0x280000）和页表区（0x310000）。
>
> 注释还写着"可选的，用于早期调试"——**确实只在引导期需要**。因为每个任务自己的 PDPT 会把 `[0]` 清零（§6），运行期不再有恒等映射，而内核跑在高端 `0xC0280000` 并不需要它。

### 4.5 内核映射：32MB 用 4KB 小页

```asm
; 4.1 先建 16 个 PDE，每个指向一张 PT
mov edi, pd_kernel
mov esi, pt_kernel
mov ecx, 16              ; 16 个 PDE × 2MB = 32MB
setup_pd_entries:
    mov eax, esi
    or  eax, PAGE_PRESENT | PAGE_WRITE
    mov [edi], eax
    mov dword [edi+4], 0
    add esi, PAGE_SIZE   ; 下一张 PT
    add edi, 8
    loop setup_pd_entries

; 5. 填 8192 个 PTE（32MB / 4KB）
mov edi, pt_kernel
mov ebx, 0               ; 物理地址从 0
mov ecx, 8192
fill_kernel_pt:
    mov eax, ebx
    or  eax, PAGE_PRESENT | PAGE_WRITE
    mov [edi], eax
    mov dword [edi+4], 0
    add ebx, PAGE_SIZE
    add edi, 8
    test edi, 0xFFF      ; 跨到下一页表了吗？
    jnz  continue_fill
    cmp  ecx, 1
    je   fill_done
continue_fill:
    loop fill_kernel_pt
```
（`asmhead.S:299-343`，`fill_kernel_pt1` 是同一套逻辑的第二次调用）

映射结果：

```
物理地址                     虚拟地址
0x00000000 ─┐              ┌─ 0xC0000000
            │  4KB 小页     │
0x00100000 ─┤  一一对应     ├─ 0xC0100000   ← ADR_DISKIMG
            │  (恒等偏移)   │
0x00280000 ─┤              ├─ 0xC0280000   ← 内核
            │              │
0x02000000 ─┘              └─ 0xC2000000   ← 32MB 处
```

`test edi, 0xFFF` 这个技巧值得一记：`edi` 每次 `+8`，而一张页表正好 4096 字节 = 512 项，所以 `edi` 每 512 次迭代就重新 4KB 对齐一次——用一条位测试就能判断"该换下一张页表了"。

### 4.6 显存窗口

```asm
fill_done:
    mov edi, pd_kernel
    add edi, 0x80        ; ← PDE 索引 16（0x80 / 8 = 16）
                         ;   对应 VA 0xC0000000 + 16*2MB = 0xC2000000

    mov esi, pt_kernel
    add esi, 0x10000     ; ← 跳过前面 16 张 PT（16 × 4096 = 0x10000）
    mov ecx, 16
    ... 建 16 个 PDE 指向这 16 张新 PT ...

    mov ebx, [VRAM]      ; ← 显存的**物理**基址（VBE 提供）
    mov edi, pt_kernel
    add edi, 0x10000
    mov ecx, 8192
fill_kernel_pt1:
    ... 同样的填表循环 ...
```
（`asmhead.S:346-412`）

```
显存物理基址（VBE 给的，如 0xFD000000）
        │  32MB 用 4KB 小页映射
        ▼
VA 0xC2000000 ~ 0xC4000000
```

为什么要单独开一个窗口？因为内核需要用一个**虚拟地址**去访问显存，而显存物理地址往往在 3GB 以上、不在"物理 0~32MB → 0xC0000000"这个映射范围内。开完窗口后，`asmhead.S:419` 把这句写回 bootinfo：

```asm
mov dword [VRAM],0xc2000000
```

于是 C 代码里 `binfo->vram` 拿到的是**虚拟地址** `0xC2000000`，后续所有画图操作都通过它。

> ⚠️ `[VRAM]` 这个字段在引导期被**当作物理地址**用（`mov ebx,[VRAM]` 建映射），之后又被**当作虚拟地址**用（写回 `0xC2000000`）。VBE 成功路径下这是自洽的（`asmhead.S:96` 存的是 VBE 给的物理基址）。
> 但 VGA 回退路径 `scrn320` 里写的是 `mov dword [VRAM],0xc00a0000`（`asmhead.S:110`）——那是"物理 0xA0000 的高端虚拟地址"，**与 VBE 路径的约定不一致**。如果 VBE 失败走了这条路径，显存窗口会映射到错误的地方。QEMU `-vga std` 下 VBE 正常，所以这条路径不会被触发。

### 4.7 开启分页

```asm
enable_paging:
    mov     dword [VRAM],0xc2000000

    ; 1. 启用 PAE
    mov eax, cr4
    or  eax, (1 << 5)     ; CR4.PAE = 1
    mov cr4, eax

    ; 2. 加载 CR3（PDPT 的物理地址）
    mov eax, PAGE_TABLE_BASE
    mov cr3, eax

    ; 3. 启用分页
    mov eax, cr0
    or  eax, (1 << 31)    ; CR0.PG = 1
    mov cr0, eax

    ; 4. 刷新 TLB
    mov eax, cr3
    mov cr3, eax
```
（`asmhead.S:418-437`）

**顺序不能乱**：

```
CR4.PAE = 1     ← 必须先开 PAE，否则 CR3 被解释成两级页表的 PD 指针
     ↓
CR3 = 0x310000  ← 装载 PDPT 物理地址（CR3 永远是物理地址！）
     ↓
CR0.PG = 1      ← 开分页。此刻起所有地址都过页表
     ↓
重载 CR3        ← x86 没有"刷 TLB"指令，重写 CR3 是标准做法
```

第 4 步在功能上其实是**防御性**的（此时 TLB 里不该有陈旧的表项），但它是 x86 上刷新 TLB 的惯用手法——后面 §9 里跨任务共享窗口缓冲区时还会再用一次。

### 4.8 跳到高端

```asm
jmp_to_bootpack:
    jmp dword 2*8:0xc0280000
```
（`asmhead.S:445-446`）

跳转前的 GDT（`asmhead.S:461-464`）：

```asm
GDT0:
    resb 8                                  ; 空选择子
    dw 0xffff,0x0000,0x9200,0x00cf          ; 可读写段：基址 0，限长 4GB
    dw 0xffff,0x0000,0x9b00,0x00cf          ; 可执行段：基址 0，限长 4GB  ← 基址变了！
```

对照段式版本（`no_virtual_mem_ver/zhuang/asmhead.S:215`）：

```
段式版： dw 0xffff,0x0000,0x9a28,0x0047   ← 基址 0x280000，限长 512KB
分页版： dw 0xffff,0x0000,0x9b00,0x00cf   ← 基址 0，      限长 4GB
```

**这是分页版和段式版最本质的差别**：代码段基址从 `0x280000` 变成 `0`，限长从 512KB 变成 4GB。段机制被"架空"成一个平坦的 4GB 空间，**地址翻译完全交给页表**。

这一改动带来一个直接好处：段式版里那些 `- 0x280000` 的修正全部消失了。

```
段式版需要（因为 C 函数指针是 0x28xxxx，而段内偏移要从 0 算）：
    dsctbl.c:54    offset = offset - 0x280000;   // IDT 门偏移
    bootpack.c:224 task->tss.eip -= 0x280000;    // 强制结束应用
    bootpack.c:301 同上
    bootpack.c:377 同上
    mtask.c:108    idle->tss.eip -= 0x280000;    // idle 任务入口

分页版：全部删除/注释
    mtask.c:108    //idle->tss.eip = idle->tss.eip - 0x280000;   ← 注释掉了
    bootpack.h:104 #define ADR_BOTPAK 0x00000000 //代码段基址为0
    bootpack.h:106 #define LIMIT_BOTPAK 0xffffffff //4G代码段
```

---

## 5. 内核的高端地址空间

### 5.1 VA / PA 宏

```c
#define PAGE_SIZE   4096
#define PAGE_OFFSET 0xc0000000
#define VA(x) ((void*)((unsigned long)(x) + PAGE_OFFSET))
#define PA(x) ((unsigned long)(x) - PAGE_OFFSET)
```
（`bootpack.h:146-149`）

这一对宏能成立，**完全依赖 §4.5 建立的"恒等偏移"映射**：物理 `N` 正好映射到虚拟 `0xC0000000 + N`。所以：

- 拿到一个**物理**地址（比如 `memman_alloc_4k` 返回的、或 CR3 里的），用 `VA()` 转成内核能直接解引用的虚拟地址；
- 反过来，需要往页表里写**物理**地址时，用 `PA()` 把虚拟地址转回去。

这是本实现里地址转换的"两条腿"，后面到处都是：

```c
unsigned long* page_va = VA(pml3_pa);          // 页表本身：物理 → 虚拟，才能读写
tmp = PA(tmp);                                 // 页表项里存的是物理地址
task->tss.cr3 = PA(tmp);                       // CR3 必须是物理地址
map_range(memman, task->tss.cr3, 0x0, PA(p), 0x4, num_ptext);  // 目标物理地址
```

### 5.2 内核裸地址全部搬到了高端

改造的痕迹遍布全工程，都是"在原来的地址上加 `0xC0000000`"：

| 位置 | 段式版 | 分页版 | 含义 |
|---|---|---|---|
| `bootpack.h:13` | `ADR_BOOTINFO 0x00000ff0` | `0xc0000ff0` | 引导信息（BIOS 写在物理 0xff0） |
| `bootpack.h:14` | `ADR_DISKIMG 0x00100000` | `0xc0100000` | 磁盘镜像缓存 |
| `bootpack.h:99` | `ADR_IDT 0x0026f800` | `0xc026f800` | IDT |
| `bootpack.h:101` | `ADR_GDT 0x00270000` | `0xc0270000` | GDT |
| `bootpack.h:153` | `MEMMAN_ADDR 0x003c0000` | `0xc03c0000` | 内存管理器结构 |
| `bootpack.c:63,79,125` | `0x0fec / 0x0fe4 / 0x0fe8` | `0xc0000fe*` | 系统变量区 |
| `asmhead.S:110` | `0x000a0000` | `0xc00a0000` | VGA 显存（回退路径） |

还有一处有意思的：`console.c:14`、`graphic.c:111` 之类用 `*((int *) 0xc0000fe8)` 取 nihongo 字体指针——这些"魔法地址"也全都加了高端偏移。

### 5.3 内存探测被改成硬编码

```c
//这里暂时不知道怎么改
//memtotal = memtest(0xc0400000, 0xcfffffff);  //c0400000, 0xcfffffff, 只检查个256M算了。
memtotal = 32 * 1024 * 1024;
memman_init(memman);
memman_free(memman, 0xc0400000, memtotal - 0x00400000);
```
（`bootpack.c:71-76`）

`memtest` 被注释掉了（作者留了句"这里暂时不知道怎么改"），改成硬编码 32MB，与 QEMU 的 `-m 32M` 对应。空闲池从 VA `0xC0400000`（物理 `0x400000`）开始，大小 `32MB - 4MB = 28MB`——前 4MB 留给内核、页表、显存窗口等。

> 这也意味着：**这个版本的物理内存上限被写死在 32MB**。页表只映射了 0~32MB（§4.5），内存管理器也只管 28MB。

---

## 6. 每个任务一张页表

### 6.1 分配与初始化

```c
tmp = memman_alloc_4k(memman, 4096);
*((unsigned int*)(tmp + 3 * 8))     = *((unsigned int*)(0xc0310000 + 3 * 8));
*((unsigned int*)(tmp + 3 * 8 + 4)) = 0;

*((unsigned int*)(tmp + 0 * 8))     = 0;   /* PDPT[0] = 0 */
*((unsigned int*)(tmp + 0 * 8 + 4)) = 0;

*((unsigned int*)(tmp + 1 * 8))     = 0;   /* PDPT[1] = 0 */
*((unsigned int*)(tmp + 1 * 8 + 4)) = 0;

*((unsigned int*)(tmp + 2 * 8))     = 0;   /* PDPT[2] = 0 */
*((unsigned int*)(tmp + 2 * 8 + 4)) = 0;

task->tss.cr3 = PA(tmp);
```
（`mtask.c:147-160`，位于 `task_alloc()` 内）

逐条解读：

| 代码 | 作用 |
|---|---|
| `memman_alloc_4k(memman, 4096)` | 分配一页 4KB 作为新任务的 **PDPT**（顶层只有 32 字节，但必须独占一页且 4KB 对齐） |
| `tmp + 3*8` | PDPT 的第 3 项（8 字节/项） |
| `0xc0310000 + 3*8` | **主 PDPT** 的第 3 项——`0xc0310000` 是物理 `0x310000` 的虚拟地址（§5.1 的 `VA()` 展开） |
| 复制第 3 项 | 把**内核映射**共享给新任务 |
| 清 0/1/2 项 | 新任务的低 3GB **完全空白**，没有恒等映射 |
| `PA(tmp)` | 转成物理地址存进 `tss.cr3` |

```
新建任务的 PDPT
┌──────────────────────────────┐
│ [0] = 0                      │  ← 清空：低 1GB 是应用的（按需 map_range 填）
│ [1] = 0                      │
│ [2] = 0                      │
│ [3] = 0x00312xxx  ───────────┼──→ 与主表相同的内核 PD（0xC0000000）
└──────────────────────────────┘
```

### 6.2 为什么 CR3 必须存物理地址

`task->tss.cr3 = PA(tmp)` —— 因为 **CR3 寄存器里装的永远是物理地址**（页表本身不可能被页表映射，否则就无限递归了）。CPU 在任务切换时会把 TSS 里的 `cr3` 直接装进 CR3 寄存器，所以这里必须存物理地址。

### 6.3 CR3 是怎么被切换的

本 OS 用的是**硬件任务切换**：

```c
farjmp(0, new_task->sel);      /* mtask.c:201, 222 */
```
```asm
farcall:    ; void farcall(int eip, int cs);
    call far [esp+4]
    ret
```
（`naskfunc.S:240-242`）

`far jmp` 到一个 **TSS 选择子**时，CPU 会：
1. 把当前寄存器存进旧 TSS；
2. 从新 TSS 装载所有寄存器，**包括 CR3**；
3. 从新 TSS 的 `eip/cs` 继续执行。

所以**每次任务切换都自动换了页表**，OS 不需要手动写 CR3。这也是为什么 `struct TASK` 里那个 `cr3` 字段位于 `struct TSS32` 内部（`bootpack.h:225`）——它必须是 TSS 的合法成员才能被硬件装载。

### 6.4 每个任务一张 PDPT 的代价

```
每个任务：  1 页（4KB）PDPT
           + 按需分配的 PD（4KB/个，每个覆盖 1GB）
           + 按需分配的 PT（4KB/个，每个覆盖 2MB）

应用加载时（console.c:382,395）至少会分配：
   代码映射：num_ptext 个 PTE → ceil(num_ptext/512) 张 PT + 1 个 PD
   数据映射：num_pdata 个 PTE → ceil(num_pdata/512) 张 PT + 1 个 PD
```
对于小应用（代码几百字节、数据几 KB），大概 4 页（16KB）就够了。

---

## 7. map_range：三级遍历与按需建表

### 7.1 函数签名

```c
void map_range(struct MEMMAN* man, unsigned long pml3_pa, unsigned long from_va,
               unsigned long to_pa, char us, long npage)
```
（`memory.c:162`；`bootpack.h:169` 的声明里参数名写成了 `pml4_pa`，是笔误）

| 参数 | 含义 |
|---|---|
| `man` | 内存管理器——**中间层页表要按需分配，所以需要它** |
| `pml3_pa` | 目标页表顶层（PDPT）的**物理地址**，即 `task->tss.cr3` |
| `from_va` | 起始虚拟地址 |
| `to_pa` | 起始物理地址 |
| `us` | U/S 位（`0x4` = 用户可访问） |
| `npage` | 映射多少页（4KB 为单位） |

语义：**把 `[from_va, from_va + npage*4096)` 逐页映射到 `[to_pa, to_pa + npage*4096)`**。

### 7.2 逐行解读

```c
while (n < npage) {
    // ---- 第一级：PDPT ----
    unsigned long* page_va = VA(pml3_pa);        // 物理 → 虚拟，才能读写
    short index = (from_va >> 30) & 0xf;         // PDPT 索引（2 bit 有效）
    unsigned long entry = *(page_va + 2*index);  // 8 字节表项 → 2*index
    if (!(entry & 0x1)) {                        // P 位为 0 = 表项不存在
        tmp = memman_alloc_4k(man, 4096);        // 分配一张 PD
        ptmp = tmp;
        for (int i = 0; i < 1024; i++) ptmp[i] = 0;   // 清零（1024×4B = 4KB）
        tmp = PA(tmp);                           // 转物理地址
        *(page_va + 2*index)     = tmp | 0x3 | us;    // PRESENT|WRITE|USER
        *(page_va + 2*index + 1) = 0;                 // 高 32 位清零
        entry = *(page_va + 2*index);            // 重新读出（含物理地址）
    }
    // ---- 第二级：PD ----
    page_va = VA(entry & 0xfffff000);            // 掩出物理基址（4KB 对齐）
    index = (from_va >> 21) & 0x1ff;             // PD 索引（9 bit）
    entry = *(page_va + 2*index);
    if (!(entry & 0x1)) {
        ... 同样地分配并清零一张 PT ...
    }
    // ---- 第三级：PT ----
    page_va = VA(entry & 0xfffff000);
    index = (from_va >> 12) & 0x1ff;             // PT 索引（9 bit）
    //if (!((*(page_va + 2*index)) & 0x1))       ← 这个判断被注释掉了
    {
        *(page_va + 2*index)     = (to_pa + PAGE_SIZE * n) | 0x3 | us;
        *(page_va + 2*index + 1) = 0;
    }

    n++;
    from_va += PAGE_SIZE;
}
```

### 7.3 流程图

```
map_range(man, cr3, from_va, to_pa, us, npage)
   │
   │  n = 0
   ▼
┌─────────────────────────────────────────────────────┐
│ ① 取 PDPT 表项                                       │
│    index = (from_va >> 30) & 0xf                     │
│    entry = PDPT[index]                               │
│         │                                            │
│         ├─ P 位 = 0？ ──是──→ memman_alloc_4k 一张 PD │
│         │                      清零 4KB              │
│         │                      写入 PDPT[index]       │
│         │                      = PA | 0x3 | us        │
│         └─ 否 ───────────────────────────────┐        │
├──────────────────────────────────────────────┼───────┤
│ ② 取 PD 表项                                  ▼       │
│    index = (from_va >> 21) & 0x1ff                   │
│    entry = PD[index]                                 │
│         │                                            │
│         ├─ P 位 = 0？ ──是──→ memman_alloc_4k 一张 PT │
│         │                      清零 4KB              │
│         │                      写入 PD[index]         │
│         │                      = PA | 0x3 | us        │
│         └─ 否 ───────────────────────────────┐        │
├──────────────────────────────────────────────┼───────┤
│ ③ 写 PT 表项                                  ▼       │
│    index = (from_va >> 12) & 0x1ff                   │
│    PT[index] = (to_pa + 4096*n) | 0x3 | us           │
├──────────────────────────────────────────────────────┤
│  n++, from_va += 4096                                │
│  n < npage ? ──是──→ 回到 ①                            │
└──────────────────────────────────────────────────────┘
```

### 7.4 三个值得注意的实现细节

**① 中间层"按需分配"**

`map_range` 不只是填叶子表项，它还会在中间层表项缺失时**自动分配** PD / PT。这带来一个很好的性质：调用者只需要说"把这段 VA 映射到那段 PA"，不用关心需要几张中间表。代价是每次映射都可能触发 `memman_alloc_4k`。

**② 清零循环用 1024 次而不是 4096 次**

```c
ptmp = tmp;
for (int i = 0; i < 1024; i++) ptmp[i] = 0;
```
`ptmp` 是 `unsigned long*`（4 字节），所以 1024 次 = 4096 字节 ✓。作者自己加的注释"清零，但不知道有没有用"——**其实非常关键**：不清零的话，PT 里未使用的表项会是垃圾值，其中 P 位可能恰好为 1，导致一些本不该映射的地址被映射到随机物理页。

**③ 叶子表项的写入是无条件的**

```c
//if (!((*(page_va + 2*index)) & 0x1))    ← 被注释掉了
{
    *(page_va + 2*index) = (to_pa + PAGE_SIZE * n) | 0x3 | us;
}
```

这意味着**重复映射同一个 VA 会直接覆盖**。好处是应用可以反复运行（每次重新映射到新分配的物理页）；坏处见 §13.3。

---

## 8. 应用的地址空间布局

### 8.1 cmd_app 里的两次 map_range

```c
p = (char *) memman_alloc_4k(memman, finfo->size);
file_loadfile(finfo->clustno, finfo->size, p, fat, (char *) (ADR_DISKIMG + 0x003e00));

//此处应该建立0到p的映射，页数为finfo->size取整
num_ptext = (finfo->size + 4095) / 4096;
map_range(memman, task->tss.cr3, 0x0, PA(p), 0x4, num_ptext);

if (finfo->size >= 36 && strncmp(p + 4, "zhua", 4) == 0 && *p == 0x00) {
    ...
    q = (char *) memman_alloc_4k(memman, segsiz);
    //task->ds_base = (int) q;
    task->ds_base = 0;
    //此处应该建立0x100000到q的映射，页数为segsiz取整
    num_pdata = (segsiz + 4095) / 4096;
    map_range(memman, task->tss.cr3, 0x100000, PA(q), 0x4, num_pdata);

    //set_segmdesc(task->ldt + 0, finfo->size - 1, (int) p, AR_CODE32_ER + 0x60);
    //set_segmdesc(task->ldt + 1, segsiz - 1,      (int) q, AR_DATA32_RW + 0x60);
    set_segmdesc(task->ldt + 0, 0xffffffff, 0, AR_CODE32_ER + 0x60);
    set_segmdesc(task->ldt + 1, 0xffffffff, 0, AR_DATA32_RW + 0x60);

    for (i = 0; i < datsiz; i++) {
        q[0 + i] = p[dathrb + i];
    }
    start_app(0x20, 0 * 8 + 4, esp, 1 * 8 + 4, &(task->tss.esp0));
```
（`console.c:377-401`）

三处关键改动（对照段式版）：

| | 段式版 | 分页版 |
|---|---|---|
| 代码段描述符 | `set_segmdesc(ldt+0, finfo->size-1, (int)p, ...)` | `set_segmdesc(ldt+0, 0xffffffff, 0, ...)` |
| 数据段描述符 | `set_segmdesc(ldt+1, segsiz-1, (int)q, ...)` | `set_segmdesc(ldt+1, 0xffffffff, 0, ...)` |
| `ds_base` | `(int) q` | `0` |

**段描述符全部平坦化**（基址 0、限长 4GB），原来的"每应用一对 LDT 段"变成占位符——**地址翻译的活儿全交给页表**。同时 `task->ds_base = 0` 意味着 `hrb_api` 里那些 `(char *) ebx + ds_base` 的翻译退化成恒等操作（虚拟地址直接用）。

### 8.2 应用的地址空间

```
每个应用看到的虚拟地址空间（互相隔离）
┌──────────────────────────────┐ 0x00000000
│  代码（.bin 文件映像）          │  ← map_range(VA 0x0, PA p, num_ptext)
│  EIP 从 0x20 开始（跳过 32B 头）│     来自 memman_alloc_4k，物理地址任意
├──────────────────────────────┤ 0x0000xxxx
│         （未映射）             │  ← 访问会触发 #PF（INT 0E）
├──────────────────────────────┤ 0x00100000
│  .data / .rodata / .bss       │  ← map_range(VA 0x100000, PA q, num_pdata)
│  ─────────────────────        │
│  栈（从 _stack_top 向下）      │     ESP 来自文件头 [0x14]
│  ─────────────────────        │
│  堆（api_malloc 从这里切）     │
├──────────────────────────────┤ 0x001xxxxx
│         （未映射）             │
├──────────────────────────────┤ 0xC0000000
│  内核（共享，U/S = 0）         │  ← PDPT[3] 从主表复制
│  ring 3 访问 → #PF            │     应用**无法**读写内核
└──────────────────────────────┘ 0xFFFFFFFF
```

**为什么代码放 `0x0`、数据放 `0x100000`？**

- 代码放 `0` 是为了让 `EIP = 0x20` 这个约定继续成立（`start_app(0x20, ...)` 和 32 字节文件头的关系，和段式版一致）。
- 数据放 `0x100000`（1MB）是为了**和代码分开**：代码区只需要 `num_ptext` 页，数据区从 1MB 开始，中间留出近 1MB 的空隙。这样即使应用代码长大，也不会撞上数据区；而且 `0x100000` 这个数好记、便于调试。
- 另外这也让 `linker.ld:51` 的 `.data 0x100000 : AT(_code_end)` 有了明确含义：**VMA = 应用数据段的虚拟地址**，LMA 仍在文件里代码之后。

> 注意 `esp`（文件头 `0x14` = `_basic_stack_top`）在分页版里是**绝对的虚拟地址**：`linker.ld:81-82` 把 `_basic_stack_top = _stack_top - _data_start` 改成了 `_basic_stack_top = _stack_top`（因为 `.data` 的 VMA 已经是 `0x100000`，符号地址本身就是虚拟地址）。所以 ESP 落在 `0x100000 + 数据大小 + 栈大小` 附近，正好在数据映射区间内。

### 8.3 应用间隔离是怎么实现的

```
任务 A 的页表                     任务 B 的页表
┌──────────────────┐            ┌──────────────────┐
│ [0] → PD → PT    │            │ [0] → PD → PT    │
│   VA 0x000000 → 物理 0x400000  │   VA 0x000000 → 物理 0x800000  │
│   VA 0x100000 → 物理 0x410000  │   VA 0x100000 → 物理 0x810000  │
│ [3] → 内核 PD（共享，U/S=0）    │ [3] → 内核 PD（共享，U/S=0）    │
└──────────────────┘            └──────────────────┘
        ↑                                ↑
      CR3=A 的 PDPT                   CR3=B 的 PDPT
```

同一个虚拟地址 `0x100000` 在两个任务里指向**完全不同的物理页**——这就是地址空间虚拟化的核心。任务 A 无论如何也访问不到任务 B 的内存，因为 A 的页表里根本没有映射到 B 的物理页。

**这是段式版本做不到的**：段式版里应用地址 = 段基址 + 偏移，两个应用的段基址不同但**线性地址空间是同一个**，保护完全依赖段限长。分页版则是在页表层面上做了硬隔离。

---

## 9. 跨任务访问：窗口缓冲区共享

### 9.1 问题

应用的窗口缓冲区（`sht->buf`）是应用自己 `api_malloc` 出来的，位于**应用自己的地址空间**里（VA `0x100000` 附近）。但是：

```c
sheet_refresh(sht, ...)    /* 由主任务（桌面）调用 */
    └─→ sheet_refreshsub(...)
            └─→ 直接读写 sht->buf[...]      ← 问题在这
```

刷新图层时，是**主任务**（`task_main`）在跑，它用的是**自己的 CR3**。而主任务的页表里没有映射应用 A 的缓冲区——直接解引用 `sht->buf` 会触发 #PF。

### 9.2 解决：临时"借"对方的低端映射

```c
struct TASK* task = task_now();
struct TASK* task1;
task1 = sht->task;
if ((int)task1 && (task != task1) && task == task_main && ((int)buf < PAGE_OFFSET))
{
    memcpy(VA(task->tss.cr3), VA(task1->tss.cr3), 24); //复制三级页表前三个表项

    unsigned int cr3;
    __asm__ volatile ("mov %%cr3, %%eax" : "=a" (cr3));   // 读当前 CR3
    // 这里可以对cr3进行修改...
    __asm__ volatile ("mov %%eax, %%cr3" : : "a" (cr3) : "memory");  // 写回 = 刷 TLB
}
```
（`sheet.c:81-96`；`window.c:104-119` 是同样的代码）

条件解读：

| 条件 | 含义 |
|---|---|
| `(int)task1` | 这个图层确实属于某个任务（不是系统图层） |
| `task != task1` | 不是自己画的 |
| `task == task_main` | **只有主任务需要这么做**（应用自己画自己的窗口不需要） |
| `(int)buf < PAGE_OFFSET` | 缓冲区地址在低 3GB → 是应用空间的缓冲区（内核缓冲区不需要借） |

`memcpy(..., 24)` 里的 **24 = 3 项 × 8 字节**，正好是 PDPT 的前 3 项，覆盖 VA `0x00000000 ~ 0xBFFFFFFF`——也就是**把对方的低 3GB 映射临时合并进自己的地址空间**。

```
主任务页表（操作前）              主任务页表（操作后）
┌──────────────────┐            ┌──────────────────┐
│ [0] = 0  （空）   │            │ [0] = 应用A的PD ──┼─→ 现在能访问 A 的缓冲区了
│ [1] = 0          │   ────→    │ [1] = 应用A的PD   │
│ [2] = 0          │            │ [2] = 应用A的PD   │
│ [3] = 内核 PD     │            │ [3] = 内核 PD     │
└──────────────────┘            └──────────────────┘
                                      ↓
                              重载 CR3 → 刷新 TLB
                              （否则新映射不生效）
```

### 9.3 这套做法的代价

1. **主任务的地址空间被"污染"**：一旦合并了某个应用的映射，它就一直在那里（没有还原代码），直到下次合并别的应用时被覆盖。
2. **没有引用计数/同步**：如果两个应用同时在刷窗口，可能互相覆盖对方的映射。
3. **`bootpack.c:295-300` 那处少了刷 TLB**：

```c
if ((int)task1 && (task != task1) && task == task_main)//&& ((int)buf < PAGE_OFFSET))
{
    memcpy(VA(task->tss.cr3), VA(task1->tss.cr3), 24); //复制三级页表前三个表项
}
/* ← 这里没有重载 CR3！ */
```
（`bootpack.c:295-300`）

`sheet.c` / `window.c` 两处都跟着重载了 CR3，`bootpack.c` 这处没有——**新映射可能因为 TLB 里的旧表项而不生效**。这大概是作者调试过程中漏掉的一处。

---

## 10. 缺页异常处理

### 10.1 IDT 门

```c
set_gatedesc(idt + 0x05, (int)asm_inthandler05, 2 * 8, AR_INTGATE32);  /* BOUND */
set_gatedesc(idt + 0x08, (int)asm_inthandler08, 2 * 8, AR_INTGATE32);  /* 双重故障 */
set_gatedesc(idt + 0x0c, (int)asm_inthandler0c, 2 * 8, AR_INTGATE32);  /* 栈异常 */
set_gatedesc(idt + 0x0d, (int)asm_inthandler0d, 2 * 8, AR_INTGATE32);  /* 一般保护 */
set_gatedesc(idt + 0x0e, (int)asm_inthandler0e, 2 * 8, AR_INTGATE32);  /* 缺页 ← 新增 */
```
（`dsctbl.c:27-33`）

段式版只有 `0x0c / 0x0d / 0x20 / 0x21 / 0x2c / 0x40`，分页版**新增了 0x05 / 0x08 / 0x0e** 三个门。

### 10.2 处理函数

```c
int* inthandler0e(int* esp)
{
    struct TASK* task = task_now();
    struct CONSOLE* cons = task->cons;
    char s[30];
    cons_putstr0(cons, "\nINT 0e :\n page Exception.\n");
    sprintf(s, "EIP = %08X\n", esp[11]);
    cons_putstr0(cons, s);
    return &(task->tss.esp0);	/* 異常終了させる */
}
```
（`console.c:712-721`）

汇编入口 `asm_inthandler0e`（`naskfunc.S:245+`）拿到返回值后 `jne end_app` → 走和应用正常退出相同的路径：恢复内核栈、回到 `cmd_app`、应用被"杀掉"。

**注意它做了什么、没做什么**：

```
✅ 打印出错的 EIP，方便调试
✅ 终止应用（不会让整个 OS 崩）
❌ 不分析 CR2（出错地址）
❌ 不检查错误码（是"页不存在"还是"权限不足"？）
❌ 不从磁盘加载缺失的页（没有按需调页）
❌ 不做页面置换（没有 swap）
```

所以这是一个**"捕获并终止"的兜底**，而不是真正的缺页处理。

---

## 11. 与段式版本的对比

| 维度 | `no_virtual_mem_ver` | `virtual_mem_ver` |
|---|---|---|
| **地址翻译** | 纯段式（LDT 每应用一对段） | 段平坦化 + PAE 三级页表 |
| **内核代码段基址** | `0x280000`，限长 512KB | `0`，限长 4GB |
| **内核运行地址** | 物理 `0x280000` | 虚拟 `0xC0280000`（物理 `0x280000`） |
| **`-0x280000` 修正** | 5 处（IDT 门、3 处 EIP、idle） | 全部删除 |
| **应用代码段** | `base = p`（文件映像），限长 = 文件大小 | `base = 0`，限长 4GB，VA 0 映射到 `p` |
| **应用数据段** | `base = q`，限长 = `segsiz` | `base = 0`，限长 4GB，VA `0x100000` 映射到 `q` |
| **`task->ds_base`** | `(int) q`（需要 `+ds_base` 翻译） | `0`（翻译退化为恒等） |
| **应用间隔离** | 靠段限长（同一条线性地址空间） | **靠页表**（各自的 PDPT，物理页不同） |
| **内核保护** | 段限长 | 内核页 U/S = 0，ring 3 访问即缺页 |
| **`linker.ld` 数据段 VMA** | `.data 0x0` | `.data 0x100000` |
| **`_basic_stack_top`** | `_stack_top - _data_start`（段内偏移） | `_stack_top`（绝对虚拟地址） |
| **缺页异常** | 无处理（INT 0E 无门） | INT 0E 打印 EIP + 终止应用 |
| **内存探测** | `memtest()` 动态探测 | 硬编码 32MB |
| **编译优化** | `-Os`（console.c 单独 `-O0`） | 全 `-O0` |
| **镜像内容** | 全部 ~30 个应用 | 只装基础应用 + snake |
| **调试支持** | `run` 带 `-d int,cpu_reset` 日志 | 另有 `db_run:` 目标（`qemu -s -S` 配合 gdb） |

一句话：**段式版是"能跑"，分页版是"跑在有隔离的地址空间上"**。

---

## 12. 完整时序：从加电到跑起第一个应用

```
① BIOS 加载引导扇区
   ipl.S → 读 20 个柱面到 0x8200 → 跳转

② asmhead.S（16 位实模式 → 32 位保护模式）
   ├─ 取 VBE 模式信息，[VRAM] ← 显存**物理**基址
   ├─ 关中断、开 A20、设 GDT
   ├─ 进保护模式
   ├─ 把 bootpack 从 0x8200 搬到 0x280000
   ├─ ESP ← 0xC0310000   （此时还是物理地址，靠"不用栈"混过去）
   │
   ├─ setup_paging:
   │   ├─ 清零 0x310000 起 16KB
   │   ├─ PDPT[0] = pd_identity | 0x3      ← 恒等映射（引导用）
   │   ├─ PDPT[3] = pd_kernel   | 0x3      ← 内核映射
   │   ├─ pd_identity: 4 个 2MB 大页，映射物理 0~8MB
   │   ├─ pd_kernel:   16 个 PDE → 16 张 PT
   │   ├─ 填 8192 个 PTE：物理 0~32MB → VA 0xC0000000~0xC2000000
   │   ├─ pd_kernel[16..31] → 16 张新 PT
   │   ├─ 填 8192 个 PTE：显存物理基址~+32MB → VA 0xC2000000~0xC4000000
   │   │
   │   ├─ CR4.PAE = 1
   │   ├─ CR3 = 0x310000
   │   ├─ CR0.PG  = 1        ← 分页生效！
   │   └─ 重载 CR3（刷 TLB）
   │
   └─ jmp 2*8:0xc0280000     ← 跳到高端内核

③ bootpack.c main()（跑在 VA 0xC0280000）
   ├─ 初始化 GDT/IDT（地址都是 0xC0xxxxxx）
   ├─ memtotal = 32MB（硬编码）
   ├─ memman_free(0xC0400000, 28MB)      ← 空闲池
   ├─ init_palette / shtctl_init(binfo->vram = 0xC2000000)
   ├─ task_init(memman)
   │    └─ task_alloc() → 为 task_main 和 idle 各分配一张 PDPT
   │                       （复制内核项，清空低 3GB）
   ├─ 创建 console 任务 → 打开命令行窗口
   └─ 主循环：处理键盘/鼠标/FIFO

④ 用户在命令行输入应用名 → cmd_app()
   ├─ p = memman_alloc_4k(finfo->size)       ← 分配代码区物理页
   ├─ file_loadfile(...) → p
   ├─ map_range(cr3, VA 0x0, PA(p), us=4, num_ptext)     ← 建代码映射
   ├─ 校验 "zhua" 头
   ├─ q = memman_alloc_4k(segsiz)            ← 分配数据区物理页
   ├─ ds_base = 0
   ├─ map_range(cr3, VA 0x100000, PA(q), us=4, num_pdata) ← 建数据映射
   ├─ LDT 平坦化（base 0，limit 4G）
   ├─ q[0..datsiz) = p[dathrb..)             ← 拷贝初始数据
   └─ start_app(0x20, 4, esp, 12, &tss.esp0)
        └─ 压 SS/ESP/CS/EIP → retf → 跨特权级进入 ring 3
             ├─ CS:EIP = 0x20（平坦段 → 虚拟地址 0x20）
             ├─ SS:ESP = 应用数据段:esp（虚拟地址 0x1xxxxx）
             └─ 页表已就位 → 每条指令都过三级页表翻译

⑤ 应用运行
   ├─ api_xxx() → int 0x40 → hrb_api
   │    └─ 参数里的指针是**虚拟地址**，ds_base = 0 所以直接用
   └─ api_end() → end_app → 恢复内核栈 → 回到 cmd_app
        └─ memman_free_4k(p) / memman_free_4k(q)   ← 物理页回收
```

---

## 13. 局限与已知问题

### 13.1 这不是"完整的虚拟内存"

严格说，它实现的是**地址空间虚拟化**（per-task address space / 隔离），**不是**通常意义上的虚拟内存：

| 虚拟内存的典型特征 | 本实现 |
|---|---|
| 按需调页（demand paging） | ❌ 应用加载时一次性 `map_range` 全部映射 |
| 页面置换 / swap | ❌ 没有 |
| 写时复制（COW） | ❌ 没有 |
| 缺页时从磁盘补页 | ❌ INT 0E 只打印 EIP 然后杀应用 |
| 进程间共享内存 | ⚠️ 只有"窗口缓冲区借用"这种 hack |

所以写文档/简历时，准确说法是**"实现了页式地址空间虚拟化与任务间内存隔离"**。

### 13.2 应用退出后页表项没清理

```c
start_app(0x20, 0 * 8 + 4, esp, 1 * 8 + 4, &(task->tss.esp0));

//清零三级页表前三项，不知道有没有用
/*
unsigned long tmp = task->tss.cr3;
*((unsigned int*)(tmp + 0 * 8)) = 0;
...
*/
```
（`console.c:407-419`，**整段被注释掉了**）

后果：应用退出后，它的 PDPT 里还留着指向**已释放物理页**的映射。因为：

- `map_range` 只在表项不存在时分配中间表，叶子表项是无条件覆盖的（§7.4③）；
- 下次在同一控制台里跑另一个应用时，如果新应用更小，**旧应用遗留的 PT 表项会保留**；
- 由于 LDT 已经是平坦 4GB，应用理论上可以访问那些 VA → 读到已释放的物理页（可能已经是别的应用/内核的数据）。

**这是当前实现的一个真实缺陷**。修法：在 `start_app` 返回后清零 PDPT 的前 3 项（作者已经写好了代码，只是注释着），或者干脆重新分配一张干净的 PDPT。

### 13.3 其他需要注意的点

| # | 问题 | 位置 | 影响 |
|---|---|---|---|
| 1 | 合并 PDPT 后**没刷 TLB** | `bootpack.c:295-300` | 新映射可能不生效（`sheet.c`/`window.c` 都刷了） |
| 2 | VGA 回退路径的 `[VRAM]` 约定不一致 | `asmhead.S:110` | 若 VBE 失败，显存窗口映射到错误位置（QEMU 下不触发） |
| 3 | `map_range` 声明里参数名写成 `pml4_pa` | `bootpack.h:169` | 命名笔误，实现是三级 |
| 4 | 恒等映射注释说 16MB、代码是 8MB | `asmhead.S:267` | 注释有误 |
| 5 | 内存总量硬编码 32MB | `bootpack.c:71-76` | 换 `-m` 参数会不一致 |
| 6 | 内核全 `-O0` 编译 | `zhuang/Makefile:13,17` | 调试期配置，性能非最优 |
| 7 | 镜像只装了部分应用 | 根 `Makefile:95-127` | 明显还在开发调试阶段 |
| 8 | 主任务地址空间被"污染"后不还原 | `sheet.c:86` | 长期运行可能积累错误映射 |
| 9 | 每个任务一张 PDPT + 若干 PD/PT | `mtask.c:147` | 页表本身也吃内存（小应用约 16KB） |

### 13.4 版本关系（推断，未验证）

多处证据指向 `virtual_mem_ver` 是**先行开发版**，`no_virtual_mem_ver` 是**拆分出来的回退版**：

- `no_virtual_mem_ver/zhuang/新建文本文档.txt` 里存着 virtual 版的 CR3 页表复制代码片段；
- `no_virtual_mem_ver/apilib/api008.S` 的文件头偏移还是原书的（未随自己的新头部适配），而 `virtual_mem_ver` 的是对的；
- `no_virtual_mem_ver` 的 `winhelo3` 把 `MEMORY_SIZE` 从 `40k` 改成了 `1024`（与它的 api008 缺陷叠加）；
- `virtual_mem_ver` 带 `db_run:`（gdb 调试）目标、全 `-O0`。

---

## 14. 关键代码索引

| 功能 | 文件:行号 |
|---|---|
| **分页常量** | `zhuang/asmhead.S:24-38` |
| 清零页表区 | `zhuang/asmhead.S:234-241` |
| 建 PDPT | `zhuang/asmhead.S:246-258` |
| 恒等映射（2MB 大页） | `zhuang/asmhead.S:263-277` |
| 内核 PDE | `zhuang/asmhead.S:299-311` |
| 内核 PTE（32MB / 4KB 页） | `zhuang/asmhead.S:320-343` |
| 显存窗口 | `zhuang/asmhead.S:346-412` |
| 开启分页（CR4/CR3/CR0） | `zhuang/asmhead.S:418-437` |
| 跳转高端 | `zhuang/asmhead.S:445-446` |
| GDT 平坦化 | `zhuang/asmhead.S:461-464` |
| **VA/PA 宏** | `zhuang/bootpack.h:146-149` |
| 高端地址定义 | `zhuang/bootpack.h:13,14,99,101,153` |
| `ADR_BOTPAK`/`LIMIT_BOTPAK` | `zhuang/bootpack.h:104,106` |
| **每任务 PDPT** | `zhuang/mtask.c:147-160` |
| **`map_range`** | `zhuang/memory.c:162-220` |
| 任务切换（farjmp） | `zhuang/mtask.c:201,222` |
| **应用映射 + 段平坦化** | `zhuang/console.c:377-401` |
| 应用退出清理（被注释） | `zhuang/console.c:407-419` |
| **跨任务窗口共享** | `zhuang/sheet.c:81-96`、`window.c:104-119`、`bootpack.c:295-300` |
| **缺页处理** | `zhuang/console.c:712-721`、`naskfunc.S:245+` |
| IDT 门（05/08/0E） | `zhuang/dsctbl.c:27-33` |
| 内存总量硬编码 | `zhuang/bootpack.c:71-76` |
| 内核链接地址 | `zhuang/Makefile:71` |
| **应用 linker script** | `linker.ld:51,81-82` |
| **应用文件头读取** | `apilib/api008.S` / `api009.S` / `api010.S` |

---

## 附：一页速查

```
虚拟地址的拆分（PAE 三级）
    [31:30] PDPT  →  [29:21] PD  →  [20:12] PT  →  [11:0] 偏移

页表项 8 字节 → 代码里到处是 2*index / +4

本实现的虚拟地址地图
    0x00000000  应用代码（私有）
    0x00100000  应用数据/栈/堆（私有）
    0xC0000000  内核（共享，U/S=0，ring3 不可访问）
    0xC2000000  显存窗口（内核用）

三个关键宏
    VA(x) = x + 0xC0000000
    PA(x) = x - 0xC0000000
    物理 N ↔ 虚拟 0xC0000000 + N（恒等偏移，由 asmhead 建立）

四步开启分页
    CR4.PAE=1 → CR3=0x310000 → CR0.PG=1 → 重载 CR3

地址空间隔离靠什么
    每个任务一张 PDPT（4KB），[3] 复制内核项，[0..2] 清零
    任务切换时 CPU 从 TSS.cr3 自动装载 CR3
```
