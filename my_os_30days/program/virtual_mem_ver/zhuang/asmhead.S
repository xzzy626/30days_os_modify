; haribote-os boot asm
; TAB=4

; new add

VBEMODE	EQU		0x105			; 1024 x  768 x 8bitカラー

BOTPAK  equ     0x00280000      ; bootpack的加载地址
DSKCAC  equ     0x00100000      ; 磁盘缓存位置
DSKCAC0 equ     0x00008000      ; 磁盘缓存位置（实模式）

; BOOT_INFO相关
CYLS    equ     0x0ff0          ; 引导扇区设置的柱面数
LEDS    equ     0x0ff1          ; 键盘LED状态
VMODE   equ     0x0ff2          ; 颜色位数信息
SCRNX   equ     0x0ff4          ; 分辨率X
SCRNY   equ     0x0ff6          ; 分辨率Y
VRAM    equ     0x0ff8          ; 图形缓冲区起始地址


; 常量定义
PAGE_SIZE equ 4096
PT_ENTRIES equ 512
PD_ENTRIES equ 512
PDPT_ENTRIES equ 4

; 页表项标志位
PAGE_PRESENT  equ (1 << 0)
PAGE_WRITE    equ (1 << 1)
PAGE_USER     equ (1 << 2)
PAGE_PS       equ (1 << 7)  ; 页大小位（2MB大页）

; 内存布局
PAGE_TABLE_BASE equ 0x310000  ; 页表结构起始地址
KERNEL_VIRT_BASE equ 0xC0000000  ; 内核虚拟基址
IDENTITY_SIZE equ 0x1000000  ; 16MB

; 全局页表指针（存储在固定位置）
pdpt equ PAGE_TABLE_BASE
pd_identity equ (PAGE_TABLE_BASE + PAGE_SIZE)
pd_kernel equ (PAGE_TABLE_BASE + 2*PAGE_SIZE)
pt_kernel equ (PAGE_TABLE_BASE + 3*PAGE_SIZE)  ; 内核页表


bits 16
        org     0xc200          ; 这个程序被加载的位置


; VBE存在確認
;		JMP		scrn320


		MOV		AX,0x9000
		MOV		ES,AX
		MOV		DI,0
		MOV		AX,0x4f00
		INT		0x10
		CMP		AX,0x004f
		JNE		scrn320

; VBEのバージョンチェック

		MOV		AX,[ES:DI+4]
		CMP		AX,0x0200
		JB		scrn320			; if (AX < 0x0200) goto scrn320

; 画面モード情報を得る

		MOV		CX,VBEMODE
		MOV		AX,0x4f01
		INT		0x10
		CMP		AX,0x004f
		JNE		scrn320

; 画面モード情報の確認

		CMP		BYTE [ES:DI+0x19],8
		JNE		scrn320
		CMP		BYTE [ES:DI+0x1b],4
		JNE		scrn320
		MOV		AX,[ES:DI+0x00]
		AND		AX,0x0080
		JZ		scrn320			; モード属性のbit7が0だったのであきらめる

; 画面モードの切り替え

		MOV		BX,VBEMODE+0x4000
		MOV		AX,0x4f02
		INT		0x10
		MOV		BYTE [VMODE],8	; 画面モードをメモする（C言語が参照する）
		MOV		AX,[ES:DI+0x12]
		MOV		[SCRNX],AX
		MOV		AX,[ES:DI+0x14]
		MOV		[SCRNY],AX
		MOV		EAX,[ES:DI+0x28]
        ;ADD     EAX,0xC0000000
		MOV		[VRAM],EAX
		JMP		keystatus


scrn320:

; 设置显示模式
        mov     al,0x13         ; VGA图形模式，320x200x8位颜色
        mov     ah,0x00
		int     0x10
        mov     byte [VMODE],8  ; 记录屏幕模式（供C语言参考）
       mov     word [SCRNX],320
        mov     word [SCRNY],200
       mov     dword [VRAM],0xc00a0000



keystatus:
; 从BIOS获取键盘LED状态

        mov     ah,0x02
        int     0x16            ; 键盘BIOS调用
        mov     [LEDS],al

; 禁止PIC接收所有中断
; 根据AT兼容机规格，如果要初始化PIC，
; 必须在CLI之前完成，否则有时会挂起
; PIC的初始化稍后进行

        mov     al,0xff
        out     0x21,al
        nop                     ; 据说有些机型连续OUT指令会出问题
        out     0xa1,al

        cli                     ; 在CPU级别也禁止中断

; 设置A20GATE，使CPU能够访问1MB以上的内存

        call    waitkbdout
        mov     al,0xd1
        out     0x64,al
        call    waitkbdout
        mov     al,0xdf         ; 启用A20
        out     0x60,al
        call    waitkbdout
		jmp protected_mode


waitkbdout:
        in      al,0x64
        and     al,0x02
        jnz     waitkbdout      ; 如果AND结果不为0则跳转到waitkbdout
        ret

; 切换到保护模式
; 指定使用32位指令
; bits 32                     

protected_mode:
        lgdt    [GDTR0]         ; 设置临时GDT
		
        mov     eax,cr0
        and     eax,0x7fffffff  ; 将bit31设为0（为了禁用分页）
        or      eax,0x00000001  ; 将bit0设为1（为了切换到保护模式）
        mov     cr0,eax
		
		
        jmp     dword 0x10:pipelineflush ; 正式进入保护模式?

bits 32 
pipelineflush:


        mov     ax,1*8          ; 可读写段32bit
        mov     ds,ax
        mov     es,ax
        mov     fs,ax
        mov     gs,ax
        mov     ss,ax




; 传输bootpack

        mov     esi,bootpack    ; 源地址
        mov     edi,BOTPAK      ; 目标地址
        mov     ecx,512*1024/4
        call    memcpy


; 顺便将磁盘数据也传输到本来位置

; 首先是引导扇区

        mov     esi,0x7c00      ; 源地址
        mov     edi,DSKCAC      ; 目标地址
        mov     ecx,512/4
        call    memcpy


; 剩余全部

        mov     esi,DSKCAC0+512 ; 源地址
        mov     edi,DSKCAC+512  ; 目标地址
        mov     ecx,0
        mov     cl,byte [CYLS]
        imul    ecx,512*18*2/4  ; 从柱面数转换为字节数/4
        sub     ecx,512/4       ; 减去IPL的部分
        call    memcpy


; asmhead中必须做的事情全部完成了，
; 剩下的交给bootpack

; 启动bootpack

        mov     ebx,BOTPAK
        ;mov     ecx,[ebx+16]
		mov		ecx,0x0
        add     ecx,3           ; ECX += 3;
        shr     ecx,2           ; ECX /= 4;
        jz      skip            ; 没有需要传输的内容
        ;mov     esi,[ebx+20]    ; 源地址
		mov		esi,0x10c8
        add     esi,ebx
        ;mov     edi,[ebx+12]    ; 目标地址
		mov		edi,0x00310000
        call    memcpy
			
		
skip:
        ;mov     esp,[ebx+12]    ; 栈初始值
		mov		esp,0xc0310000   ;栈的初始值


;设置页表，启动分页
setup_paging:
    
    ; 清零页表区域（从0x310000开始）
    mov edi, PAGE_TABLE_BASE
    mov ecx, (4 * PAGE_SIZE) / 4  ; 清零4个页（16KB）
    xor eax, eax
    cld
    rep stosd
    
    ; --------------------------------------------------
    ; 1. 设置PDPT（页目录指针表）
    ; --------------------------------------------------
    mov edi, pdpt
    
    ; PDPT[0] -> 恒等映射页目录
    mov eax, pd_identity
    or eax, PAGE_PRESENT | PAGE_WRITE
    mov [edi], eax
    mov dword [edi+4], 0
    
    ; PDPT[3] -> 内核页目录（因为0xC0000000 >> 30 = 3）
    mov eax, pd_kernel
    or eax, PAGE_PRESENT | PAGE_WRITE
    mov [edi + 3*8], eax
    mov dword [edi + 3*8 + 4], 0
    
    ; --------------------------------------------------
    ; 2. 设置恒等映射页目录（可选的，用于早期调试）
    ; --------------------------------------------------
    mov edi, pd_identity
    
    ; 设置8MB恒等映射（使用2MB大页简化）
    mov ebx, 0  ; 物理地址从0开始
    mov ecx, 4  ; 16MB / 2MB = 8个大页
    
setup_identity_loop:
    mov eax, ebx
    or eax, PAGE_PRESENT | PAGE_WRITE | PAGE_PS  ; 2MB大页
    mov [edi], eax
    mov dword [edi+4], 0
    
    add ebx, 0x200000  ; 下一个2MB页
    add edi, 8         ; 下一个页目录项
    loop setup_identity_loop
    
    ; --------------------------------------------------
    ; 3. 设置内核页目录
    ; --------------------------------------------------
    mov edi, pd_kernel
    
    ; 我们需要映射16MB到0xC0000000
    ; 0xC0000000 >> 21 = 0x600（页目录索引）
    ; 但我们从页目录索引0开始设置，对应虚拟地址0xC0000000
    
    ; 设置8个页目录项（16MB）
    mov ebx, 0  ; 物理地址从0开始
    ;mov ecx, 16  ; 32MB / 2MB = 16个2MB大页
    
    ; 或者使用4KB页（更精细但复杂）
    ; 这里我们使用2MB大页简化
    
    ; --------------------------------------------------
    ; 4. 使用4KB页映射（更精细控制）
    ; --------------------------------------------------
    
    ; 4.1 设置页目录项指向页表
    mov esi, pt_kernel  ; 页表起始地址
    mov ecx, 16          ; 8个页目录项（每个管理2MB，共32MB）
    
setup_pd_entries:
    mov eax, esi
    or eax, PAGE_PRESENT | PAGE_WRITE
    mov [edi], eax
    mov dword [edi+4], 0
    
    add esi, PAGE_SIZE  ; 下一个页表
    add edi, 8          ; 下一个页目录项
    loop setup_pd_entries
    
    ; --------------------------------------------------
    ; 5. 填充内核页表（映射32MB物理内存到0xC0000000）
    ; --------------------------------------------------
    
    ; 计算：32MB = 8192个4KB页
    ; 需要16个页表，每个512个页表项
    
    mov edi, pt_kernel  ; 第一个页表
    mov ebx, 0          ; 物理地址从0开始
    mov ecx, 8192       ; 总共8192个页
    
fill_kernel_pt:
    ; 设置页表项
    mov eax, ebx
    or eax, PAGE_PRESENT | PAGE_WRITE
    mov [edi], eax
    mov dword [edi+4], 0
    
    add ebx, PAGE_SIZE  ; 下一个物理页
    add edi, 8          ; 下一个页表项
    
    ; 检查是否需要切换到下一个页表
    test edi, 0xFFF     ; 检查是否4KB对齐（页表边界）
    jnz continue_fill
    
    ; 如果edi是页表对齐的，检查是否完成
    cmp ecx, 1
    je fill_done
    
continue_fill:
    loop fill_kernel_pt

    
fill_done:
	

    mov edi, pd_kernel
	add edi,0x80
    
    ; 我们需要映射32MB到0xC2000000
    ; 0xC0000000 >> 21 = 0x600（页目录索引）
    ; 但我们从页目录索引0开始设置，对应虚拟地址0xC0000000
    
    ; 设置16个页目录项（32MB）
    mov ecx, 16  ; 32MB / 2MB = 16个2MB大页
    
    ; 或者使用4KB页（更精细但复杂）
    ; 这里我们使用2MB大页简化
    
    ; --------------------------------------------------
    ; 4. 使用4KB页映射（更精细控制）
    ; --------------------------------------------------
    
    ; 4.1 设置页目录项指向页表
    mov esi, pt_kernel  ; 页表起始地址
	add esi,0x10000   ;前面已经映射了32MB，共64kb页表空间
    
setup_pd_entries1:
    mov eax, esi
    or eax, PAGE_PRESENT | PAGE_WRITE
    mov [edi], eax
    mov dword [edi+4], 0
    
    add esi, PAGE_SIZE  ; 下一个页表
    add edi, 8          ; 下一个页目录项
    loop setup_pd_entries1
    
    ; --------------------------------------------------
    ; 5. 填充内核页表（映射32MB物理内存到0xC0000000）
    ; --------------------------------------------------
    
    ; 计算：32MB = 8192个4KB页
    ; 需要16个页表，每个512个页表项
    
	mov ebx,[VRAM]   ;映射的物理地址
    mov edi, pt_kernel  ; 第一个页表
	add edi,0x10000		;前面已经映射了32MB，共64kb页表空间
    
    mov ecx, 8192       ; 总共8192个页
    
fill_kernel_pt1:
    ; 设置页表项
    mov eax, ebx
    or eax, PAGE_PRESENT | PAGE_WRITE
    mov [edi], eax
    mov dword [edi+4], 0
    
    add ebx, PAGE_SIZE  ; 下一个物理页
    add edi, 8          ; 下一个页表项
    
    ; 检查是否需要切换到下一个页表
    test edi, 0xFFF     ; 检查是否4KB对齐（页表边界）
    jnz continue_fill1
    
    ; 如果edi是页表对齐的，检查是否完成
    cmp ecx, 1
    je enable_paging
    
continue_fill1:
    loop fill_kernel_pt1


; ============================================
; 启用PAE分页
; ============================================
enable_paging:
    mov     dword [VRAM],0xc2000000
    ; 1. 启用PAE（物理地址扩展）
	
    mov eax, cr4
    or eax, (1 << 5)     ; CR4.PAE = 1
    mov cr4, eax
    
    ; 2. 加载CR3（页目录指针表物理地址）
    mov eax, PAGE_TABLE_BASE
    mov cr3, eax
    
    ; 3. 启用分页
    mov eax, cr0
    or eax, (1 << 31)    ; CR0.PG = 1
    mov cr0, eax
    
    ; 4. 刷新TLB（通过重新加载CR3）
    mov eax, cr3
    mov cr3, eax

; ============================================
; 启用PAE分页
; ============================================



jmp_to_bootpack:		
	jmp     dword 2*8:0xc0280000
    ;jmp     dword 2*8:0x0000001b


memcpy:
        mov     eax,[esi]
        add     esi,4
        mov     [edi],eax
        add     edi,4
        sub     ecx,1
        jnz     memcpy          ; 如果减法结果不为0则跳转到memcpy
        ret
; 如果不忘记地址大小前缀，memcpy也可以用字符串指令编写

        align   16
GDT0:
        resb    8               ; 空选择子
        dw      0xffff,0x0000,0x9200,0x00cf  ; 可读写段32bit
        dw      0xffff,0x0000,0x9b00,0x00cf  ; 可执行段32bit（bootpack用）  代码段基址变为0，长度变为4g

        dw      0
GDTR0:
        dw      8*3-1
        dd      GDT0

        align   16
bootpack: